#!/usr/bin/env bash
#
# Test suite for scripts/gitblame and scripts/gitblame.pm
#
# Each test calls $SCRIPT_DIR/gitblame with various inputs and checks expected
# output.  A local git repo is set up in a temp directory so we can exercise
# the git-blame parsing path without relying on an existing repo.
#
# Tests cover:
#   1.  --help flag exits 0 and prints usage
#   2.  Unknown option exits non-zero and prints usage
#   3.  Too many positional args exits non-zero
#   4.  Non-existent file exits non-zero
#   5.  File not in any git repo (fallback to filesystem annotation)
#   6.  Single-commit git repo: basic output format
#   7.  Empty email owner -> "unknown@nowhere.com"
#   8.  "dot" / "at" substitution in email field
#   9.  Domain filtering: internal users abbreviated, external -> "External"
#  10.  --abbrev flag: custom abbreviation pattern
#  11.  Multiple --abbrev patterns applied in order
#  12.  --abbrev caching: same owner on multiple lines uses cached result
#  13.  --verify flag succeeds on consistent repo
#  14.  --log flag: log file written and contains expected content
#  15.  Multi-author file: two different commit hashes, two different owners
#  16.  --p4 flag: CL extracted from git-p4 commit log comment
#  17.  --verify without -b reports a whitespace-only mismatch
#  18.  --verify -b tolerates the same whitespace-only mismatch
#  19.  --verify --ignore-whitespace still reports a non-whitespace mismatch
#  20.  -b without --verify is a usage error (both spellings)
#  21.  A repo whose path contains a space is annotated by git, rather than
#       falling through to filesystem annotation
#  22.  --prefix is prepended to a relative pathname
#  23.  An invalid --abbrev pattern is rejected when the tool starts
#

set +x

if [[ "x" == "${LCOV_HOME}x" ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

# cleanup: fixed-name inputs from previous runs
rm -f gitblame_*.c gitblame_*.pl

if [ -z "$SCRIPT_DIR" ] ; then
    echo "SCRIPT_DIR not set" >&2
    exit 1
fi

GITBLAME="$SCRIPT_DIR/gitblame"
if [ ! -x "$GITBLAME" ] ; then
    echo "gitblame script not found at '$GITBLAME'" >&2
    exit 1
fi
# Prepend coverage wrapper when active (same pattern used by other test scripts)
[ -n "$COVER" ] && GITBLAME="$COVER $GITBLAME"

# When coverage is active, $COVER is "perl -MDevel::Cover=... " so use it as the
# perl interpreter for the direct .pm invocations below, too.
PERL="${COVER:-perl}"
LCOV_LIB="$LCOV_HOME/lib"

# Require git
if ! which git >/dev/null 2>&1 ; then
    echo "git not available - skipping gitblame tests"
    exit 0
fi

PASS=0
FAIL=0

pass() { echo "PASS: $1" ; ((PASS++)) ; }
fail() { echo "FAIL: $1" ; ((FAIL++)) ; if [ "$KEEP_GOING" != 1 ] ; then exit 1 ; fi ; }

#
# Helper: create a fresh git repo in a new temp directory.
# Prints the directory path; caller captures it and is responsible for cleanup.
#
make_git_repo() {
    local d
    d=$(mktemp -d)
    git -C "$d" init --quiet
    git -C "$d" config user.email "bertie.wooster@jeeves.co.uk"
    git -C "$d" config user.name  "Bertie Wooster"
    echo "$d"
}

#
# Helper: commit staged changes with a fixed date so output is deterministic.
# Usage: fixed_commit <repodir> <message> [<date>]
#
fixed_commit() {
    local repo="$1" msg="$2" dt="${3:-2024-01-10 08:00:00 +0000}"
    GIT_AUTHOR_DATE="$dt" GIT_COMMITTER_DATE="$dt" \
        git -C "$repo" commit --quiet -m "$msg"
}

# -----------------------------------------------------------------------
# Test 1: --help exits 0 and prints usage to stderr
# -----------------------------------------------------------------------
OUTPUT=$($GITBLAME --help 2>&1)
RC=$?
if [ $RC -ne 0 ] ; then
    fail "Test 1 --help: expected exit 0, got $RC"
elif ! echo "$OUTPUT" | grep -q 'usage:' ; then
    fail "Test 1 --help: usage message not found in output"
else
    pass "Test 1: --help exits 0 and prints usage"
fi

# -----------------------------------------------------------------------
# Test 2: unknown option exits non-zero and prints usage
# -----------------------------------------------------------------------
OUTPUT=$($GITBLAME --no-such-option /tmp/file 2>&1)
RC=$?
if [ $RC -eq 0 ] ; then
    fail "Test 2 bad option: expected non-zero exit, got 0"
elif ! echo "$OUTPUT" | grep -q 'usage:' ; then
    fail "Test 2 bad option: usage message not found in output"
else
    pass "Test 2: unknown option rejected with usage"
fi

# -----------------------------------------------------------------------
# Test 3: too many positional args (domain + extra + file) exits non-zero
# -----------------------------------------------------------------------
TMP3=$(mktemp)
echo "x" > "$TMP3"
OUTPUT=$($GITBLAME jeeves.co.uk extra_arg "$TMP3" 2>&1)
RC=$?
rm -f "$TMP3"
if [ $RC -eq 0 ] ; then
    fail "Test 3 too many args: expected non-zero exit, got 0"
elif ! echo "$OUTPUT" | grep -q 'usage:' ; then
    fail "Test 3 too many args: usage message not found"
else
    pass "Test 3: too many positional args rejected"
fi

# -----------------------------------------------------------------------
# Test 4: non-existent file exits non-zero
# -----------------------------------------------------------------------
OUTPUT=$($GITBLAME /tmp/does_not_exist_gitblame_test_xyz 2>&1)
RC=$?
if [ $RC -eq 0 ] ; then
    fail "Test 4 nonexistent: expected non-zero exit, got 0"
elif ! echo "$OUTPUT" | grep -q 'expected readable file' ; then
    fail "Test 4 nonexistent: expected 'expected readable file' in error"
else
    pass "Test 4: nonexistent file produces error"
fi

# -----------------------------------------------------------------------
# Test 5: file not in git repo (fallback to filesystem annotation)
#   Output format: NONE|<user>|<timestamp>|<text>
#   - no semicolon/full-email field because 'full' is undef in not_in_repo
# -----------------------------------------------------------------------
TMP5=$(mktemp)
printf 'alpha\nbeta\ngamma\n' > "$TMP5"
OUTPUT=$($GITBLAME "$TMP5" 2>&1)
RC=$?
rm -f "$TMP5"
if [ $RC -ne 0 ] ; then
    fail "Test 5 not-in-repo: expected exit 0, got $RC"
else
    # Every line should be NONE|owner|timestamp|text (no semicolon for full email)
    LINES=$(echo "$OUTPUT" | wc -l)
    NONE_COUNT=$(echo "$OUTPUT" | grep -c '^NONE|')
    SEMI_COUNT=$(echo "$OUTPUT" | grep -c ';')   # should be 0 (no full-email)
    if [ "$LINES" -ne 3 ] || [ "$NONE_COUNT" -ne 3 ] ; then
        fail "Test 5 not-in-repo: expected 3 NONE lines, got $NONE_COUNT of $LINES"
    elif [ "$SEMI_COUNT" -ne 0 ] ; then
        fail "Test 5 not-in-repo: unexpected semicolon (full-email) in output"
    else
        pass "Test 5: not-in-repo fallback produces NONE|owner|ts|text lines"
    fi
fi

# -----------------------------------------------------------------------
# Test 6: basic git-blame output format
#   Format: <hash>|<email>;<email>|<timestamp>|<text>
# -----------------------------------------------------------------------
REPO6=$(make_git_repo)
printf 'line one\nline two\nline three\n' > "$REPO6/sample.c"
git -C "$REPO6" add sample.c
fixed_commit "$REPO6" "initial" "2023-05-15 10:00:00 -0800"

OUTPUT=$($GITBLAME "$REPO6/sample.c" 2>&1)
RC=$?
rm -rf "$REPO6"
if [ $RC -ne 0 ] ; then
    fail "Test 6 basic: expected exit 0, got $RC"
else
    # Each line: <hash>|bertie.wooster@jeeves.co.uk;bertie.wooster@jeeves.co.uk|2023-05-15T10:00:00-08:00|line N
    LINES=$(echo "$OUTPUT" | wc -l)
    MATCH=$(echo "$OUTPUT" | grep -c '|bertie\.wooster@jeeves\.co\.uk;bertie\.wooster@jeeves\.co\.uk|2023-05-15T10:00:00-08:00|line ')
    if [ "$LINES" -ne 3 ] || [ "$MATCH" -ne 3 ] ; then
        fail "Test 6 basic: unexpected output (got $MATCH/3 matching lines of $LINES total):
$OUTPUT"
    else
        pass "Test 6: basic git-blame output format correct"
    fi
fi

# -----------------------------------------------------------------------
# Test 7: empty email owner becomes "unknown@nowhere.com"
# -----------------------------------------------------------------------
REPO7=$(make_git_repo)
git -C "$REPO7" config user.email ""
printf 'only line\n' > "$REPO7/empty.c"
git -C "$REPO7" add empty.c
fixed_commit "$REPO7" "empty email" "2024-03-01 12:00:00 +0000"

OUTPUT=$($GITBLAME "$REPO7/empty.c" 2>&1)
RC=$?
rm -rf "$REPO7"
if [ $RC -ne 0 ] ; then
    fail "Test 7 empty email: expected exit 0, got $RC"
elif ! echo "$OUTPUT" | grep -q 'unknown@nowhere\.com' ; then
    fail "Test 7 empty email: expected 'unknown@nowhere.com' in output, got: $OUTPUT"
else
    pass "Test 7: empty email replaced with unknown@nowhere.com"
fi

# -----------------------------------------------------------------------
# Test 8: "dot" / "at" substitution in email field
#   Email "bertie dot wooster at jeeves dot co dot uk" -> "bertie.wooster@jeeves.co.uk"
# -----------------------------------------------------------------------
REPO8=$(make_git_repo)
git -C "$REPO8" config user.email "bertie dot wooster at jeeves dot co dot uk"
printf 'test line\n' > "$REPO8/dots.c"
git -C "$REPO8" add dots.c
fixed_commit "$REPO8" "dot-at email" "2024-03-01 12:00:00 +0000"

OUTPUT=$($GITBLAME "$REPO8/dots.c" 2>&1)
RC=$?
rm -rf "$REPO8"
if [ $RC -ne 0 ] ; then
    fail "Test 8 dot/at: expected exit 0, got $RC"
elif ! echo "$OUTPUT" | grep -q 'bertie\.wooster@jeeves\.co\.uk' ; then
    fail "Test 8 dot/at: expected 'bertie.wooster@jeeves.co.uk', got: $OUTPUT"
else
    pass "Test 8: 'dot'/'at' substitution in email produces correct address"
fi

# -----------------------------------------------------------------------
# Test 9: domain filtering
#   internal user (bertie.wooster@jeeves.co.uk) -> abbreviated to "bertie.wooster"
#   external user (uncle.fred@ickenham.uk)      -> replaced with "External"
# -----------------------------------------------------------------------
REPO9=$(make_git_repo)
printf 'bertie line 1\nbertie line 2\n' > "$REPO9/mixed.c"
git -C "$REPO9" add mixed.c
fixed_commit "$REPO9" "bertie commit" "2023-05-15 10:00:00 -0800"

# Fred adds a line in a second commit
git -C "$REPO9" config user.email "uncle.fred@ickenham.uk"
git -C "$REPO9" config user.name  "Uncle Fred"
printf 'bertie line 1\nbertie line 2\nfred line 3\n' > "$REPO9/mixed.c"
GIT_AUTHOR_DATE="2023-06-20 14:30:00 +0530" GIT_COMMITTER_DATE="2023-06-20 14:30:00 +0530" \
    git -C "$REPO9" commit --quiet -a -m "fred adds line"

OUTPUT=$($GITBLAME 'jeeves\.co\.uk' "$REPO9/mixed.c" 2>&1)
RC=$?
rm -rf "$REPO9"
if [ $RC -ne 0 ] ; then
    fail "Test 9 domain: expected exit 0, got $RC"
else
    BERTIE=$(echo "$OUTPUT" | grep -c '^[^|]*|bertie\.wooster;bertie\.wooster@jeeves\.co\.uk|')
    EXTERNAL=$(echo "$OUTPUT" | grep -c '^[^|]*|External;uncle\.fred@ickenham\.uk|')
    if [ "$BERTIE" -ne 2 ] ; then
        fail "Test 9 domain: expected 2 bertie lines, got $BERTIE:
$OUTPUT"
    elif [ "$EXTERNAL" -ne 1 ] ; then
        fail "Test 9 domain: expected 1 External line, got $EXTERNAL:
$OUTPUT"
    else
        pass "Test 9: domain filtering abbreviates internal, labels external"
    fi
fi

# -----------------------------------------------------------------------
# Test 10: --abbrev flag custom substitution
# -----------------------------------------------------------------------
REPO10=$(make_git_repo)
printf 'line one\nline two\n' > "$REPO10/abbrev.c"
git -C "$REPO10" add abbrev.c
fixed_commit "$REPO10" "abbrev test" "2024-01-10 08:00:00 +0000"

OUTPUT=$($GITBLAME '--abbrev=s/\@jeeves\.co\.uk$//' "$REPO10/abbrev.c" 2>&1)
RC=$?
rm -rf "$REPO10"
if [ $RC -ne 0 ] ; then
    fail "Test 10 --abbrev: expected exit 0, got $RC"
elif ! echo "$OUTPUT" | grep -q '|bertie\.wooster;bertie\.wooster@jeeves\.co\.uk|' ; then
    fail "Test 10 --abbrev: expected abbreviated 'bertie.wooster' with full 'bertie.wooster@jeeves.co.uk', got:
$OUTPUT"
else
    pass "Test 10: --abbrev strips domain suffix from owner"
fi

# -----------------------------------------------------------------------
# Test 11: multiple --abbrev patterns applied in sequence
#   Pattern 1: strip @jeeves.co.uk -> "bertie.wooster"
#   Pattern 2: strip anything remaining -> no-op when pattern 1 matched
# -----------------------------------------------------------------------
REPO11=$(make_git_repo)
git -C "$REPO11" config user.email "uncle.fred@ickenham.uk"
git -C "$REPO11" config user.name  "Uncle Fred"
printf 'fred line\n' > "$REPO11/multi.c"
git -C "$REPO11" add multi.c
fixed_commit "$REPO11" "multi abbrev" "2024-01-10 08:00:00 +0000"

# Pattern 1 won't match uncle.fred@ickenham.uk; pattern 2 changes to "External"
OUTPUT=$($GITBLAME \
    '--abbrev=s/\@jeeves\.co\.uk$//' \
    '--abbrev=s/^[^@]+\@.+$/External/' \
    "$REPO11/multi.c" 2>&1)
RC=$?
rm -rf "$REPO11"
if [ $RC -ne 0 ] ; then
    fail "Test 11 multi-abbrev: expected exit 0, got $RC"
elif ! echo "$OUTPUT" | grep -q '|External;uncle\.fred@ickenham\.uk|' ; then
    fail "Test 11 multi-abbrev: expected 'External' owner, got:
$OUTPUT"
else
    pass "Test 11: multiple --abbrev patterns applied in sequence"
fi

# -----------------------------------------------------------------------
# Test 12: abbrev caching - same owner on many lines resolved only once
#   (functional: all lines have same abbreviated owner)
# -----------------------------------------------------------------------
REPO12=$(make_git_repo)
printf 'a\nb\nc\nd\ne\n' > "$REPO12/cached.c"
git -C "$REPO12" add cached.c
fixed_commit "$REPO12" "cache test" "2024-01-10 08:00:00 +0000"

OUTPUT=$($GITBLAME '--abbrev=s/\@jeeves\.co\.uk$//' "$REPO12/cached.c" 2>&1)
RC=$?
rm -rf "$REPO12"
if [ $RC -ne 0 ] ; then
    fail "Test 12 caching: expected exit 0, got $RC"
else
    # All 5 lines should have abbreviated owner "bertie.wooster"
    BERTIE=$(echo "$OUTPUT" | grep -c '|bertie\.wooster;bertie\.wooster@jeeves\.co\.uk|')
    if [ "$BERTIE" -ne 5 ] ; then
        fail "Test 12 caching: expected 5 bertie lines, got $BERTIE"
    else
        pass "Test 12: abbrev caching - all 5 lines have same abbreviated owner"
    fi
fi

# -----------------------------------------------------------------------
# Test 13: --verify flag succeeds when annotation matches file exactly
# -----------------------------------------------------------------------
REPO13=$(make_git_repo)
printf 'verify line 1\nverify line 2\n' > "$REPO13/verify.c"
git -C "$REPO13" add verify.c
fixed_commit "$REPO13" "verify test" "2024-01-10 08:00:00 +0000"

OUTPUT=$($GITBLAME --verify "$REPO13/verify.c" 2>&1)
RC=$?
rm -rf "$REPO13"
if [ $RC -ne 0 ] ; then
    fail "Test 13 --verify: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -q '|verify line ' ; then
    fail "Test 13 --verify: unexpected output:
$OUTPUT"
else
    pass "Test 13: --verify flag passes on consistent repo"
fi

# -----------------------------------------------------------------------
# Test 14: --log flag creates log file with expected content
# -----------------------------------------------------------------------
REPO14=$(make_git_repo)
printf 'log test line\n' > "$REPO14/log.c"
git -C "$REPO14" add log.c
fixed_commit "$REPO14" "log test" "2024-01-10 08:00:00 +0000"

LOGFILE14=$(mktemp)
$GITBLAME --log "$LOGFILE14" "$REPO14/log.c" > /dev/null 2>&1
RC=$?
rm -rf "$REPO14"

if [ $RC -ne 0 ] ; then
    fail "Test 14 --log: expected exit 0, got $RC"
elif [ ! -s "$LOGFILE14" ] ; then
    fail "Test 14 --log: log file is empty"
elif ! grep -q 'gitblame' "$LOGFILE14" ; then
    fail "Test 14 --log: log file missing 'gitblame' entry"
else
    pass "Test 14: --log creates non-empty log file with tool name"
fi
rm -f "$LOGFILE14"

# -----------------------------------------------------------------------
# Test 15: multi-author file - two distinct commit hashes and owners
# -----------------------------------------------------------------------
REPO15=$(make_git_repo)
printf 'bertie line 1\nbertie line 2\n' > "$REPO15/two.c"
git -C "$REPO15" add two.c
fixed_commit "$REPO15" "bertie commit" "2023-01-01 09:00:00 +0000"

git -C "$REPO15" config user.email "gussie.finknottle@blandings.uk"
git -C "$REPO15" config user.name  "Gussie Fink-Nottle"
printf 'bertie line 1\nbertie line 2\ngussie line 3\n' > "$REPO15/two.c"
GIT_AUTHOR_DATE="2024-06-01 15:00:00 +0000" GIT_COMMITTER_DATE="2024-06-01 15:00:00 +0000" \
    git -C "$REPO15" commit --quiet -a -m "gussie adds line"

OUTPUT=$($GITBLAME "$REPO15/two.c" 2>&1)
RC=$?
rm -rf "$REPO15"
if [ $RC -ne 0 ] ; then
    fail "Test 15 multi-author: expected exit 0, got $RC"
else
    BERTIE=$(echo "$OUTPUT" | grep -c 'bertie\.wooster@jeeves\.co\.uk')
    GUSSIE=$(echo "$OUTPUT" | grep -c 'gussie\.finknottle@blandings\.uk')
    # Extract unique hashes (field 1 before first |)
    HASHES=$(echo "$OUTPUT" | cut -d'|' -f1 | sort -u | wc -l)
    if [ "$BERTIE" -ne 2 ] || [ "$GUSSIE" -ne 1 ] ; then
        fail "Test 15 multi-author: wrong owner counts (bertie=$BERTIE gussie=$GUSSIE):
$OUTPUT"
    elif [ "$HASHES" -ne 2 ] ; then
        fail "Test 15 multi-author: expected 2 distinct commit hashes, got $HASHES"
    else
        pass "Test 15: multi-author file produces distinct hashes and owners"
    fi
fi

# -----------------------------------------------------------------------
# Test 16: --p4 flag - CL extracted from git-p4 commit log comment
#   The p4 code path triggers on non-root commits (root commits get a "^"
#   prefix on the hash in git-blame output which breaks "git show -s ^hash").
#   We create a two-commit repo so the second commit's hash has no ^ prefix.
#   The second commit message contains "git-p4: ... change = 99887".
#   Annotated output should use "99887" instead of the git SHA for that line.
# -----------------------------------------------------------------------
REPO16=$(make_git_repo)
printf 'first line\n' > "$REPO16/p4.c"
git -C "$REPO16" add p4.c
fixed_commit "$REPO16" "initial (no p4 info)" "2022-01-01 10:00:00 +0000"

# Second commit (non-root, no ^ prefix in blame) with git-p4 CL annotation
printf 'first line\np4 added line\n' > "$REPO16/p4.c"
GIT_AUTHOR_DATE="2022-11-01 11:00:00 +0000" GIT_COMMITTER_DATE="2022-11-01 11:00:00 +0000" \
    git -C "$REPO16" commit --quiet -a -m \
        "$(printf 'add p4 line\n\ngit-p4: depot-paths = //depot/main/: change = 99887')"

OUTPUT=$($GITBLAME --p4 "$REPO16/p4.c" 2>&1)
RC=$?
rm -rf "$REPO16"
if [ $RC -ne 0 ] ; then
    fail "Test 16 --p4: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -q '^99887|' ; then
    fail "Test 16 --p4: expected p4 CL '99887' as commit field, got:
$OUTPUT"
else
    pass "Test 16: --p4 extracts CL number from git-p4 commit message"
fi

# -----------------------------------------------------------------------
# Tests 17-19: -b / --ignore-whitespace tolerates whitespace-only mismatches
#   'git blame' reports the working-tree text of a line, so the only way the
#   annotated text can differ from the file on disk is a transformation the
#   callback itself applies:  gitblame.pm strips a trailing CR from each blame
#   line, whereas 'verify_annotation' reads the local file and only chomps the
#   newline.  So a file committed with CRLF line endings produces exactly one
#   kind of difference - a trailing CR - which is whitespace and nothing else.
#   That makes it the end-to-end case for these two flags.
#   These call the module directly rather than the 'gitblame' driver:  a
#   mismatch is reported through lcovutil::ignorable_error, which only exists
#   once some tool has loaded lcovutil.
# -----------------------------------------------------------------------
REPO17=$(make_git_repo)
printf 'int main() {\r\n    return 0;\r\n}\r\n' > "$REPO17/crlf.c"
git -C "$REPO17" add crlf.c
fixed_commit "$REPO17" "crlf test" "2024-02-01 08:00:00 +0000"

# Usage: run_verify <flag>...  -- sets OUTPUT and RC
run_verify() {
    OUTPUT=$($PERL -I"$LCOV_LIB" -I"$SCRIPT_DIR" -e \
        'use lcovutil; use gitblame; use annotateutil qw(call_annotate);
         call_annotate("gitblame", "gitblame", @ARGV);' -- "$@" 2>&1)
    RC=$?
}

# ---- Test 17: without -b, the trailing CR is reported as a mismatch
run_verify --verify "$REPO17/crlf.c"
if [ $RC -eq 0 ] ; then
    fail "Test 17 verify-no-b: expected non-zero exit, got 0; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -q 'mismatched annotation at .*crlf\.c:1' ; then
    fail "Test 17 verify-no-b: expected mismatch message; got: $OUTPUT"
else
    pass "Test 17: --verify without -b reports a whitespace-only mismatch"
fi

# ---- Test 18: with -b, the same input is accepted
run_verify --verify -b "$REPO17/crlf.c"
if [ $RC -ne 0 ] ; then
    fail "Test 18 verify-b: expected exit 0, got $RC; output: $OUTPUT"
elif echo "$OUTPUT" | grep -q 'mismatched annotation' ; then
    fail "Test 18 verify-b: whitespace-only difference still reported: $OUTPUT"
elif [ 3 -ne "$(echo "$OUTPUT" | grep -c '|')" ] ; then
    fail "Test 18 verify-b: expected 3 annotated lines; got: $OUTPUT"
else
    pass "Test 18: --verify -b tolerates a whitespace-only mismatch"
fi

rm -rf "$REPO17"

# ---- Test 19: a difference which survives whitespace normalization is still
#      reported.  'git blame' reports the working-tree text of every line, so
#      no repo state can make the annotated text differ from the file by
#      anything but the CR above; call AnnotateBase::verify_annotation directly
#      with annotation data which differs in a token instead.  Three lines, two
#      of which differ only in whitespace and must stay silent, so the count is
#      asserted and not just the presence of the message.
TMP19="gitblame_19.c"
printf 'int  main( )  {\n\treturn 0;   \n}\n' > "$TMP19"
OUTPUT=$($PERL -I"$LCOV_LIB" -I"$SCRIPT_DIR" -e \
    'use lcovutil; use annotateutil;
     $lcovutil::ignore[$lcovutil::ERROR_ANNOTATE_SCRIPT] = 1;   # report them all
     my $self = AnnotateBase->new("probe", undef, undef, 1, 1);
     $self->verify_annotation($ARGV[0],
                              [map({ [$_] } ("int  main( )  {",
                                             "    return 1;",
                                             "}"))]);' -- "$TMP19" 2>&1)
RC=$?
rm -f "$TMP19"
COUNT=$(echo "$OUTPUT" | grep -c 'mismatched annotation')
if [ $RC -ne 0 ] ; then
    fail "Test 19 real-diff: expected exit 0 (error ignored), got $RC; output: $OUTPUT"
elif [ "$COUNT" -ne 1 ] ; then
    fail "Test 19 real-diff: expected exactly 1 mismatch, got $COUNT; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -q "mismatched annotation at .*:2: " ; then
    fail "Test 19 real-diff: expected the line 2 mismatch; got: $OUTPUT"
else
    pass "Test 19: --ignore-whitespace still reports a non-whitespace mismatch"
fi

# -----------------------------------------------------------------------
# Test 20: -b affects only the --verify comparison, so on its own it does
#   nothing - AnnotateBase::new reports that as a 'usage' error rather than
#   silently ignoring the flag.  Both spellings, and both arms of the error:
#   fatal by default, and a warning which still annotates when 'usage' is
#   ignored.
# -----------------------------------------------------------------------
REPO20=$(make_git_repo)
printf 'orphan flag line\n' > "$REPO20/orphan.c"
git -C "$REPO20" add orphan.c
fixed_commit "$REPO20" "orphan flag test" "2024-03-01 08:00:00 +0000"

# Usage: run_orphan <ignore-usage 0|1> <flag>...  -- sets OUTPUT and RC
run_orphan() {
    local ignore="$1" ; shift
    OUTPUT=$($PERL -I"$LCOV_LIB" -I"$SCRIPT_DIR" -e \
        'use lcovutil; use gitblame; use annotateutil qw(call_annotate);
         $lcovutil::ignore[$lcovutil::ERROR_USAGE] = 1 if $ARGV[0];
         shift(@ARGV);
         call_annotate("gitblame", "gitblame", @ARGV);' -- "$ignore" "$@" 2>&1)
    RC=$?
}

BAD=""
for flag in -b --ignore-whitespace ; do
    # ---- default: the usage error is fatal and nothing is annotated
    run_orphan 0 $flag "$REPO20/orphan.c"
    if [ $RC -eq 0 ] ; then
        BAD="$BAD $flag:expected-nonzero"
    elif ! echo "$OUTPUT" | grep -q "ERROR: (usage).*'--ignore-whitespace' has no effect without '--verify'" ; then
        BAD="$BAD $flag:no-usage-error"
    elif echo "$OUTPUT" | grep -q 'orphan flag line' ; then
        BAD="$BAD $flag:annotated-anyway"
    fi

    # ---- '--ignore-errors usage': a warning, and annotation proceeds
    run_orphan 1 $flag "$REPO20/orphan.c"
    if [ $RC -ne 0 ] ; then
        BAD="$BAD $flag:ignored-still-fatal"
    elif ! echo "$OUTPUT" | grep -q "WARNING: (usage).*'--ignore-whitespace' has no effect" ; then
        BAD="$BAD $flag:no-usage-warning"
    elif ! echo "$OUTPUT" | grep -q '|orphan flag line' ; then
        BAD="$BAD $flag:no-annotation"
    fi
done

# ...and no message at all when --verify is present
run_orphan 0 --verify -b "$REPO20/orphan.c"
rm -rf "$REPO20"
if [ $RC -ne 0 ] ; then
    BAD="$BAD with-verify:nonzero"
elif echo "$OUTPUT" | grep -q '(usage)' ; then
    BAD="$BAD with-verify:unexpected-message"
fi

if [ -n "$BAD" ] ; then
    fail "Test 20 orphan-b:$BAD; last output: $OUTPUT"
else
    pass "Test 20: -b without --verify reports a 'usage' error"
fi

# -----------------------------------------------------------------------
# Test 21: a repo whose path contains a space
#   Every git command here goes through a shell, so an unquoted path is split
#   into words:  'git rev-parse' then runs somewhere else entirely (or not at
#   all) and the callback quietly returns undef, which sends the caller to the
#   filesystem annotation of test 5 - same exit status, no message, and every
#   line attributed to whoever owns the file rather than whoever wrote it.
#   So the assertion is not just that the run succeeds:  it is that the output
#   is git's and not the fallback's.
# -----------------------------------------------------------------------
BASE21=$(mktemp -d)
REPO21="$BASE21/my repo"
mkdir "$REPO21"
git -C "$REPO21" init --quiet
git -C "$REPO21" config user.email "bertie.wooster@jeeves.co.uk"
git -C "$REPO21" config user.name  "Bertie Wooster"
printf 'space line 1\nspace line 2\n' > "$REPO21/space.c"
git -C "$REPO21" add space.c
fixed_commit "$REPO21" "path with a space" "2024-04-01 08:00:00 +0000"

OUTPUT=$($GITBLAME "$REPO21/space.c" 2>&1)
RC=$?
rm -rf "$BASE21"
if [ $RC -ne 0 ] ; then
    fail "Test 21 space-in-path: expected exit 0, got $RC; output: $OUTPUT"
elif echo "$OUTPUT" | grep -q '^NONE|' ; then
    fail "Test 21 space-in-path: fell back to filesystem annotation:
$OUTPUT"
else
    # the commit's author and date, i.e. data only git could have supplied
    MATCH=$(echo "$OUTPUT" |
            grep -c '|bertie\.wooster@jeeves\.co\.uk;bertie\.wooster@jeeves\.co\.uk|2024-04-01T08:00:00+00:00|space line ')
    if [ "$MATCH" -ne 2 ] ; then
        fail "Test 21 space-in-path: expected 2 annotated lines, got $MATCH:
$OUTPUT"
    else
        pass "Test 21: a repo path containing a space is annotated by git"
    fi
fi

# -----------------------------------------------------------------------
# Test 22: '--prefix' is prepended to a relative pathname
#   The prefix is a single string;  it used to be dereferenced as a list, so
#   any use of the flag died with 'Not an ARRAY reference'.  The name below is
#   relative and does not exist in the current directory, so it can only be
#   found via the prefix.
# -----------------------------------------------------------------------
REPO22=$(make_git_repo)
printf 'prefix line 1\nprefix line 2\n' > "$REPO22/prefixed.c"
git -C "$REPO22" add prefixed.c
fixed_commit "$REPO22" "prefix test" "2024-05-01 08:00:00 +0000"

OUTPUT=$($GITBLAME --prefix "$REPO22" prefixed.c 2>&1)
RC=$?
rm -rf "$REPO22"
if [ $RC -ne 0 ] ; then
    fail "Test 22 prefix: expected exit 0, got $RC; output: $OUTPUT"
elif echo "$OUTPUT" | grep -q '^NONE|' ; then
    fail "Test 22 prefix: fell back to filesystem annotation:
$OUTPUT"
else
    MATCH=$(echo "$OUTPUT" |
            grep -c '|2024-05-01T08:00:00+00:00|prefix line ')
    if [ "$MATCH" -ne 2 ] ; then
        fail "Test 22 prefix: expected 2 annotated lines, got $MATCH:
$OUTPUT"
    else
        pass "Test 22: --prefix is prepended to a relative pathname"
    fi
fi

# -----------------------------------------------------------------------
# Test 23: an invalid '--abbrev' pattern
#   The patterns are compiled once, when the tool starts, so a broken one is
#   reported whether or not any author name is ever abbreviated with it.  This
#   file is not in a git repo at all - so it is annotated from the filesystem,
#   and the pattern would never have been reached.
# -----------------------------------------------------------------------
TMP23="gitblame_23.c"
printf 'no repo here\n' > "$TMP23"
OUTPUT=$($GITBLAME --abbrev 's/[/' "$TMP23" 2>&1)
RC=$?
rm -f "$TMP23"
if [ $RC -eq 0 ] ; then
    fail "Test 23 bad-abbrev: expected non-zero exit; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -q "invalid domain pattern 's/\[/'" ; then
    fail "Test 23 bad-abbrev: expected the pattern error; got: $OUTPUT"
else
    pass "Test 23: an invalid --abbrev pattern is rejected at startup"
fi

# -----------------------------------------------------------------------
# Test 24: 'git blame' output in a form the parser does not know
#   A repo configured with 'blame.date=short' prints a date without a time or
#   zone, so no line matches the blame pattern:  every line is annotated
#   as 'NONE', as a file which is not in git would be
# -----------------------------------------------------------------------
REPO24=$(make_git_repo)
printf 'short one\nshort two\n' > "$REPO24/short.c"
git -C "$REPO24" add short.c
fixed_commit "$REPO24" "initial"
git -C "$REPO24" config blame.date short

OUTPUT=$($GITBLAME "$REPO24/short.c" 2>&1)
RC=$?
rm -rf "$REPO24"
NONE_COUNT=$(echo "$OUTPUT" | grep -c '^NONE|NONE|NONE|')
if [ $RC -ne 0 ] ; then
    fail "Test 24 unmatched: expected exit 0, got $RC; output: $OUTPUT"
elif [ "$NONE_COUNT" -ne 2 ] ; then
    fail "Test 24 unmatched: expected 2 NONE lines, got $NONE_COUNT:
$OUTPUT"
else
    pass "Test 24: blame lines which do not match are annotated as NONE"
fi

# -----------------------------------------------------------------------
# Summary
# -----------------------------------------------------------------------
echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ $FAIL -ne 0 ] ; then
    exit 1
fi
echo "All gitblame tests passed"

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    cover ${COVER_DB} > cover.log 2>&1
    $PERL2LCOV_TOOL -o ${COVER_DB}/perlcov.info ${COVER_DB} --ignore unsupported,inconsistent
    $GENHTML_TOOL -o ${COVER_DB}/report ${COVER_DB}/perlcov.info --flat --show-navigation --branch
fi

[ $FAIL -eq 0 ]
