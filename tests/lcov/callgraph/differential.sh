#! /usr/bin/env bash

# Call sites in a differential report:  the categorizer, the summaries and the
# genhtml display of both directions of the callgraph.
#
# A call site is categorized exactly as a line, a branch or an MC/DC expression
#   is - by comparing the current count against the baseline count of the *same
#   site*, where "the same site" means the same (line, column, ordinal) after the
#   diff has mapped the baseline line number onto a current one.  So the twelve
#   displayed categories all have to be reachable, and this fixture reaches every
#   one of them:  the whole point of the metric in a differential report is
#   telling "this call was already never taken" (UBC) from "this call stopped
#   being taken" (LBC) from "this call is new and is not taken" (UNC), and a
#   fixture which only produced the easy half would not notice the other.
#
# The site is categorized against the *caller's* diff, not the callee's - it is
#   the caller's source line that the call is on.  'main' calls 'c' twice on a
#   newly inserted line, and 'c' itself lives in a file which did not change at
#   all:  those two sites are still UNC and GNC, and not UBC/CBC.
#
# genhtml shows the same data three ways, and the three have to agree:
#   - one number per function, in the function table (the sites the function
#     contains - the 'per file' view, which is what FNCF/FNCH count);
#   - that function's rows on the two call site pages (the sites it contains, and
#     the sites which target it - the 'per function' view, which is derived);
#   - the source line itself, with the identifier at each call site linked to the
#     first of those two pages.
# The last of those is the one with a trap in it:  the columns index the raw
#   source text, the page shows escaped text, and 'html2lcov' recovers the source
#   from the page by stripping tags.  So the round trip through 'html2lcov' is
#   asserted here as well - a decoration which added any *text* to a source line
#   would come back as source and change it.
#
# Everything here is a hand-written '.info' over a checked-in source, so it needs
#   no compiler and runs on every platform.  See 'format.sh' for the record
#   itself and 'resolve.sh' for the callee-side resolution in isolation.
#
# The test is split in two, to balance execution time:  this part is scenarios
#   1 to 11 and differential2.sh is 12 to 21.  Each part runs in a working
#   directory of its own and builds the shared fixtures via
#   differential_common.sh, so they cannot collide.

source ../../common.tst

WORKDIR=differential.d
source ./differential_common.sh

# ----------------------------------------------------------------------
echo "*** 1. every category, and the totals"
# ----------------------------------------------------------------------
runGenhtml diff --callgraph --show-proportion -o html \
    --baseline-file base.info --diff-file c.udiff curr.info

# The per-file breakdown, in display order.  The numbers are of the rows of the
#   callees page:  the two records at 3:24 lead to one destination and are one
#   row.  'aa' took it, so the row is hit and categorized 'GIC'.  20 sites:
#   the 14 current rows, the two the baseline had at a line which still exists,
#   and the four on baseline lines the diff deleted.  Those six have no row on
#   any page; they are counted as their records are.
# The fixture writes a sixteenth current record - 11:36 calls 'ext', which no file
#   of this report defines - and it is in none of these numbers:  a call whose
#   callee the report cannot name is dropped, and it is dropped out of both
#   versions, so it produces no category at all rather than the 'DUB'/'DCB' of
#   something the diff removed.  The baseline is resolved by the same rule as the
#   current data, so the site is not on either side of the comparison
checkLine diff diff.log \
    '    callgraph: UNC:1 LBC:1 UBC:2 GBC:1 GIC:1 GNC:4 CBC:4 EUB:1 ECB:1 DUB:1 DCB:3'

# ..and the two places the same numbers are said as a proportion.  Only the
#   sites which are in the current version are in the totals - a '.info' knows
#   nothing about a baseline - so this is 14 and not 20.  They are the numbers of
#   the header of the callees page
checkLine diff diff.log '  lines=9 hit=9 functions=4 hit=4 callgraph=14 hit=10'
checkPattern diff diff.log '  callgraph\.+: 71\.4% \(10 of 14 callees\)'

# 'lib.cpp' contains no calls, so it has no line of its own here:  the file is
#   only in this report as a callee, and the caller-side total of a file with no
#   call sites is not a 0/0 rate to display
checkLine diff diff.log '  lines=5 hit=4 functions=6 hit=5'
checkNoLine diff diff.log '  lines=5 hit=4 functions=6 hit=5 callgraph='

# ----------------------------------------------------------------------
echo "*** 2. the two directions of the callgraph, a page each"
# ----------------------------------------------------------------------
# Each direction of the callgraph is a page of its own:  the calls each function
#   of the file makes, and the calls made to it.  A function is on the page of a
#   direction only when it has something to say there, so the two pages of one
#   file need not list the same functions - and a file whose functions all make
#   no calls has no 'callees' page at all.
# This is read out of the pages rather than eyeballed because the two directions
#   are generated by different code from different data - the callees from the
#   function's own records, the callers from the derived index - and the
#   assertion worth making is that they agree with each other.
#   The dumps are 'dump.pl', which differential_common.sh writes.

# The callers page of the file which does the calling, in the order the page is
#   in:  by function name, which is how a reader looks one up.  The column before
#   the name is the way to the other side of the callgraph and the one after it is
#   the proportion of this function's own side of it which the tests exercised,
#   and neither of them is a column the caller rows fill:  they belong to the
#   function, so they span its rows and only its first row carries them.
#   The name cell is dumped separately, so it is the '*<rows>' after the function
#   name rather than a field of its own, which is why the first field below is the
#   cell which leads to the other direction
# Nothing in the report calls 'main', and it ran anyway, so its one row names no
#   call site:  the count is the difference between the times it was entered and
#   the times a known site entered it, which is a fact about the callee and has no
#   TLA of its own - it is not a coverpoint and has no baseline to be compared
#   against.  It is in neither half of the proportion for the same reason, which
#   is what leaves 'main' with no proportion at all - '-', and not '0 / 0', which
#   would invite the reader to divide two numbers which are not one.  That is what
#   its name cell's note says, in the one place a reader of the whole page will
#   see it;  the other three functions are entered exactly as often as their one
#   caller says, so they have neither the row nor the note
checkTables caller html/proj/c.cpp.callers.html <<'EOF'
both*1|caller_both_0|100.0 % (2 / 2)|100.0 % (1 / 1)|main|c.cpp:15:13|GNC>#top^2|1>#top
dispatch*1|caller_dispatch_0|66.7 % (2 / 3)|100.0 % (1 / 1)|main|c.cpp:16:30|1>#top
main*1{external callers only}|-|80.0 % (4 / 5)|-|<deduced external callers>|||(1)
mix*1|caller_mix_0|50.0 % (2 / 4)|100.0 % (1 / 1)|main|c.cpp:16:22|GNC>#top|1>#top
EOF

# ..and the callees page of the same file, which is the same four functions the
#   other way round.  All four make calls and all four are called, so both pages
#   list all four - and every row of both leads to the other one, with the
#   proportion of that direction as the text of the link.  Except 'main' here:
#   its one caller is outside the report and has no count, so there is no
#   proportion to show, and the cell is empty rather than a link reading '-'.
# 11:15 is one location with two destinations, so its second row has no location
#   cell of its own.
# 'dispatch' also made the call to 'ext' which scenario 1 describes, and what is
#   left of it is the '<external callee>' row:  it says that the call existed
#   without naming a callee the report no longer has.  Its location, category and
#   count cells are all empty even here, where every other row of the page has a
#   category - the site which carried all three is what was dropped, and a
#   differential category is a comparison of two sides neither of which has it.
#   It is in neither half of 'dispatch's proportion either, which is why that is
#   2 of 3 and not 2 of 4
# The category cell of a row leads to the next group of its own category:  past
#   the whole run of rows which share it, to the next row which has it again, and
#   to the top of the page when there is no later one.  So the three contiguous
#   'CBC' rows of 'both' and 'dispatch' form one chain and the two 'GNC' rows of
#   'main' at 15:13 and 16:12 both lead past 16:16 to 16:22
# The row at 3:24 is the two records of the fixture, 'a' (UIC, not taken) and
#   'aa' (GIC, taken).  The row was taken, so it is 'GIC':  a category has to
#   agree with the count it is shown with
checkTables callee html/proj/c.cpp.callees.html <<'EOF'
both*2|site_3_12_1|100.0 % (1 / 1)^2|100.0 % (2 / 2)^2|3:12{site_3_12}|a|CBC>#site_11_15_1|3>#site_11_27_1
both|site_3_24_1|3:24{site_3_24}|a, aa|GIC>#top|2>#site_11_27_1
dispatch*4|site_11_15_1|100.0 % (1 / 1)^4|66.7 % (2 / 3)^4|11:15{site_11_15}^2|Circle::area|CBC>#site_11_27_1|2>#site_11_27_1
dispatch|site_11_15_2|Square::area|UBC>#site_7_12_1|0>#site_16_16_1
dispatch|site_11_27_1|11:27{site_11_27}|Circle::area|CBC>#site_7_36_1|1>#site_16_22_1
dispatch|-||<external callee>||
main*5|site_15_13_1|^5|80.0 % (4 / 5)^5|15:13{site_15_13}|both|GNC>#site_16_22_1^2|1>#site_16_22_1
main|site_16_12_1|16:12{site_16_12}|c|1>#site_16_22_1
main|site_16_16_1|16:16{site_16_16}|c|UNC>#top|0>#site_7_12_1
main|site_16_22_1|16:22{site_16_22}|mix|GNC>#top^2|1>#site_7_18_1
main|site_16_30_1|16:30{site_16_30}|dispatch|1>#site_7_18_1
mix*4|site_7_12_1|100.0 % (1 / 1)^4|50.0 % (2 / 4)^4|7:12{site_7_12}|a|UBC>#top|0>#site_7_24_1
mix|site_7_18_1|7:18{site_7_18}|b|GBC>#top|4>#site_7_36_1
mix|site_7_24_1|7:24{site_7_24}|c|LBC>#top|0>#top
mix|site_7_36_1|7:36{site_7_36}|a|CBC>#top|2>#top
EOF

# ..and the callers page of the file which is only called:  'lib.cpp' holds no
#   call data of its own, so not one of its functions has anything to say in the
#   other direction and the report has no callees page for it at all.  Hence also
#   no link to the other direction in any of these name cells - the page a link
#   leads to has to exist
if [ -f html/proj/lib.cpp.callees.html ] ; then
    fail callee "a callees page was written for a file which makes no calls"
fi
# The two symbols at line 1 are one entry with two aliases, and their callers
#   tell them apart:  they are two alias groups, laid out as the function table
#   lays them out.  The function comes first with its summary block:  one row
#   per unique call site of both groups, beside its name and the proportion of
#   all of those sites, which span the block - and then each group's callers,
#   beside a cell naming the group and the proportion of its own callers.  The
#   site at 3:24, which leads to both groups, is under both of them and is one
#   row of the summary, hit since 'aa' took it:  'UIC' in 'a' and 'GIC' in 'aa'
#   are one call which is 'GIC', so the function has three of four sites hit.
#   The summary is in the order a reader fixing the tests wants it:  the worst
#   category first, then the fewest calls, then the location - so the 'UBC' at
#   7:12, then the 'GIC', then the two 'CBC's, the one with fewer calls first.
#   The category and count chains tour the groups too:  'GIC' at 3:24 leads to
#   the row of 'aa' which has it
checkTables callee html/proj/lib.cpp.callers.html <<'EOF'
Circle::area*2|caller_Circle::area_0|100.0 % (2 / 2)^2|dispatch|c.cpp:11:15|CBC>#caller_a_2^2|2>#caller_a_1
Circle::area|caller_Circle::area_1|dispatch|c.cpp:11:27|1>#caller_a_1
Square::area*1|caller_Square::area_0|0.0 % (0 / 1)|dispatch|c.cpp:11:15|UBC>#caller_a_6^2|0>#caller_a_5
a*4|caller_a_0|75.0 % (3 / 4)^4|mix|c.cpp:7:12|0>#caller_a_5
a|caller_a_1|both|c.cpp:3:24|GIC>#caller_a_8|2>#caller_a_7
a|caller_a_2|mix|c.cpp:7:36|CBC>#caller_a_7^3|2>#caller_a_7
a|caller_a_3|both|c.cpp:3:12|3>#caller_a_7
a|caller_a_4|a{group_a}^4|50.0 % (2 / 4)^4|both|c.cpp:3:12|3>#caller_a_7
a|caller_a_5|both|c.cpp:3:24|UIC>#top|0>#caller_c_0
a|caller_a_6|mix|c.cpp:7:12|UBC>#top|0>#caller_c_0
a|caller_a_7|mix|c.cpp:7:36|CBC>#top|2>#caller_c_1
a|caller_a_8|aa{group_aa}|100.0 % (1 / 1)|both|c.cpp:3:24|GIC>#top|2>#caller_c_1
b*1|caller_b_0|100.0 % (1 / 1)|mix|c.cpp:7:18|GBC>#top|4>#caller_c_1
c*3|caller_c_0|33.3 % (1 / 3)^3|mix|c.cpp:7:24|LBC>#top|0>#caller_c_2
c|caller_c_1|main|c.cpp:16:12|GNC>#top|1>#top
c|caller_c_2|main|c.cpp:16:16|UNC>#top|0>#top
EOF

# ..and neither page of 'c.cpp' carries the note the name cells used to, since
#   the way to the other direction is a column of its own:  one cell per function,
#   in the same place on every row, whether or not that function has one
for page in c.cpp.callers c.cpp.callees ; do
    checkNoLine xref html/proj/$page.html 'calleeFnNote"><a href='
done
# 'lib.cpp' has no callees page, so its callers page has no column leading to one
#   - a column no function of the file could have an entry in is not written at all
checkNoLine xref html/proj/lib.cpp.callers.html 'class="calleeXref'
checkNoLine xref html/proj/lib.cpp.callers.html '<td class="tableHead">Callee</td>'
# ..and the function table of each of the two files names the directions that file
#   has:  both of them for the caller, and only the one for the file which is
#   called and calls nothing
checkPattern xref html/proj/c.cpp.func.html '<td class="tableHead">Callers <span'
checkPattern xref html/proj/c.cpp.func.html '<td class="tableHead">Callgraph <span'
checkPattern xref html/proj/lib.cpp.func.html '<td class="tableHead">Callers <span'
checkNoLine xref html/proj/lib.cpp.func.html '<td class="tableHead">Callgraph'
# ..and in the function table those columns are at the right, with the other
#   proportions of the function - one column per direction:  the callee side had
#   a column on each side of the name, saying the same thing twice
checkColumns xref html/proj/c.cpp.func.html <<'EOF'
Function Name
TLA
Hit count
Lines
Callers
Callgraph
EOF
# ..while on the two call site pages the other direction stays left of the name:
#   there the cell is the only thing naming the other page
checkColumns xref html/proj/c.cpp.callers.html <<'EOF'
Callee
Function Name
Rate
Called from
Call site
TLA
Count
EOF
checkColumns xref html/proj/c.cpp.callees.html <<'EOF'
Caller
Function Name
Rate
Call site
Callee
TLA
Count
EOF
# ..and an alias has no link of its own in either column:  the callgraph pages
#   list a function under its leader symbol, which is the row above it.  Each
#   proportion leads to this function's own entry on the page of that direction,
#   and is written and coloured as every other proportion of this table is
checkLine xref html/proj/lib.cpp.func.html \
    '<td class=coverPerMed><a href="lib.cpp.callers.html#func_a" title="Click to go to the callers of this function">75.0&nbsp;% (3 / 4)</a></td>'
checkLine xref html/proj/lib.cpp.func.html \
    '<td class=coverPerHi><a href="lib.cpp.callers.html#func_Circle::area" title="Click to go to the callers of this function">100.0&nbsp;% (2 / 2)</a></td>'
checkLine xref html/proj/lib.cpp.func.html \
    '<td class=coverPerLo><a href="lib.cpp.callers.html#func_Square::area" title="Click to go to the callers of this function">0.0&nbsp;% (0 / 1)</a></td>'
checkNoLine xref html/proj/lib.cpp.func.html 'class="calleeXref'
# ..and a function none of whose rows carries a count has no proportion to
#   show:  there is no honest percentage of nothing, so the cell is empty and
#   leads nowhere - 'main' is called from outside this report and from nowhere it
#   names
checkLine xref html/proj/c.cpp.func.html '<td class="coverFn"></td>'
checkNoLine xref html/proj/c.cpp.func.html 'c.cpp.callers.html#func_main'
checkNoLine xref html/proj/lib.cpp.func.html '#func_aa'

# ..and the row of a group says on hover what a group is, the name it carries
#   being one which need not appear in the sources at all
if [ -f html/proj/lib.cpp.callers.html ] &&
    ! grep -q -F -e 'one alias group of this function' \
    html/proj/lib.cpp.callers.html ; then
    fail callee "the row of an alias group does not say what a group is"
fi
# ..and in the function table each group is a row under the function, with its
#   own category and count, and the proportion of its own callers - leading to
#   its rows on the callers page.  The function's row has the proportion of all
#   of its call sites, 3 of 4 - the site under both groups is one site
checkLine groups html/proj/lib.cpp.func.html \
    'lib.cpp.callers.html#func_a" title="Click to go to the callers of this function">75.0&nbsp;% (3 / 4)'
checkLine groups html/proj/lib.cpp.func.html \
    'lib.cpp.callers.html#group_a" title="Click to go to the callers of this alias group">50.0&nbsp;% (2 / 4)'
checkLine groups html/proj/lib.cpp.func.html \
    'lib.cpp.callers.html#group_aa" title="Click to go to the callers of this alias group">100.0&nbsp;% (1 / 1)'

# The scaffolding which makes each page readable as a function at a time:  a
#   rule above the first row of each function, and the name cell of every second
#   function in the other of two colours.  Both are CSS classes rather than
#   markup, so they are asserted where they are emitted - a first row per
#   function, on every page, and the two colours in turn
for page in c.cpp.callers c.cpp.callees lib.cpp.callers ; do
    PAGE=html/proj/$page.html
    FIRST=`grep -c -F -e 'class="callgraphFirstRow"' $PAGE`
    NAMED=`grep -c -E 'class="calleeFn(Alt)?"' $PAGE`
    if [ "$FIRST" != "$NAMED" ] ; then
        fail rows "$page: $FIRST separator rows for $NAMED functions"
    fi
    # ..and they are the same rows:  a separator anywhere else would cut a
    #   function in half.  Asked of the whole row and not of the line after the
    #   separator, since the name is no longer the first cell of it - the column
    #   which leads to the other direction is left of the name, and the annotated
    #   page has two more columns left of that
    MISMATCH=`perl -ne 'if (m|^\s*<tr\b([^>]*)>|) {
                            $first = $1 =~ /callgraphFirstRow/ ? 1 : 0;
                            $named = 0;
                            next;
                        }
                        $named = 1 if m|class="calleeFn(?:Alt)?"|;
                        ++$bad if m|^\s*</tr>| && $first != $named;
                        END { print($bad + 0) }' $PAGE`
    if [ "$MISMATCH" != 0 ] ; then
        fail rows "$page: $MISMATCH rows separate what is not a function"
    fi
    perl -ne 'print("$1\n") if /class="callee(Fn|FnAlt)"/;' $PAGE > $page.actual
done
# the two pages of 'c.cpp' hold the same four functions, and 'lib.cpp' five
for page in c.cpp.callers c.cpp.callees ; do
    cat > $page.expect <<'EOF'
Fn
FnAlt
Fn
FnAlt
EOF
done
cat > lib.cpp.callers.expect <<'EOF'
Fn
FnAlt
Fn
FnAlt
Fn
EOF
for page in c.cpp.callers c.cpp.callees lib.cpp.callers ; do
    if ! diff -u $page.expect $page.actual ; then
        fail rows "$page: the name cells do not alternate"
    fi
done

# The link on a caller's name leads to the calls that caller makes, at the site
#   the row is about:  which row of the site group it is, so that a location with
#   several destinations does not land the reader on the wrong one - and on the
#   callees page of the file which defines the caller, which is the page that
#   list is on.  'Square::area' is the second row of 11:15 and 'Circle::area' the
#   first
# ..and it is a report-root-relative path, because a caller need not be in the
#   same directory as the function it calls
checkLine callee html/proj/lib.cpp.callers.html \
    'href="../proj/c.cpp.callees.html#site_11_15_2"'
checkLine callee html/proj/lib.cpp.callers.html \
    'href="../proj/c.cpp.callees.html#site_11_15_1"'

# ..and the other way round:  the link on a callee's name leads to that callee's
#   own callers page, which is the list of everything else that calls it
checkLine caller html/proj/c.cpp.callees.html \
    'href="../proj/lib.cpp.callers.html#func_Circle::area"'

# Both pages are in both orders, and each of them says which one it is:  the
#   heading of the order the page is already in is the only one without a link,
#   exactly as in the function table
for view in callers callees ; do
    checkLine sort html/proj/c.cpp.$view.html \
        "<a href=\"c.cpp.$view-c.html#coverageTable\">"
    checkLine sort html/proj/c.cpp.$view-c.html \
        "<a href=\"c.cpp.$view.html#coverageTable\">"
done
# ..the second of them by how much of that direction the tests exercised, least
#   first, ties by name:  'mix' made two of its four calls, 'dispatch' two of
#   three, 'main' four of five and every call 'both' makes was made
perl dump.pl html/proj/c.cpp.callees-c.html |
    perl -ne 'print("$1\n") if /^([^|*]+)\*/;' > order.actual
cat > order.expect <<'EOF'
mix
dispatch
main
both
EOF
if ! diff -u order.expect order.actual ; then
    fail sort "unexpected order on the unexercised-callee page"
fi
# ..which is the proportion and not the count of unexercised rows behind it, as
#   the callers of 'lib.cpp' show:  'Square::area' has one caller and it never
#   called, so it is the first function a reader should look at, while 'a' and 'c'
#   each have two callers which never called - more rows left, but a smaller share
#   of them.  Ties at every call made go by name, and an upper case letter sorts
#   before a lower case one
perl dump.pl html/proj/lib.cpp.callers-c.html |
    perl -ne 'print("$1\n") if /^([^|*]+)\*/;' > order_c.actual
cat > order_c.expect <<'EOF'
Square::area
c
a
Circle::area
b
EOF
if ! diff -u order_c.expect order_c.actual ; then
    fail sort "unexpected order on the unexercised-caller page"
fi
# ..and a reader who followed a link keeps the order they were in:  the way to
#   the other direction, to another file and to the other page of this one are
#   all named with the suffix of the page they are on
checkLine sort html/proj/c.cpp.callees-c.html 'href="c.cpp.callers-c.html#func_mix"'
checkLine sort html/proj/lib.cpp.callers-c.html \
    'href="../proj/c.cpp.callees-c.html#site_11_15_1"'

# ----------------------------------------------------------------------
echo "*** 3. the per-function proportion, and the sort page"
# ----------------------------------------------------------------------
# One number per function in the function table:  the sites the function
#   *contains*.  That is not the number of rows in its 'callers' table, and the
#   two do not total to each other - which is exactly why both are shown.
# It counts the rows of the callees page, so 'both' is 2 of 2:  the two records
#   at 3:24 lead to one place and are one row, which was taken.  It is the Rate
#   of the function on that page
# ..and the cell is the way to the sites it counts:  a link to this function's
#   row of the call site page, which every function counted here has
TITLE='title="Click to go to the call sites of this function"'
for expect in \
    "<td class=coverPerHi><a href=\"c.cpp.callees.html#func_both\" $TITLE>100.0&nbsp;% (2 / 2)</a></td>" \
    "<td class=coverPerLo><a href=\"c.cpp.callees.html#func_mix\" $TITLE>50.0&nbsp;% (2 / 4)</a></td>" \
    "<td class=coverPerLo><a href=\"c.cpp.callees.html#func_dispatch\" $TITLE>66.7&nbsp;% (2 / 3)</a></td>" \
    "<td class=coverPerMed><a href=\"c.cpp.callees.html#func_main\" $TITLE>80.0&nbsp;% (4 / 5)</a></td>" ; do
    checkLine proportion html/proj/c.cpp.func.html "$expect"
done
# ..and each of those functions is on the page the link names.  The anchor is on
#   the name cell and not on the row, because the row is a call site's and carries
#   that site's anchor:  one row of the one table can be the answer to both links
for func in both mix dispatch main ; do
    checkLine proportion html/proj/c.cpp.callees.html \
        "id=\"func_$func\"><a href=\"c.cpp.gcov.html#L"
done

# ..and the file is sortable by how many of its sites are not taken, on a page
#   of its own like every other sort order
if [ ! -f html/proj/c.cpp.func-x.html ] ; then
    fail sortpage "no callee sort page was written"
else
    # 'mix' misses 2 of 4, 'dispatch' and 'main' one each, and 'both' none:
    #   most missed first, ties by name
    perl -ne 'print("$1\n") if /<td class="coverFn"><a href="[^"]*">([^<]*)</;' \
        html/proj/c.cpp.func-x.html > sortpage.actual
    cat > sortpage.expect <<'EOF'
mix
dispatch
main
both
EOF
    if ! diff -u sortpage.expect sortpage.actual ; then
        fail sortpage "unexpected order on the callee sort page"
    fi
fi

# ----------------------------------------------------------------------
echo "*** 4. the source view"
# ----------------------------------------------------------------------
# The identifier at each call site column is linked to that site's group in the
#   table above.  The column is the compiler's, and the source is the reader's -
#   so it is checked before it is used, and a column which does not hold one of
#   the site's callees is not decorated
checkLine source html/proj/c.cpp.gcov.html \
    '<a class="callSite" href="c.cpp.callees.html#site_3_12" data-calls="3: a">a</a>'

# a site which was never taken is marked as such, in the source as in the tables
checkLine source html/proj/c.cpp.gcov.html \
    '<a class="callSiteLo" href="c.cpp.callees.html#site_7_12" data-calls="0: a">a</a>'

# a site with more than one destination says how many, and says it with CSS
#   rather than with text - see the round trip in scenario 7
checkLine source html/proj/c.cpp.gcov.html \
    'data-calls="2: Circle::area&#10;0: Square::area">area</a><span class="calleeMulti" data-n="2"></span>'
COUNT=`grep -c -F -e 'class="calleeMulti" data-n=' html/proj/c.cpp.gcov.html`
if [ 1 != "$COUNT" ] ; then
    fail source "expected exactly one multi-destination marker, got $COUNT"
fi

# 16:12 is a call to 'c' whose column holds 't' - which is what a compiler does
#   with a nested call:  it folds the location of a call in an argument list onto
#   the enclosing expression.  No text on the line names 'c' at that column, so
#   the two verified reads both fail and 'strict_callee_match' decides what
#   happens.  By default it is 0, and the column is believed anyway - the text it
#   points at is linked to the site.  That is the answer C++ needs, where an
#   operator call, a virtual call and a call through a pointer are all written as
#   something other than the callee's name;  the cost is a case like this one,
#   where the identifier is on the line for another reason
checkLine source html/proj/c.cpp.gcov.html \
    '<a class="callSite" href="c.cpp.callees.html#site_16_12" data-calls="1: c">t</a>'
checkLine source html/proj/c.cpp.gcov.html \
    '<a class="callSite" href="c.cpp.callees.html#site_16_22" data-calls="1: mix">mix</a>'
# ..so nothing on this line needs the trailing comment or the line-number link
checkNoLine source html/proj/c.cpp.gcov.html '<a href="#site_16_12"'
checkNoLine source html/proj/c.cpp.gcov.html 'data-callee="c"'
# ..and the keyword just left of the call is not what gets linked:  the relaxed
#   read looks left of the column first, which here is 'return'
checkNoLine source html/proj/c.cpp.gcov.html '>return</a>'
# ..and a line with nothing wrong with it has no line-number link
checkNoLine source html/proj/c.cpp.gcov.html '<a href="#site_3_12"'

# 'strict_callee_match=1' is the other answer:  only a verified read decorates,
#   and a site like 16:12 is named in a comment appended to the line, whose text
#   the stylesheet generates - see the round trip in scenario 7.  A setting and
#   not an option, so it is set with '--rc'
runGenhtml strict --callgraph --baseline-file base.info --diff-file c.udiff \
    --rc strict_callee_match=1 -o html_strict curr.info
checkLine strict html_strict/proj/c.cpp.gcov.html \
    '<span class="callgraphAnnot"><a class="callSite callgraphAnnot" href="c.cpp.callees.html#site_16_12" title="call recorded at column 12" data-callee="c"></a></span>'
checkNoLine strict html_strict/proj/c.cpp.gcov.html \
    '#site_16_12" data-calls='
# ..and a site whose column does hold its callee's name is decorated either way
checkLine strict html_strict/proj/c.cpp.gcov.html \
    '<a class="callSite" href="c.cpp.callees.html#site_16_22" data-calls="1: mix">mix</a>'

# The dropped call to 'ext' is not pointed at either, since there is no longer a
#   row for the link to lead to.  The other two calls on the same line are still
#   decorated:  what was dropped is one site and not the line
checkNoLine source html/proj/c.cpp.gcov.html 'site_11_36'
checkLine source html/proj/c.cpp.gcov.html 'site_11_15'
checkLine source html/proj/c.cpp.gcov.html 'site_11_27'

# A site which is only in the baseline is not in the current source at all, so
#   it has no line to decorate:  ECB, EUB, DCB and DUB are in the tables and the
#   bins, and nowhere in the source view
checkNoLine source html/proj/c.cpp.gcov.html '#site_3_18'
checkNoLine source html/proj/c.cpp.gcov.html '#site_19_12'

# The CSS the above depends on.  A class which is emitted and not defined styles
#   nothing, and nothing says so - which is why it is asserted rather than
#   assumed;  'check_tla_css' does the same for the TLA classes, which the tables
#   also use
for class in 'a.callSite' 'a.callSiteLo' 'span.calleeMulti::after' \
    'span.callgraphAnnot::before' 'a.callgraphAnnot::after' \
    'span.callgraphCaption' 'span.calleeFnNote' \
    'td.calleeFn' 'td.calleeFnAlt' 'td.calleeAnnot' 'td.calleeAnnotAlt' \
    'td.calleeXref' 'td.calleeXrefAlt' \
    'tr.callgraphFirstRow td' \
    'td.callgraphNote' 'td.calleeFnAlias' 'td.coverCallgraph' \
    'td.coverCallgraphLo' 'td.coverCallgraphHi' 'td.coverCallgraphUnknown' \
    'tr.callgraphGroupRow td.coverCallgraph' 'tr.callgraphGroupRow td.coverPerLo' \
    'tr.fnGroupRow td.coverFn' 'tr.fnGroupRow td.tlaUNC' ; do
    checkLine css html/gcov.css "$class"
done
# ..and the cross-direction cell which leads somewhere is a proportion, coloured
#   by the 'coverPer' classes:  the three it was coloured by when it showed no
#   number are gone
for class in 'td.calleeXrefHi' 'td.calleeXrefMed' 'td.calleeXrefLo' ; do
    checkNoLine css html/gcov.css "$class"
done
check_tla_css html
if [ 0 != $? ] ; then
    fail css "TLA styles missing from the stylesheet"
fi

# ----------------------------------------------------------------------
echo "*** 5. owner and date bins"
# ----------------------------------------------------------------------
# A call site is at one point in the source, so the annotation of the line it is
#   on says who wrote the call and when - which is why this metric has owner and
#   date bins where function coverage does not.
# The dates are computed from the current time and not written down:  a literal
#   is a date which gets older every day, so the bin it lands in would depend on
#   when the suite ran.
cat >ann.pm <<'EOF'
package ann;

# Two owners and two dates, split at line 9 of the file:  'both' and 'mix' are
#   'bertie', 'dispatch' and 'main' are 'fred'.  So each owner bin holds nine call
#   sites of 'c.cpp' and the two bins between them hold every category which is
#   binned at all - which does not include the deleted ones.

use strict;
use POSIX qw(strftime);

sub new
{
    my $class = shift;
    return bless [], $class;
}

sub annotate
{
    my ($self, $file) = @_;
    # three days ago:  inside the '(1,7] days' bin for the cutpoints below, and
    #   far enough from either edge that the run's own duration cannot move it
    my $recent =
        strftime('%Y-%m-%dT%H:%M:%S-00:00', gmtime(time() - 3 * 24 * 60 * 60));
    open(my $fh, '<', $file) or return (1, []);
    my @lines;
    my $n = 0;
    while (my $line = <$fh>) {
        chomp($line);
        ++$n;
        my $old = $n >= 9;
        my ($who, $mail) =
            $old ? ('fred', 'uncle.fred@ickenham.uk')
              : ('bertie', 'bertie.wooster@jeeves.co.uk');
        push(@lines,
             [$line, $who, $mail,
              $old ? '2020-01-01T00:00:00-00:00' : $recent, "CL$n"]);
    }
    close($fh);
    return (0, \@lines);
}

1;
EOF

# a criteria module which writes down what it was handed:  the point of the case
#   is that the call-site bins reach the callback, so the callback has to say so
cat >dumpcrit.pm <<'EOF'
package dumpcrit;

use strict;

sub new
{
    my $class = shift;
    return bless [], $class;
}

sub check_criteria
{
    my ($self, $name, $type, $db) = @_;
    open(my $fh, '>>', 'criteria_dump.txt') or die("cannot append: $!");
    foreach my $key (sort keys %$db) {
        foreach my $bin (sort keys %{$db->{$key}}) {
            my $v = $db->{$key}->{$bin};
            print($fh "$type|$key|$bin|",
                  ref($v) ? join(',', map({ "$_=$v->{$_}" } sort keys %$v)) :
                      $v,
                  "\n");
        }
    }
    close($fh);
    return (0, []);
}

1;
EOF

rm -f criteria_dump.txt
runGenhtml dates --callgraph --show-proportion -o html_dates \
    --baseline-file base.info --diff-file c.udiff curr.info \
    --annotate-script `pwd`/ann.pm --date-bins 1,7 --show-owners all \
    --criteria-script `pwd`/dumpcrit.pm \
    --rc criteria_callback_data=date --rc criteria_callback_levels=top

# bin 1 is '(1,7] days' - 'bertie' - and bin 2 is everything older.  Every
#   category which is binned at all is here;  'DUB' and 'DCB' are not, because a
#   deleted line has no annotation to bin it by.  As in every other count, the two
#   records at 3:24 are the one 'GIC' row of the page
checkLine dates criteria_dump.txt \
    'top|callgraph|1|CBC=2,ECB=1,EUB=1,GBC=1,GIC=1,LBC=1,UBC=1,found=8,hit=4'
checkLine dates criteria_dump.txt \
    'top|callgraph|2|CBC=2,GNC=4,UBC=1,UNC=1,found=8,hit=6'

rm -f criteria_dump.txt
runGenhtml owners --callgraph --show-proportion -o html_owners \
    --baseline-file base.info --diff-file c.udiff curr.info \
    --annotate-script `pwd`/ann.pm --show-owners all \
    --criteria-script `pwd`/dumpcrit.pm \
    --rc criteria_callback_data=owner --rc criteria_callback_levels=top

checkLine owners criteria_dump.txt \
    'top|callgraph|bertie|CBC=2,ECB=1,EUB=1,GBC=1,GIC=1,LBC=1,UBC=1,found=8,hit=4'
checkLine owners criteria_dump.txt \
    'top|callgraph|fred|CBC=2,GNC=4,UBC=1,UNC=1,found=8,hit=6'

# ..and the count in a bin is a link to the first call site in it - the half of
#   the bin data which the criteria callback never sees.  Line 7 holds the LBC
#   site 'mix -> c' and line 16 the UNC site 'main -> c';  the link names the
#   file by basename, because it is relative to the page it appears on
lbc='<a href="c.cpp.gcov.html#L7" class="tlaBgLBC" title="Go to first LBC callee'
unc='<a href="c.cpp.gcov.html#L16" class="tlaBgUNC" title="Go to first UNC callee'
checkLine owners html_owners/proj/index-bin_owner.html \
    "$lbc in 'bertie' bin in c.cpp\">"
checkLine owners html_owners/proj/index-bin_owner.html \
    "$unc in 'fred' bin in c.cpp\">"
# the other run bins by date:  three days ago lands in '(1,7]', 2020 does not
checkLine dates html_dates/proj/index-bin_date.html \
    "$lbc in '(1,7] days' bin in c.cpp\">"
checkLine dates html_dates/proj/index-bin_date.html \
    "$unc in '(7..) days' bin in c.cpp\">"
# ..and the same link from the file table, which is not binned at all
checkLine diff html/proj/index.html "$lbc in c.cpp\">"
# ..and on the callees page of the file, where the same numbers are a count of
#   the rows of the table below them, the link goes to the first row it counts
#   rather than to the source line:  the first UBC site on the page is the second
#   call of 'dispatch', which is fred's, while the first of bertie's is the first
#   call of 'mix' - 'both' and 'mix' being bertie's, and the page in name order.
#   The source view links the same bins to the lines those sites are on
for page in dates owners ; do
    checkLine $page html_$page/proj/c.cpp.callees.html \
        '<a href="#site_11_15_2" title="goto first UBC callee">2</a>'
    checkLine $page html_$page/proj/c.cpp.gcov.html \
        '<a href="#L11" title="goto first UBC callee in &ldquo;fred&rdquo; bin" class="tlaBgUBC">'
done
checkLine dates html_dates/proj/c.cpp.callees.html \
    '<a href="#site_7_12_1" title="goto first UBC callee in &ldquo;(1,7] days&rdquo; bin" class="tlaBgUBC">'
checkLine dates html_dates/proj/c.cpp.callees.html \
    '<a href="#site_11_15_2" title="goto first UBC callee in &ldquo;fred&rdquo; bin" class="tlaBgUBC">'
checkLine owners html_owners/proj/c.cpp.callees.html \
    '<a href="#site_7_12_1" title="goto first UBC callee in &ldquo;bertie&rdquo; bin" class="tlaBgUBC">'
# ..and the header of the callers page counts the rows of the table below it
#   too, which are not the call sites of this file but the calls into it:  every
#   one of the three calls made to a function of 'c.cpp' was taken, while half
#   of the calls its own functions make were not.  They are binned by the
#   function called, which is the date and author the Age and Owner columns
#   show - 'both' being bertie's and recent, 'dispatch' fred's and old - and each
#   number leads to the first row it counts
# The titles of the callgraph numbers of the header, which say which call sites
#   they count - not the same ones on the callers page as anywhere else
INTO="Callgraph edge sources in this file (number of callee sites):  each call location in the table below, once per alias of the function it calls - or, for a function shown as alias groups, once:  its unique call sites.  See 'unique call site' in genhtml(1)"
FROM_TAIL=" (number of caller sites):  every call site record, including several at one location - which the call site pages count as one unique call site where they call the same function.  See 'unique call site' in genhtml(1)"
for page in dates owners ; do
    checkLine $page html_$page/proj/c.cpp.callers.html \
        '<a href="#caller_both_0" title="goto first GNC callee">3</a>'
    checkLine $page html_$page/proj/c.cpp.callers.html \
        '<a href="#caller_dispatch_0" title="goto first GNC callee in &ldquo;fred&rdquo; bin" class="tlaBgGNC">1</a>'
    checkLine $page html_$page/proj/c.cpp.callers.html \
        '<a href="#caller_both_0" title="goto first GNC callee in &ldquo;bertie&rdquo; bin" class="tlaBgGNC">2</a>'
    # ..and that header says what it is counting, since it is the one page of
    #   the report on which the callgraph numbers are not the calls a file makes
    checkLine $page html_$page/proj/c.cpp.callers.html \
        "<td class=\"headerItem\" title=\"$INTO\">Callgraph:</td>"
    checkLine $page html_$page/proj/c.cpp.callers.html \
        "<span title=\"$INTO\">Callgraph coverage ownership bins</span>"
    checkNoLine $page html_$page/proj/c.cpp.callers.html 'edge destinations'
    # ..and the other pages of the file - its source view, its function detail
    #   page and its callees page - say that theirs are the calls it makes, as
    #   do the directory and the project, of the files they sum
    for p in callees gcov func ; do
        checkLine $page html_$page/proj/c.cpp.$p.html \
            "<td class=\"headerItem\" title=\"Callgraph edge destinations in this file$FROM_TAIL\">Callgraph:</td>"
        checkLine $page html_$page/proj/c.cpp.$p.html \
            "<span title=\"Callgraph edge destinations in this file$FROM_TAIL\">Callgraph coverage ownership bins</span>"
        checkNoLine $page html_$page/proj/c.cpp.$p.html 'edge sources'
    done
    checkLine $page html_$page/proj/index.html \
        "<td class=\"headerItem\" title=\"Callgraph edge destinations in this directory$FROM_TAIL\">Callgraph:</td>"
    checkLine $page html_$page/index.html \
        "<td class=\"headerItem\" title=\"Callgraph edge destinations in this project$FROM_TAIL\">Callgraph:</td>"
    checkNoLine $page html_$page/index.html 'edge sources'
done
checkLine dates html_dates/proj/c.cpp.callers.html \
    '<a href="#caller_both_0" title="goto first GNC callee in &ldquo;(1,7] days&rdquo; bin" class="tlaBgGNC">2</a>'
checkLine dates html_dates/proj/c.cpp.callers.html \
    '<a href="#caller_dispatch_0" title="goto first GNC callee in &ldquo;(7..) days&rdquo; bin" class="tlaBgGNC">1</a>'
checkLine dates html_dates/proj/c.cpp.callers.html \
    "<span title=\"$INTO\">Callgraph coverage date bins:</span>"
checkLine dates html_dates/proj/c.cpp.gcov.html \
    "<span title=\"Callgraph edge destinations in this file$FROM_TAIL\">Callgraph coverage date bins:</span>"

# The tables keyed by date and by owner have no column for a category which is
#   in no bin:  'DUB' and 'DCB' are in the directory's file table, and in none
#   of the bin tables
DELETED='<td class="tableHead" title="Deleted'
checkLine dates html_dates/proj/index.html "$DELETED"
checkLine owners html_owners/proj/index-owner.html "$DELETED"
for page in index-bin_date index-bin_date-sort-c index-bin_date-sort-l ; do
    checkNoLine dates html_dates/proj/$page.html "$DELETED"
done
for page in index-bin_owner index-bin_owner-sort-c index-bin_owner-sort-l ; do
    checkNoLine owners html_owners/proj/$page.html "$DELETED"
done
# ..and a link from the row of one coverage type in the summary table leads to
#   the page sorted by that type - which has the type's columns leftmost:  the
#   bin itself, and the bin details of the file table
for t in c f l ; do
    checkLine dates html_dates/proj/index.html \
        "href=\"index-bin_date-sort-$t.html#B1\""
    checkLine dates html_dates/proj/index.html \
        "href=\"index-date-sort-$t.html\""
done
for t in c l ; do
    checkLine owners html_owners/proj/index.html \
        "href=\"index-bin_owner-sort-$t.html#Nbertie\""
    checkLine owners html_owners/proj/index.html \
        "href=\"index-owner-sort-$t.html\""
done
checkNoLine dates html_dates/proj/index.html 'href="index-bin_date.html#B'
checkNoLine dates html_dates/proj/index.html 'href="index-date.html"'
checkNoLine owners html_owners/proj/index.html 'href="index-bin_owner.html#N'
checkNoLine owners html_owners/proj/index.html 'href="index-owner.html"'
# 'proj' is the only entry of the top level, which is not written sorted - so
#   the way up from a sorted view of 'proj' leads to the top level in name
#   order
for page in index-sort-c index-bin_date-sort-c index-date-sort-l ; do
    base=`echo $page | sed -e 's/-sort-.$//'`
    checkLine dates html_dates/proj/$page.html \
        "href=\"../$base.html\" title=\"Click to go to top-level\""
done

# ----------------------------------------------------------------------
echo "*** 6. a filtered report"
# ----------------------------------------------------------------------
# '--select-script' throws lines away after the totals have been computed, so
#   every metric has to un-count what it drops.  Selecting only the lines up to
#   7 keeps 9 and 11 as context - the region is five lines wide - and drops 13,
#   15 and 16:  'main' and its five call sites, four of which were taken
#   - with 'select.pl', which differential_common.sh writes

runGenhtml select --callgraph --show-proportion -o html_select \
    --baseline-file base.info --diff-file c.udiff curr.info \
    --select-script `pwd`/select.pl,7

checkPattern select select.log '  callgraph\.+: 66\.7% \(6 of 9 callees\)'
# the bins are accumulated per line, so they show the same nine sites
checkLine select select.log \
    '    callgraph: LBC:1 UBC:2 GBC:1 GIC:1 CBC:4 EUB:1 ECB:1'
# ..and the dropped lines are gone from the source view, and so is the function
#   whose definition was on one of them:  'main' is on line 13, so the filter took
#   it out of the function table and out of both call site pages with it
checkNoLine select html_select/proj/c.cpp.gcov.html 'site_16_22'
checkNoLine select html_select/proj/c.cpp.func.html 'func_main'
for view in callers callees ; do
    checkNoLine select html_select/proj/c.cpp.$view.html 'id="func_main"'
done
# ..but the calls it made are facts about the functions it called, which the filter
#   did not touch:  each of the other three still has the row saying 'main' called
#   it, at the site where it did - as text, because the line and the site it would
#   lead to are not on the pages any more.  The same holds in the other file,
#   which cannot know what this one shows:  which part of a file the filter keeps
#   is decided where that file is written, in a pass and possibly a process of
#   its own, so a link to another file is not written at all
checkLine select html_select/proj/c.cpp.callers.html \
    '<td class="coverCallgraph">main</td>'
checkLine select html_select/proj/c.cpp.callers.html \
    '<td class="coverCallgraph">c.cpp:16:22</td>'
for f in c lib ; do
    checkNoLine select html_select/proj/$f.cpp.callers.html 'c.cpp.gcov.html#L16'
    checkNoLine select html_select/proj/$f.cpp.callers.html 'callees.html#site_16'
done
checkLine select html_select/proj/lib.cpp.callers.html \
    '<td class="coverCallgraph">c.cpp:16:12</td>'

# A selection with holes in it, and no context around what it keeps:  the
#   definitions of 'dispatch' and 'main', a line of the body of 'mix' and the
#   last line of 'main'.  Whatever a page leads to has to be on the page it
#   leads to - which the validator checks, page by page
cat >pick.pl <<'EOF'
#!/usr/bin/env perl

# select(lines.., lineDataJson, annotateDataJson, fileName, lineNumber):
#   keep the listed lines of 'c.cpp', and nothing else

use strict;
use warnings;

my @keep = splice(@ARGV, 0, @ARGV - 4);
my ($file, $line) = @ARGV[2, 3];
$line =~ s/^<+//;
print(((grep({ $_ == $line } @keep) && $file =~ /c\.cpp$/) ? 1 : 0), "\n");
EOF
chmod +x pick.pl
runGenhtml pick --validate --callgraph --show-proportion -o html_pick \
    --baseline-file base.info --diff-file c.udiff curr.info \
    --select-script `pwd`/pick.pl,7,9,13,16 --rc num_context_lines=0
# ..which is the deleted lines' business too:  each is shown beside a current
#   line, which is where the filter has to look at it - so the line the header
#   leads to as the first of its category is one the source view shows
checkLine pick html_pick/proj/c.cpp.gcov.html \
    '<a href="#L16" title="goto first GNC line">1</a>'
checkNoLine pick html_pick/proj/c.cpp.gcov.html '<span id="L15"'
# ..and so is that of a call site row on a line it leaves out:  the row is
#   counted on the definition of its function - 11:15 on that of 'dispatch'
checkLine pick html_pick/proj/c.cpp.gcov.html \
    '<a href="#L9" title="goto first UBC callee">1</a>'
# the sites on line 7 are in the body of 'mix', which the filter took out of the
#   tables:  each still says what it calls, and leads nowhere.  Those on line 16
#   belong to 'main', which is in them
checkLine pick html_pick/proj/c.cpp.gcov.html \
    '<a class="callSite" data-calls="4: b">b</a>'
checkLine pick html_pick/proj/c.cpp.gcov.html \
    '<a class="callSite" href="c.cpp.callees.html#site_16_22" data-calls="1: mix">'
# ..and a site on a line which is not shown is named without a link, and so is
#   a callee the filter took out ('both') or which is defined in another file
#   ('Circle::area').  A callee which is listed is linked to
checkLine pick html_pick/proj/c.cpp.callees.html \
    '<td class="coverCallgraphHi" rowspan="2" id="site_11_15">11:15</td>'
checkLine pick html_pick/proj/c.cpp.callees.html \
    '<td class="coverCallgraph">both</td>'
checkLine pick html_pick/proj/c.cpp.callees.html \
    '<td class="coverCallgraph">Circle::area</td>'
checkLine pick html_pick/proj/c.cpp.callees.html \
    'id="site_16_30"><a href="c.cpp.gcov.html#L16"'
checkLine pick html_pick/proj/c.cpp.callees.html \
    '<a href="../proj/c.cpp.callers.html#func_dispatch"'
checkLine pick html_pick/proj/c.cpp.callers.html \
    '<a href="../proj/c.cpp.callees.html#site_16_30_1"'
# ..and the name of a function leads a couple of lines above its definition,
#   or to the first line from there which is shown:  'dispatch' can go to line 7,
#   'main' only to the line its definition is shown beside
for page in func callers callees ; do
    checkLine pick html_pick/proj/c.cpp.$page.html \
        '<a href="c.cpp.gcov.html#L7">dispatch</a>'
    checkLine pick html_pick/proj/c.cpp.$page.html \
        '<a href="c.cpp.gcov.html#L12">main</a>'
done

# ----------------------------------------------------------------------
echo "*** 7. the source survives the round trip"
# ----------------------------------------------------------------------
# 'html2lcov' recovers the source of a report by stripping the tags out of each
#   line of the source view.  Decorating a call site splices tags into that text,
#   which is harmless - but splicing any *text* would not be, and neither would a
#   bare '>' inside an attribute value, which would end the tag early and take
#   the rest of the line with it.  So the guard on the source view is that the
#   report still recovers the source it was built from, byte for byte.
runGenhtml save --callgraph --show-proportion -o html_save --save curr.info

$COVER $HTML2LCOV_TOOL html_save --callgraph --source-directory proj -o rt \
    --ignore empty,unused 2>&1 | tee rt.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail roundtrip "html2lcov failed:" `grep -E 'ERROR' rt.log`
fi
if [ -s rt.udiff ] ; then
    fail roundtrip "the recovered source differs from the source it was built from"
    cat rt.udiff
fi
checkLine roundtrip rt.rpt '0 changed, 0 added, 0 removed, 2 unchanged'
# ..and the call records came back with it.  This is an exact comparison, which is
#   why 'lib.cpp' carries an 'FNCF:0'/'FNCH:0' pair in the fixture above:  that is
#   what the writer emits for a file which has functions but no call sites, so a
#   recovered tracefile has it whether the input did or not
if [ -f rt.info ] &&
   ! diff -u <(fncRecords curr.info) <(fncRecords rt.info) ; then
    fail roundtrip "the recovered call records do not match"
fi

# ----------------------------------------------------------------------
echo "*** 8. a caller which is in no baseline"
# ----------------------------------------------------------------------
# A baseline which predates 'c.cpp' entirely - 'lib.cpp' is in it and 'c.cpp' is
#   not, which is what a report of a newly added file looks like.  Its sites are
#   then 'included code' on the lines the diff leaves alone and 'new code' on the
#   two it inserts.
# The assertion is that the two categorizations agree.  A site is categorized
#   twice - once by the file it is in, when that file's page is built, and once
#   for every file in the parent, because the 'callers of this function' table
#   displays the category of a site in some *other* file which may be built in
#   another process.  A baseline with no entry for the caller's file is exactly
#   where the two lookups can differ (an absent entry is an empty FunctionMap to
#   one of them and no map at all to the other, which are different answers), and
#   '--parallel' is what makes it visible:  a child sees only what the parent
#   computed, so the callee-side table cannot be repaired by the caller's own pass
{
    echo 'TN:differential'
    awk '/^SF:proj\/lib.cpp$/, /^end_of_record$/' base.info
} > lib_only.info

for mode in serial parallel ; do
    if [ $mode == parallel ] ; then
        threads='--parallel 2'
    else
        threads='--parallel 1'
    fi
    # ..after whatever the harness passed in $LCOV_OPTS, so this wins
    runGenhtml $mode --callgraph --show-proportion -o html_$mode $threads \
        --baseline-file lib_only.info --diff-file c.udiff curr.info
    # the 14 rows of the callees page:  3:24 is one 'GIC' row, as in scenario 1
    checkLine $mode $mode.log '    callgraph: UNC:1 UIC:3 GIC:6 GNC:4'
    # the callee-side view of 14 of the same 15 sites - the fifteenth is the call
    #   to 'ext', which has no callee in this report to be listed under.  Every
    #   row here is a site of 'c.cpp', so every category on this page came from
    #   the parent's pass
    checkTables $mode html_$mode/proj/lib.cpp.callers.html <<'EOF'
Circle::area*2|caller_Circle::area_0|100.0 % (2 / 2)^2|dispatch|c.cpp:11:15|GIC>#caller_a_1^2|2>#caller_a_1
Circle::area|caller_Circle::area_1|dispatch|c.cpp:11:27|1>#caller_a_1
Square::area*1|caller_Square::area_0|0.0 % (0 / 1)|dispatch|c.cpp:11:15|UIC>#caller_a_5^2|0>#caller_a_5
a*4|caller_a_0|75.0 % (3 / 4)^4|mix|c.cpp:7:12|0>#caller_a_5
a|caller_a_1|both|c.cpp:3:24|GIC>#caller_a_7^4|2>#caller_a_7
a|caller_a_2|mix|c.cpp:7:36|2>#caller_a_7
a|caller_a_3|both|c.cpp:3:12|3>#caller_a_7
a|caller_a_4|a{group_a}^4|50.0 % (2 / 4)^4|both|c.cpp:3:12|3>#caller_a_7
a|caller_a_5|both|c.cpp:3:24|UIC>#caller_c_0^2|0>#caller_c_0
a|caller_a_6|mix|c.cpp:7:12|0>#caller_c_0
a|caller_a_7|mix|c.cpp:7:36|GIC>#top^3|2>#caller_c_1
a|caller_a_8|aa{group_aa}|100.0 % (1 / 1)|both|c.cpp:3:24|2>#caller_c_1
b*1|caller_b_0|100.0 % (1 / 1)|mix|c.cpp:7:18|4>#caller_c_1
c*3|caller_c_0|33.3 % (1 / 3)^3|mix|c.cpp:7:24|UIC>#top|0>#caller_c_2
c|caller_c_1|main|c.cpp:16:12|GNC>#top|1>#top
c|caller_c_2|main|c.cpp:16:16|UNC>#top|0>#top
EOF
done

# ----------------------------------------------------------------------
echo "*** 9. --new-file-as-baseline remaps a call site category"
# ----------------------------------------------------------------------
# The same input, with the option which says to treat a file the baseline does
#   not have as if it had been there all along:  'GIC' becomes 'CBC' and 'UIC'
#   becomes 'UBC', so that turning a metric on does not fail a coverage ratchet
#   with work nobody did.  Call sites are rewritten with everything else, through
#   the site mutator - a site hands back a copy of its differential data in the XS
#   backend, so assigning to a field of that copy would change nothing.
# The rewrite needs the file's age, so it needs an annotation:  see 'ann.pm'
#   above, which dates everything from line 9 on to 2020.
# 'GNC' and 'UNC' are not in the remap table and are left alone, which is the
#   point of the option:  the code the diff really did add is still new code
runGenhtml nfb --callgraph --show-proportion -o html_nfb \
    --baseline-file lib_only.info --diff-file c.udiff --new-file-as-baseline \
    --annotate-script `pwd`/ann.pm curr.info
checkLine nfb nfb.log '    callgraph: UNC:1 UBC:3 GNC:4 CBC:6'
# ..and the same sites on the caller's own pages, where neither of the
#   'included' labels is left in either the function table or the source view
for page in html_nfb/proj/c.cpp.func.html html_nfb/proj/c.cpp.gcov.html ; do
    for cls in tlaUIC tlaGIC ; do
        checkNoLine nfb $page "$cls"
    done
done
# ..and this is the run which has an annotation, so it is the one which shows the
#   two columns the annotation buys:  how long ago the function was last changed
#   and by whom, which are the questions the source view asks of a line asked of
#   the function whose definition the row is about.  'ann.pm' dates everything
#   from line 9 on to 2020 and everything above it to three days ago, so 'both'
#   (line 3) and 'mix' (line 7) are bertie's recent work and 'dispatch' (11) and
#   'main' (15) are fred's old work.
# The age is counted in days, exactly as the source view counts it, so neither of
#   the two is written down:  three days back is three days whenever the suite
#   runs, but a fixed date gets one day older every day, so the old one is
#   computed the way genhtml computes it
# A cell is a run of contiguous functions rather than one function:  those which
#   share the author - or the date bin - and the colour are one cell, spanning
#   all of their rows.  The colour is the category of the calls of the function
#   which were not taken, the first of them in category order where there are
#   several, and none where every call was taken.  Each cell leads past its own
#   run to the next run of the same author, or bin, in the same colour, exactly
#   as the category cells do.  On this page no two neighbours share both:
#   'dispatch' and 'main' are both fred's, but 'dispatch' missed a UBC call and
#   'main' a UNC one, so they are two cells;  'both' missed nothing and 'mix'
#   missed a UBC call, so 'both' leads to no other bertie run but the top
RECENT_AGE=3
OLD_AGE=`perl -MDateTime -e 'print(
    DateTime->new(year => 2020, month => 1, day => 1)
        ->delta_days(DateTime->now())->in_units("days"));'`
checkTables nfb html_nfb/proj/c.cpp.callees.html <<EOF
both*2|site_3_12_1|$RECENT_AGE>#top^2|bertie.wooster@jeeves.co.uk>#top^2|100.0 % (1 / 1)^2|100.0 % (2 / 2)^2|3:12{site_3_12}|a|CBC>#site_11_27_1^3|3>#site_11_27_1
both|site_3_24_1|3:24{site_3_24}|a, aa|2>#site_11_27_1
dispatch*4|site_11_15_1|$OLD_AGE>#top^4|uncle.fred@ickenham.uk>#top^4|100.0 % (1 / 1)^4|66.7 % (2 / 3)^4|11:15{site_11_15}^2|Circle::area|2>#site_11_27_1
dispatch|site_11_15_2|Square::area|UBC>#site_7_12_1|0>#site_16_16_1
dispatch|site_11_27_1|11:27{site_11_27}|Circle::area|CBC>#site_7_18_1|1>#site_16_22_1
dispatch|-||<external callee>||
main*5|site_15_13_1|$OLD_AGE>#top^5|uncle.fred@ickenham.uk>#top^5|^5|80.0 % (4 / 5)^5|15:13{site_15_13}|both|GNC>#site_16_22_1^2|1>#site_16_22_1
main|site_16_12_1|16:12{site_16_12}|c|1>#site_16_22_1
main|site_16_16_1|16:16{site_16_16}|c|UNC>#top|0>#site_7_12_1
main|site_16_22_1|16:22{site_16_22}|mix|GNC>#top^2|1>#site_7_18_1
main|site_16_30_1|16:30{site_16_30}|dispatch|1>#site_7_18_1
mix*4|site_7_12_1|$RECENT_AGE>#top^4|bertie.wooster@jeeves.co.uk>#top^4|100.0 % (1 / 1)^4|50.0 % (2 / 4)^4|7:12{site_7_12}|a|UBC>#site_7_24_1|0>#site_7_24_1
mix|site_7_18_1|7:18{site_7_18}|b|CBC>#site_7_36_1|4>#site_7_36_1
mix|site_7_24_1|7:24{site_7_24}|c|UBC>#top|0>#top
mix|site_7_36_1|7:36{site_7_36}|a|CBC>#top|2>#top
EOF
# ..and the two are the leftmost columns of the page and are headed the way the
#   source view heads them, 'Age' being a count of days and not a date
checkColumns nfb html_nfb/proj/c.cpp.callees.html <<'EOF'
Age
Owner
Caller
Function Name
Rate
Call site
Callee
TLA
Count
EOF
# ..and the two cells are coloured the way the source view colours the same two
#   columns:  only where this page has something of that function left
#   unexercised.  'dispatch' misses a call and is coloured, 'both' misses none
#   and is not - the colour is there to be scanned for, and every row carrying
#   it would say nothing.  The tooltip names the colour being followed, or says
#   'group' where there is none
checkLine nfb html_nfb/proj/c.cpp.callees.html \
    '<a class="tlaBgUBC" href="#top" title="next UBC by fred">uncle.fred@ickenham.uk</a>'
checkLine nfb html_nfb/proj/c.cpp.callees.html \
    '<a class="tlaBgUNC" href="#top" title="next UNC by fred">uncle.fred@ickenham.uk</a>'
checkLine nfb html_nfb/proj/c.cpp.callees.html \
    "<a href=\"#top\" title=\"next group by &ldquo;[..7] days&rdquo; bin\">$RECENT_AGE</a>"
# ..and the date bin is named in the tooltip of the date cell and the author in
#   the tooltip of the author cell, which is the only place the bin and the short
#   login appear on a page whose cells carry the long spelling of both.  This run
#   named no '--date-bins', so the bin is one of the default ones
checkLine nfb html_nfb/proj/c.cpp.callees.html 'title="next group by bertie">bertie.wooster@jeeves.co.uk'
# ..and the cell itself, as opposed to its link, says what it stands for:  the
#   date the age is counted from, the author's full name and the category
RECENT_DATE=`perl -MPOSIX -e 'print(strftime("%Y-%m-%d", gmtime(time() - 3 * 24 * 60 * 60)))'`
checkLine nfb html_nfb/proj/c.cpp.callees.html \
    "<td class=\"calleeAnnot\" rowspan=\"2\" title=\"$RECENT_DATE\"><a href=\"#top\""
checkLine nfb html_nfb/proj/c.cpp.callees.html \
    '<td class="calleeAnnotAlt" rowspan="4" title="2020-01-01"><a class="tlaBgUBC"'
checkLine nfb html_nfb/proj/c.cpp.callees.html \
    '<td class="calleeAnnot" rowspan="2" title="bertie.wooster@jeeves.co.uk"><a href="#top"'
checkLine nfb html_nfb/proj/c.cpp.callees.html \
    '<td class="tlaUBC" title="UBC"><a class="tlaBgUBC" href="#site_7_12_1" title="Next UBC group">UBC</a></td>'
# The callees of 'lib.cpp' are where runs do merge:  every function there is
#   bertie's, 'Square::area' and 'a' both missed a UIC call and nothing ranked
#   before it, so the two are one cell ten rows tall, and the cell of
#   'Circle::area' - which missed nothing - skips it to lead to 'b', which
#   missed nothing either.  'c' missed a UNC call as well as a UIC one, and UNC
#   comes first, so 'c' is a colour of its own.
# The category column merges the same way, row by row:  the two GIC calls of
#   'Circle::area' are one cell, and so are the last two calls of 'a' and the call
#   of 'b' below them - a run of rows is a run whichever function they belong to -
#   while a caption ends a run, being in the way of the span
checkTables nfbcallers html_nfb/proj/lib.cpp.callers.html <<EOF
Circle::area*2|caller_Circle::area_0|$RECENT_AGE>#func_b^2|bertie.wooster@jeeves.co.uk>#func_b^2|100.0 % (2 / 2)^2|dispatch|c.cpp:11:15|GIC>#caller_a_1^2|2>#caller_a_1
Circle::area|caller_Circle::area_1|dispatch|c.cpp:11:27|1>#caller_a_1
Square::area*1|caller_Square::area_0|$RECENT_AGE>#top^10|bertie.wooster@jeeves.co.uk>#top^10|0.0 % (0 / 1)|dispatch|c.cpp:11:15|UIC>#caller_a_5^2|0>#caller_a_5
a*4|caller_a_0|75.0 % (3 / 4)^4|mix|c.cpp:7:12|0>#caller_a_5
a|caller_a_1|both|c.cpp:3:24|GIC>#caller_a_7^4|2>#caller_a_7
a|caller_a_2|mix|c.cpp:7:36|2>#caller_a_7
a|caller_a_3|both|c.cpp:3:12|$RECENT_AGE>#caller_a_7
a|caller_a_4|a{group_a}^4|50.0 % (2 / 4)^4|both|c.cpp:3:12|$RECENT_AGE>#caller_a_7
a|caller_a_5|both|c.cpp:3:24|UIC>#caller_c_0^2|0>#caller_c_0
a|caller_a_6|mix|c.cpp:7:12|0>#caller_c_0
a|caller_a_7|mix|c.cpp:7:36|GIC>#top^3|2>#caller_c_1
a|caller_a_8|aa{group_aa}|100.0 % (1 / 1)|both|c.cpp:3:24|2>#caller_c_1
b*1|caller_b_0|$RECENT_AGE>#top|bertie.wooster@jeeves.co.uk>#top|100.0 % (1 / 1)|mix|c.cpp:7:18|4>#caller_c_1
c*3|caller_c_0|$RECENT_AGE>#top^3|bertie.wooster@jeeves.co.uk>#top^3|33.3 % (1 / 3)^3|mix|c.cpp:7:24|UIC>#top|0>#caller_c_2
c|caller_c_1|main|c.cpp:16:12|GNC>#top|1>#top
c|caller_c_2|main|c.cpp:16:16|UNC>#top|0>#top
EOF
checkLine nfbcallers html_nfb/proj/lib.cpp.callers.html \
    '<a class="tlaBgUIC" href="#top" title="next UIC by bertie">bertie.wooster@jeeves.co.uk</a>'
# ..and the shading of the two columns alternates by cell, as the name column
#   does by function:  the merged cell is one cell, so the one below it is
#   shaded the other way even though it is two functions further down
cat > nfbshade.expect <<'EOF'
calleeAnnot 2
calleeAnnotAlt 10
calleeAnnot 1
calleeAnnotAlt 3
EOF
perl -ne 'print("$1 ", $2 || 1, "\n")
              if /<td class="(calleeAnnot(?:Alt)?)"(?: rowspan="(\d+)")?(?: title="[^"]*")?>.*title="next [^"]* by bertie"/' \
    html_nfb/proj/lib.cpp.callers.html > nfbshade.actual
if ! diff -u nfbshade.expect nfbshade.actual ; then
    fail nfbshade "unexpected shading of the owner column of lib.cpp.callers.html"
fi
# ..and on the callers page of 'c.cpp' 'dispatch' and 'main' merge:  both are
#   fred's, and neither shows a call which was not taken
checkTables nfbcallers html_nfb/proj/c.cpp.callers.html <<EOF
both*1|caller_both_0|$RECENT_AGE>#func_mix|bertie.wooster@jeeves.co.uk>#func_mix|100.0 % (2 / 2)|100.0 % (1 / 1)|main|c.cpp:15:13|GNC>#top^2|1>#top
dispatch*1|caller_dispatch_0|$OLD_AGE>#top^2|uncle.fred@ickenham.uk>#top^2|66.7 % (2 / 3)|100.0 % (1 / 1)|main|c.cpp:16:30|1>#top
main*1{external callers only}|-|80.0 % (4 / 5)|-|<deduced external callers>|||(1)
mix*1|caller_mix_0|$RECENT_AGE>#top|bertie.wooster@jeeves.co.uk>#top|50.0 % (2 / 4)|100.0 % (1 / 1)|main|c.cpp:16:22|GNC>#top|1>#top
EOF
# 'lib.cpp' is deliberately not checked here.  The rewrite is a per-file decision
#   which needs that file's annotation, so it happens where the file is
#   processed - and the callee-side table shows what the parent computed, which
#   is the un-rewritten category.  See the comment on the callee arm of
#   'FileCoverageInfo::recategorizeTlaAsBaseline'
# ..and that is so in one process too, whichever file is processed first:  the
#   rewrite of 'c.cpp' is written through to the sites the callee-side table of
#   'lib.cpp' reads, so it has to be undone when the pages of 'c.cpp' are done.
#   The file order is the hash order, so fixed seeds give both orders
declare -A nfbOrder
for ((seed = 1 ; seed <= 20 && ${#nfbOrder[@]} < 2 ; ++seed)) ; do
    PERL_HASH_SEED=$seed PERL_PERTURB_KEYS=0 \
        runGenhtml nfborder --callgraph --show-proportion -o html_nfborder \
        --baseline-file lib_only.info --diff-file c.udiff --new-file-as-baseline \
        --annotate-script `pwd`/ann.pm curr.info --parallel 1 || continue
    order=`grep -o 'Processing file proj/[a-z.]*' nfborder.log | sed -e 's|.*/||' |
        tr '\n' ' '`
    nfbOrder[$order]=1
    for cls in tlaUBC tlaCBC ; do
        checkNoLine nfborder html_nfborder/proj/lib.cpp.callers.html "$cls"
    done
    checkLine nfborder html_nfborder/proj/lib.cpp.callers.html 'class="tlaUIC"'
    checkLine nfborder html_nfborder/proj/c.cpp.callees.html 'class="tlaUBC"'
done
if [ ${#nfbOrder[@]} != 2 ] ; then
    fail nfborder "expected both file orders, saw: ${!nfbOrder[*]}"
fi

# ----------------------------------------------------------------------
echo "*** 10. the unknown count '-' in a differential report"
# ----------------------------------------------------------------------
# A second fixture, because the interesting thing about '-' is what it does to a
#   *comparison* and every combination of it needs a site of its own.  'format.sh'
#   section 7 covers the record, the totals and the two renderings in a
#   single-file report; what is left is the categorizer, which is the one place
#   where the count is arithmetic rather than a label.
#
# The trap is that '-' is a count and not a flag - 'CallSite::DASH', so that a
#   site which has one can still be merged and written - and it is a *non-empty
#   string*, which makes it true in Perl.  Every comparison here would answer
#   "taken" for a call nobody measured if it read the count directly, so they all
#   go through 'lcovutil::site_count_value' (the number to compare, where the
#   unknown is 0) and 'lcovutil::site_count_hit' (whether to count it as hit,
#   where the unknown never is).  There is no thirteenth category for "unknown":
#   of the two that exist the only honest one is the not-taken one, and the
#   marker is kept for display, which is where the difference can be told.
#
# The line the calls are on carries a raw '<' and a raw '&' as well.  The source
#   view splices tags into that text and 'html2lcov' recovers the source by
#   stripping them again, so an unescaped '<' would truncate a tag and take the
#   rest of the line with it - and the callee's name is spliced into a title
#   attribute, where 't<int>' would do the same.  Scenario 11 is that guard.
# The fixture itself is the second one in differential_common.sh.

runGenhtml dash --callgraph --show-proportion -o html_dash \
    --baseline-file dbase.info --diff-file d.udiff dcurr.info

# 13 sites:  the 9 current records and the 4 the baseline has on lines the diff
#   deleted.  Every category above, and no thirteenth one
checkLine dash dash.log \
    '    callgraph: UNC:1 LBC:1 UBC:2 GBC:2 GNC:2 CBC:1 DUB:1 DCB:3'
# ..and the totals, which are the current records only.  4 of the 9 are unknown,
#   so they are in 'found' and not in 'hit':  a call which may never have been
#   made cannot be reported as made
checkLine dash dash.log '  lines=10 hit=10 functions=7 hit=7 callgraph=9 hit=5'
checkPattern dash dash.log '  callgraph\.+: 55\.6% \(5 of 9 callees\)'

# The calls each function makes.  The count cell of an unknown site says '-'
#   rather than 0, in the differential view as in the plain one, and the category
#   beside it is the not-taken one - which is the pair of decisions this scenario
#   exists to pin:  the comparison reads '-' as 0 and the display does not.
# The proportion says the same thing a third way:  an unknown site is found and
#   not hit, as it is in the totals above, so 'cmp' - which makes three calls, two
#   of them unknown - is 1 of 3.  A proportion which left the two out would call
#   'cmp' fully exercised beside two rows categorized as not taken.
# The cell beside the name is the other direction, as a proportion too:  'main'
#   has no counted caller at all - its only one is outside the report - so its
#   cell is empty
# Only three of the seven functions call anything, and they are the only three
#   this page lists:  a function with nothing to say in this direction is not a
#   row with an empty half, it is absent
checkTables dash html_dash/dash/d.cpp.callees.html <<'EOF'
cmp*3|site_7_12_1|100.0 % (1 / 1)^3|33.3 % (1 / 3)^3|7:12{site_7_12}|p|UBC>#site_11_18_1|->#site_11_18_1
cmp|site_7_23_1|7:23{site_7_23}|q|LBC>#top|->#site_11_18_1
cmp|site_7_34_1|7:34{site_7_34}|t<int>|GBC>#top^2|1>#site_11_24_1
keep*3|site_11_12_1|100.0 % (1 / 1)^3|66.7 % (2 / 3)^3|11:12{site_11_12}|p|2>#site_11_24_1
keep|site_11_18_1|11:18{site_11_18}|q|UBC>#top|->#site_15_31_1
keep|site_11_24_1|11:24{site_11_24}|r|CBC>#top|4>#top
main*3|site_15_12_1|^3|66.7 % (2 / 3)^3|15:12{site_15_12}|keep|GNC>#top^2|1>#top
main|site_15_22_1|15:22{site_15_22}|cmp|1>#top
main|site_15_31_1|15:31{site_15_31}|r|UNC>#top|->#top
EOF

# ..and who calls each of them, which all seven have an answer to.
# An unknown count can leave it undecided who made the rest of the calls, which
#   is what the note beside 'p' and 'q' says:  each was entered more often than
#   its one known site accounts for, and the site which might account for the
#   difference is the one whose count is a '-'.
# 'r' has a '-' site too and no note, because it is not undecided:  its known site
#   accounts for all four of its entries on its own, so what the '-' site did or
#   did not add changes no answer.  't<int>' is the same case without the '-'
checkTables dashcaller html_dash/dash/d.cpp.callers.html <<'EOF'
cmp*1|caller_cmp_0|33.3 % (1 / 3)|100.0 % (1 / 1)|main|d.cpp:15:22|GNC>#top^2|1>#caller_p_1
keep*1|caller_keep_0|66.7 % (2 / 3)|100.0 % (1 / 1)|main|d.cpp:15:12|1>#caller_p_1
main*1{external callers only}|-|66.7 % (2 / 3)|-|<deduced external callers>|||(1)
p*2{callers may be outside the callgraph boundary}|caller_p_0|^2|50.0 % (1 / 2)^2|cmp|d.cpp:7:12|UBC>#caller_q_1|->#caller_q_0
p|caller_p_1|keep|d.cpp:11:12|GBC>#caller_t_int__0|2>#caller_r_0
q*2{callers may be outside the callgraph boundary}|caller_q_0|^2|0.0 % (0 / 2)^2|cmp|d.cpp:7:23|LBC>#top|->#caller_r_1
q|caller_q_1|keep|d.cpp:11:18|UBC>#top|->#caller_r_1
r*2|caller_r_0|^2|50.0 % (1 / 2)^2|keep|d.cpp:11:24|CBC>#top|4>#caller_t_int__0
r|caller_r_1|main|d.cpp:15:31|UNC>#top|->#top
t&lt;int&gt;*1|caller_t_int__0||100.0 % (1 / 1)|cmp|d.cpp:7:34|GBC>#top|1>#top
EOF
# The name cell of the last function names it escaped and the rows which call it
#   name it unescaped, and both are right:  'dump.pl' unescapes the cells and
#   leaves the name cell as the page writes it, so what is shown here is that the
#   page escapes the name in both places.  An escaped cell is what scenario 11 is
#   about.  Its anchor is escaped a third way, since the fragment a link carries
#   can hold neither the '<' nor the '>' - 't_int_' below is that name.
# ..and the four functions which call nothing have a row on this page and none on
#   the other one, which is the drop rule the other way round.  They are named on
#   the other page all the same, as the callees of the three functions which do
#   call something - so what is absent there is the row, which is the anchor
for func in p q r t_int_ ; do
    checkLine dashcaller html_dash/dash/d.cpp.callers.html "id=\"func_$func\""
    checkNoLine dashcaller html_dash/dash/d.cpp.callees.html "id=\"func_$func\""
    checkLine dashcaller html_dash/dash/d.cpp.callees.html \
        "d.cpp.callers.html#func_$func\""
done

# ..and the function table says the same thing in two columns of its own:  a
#   reader who is looking at a function goes to its callers or to its callees from
#   where the function already is, and the column of a direction the function has
#   nothing to say in is empty rather than a link which lands on a page that does
#   not list it
FUNCPAGE=html_dash/dash/d.cpp.func.html
checkPattern dashfunc $FUNCPAGE '<td class="tableHead">Callers <span'
checkPattern dashfunc $FUNCPAGE '<td class="tableHead">Callgraph <span'
# ..the exact proportion each of those cells reports is what scenario 2 checks;
#   here it is only the link which matters, so the proportion is left open
for func in cmp keep p q r t_int_ ; do
    checkPattern dashfunc $FUNCPAGE "<td class=coverPer[A-Za-z]+><a href=\"d.cpp.callers.html#func_$func\" title=\"Click to go to the callers of this function\">[0-9.]+&nbsp;% \([0-9]+ / [0-9]+\)</a></td>"
done
for func in cmp keep main ; do
    checkPattern dashfunc $FUNCPAGE "<td class=coverPer[A-Za-z]+><a href=\"d.cpp.callees.html#func_$func\" title=\"Click to go to the call sites of this function\">[0-9.]+&nbsp;% \([0-9]+ / [0-9]+\)</a></td>"
done
# ..and the cell of a direction the function has no proportion in is empty and
#   leads nowhere:  it keeps the plain function-table background, whether the
#   function has nothing in that direction at all - 'p' and the three below call
#   nothing - or has rows there and not one count between them, which is 'main'
#   with its single external caller.  'q', whose two callers are both unknown, is
#   not that case:  they are found and not hit, and it reads 0 of 2
checkLine dashfunc $FUNCPAGE '<td class="coverFn"></td>'
checkNoLine dashfunc $FUNCPAGE 'd.cpp.callers.html#func_main"'
checkLine dashfunc $FUNCPAGE \
    '<td class=coverPerLo><a href="d.cpp.callers.html#func_q" title="Click to go to the callers of this function">0.0&nbsp;% (0 / 2)</a></td>'
for func in p q r t_int_ ; do
    checkNoLine dashfunc $FUNCPAGE "d.cpp.callees.html#func_$func\""
done

# The source view marks an unknown site as neither taken nor missed:  a dashed
#   underline and no colour, because "not measured" is not "never called"
checkLine dash html_dash/dash/d.cpp.gcov.html \
    '<a class="callSiteUnknown" href="d.cpp.callees.html#site_15_31" data-calls="-: r">r</a>'
# ..and a site which really was measured and never taken still reads as missed
checkNoLine dash html_dash/dash/d.cpp.gcov.html 'class="callSiteLo"'
# ..while the count cell of the site's row counts it as not taken, which is how
#   it is categorized:  no test is known to have made the call.  It is coloured
#   by that category and is on the tour of the calls which were not taken - the
#   '-' is still what it shows, and the tooltip still says what that means
checkLine dash html_dash/dash/d.cpp.callees.html \
    '<td class="tlaUNC"><a href="#top" title="the compiler recorded this call and the coverage data carries no count for it - click for the next missed call">-</a></td>'
# ..and so is the location cell of a site whose only count is a '-'
checkLine dash html_dash/dash/d.cpp.callees.html \
    '<td class="coverCallgraphLo" id="site_7_23">'
checkNoLine dash html_dash/dash/d.cpp.callees.html 'coverCallgraphUnknown'
# ..and the same on the callers page.  Where it is undecided whether anything
#   outside the report made the rest of the calls, there is no caller row for
#   it:  nothing outside was seen and nothing can be deduced, and the note
#   beside the name is what says so
checkLine dashcaller html_dash/dash/d.cpp.callers.html \
    '<td class="tlaUNC"><a href="#top" title="the compiler recorded this call and the coverage data carries no count for it - click for the next missed call">-</a></td>'
checkNoLine dashcaller html_dash/dash/d.cpp.callers.html 'coverCallgraphUnknown'

# '--select-script' throws lines away after the totals are computed, so every
#   metric un-counts what it drops - and an unknown site has to be un-counted
#   from 'found' without being un-counted from 'hit', which it was never in.
#   Keeping only the lines up to 7 keeps 9 and 11 as context and drops 13 and 15,
#   which is 'main' and its three sites:  two taken and one unknown
runGenhtml dselect --callgraph --show-proportion -o html_dselect \
    --baseline-file dbase.info --diff-file d.udiff dcurr.info \
    --select-script `pwd`/select.pl,7
checkPattern dselect dselect.log '  callgraph\.+: 50\.0% \(3 of 6 callees\)'
checkNoLine dselect html_dselect/dash/d.cpp.gcov.html 'site_15_31'

# ----------------------------------------------------------------------
echo "*** 11. a raw '<' and '&' on a call-bearing line"
# ----------------------------------------------------------------------
# Line 7 of 'd.cpp' is 'return p() < n && q() > n && t(n);' - every character
#   HTML needs escaped, on a line with three call sites on it - and the callee at
#   7:34 is 't<int>', whose name is spliced into a title attribute.  A raw '<'
#   there does not merely shift a column the way '>' does:  it opens a tag, and
#   everything to the end of the line disappears into it.
# The guard is the same one scenario 7 uses:  the report still recovers the
#   source it was built from, byte for byte, and the columns still land on the
#   identifiers.  A single grep, because the point is that the escaped text and
#   the spliced anchors are interleaved correctly and not just present
checkLine escape html_dash/dash/d.cpp.gcov.html \
    'data-calls="-: p">p</a>() &lt; n &amp;&amp; <a class="callSiteUnknown" href="d.cpp.callees.html#site_7_23" data-calls="-: q">q</a>() &gt; n &amp;&amp; <a class="callSite" href="d.cpp.callees.html#site_7_34" data-calls="1: t&lt;int&gt;">t</a>(n);'

runGenhtml dsave --callgraph --show-proportion -o html_dsave --save dcurr.info

$COVER $HTML2LCOV_TOOL html_dsave --callgraph --source-directory dash -o drt \
    --ignore empty,unused 2>&1 | tee drt.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail escape "html2lcov failed:" `grep -E 'ERROR' drt.log`
fi
if [ -s drt.udiff ] ; then
    fail escape "the recovered source differs from the source it was built from"
    cat drt.udiff
fi
checkLine escape drt.rpt '0 changed, 0 added, 0 removed, 1 unchanged'
if [ -f drt.info ] &&
   ! diff -u <(fncRecords dcurr.info) <(fncRecords drt.info) ; then
    fail escape "the recovered call records do not match"
fi

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'differential' $LOCAL_COVERAGE 0
fi

exit $STATUS
