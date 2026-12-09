#!/bin/bash
set +x

# ============================================================================
# part1 of the 'multidiff' genhtml test (see setup_common.sh).
# Covers: case 1 - one diff per repository, each with its own root
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part1.d
    exit 0
fi

WORKDIR=part1.d
source ./setup_common.sh

# ----------------------------------------------------------------------
echo "*** 1. one diff per repository, each with its own root"
# ----------------------------------------------------------------------
run all current.info --baseline-file baseline.info --diff-file all.udiff ||
    fail all "genhtml failed"
expect_clean all
# both 'foo.c' files changed:  two new lines, two deleted
if ! grep -E -q '^  line: UBC:2 GNC:2 CBC:6 DCB:2$' all.log ; then
    fail all "the reference report is not the expected one:  `summary all.log`"
fi

run repeated current.info --baseline-file baseline.info \
    --diff-file a.udiff --diff-file b.udiff || fail repeated "genhtml failed"
expect_clean repeated
same_report all repeated

run list current.info --baseline-file baseline.info \
    --diff-file a.udiff,b.udiff || fail list "genhtml failed"
expect_clean list
same_report all list

run both current.info --baseline-file baseline.info \
    --diff-file a_only.udiff,b.udiff --diff-file c.udiff ||
    fail both "genhtml failed"
expect_clean both
same_report all both

# 'case_insensitive' lowercases the names - so they have to be lowercase to
#   be found on this filesystem, and the directory we run in is not:  run from
#   a lowercase name for it
LC_ROOT=/tmp/lcov_multidiff_$$
ln -sfn "$ROOT" $LC_ROOT
for f in current.info baseline.info a.udiff b.udiff ; do
    sed -e "s#$ROOT#$LC_ROOT#g" $f > lc_$f
done
( cd $LC_ROOT && run insensitive lc_current.info --baseline-file lc_baseline.info \
      --rc case_insensitive=1 --diff-file lc_a.udiff,lc_b.udiff ) ||
    fail insensitive "genhtml failed"
rm -f $LC_ROOT
expect_clean insensitive
same_report all insensitive

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'multidiff_1' $LOCAL_COVERAGE 0
fi

exit $STATUS
