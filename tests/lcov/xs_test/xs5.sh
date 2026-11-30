#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the coverage data
# classes support identical interfaces and produce identical results.
#
# xs5 of the former monolithic 'xs_test.sh' (see setup_common.sh).
# Covers: additional BranchBlock, BranchLocation, BranchData::remove,
# MCDC_Block and MCDC_Expression coverage; the new MCDC XS paths.
#
# Split in two, so that each part runs in less than half of the per-test
# timeout under --coverage:  the fragments from
#   "BranchData::remove (line present)"
# on are in xs13.sh.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs5.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs5.d
    exit 0
fi

WORKDIR=xs5.d
source ./setup_common.sh

status=0

# ==============================================================================
# BranchBlock -- additional coverage
# ==============================================================================

run_test "BranchBlock::idx after insertBlock assigns index" '
use lcovutil;
my $loc = BranchLocation->new(1);
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 1));
$loc->insertBlock($bb);
print $bb->idx();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock::appendElement EXCEPT and FALLTHROUGH signature chars" '
use lcovutil;
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 1));
$bb->appendElement(BranchElement->new("2", 0, undef, BranchElement::EXCEPT));
$bb->appendElement(BranchElement->new("3", 2, undef, BranchElement::FALLTHROUGH));
print $bb->signature();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock::merge changed=0 (value+dash)" '
use lcovutil;
my $a = BranchBlock->new();
$a->appendElement(BranchElement->new("1", 3));
my $b = BranchBlock->new();
$b->appendElement(BranchElement->new("1", "-"));
my $changed = $a->merge($b, "f.c", 1);
print $changed, " ", $a->getElement(0)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock::merge dash+value (changed=1)" '
use lcovutil;
my $a = BranchBlock->new();
$a->appendElement(BranchElement->new("1", "-"));
my $b = BranchBlock->new();
$b->appendElement(BranchElement->new("1", 5));
my $changed = $a->merge($b, "f.c", 1);
print $changed, " ", $a->getElement(0)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock::merge excluded-mismatch warning (ignorable)" '
use lcovutil;
lcovutil::parse_ignore_errors("mismatch");
my $a = BranchBlock->new();
$a->appendElement(BranchElement->new("1", 3));
my $b = BranchBlock->new();
$b->appendElement(BranchElement->new("1", 2, undef, undef, 1));
$a->merge($b, "f.c", 5);
print $a->getElement(0)->is_excluded();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The mismatch message is prefixed with the location, but only when there is one
# to report.  An undef filename (no location known) and an empty one (nothing
# useful to print) must both suppress the prefix rather than emit '"":5:'.
run_test "BranchBlock::merge mismatch location prefix (undef/empty/named)" '
use lcovutil;
lcovutil::parse_ignore_errors("mismatch");
$SIG{__WARN__} = sub { my $m = shift; $m =~ s/\s+/ /g; print "$m\n" };
foreach my $fn (undef, "", "f.c") {
    my $a = BranchBlock->new();
    $a->appendElement(BranchElement->new("1", 3, undef, undef, 1));
    my $b = BranchBlock->new();
    $b->appendElement(BranchElement->new("1", 2));
    $a->merge($b, $fn, 5);
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# merge() pairs elements up positionally, so it is only meaningful between two
# blocks describing the same decision:  a differing element count or signature
# means the caller matched up blocks that are not the same block, which is a
# hard error rather than something to merge as far as it goes.
run_error_test "BranchBlock::merge rejects a block with a different element count" '
use lcovutil;
my $a = BranchBlock->new();
$a->appendElement(BranchElement->new(0, 1));
$a->appendElement(BranchElement->new(1, 1));
my $b = BranchBlock->new();
$b->appendElement(BranchElement->new(0, 1));
$a->merge($b, "f.c", 1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchBlock::merge rejects a block with a different signature" '
use lcovutil;
my $a = BranchBlock->new();
$a->appendElement(BranchElement->new(0, 1, undef, BranchElement::VANILLA));
my $b = BranchBlock->new();
$b->appendElement(BranchElement->new(0, 1, undef, BranchElement::EXCEPT));
$a->merge($b, "f.c", 1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# merge() answers "did anything change", not "how many things changed".  With
# more than one element changing in the same block, a running sum would report
# 2 (or 3) where the boolean contract - and pure Perl - report 1.
run_test "BranchBlock::merge returns a boolean, not a change count" '
use lcovutil;
foreach my $n (1, 2, 3) {
    my $a = BranchBlock->new();
    my $b = BranchBlock->new();
    foreach my $i (1 .. $n) {
        $a->appendElement(BranchElement->new("$i", 0));    # unhit ...
        $b->appendElement(BranchElement->new("$i", $i));   # ... becomes hit
    }
    print "n=$n changed=", $a->merge($b, "f.c", 1), "\n";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Same boolean contract one level up, where BranchLocation::merge both merges an
# existing block (two elements, so two changes inside the one merge) and copies a
# block whose signature this location does not have.  Two distinct signatures per
# location, since two blocks of the SAME signature are by definition one block.
run_test "BranchLocation::merge returns a boolean, not a change count" '
use lcovutil;
sub mkblock {
    my ($type, @counts) = @_;
    my $blk = BranchBlock->new();
    my $id  = 0;
    $blk->appendElement(BranchElement->new($id++, $_, undef, $type))
        foreach (@counts);
    return $blk;
}
my $mine = BranchLocation->new(7);
$mine->insertBlock(mkblock(BranchElement::VANILLA, 0, 0));
my $yours = BranchLocation->new(7);
$yours->insertBlock(mkblock(BranchElement::VANILLA, 5, 6));   # both elements change
$yours->insertBlock(mkblock(BranchElement::EXCEPT, 7));       # signature I lack
print "changed=", $mine->merge($yours, "f.c"), " numBlocks=", $mine->numBlocks();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Elements are paired positionally within two blocks of identical signature, and
# the .info reader renumbers branch ids per block, so the ids at a given position
# can legitimately differ between two inputs.  Merging must still sum the counts;
# rejecting the pair would silently drop the incoming data.
run_test "BranchElement::merge sums counts when the ids differ" '
use lcovutil;
my $a = BranchBlock->new();
$a->appendElement(BranchElement->new("1", 4));
$a->appendElement(BranchElement->new("2", 0));
my $b = BranchBlock->new();
$b->appendElement(BranchElement->new("3", 6));   # different id, same type
$b->appendElement(BranchElement->new("4", 9));
print "sigs-equal=", ($a->signature() eq $b->signature() ? 1 : 0), "\n";
print "changed=", $a->merge($b, "f.c", 1), "\n";
print "counts=", $a->getElement(0)->count(), ",", $a->getElement(1)->count(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# A block ID is a subscript into the location block list, so it has a lower bound
# as well as an upper one.  An upper-bound-only test admits every negative id
# (even on an empty location) and then indexes from the END of the list, quietly
# handing back the wrong block.
run_test "BranchLocation::hasBlock rejects negative and out-of-range ids" '
use lcovutil;
my $loc = BranchLocation->new(5);
foreach my $n (1, 2) {
    my $blk = BranchBlock->new();
    $blk->appendElement(BranchElement->new("$n", $n * 10));
    $loc->insertBlock($blk);
}
my $empty = BranchLocation->new(9);
foreach my $id (-2, -1, 0, 1, 2) {
    printf "id=%2d populated=%d empty=%d\n", $id,
           ($loc->hasBlock($id) ? 1 : 0), ($empty->hasBlock($id) ? 1 : 0);
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# removeBlock identifies the block to drop by its idx, which is only meaningful
# within the location that assigned it.  Handing over a block belonging to some
# other location must be refused rather than silently removing whichever block
# happens to sit at that index here.
run_error_test "BranchLocation::removeBlock rejects a block from another location" '
use lcovutil;
my $bd  = BranchData->new();
sub mk {
    my ($type) = @_;
    my $blk = BranchBlock->new();
    $blk->appendElement(BranchElement->new(0, 1, undef, $type));
    return $blk;
}
my $loc = BranchLocation->new(3);
$loc->insertBlock(mk(BranchElement::VANILLA));
my $other = BranchLocation->new(4);
$other->insertBlock(mk(BranchElement::VANILLA));
my $foreign = mk(BranchElement::EXCEPT);
$other->insertBlock($foreign);      # gets idx 1, out of range in $loc
$loc->removeBlock($foreign, $bd);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchLocation::getBlock negative id dies" '
use lcovutil;
my $loc = BranchLocation->new(5);
my $blk = BranchBlock->new();
$blk->appendElement(BranchElement->new("1", 3));
$loc->insertBlock($blk);
# -1 must NOT be accepted as "the last block"
$loc->getBlock(-1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# A block with no elements has an empty signature, so it would be invisible to
# codes()/getList() while still holding an id and being counted by numBlocks():
# the block list and the code map would disagree.  insertBlock must reject it.
run_error_test "BranchLocation::insertBlock rejects an element-less block" '
use lcovutil;
my $loc = BranchLocation->new(5);
$loc->insertBlock(BranchBlock->new());
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# insertBlock assigns the block its position and must publish that id back onto
# the caller-supplied block unconditionally.  A block whose idx is already
# non-zero is being inserted at a new position, so skipping the publish for it
# would leave the caller's block reporting its old position.
run_test "BranchLocation::insertBlock assigns idx over a pre-set one" '
use lcovutil;
my $bd  = BranchData->new();
my $loc = BranchLocation->new(5);
sub mk {
    my ($type) = @_;
    my $blk = BranchBlock->new();
    $blk->appendElement(BranchElement->new(0, 1, undef, $type));
    return $blk;
}
my $b1 = mk(BranchElement::VANILLA);
my $b2 = mk(BranchElement::EXCEPT);
$b2->setIdx(9);          # stale index from wherever this block came from
$loc->insertBlock($b1);
$loc->insertBlock($b2);
print "idx=", $b1->idx(), ",", $b2->idx(), " numBlocks=", $loc->numBlocks(),
      " codes=", join(",", sort $loc->codes()), "\n";
$loc->removeBlock($loc->getBlock(0), $bd);
print "after remove: numBlocks=", $loc->numBlocks(),
      " codes=", join(",", sort $loc->codes()), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchBlock::getElement out-of-bounds croak" '
use lcovutil;
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 1));
$bb->getElement(5);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock Storable freeze/thaw (explicit)" '
use lcovutil;
use Storable qw(freeze thaw);
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 8));
$bb->appendElement(BranchElement->new("2", 0));
my $cc = thaw(freeze($bb));
print ref($cc), " ", $cc->getElement(0)->count(), " ", $cc->getElement(1)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# BranchLocation -- additional coverage
# ==============================================================================

run_error_test "BranchLocation::getBlock out-of-bounds croak" '
use lcovutil;
my $loc = BranchLocation->new(10);
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 1));
$loc->insertBlock($bb);
$loc->getBlock(5);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchLocation::getList not-found croak" '
use lcovutil;
my $loc = BranchLocation->new(10);
$loc->getList("nosuchcode");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchLocation::removeBlock removes and renumbers" '
use lcovutil;
my $d = BranchData->new();
my $loc = BranchLocation->new(10);
my $bb0 = BranchBlock->new();
$bb0->appendElement(BranchElement->new("1", 1));
my $bb1 = BranchBlock->new();
$bb1->appendElement(BranchElement->new("2", 2));
my $bb2 = BranchBlock->new();
$bb2->appendElement(BranchElement->new("3", 3));
$loc->insertBlock($bb0);
$loc->insertBlock($bb1);
$loc->insertBlock($bb2);
$d->updateCounts();
$loc->removeBlock($bb1, $d);
# Verify: 2 blocks remain, idx 1 removed, idx 2 renumbered to 1
print $loc->numBlocks(), " ", $loc->getBlock(0)->idx(), " ", $loc->getBlock(1)->idx(), " ",
      ($loc->hasBlock(2) ? 1 : 0);  # idx 2 should no longer exist
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchLocation::removeBlock unknown-id croak" '
use lcovutil;
my $d = BranchData->new();
my $loc = BranchLocation->new(10);
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 1));
$bb->setIdx(99);
$loc->removeBlock($bb, $d);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchLocation Storable freeze/thaw (explicit)" '
use lcovutil;
use Storable qw(freeze thaw);
my $loc = BranchLocation->new(7);
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 4));
$loc->insertBlock($bb);
my $loc2 = thaw(freeze($loc));
print ref($loc2), " ", $loc2->line(), " ", $loc2->numBlocks(), " ",
      $loc2->getBlock(0)->getElement(0)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_5' $LOCAL_COVERAGE
fi

exit $status
