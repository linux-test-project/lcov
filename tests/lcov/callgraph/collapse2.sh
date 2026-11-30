#! /usr/bin/env bash
# The 'collapse_callgraph_alias' setting - part 2 of 4:  section 6, the name
#   kept and the names merged into it.
#   See collapse.sh.

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf collapse2.d
    exit 0
fi

WORKDIR=collapse2.d
source ./collapse_common.sh

# the merged data of section 1, which this part starts from
runWarn collapse "$AMBIGUOUS" --callgraph -v -a c.info -o collapse.info

# ----------------------------------------------------------------------
echo "*** 6. the name kept remembers the names merged into it"
# ----------------------------------------------------------------------
fRecords()
{
    # the 'FNA:'/'FNM:' records of function index 1 of 'c.h':  the 'f's
    awk '/^SF:/ { keep = ($0 == "SF:proj/c.h") } keep' $1 |
        grep -E '^FN[AM]:1([a-z][0-9]*)*[#,]'
}
checkF()
{
    # checkF label file expected:  those records, '|'-terminated, are 'expected'
    local actual=`fRecords $2 | tr '\n' '|'`
    if [ "$actual" != "$3" ] ; then
        fail $1 "expected '$3' in $2 but got '$actual'"
    fi
}
# ..which round trip..
runWarn fnm_round "$AMBIGUOUS" --callgraph -a collapse.info -o fnm_round.info
if [ -f fnm_round.info ] && ! diff -u collapse.info fnm_round.info ; then
    fail fnm_round "the merged names do not round trip"
fi
# ..and, merged with the data they were merged from, are one name each:  the
#   name is merged again, and its count is the sum of its counts..
runWarn fnm_again "$AMBIGUOUS" --callgraph -a collapse.info -a c.info \
    -o fnm_again.info
checkF fnm_again fnm_again.info \
    'FNA:1,4,f<int>|FNM:1#0,2,f<char>|'
# ..while with the aliases kept apart both names are there, and the position
#   of the one which is kept is its position among the 'FNA:' records written
#   - so whether or not the data crossed a fork
runWarn fnm_union "$AMBIGUOUS" --callgraph $APART -a collapse.info -a c.info \
    -o fnm_union.info
checkF fnm_union fnm_union.info \
    'FNA:1,1,f<char>|FNA:1,3,f<int>|FNM:1#1,1,f<char>|'
LCOV_FORCE_PARALLEL=1 runWarn fnm_union_par "$AMBIGUOUS" --callgraph $APART \
    --parallel 0 -a collapse.info -a c.info -o fnm_union_par.info
if [ -f fnm_union_par.info ] && ! diff -u fnm_union.info fnm_union_par.info ; then
    fail fnm_union_par "a parallel merge lost the merged names"
fi
# ..and an intersection keeps them on the alias which survives it
runWarn fnm_intersect "$AMBIGUOUS" --callgraph collapse.info \
    --intersect c.info -o fnm_intersect.info
checkF fnm_intersect fnm_intersect.info \
    'FNA:1,3,f<int>|FNM:1#0,1,f<char>|'

# A name merged into a name which is merged in turn goes with it, with its own
#   count - so the one it was merged into brings what is left of its count -
#   and the name kept is never one of its own merged names
sed -e 's/^FNA:1,1,f<char>$/&\nFNM:1#0,1,f<short>\nFNM:1#0,0,f<int>/' c.info \
    > chain.info
runWarn fnm_chain "$AMBIGUOUS" --callgraph -a chain.info -o fnm_chain.info
checkF fnm_chain fnm_chain.info \
    'FNA:1,2,f<int>|FNM:1#0,0,f<char>|FNM:1#0,1,f<short>|'

# The count of a merged name is a count as any other is:  normalized as it is
#   read..
sed -e 's/^FNA:1,1,f<char>$/&\nFNM:1#0,1.5,f<short>/' c.info > fraction.info
runWarn fnm_fraction "$AMBIGUOUS" --callgraph $APART -a fraction.info \
    -o fnm_fraction.info
checkF fnm_fraction fnm_fraction.info \
    'FNA:1,1,f<char>|FNM:1#0,1,f<short>|FNA:1,1,f<int>|'
# ..and one which is not a number is a format error
sed -e 's/^FNA:1,1,f<char>$/&\nFNM:1#0,many,f<short>/' c.info > badcount.info
checkFail fnm_badcount "function 'f<short>'" --callgraph -a badcount.info \
    -o fnm_badcount.info

# A merged name for an alias which has not been read yet is a format error -
#   whether the position is one the index has later, or the index is unknown
FNM_EARLY='found before that alias is defined'
for bad in '1#1,1,f<long>' '42#0,1,f<long>' ; do
    sed -e "s/^FNA:1,1,f<char>\$/FNM:$bad\n&/" c.info > early.info
    checkFail fnm_early "$FNM_EARLY" --callgraph -a early.info \
        -o fnm_early.info
done
# ..which, ignored, drops the record
runWarn fnm_early_ign "$FNM_EARLY" --callgraph --ignore-errors format \
    -a early.info -o fnm_early_ign.info
if [ -f fnm_early_ign.info ] && grep -q "^FNM:.*,f<long>\$" fnm_early_ign.info ; then
    fail fnm_early_ign "a merged name with no alias was kept"
fi

# A call to a merged name is a call to the name kept - here from a file which
#   uses the instantiation without defining it, read after the merge was done.
#   The site is renamed, so it is one call to 'f<int>' and not a call out of
#   the report, with the setting on or off
cat >proj/x.c <<'EOF'
#include "c.h"
extern template int f<char>(char);
int ext() { return f('a'); }
EOF
cat >x.info <<'EOF'
TN:
SF:proj/x.c
FNL:0,3,3
FNA:0,1,ext
FNC:0,3,20,0,1,f<char>
FNF:1
FNH:1
FNCF:1
FNCH:1
DA:3,1
LF:1
LH:1
end_of_record
EOF
for mode in on off ; do
    opt=''
    [ $mode == off ] && opt=$APART
    runWarn fnm_call_$mode "$AMBIGUOUS" --callgraph $opt -a collapse.info \
        -a x.info -o fnm_call_$mode.info
    if [ -f fnm_call_$mode.info ] &&
        ! grep -q -x -F 'FNC:0,3,20,0,1,f<int>' fnm_call_$mode.info ; then
        fail fnm_call_$mode "the call to a merged name was not a call to the name kept"
    fi
done
# ..and a renamed call keeps the line of the statement it is part of
sed -e 's/^FNC:0,3,/FNC:0^2,3,/' x.info > x_statement.info
runWarn fnm_call_statement "$AMBIGUOUS" --callgraph -a collapse.info \
    -a x_statement.info -o fnm_call_statement.info
if [ -f fnm_call_statement.info ] &&
    ! grep -q -x -F 'FNC:0^2,3,20,0,1,f<int>' fnm_call_statement.info ; then
    fail fnm_call_statement "the renamed call lost its statement line"
fi
# ..unless some file defines the name itself:  a definition is what a call
#   resolves to, and a merged name is only remembered
sed -e 's,proj/x.c,proj/y.c,' -e 's/^FNA:0,1,ext$/FNA:0,1,f<char>/' \
    -e '/^FNC/d' -e 's/^FNCF:1/FNCF:0/' -e 's/^FNCH:1/FNCH:0/' x.info > y.info
cp proj/x.c proj/y.c
runWarn fnm_shadow "$AMBIGUOUS" --callgraph -a collapse.info -a x.info \
    -a y.info -o fnm_shadow.info
if [ -f fnm_shadow.info ] &&
    ! grep -q -x -F 'FNC:0,3,20,0,1,f<char>' fnm_shadow.info ; then
    fail fnm_shadow "a call to a defined name went to a merged one"
fi

# Two versions which keep different names:  'c3.info' has an instantiation
#   'f<ab>' which 'c.info' has not, and which is shorter than 'f<int>' - so the
#   one merges into 'f<int>' and the other into 'f<ab>'.  Merged, the two are
#   one name, with every count..
sed -e 's/^FNA:1,1,f<int>$/&\nFNA:1,1,f<ab>/' \
    -e 's/^FNA:2,1,k<int>$/&\nFNA:2,1,k<ab>/' \
    -e 's/^FNC:2#1,3,40,1,1,f<int>$/&\nFNC:2#2,3,40,2,1,f<ab>/' c.info > c3.info
runWarn winners_c3 "$AMBIGUOUS" --callgraph -a c3.info -o c3_collapse.info
checkF winners_c3 c3_collapse.info \
    'FNA:1,3,f<ab>|FNM:1#0,1,f<char>|FNM:1#0,1,f<int>|'
for order in 'collapse.info c3_collapse.info' 'c3_collapse.info collapse.info'
do
    set -- $order
    runWarn winners_merge "$AMBIGUOUS" --callgraph -a $1 -a $2 \
        -o winners_merge.info
    checkF winners_merge winners_merge.info \
        'FNA:1,5,f<ab>|FNM:1#0,2,f<char>|FNM:1#0,2,f<int>|'
done
# ..and, the one the baseline of the other, the function is one function in
#   both, shown by the name the current version keeps - with a callgraph or
#   without one
checkWinners()
{
    # checkWinners label baseline current name-kept name-not-kept genhtml-opts
    local label=$1
    local base=$2
    local current=$3
    local name=`echo "$4" | sed -e 's/</\&lt;/g' -e 's/>/\&gt;/g'`
    local gone=`echo "$5" | sed -e 's/</\&lt;/g' -e 's/>/\&gt;/g'`
    shift 5
    $COVER $GENHTML_TOOL $LCOV_OPTS "$@" --ignore-errors inconsistent \
        --baseline-file $base -o html_$label $current > $label.log 2>&1
    if [ 0 != $? ] ; then
        fail $label "genhtml failed:" `grep -E 'ERROR' $label.log`
        return
    fi
    local page=html_$label/proj/c.h.func.html
    if [ "`fnTla $page $name`" != tlaCBC ] ; then
        fail $label "'$name' was not compared with its baseline"
    fi
    if grep -q -F ">$gone</a>" $page ; then
        fail $label "the baseline's '$gone' is a function of its own"
    fi
}
checkWinners winners_html collapse.info c3_collapse.info 'f<ab>' 'f<int>' \
    --callgraph
# ..where the call from 'k' to it is the same call in both:  the one new call is
#   that of the new instantiation 'k<ab>'.  'main' calls two of the aliases of
#   'k', so they are three groups, and a call every alias makes is listed
#   under each of them - with its anchor only once, on the row of the summary
#   above them which is that one unique site:  four rows, each with its count
CALLEES=html_winners_html/proj/c.h.callees.html
if [ -f $CALLEES ] ; then
    if [ `grep -c 'tlaGIC">' $CALLEES` != 4 ] ; then
        fail winners_html "the call from 'k' was not matched with its baseline"
    fi
    if [ "`grep -o 'id="group_k_[a-z]*_"' $CALLEES | tr '\n' ' '`" != \
        'id="group_k_ab_" id="group_k_char_" id="group_k_int_" ' ] ; then
        fail winners_html "expected the three groups of 'k'"
    fi
    if [ 1 != `grep -c 'id="site_3_40_1"' $CALLEES` ] ; then
        fail winners_html "expected the anchor of the call from 'k' once"
    fi
fi
checkWinners winners_rev c3_collapse.info collapse.info 'f<int>' 'f<ab>' \
    --callgraph
checkWinners winners_nocg c3_collapse.info collapse.info 'f<int>' 'f<ab>'
# ..and a baseline of several testcases, each of which is renamed
sed -e 's/^TN:.*/TN:t1/' collapse.info > collapse_tn.info
sed -e 's/^TN:.*/TN:t2/' collapse.info >> collapse_tn.info
checkWinners winners_tn collapse_tn.info c3_collapse.info 'f<ab>' 'f<int>'     --callgraph

# Many instantiations of one template, in two testcases:  half of them call 'g'
#   and half call 'v' from one place, and every one calls 'shared'.  They merge
#   into two names, each standing for the rest of its half, and the call they
#   all make is one call.  Nothing calls them, so each has the deduced-caller
#   flag
N=150
awk -v n=$N 'BEGIN {
    for (t = 1; t <= 2; ++t) {
        print "TN:t" t; print "SF:proj/many.h"
        print "FNL:0,1,1"; print "FNA:0,1,g"
        print "FNL:1,2,4"
        for (i = 0; i < n; ++i) print "FNA:1,1,t<a" i ">"
        for (i = 0; i < n; ++i) print "FNA:1,1,t<b" i ">"
        a = "0"; for (i = 1; i < n; ++i) a = a "." i
        b = n; for (i = n + 1; i < 2 * n; ++i) b = b "." i
        print "FNC:1#" a ",3,10,0," n ",g"
        print "FNC:1#" b ",3,10,1," n ",v"
        print "FNC:1,4,10,0," 2 * n ",shared"
        print "FNL:2,5,5"; print "FNA:2,1,v"
        print "FNL:3,6,6"; print "FNA:3,1,shared"
        print "FNF:4"; print "FNH:4"; print "FNCF:3"; print "FNCH:3"
        print "DA:1,1"; print "DA:3,1"; print "DA:5,1"; print "DA:6,1"
        print "LF:4"; print "LH:4"
        print "end_of_record"
    }
}' > many.info
printf 'int g(int);\ntemplate <class T> int t(T x)\n{\n  return x ? g(x) : v(x);\n  shared(x);\n}\nint v(int);\nint shared(int);\n' \
    > proj/many.h
runLcov many --callgraph -a many.info -o many.info.out
manyRecords()
{
    # the function index 1 records of one testcase section of the output
    awk -v tn="TN:$1" '/^TN:/ { keep = ($0 == tn) } keep' many.info.out |
        grep -E '^FN[AMC]:1[a-z0-9]*[#,]'
}
for tn in t1 t2 ; do
    actual=`manyRecords $tn | grep -v '^FNM:' | tr '\n' '|'`
    expect="FNA:1d,$N,t<a0>|FNA:1d,$N,t<b0>|FNC:1#0,3,10,0,$N,g|FNC:1#1,3,10,1,$N,v|FNC:1,4,10,0,$((2 * N)),shared|"
    if [ "$actual" != "$expect" ] ; then
        fail many_$tn "expected '$expect' but got '$actual'"
    fi
    if [ `manyRecords $tn | grep -c -E '^FNM:1#0,1,t<a[0-9]+>$'` != $((N - 1)) ] ||
        [ `manyRecords $tn | grep -c -E '^FNM:1#1,1,t<b[0-9]+>$'` != $((N - 1)) ] ; then
        fail many_$tn "each name kept does not stand for the rest of its half"
    fi
done

# Two templates whose instantiations call each other:  'k<a>' calls 'm<a>' and
#   'm<a>' calls 'k<a>', and the same for 'b'.  Merging 'k' first leaves the
#   calls to 'k<b>' to rename, and until then they must still be calls to that
#   function - or 'm<a>' and 'm<b>' would look like they call different ones
cat >mutual.info <<'EOF'
TN:
SF:proj/mutual.h
FNL:0,1,3
FNA:0,1,k<a>
FNA:0,1,k<b>
FNC:0#0,2,10,0,1,m<a>
FNC:0#1,2,10,1,1,m<b>
FNL:1,4,6
FNA:1,1,m<a>
FNA:1,1,m<b>
FNC:1#0,5,10,0,1,k<a>
FNC:1#1,5,10,1,1,k<b>
FNF:4
FNH:4
FNCF:4
FNCH:4
DA:1,1
DA:2,1
DA:4,1
DA:5,1
LF:4
LH:4
end_of_record
EOF
printf 'template <class T> int k(T x)\n{\n  return m(x);\n}\ntemplate <class T> int m(T x)\n{\n  return k(x);\n}\n' \
    > proj/mutual.h
runLcov mutual --callgraph -a mutual.info -o mutual.info.out
checkFunctionRecords mutual mutual.info.out <<'EOF'
SF:proj/mutual.h
FNA:0,2,k<a>
FNM:0#0,1,k<b>
FNC:0,2,10,0,2,m<a>
FNA:1,2,m<a>
FNM:1#0,1,m<b>
FNC:1,5,10,0,2,k<a>
FNCF:2
FNCH:2
EOF

# A call to a merged name is a call to the name kept:  here from a file which
#   is then removed, so that what is left is the 'x' call - in each testcase
for f in a b p1 p2 p3 ; do
    printf 'int x;\nint y;\nint z;\n' > proj/$f.c
done
for t in t1 t2 ; do
    cat <<EOF
TN:$t
SF:proj/a.c
FNL:0,1,3
FNA:0,2,k<a>
FNM:0#0,1,k<b>
FNF:1
FNH:1
DA:1,2
LF:1
LH:1
end_of_record
TN:$t
SF:proj/b.c
FNL:0,1,2
FNA:0,1,g
FNC:0,2,10,0,1,k<b>
FNF:1
FNH:1
FNCF:1
FNCH:1
DA:1,1
LF:1
LH:1
end_of_record
EOF
done > ext.info
runLcov ext_read --callgraph -a ext.info --ignore-errors unused -o ext_read.info
runLcov ext --callgraph --remove ext_read.info '*b.c' --ignore-errors unused \
    -o ext.info.out
checkFunctionRecords ext ext.info.out <<'EOF'
SF:proj/a.c
FNA:0x1d,2,k<a>
FNM:0#0,1,k<b>
FNCF:0
FNCH:0
SF:proj/a.c
FNA:0x1d,2,k<a>
FNM:0#0,1,k<b>
FNCF:0
FNCH:0
EOF

# ..and a name merged in three files is one which several files define:  the
#   call from 'p3.c' is to its own
for p in p1 p2 p3 ; do
    echo "TN:"
    echo "SF:proj/$p.c"
    echo "FNL:0,1,1"
    echo "FNA:0,2,f<a>"
    echo "FNM:0#0,1,f<b>"
    echo "FNL:1,2,3"
    echo "FNA:1,1,h"
    [ $p == p3 ] && echo "FNC:1,3,5,0,1,f<b>"
    echo "FNF:2"
    echo "FNH:2"
    if [ $p == p3 ] ; then
        echo "FNCF:1" ; echo "FNCH:1"
    else
        echo "FNCF:0" ; echo "FNCH:0"
    fi
    echo "DA:1,2" ; echo "DA:2,1" ; echo "LF:2" ; echo "LH:2"
    echo "end_of_record"
done > m3.info
runLcov m3 --callgraph -a m3.info -o m3.info.out
actual=`grep -E '^(SF|FNC):' m3.info.out | tr '\n' '|'`
expect="SF:proj/p1.c|SF:proj/p2.c|SF:proj/p3.c|FNC:1,3,5,0,1,f<a>|"
if [ "$actual" != "$expect" ] ; then
    fail m3 "expected '$expect' but got '$actual'"
fi

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'collapse2' $LOCAL_COVERAGE 0
fi

exit $STATUS
