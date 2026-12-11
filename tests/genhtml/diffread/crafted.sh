#!/bin/bash
set +x

# Hand-written diffs and coverage data for the corners of the udiff reader
#   and of the differential categorization which a 'diff' of real code does
#   not reach.
#
# The cases:
#   1. a 'diff -U0' patch:  several hunks in one file, separated by unchanged
#      lines which no hunk mentions, and ranges whose count is 0.  A range with
#      count 0 is how 'diff -U0' writes an insertion or a deletion, and its
#      start line is the line *after which* the change is - not the first line
#      of the change, as it is for every other range.  The reader treated it as
#      the first line, so every such hunk was placed one line too early:  an
#      insertion at the end of the file referred to a line past the end of the
#      file (a 'range' error), and a deletion was mapped onto the wrong
#      baseline line (an 'inconsistent' error)
#   2. text the reader must skip:  a context line and an empty line between a
#      file header and its first hunk header, and after a hunk header whose
#      counts are both 0
#   3. empty lines in a hunk.  A context line which is empty in the source is
#      a single space in the diff - but editors, mail and copy/paste routinely
#      strip that trailing space, and the line is then entirely empty.  It is
#      still a context line:  after other context, and after a change
#   4. a malformed diff:  a second hunk header which moves the end of a
#      'delete' chunk in the current file.  The chunk lookup then lands on that
#      chunk for a current line it should not contain, and looked at the
#      element past the end of the chunk list
#   5. branch and MC/DC data on a line with no line coverage data (consistency
#      checks disabled, so that the reader does not repair it), and a baseline
#      with more branch blocks on a line than the current data has
#   6. coverage data with absolute paths and a diff with relative ones:  the
#      relative names are under the default diff root (the current directory)
#   7. a file which is in only one of baseline and current, and whose basename
#      is in the diff under another directory:  the 'possible path mismatch'
#      warning says which of the two it was found in

source ../../common.tst

GENHTML_OPTS="--ignore empty $PARALLEL $PROFILE"

# everything is generated in ./crafted.d:  diffread.sh runs in this directory
#   too - possibly at the same time - and each removes its own files when it
#   starts
rm -rf crafted.d

if [[ 1 == $CLEAN_ONLY ]] ; then
    exit 0
fi

# the tools run from ./crafted.d:  a coverage db named relative to this
#   directory stays where it is.  The local one ('--coverage' without a db)
#   goes into ./crafted.d, along with the report
if [ "x$COVER" != 'x' ] && [ 0 == $LOCAL_COVERAGE ] &&
   [[ "$COVER_DB" != /* ]] ; then
    COVER_DB=`pwd`/$COVER_DB
    COVER="perl $(perl_cover_args $COVER_DB) "
fi

mkdir crafted.d
cd crafted.d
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
#   were processed in
summary()
{
    grep -E '^ +(line|branch|mcdc):' $1 | sed -E 's/^ +//' | sort -u
}

# expect_summary label logfile 'expected summary line'...
expect_summary()
{
    local label=$1
    local log=$2
    shift 2
    local e
    for e in "$@" ; do
        if ! summary $log | grep -q -x -F -e "$e" ; then
            fail $label "expected '$e' in the summary:  got" \
                "$(summary $log | tr '\n' ';')"
        fi
    done
}

# no_perl_warnings label logfile
no_perl_warnings()
{
    if grep -E -q '(uninitialized|Use of|unexpected chunk)' $2 ; then
        fail $1 "the run complained:  $(grep -E '(uninitialized|Use of|unexpected chunk)' $2 | head -3)"
    fi
}

# mk file line[:count]...:  a line coverage record for the file
mk()
{
    local f=$1
    shift
    local n=0
    local h=0
    local l
    local c
    echo "TN:"
    echo "SF:$PWD/$f"
    for l in "$@" ; do
        c=${l#*:}
        [ "$c" == "$l" ] && c=1
        echo "DA:${l%%:*},$c"
        n=$((n + 1))
        [ $c != 0 ] && h=$((h + 1))
    done
    echo "LF:$n"
    echo "LH:$h"
    echo "end_of_record"
}

# ----------------------------------------------------------------------
# 1. 'diff -U0':  two separated one-line changes and an insertion at the end
#    of 'multi.c', a deletion in 'del.c'
# ----------------------------------------------------------------------
mkdir -p c1
cd c1
mkdir -p old
for i in 1 2 3 4 5 6 7 8 ; do echo "int m$i;" ; done > old/multi.c
sed -e 's/m3;/m3 = 3;/' -e 's/m6;/m6 = 6;/' old/multi.c > multi.c
echo "int m9;" >> multi.c
echo "int m10;" >> multi.c
for i in 1 2 3 4 5 6 7 ; do echo "int d$i;" ; done > old/del.c
sed -e '/d4;/d' -e '/d5;/d' old/del.c > del.c

(cd old ; diff -U0 multi.c ../multi.c ; diff -U0 del.c ../del.c) | \
    sed -e 's#^--- \([a-z.]*\).*#--- c1/\1#' \
    -e 's#^+++ ../\([a-z.]*\).*#+++ c1/\1#' > ../u0.udiff
cd ..
# the hunk headers this case is about
for h in '@@ -3 +3 @@' '@@ -6 +6 @@' '@@ -8,0 +9,2 @@' '@@ -4,2 +3,0 @@' ; do
    if ! grep -q -F -x -e "$h" u0.udiff ; then
        fail u0 "'diff -U0' did not write '$h':  $(cat u0.udiff)"
    fi
done

mk c1/multi.c 1 2 3:0 4 5 6 7 8 > u0_base.info
mk c1/del.c 1 2 3 4:0 5 6 7 >> u0_base.info
mk c1/multi.c 1 2 3 4 5 6:0 7 8 9 10:0 > u0_curr.info
mk c1/del.c 1 2 3 4 5 >> u0_curr.info

$COVER $GENHTML_TOOL $GENHTML_OPTS -o html_u0 --baseline-file u0_base.info \
    --diff-file u0.udiff u0_curr.info > u0.log 2>&1
if [ 0 != $? ] ; then
    fail u0 "genhtml failed:  $(grep ERROR u0.log | head -3)"
fi
no_perl_warnings u0 u0.log
# multi.c:  3 and 6 changed (GNC, UNC), 9 and 10 inserted (GNC, UNC),
#           the rest unchanged.  del.c:  4 and 5 deleted (DUB, DCB)
expect_summary u0 u0.log \
    'line: UNC:2 GNC:2 CBC:6 DUB:1 DCB:1' 'line: CBC:5 DUB:1 DCB:1'

# ----------------------------------------------------------------------
# 2. text before the first hunk header, and after a '0,0' hunk header
# 3. empty lines in a hunk - after context, and after a change
# ----------------------------------------------------------------------
mkdir -p c2/old
cd c2
printf 'int a;\n\n\nint x;\n\nint c;\n' > old/blank.c
printf 'int a;\n\n\nint x = 1;\n\nint c;\n' > blank.c
cd ..
# the empty context lines are written without their leading space
cat > blank.udiff <<'EOF'
--- c2/blank.c
+++ c2/blank.c
 stray context line before the first hunk

@@ -1,6 +1,6 @@
 int a;


-int x;
+int x = 1;

 int c;
@@ -7,0 +7,0 @@
 trailing context after an empty hunk

EOF
mk c2/blank.c 1 4 6 > blank_base.info
mk c2/blank.c 1 4:0 6 > blank_curr.info
$COVER $GENHTML_TOOL $GENHTML_OPTS -o html_blank \
    --baseline-file blank_base.info --diff-file blank.udiff \
    blank_curr.info > blank.log 2>&1
if [ 0 != $? ] ; then
    fail blank "genhtml failed:  $(grep ERROR blank.log | head -3)"
fi
no_perl_warnings blank blank.log
# the empty lines kept the line numbering:  line 4 is the changed one
expect_summary blank blank.log 'line: UNC:1 CBC:2 DCB:1'

# ----------------------------------------------------------------------
# 4. a malformed diff:  the second header moves the current-file end of the
#    deleted line's chunk past the end of the chunk list
# ----------------------------------------------------------------------
mkdir -p c4/old
cd c4
printf 'a\nb\nc\n' > old/bad.c
printf 'a\nb\nd\ne\nf\ng\n' > bad.c
cd ..
cat > bad.udiff <<'EOF'
--- c4/bad.c
+++ c4/bad.c
@@ -3 +2,0 @@
-c
@@ -3,0 +9,0 @@
EOF
mk c4/bad.c 1 2 > bad_base.info
mk c4/bad.c 1 2 5 6 > bad_curr.info
$COVER $GENHTML_TOOL $GENHTML_OPTS -o html_bad --baseline-file bad_base.info \
    --diff-file bad.udiff bad_curr.info > bad.log 2>&1
if [ 0 != $? ] ; then
    fail bad "genhtml failed:  $(grep ERROR bad.log | head -3)"
fi
no_perl_warnings bad bad.log
expect_summary bad bad.log 'line: GIC:2 CBC:2'

# ----------------------------------------------------------------------
# 5. branch and MC/DC data with no line data; an extra baseline branch block
# ----------------------------------------------------------------------
mkdir -p c5
printf 'l1\nl2\nl3\nl4\nl5\nl6\n' > c5/br.c
cat > br_base.info <<EOF
TN:
SF:$PWD/c5/br.c
DA:1,1
DA:2,1
DA:3,1
LF:3
LH:3
BRDA:3,0,0,1
BRDA:3,0,1,0
BRDA:3,1,0,1
BRDA:3,1,1,1
BRF:4
BRH:3
end_of_record
EOF
cat > br_curr.info <<EOF
TN:
SF:$PWD/c5/br.c
DA:1,1
DA:2,1
DA:3,1
LF:3
LH:3
BRDA:3,0,0,1
BRDA:3,0,1,1
BRDA:5,0,0,1
BRDA:5,0,1,0
BRF:4
BRH:3
MCDC:6,2,t,1,0,a
MCDC:6,2,f,0,0,a
MCDC:6,2,t,1,1,b
MCDC:6,2,f,1,1,b
MCF:4
MCH:3
end_of_record
EOF
$COVER $GENHTML_TOOL $GENHTML_OPTS -o html_br --branch-coverage \
    --mcdc-coverage --rc check_data_consistency=0 \
    --ignore inconsistent,usage --baseline-file br_base.info br_curr.info \
    > br.log 2>&1
if [ 0 != $? ] ; then
    fail br "genhtml failed:  $(grep ERROR br.log | head -3)"
fi
no_perl_warnings br br.log
for m in ':5 line has branchcov but no linecov data' \
    ':6 line has MC/DC but no linecov data' ; do
    if ! grep -q -F -e "$m" br.log ; then
        fail br "expected '$m'"
    fi
done
# the second baseline block on line 3 is gone from current:  both of its
#   branches are 'deleted'
expect_summary br br.log 'line: CBC:3' 'branch: GBC:1 CBC:1 DCB:2'

# ----------------------------------------------------------------------
# 6. absolute paths in the coverage data, relative ones in the diff
# 7. a file in only one of baseline and current, whose basename is in the
#    diff under another directory
# ----------------------------------------------------------------------
mkdir -p c6/x c6/y
printf 'int r1;\nint r2 = 2;\n' > c6/root.c
printf 'int o1;\n' > c6/x/only_base.c
printf 'int o2;\n' > c6/x/only_curr.c
cat > root.udiff <<'EOF'
--- c6/root.c
+++ c6/root.c
@@ -2 +2 @@
-int r2;
+int r2 = 2;
--- c6/y/only_base.c
+++ c6/y/only_base.c
@@ -1 +1 @@
-int p;
+int o1;
--- c6/y/only_curr.c
+++ c6/y/only_curr.c
@@ -1 +1 @@
-int q;
+int o2;
EOF
mk c6/root.c 1 2 > root_base.info
mk c6/x/only_base.c 1 >> root_base.info
mk c6/root.c 1 2 > root_curr.info
mk c6/x/only_curr.c 1 >> root_curr.info
$COVER $GENHTML_TOOL $GENHTML_OPTS -o html_root \
    --baseline-file root_base.info --diff-file root.udiff \
    --ignore path root_curr.info > root.log 2>&1
if [ 0 != $? ] ; then
    fail root "genhtml failed:  $(grep ERROR root.log | head -3)"
fi
no_perl_warnings root root.log
# root.c matched its relative diff entry:  line 2 changed (DCB, GNC)
expect_summary root root.log 'line: GNC:1 CBC:1 DCB:1'
for m in "only_base.c' (in baseline .info file)" \
    "only_curr.c' (in current .info file)" ; do
    if ! grep -q -F -e "$m" root.log ; then
        fail root "expected '$m' in a path mismatch warning"
    fi
done

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'crafted' $LOCAL_COVERAGE 0
fi

exit $STATUS
