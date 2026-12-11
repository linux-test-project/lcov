#!/usr/bin/env bash
#
# Test suite for scripts/p4udiff
#
# p4udiff generates a unified diff between two Perforce changelists.
# All p4 sub-commands are intercepted by a fake 'p4' script placed at
# the front of PATH.  Each sub-command's output is controlled via env vars:
#
#   P4U_TOPDIR     - local sandbox directory (must exist; set per test)
#   P4U_BASE_CL    - base changelist number  (default 100)
#   P4U_CURR_CL    - current changelist number (default 200)
#   P4U_FILES_BASE - path to file with "p4 files @base" output
#   P4U_FILES_CURR - path to file with "p4 files @curr" output
#   P4U_FILES_SANDBOX - path to file with "p4 files" (no @CL) output
#   P4U_DIFF       - path to file with "p4 diff -du" output
#   P4U_PRINT      - path to file with "p4 print -q" output
#   P4U_OPENED     - path to file with "p4 opened" output
#   P4U_FSTAT_EXIT - exit code for "p4 fstat" (default 1)
#   P4U_FSTAT_OUT  - path to file with "p4 fstat" output.  Printed only if
#                    fstat was passed exactly one argument.
#   P4U_DEPOT      - depot path "p4 where" maps the sandbox to (default: the
#                    sandbox path itself, i.e. no rewriting)
#   P4U_ARGLOG     - if set, every fake-p4 call appends "<subcmd> <args>" to it
#
# Tests:
#   1.  --help exits 1 and prints usage
#   2.  Unknown option exits 1 and prints usage
#   3.  Two positional args (too few) exits 1
#   4.  Four positional args (too many) exits 1
#   5.  Basic modified file: diff output with timestamp stripped
#   6.  Unchanged file in union emits "p4 diff" + "===" entry
#   7.  --no-unchanged suppresses the "===" entry
#   8.  Deleted file (base only): p4 print content with "-" prefix
#   9.  Added file (curr only), non-local: p4 print content with "+" prefix
#  10.  Added file (curr only), local file exists: reads from local file
#  11.  --exclude removes matching file from all output
#  12.  --include limits output to matching files
#  13.  Exclude wins over include when both match same file
#  14.  Comma-separated --exclude filters multiple patterns
#  15.  Comma-separated --include limits to multiple patterns
#  16.  -b is forwarded to "p4 diff" as "-dub" (and "-du" without it)
#  17.  curr_changelist="sandbox": p4 opened overlays curr file list
#  18.  Binary type file skipped (not text/symlink)
#  19.  Base file with "delete" action, not in curr: skipped silently
#  20.  Duplicate depot path in p4 files output: warning, second ignored
#  21.  Timestamp on "---" line stripped before path extraction
#  22.  File in diff but excluded: skip=1, no --- / +++ / hunk output
#  23.  A depot path containing regexp metacharacters is mapped to the sandbox
#  24.  A '%' in a pathname survives the report unchanged
#  25.  A label (not a number) as base/current changelist appears in "index"
#  26.  A failing "p4 diff" is reported as such, and names that command
#  27.  A sandbox directory whose name contains a space
#  28.  A file which is in the 'p4 diff' output but excluded by --exclude or
#       not matched by --include is dropped silently (it used to be fatal)
#  29.  curr_changelist="sandbox":  a file opened for add in the default
#       changelist is reported as added (it used to be dropped); a line which
#       is not a file description is ignored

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

P4UDIFF="$SCRIPT_DIR/p4udiff"
if [ ! -x "$P4UDIFF" ] ; then
    echo "p4udiff script not found at '$P4UDIFF'" >&2
    exit 1
fi
[ -n "$COVER" ] && P4UDIFF="$COVER $P4UDIFF"

PASS=0
FAIL=0

pass() { echo "PASS: $1" ; ((PASS++)) ; }
fail() { echo "FAIL: $1" ; ((FAIL++)) ; if [ "$KEEP_GOING" != 1 ] ; then exit 1 ; fi ; }

# ---------------------------------------------------------------------------
# Install fake p4 at front of PATH
# ---------------------------------------------------------------------------
MOCKDIR=$(mktemp -d)
TOPDIR=$(mktemp -d)         # shared sandbox directory for most tests
trap 'rm -rf "$MOCKDIR" "$TOPDIR"' EXIT

export P4U_TOPDIR="$TOPDIR"
export P4U_BASE_CL=100
export P4U_CURR_CL=200

cat > "$MOCKDIR/p4" << 'FAKEP4'
#!/usr/bin/env bash
# Fake p4 for p4udiff testing.
SUBCMD="$1"; shift
if [ -n "${P4U_ARGLOG:-}" ] ; then
    echo "$SUBCMD $*" >> "$P4U_ARGLOG"
fi
case "$SUBCMD" in
    where)
        # Return depot/workspace/sandbox triple with /... suffix so the script
        # strips them and gets: depot_path=$P4U_DEPOT sandbox_path=$P4U_TOPDIR.
        # The depot path defaults to the sandbox path - i.e. no rewriting.
        echo "${P4U_DEPOT:-$P4U_TOPDIR}/... /workspace/test ${P4U_TOPDIR}/..."
        ;;
    files)
        # $1 is the path arg (e.g. /tmp/dir/...@100 or /tmp/dir/...)
        if [[ "$1" == *"@${P4U_BASE_CL:-100}" ]]; then
            [ -n "${P4U_FILES_BASE:-}" ] && cat "${P4U_FILES_BASE}"
        elif [[ "$1" == *"@${P4U_CURR_CL:-200}" ]]; then
            [ -n "${P4U_FILES_CURR:-}" ] && cat "${P4U_FILES_CURR}"
        else
            [ -n "${P4U_FILES_SANDBOX:-}" ] && cat "${P4U_FILES_SANDBOX}"
        fi
        ;;
    fstat)
        # only answer if the pathname arrived as a single argument
        if [ $# -eq 1 ] && [ -n "${P4U_FSTAT_OUT:-}" ] ; then
            cat "${P4U_FSTAT_OUT}"
        fi
        exit "${P4U_FSTAT_EXIT:-1}"
        ;;
    opened)
        [ -n "${P4U_OPENED:-}" ] && cat "${P4U_OPENED}"
        ;;
    diff)
        [ -n "${P4U_DIFF:-}" ] && cat "${P4U_DIFF}"
        exit "${P4U_DIFF_EXIT:-0}"
        ;;
    print)
        [ -n "${P4U_PRINT:-}" ] && cat "${P4U_PRINT}"
        ;;
    *)
        exit 1
        ;;
esac
exit 0
FAKEP4
chmod +x "$MOCKDIR/p4"
export PATH="$MOCKDIR:$PATH"

# ---------------------------------------------------------------------------
# Helper: create a temp file from stdin, print its path
# ---------------------------------------------------------------------------
mk_tmpfile() { local f; f=$(mktemp); cat > "$f"; echo "$f"; }

# ---------------------------------------------------------------------------
# Helper: run p4udiff, capture OUTPUT and RC
# ---------------------------------------------------------------------------
run_p4udiff() {
    OUTPUT=$($P4UDIFF "$@" 2>&1)
    RC=$?
}

# ===========================================================================
# Tests 1-4: Argument validation
# ===========================================================================

# ---------------------------------------------------------------------------
# Test 1: --help exits 1 and prints usage
# ---------------------------------------------------------------------------
run_p4udiff --help "$TOPDIR" 100 200
if [ $RC -ne 1 ] ; then
    fail "Test 1 --help: expected exit 1, got $RC"
elif ! echo "$OUTPUT" | grep -qi 'usage' ; then
    fail "Test 1 --help: usage not in output; got: $OUTPUT"
else
    pass "Test 1: --help exits 1 and prints usage"
fi

# ---------------------------------------------------------------------------
# Test 2: Unknown option exits 1 and prints usage
# ---------------------------------------------------------------------------
run_p4udiff --no-such-option "$TOPDIR" 100 200
if [ $RC -ne 1 ] ; then
    fail "Test 2 bad-option: expected exit 1, got $RC"
elif ! echo "$OUTPUT" | grep -qi 'usage' ; then
    fail "Test 2 bad-option: usage not in output"
else
    pass "Test 2: unknown option rejected with usage"
fi

# ---------------------------------------------------------------------------
# Test 3: Two positional args (too few) exits 1
# ---------------------------------------------------------------------------
run_p4udiff "$TOPDIR" 100
if [ $RC -ne 1 ] ; then
    fail "Test 3 two-args: expected exit 1, got $RC"
else
    pass "Test 3: two positional args rejected"
fi

# ---------------------------------------------------------------------------
# Test 4: Four positional args (too many) exits 1
# ---------------------------------------------------------------------------
run_p4udiff "$TOPDIR" 100 200 extra
if [ $RC -ne 1 ] ; then
    fail "Test 4 four-args: expected exit 1, got $RC"
else
    pass "Test 4: four positional args rejected"
fi

# ===========================================================================
# Tests 5-22: Functional tests
# ===========================================================================

# ---------------------------------------------------------------------------
# Test 5: Basic modified file -- timestamp on --- stripped, diff output correct
#
# Setup: foo.c in base (edit@100) and curr (edit@200).
# The union loop will NOT emit foo.c (--- processing removes it from %union).
# Output: stripped --- / +++ lines plus the hunk.
# ---------------------------------------------------------------------------
FB5=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
EOF
)
FC5=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
EOF
)
# Diff has a timestamp on the --- line (must be stripped)
FD5=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c	2024-01-15 10:00:00.000 +0000" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old line" \
    "+new line" > "$FD5"

export P4U_FILES_BASE="$FB5"
export P4U_FILES_CURR="$FC5"
export P4U_DIFF="$FD5"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB5" "$FC5" "$FD5"

if [ $RC -ne 0 ] ; then
    fail "Test 5 basic-diff: expected exit 0, got $RC; output: $OUTPUT"
else
    L1=$(echo "$OUTPUT" | head -1)
    L2=$(echo "$OUTPUT" | sed -n '2p')
    L3=$(echo "$OUTPUT" | sed -n '3p')
    OK=1
    # --- line must NOT have the timestamp
    [ "$L1" = "--- $TOPDIR/foo.c" ] || OK=0
    [ "$L2" = "+++ $TOPDIR/foo.c" ] || OK=0
    [ "$L3" = "@@ -1 +1 @@"        ] || OK=0
    [ $OK -eq 1 ] && pass "Test 5: basic diff with timestamp stripped" ||
        fail "Test 5 basic-diff: unexpected output:
$OUTPUT"
fi

# ---------------------------------------------------------------------------
# Test 6: Unchanged file -- emits "p4 diff ...#rev name" + "=== name" line
#
# Setup: foo.c changed (in diff), bar.c unchanged (not in diff).
# bar.c stays in %union with value 1 -> union loop emits === entry.
# ---------------------------------------------------------------------------
FB6=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
$TOPDIR/bar.c#3 - edit change 100 (text)
EOF
)
FC6=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
$TOPDIR/bar.c#3 - edit change 200 (text)
EOF
)
FD6=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" > "$FD6"

export P4U_FILES_BASE="$FB6"
export P4U_FILES_CURR="$FC6"
export P4U_DIFF="$FD6"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB6" "$FC6" "$FD6"

if [ $RC -ne 0 ] ; then
    fail "Test 6 unchanged: expected exit 0, got $RC; output: $OUTPUT"
else
    if ! echo "$OUTPUT" | grep -qF -- "=== $TOPDIR/bar.c" ; then
        fail "Test 6 unchanged: expected '=== $TOPDIR/bar.c'; output:
$OUTPUT"
    elif ! echo "$OUTPUT" | grep -q "p4 diff $TOPDIR/bar.c#3" ; then
        fail "Test 6 unchanged: expected 'p4 diff' line for bar.c; output:
$OUTPUT"
    else
        pass "Test 6: unchanged file emits p4-diff header and === entry"
    fi
fi

# ---------------------------------------------------------------------------
# Test 7: --no-unchanged suppresses the === entry for unchanged file
# ---------------------------------------------------------------------------
FB7=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
$TOPDIR/bar.c#3 - edit change 100 (text)
EOF
)
FC7=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
$TOPDIR/bar.c#3 - edit change 200 (text)
EOF
)
FD7=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" > "$FD7"

export P4U_FILES_BASE="$FB7"
export P4U_FILES_CURR="$FC7"
export P4U_DIFF="$FD7"
unset P4U_PRINT P4U_OPENED

run_p4udiff --no-unchanged "$TOPDIR" 100 200
rm -f "$FB7" "$FC7" "$FD7"

if [ $RC -ne 0 ] ; then
    fail "Test 7 no-unchanged: expected exit 0, got $RC"
elif echo "$OUTPUT" | grep -qF '===' ; then
    fail "Test 7 no-unchanged: unexpected === entry; output: $OUTPUT"
else
    pass "Test 7: --no-unchanged suppresses === entry"
fi

# ---------------------------------------------------------------------------
# Test 8: Deleted file (in base, absent from curr)
#   union{f}==0 -> emits p4-diff header, index, --- file, +++ /dev/null,
#   @@ hunk with "-" prefixed lines from p4 print
# ---------------------------------------------------------------------------
FB8=$(mk_tmpfile << EOF
$TOPDIR/gone.c#2 - edit change 100 (text)
EOF
)
# curr: empty (file deleted)
FC8=$(mk_tmpfile << EOF
EOF
)
# diff: empty (no diff output for deleted file; handled by union loop)
FD8=$(mk_tmpfile << EOF
EOF
)
# p4 print output for gone.c#2
FP8=$(mk_tmpfile << EOF
line one
line two
EOF
)

export P4U_FILES_BASE="$FB8"
export P4U_FILES_CURR="$FC8"
export P4U_DIFF="$FD8"
export P4U_PRINT="$FP8"
unset P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB8" "$FC8" "$FD8" "$FP8"

if [ $RC -ne 0 ] ; then
    fail "Test 8 deleted: expected exit 0, got $RC; output: $OUTPUT"
else
    OK=1
    echo "$OUTPUT" | grep -qF -- "--- $TOPDIR/gone.c"  || OK=0
    echo "$OUTPUT" | grep -qF -- "+++ /dev/null"        || OK=0
    echo "$OUTPUT" | grep -qF -- "@@ -1,2 +0,0 @@"      || OK=0
    echo "$OUTPUT" | grep -qF -- "-line one"            || OK=0
    echo "$OUTPUT" | grep -qF -- "-line two"            || OK=0
    [ $OK -eq 1 ] && pass "Test 8: deleted file emits --- file +++ /dev/null with - prefixed content" ||
        fail "Test 8 deleted: unexpected output:
$OUTPUT"
fi
unset P4U_PRINT

# ---------------------------------------------------------------------------
# Test 9: Added file (in curr, absent from base) -- reads from p4 print
#   union{f}==2 -> "new file mode", index, --- /dev/null, +++ file,
#   @@ hunk with "+" prefixed lines from p4 print
# ---------------------------------------------------------------------------
# base: empty
FB9=$(mk_tmpfile << EOF
EOF
)
FC9=$(mk_tmpfile << EOF
$TOPDIR/new.c#1 - add change 200 (text)
EOF
)
FD9=$(mk_tmpfile << EOF
EOF
)
FP9=$(mk_tmpfile << EOF
int main(void) { return 0; }
EOF
)

export P4U_FILES_BASE="$FB9"
export P4U_FILES_CURR="$FC9"
export P4U_DIFF="$FD9"
export P4U_PRINT="$FP9"
unset P4U_OPENED

# new.c must NOT exist locally so p4udiff falls through to p4 print path
run_p4udiff "$TOPDIR" 100 200
rm -f "$FB9" "$FC9" "$FD9" "$FP9"

if [ $RC -ne 0 ] ; then
    fail "Test 9 added-p4print: expected exit 0, got $RC; output: $OUTPUT"
else
    OK=1
    echo "$OUTPUT" | grep -qF -- "new file mode"                  || OK=0
    echo "$OUTPUT" | grep -qF -- "--- /dev/null"                  || OK=0
    echo "$OUTPUT" | grep -qF -- "+++ $TOPDIR/new.c"              || OK=0
    echo "$OUTPUT" | grep -qF -- "@@ -0,0 +1,1 @@"                || OK=0
    echo "$OUTPUT" | grep -qF -- "+int main(void) { return 0; }" || OK=0
    [ $OK -eq 1 ] && pass "Test 9: added file emits new-file-mode + p4-print content" ||
        fail "Test 9 added-p4print: unexpected output:
$OUTPUT"
fi
unset P4U_PRINT

# ---------------------------------------------------------------------------
# Test 10: Added file, local file exists -- reads from local file (not p4 print)
# ---------------------------------------------------------------------------
LOCAL10="$TOPDIR/local_new.c"
printf 'local content line\n' > "$LOCAL10"

FB10=$(mk_tmpfile << EOF
EOF
)
FC10=$(mk_tmpfile << EOF
$TOPDIR/local_new.c#1 - add change 200 (text)
EOF
)
FD10=$(mk_tmpfile << EOF
EOF
)

export P4U_FILES_BASE="$FB10"
export P4U_FILES_CURR="$FC10"
export P4U_DIFF="$FD10"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB10" "$FC10" "$FD10" "$LOCAL10"

if [ $RC -ne 0 ] ; then
    fail "Test 10 added-local: expected exit 0, got $RC; output: $OUTPUT"
else
    if ! echo "$OUTPUT" | grep -qF -- "+local content line" ; then
        fail "Test 10 added-local: expected '+local content line'; output:
$OUTPUT"
    else
        pass "Test 10: added local file read from filesystem not p4 print"
    fi
fi

# ---------------------------------------------------------------------------
# Test 11: --exclude removes matching file from all output
# ---------------------------------------------------------------------------
FB11=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
$TOPDIR/secret.c#1 - edit change 100 (text)
EOF
)
FC11=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
$TOPDIR/secret.c#2 - edit change 200 (text)
EOF
)
FD11=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" > "$FD11"

export P4U_FILES_BASE="$FB11"
export P4U_FILES_CURR="$FC11"
export P4U_DIFF="$FD11"
unset P4U_PRINT P4U_OPENED

run_p4udiff --exclude 'secret\.c' "$TOPDIR" 100 200
rm -f "$FB11" "$FC11" "$FD11"

if [ $RC -ne 0 ] ; then
    fail "Test 11 exclude: expected exit 0, got $RC"
elif echo "$OUTPUT" | grep -q 'secret\.c\|secret.c' ; then
    fail "Test 11 exclude: excluded 'secret.c' still appears; output:
$OUTPUT"
else
    pass "Test 11: --exclude removes matching file from all output"
fi

# ---------------------------------------------------------------------------
# Test 12: --include limits output to matching files only
# ---------------------------------------------------------------------------
FB12=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
$TOPDIR/bar.c#1 - edit change 100 (text)
EOF
)
FC12=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
$TOPDIR/bar.c#1 - edit change 200 (text)
EOF
)
FD12=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" > "$FD12"

export P4U_FILES_BASE="$FB12"
export P4U_FILES_CURR="$FC12"
export P4U_DIFF="$FD12"
unset P4U_PRINT P4U_OPENED

run_p4udiff --include 'foo\.c' "$TOPDIR" 100 200
rm -f "$FB12" "$FC12" "$FD12"

if [ $RC -ne 0 ] ; then
    fail "Test 12 include: expected exit 0, got $RC"
else
    if ! echo "$OUTPUT" | grep -q 'foo.c' ; then
        fail "Test 12 include: 'foo.c' not found; output: $OUTPUT"
    elif echo "$OUTPUT" | grep -q 'bar.c' ; then
        fail "Test 12 include: non-included 'bar.c' appears; output:
$OUTPUT"
    else
        pass "Test 12: --include limits output to matching files"
    fi
fi

# ---------------------------------------------------------------------------
# Test 13: Exclude wins over include when both match same file
# ---------------------------------------------------------------------------
FB13=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
$TOPDIR/bar.c#1 - edit change 100 (text)
EOF
)
FC13=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
$TOPDIR/bar.c#2 - edit change 200 (text)
EOF
)
# diff only shows bar.c; foo.c is excluded so it must not appear in union
# and therefore not in the diff output either
FD13=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/bar.c" \
    "+++ $TOPDIR/bar.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" > "$FD13"

export P4U_FILES_BASE="$FB13"
export P4U_FILES_CURR="$FC13"
export P4U_DIFF="$FD13"
unset P4U_PRINT P4U_OPENED

# --include '\.c' matches both; --exclude 'foo\.c' matches only foo.c -> exclude wins for foo.c
run_p4udiff --include '\.c' --exclude 'foo\.c' "$TOPDIR" 100 200
rm -f "$FB13" "$FC13" "$FD13"

if [ $RC -ne 0 ] ; then
    fail "Test 13 excl-wins: expected exit 0, got $RC; output: $OUTPUT"
elif echo "$OUTPUT" | grep -q 'foo.c' ; then
    fail "Test 13 excl-wins: foo.c should be excluded; output: $OUTPUT"
else
    pass "Test 13: exclude wins over include when both match"
fi

# ---------------------------------------------------------------------------
# Test 14: Comma-separated --exclude filters both patterns
# ---------------------------------------------------------------------------
FB14=$(mk_tmpfile << EOF
$TOPDIR/alpha.c#1 - edit change 100 (text)
$TOPDIR/beta.c#1 - edit change 100 (text)
$TOPDIR/keep.c#1 - edit change 100 (text)
EOF
)
FC14=$(mk_tmpfile << EOF
$TOPDIR/alpha.c#2 - edit change 200 (text)
$TOPDIR/beta.c#2 - edit change 200 (text)
$TOPDIR/keep.c#2 - edit change 200 (text)
EOF
)
FD14=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/keep.c" \
    "+++ $TOPDIR/keep.c" \
    "@@ -1 +1 @@" \
    "-x" \
    "+y" > "$FD14"

export P4U_FILES_BASE="$FB14"
export P4U_FILES_CURR="$FC14"
export P4U_DIFF="$FD14"
unset P4U_PRINT P4U_OPENED

run_p4udiff --exclude 'alpha\.c,beta\.c' "$TOPDIR" 100 200
rm -f "$FB14" "$FC14" "$FD14"

if [ $RC -ne 0 ] ; then
    fail "Test 14 exclude-comma: expected exit 0, got $RC"
elif echo "$OUTPUT" | grep -qE 'alpha\.?c|beta\.?c' ; then
    fail "Test 14 exclude-comma: excluded files still appear; output:
$OUTPUT"
elif ! echo "$OUTPUT" | grep -q 'keep.c' ; then
    fail "Test 14 exclude-comma: non-excluded 'keep.c' missing; output: $OUTPUT"
else
    pass "Test 14: comma-separated --exclude filters both patterns"
fi

# ---------------------------------------------------------------------------
# Test 15: Comma-separated --include limits to both patterns
# ---------------------------------------------------------------------------
FB15=$(mk_tmpfile << EOF
$TOPDIR/alpha.c#1 - edit change 100 (text)
$TOPDIR/beta.c#1 - edit change 100 (text)
$TOPDIR/other.c#1 - edit change 100 (text)
EOF
)
FC15=$(mk_tmpfile << EOF
$TOPDIR/alpha.c#2 - edit change 200 (text)
$TOPDIR/beta.c#2 - edit change 200 (text)
$TOPDIR/other.c#2 - edit change 200 (text)
EOF
)
FD15=$(mktemp)
# diff only touches alpha and beta; other is unchanged
printf '%s\n' \
    "--- $TOPDIR/alpha.c" \
    "+++ $TOPDIR/alpha.c" \
    "@@ -1 +1 @@" \
    "-a" \
    "+A" \
    "--- $TOPDIR/beta.c" \
    "+++ $TOPDIR/beta.c" \
    "@@ -1 +1 @@" \
    "-b" \
    "+B" > "$FD15"

export P4U_FILES_BASE="$FB15"
export P4U_FILES_CURR="$FC15"
export P4U_DIFF="$FD15"
unset P4U_PRINT P4U_OPENED

run_p4udiff --include 'alpha\.c,beta\.c' "$TOPDIR" 100 200
rm -f "$FB15" "$FC15" "$FD15"

if [ $RC -ne 0 ] ; then
    fail "Test 15 include-comma: expected exit 0, got $RC"
elif ! echo "$OUTPUT" | grep -q 'alpha.c' ; then
    fail "Test 15 include-comma: 'alpha.c' not found; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -q 'beta.c' ; then
    fail "Test 15 include-comma: 'beta.c' not found; output: $OUTPUT"
elif echo "$OUTPUT" | grep -q 'other.c' ; then
    fail "Test 15 include-comma: non-included 'other.c' appears; output:
$OUTPUT"
else
    pass "Test 15: comma-separated --include limits to both patterns"
fi

# ---------------------------------------------------------------------------
# Test 16: -b is forwarded to "p4 diff"
#   '-b' means 'ignore whitespace changes', which only p4 can do:  the flag was
#   parsed and then never used, so the option did nothing at all.
# ---------------------------------------------------------------------------
FB16=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
EOF
)
FC16=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
EOF
)
FD16=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" > "$FD16"

export P4U_FILES_BASE="$FB16"
export P4U_FILES_CURR="$FC16"
export P4U_DIFF="$FD16"
unset P4U_PRINT P4U_OPENED

export P4U_ARGLOG=$(mktemp)
run_p4udiff -b "$TOPDIR" 100 200
DIFFARGS_B=$(grep '^diff ' "$P4U_ARGLOG")
: > "$P4U_ARGLOG"
run_p4udiff "$TOPDIR" 100 200
DIFFARGS=$(grep '^diff ' "$P4U_ARGLOG")
rm -f "$FB16" "$FC16" "$FD16" "$P4U_ARGLOG"
unset P4U_ARGLOG

if [ $RC -ne 0 ] ; then
    fail "Test 16 -b: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qF -- "--- $TOPDIR/foo.c" ; then
    fail "Test 16 -b: expected diff output; got: $OUTPUT"
elif [ "$DIFFARGS_B" != "diff -dub $TOPDIR/...@100 $TOPDIR/...@200" ] ; then
    fail "Test 16 -b: '-b' not forwarded to p4 diff: '$DIFFARGS_B'"
elif [ "$DIFFARGS" != "diff -du $TOPDIR/...@100 $TOPDIR/...@200" ] ; then
    fail "Test 16 -b: unexpected default p4 diff arguments: '$DIFFARGS'"
else
    pass "Test 16: -b is forwarded to 'p4 diff' as '-dub'"
fi

# ---------------------------------------------------------------------------
# Test 17: curr_changelist="sandbox" -- p4 opened overlays curr file list
#   Base: foo.c#1 (edit@100)
#   Curr (workspace, no @CL): foo.c#1 (edit@100) -- same revision present
#   Opened: foo.c opened for edit (overrides curr entry)
#   Diff (no curr CL in cmd): shows the change
# ---------------------------------------------------------------------------
FB17=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
EOF
)
# For sandbox curr, no @CL -- returns current workspace files
FS17=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
EOF
)
# p4 opened entry (overwrite=1, so it overrides the curr entry)
FO17=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 101 (text)
EOF
)
FD17=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-sandbox old" \
    "+sandbox new" > "$FD17"

export P4U_FILES_BASE="$FB17"
export P4U_FILES_SANDBOX="$FS17"
export P4U_OPENED="$FO17"
export P4U_DIFF="$FD17"
unset P4U_FILES_CURR P4U_PRINT

run_p4udiff "$TOPDIR" 100 sandbox
rm -f "$FB17" "$FS17" "$FO17" "$FD17"
unset P4U_FILES_SANDBOX P4U_OPENED

if [ $RC -ne 0 ] ; then
    fail "Test 17 sandbox: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qF -- "--- $TOPDIR/foo.c" ; then
    fail "Test 17 sandbox: expected diff output; got: $OUTPUT"
else
    pass "Test 17: sandbox changelist path -- p4 opened overlays curr list"
fi

# ---------------------------------------------------------------------------
# Test 18: Binary type file skipped (P4FileList::append skips binary)
# ---------------------------------------------------------------------------
FB18=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
$TOPDIR/image.png#1 - edit change 100 (binary)
EOF
)
FC18=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
$TOPDIR/image.png#2 - edit change 200 (binary)
EOF
)
FD18=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" > "$FD18"

export P4U_FILES_BASE="$FB18"
export P4U_FILES_CURR="$FC18"
export P4U_DIFF="$FD18"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB18" "$FC18" "$FD18"

if [ $RC -ne 0 ] ; then
    fail "Test 18 binary: expected exit 0, got $RC; output: $OUTPUT"
elif echo "$OUTPUT" | grep -q 'image\.png\|image.png' ; then
    fail "Test 18 binary: binary file should be skipped; output:
$OUTPUT"
else
    pass "Test 18: binary type file skipped from file lists"
fi

# ---------------------------------------------------------------------------
# Test 19: Base file with "delete" action, not in curr -- skipped silently
#   The union loop condition: action =~ /delete/ && !(defined(c) && c->action !~ /delete/)
#   When base is delete and curr is absent -> skip (remove from curr, continue)
# ---------------------------------------------------------------------------
FB19=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
$TOPDIR/gone.c#5 - delete change 100 (text)
EOF
)
FC19=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
EOF
)
FD19=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" > "$FD19"

export P4U_FILES_BASE="$FB19"
export P4U_FILES_CURR="$FC19"
export P4U_DIFF="$FD19"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB19" "$FC19" "$FD19"

if [ $RC -ne 0 ] ; then
    fail "Test 19 base-delete: expected exit 0, got $RC; output: $OUTPUT"
elif echo "$OUTPUT" | grep -q 'gone.c' ; then
    fail "Test 19 base-delete: base-deleted file appears in output; output:
$OUTPUT"
else
    pass "Test 19: base file with delete action silently skipped"
fi

# ---------------------------------------------------------------------------
# Test 20: Duplicate depot path in p4 files output -- warning, second ignored
# ---------------------------------------------------------------------------
FB20=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
$TOPDIR/foo.c#2 - edit change 100 (text)
EOF
)
FC20=$(mk_tmpfile << EOF
$TOPDIR/foo.c#3 - edit change 200 (text)
EOF
)
FD20=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" > "$FD20"

export P4U_FILES_BASE="$FB20"
export P4U_FILES_CURR="$FC20"
export P4U_DIFF="$FD20"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB20" "$FC20" "$FD20"

if [ $RC -ne 0 ] ; then
    fail "Test 20 duplicate: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qi 'WARNING\|warning\|skipping' ; then
    fail "Test 20 duplicate: expected warning about duplicate path; output:
$OUTPUT"
else
    pass "Test 20: duplicate depot path produces warning and second is ignored"
fi

# ---------------------------------------------------------------------------
# Test 21: Timestamp with sub-second and timezone on --- stripped correctly
#   "--- file  2024-01-15 10:00:00.123 -0800" -> "--- file"
# ---------------------------------------------------------------------------
FB21=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
EOF
)
FC21=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
EOF
)
FD21=$(mktemp)
# Both --- and +++ have timestamps separated by a tab (real p4 diff format).
# The script strips \s+<timestamp> from the end, leaving a clean path.
# Use echo to avoid shell printf treating "---" as flags.
echo "--- $TOPDIR/foo.c	2024-01-15 10:00:00.123 -0800" > "$FD21"
echo "+++ $TOPDIR/foo.c	2024-01-15 10:00:01.456 -0800" >> "$FD21"
echo "@@ -1 +1 @@"  >> "$FD21"
echo "-old"         >> "$FD21"
echo "+new"         >> "$FD21"

export P4U_FILES_BASE="$FB21"
export P4U_FILES_CURR="$FC21"
export P4U_DIFF="$FD21"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB21" "$FC21" "$FD21"

if [ $RC -ne 0 ] ; then
    fail "Test 21 timestamp-strip: expected exit 0, got $RC; output: $OUTPUT"
else
    L1=$(echo "$OUTPUT" | head -1)
    L2=$(echo "$OUTPUT" | sed -n '2p')
    if [ "$L1" != "--- $TOPDIR/foo.c" ] ; then
        fail "Test 21 timestamp-strip: --- still has timestamp: '$L1'"
    elif [ "$L2" != "+++ $TOPDIR/foo.c" ] ; then
        fail "Test 21 timestamp-strip: +++ still has timestamp: '$L2'"
    else
        pass "Test 21: sub-second + timezone timestamp stripped from --- and +++"
    fi
fi

# ---------------------------------------------------------------------------
# Test 22: Base file with "delete" action but curr has it as "edit" -- the
#   condition (base->action =~ /delete/ && !(defined(c) && c->action !~ /delete/))
#   is FALSE when curr exists and is not delete -> file treated normally in union.
#   Result: foo.c should appear as modified (diff shows change), not silently skipped.
# ---------------------------------------------------------------------------
FB22=$(mk_tmpfile << EOF
$TOPDIR/foo.c#4 - delete change 100 (text)
EOF
)
# curr re-adds it as an edit (branch from delete)
FC22=$(mk_tmpfile << EOF
$TOPDIR/foo.c#5 - edit change 200 (text)
EOF
)
FD22=$(mktemp)
echo "--- $TOPDIR/foo.c" > "$FD22"
echo "+++ $TOPDIR/foo.c" >> "$FD22"
echo "@@ -1 +1 @@"        >> "$FD22"
echo "-deleted content"   >> "$FD22"
echo "+restored content"  >> "$FD22"

export P4U_FILES_BASE="$FB22"
export P4U_FILES_CURR="$FC22"
export P4U_DIFF="$FD22"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB22" "$FC22" "$FD22"

if [ $RC -ne 0 ] ; then
    fail "Test 22 delete-then-edit: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -q 'foo.c' ; then
    fail "Test 22 delete-then-edit: expected foo.c in output (delete+curr-edit); output: $OUTPUT"
else
    pass "Test 22: base-delete + curr-edit: file not skipped, appears in diff output"
fi

# ---------------------------------------------------------------------------
# Test 23: a depot path which contains regexp metacharacters
#   The depot->sandbox rewrite is a pathname substitution, so the depot path
#   has to be matched literally:  unescaped, the '+' in '//depot/a+b' asks for
#   a repeated 'a', which matches nothing - and every reported pathname stayed
#   in depot syntax, naming a file which is nowhere on disk.
# ---------------------------------------------------------------------------
export P4U_DEPOT='//depot/a+b'
FB23=$(mk_tmpfile << EOF
//depot/a+b/foo.c#1 - edit change 100 (text)
EOF
)
FC23=$(mk_tmpfile << EOF
//depot/a+b/foo.c#1 - edit change 200 (text)
EOF
)
FD23=$(mktemp)      # empty:  foo.c is at the same rev, so it is 'unchanged'

export P4U_FILES_BASE="$FB23"
export P4U_FILES_CURR="$FC23"
export P4U_DIFF="$FD23"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB23" "$FC23" "$FD23"
unset P4U_DEPOT

if [ $RC -ne 0 ] ; then
    fail "Test 23 depot-metachar: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qF "=== $TOPDIR/foo.c" ; then
    fail "Test 23 depot-metachar: depot path not mapped to the sandbox; got:
$OUTPUT"
else
    pass "Test 23: a depot path containing '+' is mapped to the sandbox path"
fi

# ---------------------------------------------------------------------------
# Test 24: a '%' in a pathname
#   The pathnames used to be interpolated into the 'printf' format string, so a
#   '%' in one of them was read as a conversion specifier:  '%d' consumed the
#   argument meant for a later field, and the name printed was not the name of
#   the file.
# ---------------------------------------------------------------------------
FB24=$(mk_tmpfile << EOF
$TOPDIR/od%dd.c#7 - edit change 100 (text)
EOF
)
FC24=$(mk_tmpfile << EOF
$TOPDIR/od%dd.c#7 - edit change 200 (text)
EOF
)
FD24=$(mktemp)      # empty:  unchanged, so the '===' entry is what is checked

export P4U_FILES_BASE="$FB24"
export P4U_FILES_CURR="$FC24"
export P4U_DIFF="$FD24"
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB24" "$FC24" "$FD24"

if [ $RC -ne 0 ] ; then
    fail "Test 24 percent-in-name: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" |
    grep -qF "p4 diff $TOPDIR/od%dd.c#7 $TOPDIR/od%dd.c" ; then
    fail "Test 24 percent-in-name: pathname mangled by printf; got:
$OUTPUT"
elif ! echo "$OUTPUT" | grep -qF "=== $TOPDIR/od%dd.c" ; then
    fail "Test 24 percent-in-name: unexpected '===' entry; got:
$OUTPUT"
else
    pass "Test 24: a '%' in a pathname survives the report unchanged"
fi

# ---------------------------------------------------------------------------
# Test 25: a label as the changelist argument
#   Both changelist arguments are documented to accept a label, and 'index'
#   printed them with '%d' - which is 0 for anything not starting with a digit.
#   A file only in the baseline (deleted) and one only in the current list
#   (added) between them print both 'index' lines.
# ---------------------------------------------------------------------------
FB25=$(mk_tmpfile << EOF
$TOPDIR/gone.c#3 - edit change 100 (text)
EOF
)
FC25=$(mk_tmpfile << EOF
$TOPDIR/fresh.c#1 - add change 200 (text)
EOF
)
FD25=$(mktemp)
FP25=$(mk_tmpfile << EOF
content line
EOF
)

export P4U_FILES_BASE="$FB25"
export P4U_FILES_CURR="$FC25"
export P4U_DIFF="$FD25"
export P4U_PRINT="$FP25"
export P4U_BASE_CL=baseLabel
export P4U_CURR_CL=currLabel
unset P4U_OPENED

run_p4udiff "$TOPDIR" baseLabel currLabel
rm -f "$FB25" "$FC25" "$FD25" "$FP25"
export P4U_BASE_CL=100
export P4U_CURR_CL=200

if [ $RC -ne 0 ] ; then
    fail "Test 25 label-changelist: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qF 'index baseLabel..0' ; then
    fail "Test 25 label-changelist: expected 'index baseLabel..0'; got:
$OUTPUT"
elif ! echo "$OUTPUT" | grep -qF 'index 0..currLabel' ; then
    fail "Test 25 label-changelist: expected 'index 0..currLabel'; got:
$OUTPUT"
else
    pass "Test 25: a label changelist is reported in the 'index' lines"
fi

# ---------------------------------------------------------------------------
# Test 26: "p4 diff" exits non-zero
#   'close' on a pipe is false both for an I/O error and for a child which
#   exited non-zero, and '$!' describes only the first:  the message used to be
#   whatever errno was left over, attributed to 'p4 files (current)' - a
#   command which had run, and succeeded, some time earlier.
# ---------------------------------------------------------------------------
FB26=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
EOF
)
FC26=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
EOF
)
FD26=$(mktemp)

export P4U_FILES_BASE="$FB26"
export P4U_FILES_CURR="$FC26"
export P4U_DIFF="$FD26"
export P4U_DIFF_EXIT=3
unset P4U_PRINT P4U_OPENED

run_p4udiff "$TOPDIR" 100 200
rm -f "$FB26" "$FC26" "$FD26"
unset P4U_DIFF_EXIT

if [ $RC -eq 0 ] ; then
    fail "Test 26 diff-fails: expected non-zero exit; output: $OUTPUT"
elif ! echo "$OUTPUT" |
    grep -q "'p4 diff -du .*' pipe exited with error 3" ; then
    fail "Test 26 diff-fails: expected the p4 diff exit status; got:
$OUTPUT"
else
    pass "Test 26: a failing 'p4 diff' is reported with its exit status"
fi

# ---------------------------------------------------------------------------
# Test 27: a sandbox directory whose name contains a space
#   A name which is not on disk is asked about with 'p4 fstat', and only a name
#   p4 cannot describe as a file gets the '/...' directory recursion appended.
#   That used to go through a shell (and through 'grep'), so a pathname with a
#   space in it reached p4 as two arguments and was always taken for a
#   directory.  The fake p4 answers only a single-argument fstat.
# ---------------------------------------------------------------------------
SPACEDIR="$TOPDIR/has space"        # deliberately not created
FS27=$(mk_tmpfile << EOF
... depotFile //depot/has space
EOF
)
FB27=$(mktemp)
FC27=$(mktemp)
FD27=$(mktemp)

export P4U_FSTAT_OUT="$FS27"
export P4U_FSTAT_EXIT=0
export P4U_FILES_BASE="$FB27"
export P4U_FILES_CURR="$FC27"
export P4U_DIFF="$FD27"
export P4U_ARGLOG=$(mktemp)
unset P4U_PRINT P4U_OPENED

run_p4udiff "$SPACEDIR" 100 200
FSTATARGS=$(grep '^fstat ' "$P4U_ARGLOG")
WHEREARGS=$(grep '^where ' "$P4U_ARGLOG")
rm -f "$FS27" "$FB27" "$FC27" "$FD27" "$P4U_ARGLOG"
unset P4U_FSTAT_OUT P4U_ARGLOG
export P4U_FSTAT_EXIT=1

if [ $RC -ne 0 ] ; then
    fail "Test 27 space-in-dir: expected exit 0, got $RC; output: $OUTPUT"
elif [ "$FSTATARGS" != "fstat $SPACEDIR" ] ; then
    fail "Test 27 space-in-dir: pathname split by the shell: '$FSTATARGS'"
elif [ "$WHEREARGS" != "where $SPACEDIR" ] ; then
    fail "Test 27 space-in-dir: expected no '/...' recursion: '$WHEREARGS'"
else
    pass "Test 27: a sandbox pathname containing a space is passed intact"
fi

# ---------------------------------------------------------------------------
# Test 28: 'p4 diff' reports a file which --exclude removed (or which no
#   --include matches):  it is not in the file lists, and it is dropped
#   silently - this used to die with "unexpected entry"
# ---------------------------------------------------------------------------
FB28=$(mk_tmpfile << EOF
$TOPDIR/foo.c#1 - edit change 100 (text)
$TOPDIR/secret.c#1 - edit change 100 (text)
EOF
)
FC28=$(mk_tmpfile << EOF
$TOPDIR/foo.c#2 - edit change 200 (text)
$TOPDIR/secret.c#2 - edit change 200 (text)
EOF
)
FD28=$(mktemp)
printf '%s\n' \
    "--- $TOPDIR/foo.c" \
    "+++ $TOPDIR/foo.c" \
    "@@ -1 +1 @@" \
    "-old" \
    "+new" \
    "--- $TOPDIR/secret.c" \
    "+++ $TOPDIR/secret.c" \
    "@@ -1 +1 @@" \
    "-old secret" \
    "+new secret" > "$FD28"

export P4U_FILES_BASE="$FB28"
export P4U_FILES_CURR="$FC28"
export P4U_DIFF="$FD28"
unset P4U_PRINT P4U_OPENED

run_p4udiff --exclude 'secret\.c' "$TOPDIR" 100 200
RC_EX=$RC
OUT_EX=$OUTPUT
run_p4udiff --include 'foo\.c' "$TOPDIR" 100 200
rm -f "$FB28" "$FC28" "$FD28"

if [ $RC_EX -ne 0 -o $RC -ne 0 ] ; then
    fail "Test 28 excluded diff entry: expected exit 0, got $RC_EX/$RC; output: $OUT_EX
$OUTPUT"
elif echo "$OUT_EX" "$OUTPUT" | grep -q 'secret' ; then
    fail "Test 28 excluded diff entry: 'secret.c' still appears; output: $OUT_EX
$OUTPUT"
elif ! echo "$OUT_EX" | grep -qx -- '+new' || ! echo "$OUTPUT" | grep -qx -- '+new' ; then
    fail "Test 28 excluded diff entry: the foo.c hunk is missing; output: $OUT_EX
$OUTPUT"
else
    pass "Test 28: an excluded file in the 'p4 diff' output is dropped"
fi

# ---------------------------------------------------------------------------
# Test 29: curr_changelist="sandbox" - 'p4 opened' says
#   "<file>#1 - add default change (text)" for a file opened in the default
#   changelist.  That file is reported as added.  A line which is not a file
#   description at all is ignored.
# ---------------------------------------------------------------------------
LOCAL29="$TOPDIR/default_new.c"
printf 'default cl content\n' > "$LOCAL29"
FB29=$(mk_tmpfile << EOF
EOF
)
FS29=$(mk_tmpfile << EOF
$TOPDIR/... - no such file(s).
EOF
)
FO29=$(mk_tmpfile << EOF
$TOPDIR/default_new.c#1 - add default change (text)
EOF
)
FD29=$(mk_tmpfile << EOF
EOF
)
export P4U_FILES_BASE="$FB29"
export P4U_FILES_SANDBOX="$FS29"
export P4U_OPENED="$FO29"
export P4U_DIFF="$FD29"
unset P4U_FILES_CURR P4U_PRINT

run_p4udiff "$TOPDIR" 100 sandbox
rm -f "$FB29" "$FS29" "$FO29" "$FD29" "$LOCAL29"
unset P4U_FILES_SANDBOX P4U_OPENED

if [ $RC -ne 0 ] ; then
    fail "Test 29 default changelist: expected exit 0, got $RC; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qxF -- "+++ $TOPDIR/default_new.c" ; then
    fail "Test 29 default changelist: added file not reported; output: $OUTPUT"
elif ! echo "$OUTPUT" | grep -qxF -- "+default cl content" ; then
    fail "Test 29 default changelist: added file content missing; output: $OUTPUT"
else
    pass "Test 29: a file opened in the default changelist is reported"
fi

# ===========================================================================
# Summary
# ===========================================================================
echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ $FAIL -ne 0 ] ; then
    echo "Tests FAILED"
else
    echo "All p4udiff tests passed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    cover ${COVER_DB} > cover.log 2>&1
    $PERL2LCOV_TOOL -o ${COVER_DB}/perlcov.info ${COVER_DB} \
        --ignore unsupported,inconsistent
    $GENHTML_TOOL -o ${COVER_DB}/report ${COVER_DB}/perlcov.info --flat --show-navigation --branch
fi

[ $FAIL -eq 0 ]
