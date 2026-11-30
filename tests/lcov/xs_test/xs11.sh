#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the coverage data
# classes support identical interfaces and produce identical results.
#
# xs3 of the former monolithic 'xs_test.sh' (see setup_common.sh).
# Covers: BranchLocation; BranchData (inherits BranchMap); MCDC_Expression.
#
# xs11:  the fragments of xs3.sh from
#   "BranchData::new"
# on - split off so that each part runs in less than half of the per-test
# timeout under --coverage.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs11.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs11.d
    exit 0
fi

WORKDIR=xs11.d
source ./setup_common.sh

status=0

# ==============================================================================
# BranchData tests (inherits BranchMap)
# ==============================================================================

run_test "BranchData::new" '
use lcovutil;
my $d = BranchData->new();
print ref($d), " ", $d->found(), " ", $d->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchData::findOrCreate new line" '
use lcovutil;
my $d = BranchData->new();
my $loc = $d->findOrCreate(10);
print ref($loc), " ", $loc->line();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchData::findOrCreate same line returns same obj" '
use lcovutil;
my $d = BranchData->new();
my $loc1 = $d->findOrCreate(10);
my $loc2 = $d->findOrCreate(10);
print $loc1 == $loc2 ? "same" : "diff";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchData::insertBlock + found/hit" '
use lcovutil;
my $d = BranchData->new();
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 3));
$bb->appendElement(BranchElement->new("2", 0));
$d->insertBlock($bb, 5);
my $bb2 = BranchBlock->new();
$bb2->appendElement(BranchElement->new("1", 0));
$d->insertBlock($bb2, 5);
$d->updateCounts();
my ($f, $h) = $d->get_found_and_hit();
print "$f $h";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchData::remove line" '
use lcovutil;
my $d = BranchData->new();
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 5));
$d->insertBlock($bb, 10);
$d->updateCounts();
$d->remove(10);
print $d->found(), " ", $d->hit(), " ", defined($d->value(10)) ? "exists" : "gone";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchData::union" '
use lcovutil;
my $a = BranchData->new();
my $bba = BranchBlock->new();
$bba->appendElement(BranchElement->new("1", 3));
$a->insertBlock($bba, 5);
$a->updateCounts();

my $b = BranchData->new();
my $bbb = BranchBlock->new();
$bbb->appendElement(BranchElement->new("1", 4));
$b->insertBlock($bbb, 5);
$b->updateCounts();

$a->union($b, "f.c");
my $loc = $a->value(5);
print $a->found(), " ", $a->hit(), " ",
      $loc->getBlock(0)->getElement(0)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchData::intersect common line kept" '
use lcovutil;
my $a = BranchData->new();
my $bba = BranchBlock->new();
$bba->appendElement(BranchElement->new("1", 2));
$a->insertBlock($bba, 5);
my $bba2 = BranchBlock->new();
$bba2->appendElement(BranchElement->new("1", 1));
$a->insertBlock($bba2, 9);
$a->updateCounts();

my $b = BranchData->new();
my $bbb = BranchBlock->new();
$bbb->appendElement(BranchElement->new("1", 1));
$b->insertBlock($bbb, 5);
$b->updateCounts();

$a->intersect($b, "f.c");
print $a->found(), " ", defined($a->value(9)) ? "has9" : "no9",
      " ", defined($a->value(5)) ? "has5" : "no5";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchData::difference" '
use lcovutil;
my $a = BranchData->new();
my $bba = BranchBlock->new();
$bba->appendElement(BranchElement->new("1", 2));
$a->insertBlock($bba, 5);
my $bba2 = BranchBlock->new();
$bba2->appendElement(BranchElement->new("1", 1));
$a->insertBlock($bba2, 9);
$a->updateCounts();

my $b = BranchData->new();
my $bbb = BranchBlock->new();
$bbb->appendElement(BranchElement->new("1", 1));
$b->insertBlock($bbb, 5);
$b->updateCounts();

$a->difference($b, "f.c");
print defined($a->value(5)) ? "has5" : "no5",
      " ", defined($a->value(9)) ? "has9" : "no9";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# difference() where a line survives because only SOME of its blocks match the
# other set: line 5 has two distinct-signature blocks here but the other set
# has only the single-element signature, so the two-element block is retained.
# Exercises the disjoint-code arm of BranchData::difference_with.
run_test "BranchData::difference disjoint code retains block" '
use lcovutil;
my $a = BranchData->new();
my $b1 = BranchBlock->new(); $b1->appendElement(BranchElement->new("1", 2));
$a->insertBlock($b1, 5);
my $b2 = BranchBlock->new();
$b2->appendElement(BranchElement->new("1", 1));
$b2->appendElement(BranchElement->new("2", 1));
$a->insertBlock($b2, 5);
$a->updateCounts();
my $b = BranchData->new();
my $b3 = BranchBlock->new(); $b3->appendElement(BranchElement->new("1", 1));
$b->insertBlock($b3, 5);
$b->updateCounts();
$a->difference($b, "f.c");
my $loc = $a->value(5);
print defined($loc) ? "has5" : "no5", " nblk=", $loc ? $loc->numBlocks() : 0;
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# union() has two arms per line: merge into an existing location, or -- when the
# line is absent from self -- take a copy of the other side's location whole.
# The "BranchData::union" case above only exercises the merge arm (both sides
# hold line 5); this one uses disjoint lines so only the copy arm runs, and
# checks the copied location contributes its found/hit.
run_test "BranchData::union of disjoint lines copies location" '
use lcovutil;
sub mk {
    my ($line, $count) = @_;
    my $bd = BranchData->new();
    my $bb = BranchBlock->new();
    $bb->appendElement(BranchElement->new("1", $count));
    $bd->insertBlock($bb, $line);
    $bd->updateCounts();
    return $bd;
}
my $ba = mk(10, 1);
my $changed = $ba->union(mk(20, 5), "f.c");
print "changed=$changed keys=", join(",", sort { $a <=> $b } $ba->keylist()),
      " found=", $ba->found(), " hit=", $ba->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# union() maintains the cached found/hit one of two ways, chosen up front from
# the relative sizes of the two maps: incrementally (per line brought in) when
# the incoming map is small next to the accumulator, or with a single rescan of
# everything afterwards when it is not.  The threshold is
# 2 * (your lines) > (my lines), so the cases below straddle it: 2 incoming
# lines against 20 held picks incremental, and equal-sized maps pick rescan.
# Each shape (all-new lines, all-shared lines, a mix) has to come out with the
# same found/hit and the same 0/1 'changed' either way, so _checkCounts -- which
# dies if the cached totals disagree with a fresh walk -- is the real assertion.
#
# 'shifted' rebuilds the same lines with the counts rotated, so a shared line
# merges to a different value: that is the only way the incremental arm reaches
# its "the merge changed something" case, and the only way its found/hit delta
# is non-zero.  Without it every shared-line merge is a no-op.
run_test "BranchData::union incremental and rescan count paths agree" '
use lcovutil;
sub mk {
    my ($shift, @lines) = @_;
    my $bd = BranchData->new();
    foreach my $line (@lines) {
        my $bb = BranchBlock->new();
        $bb->appendElement(BranchElement->new("1", ($line + $shift) % 3));
        $bb->appendElement(BranchElement->new("2", $shift));
        $bd->insertBlock($bb, $line);
    }
    $bd->updateCounts();
    return $bd;
}
my @cases = (
    ["incremental, all new",      0, [1 .. 20], [50, 51]],
    ["incremental, all shared",   0, [1 .. 20], [3, 4]],
    ["incremental, shared+delta", 1, [1 .. 20], [3, 4]],
    ["incremental, mixed",        0, [1 .. 20], [3, 99]],
    ["incremental, mixed+delta",  1, [1 .. 20], [3, 99]],
    ["incremental, other empty",  0, [1 .. 10], []],
    ["rescan, all shared",        0, [1, 2],    [1, 2]],
    ["rescan, shared+delta",      1, [1, 2],    [1, 2]],
    ["rescan, mixed",             0, [1, 2],    [2, 3, 4]],
    ["rescan, self empty",        0, [],        [1, 2, 3]],
);
foreach my $case (@cases) {
    my ($name, $shift, $mine, $yours) = @$case;
    my $bd      = mk(0, @$mine);
    my $changed = $bd->union(mk($shift, @$yours), "f.c");
    $bd->_checkCounts();       # dies unless cached found/hit match a fresh walk
    printf("%-26s changed=%d found=%d hit=%d lines=%d\n",
           $name, $changed, $bd->found(), $bd->hit(), scalar($bd->keylist()));
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# intersect() is per-line AND per-code: a line the two sides share can still end
# up with NO surviving blocks if they share no signature.  When that happens the
# replacement location is empty and the line must be erased outright rather than
# re-inserted as an empty location.  Here self holds signature "b" and other
# holds "e" for the same line.
run_test "BranchData::intersect drops line whose codes all differ" '
use lcovutil;
my $ba = BranchData->new();
my $b1 = BranchBlock->new();
$b1->appendElement(BranchElement->new("1", 3));                       # sig "b"
$ba->insertBlock($b1, 7);
$ba->updateCounts();

my $bb = BranchData->new();
my $b2 = BranchBlock->new();
$b2->appendElement(BranchElement->new("1", 3, undef, BranchElement::EXCEPT));
$bb->insertBlock($b2, 7);                                             # sig "e"
$bb->updateCounts();

my $changed = $ba->intersect($bb, "f.c");
print "changed=$changed keys=[", join(",", sort { $a <=> $b } $ba->keylist()),
      "] line7=", (defined($ba->value(7)) ? "exists" : "gone"),
      " found=", $ba->found(), " hit=", $ba->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# adjust_counts applies signed deltas directly to the cached found/hit totals
# (used by callback scripts like unreach.pm).
run_test "BranchData::adjust_counts" '
use lcovutil;
my $d = BranchData->new();
$d->adjust_counts(5, 3);
print $d->found(), " ", $d->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchData Storable dclone independence" '
use lcovutil;
use Storable qw(dclone);
my $d = BranchData->new();
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 5));
$d->insertBlock($bb, 10);
$d->updateCounts();
my $d2 = dclone($d);
$d2->value(10)->getBlock(0)->getElement(0)->merge(
    BranchElement->new("1", 3), "f.c", 10);
$d2->updateCounts();
print $d->value(10)->getBlock(0)->getElement(0)->count(), " ",
      $d2->value(10)->getBlock(0)->getElement(0)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# MCDC_Expression tests
# ==============================================================================

run_test "MCDC_Expression::new via MCDC_Block::insertExpr" '
use lcovutil;
my $mb = MCDC_Block->new(20);
$mb->insertExpr("f.c", 2, 1, 3, 0, "a>0", 0);
my $e = $mb->expr(2, 0);
print ref($e), " gs=", $e->groupSize(), " idx=", $e->index(),
      " expr=", $e->expression();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression::count + set" '
use lcovutil;
my $mb = MCDC_Block->new(20);
$mb->insertExpr("f.c", 2, 1, 3, 0, "a>0", 0);
$mb->insertExpr("f.c", 2, 0, 5, 0, "a>0", 0);
my $e = $mb->expr(2, 0);
print $e->count(1), " ", $e->count(0);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression::count with no sense arg (defaults to 0)" '
use lcovutil;
my $mb = MCDC_Block->new(20);
$mb->insertExpr("f.c", 2, 0, 7, 0, "x", 0);
my $e = $mb->expr(2, 0);
print $e->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression::is_excluded + set_excluded" '
use lcovutil;
my $mb = MCDC_Block->new(20);
$mb->insertExpr("f.c", 2, 1, 0, 0, "a", 0);
my $e = $mb->expr(2, 0);
print $e->is_excluded(1), " ";
my $r1 = $e->set_excluded(1);
my $r2 = $e->set_excluded(1);
print $e->is_excluded(1), " r1=$r1 r2=$r2";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# render_data(sense) is the batch accessor bin/genhtml's MC/DC render loop uses
# instead of count/expression/is_excluded plus parent()->num_groups().  It must
# return 4 values, and the 4th ("does the parent block have >1 group") must
# match what the parent reports.
run_test "MCDC_Expression::render_data single group" '
use lcovutil;
my $mb = MCDC_Block->new(20);
$mb->insertExpr("f.c", 2, 1, 3, 0, "a>0", 0);
my $e = $mb->expr(2, 0);
foreach my $sense (0, 1) {
    my @d = $e->render_data($sense);
    print "sense=$sense n=", scalar(@d), " [",
          join(",", map { defined($_) ? $_ : "undef" } @d), "] ";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression::render_data multiple groups + excluded" '
use lcovutil;
my $mb = MCDC_Block->new(20);
$mb->insertExpr("f.c", 2, 1, 3, 0, "a>0", 0);
$mb->insertExpr("f.c", 3, 1, 4, 0, "b>0", 0);
print "groups=", $mb->num_groups(), " ";
foreach my $gs (2, 3) {
    my $e = $mb->expr($gs, 0);
    $e->set_excluded(0) if $gs == 3;
    my @d = $e->render_data(0);
    print "gs=$gs n=", scalar(@d), " [",
          join(",", map { defined($_) ? $_ : "undef" } @d), "] ";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression::render_data differential count" '
use lcovutil;
my $mb = MCDC_Block->new(10);
$mb->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
my $e = $mb->expressions(2)->[0];
$e->set(0, ["LBC", 3, 0]);
my ($count, $expr, $excl, $multi) = $e->render_data(0);
print "isarray=", (ref($count) eq "ARRAY" ? 1 : 0),
      " n=", (ref($count) eq "ARRAY" ? scalar(@$count) : 0),
      " [", join(",", map { defined($_) ? $_ : "undef" } @$count), "]",
      " expr=$expr excl=$excl multi=$multi";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression::render_data agrees with scalar accessors" '
use lcovutil;
my $mb = MCDC_Block->new(20);
$mb->insertExpr("f.c", 2, 1, 3, 0, "a>0", 0);
$mb->insertExpr("f.c", 4, 0, 5, 0, "b>0", 1);
foreach my $gs (2, 4) {
    my $e = $mb->expr($gs, 0);
    foreach my $sense (0, 1) {
        my ($count, $expr, $excl, $multi) = $e->render_data($sense);
        my $ref = $e->count($sense);
        if (ref($ref) eq "ARRAY") {
            die("count array") unless join(",", map { $_ // q() } @$count) eq
                join(",", map { $_ // q() } @$ref);
        } else {
            die("count") unless $count == $ref;
        }
        die("expr")  unless $expr eq $e->expression();
        die("excl")  unless !$excl == !$e->is_excluded($sense);
        die("multi") unless !$multi == !($e->parent()->num_groups() > 1);
    }
}
print "ok";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression::parent" '
use lcovutil;
my $mb = MCDC_Block->new(20);
$mb->insertExpr("f.c", 2, 1, 3, 0, "a>0", 0);
my $e = $mb->expr(2, 0);
print $e->parent() == $mb ? "same" : "diff";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }


if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_11' $LOCAL_COVERAGE
fi

exit $status
