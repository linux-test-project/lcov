#!/bin/bash
set +x

# Report generation options over a differential callgraph report:  the paths of
#   the callgraph summary, the source view and the call site pages which only a
#   particular combination of options, annotation answers or input reaches.
#
# The cases:
#   1. baseline branch and MC/DC blocks on lines which neither version has line
#      data for, with the consistency check off:  each line takes the category
#      of its coverpoints - DCB/DUB from branches, ECB/EUB (or DCB/DUB, if the
#      diff deletes the line) from MC/DC
#   2. a differential callgraph report with every annotation table - the date
#      and owner bins and the per-site annotation columns - over an annotation
#      which has no owner for some lines and no date for others, a deleted
#      function whose calls are DCB/DUB, a call of unknown count, and a call
#      written in a header which is not in the report
#   3. the same report with the per-metric limits all set in the lcovrc, frames
#      turned off from the lcovrc, '--missed', '--no-sort', '--legend', a test
#      description page, and the case-insensitive file name option
#   4. call sites at a bogus line or column, past the end of the file, of a
#      callee nothing defines, and written in a header;  a report which is not
#      differential with navigation, and a differential one with verbose
#      categorization and only the owners with something not hit

source ../../common.tst

GENHTML_OPTS="$PARALLEL $PROFILE"
# 'empty' because the fixtures carry only some of the metrics the tests/lcovrc
#   in use asks for
IGNORE="--ignore-errors empty"

rm -rf *.info *.log *.udiff *.pm *.txt proj html_* \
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

runGenhtml()
{
    # runGenhtml label args...
    #   genhtml has to succeed
    local label=$1
    shift
    $COVER $GENHTML_TOOL $GENHTML_OPTS "$@" 2>&1 | tee $label.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail $label "genhtml failed"
        return 1
    fi
    check_tla_css html_$label || fail $label "unstyled TLA class in html_$label"
    return 0
}

mkdir proj

# ----------------------------------------------------------------------
echo "*** 1. baseline-only branch and MC/DC lines with no line data"
# ----------------------------------------------------------------------
cat >proj/br.c <<'EOF'
int a;
int f(int x) {
  if (x)
    return 1;
  return 0;
}
EOF

# The baseline has a taken branch on line 3, a branch never taken on line 5
#   and an MC/DC block with one expression covered on line 6 - none of them
#   with line data - and the current version has none of them.  Line 1 has
#   an MC/DC block with nothing covered, and line 4 - which does have line
#   data - a branch and an MC/DC block, which leave the line's own category
#   alone.  With the consistency check off, nothing adds the missing line
#   data:  each line takes its category from its coverpoints - the branches
#   of a line which is not in 'current' are DCB/DUB, its MC/DC expressions
#   ECB/EUB.
cat >br_base.info <<'EOF'
TN:
SF:proj/br.c
DA:2,1
DA:4,1
LF:2
LH:2
BRDA:3,0,0,1
BRDA:3,0,1,0
BRDA:4,0,0,1
BRDA:4,0,1,1
BRDA:5,0,0,0
BRDA:5,0,1,0
BRF:6
BRH:3
MCDC:1,1,t,0,0,w
MCDC:1,1,f,0,0,w
MCDC:4,1,t,1,0,v
MCDC:4,1,f,0,0,v
MCDC:6,2,t,1,0,'x'
MCDC:6,2,f,0,0,'x'
MCDC:6,2,t,0,1,'y'
MCDC:6,2,f,0,1,'y'
MCF:8
MCH:2
end_of_record
EOF
cat >br_curr.info <<'EOF'
TN:
SF:proj/br.c
DA:2,1
DA:4,1
LF:2
LH:2
end_of_record
EOF
# ..and a baseline whose file was two lines longer:  the diff says lines 7 and
#   8 are gone, with a branch never taken and a covered MC/DC block - deleted,
#   so DUB and DCB
GONE='BRDA:7,0,0,0\nBRDA:7,0,1,0\nMCDC:8,2,t,1,0,z\nMCDC:8,2,f,1,0,z'
sed -e "s/^end_of_record\$/$GONE\nend_of_record/" br_base.info \
    > br_del_base.info
cat >br.udiff <<'EOF'
--- proj/br.c
+++ proj/br.c
@@ -6,3 +6,1 @@
 }
-  x;
-  y;
EOF

# the line categories of the summary:  'line_tlas LOG' prints 'TLA:count ..'
line_tlas()
{
    awk '/^  lines\.+:/ {on = 1; next}
         /^  [a-zA-Z]/ {on = 0}
         on && /\.: / {gsub(/[ .]/, ""); printf("%s ", $0)}' $1
}

BR_OPTS="$GENHTML_OPTS --branch-coverage --mcdc-coverage \
         --rc check_data_consistency=0 --ignore-errors usage,empty br_curr.info"
for label in br br_del ; do
    if [ br == $label ] ; then
        OPTS="--baseline-file br_base.info"
        EXPECT="CBC:2 EUB:1 ECB:1 DUB:1 DCB:1 "
    else
        OPTS="--baseline-file br_del_base.info --diff-file br.udiff"
        EXPECT="CBC:2 EUB:1 ECB:1 DUB:2 DCB:2 "
    fi
    $COVER $GENHTML_TOOL $BR_OPTS $OPTS -o html_$label 2>&1 | tee $label.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail $label "genhtml failed"
    fi
    if grep -E -q 'unexpected category|uninitialized' $label.log ; then
        fail $label "uncategorized line:" \
            `grep -E 'unexpected|uninitialized' $label.log`
    fi
    GOT=`line_tlas $label.log`
    if [ "$EXPECT" != "$GOT" ] ; then
        fail $label "line categories: expected '$EXPECT', got '$GOT'"
    fi
done

# ----------------------------------------------------------------------
echo "*** 2. differential callgraph report with annotations"
# ----------------------------------------------------------------------
cat >proj/lib.c <<'EOF'
int a(void) { return 1; }
int b(void) { return 2; }
int c(void) { return 3; }
EOF

# 'f' and 'main' are unchanged;  the baseline also had 'drop', which the diff
#   deletes
cat >proj/m.c <<'EOF'
int f(void)
{
    return a() + b();
}
int main(void)
{
    return f() + c();
}
EOF

cat >m.udiff <<'EOF'
--- proj/m.c
+++ proj/m.c
@@ -5,8 +5,4 @@
-int drop(void)
-{
-    return a() + c();
-}
 int main(void)
 {
     return f() + c();
 }
EOF

LIB_INFO='SF:proj/lib.c
FNL:0,1,1
FNA:0,2,a
FNL:1,2,2
FNA:1,1,b
FNL:2,3,3
FNA:2,1,c
FNF:3
FNH:3
DA:1,2
DA:2,1
DA:3,1
LF:3
LH:3
end_of_record'

# 'main' calls 'c' an unknown number of times, and 'f' calls 'g' in 'inc.h' -
#   a file which is not in the report
cat >cg_curr.info <<EOF
TN:cg
$LIB_INFO
SF:proj/m.c
FNL:0,1,4
FNA:0,1,f
FNC:0,3,12,0,1,a
FNC:0,3,18,0,0,b
FNC:0@0,2,5,0,1,a
FNL:1,5,8
FNA:1,1,main
FNC:1,7,12,0,1,f
FNC:1,7,18,0,-,c
FNF:2
FNH:2
FNCF:5
FNCH:3
DA:1,1
DA:3,1
DA:5,1
DA:7,1
LF:4
LH:4
end_of_record
SF:0,proj/inc.h
end_of_record
EOF

cat >cg_base.info <<EOF
TN:cg
$LIB_INFO
SF:proj/m.c
FNL:0,1,4
FNA:0,1,f
FNC:0,3,12,0,1,a
FNC:0,3,18,0,1,b
FNL:1,5,8
FNA:1,1,drop
FNC:1,7,12,0,1,a
FNC:1,7,18,0,0,c
FNL:2,9,12
FNA:2,1,main
FNC:2,11,12,0,1,f
FNC:2,11,18,0,1,c
FNF:3
FNH:3
FNCF:6
FNCH:5
DA:1,1
DA:3,1
DA:5,1
DA:7,1
DA:9,1
DA:11,1
LF:6
LH:6
end_of_record
EOF

# Owner 'fred' for 'lib.c'.  In 'm.c':  no full name for line 1, and the
#   rest 'bertie's.  With 'ANN_FAIL' set, no answer for 'm.c'
cat >ann.pm <<'EOF'
package ann;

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
    my $recent =
        strftime('%Y-%m-%dT%H:%M:%S-00:00', gmtime(time() - 3 * 24 * 60 * 60));
    # no answer at all for 'm.c', when asked for that
    return (256, [['no annotation']])
        if $ENV{ANN_FAIL} && $file =~ /m\.c$/;
    open(my $fh, '<', $file) or return (1, []);
    my @lines;
    my $n = 0;
    my $lib = $file =~ /lib\.c$/;
    while (my $line = <$fh>) {
        chomp($line);
        ++$n;
        if ($lib) {
            push(@lines,
                 [$line, 'fred', 'fred@example.com', '2020-01-01T00:00:00-00:00',
                  "CL$n"]);
        } elsif (1 == $n) {
            push(@lines, [$line, 'bertie', undef, $recent, "CL$n"]);
        } else {
            push(@lines,
                 [$line, 'bertie', 'bertie@example.com', $recent, "CL$n"]);
        }
    }
    close($fh);
    return (0, \@lines);
}

1;
EOF

CG_OPTS="--baseline-file cg_base.info --diff-file m.udiff --callgraph-coverage --function-coverage $IGNORE cg_curr.info"
ANN="--annotate-script `pwd`/ann.pm --show-owners all --date-bins 1,7 --show-details --show-navigation --show-proportion"

runGenhtml cg $CG_OPTS $ANN -o html_cg

# ..and the same with no annotation for 'm.c':  the error ignored, its lines have
#   neither owner nor date, and it is not a project file
ANN_FAIL=1 runGenhtml cg_noann $CG_OPTS $ANN -o html_cg_noann \
    --ignore-errors annotate

# ----------------------------------------------------------------------
echo "*** 3. options:  limits, frames, missed, no-sort, legend, descriptions"
# ----------------------------------------------------------------------
cat >desc.txt <<'EOF'
TN: cg
TD: the callgraph test
EOF

LIMITS=''
for m in line function branch mcdc callgraph ; do
    LIMITS="$LIMITS --rc genhtml_${m}_hi_limit=80 --rc genhtml_${m}_med_limit=50"
done
runGenhtml opts $CG_OPTS $ANN -o html_opts $LIMITS --rc genhtml_frames=0 \
    --missed --no-sort --legend --description-file desc.txt

runGenhtml frames $CG_OPTS $ANN -o html_frames --frames --legend \
    --description-file desc.txt --rc case_insensitive=1 --ignore-errors usage

# ----------------------------------------------------------------------
echo "*** 4. odd call sites:  bogus line and column, undefined callee, header"
# ----------------------------------------------------------------------
cat >proj/n.c <<'EOF'
int f(void)
{
    return a() + zz() + g();
}
int main(void)
{
    return f();
}
EOF
cat >proj/inc.h <<'EOF'
static inline int g(void)
{
    return a();
}
EOF

# 'f' has two aliases of one count, calls 'zz' - which nothing defines - and
#   has a call at line 0, one at column 0, one past the end of the file, and
#   one written in 'inc.h'
N_INFO="TN:
SF:proj/lib.c
FNL:0,1,1
FNA:0,2,a
FNF:1
FNH:1
DA:1,2
LF:1
LH:1
end_of_record
SF:proj/inc.h
FNL:0,1,4
FNA:0,1,g
FNC:0,3,12,0,1,a
FNF:1
FNH:1
FNCF:1
FNCH:1
DA:1,1
DA:3,1
LF:2
LH:2
end_of_record
SF:0,proj/inc.h
end_of_record
SF:proj/n.c
FNL:0,1,4
FNA:0,1,f
FNA:0,1,f2
FNC:0,3,12,0,1,a
FNC:0,3,20,0,1,zz
FNC:0,0,5,0,1,a
FNC:0,3,0,0,1,a
FNC:0,99,1,0,1,a
FNC:0@0,3,12,0,1,a
FNL:1,5,8
FNA:1,1,main
FNC:1,7,12,0,1,f
FNF:2
FNH:2
FNCF:7
FNCH:7
DA:1,1
DA:3,1
DA:5,1
DA:7,1
LF:4
LH:4
end_of_record"
echo "$N_INFO" >n_curr.info
# ..the baseline calls 'a' twice at one location where the current version
#   calls 'a' and 'zz'
echo "$N_INFO" | sed -e 's/^FNC:0,3,20,0,1,zz/FNC:0,3,12,1,1,a/' \
    -e 's/^FNC:0,99,1,0,1,a/FNC:0,99,2,0,1,a/' >n_base.info

N_OPTS="--callgraph-coverage --function-coverage --show-navigation --ignore-errors format,range,inconsistent,empty,usage"
# navigation over a report which is not differential
runGenhtml n $N_OPTS -o html_n n_curr.info
# ..and differential, verbose about one file's categorization, and showing
#   only the owners with something not hit
runGenhtml n_diff $N_OPTS --baseline-file n_base.info \
    --annotate-script `pwd`/ann.pm --show-owners --rc scope_regexp=n.c \
    -o html_n_diff n_curr.info
if ! grep -q 'categorize call sites proj/n.c' n_diff.log ; then
    fail n_diff "no verbose categorization of n.c"
fi

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'cgreport' $LOCAL_COVERAGE 0
fi

exit $STATUS
