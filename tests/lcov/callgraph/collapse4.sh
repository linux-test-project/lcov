#! /usr/bin/env bash
# The 'collapse_callgraph_alias' setting - part 4 of 4:  sections 9 and 10,
#   which name is kept, and the category of a row of merged sites.
#   See collapse.sh.

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf collapse4.d
    exit 0
fi

WORKDIR=collapse4.d
source ./collapse_common.sh

# ----------------------------------------------------------------------
echo "*** 9. which name is kept, and a file whose calls were not measured"
# ----------------------------------------------------------------------
# Each function of 'nc.c' has two aliases which make the same call:  the
#   shortest name is kept - 'x<aa>' and 'x<bb>' are as long as each other, so
#   the first in sort order - and a lambda counts as longer than any other
#   name.  'nd.c' is the same file with nothing measured about its calls:  no
#   call site, and nothing calls into it - and with names of its own, as a name
#   two files define is left alone anyway.  There, nothing tells its aliases
#   apart because nothing was measured, so none of them is merged
for f in nc nd ; do
    callee=u
    [ $f == nd ] && callee=v
    printf 'int %s() { return 0; }\n' $callee > proj/$f.c
    for i in 2 3 4 ; do
        echo "int t$i() { return $callee(); }" >> proj/$f.c
    done
    cat > $f.in <<EOF
TN:
SF:proj/$f.c
FNL:0,1,1
FNA:0,4,$callee
FNL:1,2,2
FNA:1,1,t<b>
FNA:1,1,t<a>
FNC:1,2,10,0,2,$callee
FNL:2,3,3
FNA:2,1,x<bb>
FNA:2,1,x<aa>
FNC:2,3,10,0,2,$callee
FNL:3,4,4
FNA:3,1,a{lambda(int)#1}
FNA:3,1,a_long_named_function
FNC:3,4,10,0,2,$callee
FNF:7
FNH:7
FNCF:3
FNCH:3
DA:1,4
DA:2,2
DA:3,2
DA:4,2
LF:4
LH:4
end_of_record
EOF
done
cp nc.in nc.info
grep -v '^FNC' nd.in | sed -e 's/,\([a-z]\)\([<{_]\)/,n\1\2/' > nd.info
runLcov names -a nc.info -a nd.info --callgraph -o names.info &&
    checkFunctionRecords names names.info <<'EOF'
SF:proj/nc.c
FNA:0,4,u
FNA:1d,2,t<a>
FNM:1#0,1,t<b>
FNC:1,2,10,0,2,u
FNA:2d,2,x<aa>
FNM:2#0,1,x<bb>
FNC:2,3,10,0,2,u
FNA:3d,2,a_long_named_function
FNM:3#0,1,a{lambda(int)#1}
FNC:3,4,10,0,2,u
FNCF:3
FNCH:3
SF:proj/nd.c
FNA:0,4,v
FNA:1,1,nt<a>
FNA:1,1,nt<b>
FNA:2,1,nx<aa>
FNA:2,1,nx<bb>
FNA:3,1,na_long_named_function
FNA:3,1,na{lambda(int)#1}
EOF
# ..and in genhtml, a function table row for each alias of 'nd.c', with
#   nothing to say about calls
runGenhtmlNames()
{
    $COVER $GENHTML_TOOL $LCOV_OPTS --callgraph --show-proportion \
        --ignore-errors inconsistent "$@" 2>&1 | tee html_names.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail html_names "genhtml failed:" `grep -E 'ERROR' html_names.log`
    fi
}
runGenhtmlNames -o html_names nc.info nd.info
if [ -f html_names/proj/nd.c.func.html ] ; then
    if [ 6 != `grep -c 'class="coverFnAlias"' html_names/proj/nd.c.func.html` ]
    then
        fail html_names "expected a row for each alias of 'nd.c'"
    fi
    if grep -q 'group_' html_names/proj/nd.c.func.html ; then
        fail html_names "an alias of 'nd.c' was shown as a group"
    fi
fi

# A baseline captured without the callgraph, against a current which has it:
#   the aliases of 'f' are two groups in the current data - 'f<int>' calls
#   'g', the other two call 'h' - and in the baseline they are not merged at
#   all, nothing being measured there.  Each alias of the baseline is compared
#   with the group it is in now, so an unchanged function is unchanged:  no
#   function is new or lost, and only the calls - which the baseline has none
#   of - are
printf 'int g() { return 0; }\nint h() { return 1; }\n' > proj/grp.c
printf 'template <class T> int f(T x)\n{\n' >> proj/grp.c
printf '  return sizeof(T) == 1 ? g() :\n         h();\n}\n' >> proj/grp.c
cat > grp.info <<'EOF'
TN:
SF:proj/grp.c
FNL:0,1,1
FNA:0,5,g
FNL:1,2,2
FNA:1,0,h
FNL:2,3,7
FNA:2,2,f<int>
FNA:2,3,f<char>
FNA:2,0,f<long>
FNC:2#0,5,27,0,3,g
FNC:2#1.2,6,10,0,0,h
FNF:5
FNH:3
FNCF:2
FNCH:1
DA:1,5
DA:2,0
DA:3,5
DA:5,5
DA:6,0
LF:5
LH:3
end_of_record
EOF
grep -v '^FNC' grp.info > grp_base.info
runGenhtmlNames -o html_grp --baseline-file grp_base.info grp.info
checkLog html_grp html_names.log '    function: UBC:1 CBC:3' \
    '    callgraph: UIC:1 GIC:1'
# ..and the function table has a row for each group under the function:  its
#   category, its count - 'f<char>' and the 'f<long>' merged into it - and its
#   own call sites, leading to its rows on the callees page.  The function's
#   row has all of them
checkLog html_grp html_grp/proj/grp.c.func.html \
    'grp.c.callees.html#func_f_int_" title="Click to go to the call sites of this function">50.0&nbsp;% (1 / 2)' \
    'grp.c.callees.html#group_f_char_" title="Click to go to the call sites of this alias group">0.0&nbsp;% (0 / 1)' \
    'grp.c.callees.html#group_f_int_" title="Click to go to the call sites of this alias group">100.0&nbsp;% (1 / 1)'
if [ -f html_grp/proj/grp.c.func.html ] &&
    [ 2 != `grep -A2 'class="coverFnAlias"' html_grp/proj/grp.c.func.html |
              grep -c -E 'coverFnAliasHi">(3|2)<'` ] ; then
    fail html_grp "expected the count of each group"
fi
# ..and on the callees page the function's summary block comes first:  one row
#   per unique call site of all of its groups, the uncovered one first, with
#   the anchors of the sites - and then the name cell of each group, beside
#   its own calls
GROUP_ROWS=`perl -ne 'print("$1: $2 ")
                      if m{class="calleeFnAlias"[^>]*id="(group_[^"]*)"><a[^>]*>([^<]*)<};
                  print("$1 ") if m{<td[^>]*id="(site_[0-9_]*)"}' \
            html_grp/proj/grp.c.callees.html 2>/dev/null`
if [ "$GROUP_ROWS" != 'site_6_10 site_5_27 group_f_char_: f&lt;char&gt; group_f_int_: f&lt;int&gt; ' ] ; then
    fail html_grp "unexpected groups on the callees page: '$GROUP_ROWS'"
fi
# ..and on both pages the first row of the function is that of its summary
#   block:  the proportion of all of its callers and of all of its call sites
#   span the block, and its name leads to its definition.  On the callers page
#   the block is the one row of the callers outside the report, the deduced
#   calls of both groups summed, and the proportion of the other direction leads
#   to the summary block of the callees page.  On the callees page it is the
#   two unique sites, and the category and count of the uncovered one lead to
#   the next row which has them:  the first row of the group 'f<char>', which
#   has no anchor of its own but the group's
for page in callers callees ; do
    PAGE=html_grp/proj/grp.c.$page.html
    [ -f $PAGE ] || continue
    SUMMARY=`perl -0 -ne 'if (m{<tr[^>]*class="callgraphFirstRow">\n(.*?)</tr>}s) {
                              my $row = $1;
                              my @links = ($row =~ m{href="([^"]*)"}g);
                              my $empty = () = $row =~
                                  m{<td class="coverCallgraph"></td>}g;
                              my @rates = ($row =~ m{\(\d+ / \d+\)}g);
                              print("@links|$empty|@rates");
                          }' $PAGE`
    if [ $page == callers ] ; then
        expect='grp.c.callees.html#func_f_int_ grp.c.gcov.html#L1|2|(1 / 2)'
    else
        expect='grp.c.gcov.html#L1 grp.c.gcov.html#L6 ../proj/grp.c.callers.html#func_h #group_f_char_ #group_f_char_|0|(1 / 2)'
    fi
    if [ "$SUMMARY" != "$expect" ] ; then
        fail html_grp "unexpected row of the function on the $page page: '$SUMMARY'"
    fi
done
checkLog html_grp html_grp/proj/grp.c.callees.html \
    '<td class=coverPerLo rowspan="2">50.0&nbsp;% (1 / 2)</td>' \
    '<tr class="callgraphGroupRow">'
# ..and the rows of each group are set off by subdued colours:  the two group
#   rows of the function table are marked as such, and so is the one row of
#   each group on either page - and not the rows of the summary block above
#   them
for page in func callers callees ; do
    PAGE=html_grp/proj/grp.c.$page.html
    [ -f $PAGE ] || continue
    if [ 2 != `grep -c -E '<tr class="(fn|callgraph)GroupRow">' $PAGE` ] ; then
        fail html_grp "expected the two group rows of the $page page to be marked"
    fi
done
# ..by the stylesheet:  the neutral cells in the pale grey of the alias rows of
#   the function table, the call cells paler still, the proportions and counts
#   in the owner colours, and each category halfway to the page background - a
#   named colour as it is
checkCss()
{
    local css=$1
    shift
    for rule in "$@" ; do
        if ! RULE="$rule" perl -0 -ne 'exit(index($_, $ENV{RULE}) < 0)' $css
        then
            fail css "missing from $css: '$rule'"
        fi
    done
}
checkCss html_grp/gcov.css \
    "td.calleeFnAlias
{
  text-align: left;
  vertical-align: top;
  padding-left: 30px;
  padding-right: 20px;
  color: #284fa8;
  background-color: #E5DBDB;" \
    "tr.callgraphGroupRow td.coverCallgraph
{
  padding-left: 30px;
  background-color: #F2EEEE;" \
    "tr.callgraphGroupRow td.coverCallgraphLo
{
  background-color: #EC7063;" \
    "tr.callgraphGroupRow td.coverCallgraphHi,
tr.callgraphGroupRow td.calleeXref,
tr.callgraphGroupRow td.calleeXrefAlt,
tr.fnGroupRow td.coverFn
{
  background-color: #E5DBDB;" \
    "tr.callgraphGroupRow td.coverPerHi,
tr.fnGroupRow td.coverPerHi
{
  background-color: #82E0AA;" \
    "tr.callgraphGroupRow td.coverPerMed,
tr.fnGroupRow td.coverPerMed
{
  background-color: #F9E79F;" \
    "tr.callgraphGroupRow td.coverPerLo,
tr.fnGroupRow td.coverPerLo
{
  background-color: #EC7063;" \
    "tr.callgraphGroupRow td.tlaUIC,
tr.callgraphGroupRow a.tlaBgUIC,
tr.fnGroupRow td.tlaUIC {
  background-color: #F6D497;" \
    "tr.fnGroupRow td.tlaEUC {
  background-color: white;"
# ..and in dark mode, halfway to its background
runGenhtmlNames -o html_grp_dark --dark-mode --baseline-file grp_base.info \
    grp.info
checkCss html_grp_dark/gcov.css \
    "tr.fnGroupRow td.tlaUIC {
  background-color: #553B0C;"
# ..where the callers page has each group leading to its own rows on the
#   callees page
checkLog html_grp html_grp/proj/grp.c.callers.html \
    '<td class=coverPerLo><a href="grp.c.callees.html#group_f_char_" title="Click to go to list of callees">0.0&nbsp;% (0 / 1)</a></td>' \
    '<td class=coverPerHi><a href="grp.c.callees.html#group_f_int_" title="Click to go to list of callees">100.0&nbsp;% (1 / 1)</a></td>'
# ..and a call of the function which left the boundary of the report is a call
#   of none of its groups:  the last row of the summary block, above the
#   groups, none of which has it
sed -e 's/^FNL:2,/FNL:2c,/' grp.info > grp_ext.info
runGenhtmlNames -o html_grp_ext grp_ext.info
EXT_ROWS=`perl -ne 'print("$1 ") if m{class="(calleeFnAlias)"[^>]*>};
                    print("ext ") if m{&lt;external callee&gt;}' \
            html_grp_ext/proj/grp.c.callees.html 2>/dev/null`
if [ "$EXT_ROWS" != 'ext calleeFnAlias calleeFnAlias ' ] ; then
    fail html_grp_ext "unexpected rows of the function on the callees page: '$EXT_ROWS'"
fi

# ..and with the groups suppressed, each page has the function's summary block
#   alone, and says so above the table.  The name of the function stands for
#   every alias of all of its groups - the mark on it counts them, and its
#   tooltip lists the others in alphabetical order - and nothing leads to a
#   group, on the call site pages or from the function table
runGenhtmlNames -o html_grp_supp --rc suppress_alias_groups=1 \
    --baseline-file grp_base.info grp.info
for page in callers callees func ; do
    PAGE=html_grp_supp/proj/grp.c.$page.html
    if [ ! -f $PAGE ] ; then
        fail html_grp_supp "$PAGE was not written"
        continue
    fi
    if grep -q -E 'group_|calleeFnAlias|callgraphGroupRow' $PAGE ; then
        fail html_grp_supp "an alias group is shown on the $page page"
    fi
    [ $page == func ] && continue
    checkLog html_grp_supp $PAGE \
        "<td class=\"callgraphNote\" colspan=\"7\">Alias groups suppressed - see 'suppress_alias_groups' configuration file option</td>" \
        '<a href="grp.c.gcov.html#L1">f&lt;int&gt;</a><sup class="mergedNames">3<span class="mergedNamesList"><span class="mergedNamesHead">f&lt;int&gt; stands for 3 names - merged into it:</span><span class="mergedNamesRow"><span class="mergedNamesCount">3:</span><span class="mergedNamesName">f&lt;char&gt;</span></span><span class="mergedNamesRowAlt"><span class="mergedNamesCount">0:</span><span class="mergedNamesName">f&lt;long&gt;</span></span></span></sup>'
done
checkLog html_grp_supp html_grp_supp/proj/grp.c.func.html \
    '<td class=coverPerLo><a href="grp.c.callees.html#func_f_int_" title="Click to go to the call sites of this function">50.0&nbsp;% (1 / 2)</a></td>' \
    '<td class=coverPerLo>0.0&nbsp;% (0 / 1)</td>' \
    '<td class=coverPerHi>100.0&nbsp;% (1 / 1)</td>'
# ..and a page with no function shown as groups has no note
runGenhtmlNames -o html_nd_supp --rc suppress_alias_groups=1 nc.info nd.info
for page in callers callees ; do
    PAGE=html_nd_supp/proj/nc.c.$page.html
    if [ ! -f $PAGE ] || grep -q -F 'Alias groups suppressed' $PAGE ; then
        fail html_grp_supp "the note is on the $page page of 'nc.c', which has no groups"
    fi
done

# ..and a caller which calls one group twice from one place - one call
#   which reached it and one which did not - and the other group once, and
#   not at all.  In the group, the two are one row, which was hit:  'GIC',
#   since the category of a row agrees with its count.  In the summary they are
#   one unique site which was hit:  'GIC', with the count of both - below the
#   other site, which was not hit.  The callers outside the report are one row
#   of the summary, summed over both groups
printf 'void m()\n{\n  f((char)1); f((char)2);\n  f(1);\n}\n' > proj/grpm.c
cp grp.info grp_fold.info
cat >> grp_fold.info <<'EOF'
TN:
SF:proj/grpm.c
FNL:0,1,5
FNA:0,1,m
FNC:0,3,3,0,1,f<char>
FNC:0,3,3,1,0,f<char>
FNC:0,4,3,0,0,f<int>
FNF:1
FNH:1
FNCF:2
FNCH:1
DA:1,1
DA:3,1
DA:4,1
LF:3
LH:3
end_of_record
EOF
runGenhtmlNames -o html_grp_fold --baseline-file grp_base.info grp_fold.info
FOLD_ROWS=`perl -0 -ne 'while (m{<tr id="caller_f_int__(\d+)"[^>]*>(.*?)</tr>}sg) {
                            my ($n, $row) = ($1, $2);
                            my ($at) = $row =~ m{>(grpm\.c:\d+:\d+)<};
                            my ($tla) = $row =~ m{class="tla(\w+)"};
                            print("$n:$at:$tla ");
                        }
                        print("ext:$1 ")
                            while m{<td class="coverCallgraph\w*[^>]*>\((\d+)\)</td>}g' \
            html_grp_fold/proj/grp.c.callers.html 2>/dev/null`
if [ "$FOLD_ROWS" != '0:grpm.c:4:3:UIC 1:grpm.c:3:3:GIC 2:grpm.c:3:3:GIC 3:grpm.c:4:3:UIC ext:4 ext:2 ext:2 ext:2 ' ] ; then
    fail html_grp_fold "unexpected rows of the callers of 'f': '$FOLD_ROWS'"
fi
checkLog html_grp_fold html_grp_fold/proj/grp.c.callers.html \
    '<td class="tlaGIC"><a href="#caller_g_0" title="click for the next hit call">1</a></td>'
# ..and the callgraph numbers of the report are those of the rows the pages
#   show:  the three records of 'grpm.c' are its two rows, and 'grp.c' is the
#   two rows of the summary block of 'f'
checkLog html_grp_fold html_names.log \
    '  lines=3 hit=3 functions=1 hit=1 callgraph=2 hit=1' \
    '  lines=5 hit=3 functions=5 hit=3 callgraph=2 hit=1' \
    '  callgraph...: 50.0% (2 of 4 callees)'

# With 'show_callgraph_summary = 0' a function shown as groups has no summary
#   block:  its groups are listed as functions are, one after the other, with
#   no indent and none of the subdued colours.  They share the colour of the
#   function in the alternation of the page and the rule above it, and the
#   first of them carries the anchor of the function.  Each group is counted:
#   'grp.c' is the 2 rows of 'f<char>' and 'f<int>', which share no site
runGenhtmlNames -o html_grp_nosum --rc show_callgraph_summary=0 \
    --baseline-file grp_base.info grp.info
checkLog html_grp_nosum html_names.log \
    '  lines=5 hit=3 functions=4 hit=3 callgraph=2 hit=1' \
    '    callgraph: UIC:1 GIC:1'
for page in callers callees ; do
    PAGE=html_grp_nosum/proj/grp.c.$page.html
    if [ ! -f $PAGE ] ; then
        fail html_grp_nosum "$PAGE was not written"
        continue
    fi
    if grep -q -E 'calleeFnAlias|callgraphGroupRow|Alias groups suppressed' \
            $PAGE ; then
        fail html_grp_nosum "a group of the $page page is shown as a summary's"
    fi
    # the name cell of each group, in the order of the page:  the least
    #   covered first - on the callees page 'f<char>', which calls nothing
    #   which was taken.  On the callers page both are called from outside the
    #   report only, and are in name order.  Whether its row has the rule above
    #   it and whether its cell has the anchor of the function
    NOSUM=`perl -0 -ne 'while (m{<tr([^>]*)>((?:(?!</tr>).)*?<td class="(calleeFn\w*)"[^>]*id="(group_\w+)">(<span id="func_\w+">)?)}sg) {
                            my ($tr, $class, $id, $func) = ($1, $3, $4, $5);
                            print("$id:$class:",
                                  ($tr =~ /callgraphFirstRow/ ? "rule" : "-"),
                                  ($func ? ":func" : ""), " ");
                        }' $PAGE`
    if [ "$NOSUM" != 'group_f_char_:calleeFn:rule:func group_f_int_:calleeFn:- ' ] ; then
        fail html_grp_nosum "unexpected groups on the $page page: '$NOSUM'"
    fi
done
# ..and each group has its own row of callers from outside the report, and
#   the note beside its name
if [ -f html_grp_nosum/proj/grp.c.callers.html ] ; then
    if [ 3 != `grep -c '&lt;deduced external callers&gt;' html_grp_nosum/proj/grp.c.callers.html` ] ; then
        fail html_grp_nosum "expected a row of external callers for each group and 'g'"
    fi
    if [ 3 != `grep -c 'class="calleeFnNote"' html_grp_nosum/proj/grp.c.callers.html` ] ; then
        fail html_grp_nosum "expected the note on the callers of each group and 'g'"
    fi
fi
# ..and the function table links the function to its first group, where the
#   anchor of the function now is, and its proportion is the sum of theirs
checkLog html_grp_nosum html_grp_nosum/proj/grp.c.func.html \
    'grp.c.callees.html#func_f_int_" title="Click to go to the call sites of this function">50.0&nbsp;% (1 / 2)' \
    'grp.c.callees.html#group_f_char_" title="Click to go to the call sites of this alias group">0.0&nbsp;% (0 / 1)'

# ..and where groups share a site, it is a row of each of them, and counted
#   by each:  the call from 'm' sets 'f<char>' apart from 'f<long>', and both
#   of them call 'h' at 6:10, so 'grp.c' has 3 rows.  Two groups of the same
#   rate are in the order of the larger denominator, then of their names, on
#   every sort order of the page
runGenhtmlNames -o html_grp_fold_nosum --rc show_callgraph_summary=0 \
    --baseline-file grp_base.info grp_fold.info
checkLog html_grp_fold_nosum html_names.log \
    '  lines=3 hit=3 functions=1 hit=1 callgraph=2 hit=1' \
    '  lines=5 hit=3 functions=5 hit=3 callgraph=3 hit=1' \
    '    callgraph: UIC:2 GIC:1' \
    '  callgraph...: 40.0% (2 of 5 callees)'
for page in callees callees-c callees-x ; do
    ORDER=`perl -ne 'print("$1 ") while m{id="(group_\w+)"}g' \
               html_grp_fold_nosum/proj/grp.c.$page.html 2>/dev/null`
    if [ "$ORDER" != 'group_f_char_ group_f_long_ group_f_int_ ' ] ; then
        fail html_grp_fold_nosum "unexpected order of the groups on $page: '$ORDER'"
    fi
done
checkLog html_grp_fold_nosum html_grp_fold_nosum/proj/grp.c.func.html \
    'grp.c.callees.html#func_f_int_" title="Click to go to the call sites of this function">33.3&nbsp;% (1 / 3)'
# ..and a call of the function from another file leads to the group it calls
checkLog html_grp_fold_nosum html_grp_fold_nosum/proj/grpm.c.callees.html \
    'href="../proj/grp.c.callers.html#group_f_char_"' \
    'href="../proj/grp.c.callers.html#group_f_int_"'

# ..and the call which left the boundary of the report is the last row of the
#   first group
runGenhtmlNames -o html_grp_ext_nosum --rc show_callgraph_summary=0 \
    grp_ext.info
EXT_ROWS=`perl -ne 'print("$1 ") if m{class="calleeFn"[^>]*id="(group_\w+)"};
                    print("ext ") if m{&lt;external callee&gt;}' \
            html_grp_ext_nosum/proj/grp.c.callees.html 2>/dev/null`
if [ "$EXT_ROWS" != 'group_f_char_ ext group_f_int_ ' ] ; then
    fail html_grp_ext_nosum "unexpected rows of the function on the callees page: '$EXT_ROWS'"
fi

# ..and there is nothing to suppress the groups in favour of:  the two settings
#   together are a usage error - a warning unless made fatal - and the groups
#   are shown
runGenhtmlNames -o html_grp_conflict --rc show_callgraph_summary=0 \
    --rc suppress_alias_groups=1 grp.info
checkLog html_grp_conflict html_names.log \
    "WARNING: (usage) 'suppress_alias_groups = 1' conflicts with 'show_callgraph_summary = 0':  alias groups are shown."
if [ -f html_grp_conflict/proj/grp.c.callees.html ] &&
    ( ! grep -q 'id="group_f_int_"' html_grp_conflict/proj/grp.c.callees.html ||
      grep -q 'Alias groups suppressed' html_grp_conflict/proj/grp.c.callees.html ) ; then
    fail html_grp_conflict "the groups were not shown"
fi

# ----------------------------------------------------------------------
echo "*** 10. a row of merged sites is in a category none of them has"
# ----------------------------------------------------------------------
# 'f<char>' and 'f<long>' of 'grp.c' each call 'h' from 6:10, and are merged:
#   the two sites are one row of the callees page, and that row is counted.
#   The baseline has the site of 'f<char>', not taken - 'UBC' - and not that
#   of 'f<long>', which is taken - 'GIC'.  Together:  in the baseline and not
#   taken there, taken now - 'GBC', which neither site is.  The links of the
#   summary tables to the first 'GBC' callee - of the file, of its date bin
#   and of its owner - lead to the line of the row
cat > ugrp.info <<'EOF'
TN:
SF:proj/grp.c
FNL:0,1,1
FNA:0,3,g
FNL:1,2,2
FNA:1,2,h
FNL:2,3,7
FNA:2,2,f<int>
FNA:2,3,f<char>
FNA:2,2,f<long>
FNC:2#0,5,27,0,3,g
FNC:2#1,6,10,0,0,h
FNC:2#2,6,10,1,2,h
FNF:5
FNH:5
FNCF:3
FNCH:2
DA:1,3
DA:2,2
DA:3,5
DA:5,5
DA:6,2
LF:5
LH:5
end_of_record
EOF
grep -v '^FNC:2#2,' ugrp.info |
    sed -e 's/^FNCF:3/FNCF:2/' -e 's/^FNCH:2/FNCH:1/' \
        -e 's/^FNA:1,2,h/FNA:1,0,h/' -e 's/^DA:2,2/DA:2,0/' > ugrp_base.info
# one owner and one date for every line
cat > ugrp_ann.pm <<'EOF'
package ugrp_ann;

use strict;

sub new
{
    my $class = shift;
    return bless [], $class;
}

sub annotate
{
    my ($self, $file) = @_;
    open(my $fh, '<', $file) or return (1, []);
    my @lines;
    while (my $line = <$fh>) {
        chomp($line);
        push(@lines,
             [$line, 'bertie', 'bertie.wooster@jeeves.co.uk',
              '2020-01-01T00:00:00-00:00', 'CL1']);
    }
    close($fh);
    return (0, \@lines);
}

1;
EOF
runGenhtmlNames -o html_ugrp --baseline-file ugrp_base.info \
    --annotate-script `pwd`/ugrp_ann.pm --date-bins 1,7 --show-owners all \
    ugrp.info
if grep -q 'ERROR' html_names.log ; then
    fail html_ugrp "genhtml failed:" `grep -E 'ERROR' html_names.log`
fi
checkLog html_ugrp html_names.log '    callgraph: GBC:1 CBC:1'
for page in index index-bin_date index-bin_owner ; do
    checkLog html_ugrp html_ugrp/proj/$page.html \
        'href="grp.c.gcov.html#L6" title="Go to first GBC callee in '
done

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'collapse4' $LOCAL_COVERAGE 0
fi

exit $STATUS
