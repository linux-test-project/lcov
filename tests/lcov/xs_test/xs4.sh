#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the coverage data
# classes support identical interfaces and produce identical results.
#
# xs4 of the former monolithic 'xs_test.sh' (see setup_common.sh).
# Covers: MCDC_Block; MCDC_Data (inherits BranchMap); additional MapData and
# BranchElement coverage.
#
# Split in two, so that each part runs in less than half of the per-test
# timeout under --coverage:  the fragments from
#   "MapData::remove (check=false, key absent -- silent success)"
# on are in xs12.sh.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs4.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs4.d
    exit 0
fi

WORKDIR=xs4.d
source ./setup_common.sh

status=0

# ==============================================================================
# MCDC_Block tests
# ==============================================================================

run_test "MCDC_Block::new + line" '
use lcovutil;
my $mb = MCDC_Block->new(30);
print ref($mb), " ", $mb->line(), " ", $mb->num_groups();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block::insertExpr + num_groups + expressions" '
use lcovutil;
my $mb = MCDC_Block->new(30);
$mb->insertExpr("f.c", 3, 1, 2, 0, "a", 0);
$mb->insertExpr("f.c", 3, 1, 1, 1, "b", 0);
$mb->insertExpr("f.c", 3, 0, 4, 2, "c", 0);
print $mb->num_groups(), " ", scalar(@{$mb->expressions(3)});
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# There is no such thing as a legitimately missing expression:  the caller names
# a group and an index its own annotation claims exist, so expr() dies on an
# unknown group size or an out-of-range index rather than returning undef.
# A negative index must not count back from the end of the group, and neither
# expr() nor expressions() may AUTOVIVIFY the group it was asked about -- an
# empty group created by a query would show up in num_groups() and the report.
run_test "MCDC_Block::expr dies on invalid index / unknown group size" '
use lcovutil;
my $mb = MCDC_Block->new(10);
$mb->insertExpr("f.c", 2, 1, 3, 0, "a", 0);
$mb->insertExpr("f.c", 2, 0, 7, 1, "b", 0);
foreach my $i (0, 1, 2, -1, -3) {
    my $e   = eval { $mb->expr(2, $i) };
    my $err = $@;
    $err =~ s/ at .* line \d+\.?\s*$//s if $err;
    print "expr(2,$i)=", ($err ? "DIED: $err" : $e->expression()), "\n";
}
my $e   = eval { $mb->expr(5, 0) };
my $err = $@;
$err =~ s/ at .* line \d+\.?\s*$//s if $err;
print "expr(5,0)=", ($err ? "DIED: $err" : $e->expression()), "\n";
print "groups-after-expr=", $mb->num_groups(), "\n";
print "expressions(5)=", (defined($mb->expressions(5)) ? "def" : "undef"), "\n";
print "groups-final=", $mb->num_groups(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block::totals" '
use lcovutil;
my $mb = MCDC_Block->new(30);
$mb->insertExpr("f.c", 2, 1, 3, 0, "a", 0);
$mb->insertExpr("f.c", 2, 0, 0, 1, "b", 0);
my ($f, $h) = $mb->totals();
print "$f $h";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block::incompatible_group same groups" '
use lcovutil;
my $a = MCDC_Block->new(10);
$a->insertExpr("f.c", 2, 1, 1, 0, "x>0", 0);
$a->insertExpr("f.c", 2, 1, 2, 1, "y>0", 0);
my $b = MCDC_Block->new(10);
$b->insertExpr("f.c", 2, 0, 3, 0, "x>0", 0);
$b->insertExpr("f.c", 2, 0, 1, 1, "y>0", 0);
print $a->incompatible_group($b) // "none";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block::merge" '
use lcovutil;
my $a = MCDC_Block->new(10);
$a->insertExpr("f.c", 2, 1, 2, 0, "x>0", 0);
$a->insertExpr("f.c", 2, 0, 0, 1, "y>0", 0);
my $b = MCDC_Block->new(10);
$b->insertExpr("f.c", 2, 1, 3, 0, "x>0", 0);
$b->insertExpr("f.c", 2, 0, 5, 1, "y>0", 0);
$a->merge($b, "f.c");
print $a->expr(2,0)->count(1), " ", $a->expr(2,1)->count(0);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Merging expressions whose "unreachable"/excluded tags differ emits a
# (mismatch) warning; with the error ignored the merge still proceeds.  This
# exercises the MCDC_Block::merge mismatch-reporting arm (report_error callback
# in the XS path).
run_test "MCDC_Block::merge unreachable-tag mismatch warns" '
use lcovutil;
lcovutil::parse_ignore_errors("mismatch");
my $a = MCDC_Block->new(10);
$a->insertExpr("f.c", 2, 1, 2, 0, "x", 0);
$a->insertExpr("f.c", 2, 0, 0, 1, "y", 0);
my $b = MCDC_Block->new(10);
$b->insertExpr("f.c", 2, 1, 2, 0, "x", 1);
$b->insertExpr("f.c", 2, 0, 0, 1, "y", 0);
$a->merge($b, "f.c");
print "merged excl=", $a->expr(2,0)->is_excluded(0) ? 1 : 0;
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block Storable dclone independence" '
use lcovutil;
use Storable qw(dclone);
my $mb = MCDC_Block->new(10);
$mb->insertExpr("f.c", 2, 1, 5, 0, "a", 0);
my $mb2 = dclone($mb);
$mb2->expr(2, 0)->set(1, 10, 0);
print $mb->expr(2, 0)->count(1), " ", $mb2->expr(2, 0)->count(1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# genhtml differential mode builds a "<<<N" line key for lines deleted in
# "current" (bin/genhtml ~3131) and constructs MCDC_Block->new($deleteKey).
# The non-numeric key must round-trip verbatim through line() without an
# "argument is not numeric" warning (pure-Perl stores $line as-is).
run_test "MCDC_Block::new + line non-numeric delete key" '
use lcovutil;
my $mb = MCDC_Block->new("<<<123");
print ref($mb), " ", $mb->line(), " ", $mb->num_groups();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block non-numeric key Storable dclone" '
use lcovutil;
use Storable qw(dclone);
my $mb = MCDC_Block->new("<<<456");
$mb->insertExpr("f.c", 2, 1, 5, 0, "a", 0);
my $mb2 = dclone($mb);
print $mb->line(), " ", $mb2->line(), " ", $mb2->expr(2, 0)->count(1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# MCDC_Data tests (inherits BranchMap)
# ==============================================================================

run_test "MCDC_Data::new" '
use lcovutil;
my $d = MCDC_Data->new();
print ref($d), " ", $d->found(), " ", $d->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# adjust_counts applies signed deltas directly to the cached found/hit totals.
run_test "MCDC_Data::adjust_counts" '
use lcovutil;
my $d = MCDC_Data->new();
$d->adjust_counts(7, 2);
print $d->found(), " ", $d->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# remove() returns 1 when a block was removed and 0 when the line is absent
# (with check).  The XS path historically inverted these (0 removed / -1
# absent), which made the geninfo "exclude MCDC" gate log backwards.
run_test "MCDC_Data::remove return value" '
use lcovutil;
my $d = MCDC_Data->new();
my $mb = $d->new_mcdc(undef, 5);
$mb->insertExpr("f.c", 2, 1, 5, 0, "a", 0);
$mb->insertExpr("f.c", 2, 0, 3, 1, "b", 0);
$d->close_mcdcBlock($mb);
my $present = $d->remove(5, 1);
my $absent  = $d->remove(999, 1);
print "present=$present absent=$absent";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::new_mcdc creates MCDC_Block" '
use lcovutil;
my $d = MCDC_Data->new();
my $mb = $d->new_mcdc(undef, 15);
print ref($mb), " ", $mb->line();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::new_mcdc same line returns same obj" '
use lcovutil;
my $d = MCDC_Data->new();
my $mb1 = $d->new_mcdc(undef, 15);
my $mb2 = $d->new_mcdc(undef, 15);
print $mb1 == $mb2 ? "same" : "diff";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::close_mcdcBlock + found/hit" '
use lcovutil;
my $d = MCDC_Data->new();
my $mb = $d->new_mcdc(undef, 20);
$mb->insertExpr("f.c", 2, 1, 3, 0, "a", 0);
$mb->insertExpr("f.c", 2, 0, 0, 1, "b", 0);
$d->close_mcdcBlock($mb);
print $d->found(), " ", $d->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::append_mcdc" '
use lcovutil;
my $d = MCDC_Data->new();
my $mb = MCDC_Block->new(25);
$mb->insertExpr("f.c", 2, 1, 1, 0, "x", 0);
$mb->insertExpr("f.c", 2, 0, 1, 1, "y", 0);
$d->append_mcdc($mb);
print defined($d->value(25)) ? "found" : "missing";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::remove line" '
use lcovutil;
my $d = MCDC_Data->new();
my $mb = $d->new_mcdc(undef, 20);
$mb->insertExpr("f.c", 2, 1, 5, 0, "a", 0);
$mb->insertExpr("f.c", 2, 0, 3, 1, "b", 0);
$d->close_mcdcBlock($mb);
$d->remove(20);
print $d->found(), " ", defined($d->value(20)) ? "exists" : "gone";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::union" '
use lcovutil;
my $a = MCDC_Data->new();
my $mba = $a->new_mcdc(undef, 10);
$mba->insertExpr("f.c", 2, 1, 2, 0, "x", 0);
$mba->insertExpr("f.c", 2, 0, 0, 1, "y", 0);
$a->close_mcdcBlock($mba);

my $b = MCDC_Data->new();
my $mbb = $b->new_mcdc(undef, 10);
$mbb->insertExpr("f.c", 2, 1, 3, 0, "x", 0);
$mbb->insertExpr("f.c", 2, 0, 5, 1, "y", 0);
$b->close_mcdcBlock($mbb);

$a->union($b, "f.c");
my $merged = $a->value(10);
print $a->found(), " ", $a->hit(), " ",
      $merged->expr(2,0)->count(1), " ", $merged->expr(2,1)->count(0);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::intersect common line kept" '
use lcovutil;
my $a = MCDC_Data->new();
for my $line (10, 20) {
    my $mb = $a->new_mcdc(undef, $line);
    $mb->insertExpr("f.c", 2, 1, 1, 0, "x", 0);
    $mb->insertExpr("f.c", 2, 0, 1, 1, "y", 0);
    $a->close_mcdcBlock($mb);
}

my $b = MCDC_Data->new();
my $mb = $b->new_mcdc(undef, 10);
$mb->insertExpr("f.c", 2, 1, 2, 0, "x", 0);
$mb->insertExpr("f.c", 2, 0, 0, 1, "y", 0);
$b->close_mcdcBlock($mb);

$a->intersect($b, "f.c");
print defined($a->value(10)) ? "has10" : "no10",
      " ", defined($a->value(20)) ? "has20" : "no20";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::difference" '
use lcovutil;
my $a = MCDC_Data->new();
for my $line (10, 20) {
    my $mb = $a->new_mcdc(undef, $line);
    $mb->insertExpr("f.c", 2, 1, 1, 0, "x", 0);
    $mb->insertExpr("f.c", 2, 0, 1, 1, "y", 0);
    $a->close_mcdcBlock($mb);
}

my $b = MCDC_Data->new();
my $mb = $b->new_mcdc(undef, 10);
$mb->insertExpr("f.c", 2, 1, 0, 0, "x", 0);
$mb->insertExpr("f.c", 2, 0, 0, 1, "y", 0);
$b->close_mcdcBlock($mb);

$a->difference($b, "f.c");
print defined($a->value(10)) ? "has10" : "no10",
      " ", defined($a->value(20)) ? "has20" : "no20";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data Storable dclone independence" '
use lcovutil;
use Storable qw(dclone);
my $d = MCDC_Data->new();
my $mb = $d->new_mcdc(undef, 10);
$mb->insertExpr("f.c", 2, 1, 5, 0, "x", 0);
$mb->insertExpr("f.c", 2, 0, 0, 1, "y", 0);
$d->close_mcdcBlock($mb);
my $d2 = dclone($d);
$d2->value(10)->expr(2, 0)->set(1, 10, 0);
$d2->_calculate_counts();
print $d->value(10)->expr(2, 0)->count(1), " ",
      $d2->value(10)->expr(2, 0)->count(1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_4' $LOCAL_COVERAGE
fi

exit $status
