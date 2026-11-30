#! /usr/bin/env bash

# Call sites in a differential report, part 2 of 2:  scenarios 12 to 21.  See
#   differential.sh for what the test is about, and for scenarios 1 to 11.

source ../../common.tst

WORKDIR=differential2.d
source ./differential_common.sh

# prerequisite:  the report of scenario 1, which scenarios 15 and 17 read
runGenhtml diff --callgraph --show-proportion -o html \
    --baseline-file base.info --diff-file c.udiff curr.info

# ----------------------------------------------------------------------
echo "*** 12. a call written in a file the diff renames"
# ----------------------------------------------------------------------
# A third fixture:  a call which is not written in the file its caller is defined
#   in.  'inl.h' is a fragment which is '#include'd into the body of 'wrap', so
#   the calls belong to 'wrap' - and to 'd.cpp', which is what counts them - while
#   the lines they are on are lines of 'inl.h'.  See 'format.sh' section 15 for
#   the record which carries that file and 'geninfo.sh' section 12 for a compiler
#   actually producing one.
#
# The site is categorized against the diff of the file it is *written* in, which
#   for a cross-file site is not the caller's file:  the line number it holds is a
#   line of the fragment, and asking the caller's diff about it would compare
#   unrelated lines.  The fragment is renamed here (the baseline calls it 'inc.h')
#   because each version's records spell the file the way that version spells it,
#   while the diff is keyed by the *current* name:  a baseline site which went
#   looking for 'inc.h' would find no diff data and no bucket to match against, so
#   every cross-file site would read as inserted code ('GIC'/'ECB' below) instead
#   of being compared against its baseline.
mkdir frag
cat >frag/lib.cpp <<'EOF'
int a(void) { return 1; }
int b(void) { return 2; }
int c(void) { return 3; }
EOF

cat >frag/inl.h <<'EOF'
    int p = a();
    int q = b();
    return p + q;
EOF

cat >frag/d.cpp <<'EOF'
int wrap(void)
{
#include "inl.h"
}
EOF

# The rename, and the edit:  a call to 'a' is inserted above the call to 'b',
#   which is therefore the same call one line further down, and the call to 'c'
#   goes away with the line it was on
cat >f.udiff <<'EOF'
--- frag/inc.h
+++ frag/inl.h
@@ -1,2 +1,3 @@
+    int p = a();
     int q = b();
-    return q + c();
+    return p + q;
EOF

# The comparisons, current against baseline:
#   inl.h:1:13  a  +  -> 2   GNC   an inserted line of the fragment
#   inl.h:2:13  b  1  -> 3   CBC   baseline 'inc.h:1:13', which the diff maps
#                                    onto current line 2
#   inc.h:2:16  c  4         DCB   on a line the diff deletes
# 'lib.cpp' does not change and holds no call data of its own, so every category
#   on its page was computed while 'd.cpp' was processed
cat >fcurr.info <<'EOF'
TN:differential
SF:frag/d.cpp
FNL:0,1,4
FNA:0d,1,wrap
FNC:0@0,1,13,0,2,a
FNC:0@0,2,13,0,3,b
FNF:1
FNH:1
FNCF:2
FNCH:2
DA:1,1
DA:3,1
LF:2
LH:2
end_of_record
TN:differential
SF:0,frag/inl.h
FNF:0
FNH:0
FNCF:0
FNCH:0
DA:1,2
DA:2,3
DA:3,1
LF:3
LH:3
end_of_record
TN:differential
SF:frag/lib.cpp
FNL:0,1,1
FNA:0,2,a
FNL:1,2,2
FNA:1,3,b
FNL:2,3,3
FNA:2,0,c
FNF:3
FNH:2
FNCF:0
FNCH:0
DA:1,2
DA:2,3
DA:3,0
LF:3
LH:2
end_of_record
EOF

cat >fbase.info <<'EOF'
TN:differential
SF:frag/d.cpp
FNL:0,1,4
FNA:0d,1,wrap
FNC:0@0,1,13,0,1,b
FNC:0@0,2,16,0,4,c
FNF:1
FNH:1
FNCF:2
FNCH:2
DA:1,1
DA:3,1
LF:2
LH:2
end_of_record
TN:differential
SF:0,frag/inc.h
FNF:0
FNH:0
FNCF:0
FNCH:0
DA:1,1
DA:2,4
LF:2
LH:2
end_of_record
TN:differential
SF:frag/lib.cpp
FNL:0,1,1
FNA:0d,1,a
FNL:1,2,2
FNA:1,1,b
FNL:2,3,3
FNA:2,4,c
FNF:3
FNH:3
FNCF:0
FNCH:0
DA:1,1
DA:2,1
DA:3,4
LF:3
LH:3
end_of_record
EOF

runGenhtml frag --callgraph -o html_frag \
    --baseline-file fbase.info --diff-file f.udiff fcurr.info
checkLine frag frag.log '    callgraph: GNC:1 CBC:1 DCB:1'
checkPattern frag frag.log '  callgraph\.+: 100\.0% \(2 of 2 callees\)'
# ..and none of what the untranslated name produces:  the current site matched
#   against nothing ('GIC', included code) and the two baseline sites left over
#   ('ECB', excluded from the current version)
checkNoLine frag frag.log 'GIC'
checkNoLine frag frag.log 'ECB'

# Both sites are counted by 'd.cpp', which is where their caller is defined and
#   the only thing a per-file total can mean;  the fragment they are written in
#   counts no callees of its own
checkLine frag frag.log 'lines=2 hit=2 functions=1 hit=1 callgraph=2 hit=2'
checkLine frag frag.log 'Processing file frag/inl.h (source code changed)'
if grep -A 2 -F -e 'Processing file frag/inl.h' frag.log |
    grep -q -E 'callee|callgraph'
then
    fail frag "the fragment counted a call site of its own:"
    grep -A 2 -F -e 'Processing file frag/inl.h' frag.log
fi

# The caller's page names each site by the file it is written in, and the callee's
#   page shows the same site with the same category.  The baseline-only site has
#   no row on either page, as a deleted site has nowhere in the current sources to
#   be shown - it is in the totals above, which is where it is reported
checkTables fragcaller html_frag/frag/d.cpp.callees.html <<'EOF'
wrap*2|site_frag_inl_h_1_13_1|^2|100.0 % (2 / 2)^2|inl.h:1:13{site_frag_inl_h_1_13}|a|GNC>#top|2>#top
wrap|site_frag_inl_h_2_13_1|inl.h:2:13{site_frag_inl_h_2_13}|b|CBC>#top|3>#top
EOF
checkTables fragcallee html_frag/frag/lib.cpp.callers.html <<'EOF'
a*1|caller_a_0|100.0 % (1 / 1)|wrap|inl.h:1:13|GNC>#top|2>#top
b*1|caller_b_0|100.0 % (1 / 1)|wrap|inl.h:2:13|CBC>#top|3>#top
EOF
# ..and 'wrap' is called from nowhere the report knows about, so its own callers
#   page is the one row which says so - a function with nothing but external
#   callers still has a page and a row, since "who called this" has an answer
#   even when the answer is "not this report".  'c' is the other way round:  it is
#   defined in 'lib.cpp' and never called, so no page lists it at all
checkTables fragouter html_frag/frag/d.cpp.callers.html <<'EOF'
wrap*1{external callers only}|-|100.0 % (2 / 2)|-|<deduced external callers>|||(1)
EOF
checkNoLine frag html_frag/frag/lib.cpp.callers.html 'func_c'

# ..and the source view of the fragment, which defines no function of its own:
#   the decorations point at the table of a function in another file, at the
#   anchors the dump above shows
checkLine frag html_frag/frag/inl.h.gcov.html \
    'href="../frag/d.cpp.callees.html#site_frag_inl_h_1_13" data-calls="2: a"'
checkLine frag html_frag/frag/inl.h.gcov.html \
    'href="../frag/d.cpp.callees.html#site_frag_inl_h_2_13" data-calls="3: b"'
# ..except where a filter decides what each file shows:  the fragment's
#   decorations lead to another file's page, and which part of that file is on
#   it is decided where that file is written.  Keeping every line, each site
#   still says what it calls, and neither file links into the other
runGenhtml fsel --validate --callgraph -o html_fsel \
    --baseline-file fbase.info --diff-file f.udiff fcurr.info \
    --select-script `pwd`/select.pl,99
checkLine fsel html_fsel/frag/inl.h.gcov.html \
    '<a class="callSite" data-calls="2: a">'
checkLine fsel html_fsel/frag/d.cpp.callees.html \
    'id="site_frag_inl_h_1_13">inl.h:1:13</td>'
checkNoLine fsel html_fsel/frag/inl.h.gcov.html 'd.cpp.callees.html'

# Each version keeps its own spelling of the fragment and its own index for it:
#   the index is a name for a file within one tracefile and not a thing the two
#   versions have to agree on, so a merge of either one is that tracefile again
for VERSION in fcurr fbase ; do
    $COVER $LCOV_TOOL $LCOV_OPTS --callgraph -a $VERSION.info -o $VERSION-rt.info \
        2>&1 | tee $VERSION-rt.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail frag "lcov failed on $VERSION.info:" \
            `grep -E 'ERROR|WARNING' $VERSION-rt.log`
    elif ! diff -u $VERSION.info $VERSION-rt.info ; then
        fail frag "$VERSION.info did not survive the round trip"
    fi
done

# ----------------------------------------------------------------------
echo "*** 13. a function whose only callee is outside the boundary"
# ----------------------------------------------------------------------
# The drop rule is about what a function has to say in one direction, and having
#   only an external answer is still having one:  'only' calls a function no file
#   of this report defines, so the calls it makes are one row which names no
#   callee - and it keeps its place on the page, because "does this function call
#   anything" is answered 'yes' by that row.
# ..and 'main' is the mirror of it on the other page:  nothing in the report calls
#   it, and the row which says so is the whole of its side of the callgraph.
# A plain run, with no baseline and no diff:  the two pages then have no category
#   column at all, which is the other shape the writer has to produce
mkdir lone
cat >lone/e.cpp <<'EOF'
int only(void)
{
    return ext();
}
int main(void)
{
    return only();
}
EOF

cat >ecurr.info <<'EOF'
TN:differential
SF:lone/e.cpp
FNL:0,1,4
FNA:0,2,only
FNC:0,3,12,0,2,ext
FNL:1,5,8
FNA:1,1,main
FNC:1,7,12,0,2,only
FNF:2
FNH:2
FNCF:2
FNCH:2
DA:1,2
DA:3,2
DA:5,1
DA:7,1
LF:4
LH:4
end_of_record
EOF

runGenhtml lone --callgraph --show-proportion -o html_lone ecurr.info
# the call to 'ext' is in neither total:  a call whose callee the report does not
#   describe is not a coverpoint of the report, which is what the boundary means
checkLine lone lone.log 'lines=4 hit=4 functions=2 hit=2 callgraph=1 hit=1'

checkTables lone html_lone/lone/e.cpp.callees.html <<'EOF'
main*1|site_7_12_1||100.0 % (1 / 1)|7:12{site_7_12}|only|2>#top
only*1|-|100.0 % (1 / 1)|-||<external callee>|
EOF
checkTables lonecaller html_lone/lone/e.cpp.callers.html <<'EOF'
main*1{external callers only}|-|100.0 % (1 / 1)|-|<deduced external callers>||(1)
only*1|caller_only_0||100.0 % (1 / 1)|main|e.cpp:7:12|2>#top
EOF
# ..and neither row is a link to anything:  there is no page for a callee the
#   report does not have, and none for a caller it does not have either
checkNoLine lone html_lone/lone/e.cpp.callees.html '>&lt;external callee&gt;</a>'
checkNoLine lonecaller html_lone/lone/e.cpp.callers.html '>&lt;deduced external callers&gt;</a>'

# ----------------------------------------------------------------------
echo "*** 14. the category column of a report which has no baseline"
# ----------------------------------------------------------------------
# '--show-navigation' asks for the category navigation without asking for a
#   comparison, so there are only two categories to navigate:  a call the tests
#   made and a call they did not.  'GNC' and 'UNC' are differential jargon in that
#   report, and genhtml calls them 'Hit' and 'Missed' instead - which is a word the
#   count cell beside them already says in a colour.
# So the column is not written at all here:  what would be lost with it, the word
#   and the tour of one category, moves onto the count, and the reader gets one
#   cell saying one thing instead of two saying the same thing twice.  The first
#   fixture again, with neither a baseline nor a diff - which is what makes the
#   labels the legacy ones
runGenhtml nav --callgraph --show-proportion --show-navigation -o html_nav \
    curr.info
checkColumns nav html_nav/proj/c.cpp.callers.html <<'EOF'
Callee
Function Name
Rate
Called from
Call site
Count
EOF
checkColumns nav html_nav/proj/c.cpp.callees.html <<'EOF'
Caller
Function Name
Rate
Call site
Callee
Count
EOF
for page in c.cpp.callers c.cpp.callees ; do
    checkNoLine nav html_nav/proj/$page.html '<td class="tableHead">Hit?</td>'
    checkNoLine nav html_nav/proj/$page.html '<td class="tableHead">TLA</td>'
done
# ..and this is the count cell which took the column over.  Three things are in
#   it:  the count, the word - and the link, which goes past the rest of this run
#   of missed calls to where the next missed call is, as the count cell of every
#   report does.  The background class is still the TLA, which is what the
#   stylesheet is written in;  only what the reader is shown is the word
checkLine nav html_nav/proj/c.cpp.callees.html \
    '<td class="tlaUNC"><a class="tlaBgUNC" href="#site_16_16_1" title="Missed - click for the next missed call">0</a></td>'
checkLine nav html_nav/proj/c.cpp.callers.html \
    '<td class="tlaGNC"><a class="tlaBgGNC" href="#top" title="Hit - click for the next hit call">1</a></td>'
# ..and a row which is not a call site is not a category either, so its count is
#   not a link:  'main' is entered from outside the report, which is a count with
#   no site and nothing to navigate to.  It keeps its colour, and is set in the
#   font and alignment of the category count cells above it
checkLine nav html_nav/proj/c.cpp.callers.html \
    '<td class="coverCallgraphHi callgraphTlaCount" title="(1) calls deduced from the number of times the function was entered">(1)</td>'
# ..and an unknown count, which is binned as missed:  no test is known to have
#   made the call, so it is on the tour of the calls which were not taken and
#   is coloured by the category it is binned in, and the word is folded into
#   its tooltip as it is into every other.  The fixture of scenario 10
runGenhtml dnav --callgraph --show-navigation -o html_dnav dcurr.info
checkLine dnav html_dnav/dash/d.cpp.callees.html \
    '<td class="tlaUNC"><a class="tlaBgUNC" href="#site_11_18_1" title="the compiler recorded this call and the coverage data carries no count for it - Missed - click for the next missed call">-</a></td>'
checkNoLine dnav html_dnav/dash/d.cpp.callees.html 'coverCallgraphUnknown'
# ..while the report which does have a baseline keeps the column, because there
#   the categories are the twelve and no word replaces them.  Scenario 2 checks
#   the column;  what is checked here is that the fold did not follow the option:
#   the count still leads to the next missed call, but it neither says the word
#   nor takes the colour of the category, which the column beside it has
checkLine diff html/proj/c.cpp.callees.html '<td class="tableHead">TLA</td>'
checkLine diff html/proj/c.cpp.callees.html \
    '<td class="tlaUBC"><a href="#site_16_16_1" title="click for the next missed call">0</a></td>'
checkNoLine diff html/proj/c.cpp.callees.html 'title="Missed - click'
# ..and the function table is a different table:  it keeps its category column in
#   both reports, the cell beside it there being the hit count rather than
#   anything which repeats the category.  What that heading does not have is a
#   width of its own - it held a tenth of the table for one short word, and the
#   space came out of the function name
checkLine nav html_nav/proj/c.cpp.func.html '<td class="tableHead">Hit?</td>'
checkLine diff html/proj/c.cpp.func.html '<td class="tableHead">TLA</td>'
checkNoLine nav html_nav/proj/c.cpp.func.html 'width="10%" class="tableHead"'
checkNoLine diff html/proj/c.cpp.func.html 'width="10%" class="tableHead"'

# ----------------------------------------------------------------------
echo "*** 15. each proportion of the function table leads to what it counts"
# ----------------------------------------------------------------------
# A reader who sees that something in a function was never exercised wants the
#   code, and the top of the function is not it where the function is longer
#   than the screen.  So each proportion leads to the first coverpoint of its own
#   kind - the first line, the first branch, the first MC/DC expression - and the
#   two callgraph proportions to this function's entry on the page of that
#   direction.  A source link lands a couple of lines above its target, as the
#   name does, so that the target is not the top line of the window.
# 'f' starts at line 1 and has nothing to count until line 5, a branch at 6 and
#   an MC/DC expression at 9:  four different places, so a link to the wrong one
#   cannot pass for the right one.  'h' has a range and no coverpoint in it, so
#   there is nowhere for its line proportion to go - which lcov calls
#   inconsistent, and the report is written anyway where that is ignored
mkdir kinds
cat >kinds/k.cpp <<'EOF'
int f(int a, int b)
{
    // nothing
    // here
    int r = 0;
    if (a)
        r = 1;
    // gap
    if (a && b)
        r = 2;
    return r;
}
int main(void)
{
    return f(1, 0);
}
void h(void)
{
}
EOF

cat >kcurr.info <<'EOF'
TN:differential
SF:kinds/k.cpp
FNL:0,1,12
FNA:0,1,f
FNL:1,13,16
FNA:1,1,main
FNC:1,15,12,0,1,f
FNL:2,17,19
FNA:2,0,h
FNF:3
FNH:2
FNCF:1
FNCH:1
DA:5,1
DA:6,1
DA:7,1
DA:9,1
DA:10,0
DA:11,1
DA:15,1
LF:7
LH:6
BRDA:6,0,0,1
BRDA:6,0,1,0
BRF:2
BRH:1
MCDC:9,2,t,1,0,a
MCDC:9,2,f,0,0,a
MCDC:9,2,t,0,1,b
MCDC:9,2,f,1,1,b
MCF:4
MCH:2
end_of_record
EOF

runGenhtml kinds --callgraph --show-proportion --branch-coverage \
    --mcdc-coverage --ignore-errors inconsistent,inconsistent -o html_kinds \
    kcurr.info
KPAGE=html_kinds/kinds/k.cpp.func.html
# the callgraph columns are proportions of the function like the others, so they
#   are at the right with them - and not between the reader and the name, which
#   is the column the reader reads first
checkColumns kinds $KPAGE <<'EOF'
Function Name
Hit count
Lines
MC/DC
Branches
Callers
Callgraph
EOF
checkLine kinds $KPAGE \
    '<td class="coverFn"><a href="k.cpp.gcov.html#L1">f</a></td>'
checkLine kinds $KPAGE \
    '<td class=coverPerMed><a href="k.cpp.gcov.html#L3" title="Click to go to the first line of this function">83.3&nbsp;% (5 / 6)</a></td>'
checkLine kinds $KPAGE \
    '<td class=coverPerLo><a href="k.cpp.gcov.html#L4" title="Click to go to the first branch of this function">50.0&nbsp;% (1 / 2)</a></td>'
checkLine kinds $KPAGE \
    '<td class=coverPerLo><a href="k.cpp.gcov.html#L7" title="Click to go to the first MC/DC expression of this function">50.0&nbsp;% (2 / 4)</a></td>'
checkLine kinds $KPAGE \
    '<td class=coverPerHi><a href="k.cpp.callers.html#func_f" title="Click to go to the callers of this function">100.0&nbsp;% (1 / 1)</a></td>'
checkLine kinds $KPAGE \
    '<td class=coverPerHi><a href="k.cpp.callees.html#func_main" title="Click to go to the call sites of this function">100.0&nbsp;% (1 / 1)</a></td>'
# ..'main' is where the name and the first line differ:  the line is two further
#   down than the declaration
checkLine kinds $KPAGE \
    '<td class="coverFn"><a href="k.cpp.gcov.html#L11">main</a></td>'
checkLine kinds $KPAGE \
    '<td class=coverPerHi><a href="k.cpp.gcov.html#L13" title="Click to go to the first line of this function">100.0&nbsp;% (1 / 1)</a></td>'
# ..and 'h' has the proportion and nothing to lead to
checkLine kinds $KPAGE '<td class=coverPerHi>- (0 / 0)</td>'

# ..while the same data reported without '--callgraph' says nothing about calls
#   anywhere:  no column in the function table, no page for either direction and
#   no sort order by call sites - the records are in the input, and it is the
#   option which decides that they are a coverage metric of this report
runGenhtml nocg --show-proportion --branch-coverage --mcdc-coverage \
    --ignore-errors inconsistent,inconsistent -o html_nocg kcurr.info
checkColumns nocg html_nocg/kinds/k.cpp.func.html <<'EOF'
Function Name
Hit count
Lines
MC/DC
Branches
EOF
for page in callers callees callers-c callees-c func-x ; do
    if [ -e html_nocg/kinds/k.cpp.$page.html ] ; then
        fail nocg "html_nocg/kinds/k.cpp.$page.html should not be written"
    fi
done
for page in k.cpp.func k.cpp.gcov index ; do
    checkNoLine nocg html_nocg/kinds/$page.html 'callers.html'
    checkNoLine nocg html_nocg/kinds/$page.html 'callees.html'
done

# ----------------------------------------------------------------------
echo "*** 16. a '<' just right of the identifier at a call site's column"
# ----------------------------------------------------------------------
# The identifier at a column is read rightward, and a '<' straight after it is
#   either a template argument list - which belongs to the name - or a
#   comparison written without spaces.  The two are told apart by whether the
#   '<' is closed:
#   5:12  t<int>  the name is 't<int>', and it names the callee
#   5:24  u       GCC folded the column onto the operand 'n' of 'n<u(n)', whose
#                   '<' is never closed.  It is not read as 'n<u(n);', so no
#                   text on the line is taken for the site and it goes in the
#                   trailing comment
mkdir tpl
cat >tpl/t.cpp <<'EOF2'
template<class T> int t(T v) { return (int)v; }
int u(int n) { return n; }
int f(int n)
{
    return t<int>(n) + n<u(n);
}
EOF2
cat >tpl.info <<'EOF2'
TN:tpl
SF:tpl/t.cpp
FNL:0,1,1
FNA:0,1,t<int>
FNL:1,2,2
FNA:1,1,u
FNL:2,3,6
FNA:2,1,f
FNC:2,5,12,0,1,t<int>
FNC:2,5,24,0,1,u
FNF:3
FNH:3
FNCF:2
FNCH:2
DA:1,1
DA:2,1
DA:3,1
DA:5,1
LF:4
LH:4
end_of_record
EOF2
runGenhtml tpl --callgraph -o html_tpl tpl.info
checkLine tpl html_tpl/tpl/t.cpp.gcov.html \
    '<a class="callSite" href="t.cpp.callees.html#site_5_12" data-calls="1: t&lt;int&gt;">t&lt;int&gt;</a>(n)'
checkLine tpl html_tpl/tpl/t.cpp.gcov.html \
    'href="t.cpp.callees.html#site_5_24" title="call recorded at column 24" data-callee="u"'
checkNoLine tpl html_tpl/tpl/t.cpp.gcov.html '>n&lt;u'

# ----------------------------------------------------------------------
echo "*** 17. every column of a function is an order of its page"
# ----------------------------------------------------------------------
# Each column which describes a function rather than one of its calls sorts the
#   page:  on the function table every proportion, and on the call site pages
#   the proportion of the page's own direction, that of the other direction, the
#   owner and the age.  A proportion is ordered lowest first, then by the larger
#   denominator - the same proportion of more coverpoints is more left to do -
#   then by name, and a function with nothing to divide is last.  The owner is
#   ordered by the full name the column shows and the age as a number of days,
#   each of them followed by the order of the page's own proportion.
# Seven functions, whose proportions are chosen so that each order differs from
#   the name order and from the count of unexercised coverpoints, and so that
#   both tie-breaks decide something.  'ace' is entered from outside and called
#   by nothing here, so its share of its callers has no denominator;  'abel' and
#   'foxtrot' call nothing, so they are not on the callees page, and 'abel' has
#   no line of its own - which lcov calls inconsistent.  The owners' logins sort
#   the other way round from their full names, and the ages are 5, 30 and 100
#   days, which sort the other way round as strings.  SOURCE_DATE_EPOCH fixes
#   'now', so that the ages do not depend on when the suite ran
mkdir srt
cat >srt/s.cpp <<'EOF'
int abel(void)
{
    return 1;
}
int foxtrot(void)
{
    return 2;
}
int delta(void)
{
    return abel();
}
int charlie(void)
{
    return foxtrot() + delta();
}
int bravo(void)
{
    int x = abel() + abel();
    return x + foxtrot() + delta();
}
int alpha(void)
{
    return abel() + foxtrot();
}
int ace(void)
{
    int x = alpha() + alpha();
    return x + bravo() + charlie();
}
EOF
cat >sort.info <<'EOF'
TN:sort
SF:srt/s.cpp
FNL:0,1,4
FNA:0,2,abel
FNL:1,5,8
FNA:1,1,foxtrot
FNL:2,9,12
FNA:2,1,delta
FNC:2,11,12,0,0,abel
FNL:3,13,16
FNA:3,1,charlie
FNC:3,15,12,0,0,foxtrot
FNC:3,15,24,0,1,delta
FNL:4,17,21
FNA:4,1,bravo
FNC:4,19,13,0,1,abel
FNC:4,19,22,0,0,abel
FNC:4,20,16,0,1,foxtrot
FNC:4,20,28,0,0,delta
FNL:5,22,25
FNA:5,2,alpha
FNC:5,24,12,0,1,abel
FNC:5,24,21,0,0,foxtrot
FNL:6,26,30
FNA:6,1,ace
FNC:6,28,13,0,1,alpha
FNC:6,28,23,0,0,alpha
FNC:6,29,16,0,1,bravo
FNC:6,29,26,0,0,charlie
FNF:7
FNH:7
FNCF:13
FNCH:6
BRDA:7,0,0,0
BRDA:7,0,1,0
BRDA:19,0,0,1
BRDA:19,0,1,0
BRDA:28,0,0,1
BRDA:28,0,1,0
BRDA:28,1,0,1
BRDA:28,1,1,0
BRF:8
BRH:3
MCDC:22,2,t,1,0,a
MCDC:22,2,f,1,0,a
MCDC:22,2,t,0,1,b
MCDC:22,2,f,0,1,b
MCDC:11,1,t,1,0,c
MCDC:11,1,f,0,0,c
MCDC:15,1,t,0,0,d
MCDC:15,1,f,0,0,d
MCF:8
MCH:3
DA:5,1
DA:7,1
DA:9,1
DA:11,1
DA:13,1
DA:15,0
DA:17,1
DA:19,1
DA:20,0
DA:22,1
DA:24,0
DA:26,1
DA:28,1
DA:29,0
DA:30,0
LF:15
LH:10
end_of_record
EOF
cat >own.pm <<'EOF'
package own;

use strict;

sub new
{
    my $class = shift;
    return bless [], $class;
}

sub annotate
{
    my ($self, $file) = @_;
    # [first line, login, full name, date]:  each function is one author and one
    #   date, from the line it starts on to the line the next one does
    my @who = ([1,  'amy', 'Zoe Amy',   '2023-10-23T00:00:00-00:00'],
               [5,  'zed', 'Alice Zed', '2024-01-01T00:00:00-00:00'],
               [9,  'amy', 'Zoe Amy',   '2024-01-01T00:00:00-00:00'],
               [13, 'zed', 'Alice Zed', '2024-01-26T00:00:00-00:00'],
               [17, 'amy', 'Zoe Amy',   '2024-01-26T00:00:00-00:00'],
               [22, 'zed', 'Alice Zed', '2024-01-01T00:00:00-00:00'],
               [26, 'amy', 'Zoe Amy',   '2024-01-26T00:00:00-00:00'],);
    open(my $fh, '<', $file) or return (1, []);
    my @lines;
    my $n = 0;
    my $at = 0;
    while (my $line = <$fh>) {
        chomp($line);
        ++$n;
        ++$at while $at < $#who && $who[$at + 1]->[0] <= $n;
        my (undef, $login, $full, $when) = @{$who[$at]};
        push(@lines, [$line, $login, $full, $when, "CL$n"]);
    }
    close($fh);
    return (0, \@lines);
}

1;
EOF
export SOURCE_DATE_EPOCH=`date -d 2024-01-31T00:00:00Z +%s`
runGenhtml srt --callgraph --show-proportion --branch-coverage \
    --mcdc-coverage --ignore-errors inconsistent,inconsistent -o html_srt \
    --annotate-script `pwd`/own.pm sort.info
unset SOURCE_DATE_EPOCH

checkOrder()
{
    # checkOrder label page <<expected
    #   the functions of the table of 'page', top to bottom
    local label=$1
    local page=html_srt/srt/s.cpp.$2.html
    if [ ! -f $page ] ; then
        fail $label "$page was not written"
        cat > /dev/null
        return
    fi
    cat > $label.order.expect
    case $2 in
        func*)
            perl -ne 'print("$1\n") if /<td class="coverFn"><a href="[^"]*">([^<]*)</;' \
                $page > $label.order.actual
            ;;
        *)
            perl dump.pl $page |
                perl -ne 'print("$1\n") if /^([^|*]+)\*/;' > $label.order.actual
            ;;
    esac
    if ! diff -u $label.order.expect $label.order.actual ; then
        fail $label "unexpected order of $page"
    fi
}

# The function table.  Lines:  'ace' 2 of 4 before 'alpha' and 'charlie' 1 of 2
#   each - the larger denominator, then the name - then 'bravo' 2 of 3, then the
#   two which are 2 of 2, and 'abel', which has no line, last
checkOrder srt_l func-l <<'EOF'
ace
alpha
charlie
bravo
delta
foxtrot
abel
EOF
# ..branches:  'foxtrot' took neither of its 2 and 'ace' 2 of 4, which is the
#   same number left - so it is the proportion which puts 'foxtrot' first, and
#   the denominator which puts 'ace' before 'bravo' 1 of 2
checkOrder srt_b func-b <<'EOF'
foxtrot
ace
bravo
abel
alpha
charlie
delta
EOF
# ..MC/DC expressions:  'charlie' 0 of 2, 'alpha' 2 of 4, 'delta' 1 of 2
checkOrder srt_m func-m <<'EOF'
charlie
alpha
delta
abel
ace
bravo
foxtrot
EOF
# ..the call sites each function contains, which is the order of the 'Rate' of
#   the callees page:  'delta' 0 of 1, 'ace' and 'bravo' 2 of 4, 'alpha' and
#   'charlie' 1 of 2, and the two which call nothing
checkOrder srt_x func-x <<'EOF'
delta
ace
bravo
alpha
charlie
abel
foxtrot
EOF
# ..and the calls which reach each function, which is the order of the 'Rate'
#   of the callers page:  'abel' 2 of 4 before 'alpha' and 'delta' 1 of 2, and
#   'ace', which has no denominator, last
checkOrder srt_r func-r <<'EOF'
charlie
foxtrot
abel
alpha
delta
bravo
ace
EOF
# ..whose heading leads to that order, except on the page which is in it
checkLine srt_r html_srt/srt/s.cpp.func.html '<a href="s.cpp.func-r.html#coverageTable">'
checkNoLine srt_r html_srt/srt/s.cpp.func-r.html '<a href="s.cpp.func-r.html#coverageTable">'

# The callers page.  'Rate' is the proportion of the calls which reach the
#   function, so it is the order of the 'Callers' column of the function table
checkOrder srt_cc callers-c <<'EOF'
charlie
foxtrot
abel
alpha
delta
bravo
ace
EOF
# ..'Callee' is the proportion of the calls the function makes, and 'abel' and
#   'foxtrot', which make none, are last although they are first by name
checkOrder srt_cx callers-x <<'EOF'
delta
ace
bravo
alpha
charlie
abel
foxtrot
EOF
# ..'Owner' is 'Alice Zed' before 'Zoe Amy', whose logins are 'zed' and 'amy',
#   and in each of them the order of 'Rate'
checkOrder srt_co callers-o <<'EOF'
charlie
foxtrot
alpha
abel
delta
bravo
ace
EOF
# ..and 'Age' is 5 days before 30 before 100
checkOrder srt_ca callers-a <<'EOF'
charlie
bravo
ace
foxtrot
alpha
delta
abel
EOF
# The callees page:  'Rate' is the proportion of the calls the function makes
checkOrder srt_ec callees-c <<'EOF'
delta
ace
bravo
alpha
charlie
EOF
# ..'Caller' that of the calls which reach it, which 'ace' has no denominator of
checkOrder srt_ex callees-x <<'EOF'
charlie
alpha
delta
bravo
ace
EOF
checkOrder srt_eo callees-o <<'EOF'
alpha
charlie
delta
ace
bravo
EOF
checkOrder srt_ea callees-a <<'EOF'
ace
bravo
charlie
delta
alpha
EOF
# ..and a function's rows move as one block, so the owner and age cells are
#   merged by the functions which are next to each other in this order:  one
#   'Alice Zed' cell spans the eight rows of 'charlie', 'foxtrot' and 'alpha', and
#   one '30' cell the six of 'foxtrot' and 'alpha'
perl dump.pl html_srt/srt/s.cpp.callers-o.html > srt_rows.actual
checkPattern srt_rows srt_rows.actual '^charlie\*2[^|]*\|[^|]*\|5>#top\^2\|Alice Zed>#top\^8\|'
checkPattern srt_rows srt_rows.actual '^foxtrot\*3\|[^|]*\|30>#func_delta\^6\|'
# ..each heading leads to its order, except on the page which is in it
for order in '' -c -x -o -a ; do
    for other in '' -c -x -o -a ; do
        for view in callers callees ; do
            page=html_srt/srt/s.cpp.$view$order.html
            if [ "$order" == "$other" ] ; then
                checkNoLine srt_head $page "<a href=\"s.cpp.$view$other.html#coverageTable\">"
            else
                checkLine srt_head $page "<a href=\"s.cpp.$view$other.html#coverageTable\">"
            fi
        done
    done
done
# ..and the way to the other direction of the file keeps the order, which the
#   other page is written in too
checkLine srt_cross html_srt/srt/s.cpp.callers-o.html \
    'href="s.cpp.callees-o.html#func_alpha"'
checkLine srt_cross html_srt/srt/s.cpp.callees-a.html \
    'href="s.cpp.callers-a.html#func_alpha"'
checkLine srt_cross html_srt/srt/s.cpp.callers-x.html \
    'href="s.cpp.callees-x.html"'

# A page is written in an order only where it has the column which leads to it:
#   the first report has no annotation, so neither page has an owner or an age,
#   and 'lib.cpp' has no callees page, so its callers page has no way to one
for page in c.cpp.callers-o c.cpp.callers-a c.cpp.callees-o c.cpp.callees-a \
    lib.cpp.callers-x lib.cpp.callers-o lib.cpp.callers-a ; do
    if [ -e html/proj/$page.html ] ; then
        fail srt_pages "html/proj/$page.html should not be written"
    fi
done
checkNoLine srt_pages html/proj/c.cpp.callers.html 'callers-o.html'
checkNoLine srt_pages html/proj/lib.cpp.callers.html 'callers-x.html'
for page in c.cpp.callers-x c.cpp.callees-x ; do
    if [ ! -f html/proj/$page.html ] ; then
        fail srt_pages "html/proj/$page.html was not written"
    fi
done
# ..and a link to another file's page keeps only the order every call site page
#   is written in, because which of the others that page has depends on columns
#   this one cannot see
checkLine srt_foreign html/proj/c.cpp.callees-x.html \
    'href="../proj/lib.cpp.callers.html#func_Circle::area"'
checkLine srt_foreign html/proj/c.cpp.callees-c.html \
    'href="../proj/lib.cpp.callers-c.html#func_Circle::area"'

# ----------------------------------------------------------------------
echo "*** 18. a call on an unchanged line of an edited statement"
# ----------------------------------------------------------------------
# The call at 5:9 is on the second line of the statement which starts on
#   line 4, and is counted on line 4 - see the '^<statement line>' of the
#   'FNC:' record.  The diff rewrites line 4 and leaves line 5 alone, and the
#   current version no longer makes the call - only the one on line 6.  So the
#   site is only in the baseline, on an unchanged line, and is counted on a
#   deleted one which has no line coverpoint of its own:  it is a deleted site
#   (DCB), and so is that line.  A category of the current version there, such
#   as ECB, is one for a line which is not in the current source, and genhtml
#   fails as it looks that line up
mkdir stmt
cat >stmt/s.c <<'EOF2'
int foo(int a) { return a; }
int main()
{
    int y =
        foo(1);
    return y + foo(y);
}
EOF2
cat >stmt.udiff <<'EOF2'
--- stmt/s.c
+++ stmt/s.c
@@ -3,5 +3,5 @@
 {
-    int x =
+    int y =
         foo(1);
     return y + foo(y);
 }
EOF2
cat >stmt_base.info <<'EOF2'
TN:
SF:stmt/s.c
FNL:0,1,1
FNA:0,1,foo
FNL:1,2,7
FNA:1,1,main
FNC:1^4,5,9,0,1,foo
FNC:1,6,16,0,1,foo
FNF:2
FNH:2
FNCF:2
FNCH:2
DA:1,1
DA:2,1
DA:6,1
LF:3
LH:3
end_of_record
EOF2
sed -e '/^FNC:1^4/d' -e 's/^FNC\(.\):2/FNC\1:1/' stmt_base.info \
    >stmt_curr.info
runGenhtml stmt --callgraph -o html_stmt --baseline-file stmt_base.info \
    --diff-file stmt.udiff stmt_curr.info
checkLine stmt stmt.log '  line: CBC:3 DCB:1'
checkLine stmt stmt.log '  callgraph: CBC:1 DCB:1'
checkNoLine stmt stmt.log 'ECB'

# ----------------------------------------------------------------------
echo "*** 19. an owner table with no call site of the owners it lists"
# ----------------------------------------------------------------------
# Without '--show-owners all', the owner table lists the owners of un-exercised
#   code:  here only 'bob', who wrote 'h' and none of the calls.  So the table
#   has no 'Callgraph Coverage' columns - though the directory has call sites,
#   and its file table has them.
# A directory of one file is not written sorted, so its links lead to the page
#   in name order
mkdir solo
cat >solo/x.c <<'EOF2'
int f(int a) { return a; }
int g(int a)
{
    return f(a);
}
int h(int a)
{
    return a;
}
EOF2
cat >solo.info <<'EOF2'
TN:
SF:solo/x.c
FNL:0,1,1
FNA:0,1,f
FNL:1,2,5
FNA:1,1,g
FNC:1,4,12,0,1,f
FNL:2,6,9
FNA:2,0,h
FNF:3
FNH:2
FNCF:1
FNCH:1
DA:1,1
DA:2,1
DA:4,1
DA:6,0
DA:8,0
LF:5
LH:3
end_of_record
EOF2
cat >solo.pm <<'EOF2'
package solo;

# 'alice' wrote 'f' and 'g' - and so the call - and 'bob' wrote 'h'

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
    my $n = 0;
    while (my $line = <$fh>) {
        chomp($line);
        ++$n;
        my $who = $n < 6 ? 'alice' : 'bob';
        push(@lines,
             [$line, $who, "$who\@example.org", '2020-01-01T00:00:00-00:00',
              "CL$n"]);
    }
    close($fh);
    return (0, \@lines);
}

1;
EOF2
printf -- '--- solo/x.c\n+++ solo/x.c\n' >solo.udiff
runGenhtml solo --callgraph -o html_solo --baseline-file solo.info \
    --diff-file solo.udiff solo.info --annotate-script `pwd`/solo.pm \
    --show-owners
checkLine solo html_solo/solo/index.html 'Callgraph Coverage'
checkLine solo html_solo/solo/index-bin_owner.html 'Line Coverage'
checkNoLine solo html_solo/solo/index-bin_owner.html 'Callgraph Coverage'
checkLine solo html_solo/solo/index.html 'href="index-bin_owner.html#Nbob"'
checkLine solo html_solo/solo/index.html 'href="index-owner.html"'

# ----------------------------------------------------------------------
echo "*** 20. the way up from a sorted directory page"
# ----------------------------------------------------------------------
# The link from a directory page to each of its parents leads to the parent's
#   view in the same order:  the reader who sorted by call site coverage, say,
#   finds the parent sorted that way too.  A directory of one entry is not
#   written sorted, so the link to it leads to its page in name order.  Here
#   the top level has two entries, 'a' and 'd', and 'd' has one, 'e' - which
#   is a directory of its own in a hierarchical report.  Scenario 5 has the
#   flat case:  a top level whose only entry is 'proj'.  'a/b' has no call
#   sites - for scenario 21
mkdir -p back/a/b back/d/e
for f in back/a/x.c back/a/y.c back/d/e/p.c back/d/e/q.c ; do
    cp solo/x.c $f
    sed -e "s|^SF:.*|SF:$f|" solo.info
done >back.info
for f in back/a/b/p.c back/a/b/q.c ; do
    cp solo/x.c $f
    sed -e "s|^SF:.*|SF:$f|" -e '/^FNC/d' solo.info
done >>back.info
printf -- '--- back/a/x.c\n+++ back/a/x.c\n' >back.udiff
for layout in hier flat ; do
    flag=
    if [ $layout == hier ] ; then
        flag=--hierarchical
    fi
    runGenhtml back_$layout --callgraph -o html_back_$layout $flag \
        --baseline-file back.info --diff-file back.udiff back.info \
        --annotate-script `pwd`/solo.pm --show-owners all --date-bins 1,7
done
TOP='title="Click to go to top-level"'
H=html_back_hier
F=html_back_flat
for page in index-sort-c index-sort-l index-date-sort-c index-owner-sort-l \
    index-bin_date-sort-c index-bin_owner-sort-l ; do
    checkLine up $H/a/$page.html "href=\"../$page.html\" $TOP"
    checkLine up $F/a/$page.html "href=\"../$page.html\" $TOP"
    checkLine up $F/d/e/$page.html "href=\"../../$page.html\" $TOP"
    checkLine up $H/d/e/$page.html "href=\"../../$page.html\" $TOP"
    # ..'d' has one entry
    base=`echo $page | sed -e 's/-sort-.$//'`
    checkLine up $H/d/e/$page.html \
        "href=\"../$base.html\" title=\"Click to go to directory d\""
done
if [ -f $H/d/index-sort-c.html ] ; then
    fail up "$H/d/index-sort-c.html should not be written"
fi
# ..and a page in name order leads to its parents in name order
checkLine up $H/d/e/index.html "href=\"../../index.html\" $TOP"
checkLine up $H/d/e/index-bin_date.html \
    "href=\"../../index-bin_date.html\" $TOP"
# ..also when the pages are compressed
runGenhtml back_gz --callgraph -o html_back_gz --hierarchical --html-gzip \
    back.info
UP_D='href="../index.html" title="Click to go to directory d"'
if ! gzip -dc html_back_gz/d/e/index-sort-c.html | grep -q -F "$UP_D" ; then
    fail up "html_back_gz/d/e/index-sort-c.html should lead to d/index.html"
fi

# ----------------------------------------------------------------------
echo "*** 21. the way down from a sorted directory page"
# ----------------------------------------------------------------------
# ..and the link from a directory table to a child directory leads to the
#   child's view in the same order - and the same bin detail - if the child
#   has that view:  not if it has one entry ('d'), nor if it has no column of
#   the type the table is sorted by ('a/b' has no call sites).  Then, to its
#   view in name order.  The hierarchical report has 'a/b' below 'a';  in the
#   flat one, all three are entries of the top level.  From the scenario 20
#   reports
# downLinks page:  the child directory page links of 'page', sorted
downLinks()
{
    grep -o 'href="[^"./][^"#]*/index[^"#]*' $1 | sed -e 's/^href="//' |
        sort -u | tr '\n' ' '
}
# checkDown page expected-links
checkDown()
{
    local got=`downLinks $1`
    if [ "$got" != "$2" ] ; then
        fail down "$1:  links '$got', expected '$2'"
    fi
}
for v in '' -date -owner ; do
    for s in -sort-c -sort-f -sort-l ; do
        c=$s
        if [ $s == -sort-c ] ; then
            c=     # 'a/b' has no call sites
        fi
        checkDown $H/index$v$s.html "a/index$v$s.html d/index$v.html "
        checkDown $H/a/index$v$s.html "b/index$v$c.html "
        checkDown $F/index$v$s.html \
            "a/b/index$v$c.html a/index$v$s.html d/e/index$v$s.html "
    done
    # ..and a page in name order leads to the pages in name order
    checkDown $H/index$v.html "a/index$v.html d/index$v.html "
    checkDown $F/index$v.html "a/b/index$v.html a/index$v.html d/e/index$v.html "
done
# ..the owner and date tables:  to the child's table in the same order
for v in bin_date bin_owner ; do
    for s in -sort-c -sort-l ; do
        checkLine down $H/index-$v$s.html "href=\"a/index-$v$s.html#"
        checkLine down $H/index-$v$s.html "href=\"d/index-$v.html#"
    done
done
# ..and a link into a compressed report finds the sorted page too
checkDown_gz()
{
    gzip -dc $1 >gz.html
    checkDown gz.html "$2"
}
checkDown_gz html_back_gz/index-sort-f.html "a/index-sort-f.html d/index.html "
checkDown_gz html_back_gz/a/index-sort-c.html "b/index.html "
# ..and with 'case_insensitive':  the pages of 'Up/Sub' are written as
#   'up/sub/' - the source files are found under their lower-case names too
mkdir -p ci/up/sub
for f in Up/x.c Up/Sub/p.c Up/Sub/q.c ; do
    cp solo/x.c ci/`echo $f | tr A-Z a-z`
    sed -e "s|^SF:.*|SF:ci/$f|" solo.info
done >ci.info
runGenhtml ci --callgraph -o html_ci --hierarchical --rc case_insensitive=1 \
    ci.info
checkDown html_ci/up/index-sort-f.html "sub/index-sort-f.html "

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'differential2' $LOCAL_COVERAGE 0
fi

exit $STATUS
