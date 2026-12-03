#!/bin/bash
set +x

# '--diff-file' given more than one file:  the option may be repeated, and each
#   may be a list ('a.udiff,b.udiff').  All of them are read into one set of
#   diffs.  This is what a report which spans several repositories needs -
#   each repository has its own diff, and its own 'Git Root:'.
#
# The cases:
#   1. two repositories which contain a file of the same relative name, each
#      described by its own diff whose entries are relative to its 'Git Root:'.
#      The root applies to the entries of its own diff file only, so the two
#      entries name two different files - and the report is the one a single
#      diff which names both of them by absolute path produces.  Whether the
#      files are given by repeated options, a list, or both does not matter.
#      The same with 'case_insensitive'
#   2. '--save' copies every diff file - also two which have the same basename
#   3. a file which appears in two diff files:  ERROR_REPEATED, naming both
#      places.  Ignored, the last entry wins - in either order
#   4. a file which appears twice in one diff file:  the same
#   5. a file which is excluded ('--exclude') is not checked:  it is not
#      reported however often it appears.  The entries which follow an
#      excluded one are still read
#   6. a relative name in the coverage data matches the entry of the one diff
#      whose root makes it absolute - but when the relative name is under more
#      than one root, it is ambiguous:  ERROR_MISMATCH, and no diff applied
#   7. diff files which contain no differences:  one ERROR_EMPTY, naming all of
#      them
#   8. the version consistency messages name the diff entry - or all the diff
#      files

source ../../common.tst

GENHTML_OPTS="--function-coverage --filter line $PARALLEL $PROFILE"

rm -rf *.info *.log *.json *.udiff *.cb proja projb src d1 d2 html_* \
    perlcov.info pycov.info __pycache__

clean_cover

if [[ 1 == $CLEAN_ONLY ]] ; then
    exit 0
fi

STATUS=0

fail()
{
    # $1 = scenario label, $2.. = what went wrong
    local label=$1
    shift
    echo "ERROR ($label): $*"
    STATUS=1
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
}

# the categorized totals the report printed, independent of the order the files
#   were processed in and of how long each of them took
summary()
{
    grep -E '^ +(line|function|branch):' $1 | sort
}

# run genhtml:  $1 = label (log is $1.log, report in html_$1), rest = args
#   returns genhtml's status
run()
{
    local label=$1
    shift
    $COVER $GENHTML_TOOL $GENHTML_OPTS -o html_$label "$@" > $label.log 2>&1
}

expect_clean()
{
    # $1 = label:  the run succeeded and said nothing
    if grep -q -e 'ERROR:' -e 'WARNING:' $1.log ; then
        fail $1 "unexpected message:  `grep -e 'ERROR:' -e 'WARNING:' $1.log`"
    fi
}

same_report()
{
    # $1, $2 = labels
    if ! diff <(summary $1.log) <(summary $2.log) ; then
        fail $2 "report differs from '$1'"
    fi
}

# ----------------------------------------------------------------------
# the inputs:  two repositories, each with a 'src/foo.c' - changed at line 4 -
#   and an unchanged 'src/bar.c' in A, a file deleted from B.  The coverage
#   data names the files by absolute path.
# ----------------------------------------------------------------------
ROOT=`pwd`
mkdir -p proja/src projb/src

for r in proja projb ; do
    cat >$r/src/foo.c <<'EOF'
int foo(int a)
{
    if (a > 0)
        return a + 1;
    return -a;
}
EOF
done

cat >proja/src/bar.c <<'EOF'
int bar(int b)
{
    return b;
}
EOF

# $1 = the name 'foo.c' of repo A is known by, $2 = 'TN:' and versions
foo_record()
{
    echo "SF:$1"
    [ -n "$2" ] && echo "VER:$2"
    cat <<EOF
FN:1,6,foo
FNDA:3,foo
FNF:1
FNH:1
DA:1,3
DA:3,3
DA:4,3
DA:5,0
LF:4
LH:3
end_of_record
EOF
}

# current.info:  $1 = name of A's foo.c, $2 = version of A's foo.c and bar.c
current()
{
    echo "TN:multidiff"
    foo_record ${1:-$ROOT/proja/src/foo.c} "$2"
    foo_record $ROOT/projb/src/foo.c
    echo "SF:$ROOT/proja/src/bar.c"
    [ -n "$2" ] && echo "VER:$2"
    cat <<EOF
DA:1,1
DA:3,1
LF:2
LH:2
end_of_record
EOF
}

# baseline.info:  $1 = name of A's foo.c, $2 = version of A's foo.c, $3 = of
#   bar.c
baseline()
{
    echo "TN:multidiff"
    foo_record ${1:-$ROOT/proja/src/foo.c} "$2"
    foo_record $ROOT/projb/src/foo.c
    echo "SF:$ROOT/proja/src/bar.c"
    [ -n "$3" ] && echo "VER:$3"
    cat <<EOF
DA:1,1
DA:3,1
LF:2
LH:2
end_of_record
SF:$ROOT/projb/src/gone.c
DA:1,1
DA:2,0
LF:2
LH:1
end_of_record
EOF
}

current >current.info
baseline >baseline.info

# the change to 'foo.c':  $1 = its name
foo_diff()
{
    cat <<EOF
--- $1
+++ $1
@@ -4 +4 @@
-        return a;
+        return a + 1;
EOF
}

gone_diff()
{
    cat <<EOF
--- $1
+++ /dev/null
@@ -1,2 +0,0 @@
-int gone;
-int gone2;
EOF
}

# the reference:  one diff, absolute names, no root
( foo_diff $ROOT/proja/src/foo.c
  echo "=== $ROOT/proja/src/bar.c"
  foo_diff $ROOT/projb/src/foo.c
  gone_diff $ROOT/projb/src/gone.c ) >all.udiff

# one diff per repository, relative to its root.  The unchanged entry comes
#   first, so that case 5 - which excludes it - checks that the entry which
#   follows an excluded one is read
( echo "Git Root: $ROOT/proja"
  echo "=== src/bar.c"
  foo_diff src/foo.c ) >a.udiff
( echo "Git Root: $ROOT/projb"
  foo_diff src/foo.c
  gone_diff src/gone.c ) >b.udiff
# A's diff without its unchanged entry - which is in a diff of its own, with
#   no root
( echo "Git Root: $ROOT/proja"
  foo_diff src/foo.c ) >a_only.udiff
echo "=== $ROOT/proja/src/bar.c" >c.udiff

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
    generate_coverage 'multidiff' $LOCAL_COVERAGE 0
fi

exit $STATUS
