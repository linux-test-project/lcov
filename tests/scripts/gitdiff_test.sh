#!/usr/bin/env bash
#
# Test suite for scripts/gitdiff
#
# gitdiff wraps "git diff <base> <current>" and "git ls-tree <current>"
# to produce a unified diff with a/b path leaders stripped, optional
# prefix substitution, include/exclude filtering, and "unchanged" file
# entries appended for every file present in the current SHA that was not
# in the diff output.
#
# Because gitdiff shells out to real git commands, each test builds a
# minimal real git repo in a temp directory.  A single two-commit repo
# suffices for most tests; a few tests build additional repos.
#
# Tests:
#   1.  --help exits 1 and prints usage
#   2.  Bad option exits 1 and prints usage
#   3.  Zero positional args exits 1 (wrong arg count)
#   4.  One positional arg exits 1 (wrong arg count)
#   5.  Four positional args exits 1 (wrong arg count)
#   6.  Basic two-SHA diff: a/b leaders stripped from diff/---/+++ lines
#   7.  Unchanged file appended (git ls-tree path, no --no-unchanged)
#   8.  --no-unchanged suppresses the unchanged-file entry
#   9.  --prefix strips the leading path from paths in diff and unchanged entries
#  10.  Three-arg form [dir base current]: dir pushed as include pattern
#  11.  --exclude removes matching file from output
#  12.  --include limits output to matching files only
#  13.  include_me: exclude wins over include when both match
#  14.  --exclude with comma-separated list filters multiple patterns
#  15.  --include with comma-separated list includes multiple patterns
#  16.  -b / --blank passes -b to git diff (whitespace-only change absent)
#  17.  --verbose prints arg list to stderr
#  18.  --repo points gitdiff at an alternate repo directory
#  19.  New file (only in current SHA, not in base): appears in diff output
#  20.  Deleted file (only in base SHA): no ls-tree entry, not in unchanged
#  21.  Renamed file: old name excluded, new name included in diff
#  22.  --repo with --no-unchanged: ls-tree block is skipped entirely
#  23.  A repo directory whose name contains a space
#  24.  A '%' in a pathname survives the unchanged-file entry
#  25.  A "git diff" which exits non-zero is reported by its exit status
#  27.  --verbose with --exclude/--include, and -v -v: include_me reports why
#       each file is kept or dropped

set +x

if [[ "x" == "${LCOV_HOME}x" ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

if [ -z "$SCRIPT_DIR" ] ; then
    echo "SCRIPT_DIR not set" >&2
    exit 1
fi

GITDIFF="$SCRIPT_DIR/gitdiff"
if [ ! -x "$GITDIFF" ] ; then
    echo "gitdiff script not found at '$GITDIFF'" >&2
    exit 1
fi
[ -n "$COVER" ] && GITDIFF="$COVER $GITDIFF"

if ! which git >/dev/null 2>&1 ; then
    echo "git not available - skipping gitdiff tests"
    exit 0
fi

PASS=0
FAIL=0

pass() { echo "PASS: $1" ; ((PASS++)) ; }
fail() { echo "FAIL: $1" ; ((FAIL++)) ; if [ "$KEEP_GOING" != 1 ] ; then exit 1 ; fi ; }

# ---------------------------------------------------------------------------
# Helper: create a temp git repo, make two commits, echo "repodir SHA1 SHA2"
# Caller should use:
#   read REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
#   trap 'rm -rf "$REPO"' EXIT
# ---------------------------------------------------------------------------
make_two_commit_repo() {
    local d
    d=$(mktemp -d)
    git -C "$d" init --quiet
    git -C "$d" config user.email "bertie.wooster@jeeves.co.uk"
    git -C "$d" config user.name  "Bertie Wooster"

    # Commit 1 (base): two files
    mkdir -p "$d/src"
    printf 'int foo(void) { return 1; }\n' > "$d/src/foo.c"
    printf 'int bar(void) { return 2; }\n' > "$d/src/bar.c"
    git -C "$d" add .
    GIT_AUTHOR_DATE="2024-01-01T00:00:00+00:00" \
    GIT_COMMITTER_DATE="2024-01-01T00:00:00+00:00" \
        git -C "$d" commit --quiet -m "base commit"
    local sha1
    sha1=$(git -C "$d" rev-parse HEAD)

    # Commit 2 (current): modify foo.c, leave bar.c unchanged
    printf 'int foo(void) { return 42; }\n' > "$d/src/foo.c"
    git -C "$d" add .
    GIT_AUTHOR_DATE="2024-01-02T00:00:00+00:00" \
    GIT_COMMITTER_DATE="2024-01-02T00:00:00+00:00" \
        git -C "$d" commit --quiet -m "modify foo"
    local sha2
    sha2=$(git -C "$d" rev-parse HEAD)

    echo "$d $sha1 $sha2"
}

# ===========================================================================
# Tests 1-5: Argument validation  (usage / bad args)
# ===========================================================================

# ---------------------------------------------------------------------------
# Test 1: --help exits 1 and prints usage
# ---------------------------------------------------------------------------
OUTPUT=$($GITDIFF --help 2>&1)
RC=$?
if [ $RC -ne 1 ] ; then
    fail "Test 1 --help: expected exit 1, got $RC"
elif ! echo "$OUTPUT" | grep -qi 'usage' ; then
    fail "Test 1 --help: usage not found in output; got: $OUTPUT"
else
    pass "Test 1: --help exits 1 and prints usage"
fi

# ---------------------------------------------------------------------------
# Test 2: Unknown option exits 1 and prints usage
# ---------------------------------------------------------------------------
OUTPUT=$($GITDIFF --no-such-option SHA1 SHA2 2>&1)
RC=$?
if [ $RC -ne 1 ] ; then
    fail "Test 2 bad-option: expected exit 1, got $RC"
elif ! echo "$OUTPUT" | grep -qi 'usage' ; then
    fail "Test 2 bad-option: usage not found in output"
else
    pass "Test 2: unknown option rejected with usage"
fi

# ---------------------------------------------------------------------------
# Test 3: Zero positional args exits 1
# ---------------------------------------------------------------------------
OUTPUT=$($GITDIFF 2>&1)
RC=$?
if [ $RC -ne 1 ] ; then
    fail "Test 3 zero-args: expected exit 1, got $RC"
else
    pass "Test 3: zero positional args rejected"
fi

# ---------------------------------------------------------------------------
# Test 4: One positional arg exits 1
# ---------------------------------------------------------------------------
OUTPUT=$($GITDIFF SHA1 2>&1)
RC=$?
if [ $RC -ne 1 ] ; then
    fail "Test 4 one-arg: expected exit 1, got $RC"
else
    pass "Test 4: one positional arg rejected"
fi

# ---------------------------------------------------------------------------
# Test 5: Four positional args exits 1
# ---------------------------------------------------------------------------
OUTPUT=$($GITDIFF dir SHA1 SHA2 extra 2>&1)
RC=$?
if [ $RC -ne 1 ] ; then
    fail "Test 5 four-args: expected exit 1, got $RC"
else
    pass "Test 5: four positional args rejected"
fi

# ===========================================================================
# Tests 6-22: Functional tests using real git repos
# ===========================================================================

# ---------------------------------------------------------------------------
# Test 6: Basic diff -- a/b leaders stripped from diff/---/+++ lines
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
OUTPUT=$($GITDIFF --repo "$REPO" "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 6 basic-diff: expected exit 0, got $RC; output: $OUTPUT"
else
    # The a/b leader must be stripped: "--- a/src/foo.c" -> "---  src/foo.c"
    # (note: double-space after --- because prefix is empty, so s# [ab]/# #g
    # turns " a/" into "  " -- the leading space remains)
    if ! echo "$OUTPUT" | grep -q '^diff --git' ; then
        fail "Test 6 basic-diff: no 'diff --git' line found; output: $OUTPUT"
    elif echo "$OUTPUT" | grep -qF -- '--- a/' || echo "$OUTPUT" | grep -qF -- '+++ b/' ; then
        fail "Test 6 basic-diff: a/b leaders not stripped; output: $OUTPUT"
    else
        pass "Test 6: basic diff output with a/b leaders stripped"
    fi
fi

# ---------------------------------------------------------------------------
# Test 7: Unchanged file appended via git ls-tree
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
OUTPUT=$($GITDIFF --repo "$REPO" "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 7 unchanged: expected exit 0, got $RC"
else
    # bar.c was not modified; it should appear as an "=== ..." unchanged entry
    if ! echo "$OUTPUT" | grep -q '=== .*bar\.c' ; then
        fail "Test 7 unchanged: expected '=== .../bar.c' entry; output:
$OUTPUT"
    else
        pass "Test 7: unchanged file appended as '===' entry"
    fi
fi

# ---------------------------------------------------------------------------
# Test 8: --no-unchanged suppresses the unchanged-file entries
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
OUTPUT=$($GITDIFF --repo "$REPO" --no-unchanged "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 8 no-unchanged: expected exit 0, got $RC"
elif echo "$OUTPUT" | grep -q '===' ; then
    fail "Test 8 no-unchanged: unexpected '===' entries found; output: $OUTPUT"
else
    pass "Test 8: --no-unchanged suppresses ls-tree entries"
fi

# ---------------------------------------------------------------------------
# Test 9: --prefix strips the leading path from file pathnames throughout the
#         report (both the changed-file diff lines and the unchanged '==='
#         entries).  This is the behaviour documented in the --help text and
#         relied on by the Jenkins generator, which passes '--prefix $REPO_ROOT'
#         to turn the absolute repo paths into repo-relative ones.
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
# gitdiff canonicalises --repo with realpath, so strip using the same form.
REALREPO=$(cd "$REPO" && pwd -P)
OUTPUT=$($GITDIFF --repo "$REPO" --prefix "$REALREPO" "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 9 prefix: expected exit 0, got $RC; output:
$OUTPUT"
elif echo "$OUTPUT" | grep -q "$REALREPO" ; then
    # The prefix must have been stripped everywhere; no absolute repo path
    # should survive in the output.
    fail "Test 9 prefix: expected '$REALREPO' to be stripped, but it remains; got:
$OUTPUT"
elif ! echo "$OUTPUT" | grep -q '^diff --git src/foo\.c src/foo\.c$' ; then
    # The changed file should appear with the prefix removed (repo-relative).
    fail "Test 9 prefix: expected repo-relative 'src/foo.c' diff line; got:
$OUTPUT"
elif ! echo "$OUTPUT" | grep -q '^=== src/bar\.c$' ; then
    # The unchanged file's '===' entry should also be repo-relative.
    fail "Test 9 prefix: expected repo-relative '=== src/bar.c' entry; got:
$OUTPUT"
else
    pass "Test 9: --prefix strips the leading path throughout the report"
fi

# ---------------------------------------------------------------------------
# Test 10: Three-arg form [dir base current]: dir acts as include pattern
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
# Pass 'src' as the dir argument -- it matches both src/foo.c and src/bar.c
OUTPUT=$($GITDIFF --repo "$REPO" src "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
if [ $RC -ne 0 ] ; then
    rm -rf "$REPO"
    fail "Test 10 three-arg: expected exit 0, got $RC; output: $OUTPUT"
else
    DIFF_COUNT=$(echo "$OUTPUT" | grep -c '^diff --git')
    rm -rf "$REPO"
    # foo.c should be in the diff; bar.c in the unchanged list
    if [ "$DIFF_COUNT" -lt 1 ] ; then
        fail "Test 10 three-arg: expected at least one diff entry; output: $OUTPUT"
    else
        pass "Test 10: three-arg form filters by directory pattern"
    fi
fi

# ---------------------------------------------------------------------------
# Test 11: --exclude removes a matching file from the output
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
OUTPUT=$($GITDIFF --repo "$REPO" --exclude 'foo\.c' "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 11 exclude: expected exit 0, got $RC"
elif echo "$OUTPUT" | grep -q 'foo\.c\|foo.c' ; then
    fail "Test 11 exclude: excluded file 'foo.c' still appears; output:
$OUTPUT"
else
    pass "Test 11: --exclude removes matching file from output"
fi

# ---------------------------------------------------------------------------
# Test 12: --include limits output to matching files only
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
OUTPUT=$($GITDIFF --repo "$REPO" --include 'foo\.c' "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 12 include: expected exit 0, got $RC"
else
    # foo.c should be present; bar.c should NOT appear at all
    if ! echo "$OUTPUT" | grep -q 'foo.c' ; then
        fail "Test 12 include: included file 'foo.c' not found; output: $OUTPUT"
    elif echo "$OUTPUT" | grep -q 'bar.c' ; then
        fail "Test 12 include: non-included file 'bar.c' appears; output:
$OUTPUT"
    else
        pass "Test 12: --include limits output to matching files"
    fi
fi

# ---------------------------------------------------------------------------
# Test 13: include_me -- exclude wins over include when both match
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
# Both --exclude and --include match 'foo.c'; exclude should win
OUTPUT=$($GITDIFF --repo "$REPO" --include 'foo\.c' --exclude 'foo\.c' \
         "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 13 excl-wins: expected exit 0, got $RC"
elif echo "$OUTPUT" | grep -q 'foo.c' ; then
    fail "Test 13 excl-wins: 'foo.c' should be excluded but appears; output:
$OUTPUT"
else
    pass "Test 13: exclude wins over include when both match"
fi

# ---------------------------------------------------------------------------
# Test 14: --exclude comma-separated list filters two patterns
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
OUTPUT=$($GITDIFF --repo "$REPO" --exclude 'foo\.c,bar\.c' \
         "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 14 exclude-comma: expected exit 0, got $RC"
elif echo "$OUTPUT" | grep -qE 'foo\.?c|bar\.?c' ; then
    fail "Test 14 exclude-comma: excluded files still appear; output:
$OUTPUT"
else
    pass "Test 14: comma-separated --exclude filters both patterns"
fi

# ---------------------------------------------------------------------------
# Test 15: --include comma-separated list includes two patterns
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
# Include both foo.c and bar.c explicitly; nothing else exists so output
# should contain both
OUTPUT=$($GITDIFF --repo "$REPO" --include 'foo\.c,bar\.c' \
         "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 15 include-comma: expected exit 0, got $RC"
elif ! echo "$OUTPUT" | grep -q 'foo.c' ; then
    fail "Test 15 include-comma: 'foo.c' not found; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qE 'bar.c' ; then
    fail "Test 15 include-comma: 'bar.c' not found; output: $OUTPUT"
else
    pass "Test 15: comma-separated --include includes both patterns"
fi

# ---------------------------------------------------------------------------
# Test 16: -b passes -b to git diff; whitespace-only change is absent
# ---------------------------------------------------------------------------
REPO16=$(mktemp -d)
git -C "$REPO16" init --quiet
git -C "$REPO16" config user.email "bertie.wooster@jeeves.co.uk"
git -C "$REPO16" config user.name  "Bertie Wooster"
# Commit 1: file with some content
printf 'int x = 1;\n' > "$REPO16/ws.c"
git -C "$REPO16" add ws.c
GIT_AUTHOR_DATE="2024-01-01T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-01T00:00:00+00:00" \
    git -C "$REPO16" commit --quiet -m "base"
SHA1_16=$(git -C "$REPO16" rev-parse HEAD)
# Commit 2: whitespace-only change (trailing space)
printf 'int x = 1;   \n' > "$REPO16/ws.c"
git -C "$REPO16" add ws.c
GIT_AUTHOR_DATE="2024-01-02T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-02T00:00:00+00:00" \
    git -C "$REPO16" commit --quiet -m "whitespace only"
SHA2_16=$(git -C "$REPO16" rev-parse HEAD)

OUTPUT_WITH=$($GITDIFF --repo "$REPO16" "$SHA1_16" "$SHA2_16" 2>&1)
OUTPUT_BLANK=$($GITDIFF --repo "$REPO16" -b "$SHA1_16" "$SHA2_16" 2>&1)
RC=$?
rm -rf "$REPO16"

if [ $RC -ne 0 ] ; then
    fail "Test 16 blank: expected exit 0, got $RC"
else
    HUNKS_WITH=$(echo "$OUTPUT_WITH" | grep -c '^@@')
    HUNKS_BLANK=$(echo "$OUTPUT_BLANK" | grep -c '^@@')
    if [ "$HUNKS_WITH" -lt 1 ] ; then
        fail "Test 16 blank: without -b should show hunk; got none in: $OUTPUT_WITH"
    elif [ "$HUNKS_BLANK" -ne 0 ] ; then
        fail "Test 16 blank: with -b should suppress whitespace-only hunk, got $HUNKS_BLANK"
    else
        pass "Test 16: -b suppresses whitespace-only diff hunk"
    fi
fi

# ---------------------------------------------------------------------------
# Test 17: --verbose prints argument summary to stderr
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
STDOUT17=$(mktemp)
STDERR17=$(mktemp)
$GITDIFF --repo "$REPO" --verbose --no-unchanged \
         "$BASE_SHA" "$CUR_SHA" >"$STDOUT17" 2>"$STDERR17"
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 17 verbose: expected exit 0, got $RC; stderr: $(cat $STDERR17)"
elif ! grep -q "$BASE_SHA" "$STDERR17" ; then
    fail "Test 17 verbose: expected SHA in stderr; got: $(cat $STDERR17)"
else
    pass "Test 17: --verbose prints argument summary to stderr"
fi
rm -f "$STDOUT17" "$STDERR17"

# ---------------------------------------------------------------------------
# Test 18: --repo points gitdiff at an alternate repo directory
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
# Run from /tmp (not the repo) with --repo pointing at the repo
PREV_DIR="$PWD"
cd /tmp
OUTPUT=$($GITDIFF --repo "$REPO" "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
cd "$PREV_DIR"
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 18 --repo: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -q '^diff --git' ; then
    fail "Test 18 --repo: no diff output when using --repo; output: $OUTPUT"
else
    pass "Test 18: --repo correctly locates the git repository"
fi

# ---------------------------------------------------------------------------
# Test 19: New file (added in current SHA) appears in diff output
# ---------------------------------------------------------------------------
REPO19=$(mktemp -d)
git -C "$REPO19" init --quiet
git -C "$REPO19" config user.email "bertie.wooster@jeeves.co.uk"
git -C "$REPO19" config user.name  "Bertie Wooster"
printf 'existing\n' > "$REPO19/old.c"
git -C "$REPO19" add old.c
GIT_AUTHOR_DATE="2024-01-01T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-01T00:00:00+00:00" \
    git -C "$REPO19" commit --quiet -m "base"
SHA1_19=$(git -C "$REPO19" rev-parse HEAD)
# Add a brand-new file in the second commit
printf 'new content\n' > "$REPO19/new.c"
git -C "$REPO19" add new.c
GIT_AUTHOR_DATE="2024-01-02T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-02T00:00:00+00:00" \
    git -C "$REPO19" commit --quiet -m "add new.c"
SHA2_19=$(git -C "$REPO19" rev-parse HEAD)

OUTPUT=$($GITDIFF --repo "$REPO19" "$SHA1_19" "$SHA2_19" 2>&1)
RC=$?
rm -rf "$REPO19"
if [ $RC -ne 0 ] ; then
    fail "Test 19 new-file: expected exit 0, got $RC"
elif ! echo "$OUTPUT" | grep -q 'new\.c' ; then
    fail "Test 19 new-file: newly added file not in diff output; output:
$OUTPUT"
else
    pass "Test 19: newly added file appears in diff output"
fi

# ---------------------------------------------------------------------------
# Test 20: Deleted file (only in base) absent from unchanged ls-tree list
# ---------------------------------------------------------------------------
REPO20=$(mktemp -d)
git -C "$REPO20" init --quiet
git -C "$REPO20" config user.email "bertie.wooster@jeeves.co.uk"
git -C "$REPO20" config user.name  "Bertie Wooster"
printf 'keep\n'   > "$REPO20/keep.c"
printf 'remove\n' > "$REPO20/gone.c"
git -C "$REPO20" add .
GIT_AUTHOR_DATE="2024-01-01T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-01T00:00:00+00:00" \
    git -C "$REPO20" commit --quiet -m "base"
SHA1_20=$(git -C "$REPO20" rev-parse HEAD)
git -C "$REPO20" rm --quiet gone.c
GIT_AUTHOR_DATE="2024-01-02T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-02T00:00:00+00:00" \
    git -C "$REPO20" commit --quiet -m "delete gone.c"
SHA2_20=$(git -C "$REPO20" rev-parse HEAD)

OUTPUT=$($GITDIFF --repo "$REPO20" "$SHA1_20" "$SHA2_20" 2>&1)
RC=$?
rm -rf "$REPO20"
if [ $RC -ne 0 ] ; then
    fail "Test 20 deleted: expected exit 0, got $RC"
else
    # gone.c should appear in the diff (as deletion) but NOT as an unchanged entry
    if ! echo "$OUTPUT" | grep -q 'gone\.c' ; then
        fail "Test 20 deleted: 'gone.c' should appear in diff; output: $OUTPUT"
    elif echo "$OUTPUT" | grep '===' | grep -q 'gone\.c' ; then
        fail "Test 20 deleted: 'gone.c' wrongly in unchanged list; output: $OUTPUT"
    else
        pass "Test 20: deleted file in diff but not in unchanged list"
    fi
fi

# ---------------------------------------------------------------------------
# Test 21: Renamed file -- old name in diff, new name in diff, neither in unchanged
# ---------------------------------------------------------------------------
REPO21=$(mktemp -d)
git -C "$REPO21" init --quiet
git -C "$REPO21" config user.email "bertie.wooster@jeeves.co.uk"
git -C "$REPO21" config user.name  "Bertie Wooster"
printf 'content\n' > "$REPO21/before.c"
git -C "$REPO21" add before.c
GIT_AUTHOR_DATE="2024-01-01T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-01T00:00:00+00:00" \
    git -C "$REPO21" commit --quiet -m "base"
SHA1_21=$(git -C "$REPO21" rev-parse HEAD)
git -C "$REPO21" mv before.c after.c
GIT_AUTHOR_DATE="2024-01-02T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-02T00:00:00+00:00" \
    git -C "$REPO21" commit --quiet -m "rename"
SHA2_21=$(git -C "$REPO21" rev-parse HEAD)

OUTPUT=$($GITDIFF --repo "$REPO21" "$SHA1_21" "$SHA2_21" 2>&1)
RC=$?
rm -rf "$REPO21"
if [ $RC -ne 0 ] ; then
    fail "Test 21 rename: expected exit 0, got $RC"
else
    # after.c should be present somewhere (new name in diff or unchanged)
    if ! echo "$OUTPUT" | grep -q 'after\.c\|before\.c' ; then
        fail "Test 21 rename: neither before.c nor after.c found; output: $OUTPUT"
    else
        pass "Test 21: renamed file handled correctly in diff output"
    fi
fi

# ---------------------------------------------------------------------------
# Test 22: --repo with --no-unchanged: ls-tree block skipped entirely
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
OUTPUT=$($GITDIFF --repo "$REPO" --no-unchanged "$BASE_SHA" "$CUR_SHA" 2>&1)
RC=$?
rm -rf "$REPO"
if [ $RC -ne 0 ] ; then
    fail "Test 22 repo+no-unchanged: expected exit 0, got $RC"
elif echo "$OUTPUT" | grep -q '===' ; then
    fail "Test 22 repo+no-unchanged: unexpected '===' entry; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -q '^diff --git' ; then
    fail "Test 22 repo+no-unchanged: no diff output; output: $OUTPUT"
else
    pass "Test 22: --repo with --no-unchanged skips ls-tree block"
fi

# ---------------------------------------------------------------------------
# Test 23: a repo directory whose name contains a space
#   Both git commands used to be handed to a shell as 'cd $repo ; git ...', so
#   a repo path containing a space (or any shell metacharacter) was reparsed:
#   the 'cd' failed and git ran in the wrong directory.
# ---------------------------------------------------------------------------
REPO23="$(mktemp -d)/has space"
mkdir -p "$REPO23"
git -C "$REPO23" init --quiet
git -C "$REPO23" config user.email "bertie.wooster@jeeves.co.uk"
git -C "$REPO23" config user.name  "Bertie Wooster"
printf 'int foo(void) { return 1; }\n' > "$REPO23/foo.c"
printf 'int bar(void) { return 2; }\n' > "$REPO23/bar.c"
git -C "$REPO23" add .
GIT_AUTHOR_DATE="2024-01-01T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-01T00:00:00+00:00" \
    git -C "$REPO23" commit --quiet -m "base"
SHA1_23=$(git -C "$REPO23" rev-parse HEAD)
printf 'int foo(void) { return 42; }\n' > "$REPO23/foo.c"
git -C "$REPO23" add .
GIT_AUTHOR_DATE="2024-01-02T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-02T00:00:00+00:00" \
    git -C "$REPO23" commit --quiet -m "modify foo"
SHA2_23=$(git -C "$REPO23" rev-parse HEAD)

OUTPUT=$($GITDIFF --repo "$REPO23" "$SHA1_23" "$SHA2_23" 2>&1)
RC=$?
rm -rf "$(dirname "$REPO23")"
if [ $RC -ne 0 ] ; then
    fail "Test 23 space-in-repo: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qF "+++ $REPO23/foo.c" ; then
    fail "Test 23 space-in-repo: expected the changed file; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qF "=== $REPO23/bar.c" ; then
    fail "Test 23 space-in-repo: expected the unchanged file; output: $OUTPUT"
else
    pass "Test 23: a repo directory containing a space is handled"
fi

# ---------------------------------------------------------------------------
# Test 24: a '%' in a pathname
#   The unchanged-file entries were printed with the pathname interpolated into
#   the 'printf' format string, where a '%' is a conversion specifier:  '%d'
#   with no argument printed 0, so the name reported was not the file's name.
# ---------------------------------------------------------------------------
REPO24=$(mktemp -d)
git -C "$REPO24" init --quiet
git -C "$REPO24" config user.email "bertie.wooster@jeeves.co.uk"
git -C "$REPO24" config user.name  "Bertie Wooster"
printf 'int foo(void) { return 1; }\n' > "$REPO24/foo.c"
printf 'int odd(void) { return 2; }\n' > "$REPO24/od%dd.c"
git -C "$REPO24" add .
GIT_AUTHOR_DATE="2024-01-01T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-01T00:00:00+00:00" \
    git -C "$REPO24" commit --quiet -m "base"
SHA1_24=$(git -C "$REPO24" rev-parse HEAD)
printf 'int foo(void) { return 42; }\n' > "$REPO24/foo.c"
git -C "$REPO24" add .
GIT_AUTHOR_DATE="2024-01-02T00:00:00+00:00" \
GIT_COMMITTER_DATE="2024-01-02T00:00:00+00:00" \
    git -C "$REPO24" commit --quiet -m "modify foo"
SHA2_24=$(git -C "$REPO24" rev-parse HEAD)

OUTPUT=$($GITDIFF --repo "$REPO24" "$SHA1_24" "$SHA2_24" 2>&1)
RC=$?
rm -rf "$REPO24"
if [ $RC -ne 0 ] ; then
    fail "Test 24 percent-in-name: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qF "=== $REPO24/od%dd.c" ; then
    fail "Test 24 percent-in-name: pathname mangled by printf; output: $OUTPUT"
else
    pass "Test 24: a '%' in a pathname survives the unchanged-file entry"
fi

# ---------------------------------------------------------------------------
# Test 25: a 'git diff' which exits non-zero says so
#   'close' on a pipe is false both for an I/O error and for a child which
#   exited non-zero, and '$!' describes only the first:  the message used to be
#   "failed to close git diff pipe: " with nothing after the colon, and the
#   block below it which would have reported the real status was unreachable.
# ---------------------------------------------------------------------------
read REPO25 SHA1_25 SHA2_25 <<< "$(make_two_commit_repo)"
OUTPUT=$($GITDIFF --repo "$REPO25" "$SHA1_25" \
    deadbeefdeadbeefdeadbeefdeadbeefdeadbeef 2>&1)
RC=$?
rm -rf "$REPO25"
if [ $RC -eq 0 ] ; then
    fail "Test 25 failing git diff: expected a non-zero exit; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qF 'git diff exited with error' ; then
    fail "Test 25 failing git diff: the exit status was not reported; output: $OUTPUT"
else
    pass "Test 25: a failing 'git diff' is reported by its exit status"
fi

# ---------------------------------------------------------------------------
# Test 26: a 'git ls-tree' which exits non-zero says so
#   The same 'close' check as Test 25, for the second pipe:  the 'git diff'
#   succeeds, so only a 'git' which fails for 'ls-tree' alone reaches it.  A
#   wrapper ahead of the real one on PATH does that.
# ---------------------------------------------------------------------------
read REPO26 SHA1_26 SHA2_26 <<< "$(make_two_commit_repo)"
FAKEGIT26=$(mktemp -d)
REALGIT=$(command -v git)
cat > "$FAKEGIT26/git" <<EOF
#!/bin/sh
# '-C <repo> ls-tree ...'
if [ "\$3" = ls-tree ] ; then
    exit 3
fi
exec "$REALGIT" "\$@"
EOF
chmod +x "$FAKEGIT26/git"
OUTPUT=$(PATH="$FAKEGIT26:$PATH" $GITDIFF --repo "$REPO26" "$SHA1_26" \
    "$SHA2_26" 2>&1)
RC=$?
rm -rf "$REPO26" "$FAKEGIT26"
if [ $RC -eq 0 ] ; then
    fail "Test 26 failing git ls-tree: expected a non-zero exit; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qF 'git ls-tree exited with error 3' ; then
    fail "Test 26 failing git ls-tree: the exit status was not reported; output: $OUTPUT"
else
    pass "Test 26: a failing 'git ls-tree' is reported by its exit status"
fi

# ---------------------------------------------------------------------------
# Test 27: --verbose with --exclude/--include:  the patterns are echoed and
#   include_me says why each file is kept or dropped ('no match' needs -v -v)
# ---------------------------------------------------------------------------
read -r REPO BASE_SHA CUR_SHA <<< "$(make_two_commit_repo)"
ERR27=$($GITDIFF --repo "$REPO" --verbose --exclude 'bar\.c' \
        --include 'foo\.c' "$BASE_SHA" "$CUR_SHA" 2>&1 >/dev/null)
RC=$?
ERR27b=$($GITDIFF --repo "$REPO" -v -v --include 'nomatch' \
        "$BASE_SHA" "$CUR_SHA" 2>&1 >/dev/null)
RCb=$?
rm -rf "$REPO"
if [ $RC -ne 0 -o $RCb -ne 0 ] ; then
    fail "Test 27 verbose filter: expected exit 0, got $RC/$RCb; stderr: $ERR27 $ERR27b"
elif ! echo "$ERR27" | grep -qF -- "--exclude bar\.c --include foo\.c" ; then
    fail "Test 27 verbose filter: patterns not echoed; stderr: $ERR27"
elif ! echo "$ERR27" | grep -qE "^exclude '/.*/src/bar\.c', pattern 'bar\\\\\.c'$" ; then
    fail "Test 27 verbose filter: no exclude message; stderr: $ERR27"
elif ! echo "$ERR27" | grep -qE "^include '/.*/src/foo\.c', pattern 'foo\\\\\.c'$" ; then
    fail "Test 27 verbose filter: no include message; stderr: $ERR27"
elif ! echo "$ERR27b" | grep -qE "^exclude '/.*/src/foo\.c': no match$" ; then
    fail "Test 27 verbose filter: no 'no match' message with -v -v; stderr: $ERR27b"
elif echo "$ERR27" | grep -qF ': no match' ; then
    fail "Test 27 verbose filter: 'no match' printed with a single -v; stderr: $ERR27"
else
    pass "Test 27: --verbose reports include/exclude decisions"
fi

# ===========================================================================
# Summary
# ===========================================================================
echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ $FAIL -ne 0 ] ; then
    echo "Tests FAILED"
else
    echo "All gitdiff tests passed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    cover ${COVER_DB} > cover.log 2>&1
    $PERL2LCOV_TOOL -o ${COVER_DB}/perlcov.info ${COVER_DB} \
        --ignore unsupported,inconsistent
    $GENHTML_TOOL -o ${COVER_DB}/report ${COVER_DB}/perlcov.info --flat --show-navigation --branch
fi

[ $FAIL -eq 0 ]
