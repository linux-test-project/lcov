#!/usr/bin/env bash
# Verify that the pure-Perl and C++ XS implementations of the function data
# classes support identical interfaces and produce identical results - the
# second half of the function family (FunctionAlias, FunctionEntry,
# FunctionMap) equivalence proof begun in xs8.  Split from xs8 because, run
# under '--coverage' on a loaded node, the whole of it took longer than the
# harness's per-test timeout.
#
# Covers: the differential [count, tla] representation of both an entry and an
# alias; FunctionAlias on its own; callers; union/intersect/difference/remove;
# the Storable (fork IPC / dclone) round trip of a map, an entry and an alias;
# and the error paths of all three classes.
#
# Run with: make check, or tests/bin/runtests.py lcov/xs_test/xs9.sh

set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf xs9.d
    exit 0
fi

WORKDIR=xs9.d
source ./setup_common.sh

status=0

# ==============================================================================
# Differential data
#
# genhtml replaces the count of an entry, of an alias, and of a call site with
# a [count, tla] pair once it has categorized them.  Every reader of a count
# has to keep working, so the pair is reached through the same accessors.
# ==============================================================================

run_test "FunctionEntry::setCountDifferential and set_tla" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
my $real = $map->define_function("main", 10, 20);
$real->addAlias("main", 3);
print 0 + !!$real->is_differential(), " ",
      defined($real->tla()) ? "tla" : "undef", " ", $real->hit(), "\n";
# a fresh entry holding the pair, which is what _cloneFunctionEntry in genhtml
#   builds for a differential table
my $de = FunctionEntry->new($real->name(), $map, $real->line(),
                            $real->end_line());
$de->setCountDifferential([$real->hit(), "GNC"]);
print 0 + !!$de->is_differential(), " ", $de->tla(), " ",
      ref($de->hit()) ? join(",", @{$de->hit()}) : $de->hit(), "\n";
$de->set_tla("GIC");
print $de->tla(), " ",
      ref($de->hit()) ? join(",", @{$de->hit()}) : $de->hit(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionEntry::addAliasDifferential" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
my $de = FunctionEntry->new("main", $map, 10, 20);
$de->setCountDifferential([7, "GNC"]);
# the name of the entry is already an alias, so it is set rather than added
$de->addAliasDifferential("main", [3, "GIC"]);
$de->addAliasDifferential("_Z4mainv", [4, "UNC"]);
$de->addAliasDifferential("neverHit", [undef, "UBC"]);
foreach my $name (sort($de->aliasNames())) {
    my $a = $de->alias($name);
    my ($wn, $wc) = $a->write_data();
    print "  $name diff=", 0 + !!$a->is_differential(), " count=",
          defined($a->count()) ? $a->count() : "undef", " tla=", $a->tla(),
          " wd=$wn/", defined($wc) ? $wc : "undef", "\n";
}
$de->alias("_Z4mainv")->set_tla("GBC");
print $de->alias("_Z4mainv")->tla(), " ", $de->numAliases(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "FunctionEntry::addAliasDifferential rejects an existing alias" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
$f->addAlias("other", 1);
$f->addAliasDifferential("other", [1, "GNC"]);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionEntry::setCallSiteTla" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
$f->addCallSite(12, 4, 0, 3, "ab");
$f->addCallSite(13, 1, 0, 0, "cd");
$f->setCallSiteTla(12, 4, 0, undef, "GBC");
print defined($f->callSiteTla(12, 4, 0)) ? $f->callSiteTla(12, 4, 0) : "undef",
      " ",
      defined($f->callSiteTla(13, 1, 0)) ? $f->callSiteTla(13, 1, 0) : "undef",
      "\n";
# the TLA is appended to the site rather than replacing its count, so every
#   other reader of the site sees one shape
my ($line, $col, $ord, $count, $callee) = $f->callSiteData("12:4:0");
print "$line:$col:$ord $callee $count ", $f->numCallSites(), "/",
      $f->numCallSitesHit(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "FunctionEntry::setCallSiteTla rejects an unknown site" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
$f->addCallSite(12, 4, 0, 3, "ab");
$f->setCallSiteTla(99, 1, 0, undef, "GBC");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "FunctionEntry::set_tla on non-differential data" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
$map->define_function("main", 10, 20)->set_tla("GNC");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "FunctionAlias::set_tla on non-differential data" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
$map->define_function("main", 10, 20)->alias("main")->set_tla("GNC");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "FunctionEntry::setCountDifferential rejects a bad pair" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
$map->define_function("main", 10, 20)->setCountDifferential([1]);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "FunctionAlias::set_differential rejects a non-array" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
$map->define_function("main", 10, 20)->alias("main")->set_differential(1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "FunctionEntry::new rejects a map which is not one" '
use lcovutil;
FunctionEntry->new("main", "foo.c", 10, 20);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# FunctionAlias on its own
#
# genhtml builds standalone aliases (and standalone entries) for its
# differential tables, so neither type may depend on being inside a map.
# ==============================================================================

run_test "FunctionAlias standalone - count, clone, differential" '
use lcovutil;
my $a = FunctionAlias->new("sym", 7);
print $a->name(), " ", $a->count(), " resolved=", 0 + !!$a->is_resolved(),
      " diff=", 0 + !!$a->is_differential(), "\n";
$a->add_count(3);
my $b = $a->clone();
$b->set_count(undef);
print $a->count(), " ", $b->name(), " ",
      defined($b->count()) ? $b->count() : "undef", "\n";
$a->set_differential([$a->count(), "GNC"]);
print $a->count(), " ", $a->tla(), " ", 0 + !!$a->is_differential(), "\n";
# a clone of a differential alias shares the pair, as the flat hash it
#   replaced did
my $c = $a->clone();
print $c->count(), " ", $c->tla(), " ", 0 + !!$c->is_differential(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The 'e' and 'x' letters of an 'FNA:' record are facts about the symbol:  'e'
# says it has external linkage, 'x' that a call to it came from outside the
# boundary, and carries the number of calls made from there where that is
# known.  The writer asks for them together with the count, through
# write_data;  'flags' is the same answer on its own, and the two must agree.
run_test "FunctionAlias::flags and write_data - the FNA: flag letters" '
use lcovutil;
my $a = FunctionAlias->new("sym", 7);
print "none=[", $a->flags(), "]\n";
$a->set_external();
print "external=[", $a->flags(), "] is_external=",
      0 + !!$a->is_external(), "\n";
print "uncalled=", $a->external_calls(), "\n";
$a->add_external_calls("-");
print "both=[", $a->flags(), "] has_external_callers=",
      0 + !!$a->has_external_callers(), " calls=",
      defined($a->external_calls()) ? $a->external_calls() : "undef", "\n";
# a known count replaces the unknown one, and known counts add
$a->add_external_calls(3);
$a->add_external_calls("-");
$a->add_external_calls(2);
print "counted=[", $a->flags(), "] calls=", $a->external_calls(), "\n";
my ($wn, $wc, $wf) = $a->write_data();
print "wd=$wn/$wc/[$wf]\n";
# set-only and idempotent, as both setters promise
$a->set_external();
print "again=[", $a->flags(), "]\n";
# ..and a copy carries both letters and the count, because they are facts
# about the symbol rather than about the report the copy is for
print "clone=[", $a->clone()->flags(), "]\n";
# ..as does a copy made by freezing and thawing, which is how an alias
# crosses the fork
use Storable;
print "dclone=[", Storable::dclone($a)->flags(), "]\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionEntry::cloneWithEndLine" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("_Z3fooIiEvT_", 30, 40);
$f->addAlias("ab", 5);
$f->addAlias("cd", 0);
my $withAliases = $f->cloneWithEndLine(1, 1);
print $withAliases->name(), " ", $withAliases->line(), "..",
      $withAliases->end_line(), " hit=", $withAliases->hit(), " ",
      join(",", sort($withAliases->aliasNames())), "\n";
my $noEnd = $f->cloneWithEndLine(0, 1);
print defined($noEnd->end_line()) ? "defined" : "undef", " hit=",
      $noEnd->hit(), "\n";
my $bare = $f->cloneWithEndLine(1);
print $bare->numAliases(), " hit=", $bare->hit(), " ",
      join(",", sort($bare->aliasNames())), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# callers - the derived direction
#
# The caller side is the stored one; TraceFile::resolveCallSites walks it to
# give each alias its list of callers.  An unresolved alias dies rather than
# answering an empty list:  a missing metric which dies is debuggable, one
# which reads 0/0 is not.
# ==============================================================================

run_error_test "FunctionAlias::callers before resolution" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
$map->define_function("main", 10, 20)->alias("main")->callers();
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "FunctionAlias::add_caller before resolution" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
$f->alias("main")->add_caller($f, 12, 4, 0, 1);
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionAlias::clear_callers/add_caller/callers" '
use lcovutil;
use Scalar::Util qw(refaddr);
my $map = FunctionMap->new("foo.c");
my $main = $map->define_function("main", 10, 20);
$main->addCallSite(12, 4, 0, 3, "ab");
my $ab = $map->define_function("ab", 30, 40);
my $alias = $ab->alias("ab");
$alias->clear_callers();
print "resolved=", 0 + !!$alias->is_resolved(), " callers=",
      scalar($alias->callers()), " num=", $alias->numCallers(), "\n";
$alias->add_caller($main, 12, 4, 0, 3);
my @callers = $alias->callers();
my ($entry, $line, $col, $ord, $count) = @{$callers[0]};
print $entry->name(), " $line:$col:$ord $count same=",
      (refaddr($entry) == refaddr($main) ? 1 : 0), " num=",
      $alias->numCallers(), " scalar=", scalar($alias->callers()), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# Set operations
# ==============================================================================

run_test "FunctionMap::union" '
use lcovutil;
my $m1 = FunctionMap->new("foo.c");
my $f = $m1->define_function("main", 10, 20);
$f->addAlias("main", 3);
$f->addCallSite(12, 4, 0, 1, "ab");
my $m2 = FunctionMap->new("foo.c");
my $g = $m2->define_function("main", 10, 20);
$g->addAlias("main", 4);
$g->addAlias("_Z4mainv", 0);
$g->addCallSite(12, 4, 0, 2, "ab");
$g->addCallSite(13, 1, 0, 5, "cd");
my $h = $m2->define_function("bar", 30, 40);
$h->addAlias("bar", 1);
print "changed=", 0 + !!$m1->union($m2), "\n";
foreach my $key (sort({ $a <=> $b } $m1->keylist())) {
    my $e = $m1->findKey($key);
    print "  $key ", $e->name(), " hit=", $e->hit(), " [",
          join(",", map({ $_ . "=" . $e->alias($_)->count() }
                        sort($e->aliasNames()))), "] sites=",
          join(",", map({ $_ . "=" . ($e->callSiteData($_))[3] }
                        $e->sortedCallSiteKeys())), "\n";
}
print join("/", $m1->get_found_and_hit()), " ",
      join("/", $m1->get_callgraph_found_and_hit()), " ",
      join(",", sort($m1->list_functions())), "\n";
# a union with nothing new changes nothing
print "changed=", 0 + !!$m1->union($m2), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionMap::union - mismatched entry at one line is ignorable" '
use lcovutil;
lcovutil::parse_ignore_errors("inconsistent");
$SIG{__WARN__} = sub { my $m = shift; $m =~ s/\s+/ /g; print "$m\n" };
my $m1 = FunctionMap->new("foo.c");
$m1->define_function("main", 10, 20)->addAlias("main", 1);
my $m2 = FunctionMap->new("bar.c");
$m2->define_function("other", 10, 20)->addAlias("other", 1);
$m1->union($m2);
print join(",", sort($m1->list_functions())), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionMap::intersect" '
use lcovutil;
my $m1 = FunctionMap->new("foo.c");
my $f = $m1->define_function("main", 10, 20);
$f->addAlias("main", 3);
$f->addAlias("onlyMine", 1);
$f->addCallSite(12, 4, 0, 1, "ab");
$f->addCallSite(99, 1, 0, 1, "zz");
my $dropped = $m1->define_function("gone", 30, 40);
$dropped->addAlias("gone", 1);
my $m2 = FunctionMap->new("foo.c");
my $g = $m2->define_function("main", 10, 20);
$g->addAlias("main", 4);
$g->addCallSite(12, 4, 0, 2, "ab");
print "changed=", 0 + !!$m1->intersect($m2), "\n";
print join(",", sort({ $a <=> $b } $m1->keylist())), " ",
      join(",", sort($m1->list_functions())), "\n";
my $e = $m1->findKey(10);
print $e->name(), " hit=", $e->hit(), " sites=",
      join(",", map({ $_ . "=" . ($e->callSiteData($_))[3] }
                    $e->sortedCallSiteKeys())), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionMap::intersect - no common alias drops the entry" '
use lcovutil;
my $m1 = FunctionMap->new("foo.c");
my $f = $m1->define_function("main", 10, 20);
$f->addAlias("main", 3);
my $m2 = FunctionMap->new("foo.c");
$m2->define_function("other", 10, 20)->addAlias("other", 1);
print "changed=", 0 + !!$m1->intersect($m2), " keys=",
      join(",", $m1->keylist()), " names=",
      join(",", sort($m1->list_functions())), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionMap::difference" '
use lcovutil;
my $m1 = FunctionMap->new("foo.c");
my $f = $m1->define_function("main", 10, 20);
$f->addAlias("main", 3);
$f->addAlias("onlyMine", 1);
$f->addCallSite(12, 4, 0, 1, "ab");
$f->addCallSite(99, 1, 0, 1, "zz");
my $only = $m1->define_function("mineToo", 30, 40);
$only->addAlias("mineToo", 1);
my $m2 = FunctionMap->new("foo.c");
my $g = $m2->define_function("main", 10, 20);
$g->addAlias("main", 4);
$g->addCallSite(12, 4, 0, 2, "ab");
print "changed=", 0 + !!$m1->difference($m2), "\n";
print join(",", sort({ $a <=> $b } $m1->keylist())), "\n";
my $e = $m1->findKey(10);
print $e->name(), " [", join(",", sort($e->aliasNames())), "] sites=",
      join(",", $e->sortedCallSiteKeys()), "\n";
# nothing in common:  nothing changes
my $m3 = FunctionMap->new("foo.c");
$m3->define_function("elsewhere", 70, 80)->addAlias("elsewhere", 1);
print "changed=", 0 + !!$m1->difference($m3), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionMap::difference - every alias in common drops the entry" '
use lcovutil;
my $m1 = FunctionMap->new("foo.c");
$m1->define_function("main", 10, 20)->addAlias("main", 3);
my $m2 = FunctionMap->new("foo.c");
$m2->define_function("main", 10, 20)->addAlias("main", 4);
print "changed=", 0 + !!$m1->difference($m2), " keys=",
      join(",", $m1->keylist()), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "FunctionMap::remove" '
use lcovutil;
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
$f->addAlias("_Z4mainv", 1);
$map->define_function("bar", 30, 40)->addAlias("bar", 1);
$map->remove($f);
print join(",", $map->keylist()), " ",
      join(",", sort($map->list_functions())), " ",
      join("/", $map->get_found_and_hit()), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_error_test "FunctionMap::remove rejects a non-entry" '
use lcovutil;
FunctionMap->new("foo.c")->remove("main");
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# ==============================================================================
# Serialization
#
# The XS backend replaces the generic Storable encoding of Perl with its own
# compact binary format, so the fork IPC hand-off and dclone have to be checked
# directly:  a map, an entry outside any map, and an alias outside any entry.
# ==============================================================================

run_test "Storable round trip of a FunctionMap" '
use lcovutil;
use Storable qw(dclone);
use Scalar::Util qw(refaddr);
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
$f->addAlias("main", 3);
$f->addCallSite(12, 4, 0, 1, "ab");
$f->addCallSite(13, 1, 1, 0, "printf");
my $t = $map->define_function("_Z3fooIiEvT_", 30, undef);
$t->addAlias("ab", 5);
$t->addAlias("a{lambda(int)#1}", 0);
$map->define_function("ab", 30, undef);
my $c = dclone($map);
print ref($c), " ", $c->filename(), " ", $c->numFunc(0), "/", $c->numHit(0),
      " ", $c->numFunc(1), "/", $c->numHit(1), " ",
      join("/", $c->get_callgraph_found_and_hit()), "\n";
foreach my $key (sort({ $a <=> $b } $c->keylist())) {
    my $e = $c->findKey($key);
    print "  $key ", $e->name(), " ", $e->file(), " end=",
          defined($e->end_line()) ? $e->end_line() : "undef", " hit=",
          $e->hit(), " [",
          join(",", map({ $_ . "=" . $e->alias($_)->count() }
                        sort($e->aliasNames()))), "] sites=",
          join(",", map({ $_ . "=" . ($e->callSiteData($_))[4] }
                        $e->sortedCallSiteKeys())), "\n";
}
# the name map has to come back too, and still reach the same entries
print join(",", sort($c->list_functions())), " ab=",
      (refaddr($c->findName("ab")) == refaddr($c->findKey(30)) ? 1 : 0), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "Storable round trip of a FunctionMap with site TLAs" '
use lcovutil;
use Storable qw(dclone);
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
$f->addCallSite(12, 4, 0, 3, "ab");
$f->addCallSite(13, 1, 0, 0, "cd");
$f->setCallSiteTla(12, 4, 0, undef, "GBC");
my $e = dclone($map)->findKey(10);
print defined($e->callSiteTla(12, 4, 0)) ? $e->callSiteTla(12, 4, 0) : "undef",
      " ",
      defined($e->callSiteTla(13, 1, 0)) ? $e->callSiteTla(13, 1, 0) : "undef",
      " ", $e->numCallSites(), "/", $e->numCallSitesHit(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "Storable round trip of a FunctionMap with an unknown site count" '
use lcovutil;
use Storable qw(dclone);
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
$f->addCallSite(12, 4, 0, "-", "ab");
$f->addCallSite(13, 1, 0, 2, "cd");
# the wire format carries a count, so the unknown has to survive as the unknown
#   and not as whatever an int64 sentinel reads back as
my $e = dclone($map)->findKey(10);
print join(",", map({ ($e->callSiteData($_))[3] } $e->sortedCallSiteKeys())),
      " ", $e->numCallSites(), "/", $e->numCallSitesHit(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# 'difference' drops an entry from the line map but leaves the name map
#   holding it, so the wire format has to carry an entry which only a name
#   reaches.  'valuelist' is the line map's view, in scalar context too
run_test "Storable round trip of a FunctionMap after difference" '
use lcovutil;
use Storable qw(dclone);
my $m1 = FunctionMap->new("foo.c");
$m1->define_function("main", 10, 20)->addAlias("main", 3);
$m1->define_function("bar", 30, 40)->addAlias("bar", 1);
my $m2 = FunctionMap->new("foo.c");
$m2->define_function("main", 10, 20)->addAlias("main", 4);
$m1->difference($m2);
my $c = dclone($m1);
print "keys=", join(",", $c->keylist()), " names=",
      join(",", sort($c->list_functions())), " main=",
      $c->findName("main")->line(), " valuelist=", scalar($c->valuelist()),
      "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# Storable only ever thaws into a fresh object, but 'STORABLE_thaw' can be
#   called directly on a live one:  what that object owns is replaced, and an
#   entry handed out by a map is refused - it is the object the map's identity
#   cache returns for every later lookup, so replacing it would change the map
run_xs_only_test "STORABLE_thaw onto initialized function objects" '
use lcovutil;
exit(0) unless $lcovutil::XS_LOADED;
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("main", 10, 20);
$f->addAlias("main", 3);
my $g = $map->define_function("bar", 30, 40);
$g->addAlias("bar", 5);
my $frozen = $g->STORABLE_freeze(0);
my $stand = $f->cloneWithEndLine(1, 1);
$stand->STORABLE_thaw(0, $frozen);
die "standalone entry: " . $stand->name() . "\n"
    unless $stand->name() eq "bar" && $stand->line() == 30;
die "thawed into an entry owned by a map\n"
    if eval { $f->STORABLE_thaw(0, $frozen); 1 };
die "unexpected message: $@" unless $@ =~ /owned by a FunctionMap/;
die "the map lost its entry\n"
    unless $map->findKey(10)->name() eq "main" && $map->findKey(10)->hit() == 3;
my $alias = $stand->alias("bar");
$alias->STORABLE_thaw(0, $map->findKey(10)->alias("main")->STORABLE_freeze(0));
die "alias: " . $alias->name() . "\n"
    unless $alias->name() eq "main" && $alias->count() == 3;
my $other = FunctionMap->new("other.c");
$other->define_function("baz", 1, 2);
$other->STORABLE_thaw(0, $map->STORABLE_freeze(0));
die "map: " . $other->filename() . "\n"
    unless $other->filename() eq "foo.c" &&
    join(",", sort($other->list_functions())) eq "bar,main";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "Storable round trip of a standalone FunctionEntry" '
use lcovutil;
use Storable qw(dclone);
my $map = FunctionMap->new("foo.c");
my $f = $map->define_function("_Z3fooIiEvT_", 30, 40);
$f->addAlias("ab", 5);
my $stand = $f->cloneWithEndLine(1, 1);
my $c = dclone($stand);
print ref($c), " ", $c->name(), " ", $c->file(), " ", $c->line(), "..",
      $c->end_line(), " hit=", $c->hit(), " [",
      join(",", map({ $_ . "=" . $c->alias($_)->count() }
                    sort($c->aliasNames()))), "]\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "Storable round trip of a differential FunctionEntry" '
use lcovutil;
use Storable qw(dclone);
my $map = FunctionMap->new("foo.c");
my $de = FunctionEntry->new("main", $map, 10, 20);
$de->setCountDifferential([7, "GNC"]);
$de->addAliasDifferential("main", [3, "GIC"]);
$de->addAliasDifferential("neverHit", [undef, "UBC"]);
my $c = dclone($de);
print ref($c), " diff=", 0 + !!$c->is_differential(), " tla=", $c->tla(),
      " hit=", ref($c->hit()) ? join(",", map({ defined($_) ? $_ : "undef" }
                                              @{$c->hit()})) : $c->hit(), "\n";
foreach my $name (sort($c->aliasNames())) {
    my $a = $c->alias($name);
    print "  $name diff=", 0 + !!$a->is_differential(), " count=",
          defined($a->count()) ? $a->count() : "undef", " tla=", $a->tla(),
          "\n";
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_test "Storable round trip of a standalone FunctionAlias" '
use lcovutil;
use Storable qw(dclone freeze thaw);
my $a = FunctionAlias->new("sym", 7);
my $c = dclone($a);
print ref($c), " ", $c->name(), " ", $c->count(), " diff=",
      0 + !!$c->is_differential(), " resolved=", 0 + !!$c->is_resolved(), "\n";
$a->set_differential([9, "GNC"]);
my $d = thaw(freeze($a));
print $d->name(), " ", $d->count(), " ", $d->tla(), " diff=",
      0 + !!$d->is_differential(), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

# The map helpers which define_function and difference use, called with the
# arguments those callers never pass:  an entry the map does not own, an
# undefined call site key - and the stale name which 'difference' leaves
# behind, which define_function then fails to relocate.
run_test "FunctionMap helpers on entries and keys the map does not own" '
use lcovutil;
local $SIG{__WARN__} = sub { };
my $m1 = FunctionMap->new("foo.c");
my $m2 = FunctionMap->new("bar.c");
my $f  = $m1->define_function("f", 10, 20);
my $g  = $m2->define_function("g", 50, 60);
print "relocate foreign=", $m1->_relocate($g, 5), " line=", $g->line(), "\n";
# ..including one which starts on the line one of my own entries does
my $k = $m2->define_function("k", 10, 12);
print "relocate foreign same line=", $m1->_relocate($k, 30), " line=",
      $k->line(), " own=", $f->line(), " keys=",
      join(",", sort { $a <=> $b } $m1->keylist()), "\n";
$m1->_registerName("g", $g);
print "registered=", $m1->findName("g")->name(), " line=",
      $m1->findName("g")->line(), " keys=",
      join(",", sort { $a <=> $b } $m1->keylist()), "\n";
print "relocate own=", $m1->_relocate($f, 7), " line=", $f->line(), "\n";
print "remove undef=", $f->_removeSite(undef), " data=",
      scalar(my @d = $f->callSiteData(undef)), "\n";
my $a = FunctionMap->new("foo.c");
my $b = FunctionMap->new("foo.c");
$a->define_function("h", 10, 20);
$b->define_function("h", 10, 20);
$a->difference($b);
@lcovutil::suppress_function_patterns = (qr/^h$/);
my $h = $a->define_function("h", 5, 20);
print "stale=", (defined($h) ? $h->line() : "undef"), " keys=",
      join(",", $a->keylist()), "\n";
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

run_xs_only_test "STORABLE_thaw of a truncated function payload" '
use lcovutil;
exit(0) unless $lcovutil::XS_LOADED;
my $map = FunctionMap->new("foo.c");
my $stand = FunctionEntry->new("lone", $map, 1, 2);
for my $obj ($stand->alias("lone"), $stand, FunctionMap->new("x.c")) {
    my $p = ref($obj);
    # past the magic and the version, but not the payload
    my $cut = substr($obj->STORABLE_freeze(0), 0, 9);
    die "$p thawed a truncated payload\n"
        if eval { $obj->STORABLE_thaw(0, $cut); 1 };
    die "unexpected message: $@"
        unless $@ =~ /^$p binary deserialization failed/;
}
' || { status=1; [ $KEEP_GOING == 0 ] && exit 1; }

if [ $status -eq 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'xs_9' $LOCAL_COVERAGE
fi

exit $status
