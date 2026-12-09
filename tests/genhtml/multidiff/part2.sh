#!/bin/bash
set +x

# ============================================================================
# part2 of the 'multidiff' genhtml test (see setup_common.sh).
# Covers: cases 2 and 3 - '--save', and a file which appears in two diff files
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part2.d
    exit 0
fi

WORKDIR=part2.d
source ./setup_common.sh

# the reference report, which cases 2 and 3 compare with:  one diff, which
#   names every file by absolute path
run all current.info --baseline-file baseline.info --diff-file all.udiff ||
    fail all "genhtml failed"
expect_clean all
# both 'foo.c' files changed:  two new lines, two deleted
if ! grep -E -q '^  line: UBC:2 GNC:2 CBC:6 DCB:2$' all.log ; then
    fail all "the reference report is not the expected one:  `summary all.log`"
fi

# ----------------------------------------------------------------------
echo "*** 2. --save copies every diff file"
# ----------------------------------------------------------------------
mkdir -p d1 d2
cp a.udiff d1/x.udiff
cp b.udiff d2/x.udiff
run save current.info --baseline-file baseline.info --save \
    --diff-file d1/x.udiff,d2/x.udiff || fail save "genhtml failed"
expect_clean save
same_report all save
if ! cmp -s d1/x.udiff html_save/x.udiff ; then
    fail save "first diff file not saved"
fi
if ! cmp -s d2/x.udiff html_save/2_x.udiff ; then
    fail save "second diff file of the same name not saved"
fi

# ----------------------------------------------------------------------
echo "*** 3. a file which appears in two diff files"
# ----------------------------------------------------------------------
# A's 'foo.c' is unchanged, according to this one
( echo "Git Root: $ROOT/proja"
  echo "=== src/foo.c" ) >a_unchanged.udiff
run a_unchanged current.info --baseline-file baseline.info \
    --diff-file a_unchanged.udiff,b.udiff,c.udiff ||
    fail a_unchanged "genhtml failed"
expect_clean a_unchanged

run cross current.info --baseline-file baseline.info \
    --diff-file a.udiff,b.udiff,a_unchanged.udiff
if [ 0 == $? ] ; then
    fail cross "expected an error"
fi
if ! grep -F -q "ERROR: (repeat) a_unchanged.udiff:2: source file $ROOT/proja/src/foo.c first appears in file a.udiff at 4" cross.log ; then
    fail cross "missing or wrong 'repeat' message"
fi

# ignored:  the last entry wins
run cross_ignored current.info --baseline-file baseline.info \
    --ignore-errors repeat --diff-file a.udiff,b.udiff,a_unchanged.udiff ||
    fail cross_ignored "genhtml failed"
if ! grep -F -q "WARNING: (repeat) a_unchanged.udiff:2: source file $ROOT/proja/src/foo.c first appears in file a.udiff at 4" cross_ignored.log ; then
    fail cross_ignored "missing or wrong 'repeat' warning"
fi
same_report a_unchanged cross_ignored

# ..in either order
run cross_reversed current.info --baseline-file baseline.info \
    --ignore-errors repeat --diff-file a_unchanged.udiff,b.udiff,a.udiff ||
    fail cross_reversed "genhtml failed"
if ! grep -F -q "WARNING: (repeat) a.udiff:4: source file $ROOT/proja/src/foo.c first appears in file a_unchanged.udiff at 2" cross_reversed.log ; then
    fail cross_reversed "missing or wrong 'repeat' warning"
fi
same_report all cross_reversed

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'multidiff_2' $LOCAL_COVERAGE 0
fi

exit $STATUS
