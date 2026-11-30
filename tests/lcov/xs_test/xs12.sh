#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the coverage data
# classes support identical interfaces and produce identical results.
#
# xs4 of the former monolithic 'xs_test.sh' (see setup_common.sh).
# Covers: MCDC_Block; MCDC_Data (inherits BranchMap); additional MapData and
# BranchElement coverage.
#
# xs12:  the fragments of xs4.sh from
#   "MapData::remove (check=false, key absent -- silent success)"
# on - split off so that each part runs in less than half of the per-test
# timeout under --coverage.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs12.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs12.d
    exit 0
fi

WORKDIR=xs12.d
source ./setup_common.sh

status=0

# ==============================================================================
# MapData -- additional coverage
# ==============================================================================

run_test "MapData::remove (check=false, key absent -- silent success)" '
use lcovutil;
my $m = MapData->new();
my $r = $m->remove("nosuchkey");
print $r, " ", $m->entries();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# BranchElement -- additional coverage
# ==============================================================================

run_test "BranchElement::data() numeric path" '
use lcovutil;
my $b = BranchElement->new("1", 7);
print $b->data();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::exprString() when expr_is_id (returns undef string)" '
use lcovutil;
my $b = BranchElement->new("myid", 3, "myid");
print $b->exprString();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::set_tla (then verify with set_differential path)" '
use lcovutil;
my $b = BranchElement->new("1", 5);
$b->set_differential("UNC", 1, 2);
$b->set_tla("EUB");
print $b->tla();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::diff_count with defined values" '
use lcovutil;
my $b = BranchElement->new("1", 5);
$b->set_differential("UNC", 2, 7);
my ($base, $curr) = $b->diff_count();
print $base, " ", $curr;
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::set_differential with undef base and curr" '
use lcovutil;
my $b = BranchElement->new("1", 5);
$b->set_differential("GNC", undef, undef);
print($b->isDifferential() ? 1 : 0), " ", $b->tla();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# base and curr are independently optional: bin/genhtml cloneBlock calls
# set_differential($tla, undef, $count) where the undef base means "this block
# is not in the baseline at all".  An undef must survive as undef -- not become
# 0 -- through the accessors, render_data, and freeze/thaw, in both backends.
run_test "BranchElement::set_differential preserves undef base/curr" '
use lcovutil;
use Storable qw(freeze thaw);
foreach my $pair ([undef, undef], [3, undef], [undef, 7], [2, 9]) {
    my $b = BranchElement->new("1", 5);
    $b->set_differential("LBC", @$pair);
    my @dc  = $b->diff_count();
    my @rd  = $b->render_data();
    my @tdc = thaw(freeze($b))->diff_count();
    print "set(", join(",", map { defined($_) ? $_ : "undef" } @$pair),
          ") diff_count=[", join(",", map { defined($_) ? $_ : "undef" } @dc),
          "] rd_base=", (defined($rd[6]) ? $rd[6] : "undef"),
          " thawed=[", join(",", map { defined($_) ? $_ : "undef" } @tdc), "] ";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# render_data() is the batch accessor bin/genhtml's source-view render loop
# uses instead of calling data/count/is_excluded/type_name/expr/tla/diff_count
# one at a time.  It must return exactly 7 values in a fixed order for every
# element -- differential or not -- and each value must agree with the scalar
# accessor it replaces, in both backends.
run_test "BranchElement::render_data non-differential" '
use lcovutil;
my $b = BranchElement->new("1", 5, "x>0", BranchElement::EXCEPT);
my @d = $b->render_data();
print "n=", scalar(@d), " [",
      join(",", map { defined($_) ? $_ : "undef" } @d), "]";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::render_data not-taken dash + excluded" '
use lcovutil;
my $b = BranchElement->new("2", "-", undef, BranchElement::FALLTHROUGH, 1);
my @d = $b->render_data();
print "n=", scalar(@d), " [",
      join(",", map { defined($_) ? $_ : "undef" } @d), "]";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::render_data differential" '
use lcovutil;
my $b = BranchElement->new("3", 7);
$b->set_differential("LBC", 4, 7);
my @d = $b->render_data();
print "n=", scalar(@d), " [",
      join(",", map { defined($_) ? $_ : "undef" } @d), "]";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::render_data differential, no counts" '
use lcovutil;
my $b = BranchElement->new("4", 0);
$b->set_differential("UNC", undef, undef);
my @d = $b->render_data();
print "n=", scalar(@d), " [",
      join(",", map { defined($_) ? $_ : "undef" } @d), "]";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The batch path must not drift from the scalar accessors it replaces.
run_test "BranchElement::render_data agrees with scalar accessors" '
use lcovutil;
foreach my $type (BranchElement::VANILLA, BranchElement::EXCEPT,
                  BranchElement::FALLTHROUGH) {
    foreach my $taken (0, 3, "-") {
        foreach my $excl (0, 1) {
            foreach my $diff (0, 1) {
                my $b = BranchElement->new("7", $taken, "a&&b", $type, $excl);
                $b->set_differential("LBC", 2, 9) if $diff;
                my ($data, $count, $ex, $tn, $expr, $tla, $base) =
                    $b->render_data();
                die("data")     unless $data eq $b->data();
                die("count")    unless $count == $b->count();
                die("excluded") unless !$ex == !$b->is_excluded();
                die("type")     unless $tn eq $b->type_name();
                die("expr")     unless $expr eq $b->expr();
                if ($diff) {
                    die("tla")  unless $tla eq $b->tla();
                    die("base") unless $base == ($b->diff_count())[0];
                } else {
                    die("tla defined")  if defined($tla);
                    die("base defined") if defined($base);
                }
            }
        }
    }
}
print "ok";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement::merge excluded-mismatch warning (ignorable)" '
use lcovutil;
lcovutil::parse_ignore_errors("mismatch");
my $a = BranchElement->new("1", 3);
my $b = BranchElement->new("1", 2, undef, undef, 1);
$a->merge($b, "f.c", 10);
print $a->is_excluded();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement borrowed DESTROY is a no-op (no crash)" '
use lcovutil;
my $bb = BranchBlock->new();
$bb->appendElement(BranchElement->new("1", 5));
{
    my $borrowed = $bb->getElement(0);
    # $borrowed goes out of scope here -- must not delete the underlying impl
}
print $bb->getElement(0)->count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement Storable freeze/thaw (explicit)" '
use lcovutil;
use Storable qw(freeze thaw);
my $b = BranchElement->new("1", 9, "x>0");
my $c = thaw(freeze($b));
print ref($c), " ", $c->id(), " ", $c->count(), " ", $c->exprString();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "BranchElement Storable freeze/thaw with differential" '
use lcovutil;
use Storable qw(freeze thaw);
my $b = BranchElement->new("1", 5);
$b->set_differential("UNC", 0, 5);
my $c = thaw(freeze($b));
print ref($c), " ", $c->isDifferential(), " ", $c->tla();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchElement validate_taken FORMAT error (fatal)" '
use lcovutil;
my $b = BranchElement->new("1", "notanumber");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchElement validate_taken NEGATIVE error (fatal)" '
use lcovutil;
my $b = BranchElement->new("1", -5);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchElement validate_taken EXCESSIVE error (fatal)" '
use lcovutil;
$lcovutil::excessive_count_threshold = 100;
my $b = BranchElement->new("1", 9999);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ------------------------------------------------------------------------------
# The differential accessors (tla, diff_count, set_tla) all require the element
# to have been made differential first -- set_differential() is the only way in.
# Calling any of them on a plain element must die identically in both backends.
#
# set_tla() is the one that could plausibly be written to just store the value:
# pure Perl would fill its TLA array slot while isDifferential() (which tests the
# array's length) stayed false, so a following tla() would die on the value just
# stored -- and XS, whose isDifferential() asks whether the differential payload
# is allocated, would answer true for the same call.  Both reject it instead;
# set_differential() is the way in.  bin/genhtml's TLA-remap loop is the only
# caller of set_tla and it reads tla() first, so the element is always already
# differential there.
# ------------------------------------------------------------------------------
run_error_test "BranchElement::tla on non-differential element dies" '
use lcovutil;
my $b = BranchElement->new("1", 5);
$b->tla();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchElement::diff_count on non-differential element dies" '
use lcovutil;
my $b = BranchElement->new("1", 5);
$b->diff_count();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "BranchElement::set_tla on non-differential element dies" '
use lcovutil;
my $b = BranchElement->new("1", 5);
$b->set_tla("GBC");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# render_data() deliberately does NOT die on a non-differential element: it is
# the batch accessor and returns undef for the tla/base fields so the caller can
# decide.  Confirm that split in behaviour, and that a plain element still
# reports isDifferential() false after the failed set_tla above.
run_test "BranchElement::render_data non-differential yields undef tla/base" '
use lcovutil;
my $b = BranchElement->new("1", 5);
eval { $b->set_tla("GBC") };
print "isDiff=", ($b->isDifferential() ? 1 : 0);
my @d = $b->render_data();
print " n=", scalar(@d),
      " tla=", defined($d[5]) ? $d[5] : "undef",
      " base=", defined($d[6]) ? $d[6] : "undef";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }


if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_12' $LOCAL_COVERAGE
fi

exit $status
