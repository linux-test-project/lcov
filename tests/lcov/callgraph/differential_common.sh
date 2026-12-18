# Sourced by each part of the differential test (differential.sh,
#   differential2.sh), with WORKDIR set to that part's own working directory:
#   the helpers, and the hand-written fixtures and callbacks more than one part
#   reads.  See differential.sh for what the test is about.

# This directory is shared with 'aliases.sh', which removes '*.info' and '*.log'
# as it starts, so run in a private subdirectory - as 'format.sh' does.
SRCDIR=`pwd`
if [ "x$COVER" != "x" ] ; then
    # a bare '--coverage' leaves COVER_DB relative to the invocation directory
    case "$COVER_DB" in
        /*) ;;
        *)  COVER_DB="$SRCDIR/$COVER_DB"
            export PYCOV_DB="${COVER_DB}_py"
            PERL_COVER_ARGS="$(perl_cover_args ${COVER_DB}) "
            COVER="perl $PERL_COVER_ARGS"
            ;;
    esac
fi

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf $WORKDIR
    exit 0
fi

rm -rf $WORKDIR
mkdir $WORKDIR
cd $WORKDIR || exit 1
mkdir proj

LCOV_OPTS="$PARALLEL $PROFILE"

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

NO_W3CDTF='package DateTime::Format::W3CDTF is not available'

runGenhtml()
{
    # runGenhtml label args...
    #   genhtml has to succeed and say nothing about anything
    local label=$1
    shift
    $COVER $GENHTML_TOOL $LCOV_OPTS "$@" 2>&1 | tee $label.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail $label "genhtml failed:" `grep -E 'ERROR|WARNING' $label.log`
        return 1
    fi
    #   ..except that a perl without DateTime::Format::W3CDTF says so, and
    #   parses the annotation dates itself - which is not what this checks
    if grep -v -F "$NO_W3CDTF" $label.log | grep -q -E '(ERROR|WARNING)' ; then
        fail $label "unexpected message:" \
            `grep -v -F "$NO_W3CDTF" $label.log | grep -E 'ERROR|WARNING'`
        return 1
    fi
    return 0
}

checkLine()
{
    # checkLine label file text
    #   'file' has to contain 'text' somewhere
    local label=$1
    local file=$2
    local text=$3
    if [ ! -f $file ] ; then
        fail $label "$file was not written"
        return
    fi
    if ! grep -q -F -e "$text" $file ; then
        fail $label "'$text' is not in $file"
    fi
}

checkPattern()
{
    # checkPattern label file pattern
    #   'file' has to contain a line matching the extended regexp 'pattern'.
    #   Use this rather than checkLine for a summary line:  the cover type label
    #   there is padded out to the width of the widest one, so write that run of
    #   '.' as '\.+' and a change of label does not reach into every test
    local label=$1
    local file=$2
    local pattern=$3
    if [ ! -f $file ] ; then
        fail $label "$file was not written"
        return
    fi
    if ! grep -q -E -e "$pattern" $file ; then
        fail $label "'$pattern' does not match any line of $file"
    fi
}

checkNoLine()
{
    # checkNoLine label file text
    local label=$1
    local file=$2
    local text=$3
    if [ -f $file ] && grep -q -F -e "$text" $file ; then
        fail $label "'$text' should not be in $file"
        grep -F -e "$text" $file
    fi
}

fncRecords()
{
    # fncRecords tracefile
    #   every call record of a tracefile, keyed by the file it belongs to and
    #   sorted, so that comparing two tracefiles does not depend on the order in
    #   which they happen to list their files
    awk '/^SF:/ { f = $0 } /^FNC/ { print f, $0 }' $1 | sort
}

# ----------------------------------------------------------------------
# The fixture.
#
# 'lib.cpp' holds every callee and makes no calls of its own, and does not
#   change between the two versions:  a callee-side view which is built from the
#   caller's records has to work across files, and a file with no call data of
#   its own must still show 'callers of this function' tables.
#   Line 1 defines two symbols at one location - identical code folding, which is
#   what an alias *is* - so that a site which resolves to 'aa' and a site which
#   resolves to 'a' land on the same definition and collapse to one display row.
# ----------------------------------------------------------------------
cat >proj/lib.cpp <<'EOF'
int a(void) { return 1; }
int b(void) { return 2; }
int c(void) { return 3; }
struct Shape { virtual int area(void) = 0; };
struct Circle : Shape { int area(void) { return 4; } };
struct Square : Shape { int area(void) { return 5; } };
EOF

# 'c.cpp' is the caller.  Between the baseline and the current version 'drop'
#   was deleted and the body of 'main' was rewritten; everything above line 12
#   is untouched, which is where the eight 'unchanged code' categories come from.
cat >proj/c.cpp <<'EOF'
int both(void)
{
    return a() + b() + a();
}
int mix(void)
{
    return a() + b() + c() + b() + a();
}
int dispatch(Shape* p)
{
    return p->area() + p->area() + ext();
}
int main(void)
{
    int t = both();
    return t + c() + mix() + dispatch(0);
}
EOF

# The baseline of 'c.cpp' is never written to disk - genhtml reconstructs the
#   baseline lines it needs from the diff - so this is the diff and nothing else.
cat >c.udiff <<'EOF'
--- proj/c.cpp
+++ proj/c.cpp
@@ -13,8 +13,5 @@
-int drop(void)
-{
-    return c() + a();
-}
 int main(void)
 {
-    return both() + mix();
+    int t = both();
+    return t + c() + mix() + dispatch(0);
 }
EOF

# The current data.  Every column below is the real column of the identifier in
#   the source above, because the source view checks it:  'genhtml' will not
#   hyperlink an identifier which does not match one of the site's callees.
#
# The categories these produce, once compared against the baseline below:
#   3:12   a               1 -> 3    CBC
#   3:24:0 a               -    0    UIC   two records, one location, one
#   3:24:1 aa              -    2    GIC     destination:  they merge to one row
#   7:12   a               0 -> 0    UBC
#   7:18   b               0 -> 4    GBC
#   7:24   c               5 -> 0    LBC
#   7:36   a               2 -> 2    CBC
#   11:15:0 Circle::area   2 -> 2    CBC   one location, two destinations
#   11:15:1 Square::area   0 -> 0    UBC
#   11:27  Circle::area    1 -> 1    CBC
#   11:36  ext             1 -> 1    CBC   a callee this report does not describe
#   15:13  both            +    1    GNC
#   16:12  c               +    1    GNC
#   16:16  c               +    0    UNC   the callee is in an unchanged file
#   16:22  mix             +    1    GNC
#   16:30  dispatch        +    1    GNC
cat >curr.info <<'EOF'
TN:differential
SF:proj/lib.cpp
FNL:0,1,1
FNA:0,3,a
FNA:0,2,aa
FNL:1,2,2
FNA:1,4,b
FNL:2,3,3
FNA:2,1,c
FNL:3,5,5
FNA:3,3,Circle::area
FNL:4,6,6
FNA:4,0,Square::area
FNF:5
FNH:4
FNCF:0
FNCH:0
DA:1,3
DA:2,4
DA:3,1
DA:5,3
DA:6,0
LF:5
LH:4
end_of_record
SF:proj/c.cpp
FNL:0,1,4
FNA:0,1,both
FNC:0,3,12,0,3,a
FNC:0,3,24,0,0,a
FNC:0,3,24,1,2,aa
FNL:1,5,8
FNA:1,1,mix
FNC:1,7,12,0,0,a
FNC:1,7,18,0,4,b
FNC:1,7,24,0,0,c
FNC:1,7,36,0,2,a
FNL:2,9,12
FNA:2,1,dispatch
FNC:2,11,15,0,2,Circle::area
FNC:2,11,15,1,0,Square::area
FNC:2,11,27,0,1,Circle::area
FNC:2,11,36,0,1,ext
FNL:3,13,17
FNA:3,1,main
FNC:3,15,13,0,1,both
FNC:3,16,12,0,1,c
FNC:3,16,16,0,0,c
FNC:3,16,22,0,1,mix
FNC:3,16,30,0,1,dispatch
FNF:4
FNH:4
FNCF:16
FNCH:11
DA:1,1
DA:3,3
DA:5,1
DA:7,4
DA:9,1
DA:11,3
DA:13,1
DA:15,1
DA:16,1
LF:9
LH:9
end_of_record
EOF

# The baseline.  'lib.cpp' is byte for byte the same; 'c.cpp' has
#   - 3:18 'b', which the current version no longer calls at all:  ECB, because
#     it was covered there and is not a coverpoint here
#   - 7:30 'b', likewise but never taken:  EUB
#   - 'drop' at 13-16 and the old body of 'main' at 17-20, both of which the
#     diff deletes:  DCB where they were taken and DUB where they were not
cat >base.info <<'EOF'
TN:differential
SF:proj/lib.cpp
FNL:0,1,1
FNA:0,3,a
FNA:0,2,aa
FNL:1,2,2
FNA:1,4,b
FNL:2,3,3
FNA:2,1,c
FNL:3,5,5
FNA:3,3,Circle::area
FNL:4,6,6
FNA:4,0,Square::area
FNF:5
FNH:4
FNCF:0
FNCH:0
DA:1,3
DA:2,4
DA:3,1
DA:5,3
DA:6,0
LF:5
LH:4
end_of_record
SF:proj/c.cpp
FNL:0,1,4
FNA:0,1,both
FNC:0,3,12,0,1,a
FNC:0,3,18,0,7,b
FNL:1,5,8
FNA:1,1,mix
FNC:1,7,12,0,0,a
FNC:1,7,18,0,0,b
FNC:1,7,24,0,5,c
FNC:1,7,30,0,0,b
FNC:1,7,36,0,2,a
FNL:2,9,12
FNA:2,1,dispatch
FNC:2,11,15,0,2,Circle::area
FNC:2,11,15,1,0,Square::area
FNC:2,11,27,0,1,Circle::area
FNC:2,11,36,0,1,ext
FNL:3,13,16
FNA:3,1,drop
FNC:3,15,12,0,4,c
FNC:3,15,18,0,0,a
FNL:4,17,20
FNA:4,1,main
FNC:4,19,12,0,1,both
FNC:4,19,21,0,1,mix
FNF:5
FNH:5
FNCF:15
FNCH:10
DA:1,1
DA:3,1
DA:5,1
DA:7,5
DA:9,1
DA:11,3
DA:13,1
DA:15,4
DA:17,1
DA:19,1
LF:10
LH:10
end_of_record
EOF

# ----------------------------------------------------------------------
# The page dumps.  Each direction of the callgraph is a page of its own (see
#   scenario 2 of differential.sh), and the assertion worth making about the two
#   is that they agree:  so they are read out of the pages, not eyeballed.
# ----------------------------------------------------------------------
cat >dump.pl <<'EOF'
#!/usr/bin/env perl

# Print the table of one genhtml call site page, one row per line, as
#   <function>|<row anchor>|<cell>|<cell>|..
# A page holds one direction of the callgraph, so a line here is one row of it:
#   the cells of a row, in order, with the cells the row above spans left out -
#   which is the point.  A cell whose text is a link within the page carries its
#   destination as '>#anchor', which is what the category and annotation chains
#   are;  a cell which is the anchor of a call site group carries it as '{id}'.
# The function field is the name cell, which only the first row of a function
#   carries:  '*N' is the number of rows it spans and each '{...}' one of the
#   notes it adds below the name.  The rest of that function's rows repeat the
#   name alone.

use strict;
use warnings;

sub strip($)
{
    # the text of one cell, with the markup which decorates it taken out
    my $text = defined($_[0]) ? $_[0] : '';
    $text =~ s/<[^>]*>//g;
    return $text;
}

sub text($)
{
    my $text = strip($_[0]);
    $text =~ s/&lt;/</g;
    $text =~ s/&gt;/>/g;
    $text =~ s/&amp;/&/g;
    $text =~ s/&nbsp;/ /g;
    $text =~ s/&[lr]dquo;/"/g;
    return $text;
}

my $file = $ARGV[0];
open(my $fh, '<', $file) or die("cannot open $file: $!");
my $func = '';
my ($inTable, $inRow, $isHead, $anchor, $marks) = (0, 0, 0, '-', '');
my @cells;
while (my $line = <$fh>) {
    chomp($line);
    # the page has other tables on it - the file header is one - so the rows of
    #   the one table this dump is about are the rows of the centered table
    $inTable = 1 if $line =~ /<center>/;
    if ($line =~ /<\/table>/) {
        $inTable = 0;
        next;
    }
    next unless $inTable;
    if ($line =~ /^\s*<tr\b([^>]*)>\s*$/) {
        my $attr = $1;
        $anchor = $attr =~ /\bid="([^"]*)"/ ? $1 : '-';
        ($inRow, $isHead, $marks) = (1, 0, '');
        @cells = ();
        next;
    }
    next unless $inRow;
    if ($line =~ /^\s*<\/tr>\s*$/) {
        $inRow = 0;
        print(join('|', $func . $marks, $anchor, @cells), "\n") unless $isHead;
        next;
    }
    $isHead = 1 if $line =~ /class="tableHead"/;
    next unless $line =~ /<td\b([^>]*)>(.*)<\/td>\s*$/;
    my ($attr, $body) = ($1, $2);
    if ($attr =~ /class="calleeFn(?:Alt)?"/) {
        # the name cell, which spans the rows of one function and may carry a
        #   note about its callers and a link to the other direction
        # ..printed as the page writes it, escapes and all, where the cells are
        #   unescaped:  the two together show that the name is escaped in both
        #   the name cell and the cell of whoever calls it
        my ($name, @notes) = split(/<br>/, $body);
        $func  = strip($name);
        $marks = '*' . ($attr =~ /rowspan="(\d+)"/ ? $1 : 1);
        $marks .= '{' . strip($_) . '}' foreach (@notes);
        next;
    }
    my $cell = text($body);
    # a link which stays on this page is one of the chains which tour a category,
    #   an author or a date bin, so where it leads is the assertion
    $cell .= '>' . $1 if $body =~ /<a[^>]*\bhref="(#[^"]*)"/;
    # the location cell of a group carries the group's own anchor;  say so, since
    #   it is what the source view and the back-links point at
    $cell .= '{' . $1 . '}' if $attr =~ /\bid="([^"]*)"/;
    # ..and a cell which spans more than its own row is one cell for the run of
    #   rows below it:  '^N' is how many, and the rows it covers do not have one
    $cell .= '^' . $1 if $attr =~ /\browspan="(\d+)"/ && $1 > 1;
    push(@cells, $cell);
}
close($fh);
EOF

checkColumns()
{
    # checkColumns label page <<expected
    #   the headings of the table of 'page', top to bottom of the heredoc, left to
    #   right of the page.  Which side of the name the callgraph columns are on is
    #   a decision about the page and not about the data, and the row dumps below
    #   cannot see it:  they take the name cell out of the row, so a column moving
    #   past it leaves them unchanged
    local label=$1
    local page=$2
    if [ ! -f $page ] ; then
        fail $label "$page was not written"
        cat > /dev/null
        return
    fi
    cat > $label.columns.expect
    perl -ne 'next unless m|<td class="tableHead"[^>]*>(.*?)</td>|;
              my $head = $1;
              $head =~ s/<[^>]*>//g;   # the heading of a sortable column links
              $head =~ s/\s+$//;
              print("$head\n");' $page > $label.columns.actual
    if ! diff -u $label.columns.expect $label.columns.actual ; then
        fail $label "unexpected columns in $page"
    fi
}

checkTables()
{
    # checkTables label page <<expected
    local label=$1
    local page=$2
    if [ ! -f $page ] ; then
        fail $label "$page was not written"
        cat > /dev/null
        return
    fi
    cat > $label.expect
    perl dump.pl $page > $label.actual
    if ! diff -u $label.expect $label.actual ; then
        fail $label "unexpected call site table in $page"
    fi
}

# ----------------------------------------------------------------------
# The '--select-script' callback of scenario 6 (differential.sh), which
#   scenario 12 (differential2.sh) uses as well.
# ----------------------------------------------------------------------
cat >select.pl <<'EOF'
#!/usr/bin/env perl

# select(userArgs.., lineDataJson, annotateDataJson, fileName, lineNumber):
#   print 1 to keep the line, 0 to drop it.  A deleted line is keyed by its
#   baseline number with a '<<<' prefix.

use strict;
use warnings;

my $max  = shift(@ARGV);
my $line = $ARGV[3];
$line =~ s/^<+//;
print(($line <= $max) ? "1\n" : "0\n");
EOF
# ..which is exec'd, not 'require'd like the annotate and criteria callbacks
#   of scenario 5
chmod +x select.pl

# ----------------------------------------------------------------------
# The second fixture, which differential.sh scenario 10 describes:  the unknown
#   count '-' in a differential report, on a line which carries a raw '<' and a
#   raw '&' as well.
# ----------------------------------------------------------------------
mkdir dash
cat >dash/d.cpp <<'EOF'
int p(void) { return 1; }
int q(void) { return 2; }
int r(void) { return 3; }
template<class T> int t(T v) { return (int)v; }
int cmp(int n)
{
    return p() < n && q() > n && t(n);
}
int keep(int n)
{
    return p() + q() + r();
}
int main(void)
{
    return keep(1) + cmp(2) + r();
}
EOF

# 'gone' is deleted and the body of 'main' is rewritten;  everything above line
#   13 is untouched, which is where the unchanged-code comparisons come from
cat >d.udiff <<'EOF'
--- dash/d.cpp
+++ dash/d.cpp
@@ -13,8 +13,4 @@
-int gone(void)
-{
-    return q() + r();
-}
 int main(void)
 {
-    return keep(1) + cmp(2);
+    return keep(1) + cmp(2) + r();
 }
EOF

# The comparisons, current against baseline:
#   7:12   p       0  -> -    UBC   unknown now, and never taken before:  the
#                                     honest reading of '-' is the not-taken one
#   7:23   q       3  -> -    LBC   was taken, and now cannot be said to be
#   7:34   t<int>  0  -> 1    GBC   an ordinary comparison on the same line
#   11:12  p       -  -> 2    GBC   unknown before, taken now
#   11:18  q       -  -> -    UBC   unknown on both sides:  stable, and neither
#                                     an improvement nor a regression
#   11:24  r       4  -> 4    CBC
#   15:12  keep    +     1    GNC   inserted line
#   15:22  cmp     +     1    GNC
#   15:31  r       +     -    UNC   inserted, and unknown:  new code which
#                                     cannot be reported as covered
# ..and in the baseline only:
#   15:12  q       -        DUB   on a line the diff deletes, so it is shown
#   15:18  r       2        DCB     there and compared against nothing
#   19:12  keep    1        DCB   the old body of 'main', likewise
#   19:22  cmp     1        DCB
#
# 'p' is entered 3 times and the sites which name it account for 2 of them plus
#   an unknown, so whether any call came from outside cannot be decided;  'q' is
#   entered twice and both its sites are unknown, likewise.  'r' is entered 4
#   times and one counted site accounts for all 4, so its unknown site adds
#   nothing to decide and it has no remainder row.  See 'lcovutil::classify_callers'
cat >dcurr.info <<'EOF'
TN:differential
SF:dash/d.cpp
FNL:0,1,1
FNA:0,3,p
FNL:1,2,2
FNA:1,2,q
FNL:2,3,3
FNA:2,4,r
FNL:3,4,4
FNA:3,1,t<int>
FNL:4,5,8
FNA:4,1,cmp
FNC:4,7,12,0,-,p
FNC:4,7,23,0,-,q
FNC:4,7,34,0,1,t<int>
FNL:5,9,12
FNA:5,1,keep
FNC:5,11,12,0,2,p
FNC:5,11,18,0,-,q
FNC:5,11,24,0,4,r
FNL:6,13,16
FNA:6,1,main
FNC:6,15,12,0,1,keep
FNC:6,15,22,0,1,cmp
FNC:6,15,31,0,-,r
FNF:7
FNH:7
FNCF:9
FNCH:5
DA:1,3
DA:2,2
DA:3,4
DA:4,1
DA:5,1
DA:7,1
DA:9,1
DA:11,1
DA:13,1
DA:15,1
LF:10
LH:10
end_of_record
EOF

cat >dbase.info <<'EOF'
TN:differential
SF:dash/d.cpp
FNL:0,1,1
FNA:0,3,p
FNL:1,2,2
FNA:1,4,q
FNL:2,3,3
FNA:2,6,r
FNL:3,4,4
FNA:3,1,t<int>
FNL:4,5,8
FNA:4,1,cmp
FNC:4,7,12,0,0,p
FNC:4,7,23,0,3,q
FNC:4,7,34,0,0,t<int>
FNL:5,9,12
FNA:5,1,keep
FNC:5,11,12,0,-,p
FNC:5,11,18,0,-,q
FNC:5,11,24,0,4,r
FNL:6,13,16
FNA:6,1,gone
FNC:6,15,12,0,-,q
FNC:6,15,18,0,2,r
FNL:7,17,20
FNA:7,1,main
FNC:7,19,12,0,1,keep
FNC:7,19,22,0,1,cmp
FNF:8
FNH:8
FNCF:10
FNCH:5
DA:1,3
DA:2,4
DA:3,6
DA:4,1
DA:5,1
DA:7,1
DA:9,1
DA:11,1
DA:13,1
DA:15,1
DA:17,1
DA:19,1
LF:12
LH:12
end_of_record
EOF
