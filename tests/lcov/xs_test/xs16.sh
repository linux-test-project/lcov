#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the function data
# classes merge identically.
#
# xs16 covers the native merges:  FunctionMap::union, which the XS
# implementation does in FunctionMap::unionWith, and FunctionEntry's
# unionCallSites, which it does in FunctionEntry::unionCallSites - and the Perl
# loops each of them still falls back to:  for an entry the native merge hands
# back (a duplicate name, a different file, differential data), for a call site
# whose ordinal cannot be resolved, and wherever something has to be said about
# each element (verbosity 2, an excessive count threshold).  Pure Perl runs the
# loops throughout, so every fragment compares the native merge with them.
# Also covers the plain-count fast path of FunctionEntry::addCallSite.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs16.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs16.d
    exit 0
fi

WORKDIR=xs16.d
source ./setup_common.sh

status=0

# Everything a merge can change about a map, in an order which does not depend
# on hash order.  Prepended to the fragments which use it
DUMP='
sub dump_map {
    my $m = shift;
    foreach my $key (sort({ $a <=> $b } $m->keylist())) {
        my $e = $m->findKey($key);
        print "  $key..", $e->end_line() // "undef", " ", $e->name(),
              " hit=", $e->hit(), " c=", 0 + !!$e->has_external_callees(), "\n";
        foreach my $name (sort($e->aliasNames())) {
            my $a = $e->alias($name);
            my $merged = $a->merged() // {};
            print "    $name=", $a->count(), " e=", 0 + !!$a->is_external(),
                  " x=", ($a->has_external_callers() ?
                          $a->external_calls() // "-" : "none"),
                  " m=[", join(",", map({ "$_:" . $merged->{$_} }
                                        sort(keys(%$merged)))), "]\n";
        }
        foreach my $site ($e->sortedCallSiteKeys()) {
            my @d = $e->callSiteData($site);
            print "    site $site: ",
                  join(" ", map({ $_ // "undef" } @d[0 .. 4], $d[5],
                                FunctionEntry::aliasSetNames($d[6]), $d[7])),
                  "\n";
        }
    }
    print "  names=", join(",", sort($m->list_functions())), "\n";
}
'

# Two inputs' maps of one file:  'mine' has 'main', 'yours' has another copy of
# it - with a new alias, the per-alias assertions, call sites whose ordinals
# disagree with mine, and one written in another file - and a function I do not
# have
BUILD='
sub build {
    my $mine = FunctionMap->new("foo.c");
    my $f    = $mine->define_function("main", 10, 20);
    $f->addAlias("main", 3);
    $f->addCallSite(12, 4, 0, 1, "ab", undef, 0, FunctionEntry::aliasSet("main"));
    $f->addCallSite(12, 4, 1, 1, "cd");
    $f->addCallSite(15, 2, 0, 0, "ab", undef, 0, undef, 14);

    my $yours = FunctionMap->new("foo.c");
    my $g     = $yours->define_function("main", 10, 20);
    $g->addAlias("main", 4);
    $g->addAlias("_Z4mainv", 0);
    $g->alias("_Z4mainv")->set_external();
    $g->alias("main")->add_external_calls(2);
    $g->alias("main")->add_merged("main_clone" => 5);
    $g->set_external_callees();
    # the same two callees at (12, 4), the other way round:  both resolve
    $g->addCallSite(12, 4, 0, 2, "cd");
    $g->addCallSite(12, 4, 1, "-", "ab", undef, 0,
                    FunctionEntry::aliasSet("_Z4mainv"));
    $g->addCallSite(15, 2, 0, 6, "ab", undef, 0, undef, 14);
    $g->addCallSite(18, 1, 0, 1, "ef", "bar.h");
    my $h = $yours->define_function("bar", 30, undef);
    $h->addAlias("bar", 0);
    $h->addAlias("bar_alias", 1);
    $h->alias("bar")->add_external_calls("-");
    $h->addCallSite(31, 3, 0, 1, "main");
    return ($mine, $yours);
}
'

run_test "FunctionMap::union - natively, then again with nothing new" "
use lcovutil;
$DUMP
$BUILD"'
my ($mine, $yours) = build();
print "changed=", 0 + !!$mine->union($yours), "\n";
dump_map($mine);
print "changed=", 0 + !!$mine->union($yours), "\n";
dump_map($mine);
print "yours:\n";
dump_map($yours);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The XS implementation falls back to the Perl loops where something has to be
# said about each element merged - see FunctionEntry::_nativeMerge - so the two
# give one answer whichever of them ran
run_test "FunctionMap::union - the Perl loops at verbosity 2 and with a threshold" "
use lcovutil;
$DUMP
$BUILD"'
$lcovutil::verbose = 2;
my ($mine, $yours) = build();
print "changed=", 0 + !!$mine->union($yours), "\n";
dump_map($mine);
$lcovutil::verbose = 0;
$lcovutil::excessive_count_threshold = 1000;
($mine, $yours) = build();
print "changed=", 0 + !!$mine->union($yours), "\n";
dump_map($mine);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionMap::union - with myself" "
use lcovutil;
$DUMP
$BUILD"'
my ($mine, $yours) = build();
print "changed=", 0 + !!$yours->union($yours), "\n";
dump_map($yours);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The entries the native merge hands back, beside one it does not:  a name I
# know at another line (define_function reports it), an entry at one of my
# lines for another file (union reports it), and differential data - an entry,
# and an alias of an entry which is not
run_test "FunctionMap::union - the entries the native merge hands back" "
use lcovutil;
$DUMP"'
lcovutil::parse_ignore_errors("inconsistent");
$SIG{__WARN__} = sub { my $m = shift; $m =~ s/\s+/ /g; print "$m\n" };
my $mine = FunctionMap->new("foo.c");
$mine->define_function("main", 10, 20)->addAlias("main", 1);
$mine->define_function("other", 40, 45)->addAlias("other", 1);
my $yours = FunctionMap->new("foo.c");
$yours->define_function("main", 8, 20)->addAlias("main", 2);
$yours->define_function("plain", 50, 55)->addAlias("plain", 1);
my $d = $yours->define_function("diff", 60, 70);
$d->setCountDifferential([7, "GNC"]);
$d->addAliasDifferential("diff", [3, "GIC"]);
my $a = $yours->define_function("aliasdiff", 80, 90);
$a->addAliasDifferential("aliasdiff", [2, "UNC"]);
print "changed=", 0 + !!$mine->union($yours), "\n";
dump_map($mine);
my $other = FunctionMap->new("bar.c");
$other->define_function("third", 40, 45)->addAlias("third", 1);
# ..and one which is new to me, with a call written in my file:  that is a site
#   in my own file once it is mine
my $fourth = $other->define_function("fourth", 100, 110);
$fourth->addCallSite(101, 2, 0, 1, "plain", "foo.c");
$fourth->addCallSite(102, 2, 0, 1, "plain", "bar.c", 0, undef, 101);
print "changed=", 0 + !!$mine->union($other), "\n";
dump_map($mine);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# MAX_CALLSITE_ORDINAL + 1 calls at one location in my copy, and one more callee
# there in yours:  there is no ordinal left to resolve it to.  The native merge
# stops at that site and the Perl loop carries on from it - and dies, as pure
# Perl does
run_error_test "FunctionMap::union - a call site with no ordinal left" '
use lcovutil;
my $mine = FunctionMap->new("foo.c");
my $f = $mine->define_function("main", 10, 20);
$f->_addCallSite(12, 4, $_, 1, "x", undef, undef, undef) foreach (0 .. 65535);
my $yours = FunctionMap->new("foo.c");
my $g = $yours->define_function("main", 10, 20);
$g->addCallSite(11, 1, 0, 1, "w");
$g->addCallSite(12, 4, 0, 1, "y");
$g->addCallSite(13, 1, 0, 1, "z");
$mine->union($yours);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# A plain integer count is taken as it is, and anything else is normalized -
# saturated, truncated, or reported - exactly as before.  The site key the
# messages name is made only for a message:  a bad count, and a second callee
# at one site of one input, here at a site written in another file
run_test "FunctionEntry::addCallSite - the counts it normalizes" '
use lcovutil;
lcovutil::parse_ignore_errors("format", "excessive", "mismatch");
$SIG{__WARN__} = sub { my $m = shift; $m =~ s/\s+/ /g; print "$m\n" };
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
my $line = 11;
foreach my $count ("0", "7", "-", "007", "1.9", "1e3", "99999999999999999999",
                   "9007199254740991", "abc", "8\n", undef) {
    $f->addCallSite($line++, 1, 0, $count, "g");
}
print "rc=", 0 + $f->addCallSite(40, 1, 0, 1, "g", "other.h"), " ",
      0 + $f->addCallSite(40, 1, 0, 1, "h", "other.h"), "\n";
$lcovutil::excessive_count_threshold = 5;
$f->addCallSite($line++, 1, 0, 7, "g");
$f->addCallSite($line++, 1, 0, 3, "g");
foreach my $site ($f->sortedCallSiteKeys()) {
    print "$site=", ($f->callSiteData($site))[3], "\n";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_16' $LOCAL_COVERAGE
fi

exit $status
