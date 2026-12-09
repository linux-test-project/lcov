#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the coverage data
# classes support identical interfaces and produce identical results.
#
# xs2 of the former monolithic 'xs_test.sh' (see setup_common.sh).
# Covers: CountData fatal error conditions; Storable freeze/thaw and
# store/retrieve round-trips; BranchElement; BranchBlock.
#
# xs15:  the fragments of xs2.sh from
#   "BranchElement::merge basic accumulation"
# on - split off so that each part runs in less than half of the per-test
# timeout under --coverage.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs15.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs15.d
    exit 0
fi

WORKDIR=xs15.d
source ./setup_common.sh

status=0

run_test "BranchElement::merge basic accumulation" '
use lcovutil;
my $a = BranchElement->new("1", 3);
my $b = BranchElement->new("1", 4);
my $changed = $a->merge($b, "f.c", 10);
print $changed, " ", $a->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::merge dash + value" '
use lcovutil;
my $a = BranchElement->new("1", "-");
my $b = BranchElement->new("1", 5);
my $changed = $a->merge($b, "f.c", 1);
print $changed, " ", $a->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::merge value + dash (no change)" '
use lcovutil;
my $a = BranchElement->new("1", 3);
my $b = BranchElement->new("1", "-");
my $changed = $a->merge($b, "f.c", 1);
print $changed, " ", $a->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Merging a differential element (that) into a non-differential one (self)
# must NOT make self differential: pure-Perl BranchElement::merge never copies
# tla/base/curr.  merge/union/intersect only run on RAW coverage during load;
# differential data is attached later (genhtml cloneBlock/set_differential) on
# freshly built blocks that are not re-merged.  Guards BranchData.cpp:139.
run_test "BranchElement::merge does not copy differential from that" '
use lcovutil;
my $a = BranchElement->new(0, 5);
my $b = BranchElement->new(0, 3);
$b->set_differential("UNC", 1, 2);
my $changed = $a->merge($b, "f.c", 10);
print "isDiff=", ($a->isDifferential ? 1 : 0), " count=", $a->count(),
      " changed=$changed";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement format error (non-numeric taken, ignored)" '
use lcovutil;
lcovutil::parse_ignore_errors("format");
my $b = BranchElement->new("1", "notanumber");
print "taken=", $b->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# A reference as TAKEN is the only way into the looks_like_number() arm of the
# shared TAKEN validation: undef returns early, a string (SvPOK) or a tied
# scalar (SvMAGICAL) goes down the grok_number() path, and an IV/NV already IS a
# number.  The stringification is overloaded so the reported value is stable
# across the two runs -- a plain ref would print its address, which differs.
run_test "BranchElement format error (reference taken, ignored)" '
use lcovutil;
package StableRef;
use overload q{""} => sub { "notanumber" }, fallback => 1;
package main;
lcovutil::parse_ignore_errors("format");
my $b = BranchElement->new("1", bless({}, "StableRef"));
print "taken=", $b->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# A negative branch ID.  No .info file contains one, but a Perl caller can pass
# one, and it is the only route to the sign-emitting arm of the integer-to-text
# conversion in the XS layer (an ID given as an IV rather than as a string skips
# SvPV entirely).  Passing the matching expr text also drives the
# "expr eq id" comparison against that conversion.
run_test "BranchElement negative integer id" '
use lcovutil;
my $b = BranchElement->new(-3, 5, "-3");
print "id=", $b->id(), " count=", $b->count(), " expr=[", $b->expr(), "]";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement negative error (ignored)" '
use lcovutil;
lcovutil::parse_ignore_errors("negative");
my $b = BranchElement->new("1", -5);
print "taken=", $b->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement excessive error (ignored, value kept)" '
use lcovutil;
$lcovutil::excessive_count_threshold = 100;
lcovutil::parse_ignore_errors("excessive");
my $b = BranchElement->new("1", 9999);
print "taken=", $b->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement Storable dclone" '
use lcovutil;
use Storable qw(dclone);
my $b = BranchElement->new("1", 7, "x>0");
my $c = dclone($b);
$c->merge(BranchElement->new("1", 3), "f.c", 1);
print ref($c), " ", $b->count(), " ", $c->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# BranchBlock tests
# ==============================================================================

run_test "BranchBlock::new + empty" '
use lcovutil;
my $bb = BranchBlock->new();
print ref($bb), " empty=", ($bb->empty() ? 1 : 0);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock::appendElement + signature + elements" '
use lcovutil;
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 3));
$bb->appendElement(BranchElement->new("2", 0));
print($bb->empty() ? 1 : 0), " ", $bb->signature(), " ", scalar(@{$bb->elements()});
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# appendNew builds the element in place instead of taking a finished one.
# TraceFile::_read_info is its only production caller, and in an XS process the
# XSUB shadows the pure-Perl sub, so neither implementation is reachable from
# the other; calling it directly is what covers both.
run_test "BranchBlock::appendNew + signature + elements" '
use lcovutil;
my $bb = BranchBlock->new();
$bb->appendNew(7, 3, "a>0", 0, 0);
$bb->appendNew(8, 0, "b>0", 1, 0);
$bb->appendNew(9, "-", "c>0", 2, 1);
my @e = @{$bb->elements()};
print $bb->signature(), " ", scalar(@e),
      " ids=", join(",", map { $_->id() } @e),
      " counts=", join(",", map { $_->count() } @e),
      " excl=", join(",", map { $_->is_excluded() ? 1 : 0 } @e);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# code() is the signature, and the offset of the line the block is written at
#   when that is not its location's own line.  BranchLocation calls it from
#   the pure-Perl side only:  the C++ BranchLocation reads the code itself
run_test "BranchBlock::setLocationOffset + locationOffset + code" '
use lcovutil;
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 3));
$bb->appendElement(BranchElement->new("2", 0));
my $sig = $bb->signature();
die("code at the location: " . $bb->code()) unless $bb->code() eq $sig;
$bb->setLocationOffset(-5);
die("code at -5: " . $bb->code()) unless $bb->code() eq "$sig^-5";
$bb->setLocationOffset(0);
die("code back at 0: " . $bb->code()) unless $bb->code() eq $sig;
$bb->setLocationOffset(127);
print $bb->locationOffset(), " ", $bb->code();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock::setIdx + idx" '
use lcovutil;
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 1));
$bb->setIdx(42);
print $bb->idx();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock::getElement" '
use lcovutil;
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 5));
$bb->appendElement(BranchElement->new("2", 0));
print $bb->getElement(0)->id(), " ", $bb->getElement(1)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock::merge" '
use lcovutil;
my $a = BranchBlock->new();
$a->appendElement(BranchElement->new("1", 3));
$a->appendElement(BranchElement->new("2", 0));
my $b = BranchBlock->new();
$b->appendElement(BranchElement->new("1", 2));
$b->appendElement(BranchElement->new("2", 4));
my $changed = $a->merge($b, "f.c", 10);
print $changed, " ", $a->getElement(0)->count(), " ", $a->getElement(1)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Merging blocks whose element count / signature differ is fatal.  The XS path
# throws a C++ std::runtime_error internally; the merge XSUB must convert it to
# a Perl die (croak) rather than letting it escape to terminate()/abort, so it
# matches the pure-Perl die("expected identical block").
run_error_test "BranchBlock::merge non-identical dies" '
use lcovutil;
my $a = BranchBlock->new();
$a->appendElement(BranchElement->new(0, 5, "e", 0));
my $b = BranchBlock->new();
$b->appendElement(BranchElement->new(0, 5, "e", 0));
$b->appendElement(BranchElement->new(1, 5, "e", 0));
$a->merge($b, "f.c", 10);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchBlock Storable dclone independence" '
use lcovutil;
use Storable qw(dclone);
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 10));
my $cc = dclone($bb);
$cc->getElement(0)->merge(BranchElement->new("1", 5), "f.c", 1);
print $bb->getElement(0)->count(), " ", $cc->getElement(0)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }


if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_15' $LOCAL_COVERAGE
fi

exit $status
