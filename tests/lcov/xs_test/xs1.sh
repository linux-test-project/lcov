#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the coverage data
# classes support identical interfaces and produce identical results.
#
# xs1 of the former monolithic 'xs_test.sh' (see setup_common.sh).
# Covers: MapData; CountData; CountData non-fatal (ignored) error conditions.
#
# Split in two, so that each part runs in less than half of the per-test
# timeout under --coverage:  the fragments from
#   "CountData::union shared key 0 + nonzero increments hit"
# on are in xs10.sh.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs1.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs1.d
    exit 0
fi

WORKDIR=xs1.d
source ./setup_common.sh

status=0

# ==============================================================================
# MapData tests
# ==============================================================================

run_test "MapData::new + is_empty" '
use lcovutil;
my $m = MapData->new();
print $m->is_empty() ? "empty" : "not-empty";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData::append_if_unset (no overwrite)" '
use lcovutil;
my $m = MapData->new();
$m->append_if_unset("k", "v1");
$m->append_if_unset("k", "v2");
print $m->value("k");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData::replace" '
use lcovutil;
my $m = MapData->new();
$m->replace("k", "v1");
$m->replace("k", "v2");
print $m->value("k");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData::value (missing key)" '
use lcovutil;
my $m = MapData->new();
my $v = $m->value("nosuchkey");
print defined($v) ? "defined" : "undef";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData::mapped" '
use lcovutil;
my $m = MapData->new();
$m->replace("k", "v");
print $m->mapped("k"), " ", $m->mapped("other");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData::entries + keylist" '
use lcovutil;
my $m = MapData->new();
$m->replace("b", 2);
$m->replace("a", 1);
$m->replace("c", 3);
print $m->entries(), " ", join(",", sort $m->keylist());
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData::remove (unconditional)" '
use lcovutil;
my $m = MapData->new();
$m->replace("k", "v");
my $r = $m->remove("k");
print $r, " ", $m->entries();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData::remove (check_is_present, key absent)" '
use lcovutil;
my $m = MapData->new();
my $r = $m->remove("nosuchkey", 1);
print $r;
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData::is_empty after all removals" '
use lcovutil;
my $m = MapData->new();
$m->replace("a", 1);
$m->remove("a");
print $m->is_empty();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# CountData tests
# ==============================================================================

run_test "CountData::new + filename" '
use lcovutil;
my $c = CountData->new("src/foo.c");
print $c->filename();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "CountData::append new key" '
use lcovutil;
my $c = CountData->new("f");
my $ch = $c->append(10, 5);
print $ch, " ", $c->found(), " ", $c->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "CountData::append accumulate" '
use lcovutil;
my $c = CountData->new("f");
$c->append(10, 3);
$c->append(10, 4);
print $c->value(10), " ", $c->found(), " ", $c->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "CountData::append zero count (found not hit)" '
use lcovutil;
my $c = CountData->new("f");
my $ch = $c->append(5, 0);
print $ch, " ", $c->found(), " ", $c->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "CountData::append zero then nonzero (hit increments)" '
use lcovutil;
my $c = CountData->new("f");
$c->append(5, 0);
my $ch = $c->append(5, 2);
print $ch, " ", $c->found(), " ", $c->hit(), " ", $c->value(5);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "CountData::value missing key" '
use lcovutil;
my $c = CountData->new("f");
my $v = $c->value(99);
print defined($v) ? "defined" : "undef";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "CountData::remove" '
use lcovutil;
my $c = CountData->new("f");
$c->append(1, 5);
$c->append(2, 0);
$c->remove(1);
print $c->found(), " ", $c->hit();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "CountData::keylist + entries" '
use lcovutil;
my $c = CountData->new("f");
$c->append(3, 1);
$c->append(1, 2);
$c->append(2, 0);
print $c->entries(), " ", join(",", sort { $a <=> $b } $c->keylist());
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Under XS the line->count store is a vector kept sorted by line, not a hash,
# so insertion order is a correctness concern there in a way it is not for the
# pure-Perl hash: value() binary-searches, so an unsorted vector loses keys.  geninfo
# appends in increasing line order (the fast push_back path); these exercise
# the paths it does NOT take: strictly descending inserts, an update landing
# mid-vector, and inserts at the front and past the end.
run_test "CountData::append descending insertion order" '
use lcovutil;
my $c = CountData->new("f");
$c->append($_, $_ % 3) for reverse 1 .. 20;
$c->append(7, 5);      # update an existing key in the middle
$c->append(100, 1);    # insert past the end
$c->append(0, 0);      # insert before the front
my @k = sort { $a <=> $b } $c->keylist();
print "entries=", $c->entries(), " found=", $c->found(), " hit=", $c->hit(), "\n";
print join(",", map { "$_=" . $c->value($_) } @k);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "CountData::remove after out-of-order insertion" '
use lcovutil;
my $c = CountData->new("f");
$c->append($_, $_ % 2) for (9, 2, 7, 4, 1, 8, 3);
$c->remove(1);    # first key
$c->remove(9);    # last key
$c->remove(4);    # middle key
my @k = sort { $a <=> $b } $c->keylist();
print "found=", $c->found(), " hit=", $c->hit(), " entries=", $c->entries(), "\n";
print join(",", map { "$_=" . $c->value($_) } @k);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# NOTE: the coverage objects are deliberately NOT named $a/$b here -- those are
# the sort comparator globals, and shadowing them with a lexical makes
# sort { $a <=> $b } compare the objects instead of the keys.
run_test "CountData::union of out-of-order operands (interleaved keys)" '
use lcovutil;
my $ca = CountData->new("a");
$ca->append($_, 1) for (10, 3, 7, 1, 9);
my $cb = CountData->new("b");
$cb->append($_, 2) for (8, 3, 12, 1);
$ca->union($cb);
my @k = sort { $a <=> $b } $ca->keylist();
print "found=", $ca->found(), " hit=", $ca->hit(), "\n";
print join(",", map { "$_=" . $ca->value($_) } @k);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_1' $LOCAL_COVERAGE
fi

exit $status
