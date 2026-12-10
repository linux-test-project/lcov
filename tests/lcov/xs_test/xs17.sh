#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the function data
# classes agree on the arguments the ordinary paths never pass, and that the
# XS layer's own guards fire.
#
# xs17 covers the argument shapes of FunctionAlias, FunctionEntry and
# FunctionMap:  an undefined count or end line, a line given as a string, the
# differential pairs with an undefined or missing element, a map which is not
# one, an ordinal no site can hold, a site key which is not one, scalar and
# void context, a name registered for an entry from another map, and a
# relocation which is refused.  Then, XS only:  invocants which are not
# objects, counts which are not counts, frozen data from another wire version
# or which refers to nothing, and a resolved alias which lives until global
# destruction.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs17.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs17.d
    exit 0
fi

WORKDIR=xs17.d
source ./setup_common.sh

status=0

# what a die says, without where it said it
DIED='
sub died {
    my $code = shift;
    eval { $code->() };
    my $m = $@;
    $m =~ s/ at \S+ line \d+\.?\n?$//;
    return $m eq "" ? "lived" : $m;
}
'

run_test "undefined counts and end lines, and lines given as strings" "
use lcovutil;
$DIED"'
my $a = FunctionAlias->new("a", undef);
print "count=", $a->count() // "undef", "\n";
print "write_data=", join(",", map({ $_ // "undef" } $a->write_data())), "\n";
$a->set_count("7");
print "count=", $a->count(), "\n";
$a->set_count(undef);
print "count=", $a->count() // "undef", "\n";

my $m = FunctionMap->new("foo.c");
my $e = FunctionEntry->new("f", $m, 10, undef);
print "f: ", $e->line(), "..", $e->end_line() // "undef", "\n";
$e = FunctionEntry->new("g", $m, "12", "20");
print "g: ", $e->line(), "..", $e->end_line(), "\n";
$e->_setEndLine("25");
print "g: ..", $e->end_line(), "\n";
$e->_setEndLine(undef);
print "g: ..", $e->end_line() // "undef", "\n";
my $d = $m->define_function("h", "30", "40");
print "h: ", $d->line(), "..", $d->end_line(), "\n";
$d = $m->define_function("i", 50, undef);
print "i: ", $d->line(), "..", $d->end_line() // "undef", "\n";

# a map which is not one:  not a reference, not an object, not a map
print died(sub { FunctionEntry->new("x", "foo.c", 1, 2) }), "\n";
print died(sub { FunctionEntry->new("x", {}, 1, 2) }), "\n";
print died(sub { FunctionEntry->new("x", bless({}, "NotAMap"), 1, 2) }), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Each of these readers is context-aware:  a count in scalar context, the list
# otherwise - and nothing at all in void context
run_test "the readers in scalar, list and void context" '
use lcovutil;
my $m = FunctionMap->new("foo.c");
my $f = $m->define_function("main", 10, 20);
$f->addAlias("main", 1);
$f->addAlias("_Z4mainv", 2);
$f->addCallSite(12, 4, 0, 1, "g");
$f->addCallSite(14, 2, 0, 3, "h");
$m->define_function("other", 30, 40);
my $a = $f->alias("main");
$a->clear_callers();
$a->add_caller($f, 12, 4, 0, 1);
$a->add_caller($f, 14, 2, 0, 3, "bar.h");
foreach my $r ([$f, "aliasNames"], [$f, "callSiteKeys"], [$m, "keylist"],
               [$m, "valuelist"], [$m, "list_functions"], [$a, "callers"]) {
    my ($obj, $method) = @$r;
    my $n = $obj->$method();
    my @l = $obj->$method();
    $obj->$method();
    print "$method: $n ", scalar(@l), "\n";
    # ..and as the value of a sub, whose caller decides the context
    my $sub = sub { $obj->$method() };
    $n = $sub->();
    @l = $sub->();
    $sub->();
    print "$method: $n ", scalar(@l), "\n";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# A differential pair whose count is undef, or whose elements are not there at
# all; and pairs which are not pairs
run_test "differential pairs with an element undefined or missing" "
use lcovutil;
$DIED"'
my @noCount;
$noCount[1] = "UNC";
my @noTla = (5);
$#noTla = 1;
foreach my $data ([undef, "GNC"], \@noCount, \@noTla) {
    my $a = FunctionAlias->new("a", 1);
    $a->set_differential($data);
    print "alias: ", $a->count() // "undef", " ", $a->tla() // "undef", "\n";
    my $m = FunctionMap->new("foo.c");
    my $e = $m->define_function("f", 10, 20);
    $e->setCountDifferential($data);
    # the hit count of a differential entry is the pair itself, in both -
    #   with an undefined count held as 0 by XS, which has no undef for it
    my $hit = $e->hit();
    print "entry: ", ref($hit) ? $hit->[0] // 0 : $hit, " ",
          $e->tla() // "undef", "\n";
    $e->addAliasDifferential("g", $data);
    my $g = $e->alias("g");
    print "added: ", $g->count() // "undef", " ", $g->tla() // "undef", "\n";
}
my $a = FunctionAlias->new("a", 1);
my $m = FunctionMap->new("foo.c");
my $e = $m->define_function("f", 10, 20);
$e->addAlias("g", 1);
foreach my $data ("GNC", {}, [1], [1, "GNC", 2]) {
    print died(sub { $a->set_differential($data) }), "\n";
    print died(sub { $e->setCountDifferential($data) }), "\n";
    print died(sub { $e->addAliasDifferential("h", $data) }), "\n";
}
print died(sub { $e->addAliasDifferential("g", [1, "GNC"]) }), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The sites no key and no ordinal can name, the TLA of a site which is not
# there, and the merged hit count of entries which are not differential
run_test "call sites which are not there, and keys which are not keys" "
use lcovutil;
$DIED"'
$SIG{__WARN__} = sub { };
my $m = FunctionMap->new("foo.c");
my $f = $m->define_function("main", 10, 20);
$f->addCallSite(11, 1, 0, 1, "g");
$f->addCallSite(12, 1, 0, 2, "h", "bar.h");
foreach my $o (-1, 0, 70000) {
    print "tla($o)=", $f->callSiteTla(11, 1, $o, undef) // "undef", "\n";
}
foreach my $key (undef, "", "abc", "11", "11:1:0", "11:1:70000",
                 "12:1:0:bar.h") {
    print "", $key // "undef", ": ",
          join(",", map({ $_ // "undef" } ($f->callSiteData($key))[0 .. 4])),
          "\n";
}
$f->setCallSiteTla(11, 1, 0, undef, undef);
print "tla=", $f->callSiteTla(11, 1, 0, undef) // "undef", "\n";
print died(sub { $f->setCallSiteTla(13, 1, 0, "bar.h", "GNC") }), "\n";
print died(sub { $f->setCallSiteTla(13, 1, 0, undef, "GNC") }), "\n";
$m->define_function("unhit", 30, 40);
$m->define_function("hit", 50, 60)->addAlias("hit", 2);
print "numHit=", $m->numHit(1), " ", $m->numHit(0), " ", $m->numHit(), "\n";
$m->define_function("diff", 70, 80)->setCountDifferential([0, "UNC"]);
print "numHit=", $m->numHit(1), " ", $m->numHit(0), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The name map can name an entry from somewhere else - one at a line which is
# not mine, and one at a line where I have an entry of my own - and a
# relocation of an entry which is not mine is refused
run_test "FunctionMap - an entry from another map" '
use lcovutil;
my $m = FunctionMap->new("foo.c");
my $f = $m->define_function("f", 10, 20);
my $other = FunctionMap->new("foo.c");
my $g = $other->define_function("g", 30, 40);
my $h = $other->define_function("h", 10, 15);
$m->_registerName("g_alias", $g);
$m->_registerName("h_alias", $h);
foreach my $name ("g_alias", "h_alias", "f") {
    my $e = $m->findName($name);
    print "$name: ", $e->name(), " ", $e->line(), "\n";
}
print "relocate=", $m->_relocate($g, "50"), " ", $m->_relocate($h, 5), " ",
      $m->_relocate($f, 5), "\n";
print "keys=", join(",", sort({ $a <=> $b } $m->keylist())), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ---- XS only:  the guards of the XS layer, which pure Perl does not have ----

run_xs_only_test "XS - invocants which are not objects" "
use lcovutil;
$DIED"'
my $bad = 0;
foreach my $self (undef, "x", \"x", \(my $s = "not an object")) {
    foreach my $call ([\&FunctionAlias::count, "FunctionAlias"],
                      [\&FunctionEntry::name, "FunctionEntry"],
                      [\&FunctionMap::keylist, "FunctionMap"]) {
        my $m = died(sub { $call->[0]->($self) });
        ++$bad, print "$m\n" unless $m =~ /^$call->[1]: /;
    }
    # ..and are not destroyed:  there is nothing to destroy
    FunctionAlias::DESTROY($self);
    FunctionEntry::DESTROY($self);
    FunctionMap::DESTROY($self);
}
exit($bad);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# lcovutil::normalize_count is what makes a count a count;  past it, the XS
# layer only has to not make something else of what it is handed
run_xs_only_test "XS - counts which are not counts" '
use lcovutil;
my @expect = (0, 0, 0, 0, 9223372036854775807, 3);
my $bad = 0;
foreach my $count (-5, "inf", "-inf", "nan", 1e30, "3") {
    my $a = FunctionAlias->new("a", $count);
    my $want = shift(@expect);
    ++$bad, print "$count: ", $a->count(), " not $want\n"
        unless $a->count() == $want;
}
# a site count is a count or the "-" of an unknown one;  any other string is
#   whatever it is as a number
my $m = FunctionMap->new("foo.c");
my $f = $m->define_function("f", 10, 20);
my $line = 11;
foreach my $count ("-", "x", "ab", "4") {
    $f->_addCallSite($line++, 1, 0, $count, "g", undef, undef, undef);
}
my $got = join(",", map({ ($f->callSiteData($_))[3] } $f->sortedCallSiteKeys()));
++$bad, print "site counts: $got\n" unless $got eq "-,0,0,4";
exit($bad);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The wire format is only ever read back by the build which wrote it, so these
# are payloads no run produces:  another version of the format, and a name
# record which refers to an entry the payload does not have.  The thaw refuses
# them before it touches the object it was thawing into
run_xs_only_test "XS - frozen data from another wire version" "
use lcovutil;
$DIED"'
my $bad = 0;
my $m = FunctionMap->new("foo.c");
my $f = $m->define_function("f", 10, 20);
$f->addAlias("f", 3);
foreach my $obj ($f->alias("f"), $f, $m) {
    my $class = ref($obj);
    my ($s) = $obj->STORABLE_freeze(0);
    my $into = Storable::dclone($obj);
    substr($s, 4, 4, pack("V", 99));
    my $msg = died(sub { $into->STORABLE_thaw(0, $s) });
    ++$bad, print "$class: $msg\n"
        unless $msg =~ /^$class: unsupported binary version 99/;
}
my ($s) = $m->STORABLE_freeze(0);
substr($s, -4, 4, pack("V", 1000));
my $into = Storable::dclone($m);
my $msg = died(sub { $into->STORABLE_thaw(0, $s) });
++$bad, print "FunctionMap: $msg\n" unless $msg =~ /name refers to no entry/;
++$bad, print "keylist changed\n" unless 10 == join(",", $into->keylist());
exit($bad);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# An alias whose callers have been resolved, and which lives until global
# destruction:  by then the list it holds may already have been freed, and
# releasing it is skipped.  Passes if perl exits cleanly
run_xs_only_test "XS - a resolved alias released in global destruction" '
use lcovutil;
our $keep = FunctionAlias->new("a", 1);
$keep->clear_callers();
our $map = FunctionMap->new("foo.c");
our $entry = $map->define_function("f", 10, 20);
$entry->alias("f")->clear_callers();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_17' $LOCAL_COVERAGE
fi

exit $status
