#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the coverage data
# classes support identical interfaces and produce identical results.
#
# xs2 of the former monolithic 'xs_test.sh' (see setup_common.sh).
# Covers: CountData fatal error conditions; Storable freeze/thaw and
# store/retrieve round-trips; BranchElement; BranchBlock.
#
# The fragments from "BranchElement::merge basic accumulation" on are in
#   xs15.sh.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs2.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs2.d
    exit 0
fi

WORKDIR=xs2.d
source ./setup_common.sh

status=0


# --- fatal errors: process dies with matching message ---

run_error_test "CountData::append FORMAT error (fatal)" '
use lcovutil;
my $c = CountData->new("src/foo.c");
$c->append(42, "notanumber");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "CountData::append NEGATIVE error (fatal)" '
use lcovutil;
my $c = CountData->new("src/foo.c");
$c->append(7, -3);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "CountData::append EXCESSIVE_COUNT error (fatal)" '
use lcovutil;
$lcovutil::excessive_count_threshold = 100;
my $c = CountData->new("src/foo.c");
$c->append(99, 9999);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "CountData::remove missing key (fatal)" '
use lcovutil;
my $c = CountData->new("src/foo.c");
$c->remove(99);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# Storable freeze/thaw round-trip
# ==============================================================================

run_test "CountData Storable freeze/thaw" '
use lcovutil;
use Storable qw(freeze thaw);
my $c = CountData->new("s.c", 0);
$c->append(10, 5);
$c->append(20, 0);
$c->append(30, 3);
my $r = thaw(freeze($c));
print ref($r), " ", $r->filename(), " ", $r->found(), " ", $r->hit(),
      " ", $r->value(10), " ", $r->value(20), " ", $r->value(30);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData Storable freeze/thaw" '
use lcovutil;
use Storable qw(freeze thaw);
my $m = MapData->new();
$m->replace("x", "hello");
$m->replace("y", 42);
my $r = thaw(freeze($m));
print ref($r), " ", $r->value("x"), " ", $r->value("y"), " ", $r->entries();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "CountData dclone independence" '
use lcovutil;
use Storable qw(dclone);
my $c = CountData->new("f");
$c->append(1, 3);
my $d = dclone($c);
$d->append(1, 10);
print $c->value(1), " ", $d->value(1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "MapData dclone independence" '
use lcovutil;
use Storable qw(dclone);
my $m = MapData->new();
$m->replace("k", "orig");
my $d = dclone($m);
$d->replace("k", "copy");
print $m->value("k"), " ", $d->value("k");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# Storable store/retrieve round-trip (same-mode)
# ==============================================================================

TMPFILE=$(mktemp /tmp/xs_test_XXXXXX.dat)
trap "rm -f $TMPFILE" EXIT

STORABLE_STORE_CODE='
use lcovutil;
use Storable qw(store);
my $c = CountData->new("stored.c");
$c->append(1, 7);
$c->append(2, 0);
store($c, $ARGV[0]);
'

STORABLE_RETRIEVE_CODE='
use lcovutil;
use Storable qw(retrieve);
my $c = retrieve($ARGV[0]);
print ref($c), " ", $c->filename(), " ", $c->found(), " ", $c->hit(),
      " ", $c->value(1), " ", $c->value(2);
'

# XS store + retrieve
perl -I"$LCOV_HOME_PARENT/lib" -e "$STORABLE_STORE_CODE" -- "$TMPFILE" 2>/dev/null
if [ $? -ne 0 ] ; then
    echo "FAIL [store/XS]"
    status=1
    [ $KEEP_GOING == 0 ] && exit 1
fi

xs_ret=$(perl -I"$LCOV_HOME_PARENT/lib" -e "$STORABLE_RETRIEVE_CODE" -- "$TMPFILE" 2>/dev/null)
expected="CountData stored.c 2 1 7 0"
if [ "$xs_ret" != "$expected" ] ; then
    echo "FAIL [retrieve/XS]: got='$xs_ret' want='$expected'"
    status=1
    [ $KEEP_GOING == 0 ] && exit 1
fi

# PurePerl store + retrieve
LCOV_PURE_PERL=1 perl -I"$LCOV_HOME_PARENT/lib" -e "$STORABLE_STORE_CODE" -- "$TMPFILE" 2>/dev/null
if [ $? -ne 0 ] ; then
    echo "FAIL [store/PurePerl]"
    status=1
    [ $KEEP_GOING == 0 ] && exit 1
fi

pp_ret=$(LCOV_PURE_PERL=1 perl -I"$LCOV_HOME_PARENT/lib" -e "$STORABLE_RETRIEVE_CODE" -- "$TMPFILE" 2>/dev/null)
if [ "$pp_ret" != "$expected" ] ; then
    echo "FAIL [retrieve/PurePerl]: got='$pp_ret' want='$expected'"
    status=1
    [ $KEEP_GOING == 0 ] && exit 1
fi

# ==============================================================================
# BranchElement tests
# ==============================================================================

run_test "BranchElement::new basic" '
use lcovutil;
my $b = BranchElement->new("1", 5);
print ref($b), " ", $b->id(), " ", $b->count(), " ", $b->isTaken();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::new not-taken dash" '
use lcovutil;
my $b = BranchElement->new("2", "-");
print($b->isTaken() ? 1 : 0), " ", $b->count(), " ", $b->data();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::new zero taken" '
use lcovutil;
my $b = BranchElement->new("0", 0);
print($b->isTaken() ? 1 : 0), " ", $b->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::new with expr same as id" '
use lcovutil;
my $b = BranchElement->new("myid", 3, "myid");
my $e = defined($b->expr()) ? $b->expr() : "undef";
print $e;
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::new with distinct expr" '
use lcovutil;
my $b = BranchElement->new("myid", 3, "x>0");
print $b->expr(), " ", $b->exprString();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::new type VANILLA" '
use lcovutil;
my $b = BranchElement->new("1", 1);
print $b->type(), " ", $b->type_name(), " ", $b->signature(), " ",
      ($b->is_exception() ? 1 : 0);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::new type EXCEPT" '
use lcovutil;
my $b = BranchElement->new("1", 1, undef, BranchElement::EXCEPT);
print $b->type(), " ", $b->type_name(), " ", $b->signature(), " ",
      ($b->is_exception() ? 1 : 0);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::new type FALLTHROUGH" '
use lcovutil;
my $b = BranchElement->new("1", 1, undef, BranchElement::FALLTHROUGH);
print $b->type(), " ", $b->type_name(), " ", $b->signature();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::new excluded" '
use lcovutil;
my $b = BranchElement->new("1", 1, undef, undef, 1);
print $b->is_excluded();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::set_excluded" '
use lcovutil;
my $b = BranchElement->new("1", 1);
my $r1 = $b->set_excluded();
my $r2 = $b->set_excluded();
print $b->is_excluded(), " r1=$r1 r2=$r2";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::isDifferential false" '
use lcovutil;
my $b = BranchElement->new("1", 5);
print($b->isDifferential() ? 1 : 0);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::isDifferential true after push" '
use lcovutil;
my $b = BranchElement->new("1", 5);
$b->set_differential("UNC", 0, 5);
print($b->isDifferential() ? 1 : 0), " ", $b->tla();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }


if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_2' $LOCAL_COVERAGE
fi

exit $status
