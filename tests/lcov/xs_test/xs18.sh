#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the branch, MC/DC
# and line count classes agree on the edge cases the ordinary paths rarely
# produce.
#
# xs18 covers:  an MC/DC expression handed a count which is not a count
# (negative, NaN, infinite) through its 'set' accessor;  the expression list
# of an MC/DC block which has none;  a line hit count so negative it does not
# fit a 64-bit integer;  and a branch intersection where the other side has
# more blocks with the same signature on a line than this side does.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs18.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs18.d
    exit 0
fi

WORKDIR=xs18.d
source ./setup_common.sh

status=0

# MC/DC counts arrive through the accessors, which do no validation of their
# own:  a count which is not one has to leave the total alone rather than
# corrupting it - and a huge one saturates
run_test "MCDC_Expression::set with counts which are not counts" '
use lcovutil;
my $b = MCDC_Block->new(5);
$b->insertExpr("f.c", 2, 1, 3, 0, "a", 0);
$b->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
my $e = $b->expr(2, 0);
foreach my $c (-5, "nan", "inf", "-inf", -1e30, 4, 1e30) {
    my $r = $e->set(1, $c);
    print "set($c) -> $r count=", $e->count(1), "\n";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block::expressions of a block with no expressions" '
use lcovutil;
my $b = MCDC_Block->new(5);
print "empty: ", (defined($b->expressions(2)) ? "defined" : "undef"), "\n";
print "groups: ", $b->num_groups(), "\n";
$b->insertExpr("f.c", 2, 1, 3, 0, "a", 0);
print "2: ", (defined($b->expressions(2)) ? "defined" : "undef"), "\n";
print "4: ", (defined($b->expressions(4)) ? "defined" : "undef"), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# a count below the most negative 64-bit integer must not wrap around to a
# positive one on its way to being rejected as negative
run_test "CountData::append of a hugely negative count" '
use lcovutil;
my $c = CountData->new("src/foo.c");
foreach my $count (-1e30, "-1.0e+19") {
    $c->append(1, $count, 1);
    print "count=", $c->value(1) // "undef", " found=", $c->found(),
        " hit=", $c->hit(), "\n";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# intersect() pairs my blocks with yours, per signature, in order:  when you
# have more blocks of a signature on a line than I do, your extra blocks have
# nothing to merge with and are dropped
run_test "BranchData::intersect where the other side has more blocks" '
use lcovutil;
my $a = BranchData->new();
my $b1 = BranchBlock->new();
$b1->appendElement(BranchElement->new("0", 2));
$b1->appendElement(BranchElement->new("1", 0));
$a->insertBlock($b1, 7);
$a->updateCounts();

my $b = BranchData->new();
foreach my $taken ([1, 1], [3, 0], [5, 5]) {
    my $blk = BranchBlock->new();
    $blk->appendElement(BranchElement->new("0", $taken->[0]));
    $blk->appendElement(BranchElement->new("1", $taken->[1]));
    $b->insertBlock($blk, 7);
}
$b->updateCounts();

my $changed = $a->intersect($b, "f.c");
my $loc = $a->value(7);
print "changed=$changed found=", $a->found(), " hit=", $a->hit(),
    " blocks=", $loc->numBlocks(), "\n";
foreach my $blk ($loc->blocks()) {
    print "block: ", join(",", map({ $_->count() } @{$blk->elements()})), "\n";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_18' $LOCAL_COVERAGE
fi

exit $status
