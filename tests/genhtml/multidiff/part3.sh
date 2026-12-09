#!/bin/bash
set +x

# ============================================================================
# part3 of the 'multidiff' genhtml test (see setup_common.sh).
# Covers: cases 4 and 5 - a file which appears twice in one diff file, and an excluded file
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part3.d
    exit 0
fi

WORKDIR=part3.d
source ./setup_common.sh

# the reference report of case 4 (as in case 3):  A's 'foo.c' is unchanged,
#   according to this one
( echo "Git Root: $ROOT/proja"
  echo "=== src/foo.c" ) >a_unchanged.udiff
run a_unchanged current.info --baseline-file baseline.info \
    --diff-file a_unchanged.udiff,b.udiff,c.udiff ||
    fail a_unchanged "genhtml failed"
expect_clean a_unchanged

# ----------------------------------------------------------------------
echo "*** 4. a file which appears twice in one diff file"
# ----------------------------------------------------------------------
# changed, changed differently, and then unchanged
( echo "Git Root: $ROOT/proja"
  echo "=== src/bar.c"
  foo_diff src/foo.c
  echo "--- src/foo.c"
  echo "+++ src/foo.c"
  echo "@@ -5 +5 @@"
  echo "-    return 0;"
  echo "+    return -a;"
  echo "=== src/foo.c" ) >dup.udiff
run internal current.info --baseline-file baseline.info \
    --diff-file dup.udiff,b.udiff
if [ 0 == $? ] ; then
    fail internal "expected an error"
fi
if ! grep -F -q "ERROR: (repeat) dup.udiff:9: source file $ROOT/proja/src/foo.c first appears in file dup.udiff at 4" internal.log ; then
    fail internal "missing or wrong 'repeat' message"
fi

run internal_ignored current.info --baseline-file baseline.info \
    --ignore-errors repeat --diff-file dup.udiff,b.udiff ||
    fail internal_ignored "genhtml failed"
COUNT=`grep -c 'WARNING: (repeat)' internal_ignored.log`
if [ 2 != "$COUNT" ] ; then
    fail internal_ignored "expected 2 'repeat' warnings, saw $COUNT"
fi
if ! grep -F -q "WARNING: (repeat) dup.udiff:13: source file $ROOT/proja/src/foo.c first appears in file dup.udiff at 9" internal_ignored.log ; then
    fail internal_ignored "missing or wrong 'unchanged' repeat warning"
fi
# the last entry - 'unchanged' - wins
same_report a_unchanged internal_ignored

# ----------------------------------------------------------------------
echo "*** 5. an excluded file is not checked"
# ----------------------------------------------------------------------
# 'bar.c' is unchanged in a.udiff and in c.udiff, and changed in this one
( echo "--- $ROOT/proja/src/bar.c"
  echo "+++ $ROOT/proja/src/bar.c"
  echo "@@ -3 +3 @@"
  echo "-    return 0;"
  echo "+    return b;" ) >bar.udiff
run excluded current.info --baseline-file baseline.info \
    --exclude '*/bar.c' --diff-file a.udiff,c.udiff,bar.udiff,b.udiff ||
    fail excluded "genhtml failed"
expect_clean excluded
run excluded_ref current.info --baseline-file baseline.info \
    --exclude '*/bar.c' --diff-file all.udiff || fail excluded_ref "genhtml failed"
expect_clean excluded_ref
# ..and the 'foo.c' entry which follows the excluded one in a.udiff is read
same_report excluded_ref excluded

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'multidiff_3' $LOCAL_COVERAGE 0
fi

exit $STATUS
