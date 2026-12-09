# ============================================================================
# setup_common.sh -- shared setup for the split 'multidiff' genhtml tests.
#
# '--diff-file' given more than one file:  the option may be repeated, and each
#   may be a list ('a.udiff,b.udiff').  All of them are read into one set of
#   diffs.  This is what a report which spans several repositories needs -
#   each repository has its own diff, and its own 'Git Root:'.
#
# The test was split into part1.sh .. part4.sh so that its genhtml runs - the
#   whole cost - run as four tests in parallel:  one of them alone ran into
#   the harness timeout on a slow node, under coverage.  The cases:
#   part1  1. two repositories which contain a file of the same relative name,
#             each described by its own diff whose entries are relative to its
#             'Git Root:'.  The root applies to the entries of its own diff
#             file only, so the two entries name two different files - and the
#             report is the one a single diff which names both of them by
#             absolute path produces.  Whether the files are given by repeated
#             options, a list, or both does not matter.  The same with
#             'case_insensitive'
#   part2  2. '--save' copies every diff file - also two which have the same
#             basename
#          3. a file which appears in two diff files:  ERROR_REPEATED, naming
#             both places.  Ignored, the last entry wins - in either order
#   part3  4. a file which appears twice in one diff file:  the same
#          5. a file which is excluded ('--exclude') is not checked:  it is not
#             reported however often it appears.  The entries which follow an
#             excluded one are still read
#   part4  6. a relative name in the coverage data matches the entry of the one
#             diff whose root makes it absolute - but when the relative name is
#             under more than one root, it is ambiguous:  ERROR_MISMATCH, and no
#             diff applied
#          7. diff files which contain no differences:  one ERROR_EMPTY, naming
#             all of them
#          8. the version consistency messages name the diff entry - or all the
#             diff files
#
# This file is *sourced* by each part after it has sourced ../../common.tst.
#   It creates and cd's into the part's private working directory - so that
#   the parts cannot collide on their fixed file names - and writes the
#   coverage data and diff files every part reads, and defines the helpers.
#
# Callers set WORKDIR (e.g. WORKDIR=part1.d) before sourcing.
# ============================================================================

if [ -z "$WORKDIR" ] ; then
    echo "setup_common.sh: WORKDIR not set" >&2
    exit 1
fi

GENHTML_OPTS="--function-coverage --filter line $PARALLEL $PROFILE"

rm -rf $WORKDIR
mkdir -p $WORKDIR
cd $WORKDIR || exit 1

clean_cover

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
