#! /usr/bin/env bash

# The 'collapse_callgraph_alias' setting:  merging the aliases of a function
#   which the callgraph cannot tell apart.
#
# Each instantiation of a template is an alias of one FunctionEntry, and call
#   site attribution (see 'attribution.sh') keeps the calls each one made apart.
#   Where two aliases made the same calls - from the same places, to the same
#   functions - and were called from the same places, the report has nothing to
#   say about one which it does not say about the other, and the setting folds
#   them into one:  the shortest name - a lambda counting as longer than any
#   other - then the first in sort order, with the sum of the counts.  A file
#   nothing in the report says anything about the calls of is left alone:
#   there, aliases are alike because nothing was measured.  The name kept
#   remembers each name merged into it with that name's own count, so no
#   function coverage is lost, and the setting is on unless the configuration
#   turns it off.
#
# Everything here is a hand-written '.info' over a checked-in source, so it
#   needs no compiler.
#
# The test is in four parts, which run in parallel:  under '--coverage' the
#   whole of it took more than the harness's per-test timeout on a loaded node.
#   The sections keep their numbers:  collapse.sh runs 1 to 5 and 8,
#   collapse2.sh 6, collapse3.sh 7, collapse4.sh 9 and 10.  The helpers and
#   fixtures they share are in collapse_common.sh;  each part runs in its own
#   working directory (collapse<N>.d), so they cannot collide.

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf collapse.d
    exit 0
fi

WORKDIR=collapse.d
source ./collapse_common.sh

# ----------------------------------------------------------------------
echo "*** 1. what the callgraph cannot tell apart is merged"
# ----------------------------------------------------------------------
runWarn plain "$AMBIGUOUS" --callgraph $APART -a c.info -o plain.info
if [ -f plain.info ] && ( ! grep -q -x -F 'FNA:4,0,h<long>' plain.info ||
                              grep -q '^FNM:' plain.info ) ; then
    fail plain "with the setting off, the aliases were merged"
fi

runWarn collapse "$AMBIGUOUS" --callgraph -v -a c.info -o collapse.info
checkFunctionRecords collapse collapse.info <<'EOF'
SF:proj/a1.c
FNA:0d,1,s
FNA:1d,1,z<a>
FNCF:0
FNCH:0
SF:proj/a2.c
FNA:0d,1,s
FNA:1d,1,z<a>
FNCF:0
FNCH:0
SF:proj/c.h
FNA:0,3,g
FNA:1,2,f<int>
FNM:1#0,1,f<char>
FNC:1,2,40,0,2,g
FNA:2,1,k<char>
FNA:2,1,k<int>
FNC:2,3,40,1,2,f<int>
FNA:3d,1,main
FNC:3,4,21,0,1,k<int>
FNC:3,4,28,0,1,k<char>
FNA:4,0,h<int>
FNM:4#0,0,h<long>
FNA:5ed,1,m<char>
FNA:5d,1,m<int>
FNA:6x2,2,n<char>
FNA:6,0,n<int>
FNA:7x3,3,p<a>
FNM:7#0,2,p<b>
FNA:8,2,q<int>
FNM:8#0,1,q<char>
FNC:8,9,40,0,2,s
FNA:9d,1,r<char>
FNA:9d,1,r<int>
FNC:9#0,10,40,0,1,v
FNC:9#1,10,40,1,1,g
FNA:10d,1,z<a>
FNA:10d,1,z<b>
FNA:11,1,v
FNCF:7
FNCH:7
SF:proj/u.c
FNA:0,1,w<char>
FNA:0,1,w<int>
FNC:0,2,40,1,2,q<int>
FNA:1d,1,use
FNC:1,3,20,0,1,w<int>
FNC:1,3,27,0,1,w<char>
FNCF:3
FNCH:3
EOF
# ..and says, at verbosity 1, what it merged and why it did not
checkLog collapse collapse.log \
    "merged 'f<char>' into 'f<int>'" "merged 'h<long>' into 'h<int>'" \
    "merged 'p<b>' into 'p<a>'" "merged 'q<char>' into 'q<int>'" \
    "not merging 'm<char>', 'm<int>':  they differ in the 'e' flag" \
    "not merging 'n<char>', 'n<int>':  they differ in the 'x' flag" \
    "1 group(s) of aliases not merged only because their 'e' flags differ, 1 only because their 'x' flags differ"
if grep -q -E "merged '(k|r|z)<" collapse.log ; then
    fail collapse "merged aliases which the callgraph tells apart"
fi

# ..the same on a merge done across a fork
LCOV_FORCE_PARALLEL=1 runWarn collapse_par "$AMBIGUOUS" --callgraph \
    --parallel 0 -a c.info -o collapse_par.info
if [ -f collapse_par.info ] && ! diff -u collapse.info collapse_par.info ; then
    fail collapse_par "a parallel merge collapsed differently"
fi

# ----------------------------------------------------------------------
echo "*** 2. the setting, from a configuration file and without a callgraph"
# ----------------------------------------------------------------------
echo 'collapse_callgraph_alias = 0' > apart.rc
runWarn rc "$AMBIGUOUS" --config-file apart.rc --callgraph \
    -a c.info -o rc.info
if [ -f rc.info ] && ! diff -u plain.info rc.info ; then
    fail rc "'collapse_callgraph_alias = 0' in a configuration file merged"
fi
# ..and with no callgraph there is nothing to merge by, and nothing to say
runLcov nocg -a c.info -o nocg.info
runLcov nocg_apart $APART -a c.info -o nocg_apart.info
if [ -f nocg.info ] && [ -f nocg_apart.info ] &&
       ! diff -u nocg_apart.info nocg.info ; then
    fail nocg "aliases were merged without callgraph coverage"
fi
# ..while names merged already are still written:  they are what a name stands
#   for, which a report of functions alone shows too
runLcov fnm_nocg -a collapse.info -o fnm_nocg.info
if [ -f fnm_nocg.info ] && ! grep -q -x -F 'FNM:1#0,1,f<char>' fnm_nocg.info
then
    fail fnm_nocg "the merged names were not written without a callgraph"
fi

# ----------------------------------------------------------------------
echo "*** 3. every testcase is merged as the summary is"
# ----------------------------------------------------------------------
sed -e 's/^TN:$/TN:one/' c.info > one.info
sed -e 's/^TN:$/TN:two/' c.info > two.info
runWarn tests "$AMBIGUOUS" --callgraph -a one.info -a two.info -o tests.info
# each testcase has what one input has, so its records are those above - and
#   the 'd' flag, which is a property of the summary, is on each of them
if [ -f tests.info ] ; then
    for t in one two ; do
        awk -v T="TN:$t" '/^TN:/ { keep = ($0 == T) } keep' tests.info |
            sed -e "s/^TN:$t\$/TN:/" -e 's/^FNA:\([0-9]*[ex]*[0-9]*\)d*,[0-9]*,/FNA:\1,/' \
                > $t.records
        sed -e 's/^FNA:\([0-9]*[ex]*[0-9]*\)d*,[0-9]*,/FNA:\1,/' collapse.info \
            > collapse.records
        if ! diff -u <(grep -E '^(SF|FNA|FNM|FNC)' collapse.records) \
                     <(grep -E '^(SF|FNA|FNM|FNC)' $t.records) ; then
            fail tests "testcase '$t' was not merged as the summary was"
        fi
    done
fi
LCOV_FORCE_PARALLEL=1 runWarn tests_par "$AMBIGUOUS" --callgraph \
    --parallel 0 -a one.info -a two.info -o tests_par.info
if [ -f tests_par.info ] && ! diff -u tests.info tests_par.info ; then
    fail tests_par "a parallel merge collapsed the testcases differently"
fi

# ----------------------------------------------------------------------
echo "*** 4. genhtml merges the baseline and the current data each on its own"
# ----------------------------------------------------------------------
# In the baseline 'f<char>' has an 'x' flag, so there it is not merged;  in the
#   current data it is.  The baseline then takes the names the current data
#   kept, so its 'f<char>' is compared with the current 'f<int>':  no page
#   shows 'f<char>' other than in the tooltip of the name it was merged into
sed -e 's/^FNA:1,1,f<char>$/FNA:1x1,1,f<char>/' c.info > base.info
$COVER $GENHTML_TOOL $LCOV_OPTS --callgraph \
    --ignore-errors inconsistent --baseline-file base.info \
    -o html c.info 2>&1 | tee html.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail html "genhtml failed:" `grep -E 'ERROR' html.log`
else
    if shown html/proj/c.h.func.html | grep -q -F 'f&lt;char&gt;' ; then
        fail html "the baseline's 'f<char>' was not compared with 'f<int>'"
    fi
    if ! grep -q -F '<span class="mergedNamesName">f&lt;char&gt;</span>' \
            html/proj/c.h.func.html ; then
        fail html "'f<int>' does not say that it stands for 'f<char>'"
    fi
    if shown html/proj/*.callers.html html/proj/*.callees.html |
            grep -q -F '>f&lt;char&gt;' ; then
        fail html "the current 'f<char>' was not merged"
    fi
fi

# ----------------------------------------------------------------------
echo "*** 5. '--filter function' shows the callers of a function as one list"
# ----------------------------------------------------------------------
# With the aliases kept apart in the data, the page lists the function under
#   one name, and so lists its callers
#   once:  no caption per alias, one row - and one call site of its rate - for
#   the location which called both 'f's, and one row for the calls from outside the report which each 'p' and
#   each 'm' received
callerRows()
{
    # the cells of a caller page, '|'-separated, one function to a line
    sed -n '/Callee/,$p' $1 |
        sed -e 's/<[^>]*>/ /g' -e 's/&nbsp;/ /g' -e 's/&lt;/</g' \
            -e 's/&gt;/>/g' -e 's/  */ /g' -e 's/^ //' -e 's/ $//' |
        grep -v '^$' | tr '\n' '|' | sed -e 's/100.0 % (/\n&/g'
    echo
}
for f in plain function ; do
    filter=
    [ $f == function ] && filter='--filter function'
    $COVER $GENHTML_TOOL $LCOV_OPTS --callgraph $APART $filter \
        --ignore-errors inconsistent -o html_$f c.info 2>&1 | tee html_$f.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail html_$f "genhtml failed:" `grep -E 'ERROR' html_$f.log`
    fi
    callerRows html_$f/proj/c.h.callers.html > html_$f.rows
done
# ..where without it each alias has a list of its own
checkLog html_plain html_plain.rows \
    '|Callers of alias f<char>|k<int>|c.h:3:40|1|Callers of alias f<int>|k<int>|c.h:3:40|1|' \
    '|Callers of alias p<a>|<external callers>|1|Callers of alias p<b>|<external callers>|2|'
checkLog html_function html_function.rows \
    '(1 / 1)|k<int>|c.h:3:40|2|g|' \
    '(2 / 2)|main|c.h:4:21|1|main|c.h:4:28|1|m<int> external callers only|-|<deduced external callers>|(2)|' \
    'n<int> external callers only|-|<external callers>|2|' \
    'p<a> external callers only|-|<external callers>|3|' \
    '(1 / 1)|w<int>|u.c:2:40|2|'
if grep -q 'Callers of alias' html_function.rows ; then
    fail html_function "'--filter function' listed the callers of an alias"
fi

# ----------------------------------------------------------------------
echo "*** 8. the name kept is called from each place the merged names were"
# ----------------------------------------------------------------------
# 'u' calls 'y' from two places, so each instantiation of 'y' is called from
#   both:  they merge, and 'y<int>' has the callers of both, in the order of
#   the places they call from.  'main' calls the two 'u's from two places, so
#   those are not merged
cat >proj/y.h <<'EOF'
template <class T> int y(T x) { return x; }
template <class T> int u(T x) { return y(x) + y(x); }
int main() { return u(1) + u('a'); }
EOF
cat >y.info <<'EOF'
TN:
SF:proj/y.h
FNL:0,1,1
FNA:0,2,y<char>
FNA:0,2,y<int>
FNL:1,2,2
FNA:1,1,u<char>
FNA:1,1,u<int>
FNC:1#0,2,40,0,1,y<char>
FNC:1#0,2,47,0,1,y<char>
FNC:1#1,2,40,1,1,y<int>
FNC:1#1,2,47,1,1,y<int>
FNL:2,3,3
FNA:2,1,main
FNC:2,3,21,0,1,u<int>
FNC:2,3,28,0,1,u<char>
FNF:3
FNH:3
FNCF:6
FNCH:6
DA:1,1
DA:2,1
DA:3,1
LF:3
LH:3
end_of_record
EOF
runLcov two_places --callgraph -a y.info -o two_places.info
checkFunctionRecords two_places two_places.info <<'EOF'
SF:proj/y.h
FNA:0,4,y<int>
FNM:0#0,2,y<char>
FNA:1,1,u<char>
FNA:1,1,u<int>
FNC:1,2,40,1,2,y<int>
FNC:1,2,47,1,2,y<int>
FNA:2d,1,main
FNC:2,3,21,0,1,u<int>
FNC:2,3,28,0,1,u<char>
FNCF:4
FNCH:4
EOF
$COVER $GENHTML_TOOL $LCOV_OPTS --callgraph -o html_two_places y.info \
    > html_two_places.log 2>&1
if [ 0 != $? ] ; then
    fail html_two_places "genhtml failed:" `grep -E 'ERROR' html_two_places.log`
fi
# the callers of 'y<int>':  the site each is at, and its count
CALLERS=`awk '/id="caller_y_int__/ { f = 1 }
    f && match($0, />y\.h:[0-9]+:[0-9]+</) {
        s = substr($0, RSTART + 5, RLENGTH - 6) }
    f && s && match($0, /call">[0-9]+</) {
        printf "%s:%s ", s, substr($0, RSTART + 6, RLENGTH - 7); s = "" }
    /<\/table>/ { f = 0 }' \
    html_two_places/proj/y.h.callers.html`
if [ "$CALLERS" != '2:40:2 2:47:2 ' ] ; then
    fail html_two_places "callers of 'y<int>': '$CALLERS'"
fi

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'collapse' $LOCAL_COVERAGE 0
fi

exit $STATUS
