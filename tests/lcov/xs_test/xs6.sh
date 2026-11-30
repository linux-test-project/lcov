#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the coverage data
# classes support identical interfaces and produce identical results.
#
# xs6 of the former monolithic 'xs_test.sh' (see setup_common.sh).
# Covers: variable-argument callers; BranchData/MCDCData set operations;
# write_data batch accessors; keylist in scalar context; _checkCounts;
# MCDC_Block::incompatible_group; the MCDC_Data union/intersect incompatible-record
# gate; remove() without the 'check' flag; append_mcdc; insertExpr undef count.
#
# Split in two, so that each part runs in less than half of the per-test
# timeout under --coverage:  the fragments from
#   "_checkCounts passes on consistent data (all three containers)"
# on are in xs14.sh.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs6.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs6.d
    exit 0
fi

WORKDIR=xs6.d
source ./setup_common.sh

status=0

# ==============================================================================
# Variable-argument callers -- the real callers in geninfo/genhtml omit the
# optional trailing arguments.  These tests verify that the XS methods accept
# the shorter forms without a Usage croak.
# ==============================================================================

run_test "insertExpr without excluded arg (geninfo calling convention)" '
use lcovutil;
my $mb = MCDC_Block->new(10);
# 6 args after self -- excluded omitted, should default to false
$mb->insertExpr("f.c", 2, 1, 5, 0, "x");
my $e = $mb->expr(2, 0);
print $e->count(1), " ", $e->is_excluded(1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::union without filename arg" '
use lcovutil;
my $a = MCDC_Data->new();
my $mba = $a->new_mcdc(undef, 10);
$mba->insertExpr("f.c", 2, 1, 2, 0, "x", 0);
$a->close_mcdcBlock($mba);

my $b = MCDC_Data->new();
my $mbb = $b->new_mcdc(undef, 10);
$mbb->insertExpr("f.c", 2, 1, 3, 0, "x", 0);
$b->close_mcdcBlock($mbb);

# 2 args after self -- filename omitted
$a->union($b);
print $a->value(10)->expr(2, 0)->count(1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::intersect without filename arg" '
use lcovutil;
my $a = MCDC_Data->new();
for my $line (10, 20) {
    my $mb = $a->new_mcdc(undef, $line);
    $mb->insertExpr("f.c", 2, 1, 1, 0, "x", 0);
    $a->close_mcdcBlock($mb);
}
my $b = MCDC_Data->new();
my $mb = $b->new_mcdc(undef, 10);
$mb->insertExpr("f.c", 2, 1, 1, 0, "x", 0);
$b->close_mcdcBlock($mb);

# 2 args after self -- filename omitted
$a->intersect($b);
print defined($a->value(10)) ? "has10" : "no10",
      " ", defined($a->value(20)) ? "has20" : "no20";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::difference without filename arg" '
use lcovutil;
my $a = MCDC_Data->new();
for my $line (10, 20) {
    my $mb = $a->new_mcdc(undef, $line);
    $mb->insertExpr("f.c", 2, 1, 1, 0, "x", 0);
    $a->close_mcdcBlock($mb);
}
my $b = MCDC_Data->new();
my $mb = $b->new_mcdc(undef, 10);
$mb->insertExpr("f.c", 2, 1, 1, 0, "x", 0);
$b->close_mcdcBlock($mb);

# 2 args after self -- filename omitted
$a->difference($b);
print defined($a->value(10)) ? "has10" : "no10",
      " ", defined($a->value(20)) ? "has20" : "no20";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression differential TLA round-trip via set/count" '
use lcovutil;
my $mb = MCDC_Block->new(10);
$mb->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
my @exprs = @{$mb->expressions(2)};
my $e = $exprs[0];
# Simulate a differential count with TLA "UNC"
$e->set(0, ["UNC", undef, 5]);
my $c = $e->count(0);
# Must return 3-element arrayref: [$tla, $base, $curr]
print ref($c) eq "ARRAY" && scalar(@$c) == 3 ? "ok3" : "bad",
      " tla=", $c->[0] // "undef",
      " base=", defined($c->[1]) ? "undef" : "def",
      " curr=", $c->[2] // "undef";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression differential TLA Storable round-trip" '
use lcovutil;
use Storable qw(dclone);
my $mb = MCDC_Block->new(10);
$mb->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
my $e = $mb->expressions(2)->[0];
$e->set(0, ["EUB", 3, 7]);
my $mb2 = dclone($mb);
my $e2 = $mb2->expressions(2)->[0];
my $c2 = $e2->count(0);
print ref($c2) eq "ARRAY" && scalar(@$c2) == 3 ? "ok3" : "bad",
      " tla=", $c2->[0] // "undef",
      " base=", $c2->[1] // "undef",
      " curr=", $c2->[2] // "undef";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block totals with differential UNC count" '
use lcovutil;
my $mb = MCDC_Block->new(10);
$mb->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
$mb->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
my @exprs = @{$mb->expressions(2)};
# sense 0: covered (curr=1); sense 1: UNC (curr=0)
$exprs[0]->set(0, ["CVG", undef, 1]);
$exprs[0]->set(1, ["UNC", undef, 0]);
my ($found, $hit) = $mb->totals(1);
print "found=$found hit=$hit";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block merge with differential TLA propagation" '
use lcovutil;
my $a = MCDC_Block->new(10);
$a->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
my $b = MCDC_Block->new(10);
$b->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
my @eb = @{$b->expressions(2)};
$eb[0]->set(0, ["UNC", undef, 0]);
$a->merge($b, "f.c");
my $c = $a->expressions(2)->[0]->count(0);
print ref($c) eq "ARRAY" && scalar(@$c) == 3 ? "ok3" : "bad",
      " tla=", $c->[0] // "undef";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# Coverage-targeted tests for BranchData.cpp / MCDCData.cpp set-operation and
# differential paths that the earlier tests did not exercise.  Each drives a
# specific uncovered branch/line in the standalone-compiled C++ objects while
# still asserting XS == pure-Perl behaviour.
# ==============================================================================

# BranchLocation::codes(sorted) comparator tiebreak: two DISTINCT signatures of
# EQUAL length ("b" vs "e") force the size-equal branch into the string compare.
run_test "BranchLocation::codes sorted equal-length signatures (tiebreak)" '
use lcovutil;
my $loc = BranchLocation->new(10);
my $bb = BranchBlock->new();          # vanilla branch -> signature "b"
$bb->appendElement(BranchElement->new("1", 1));
my $eb = BranchBlock->new();          # exception branch -> signature "e"
$eb->appendElement(BranchElement->new("1", 1, undef, BranchElement::EXCEPT));
$loc->insertBlock($bb);
$loc->insertBlock($eb);
print join(",", $loc->codes(1));
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# BranchLocation::merge copy-additional-block: same code present in both, but
# "other" has MORE blocks for it, so the trailing block is copied in.
run_test "BranchLocation::merge copies extra block for shared code" '
use lcovutil;
my $mk = sub {
    my $n = shift;
    my $loc = BranchLocation->new(5);
    for (1 .. $n) {
        my $b = BranchBlock->new();
        $b->appendElement(BranchElement->new("1", 1));
        $loc->insertBlock($b);
    }
    return $loc;
};
my $self  = $mk->(1);
my $other = $mk->(2);
my $ch = $self->merge($other, "f.c");
print "changed=$ch blocks=", $self->numBlocks();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# BranchData::difference trailing-extras: self has 2 blocks for line/code,
# other has 1 -> drop the leading common block, keep the trailing extra.
run_test "BranchData::difference keeps trailing extra blocks" '
use lcovutil;
my $mk = sub {
    my $n = shift;
    my $bd = BranchData->new();
    for (1 .. $n) {
        my $b = BranchBlock->new();
        $b->appendElement(BranchElement->new("1", 1));
        $bd->insertBlock($b, 5);
    }
    return $bd;
};
my $self  = $mk->(2);
my $other = $mk->(1);
my $ch = $self->difference($other);
my $loc = $self->value(5);
print "changed=$ch line5_blocks=", (defined $loc ? $loc->numBlocks() : "gone");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# MCDC_Expression::set with arrayref [tla, base, undef]: base defined but curr
# UNDEF -> set_differential_opt curr-undef branch.
run_test "MCDC_Expression::set differential with undef curr" '
use lcovutil;
my $blk = MCDC_Block->new(7);
$blk->insertExpr("f.c", 2, 0, 3, 0, "expr0", 0);
my $e = $blk->expressions(2)->[0];
$e->set(0, ["UNC", 5, undef]);
my $c = $e->count(0);
print ref($c) eq "ARRAY" ? join(",", map { defined $_ ? $_ : "undef" } @$c) : $c;
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# MCDC_Expression differential with TLA but neither base nor curr, round-tripped
# through dclone -> set_tla path on thaw.
run_test "MCDC_Expression::set differential TLA-only dclone (set_tla)" '
use lcovutil;
use Storable qw(dclone);
my $blk = MCDC_Block->new(9);
$blk->insertExpr("f.c", 2, 0, 4, 0, "e0", 0);
my $e = $blk->expressions(2)->[0];
$e->set(1, ["GNC", undef, undef]);
my $d = dclone($blk);
my $c = $d->expressions(2)->[0]->count(1);
print ref($c) eq "ARRAY" ? join(",", map { defined $_ ? $_ : "undef" } @$c) : $c;
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# write_data - the '.info' writer's batch accessors
#
# 'TraceFile::write_info' calls these unconditionally on both classes, so a
# missing or divergent XS binding corrupts (or kills) every '.info' file
# written under XS.  Like render_data, the batch result must agree field for
# field with the scalar accessors it replaces, over every representation the
# fields can take.
# ==============================================================================

run_test "BranchElement::write_data agrees with scalar accessors" '
use lcovutil;
foreach my $type (BranchElement::VANILLA, BranchElement::EXCEPT,
                  BranchElement::FALLTHROUGH) {
    foreach my $taken (0, 3, "-") {
        foreach my $excl (0, 1) {
            foreach my $expr (undef, "a&&b", "7") {
                my $b = BranchElement->new("7", $taken, $expr, $type, $excl);
                my ($t, $id, $e, $sig, $ex) = $b->write_data();
                die("taken")    unless $t eq $b->data();
                die("id")       unless $id eq $b->id();
                die("sig")      unless $sig eq $b->signature();
                die("excluded") unless !$ex == !$b->is_excluded();
                # an expr equal to the id is stored as undef - so compare
                #   against expr(), not against what was passed in
                if (defined($b->expr())) {
                    die("expr") unless defined($e) && $e eq $b->expr();
                } else {
                    die("expr defined") if defined($e);
                }
            }
        }
    }
}
print "ok";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The differential representation is reached only through genhtml, and
# write_data must ignore it entirely:  the '.info' writer emits the vanilla
# taken count, never the TLA.
run_test "BranchElement::write_data ignores differential data" '
use lcovutil;
my $b = BranchElement->new("2", 5, "x||y", BranchElement::EXCEPT, 0);
$b->set_differential("UNC", 1, 5);
my ($t, $id, $e, $sig, $ex) = $b->write_data();
print "taken=$t id=$id expr=$e sig=$sig excl=$ex differential=",
      $b->isDifferential() ? 1 : 0, "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Expression::write_data agrees with scalar accessors" '
use lcovutil;
# both senses, independently excluded, and independently zero/non-zero
foreach my $cf (0, 4) {
    foreach my $ct (0, 7) {
        foreach my $xf (0, 1) {
            foreach my $xt (0, 1) {
                my $blk = MCDC_Block->new(11);
                $blk->insertExpr("f.c", 2, 0, $cf, 0, "a&&b", $xf);
                $blk->insertExpr("f.c", 2, 1, $ct, 0, "a&&b", $xt);
                my $e = $blk->expr(2, 0);
                my ($f, $t, $ef, $et, $expr) = $e->write_data();
                die("countF")  unless $f == $e->count(0);
                die("countT")  unless $t == $e->count(1);
                die("exclF")   unless !$ef == !$e->is_excluded(0);
                die("exclT")   unless !$et == !$e->is_excluded(1);
                die("expr")    unless $expr eq $e->expression();
            }
        }
    }
}
print "ok";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Differential MC/DC counts are ARRAY refs [tla, base, curr], and write_data
# must hand them back in that shape - exactly as count($sense) does - rather
# than flattening or numifying them.
run_test "MCDC_Expression::write_data differential count shape" '
use lcovutil;
my $blk = MCDC_Block->new(13);
$blk->insertExpr("f.c", 2, 0, 3, 0, "p||q", 0);
my $e = $blk->expr(2, 0);
$e->set(1, ["UNC", 1, 2]);
my ($f, $t, $ef, $et, $expr) = $e->write_data();
print "false=$f trueref=", (ref($t) eq "ARRAY" ? "yes" : "no"),
      " true=", (ref($t) eq "ARRAY" ?
                 join(",", map({ defined $_ ? $_ : "undef" } @$t)) : $t),
      " exclF=$ef exclT=$et expr=$expr\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# base and curr are independently optional in a differential count (an undef
# base means "not in the baseline"), and write_data must preserve each as undef
# rather than defaulting it to 0.
run_test "MCDC_Expression::write_data differential undef base/curr" '
use lcovutil;
foreach my $pair ([undef, 2], [1, undef], [undef, undef]) {
    my $blk = MCDC_Block->new(17);
    $blk->insertExpr("f.c", 2, 0, 3, 0, "p||q", 0);
    my $e = $blk->expr(2, 0);
    $e->set(1, ["UNC", $pair->[0], $pair->[1]]);
    my ($f, $t, $ef, $et, $expr) = $e->write_data();
    die("not a ref") unless ref($t) eq "ARRAY";
    print join(",", map({ defined $_ ? $_ : "undef" } @$t)), " f=$f\n";
    # and the batch result must match the scalar accessor element for element
    my $c = $e->count(1);
    die("count shape") unless ref($c) eq "ARRAY" && scalar(@$c) == scalar(@$t);
    for my $i (0 .. $#$t) {
        die("elem $i") unless (defined($t->[$i]) == defined($c->[$i])) &&
            (!defined($t->[$i]) || $t->[$i] eq $c->[$i]);
    }
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# keylist in scalar context
#
# The pure-Perl bodies are 'return keys(%h)', which yields the key COUNT in
# scalar context.  lcovutil.pm relies on that at four sites which test a map
# for emptiness via 'scalar($map->keylist())'; a list-only XSUB returns the
# last key instead (and undef when the map is empty), so the emptiness test
# reads the wrong thing - silently for a non-empty map, and with an
# uninitialized-value warning for an empty one.
# ==============================================================================

run_test "keylist scalar context is the count (all four containers)" '
use lcovutil;
my $md = MapData->new();
$md->replace($_, 1) foreach ("a", "b", "c");
my $cd = CountData->new("f.c", $CountData::SORTED);
$cd->append($_, 1) foreach (10, 20);
my $bd = BranchData->new();
foreach my $line (5, 6, 7, 8) {
    my $bb = BranchBlock->new();
    $bb->appendElement(BranchElement->new(0, 1));
    $bd->insertBlock($bb, $line);
}
my $mc = MCDC_Data->new();
foreach my $line (30, 31, 32, 33, 34) {
    my $blk = $mc->new_mcdc(undef, $line);
    $blk->insertExpr("f.c", 2, 1, 1, 0, "e", 0);
}
foreach my $t ([$md, 3], [$cd, 2], [$bd, 4], [$mc, 5]) {
    my ($obj, $want) = @$t;
    my $n = scalar($obj->keylist());
    my @l = $obj->keylist();
    die(ref($obj) . " scalar=$n want=$want")   unless $n == $want;
    die(ref($obj) . " list=" . scalar(@l))     unless scalar(@l) == $want;
    # numeric comparison against 0 - the emptiness test lcovutil.pm makes -
    #   must not warn nor be satisfied by a non-empty map
    die(ref($obj) . " nonempty test")          if 0 == scalar($obj->keylist());
}
# and the empty case, which is what produced the uninitialized-value warning
foreach my $empty (MapData->new(), CountData->new("f.c", $CountData::SORTED),
                   BranchData->new(), MCDC_Data->new()) {
    my $n = scalar($empty->keylist());
    die(ref($empty) . " empty not defined") unless defined($n);
    die(ref($empty) . " empty=$n")          unless 0 == $n;
}
print "ok";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_6' $LOCAL_COVERAGE
fi

exit $status
