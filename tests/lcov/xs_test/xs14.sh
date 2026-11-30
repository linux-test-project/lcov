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
# xs14:  the fragments of xs6.sh from
#   "_checkCounts passes on consistent data (all three containers)"
# on - split off so that each part runs in less than half of the per-test
# timeout under --coverage.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs14.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs14.d
    exit 0
fi

WORKDIR=xs14.d
source ./setup_common.sh

status=0

# ==============================================================================
# _checkCounts - the always-on oracle
#
# 'TraceInfo::check_data' calls these on every '.info' read, so they are a live
# assertion that the incrementally-maintained found/hit still equal a full walk
# of the data - not a debug aid.  Both halves need coverage:  agreement on
# honest data (the path every read takes), and a die when the cache is
# deliberately corrupted (the path that catches a broken alias).
# ==============================================================================

run_test "_checkCounts passes on consistent data (all three containers)" '
use lcovutil;
my $cd = CountData->new("f.c", $CountData::SORTED);
$cd->append(10, 3);
$cd->append(11, 0);
$cd->append(10, 2);
$cd->remove(11);
$cd->_checkCounts();
my $bd = BranchData->new();
foreach my $line (5, 6) {
    my $bb = BranchBlock->new();
    $bb->appendElement(BranchElement->new(0, 1));
    $bb->appendElement(BranchElement->new(1, "-"));
    $bd->insertBlock($bb, $line);
}
# insertBlock deliberately leaves the cache alone - the reader inserts every
#   block for a section and then calls updateCounts once - so the totals only
#   become checkable after that.  'remove' is incremental, so it is exercised
#   after the recompute.
$bd->updateCounts();
$bd->remove(6);
$bd->_checkCounts();
my $mc = MCDC_Data->new();
my $blk = $mc->new_mcdc(undef, 20);
$blk->insertExpr("f.c", 2, 1, 5, 0, "a&&b", 0);
$blk->insertExpr("f.c", 2, 0, 0, 0, "a&&b", 0);
$mc->close_mcdcBlock($blk);
$mc->_checkCounts();
print "cd=", join(",", $cd->get_found_and_hit()),
      " bd=", join(",", $bd->get_found_and_hit()),
      " mc=", join(",", $mc->get_found_and_hit()), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Now desynchronize the cache and confirm each _checkCounts notices.  Under XS
# the C++ object is the only copy of the totals, so they can only be driven
# apart through a mutator; the message text is compared after stripping the
# source location.
#
# For CountData that mutator is remove($key, $check, $retainElement=1), which
# subtracts the key from found/hit but leaves the entry in the map - i.e. the
# cache says one fewer line than a walk of the data finds.
run_error_test "CountData::_checkCounts detects a corrupted cache" '
use lcovutil;
my $cd = CountData->new("f.c", $CountData::SORTED);
$cd->append(10, 3);
$cd->append(11, 1);
$cd->remove(10, undef, 1);
$cd->_checkCounts();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchData::_checkCounts detects a corrupted cache" '
use lcovutil;
my $bd = BranchData->new();
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new(0, 1));
$bd->insertBlock($bb, 5);
$bd->updateCounts();
$bd->adjust_counts(3, 0);
$bd->_checkCounts();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "MCDC_Data::_checkCounts detects a corrupted cache" '
use lcovutil;
my $mc = MCDC_Data->new();
my $blk = $mc->new_mcdc(undef, 20);
$blk->insertExpr("f.c", 2, 1, 5, 0, "a&&b", 0);
$mc->close_mcdcBlock($blk);
$mc->adjust_counts(0, 2);
$mc->_checkCounts();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# MCDC_Block::incompatible_group
#
# 'incompatible_group' is the gate MCDC_Data::union/intersect use to decide whether
# two blocks recorded for the same line describe the same decisions and may
# therefore be merged.  Two things make it easy to get wrong in opposite
# directions:  comparing group COUNTS or group SIZES rejects blocks that merely
# carry an extra group and accepts blocks whose shared expressions differ
# outright, while comparing expression text index-wise walks off the end of a
# shorter shared group.  Each case below is one cell of that matrix.
# ==============================================================================

# A group size present in only one block is not a conflict - merge() copies
# such a group in wholesale - so these must be compatible regardless of which
# side carries the extra group.
run_test "MCDC_Block::incompatible_group extra group in argument" '
use lcovutil;
my $a = MCDC_Block->new(10);
$a->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$a->insertExpr("f.c", 2, 1, 1, 1, "b", 0);
my $b = MCDC_Block->new(10);
$b->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$b->insertExpr("f.c", 2, 1, 1, 1, "b", 0);
$b->insertExpr("f.c", 3, 1, 1, 0, "p", 0);
$b->insertExpr("f.c", 3, 1, 1, 1, "q", 0);
$b->insertExpr("f.c", 3, 1, 1, 2, "r", 0);
print $a->incompatible_group($b) // "none";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block::incompatible_group extra group in self" '
use lcovutil;
my $a = MCDC_Block->new(10);
$a->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$a->insertExpr("f.c", 2, 1, 1, 1, "b", 0);
$a->insertExpr("f.c", 3, 1, 1, 0, "p", 0);
$a->insertExpr("f.c", 3, 1, 1, 1, "q", 0);
$a->insertExpr("f.c", 3, 1, 1, 2, "r", 0);
my $b = MCDC_Block->new(10);
$b->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$b->insertExpr("f.c", 2, 1, 1, 1, "b", 0);
print $a->incompatible_group($b) // "none";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Same line, same group size, DIFFERENT expression text:  the two files are
# describing different decisions, so merging would attribute counts to the
# wrong expression.  A size-only comparison would call these compatible.
run_test "MCDC_Block::incompatible_group differing expression text" '
use lcovutil;
my $a = MCDC_Block->new(10);
$a->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$a->insertExpr("f.c", 2, 1, 1, 1, "b", 0);
my $b = MCDC_Block->new(10);
$b->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$b->insertExpr("f.c", 2, 1, 1, 1, "c", 0);
print $a->incompatible_group($b) // "none";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# A SHARED group of unequal length is incompatible:  merge() walks the two
# lists index-wise, so the longer side has expressions with nothing to merge
# against.  Pure Perl used to index off the end of the shorter list and die
# in expression() on undef.  Both orderings are checked.
run_test "MCDC_Block::incompatible_group shared group shorter in argument" '
use lcovutil;
my $a = MCDC_Block->new(10);
$a->insertExpr("f.c", 2, 1, 1, 0, "aa", 0);
$a->insertExpr("f.c", 2, 1, 1, 1, "bb", 0);
my $b = MCDC_Block->new(10);
$b->insertExpr("f.c", 2, 1, 1, 0, "aa", 0);
print $a->incompatible_group($b) // "none";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Block::incompatible_group shared group longer in argument" '
use lcovutil;
my $a = MCDC_Block->new(10);
$a->insertExpr("f.c", 2, 1, 1, 0, "aa", 0);
my $b = MCDC_Block->new(10);
$b->insertExpr("f.c", 2, 1, 1, 0, "aa", 0);
$b->insertExpr("f.c", 2, 1, 1, 1, "bb", 0);
print $a->incompatible_group($b) // "none";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Of several groups which differ, the one written at the lowest line is named
run_test "MCDC_Block::incompatible_group lowest location" '
use lcovutil;
my $a = MCDC_Block->new(10);
my $b = MCDC_Block->new(10);
foreach my $g (["2", "a", "a"], ["3^2", "p", "x"], ["2^1", "q", "y"]) {
    my ($key, $mine, $yours) = @$g;
    $a->insertExpr("f.c", $key, 1, 1, 0, $mine, 0);
    $b->insertExpr("f.c", $key, 1, 1, 0, $yours, 0);
}
print $a->incompatible_group($b) // "none";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# MCDC_Data::union / ::intersect incompatible-record gate
#
# The XS union/intersect replace the pure-Perl subs wholesale, and they used to
# omit the incompatible_group() check those subs perform - so XS silently merged
# MC/DC records that pure Perl rejects with ERROR_INCONSISTENT_DATA.  With the
# error ignored, both the warning text and the surviving (unmerged) counts are
# compared.
# ==============================================================================

run_test "MCDC_Data::union rejects an incompatible record" '
use lcovutil;
lcovutil::parse_ignore_errors("inconsistent");
sub blk {
    my ($line, @e) = @_;
    my $b = MCDC_Block->new($line);
    my $i = 0;
    foreach my $x (@e) {
        $b->insertExpr("f.c", scalar(@e), 1, 1, $i, $x, 0);
        $b->insertExpr("f.c", scalar(@e), 0, 1, $i, $x, 0);
        ++$i;
    }
    return $b;
}
my $x = MCDC_Data->new();
$x->append_mcdc(blk(10, "a", "b"), "f.c");
my $y = MCDC_Data->new();
$y->append_mcdc(blk(10, "p", "q"), "f.c");
my $changed = $x->union($y, "f.c");
# counts unchanged and expressions still mine:  nothing was merged
print "changed=$changed f/h=", join(",", $x->get_found_and_hit()),
      " expr=", $x->value(10)->expr(2, 0)->expression(),
      " cnt=", $x->value(10)->expr(2, 0)->count(1), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::intersect rejects an incompatible record" '
use lcovutil;
lcovutil::parse_ignore_errors("inconsistent");
sub blk {
    my ($line, @e) = @_;
    my $b = MCDC_Block->new($line);
    my $i = 0;
    foreach my $x (@e) {
        $b->insertExpr("f.c", scalar(@e), 1, 1, $i, $x, 0);
        $b->insertExpr("f.c", scalar(@e), 0, 1, $i, $x, 0);
        ++$i;
    }
    return $b;
}
my $x = MCDC_Data->new();
$x->append_mcdc(blk(10, "a", "b"), "f.c");
my $y = MCDC_Data->new();
$y->append_mcdc(blk(10, "p", "q"), "f.c");
my $changed = $x->intersect($y, "f.c");
print "changed=$changed f/h=", join(",", $x->get_found_and_hit()),
      " expr=", $x->value(10)->expr(2, 0)->expression(),
      " cnt=", $x->value(10)->expr(2, 0)->count(1), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# A shared group of unequal length reaches the same gate.  This case used to
# make pure Perl die inside incompatible_group (and, with that fixed but the XS gate
# still missing, made XS merge where pure Perl warns).
run_test "MCDC_Data::union rejects a short shared group" '
use lcovutil;
lcovutil::parse_ignore_errors("inconsistent");
my $x = MCDC_Data->new();
my $bx = MCDC_Block->new(10);
$bx->insertExpr("f.c", 2, 1, 1, 0, "aa", 0);
$bx->insertExpr("f.c", 2, 1, 1, 1, "bb", 0);
$x->append_mcdc($bx, "f.c");
my $y = MCDC_Data->new();
my $by = MCDC_Block->new(10);
$by->insertExpr("f.c", 2, 1, 1, 0, "aa", 0);
$y->append_mcdc($by, "f.c");
print "changed=", $x->union($y, "f.c"),
      " f/h=", join(",", $x->get_found_and_hit()),
      " cnt=", $x->value(10)->expr(2, 0)->count(1), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# A merely-extra group IS compatible, so union must merge it in and pick up the
# new group's coverpoints.
run_test "MCDC_Data::union merges a compatible extra group" '
use lcovutil;
my $x = MCDC_Data->new();
my $bx = MCDC_Block->new(10);
$bx->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$bx->insertExpr("f.c", 2, 1, 1, 1, "b", 0);
$x->append_mcdc($bx, "f.c");
my $y = MCDC_Data->new();
my $by = MCDC_Block->new(10);
$by->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$by->insertExpr("f.c", 2, 1, 1, 1, "b", 0);
$by->insertExpr("f.c", 3, 1, 1, 0, "p", 0);
$by->insertExpr("f.c", 3, 1, 1, 1, "q", 0);
$by->insertExpr("f.c", 3, 1, 1, 2, "r", 0);
$x->append_mcdc($by, "f.c");
$x->_checkCounts();
print "f/h=", join(",", $x->get_found_and_hit()),
      " groups=", $x->value(10)->num_groups(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# MCDC_Block group storage
#
# Almost every MC/DC line carries exactly ONE group - one decision per line - so
# the XS side keeps that group inline and only allocates a map when a second
# group size turns up.  Pure Perl is a hash either way, so the two agree only if
# the transition is invisible:  a group added before the second one must keep its
# expressions, still accept new ones afterwards, and an MCDC_Expression already
# handed out to Perl must still refer to the same expression once the block has
# grown.  That last one is the case a reference-invalidating implementation would
# pass every other test and then corrupt data on.
# ==============================================================================

run_test "MCDC_Block second group size keeps the first group intact" '
use lcovutil;
my $blk = MCDC_Block->new(10);
$blk->insertExpr("f.c", 3, 0, 5, 0, "a", 0);
$blk->insertExpr("f.c", 3, 1, 7, 1, "b", 0);
# an expression handed to Perl BEFORE the block grows a second group
my $held = $blk->expr(3, 1);
print "one: groups=", $blk->num_groups(),
      " sizes=", join(",", map { defined($blk->expressions($_)) ?
                                 "$_:" . scalar(@{$blk->expressions($_)}) : ()
                              } 1 .. 4), "\n";
$blk->insertExpr("f.c", 2, 0, 9, 0, "x", 0);
$blk->insertExpr("f.c", 2, 1, 0, 1, "y", 0);
print "two: groups=", $blk->num_groups(),
      " sizes=", join(",", map { defined($blk->expressions($_)) ?
                                 "$_:" . scalar(@{$blk->expressions($_)}) : ()
                              } 1 .. 4), "\n";
print "held: ", $held->expression(), " gs=", $held->groupSize(),
      " idx=", $held->index(), " f=", $held->count(0),
      " t=", $held->count(1), "\n";
# the pre-existing group must still accept expressions after the promotion
$blk->insertExpr("f.c", 3, 0, 4, 2, "c", 0);
print "after append: ", join(" ", map { $_->expression() . "=" .
                                        $_->count(0) . "/" . $_->count(1) }
                             @{$blk->expressions(3)}), "\n";
print "totals=", join("/", $blk->totals()), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# merge() is the other way a block gains a group:  a block which has one group
# must end up with both, and the copied group must be a COPY - mutating the
# source afterwards must not change the merged result.
run_test "MCDC_Block::merge copies a group into a one-group block" '
use lcovutil;
my $mine = MCDC_Block->new(10);
$mine->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
$mine->insertExpr("f.c", 2, 1, 2, 1, "b", 0);
my $yours = MCDC_Block->new(10);
# the shared group must be the same length as mine -- an unequal shared group is
# the incompatible record the union/intersect gate above rejects
$yours->insertExpr("f.c", 2, 0, 3, 0, "a", 0);
$yours->insertExpr("f.c", 2, 1, 4, 1, "b", 0);
$yours->insertExpr("f.c", 3, 0, 5, 0, "p", 0);
print "changed=", $mine->merge($yours, "f.c"),
      " groups=", $mine->num_groups(), "\n";
# mutate the source group after the merge:  my copy must not follow
$yours->insertExpr("f.c", 3, 0, 100, 1, "p", 0);
print "mine: ", join(" ", map { my $s = $_;
                                $s . "[" .
                                join(",", map { $_->expression() . "=" .
                                                $_->count(0) . "/" .
                                                $_->count(1) }
                                     @{$mine->expressions($s)}) . "]" }
                     sort { $a <=> $b } (2, 3)), "\n";
print "totals=", join("/", $mine->totals()), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# remove() without the 'check' flag
#
# Pure Perl dies ("<line> not found") when asked to remove a key it does not
# have:  the caller is asserting the key is present, so an absent key is a caller
# bug and must not be reported as a successful removal (or as "nothing removed").
# The XS side must propagate the C++ exception rather than swallowing it in a bare
# catch(...).  With the check flag an absent key is simply 0.
# ==============================================================================

run_error_test "BranchData::remove dies on an absent line" '
use lcovutil;
my $bd = BranchData->new();
$bd->remove(99);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "MCDC_Data::remove dies on an absent line" '
use lcovutil;
my $md = MCDC_Data->new();
$md->remove(99);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "remove with check flag tolerates an absent line" '
use lcovutil;
my $bd = BranchData->new();
my $md = MCDC_Data->new();
my $mp = MapData->new();
print "bd=", ($bd->remove(99, 1) ? 1 : 0),
      " md=", ($md->remove(99, 1) ? 1 : 0),
      " mp=", ($mp->remove("nosuchkey", 1) ? 1 : 0), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Removing a line that IS present must still subtract its totals and report
# success - i.e. the added absent-key throw did not disturb the normal path.
run_test "MCDC_Data::remove present line adjusts totals" '
use lcovutil;
my $md = MCDC_Data->new();
my $b = MCDC_Block->new(7);
$b->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$b->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
$md->append_mcdc($b, "f.c");
print "before=", join(",", $md->get_found_and_hit());
my $rc = $md->remove(7);
print " rc=", ($rc ? 1 : 0), " after=", join(",", $md->get_found_and_hit()),
      " value=", (defined($md->value(7)) ? "exists" : "gone"), "\n";
$md->_checkCounts();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# MCDC_Data::append_mcdc
#
# Two requirements, both easy to miss.  The totals update must be incremental:
# adding the whole appended block's totals when merging into a line the container
# already had double-counts every shared expression and drives FOUND/HIT above
# the truth, which then makes _checkCounts die.  And the block must be COPIED, not
# stored by reference, or mutating the caller's block after the append silently
# changes the recorded data.  These tests pin both down for both backends.
# ==============================================================================

run_test "MCDC_Data::append_mcdc twice on one line does not double-count" '
use lcovutil;
sub blk {
    my $b = MCDC_Block->new(10);
    $b->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
    $b->insertExpr("f.c", 2, 0, 1, 0, "a", 0);
    $b->insertExpr("f.c", 2, 1, 1, 1, "b", 0);
    $b->insertExpr("f.c", 2, 0, 1, 1, "b", 0);
    return $b;
}
my $d = MCDC_Data->new();
$d->append_mcdc(blk(), "f.c");
print "first=", join(",", $d->get_found_and_hit());
$d->append_mcdc(blk(), "f.c");
print " second=", join(",", $d->get_found_and_hit()), "\n";
# the cached totals must still match a full walk of the data
$d->_checkCounts();
# ... and the counts themselves must have accumulated
print "count=", $d->value(10)->expr(2, 0)->count(1), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MCDC_Data::append_mcdc stores a copy, not an alias" '
use lcovutil;
my $d = MCDC_Data->new();
my $src = MCDC_Block->new(20);
$src->insertExpr("f.c", 2, 1, 1, 0, "p", 0);
$src->insertExpr("f.c", 2, 0, 1, 0, "p", 0);
$d->append_mcdc($src, "f.c");
# mutating the source afterwards must not touch what we recorded
$src->insertExpr("f.c", 2, 1, 99, 0, "p", 0);
print "stored=", $d->value(20)->expr(2, 0)->count(1),
      " f/h=", join(",", $d->get_found_and_hit()), "\n";
$d->_checkCounts();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# MCDC_Expression::set with an undefined count
#
# geninfo passes undef for "no count supplied, only the excluded flag matters".
# Pure Perl fell through to a numeric comparison against undef and emitted an
# "uninitialized value" warning that XS (which tests SvOK first) did not.
# ==============================================================================

run_test "insertExpr undef count on an existing slot is quiet" '
use lcovutil;
use warnings;
my $b = MCDC_Block->new(40);
$b->insertExpr("f.c", 2, 1, 1, 0, "a", 0);
$b->insertExpr("f.c", 2, 1, 1, 1, "b", 0);
# undef count, no excluded flag:  nothing changes, and no warning
$b->insertExpr("f.c", 2, 1, undef, 0, "a", 0);
print "count=", $b->expr(2, 0)->count(1);
# undef count with the excluded flag set:  only excluded changes
$b->insertExpr("f.c", 2, 1, undef, 1, "b", 1);
print " excl=", ($b->expr(2, 1)->is_excluded(1) ? 1 : 0),
      " cnt=", $b->expr(2, 1)->count(1), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# XS argument validation.
#
# Every XS accessor reaches its C++ object through an sv_to_<type>() helper that
# checks the invocant is a reference whose referent is an IV before treating that
# IV as a pointer.  Without those checks a class-method style call
# (Type::method($not_an_object)) would dereference a string or a small integer as
# a C++ object -- a segfault, not an error message.  There is nothing to compare
# against in pure Perl (a blessed arrayref just yields Perl's own "not an ARRAY
# reference" error), so these run under XS only; see run_xs_only_test.
#
# One case per distinct helper, each in both of its two failure modes:
#   - invocant is not a reference at all
#   - invocant is a reference, but its referent is not an IV
# plus the NULL-wrapper checks for MCDC_Block, which are reached with a
# reference to the integer 0.
# ==============================================================================

run_xs_only_test "XS accessors croak on a non-object invocant" '
use lcovutil;
my $str  = "notanIV";
my $zero = 0;
my @cases = (
    [ "MapData not a ref",         sub { MapData::value("x", "k") } ],
    [ "MapData not an IV",         sub { MapData::value(\$str, "k") } ],
    [ "CountData not a ref",       sub { CountData::value("x", 1) } ],
    [ "CountData not an IV",       sub { CountData::value(\$str, 1) } ],
    [ "BranchElement not a ref",   sub { BranchElement::count("x") } ],
    [ "BranchElement not an IV",   sub { BranchElement::count(\$str) } ],
    [ "BranchBlock not a ref",     sub { BranchBlock::idx("x") } ],
    [ "BranchBlock not an IV",     sub { BranchBlock::idx(\$str) } ],
    [ "BranchLocation not a ref",  sub { BranchLocation::line("x") } ],
    [ "BranchLocation not an IV",  sub { BranchLocation::line(\$str) } ],
    [ "BranchData not a ref",      sub { BranchData::found("x") } ],
    [ "BranchData not an IV",      sub { BranchData::found(\$str) } ],
    [ "MCDC_Block not a ref",      sub { MCDC_Block::line("x") } ],
    [ "MCDC_Block not an IV",      sub { MCDC_Block::line(\$str) } ],
    [ "MCDC_Data not a ref",       sub { MCDC_Data::found("x") } ],
    [ "MCDC_Data not an IV",       sub { MCDC_Data::found(\$str) } ],
    [ "MCDC_Expression not a ref", sub { MCDC_Expression::count("x", 0) } ],
    [ "MCDC_Expression not an IV", sub { MCDC_Expression::count(\$str, 0) } ],
    # groups() validates self itself (its own messages) before sv_to_mcdcblock
    [ "groups not a ref",          sub { MCDC_Block::groups("x") } ],
    [ "groups not an IV",          sub { MCDC_Block::groups(\$str) } ],
    # a ref to 0 passes both ref/IV checks and lands on the NULL-wrapper checks
    [ "groups NULL wrapper",       sub { MCDC_Block::groups(\$zero) } ],
    [ "insertExpr NULL wrapper",
      sub { MCDC_Block::insertExpr(\$zero, "f.c", 2, 0, 1, 0, "a") } ],
);
my $failed = 0;
for my $c (@cases) {
    my ($label, $code) = @$c;
    if (eval { $code->(); 1 }) {
        print "NOT REJECTED: $label\n";
        ++$failed;
    }
}
print $failed ? "FAILED $failed\n" : "all rejected\n";
exit($failed ? 1 : 0);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }


if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_14' $LOCAL_COVERAGE
fi

exit $status
