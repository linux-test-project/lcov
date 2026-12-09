#!/bin/bash
set +x

# ============================================================================
# part4 of the 'multidiff' genhtml test (see setup_common.sh).
# Covers: cases 6, 7 and 8 - relative names, empty diffs, version messages
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part4.d
    exit 0
fi

WORKDIR=part4.d
source ./setup_common.sh

# ----------------------------------------------------------------------
echo "*** 6. a relative name in the coverage data"
# ----------------------------------------------------------------------
# the coverage data knows A's 'foo.c' as 'src/foo.c' - here
mkdir -p src
cp proja/src/foo.c src/foo.c
current src/foo.c >relative_current.info
baseline src/foo.c >relative_baseline.info

# only one root makes it absolute:  that is the file
run relative relative_current.info --baseline-file relative_baseline.info \
    --diff-file a.udiff || fail relative "genhtml failed"
expect_clean relative
if ! grep -E -q '^ +line: .*GNC:1 ' relative.log ; then
    fail relative "the diff was not applied to 'src/foo.c':  `summary relative.log`"
fi

# both do:  ambiguous
run ambiguous relative_current.info --baseline-file relative_baseline.info \
    --diff-file a.udiff,b.udiff
if [ 0 == $? ] ; then
    fail ambiguous "expected an error"
fi
if ! grep -F -q "ERROR: (mismatch) relative path 'src/foo.c' is ambiguous:  it matches '$ROOT/proja/src/foo.c', '$ROOT/projb/src/foo.c' in 'diff' data:  no diff applied to 'src/foo.c'" ambiguous.log ; then
    fail ambiguous "missing or wrong 'mismatch' message"
fi
run ambiguous_ignored relative_current.info \
    --baseline-file relative_baseline.info \
    --ignore-errors mismatch,path --diff-file a.udiff,b.udiff ||
    fail ambiguous_ignored "genhtml failed"
# no diff applied to A's 'foo.c':  only B's changed line is new
if ! grep -E -q '^ +line: .*GNC:1 ' ambiguous_ignored.log ; then
    fail ambiguous_ignored "unexpected report:  `summary ambiguous_ignored.log`"
fi
COUNT=`grep -c "relative path 'src/foo.c' is ambiguous" ambiguous_ignored.log`
if [ 1 != "$COUNT" ] ; then
    fail ambiguous_ignored "expected 1 ambiguity warning, saw $COUNT"
fi

# ----------------------------------------------------------------------
echo "*** 7. diff files with no differences"
# ----------------------------------------------------------------------
echo "=== $ROOT/proja/src/bar.c" >e1.udiff
echo "=== $ROOT/proja/src/foo.c" >e2.udiff
run empty current.info --baseline-file baseline.info \
    --diff-file e1.udiff --diff-file e2.udiff
if [ 0 == $? ] ; then
    fail empty "expected an error"
fi
COUNT=`grep -c "ERROR: (empty) 'diff' data files e1.udiff, e2.udiff contain no differences" empty.log`
if [ 1 != "$COUNT" ] ; then
    fail empty "expected 1 'empty' message naming both files, saw $COUNT"
fi

# ----------------------------------------------------------------------
echo "*** 8. version messages"
# ----------------------------------------------------------------------
# A's 'foo.c' is in the diff but its version did not change;  'bar.c' is not
#   (it is unchanged) but its version did
current '' v1 >version_current.info
baseline '' v1 v0 >version_baseline.info
# the versions are compared only when there is a version script
cat >version.cb <<'EOF'
#!/bin/bash
# '--compare old new file':  versions match if they are the same string
if [ "x$1" == 'x--compare' ] ; then
    [ "x$2" == "x$3" ]
    exit $?
fi
exit 0
EOF
chmod +x version.cb
run version version_current.info --baseline-file version_baseline.info \
    --version-script ./version.cb \
    --ignore-errors inconsistent,version --diff-file a.udiff,b.udiff ||
    fail version "genhtml failed"
if ! grep -F -q "File \"$ROOT/proja/src/foo.c\" appears in 'diff' data at a.udiff:4 but 'baseline' and 'current' versions 'v1' match" version.log ; then
    fail version "missing or wrong 'diff entry' version message"
fi
if ! grep -F -q "File \"$ROOT/proja/src/bar.c\" version changed from 'v0' to 'v1' but file not found in 'diff' data files a.udiff, b.udiff." version.log ; then
    fail version "missing or wrong 'not in diff' version message"
fi

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'multidiff_4' $LOCAL_COVERAGE 0
fi

exit $STATUS
