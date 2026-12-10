#! /usr/bin/env bash

# The edge cases of the call site code which the other callgraph tests do not
# reach:  the closing brace rules of the 'brace' filter (see
# lcovutil::_filterBraceCallSites) at the places they give up, per testcase and
# with the summary aliased to its only testcase;  the removals which find a
# testcase without the function;  the option handling of the sample callbacks
# 'scripts/unreach.pm' and 'scripts/criteria.pm';  and the call site helpers of
# lcovutil.pm called directly, under both the XS and the pure Perl data classes.

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf edges.d
    exit 0
fi

WORKDIR=edges.d
source ./setup_common.sh

# The summary records a hand-written section needs, counted from its records -
#   so that the sections below can say only what each scenario is about
withTotals()
{
    awk '
function reset() { fnf = fnh = fncf = fnch = lf = lh = brf = brh = 0 }
BEGIN { reset() }
/^FNL:/  { ++fnf }
/^FNA:/  { split(substr($0, 5), a, ","); if (a[2] > 0) ++fnh }
/^FNC:/  { split(substr($0, 5), a, ","); ++fncf
           if (a[5] != "-" && a[5] > 0) ++fnch }
/^DA:/   { split(substr($0, 4), a, ","); ++lf; if (a[2] > 0) ++lh }
/^BRDA:/ { split(substr($0, 6), a, ","); ++brf
           if (a[4] != "-" && a[4] > 0) ++brh }
/^end_of_record/ {
    printf("FNF:%d\nFNH:%d\nFNCF:%d\nFNCH:%d\n", fnf, fnh, fncf, fnch)
    if (brf) printf("BRF:%d\nBRH:%d\n", brf, brh)
    printf("LF:%d\nLH:%d\n", lf, lh)
    reset()
}
{ print }'
}

# checkLines label file <<expected
#   the 'DA:' records of the given lines of the files which are not headers,
#   per testcase
checkLines()
{
    local label=$1
    local file=$2
    local lines=$3
    if [ ! -f $file ] ; then
        fail $label "$file was not written"
        cat > /dev/null
        return
    fi
    cat > $label.lines.expect
    awk -v want="^DA:($lines)," \
        '/^TN:/ {tn = $0}
         /^SF:/ {sf = $0}
         $0 ~ want && sf !~ /\.h$/ {print tn " " sf " " $0}' \
        $file > $label.lines
    if ! diff -u $label.lines.expect $label.lines ; then
        fail $label "unexpected line records in $file"
    fi
}

# ----------------------------------------------------------------------
echo "*** 1. closing braces the destructor rules do not judge"
# ----------------------------------------------------------------------
# Each function ends in a closing brace with a call site on it:
#   - 'nodata', line 3:  no line before the brace has a count, so there is no
#     preceding executable line to have been hit
#   - 'zero', line 7:  the preceding line was not hit either
#   - 'plainz', line 11:  the only call is not a destructor, and the plain brace
#     rule does not suppress a brace whose count differs from the line before
#   - 'nodaline', line 15:  the call is on a line with no count at all
#   - 'unr', line 19:  the brace is marked unreachable, and was hit anyway
#   - 'msvc', line 23:  an MSVC-mangled destructor ran - so the line did
#   - 'xfile':  the call is written on line 3 of 'proj/e.h', not on a line of
#     this file, so line 27 is a brace without a call site
#   - 'brl', line 31:  the brace has a branch on it, so it is not a brace
#   - 'adj', line 35:  the destructor ran, and the brace takes its count
#   - 'mis', line 39:  no destructor ran in a function all of whose other lines
#     did, so the line goes - with its checksum
# One testcase:  the summary is that testcase's own map, so each change is made
#   once
cat >proj/e.cpp <<'EOF'
void nodata()
{
}
int zero(int n)
{
    use(n);
}
int plainz(int n)
{
    use(n);
}
int nodaline(int n)
{
    use(n);
}
int unr(int n)
{
    use(n);
} // LCOV_UNREACHABLE_LINE
int msvc(int n)
{
    use(n);
}
int xfile(int n)
{
    use(n);
}
int brl(int n)
{
    use(n);
}
int adj(int n)
{
    use(n);
}
int mis(int n)
{
    use(n);
}
Obj::~Obj() {}
int use(int x) { return x; }
Obj::~Obj() {}
EOF

cat >proj/e.h <<'EOF'
inline void frag()
{
}
EOF

cat >e1.body <<'EOF'
TN:t1
SF:proj/e.cpp
FNL:0,1,3
FNA:0,0,nodata
FNC:0,3,1,0,0,Obj::~Obj
FNL:1,4,7
FNA:1,0,zero
FNC:1,7,1,0,0,Obj::~Obj
FNL:2,8,11
FNA:2,1,plainz
FNC:2,11,1,0,2,use
FNL:3,12,15
FNA:3,1,nodaline
FNC:3,15,1,0,1,Obj::~Obj
FNL:4,16,19
FNA:4,1,unr
FNC:4,19,1,0,1,Obj::~Obj
FNL:5,20,23
FNA:5,1,msvc
FNC:5,23,1,0,2,??1Obj@@QEAA@XZ
FNL:6,24,27
FNA:6,1,xfile
FNC:6@0,3,1,0,1,Obj::~Obj
FNL:7,28,31
FNA:7,1,brl
FNC:7,31,1,0,0,Obj::~Obj
FNL:8,32,35
FNA:8,1,adj
FNC:8,35,1,0,2,Obj::~Obj
FNL:9,36,39
FNA:9,1,mis
FNC:9,39,1,0,0,Obj::~Obj
FNL:10,40,40
FNA:10,3,Obj::~Obj
FNL:11,41,41
FNA:11,3,use
FNL:12,42,42
FNA:12,2,??1Obj@@QEAA@XZ
DA:3,0
DA:6,0
DA:7,0
DA:10,1
DA:11,2
DA:14,1
DA:18,1
DA:19,1
DA:22,1
DA:23,0
DA:26,1
DA:27,0
DA:30,1
DA:31,0
BRDA:31,0,0,0
BRDA:31,0,1,0
DA:34,1
DA:35,0
DA:38,1
DA:39,0,abcd
DA:40,3
DA:41,3
DA:42,2
end_of_record
TN:t1
SF:0,proj/e.h
DA:3,0
end_of_record
EOF
withTotals < e1.body > e1.info

BRACE="--filter brace --rc derive_function_end_line=0 --ignore unreachable"
runLcov single --callgraph --branch -a e1.info -o single.info $BRACE
checkLines single single.info '3|7|11|15|19|23|27|31|35|39' <<'EOF'
TN:t1 SF:proj/e.cpp DA:3,0
TN:t1 SF:proj/e.cpp DA:7,0
TN:t1 SF:proj/e.cpp DA:11,2
TN:t1 SF:proj/e.cpp DA:19,1
TN:t1 SF:proj/e.cpp DA:23,2
TN:t1 SF:proj/e.cpp DA:31,0
TN:t1 SF:proj/e.cpp DA:35,2
EOF
# the site on the line which went is recorded on its callee
if [ -f single.info ] && grep -q -E '^FNC:9,' single.info ; then
    fail single "the site on the removed line 39 is still there"
fi
if [ -f single.info ] && \
       ! grep -q -F -e 'FNA:10x0,3,Obj::~Obj' single.info ; then
    fail single "the removed site was not recorded on its callee"
fi

# ----------------------------------------------------------------------
echo "*** 2. the count a brace takes, per testcase"
# ----------------------------------------------------------------------
# The same file, and five more testcases of it, each without something the
#   'adjust' rule reads for line 35:  't2' has no function data, 't3' no 'adj',
#   't4' no site on the line, 't5' a site which was not taken, 't6' no count for
#   the line.  Only 't1' has a destructor count for the brace to take - and the
#   brace in each of the others stays as it was.  The removal of line 39 finds
#   'mis' in 't1' alone
cp e1.body em.body
cat >>em.body <<'EOF'
TN:t2
SF:proj/e.cpp
DA:35,0
end_of_record
TN:t3
SF:proj/e.cpp
FNL:0,1,3
FNA:0,0,nodata
DA:35,0
end_of_record
TN:t4
SF:proj/e.cpp
FNL:8,32,35
FNA:8,0,adj
DA:35,0
end_of_record
TN:t5
SF:proj/e.cpp
FNL:8,32,35
FNA:8,1,adj
FNC:8,35,1,0,0,Obj::~Obj
DA:34,1
DA:35,0
end_of_record
TN:t6
SF:proj/e.cpp
FNL:8,32,35
FNA:8,1,adj
FNC:8,35,1,0,1,Obj::~Obj
DA:34,1
end_of_record
EOF
withTotals < em.body > em.info

runLcov multi --callgraph --branch -a em.info \
    -o multi.info $BRACE --ignore inconsistent
checkLines multi multi.info '35|39' <<'EOF'
TN:t1 SF:proj/e.cpp DA:35,2
TN:t2 SF:proj/e.cpp DA:35,0
TN:t3 SF:proj/e.cpp DA:35,0
TN:t4 SF:proj/e.cpp DA:35,0
TN:t5 SF:proj/e.cpp DA:35,0
EOF

# ----------------------------------------------------------------------
echo "*** 3. a site removed from a testcase which does not have its function"
# ----------------------------------------------------------------------
# Every removal of a site takes it out of each testcase's map which has the
#   caller - and 't2' has none of them:
#   - line 4 is in an excluded region
#   - line 5 calls 'nowhere', which is in no file of the report
#   - line 6 is written in 'proj/gone.h', which is excluded from the report
#   - line 7 has a count which is not known, which the 'unknown_callee_count'
#     filter removes
cat >proj/r.c <<'EOF'
int callee(int x) { return x; }
int caller(int n)
{
    callee(n); /* LCOV_EXCL_LINE */
    nowhere(n);
    callee(n);
    callee(n);
    return n;
}
EOF
cat >proj/gone.h <<'EOF'
EOF
cat >r.body <<'EOF'
TN:t1
SF:proj/r.c
FNL:0,1,1
FNA:0,4,callee
FNL:1,2,9
FNA:1,1,caller
FNC:1,4,5,0,1,callee
FNC:1,5,5,0,1,nowhere
FNC:1@1,6,5,0,1,callee
FNC:1,7,5,0,-,callee
DA:1,4
DA:4,1
DA:5,1
DA:6,1
DA:7,1
DA:8,1
end_of_record
TN:t1
SF:1,proj/gone.h
DA:6,1
end_of_record
TN:t2
SF:proj/r.c
DA:8,1
end_of_record
EOF
withTotals < r.body > r.info

runLcov absent --callgraph -a r.info -o absent.info \
    --filter unknown_callee_count,region --exclude '*/gone.h' \
    --ignore inconsistent
checkCallRecords absent absent.info <<'EOF'
FNCF:0
FNCH:0
FNCF:0
FNCH:0
EOF

# ----------------------------------------------------------------------
echo "*** 4. call data asked for, and none found"
# ----------------------------------------------------------------------
# Ignoring the error turns the metric off, so the call sites are not resolved.
#   No 'FNCF:' either:  an input which counted no calls has measured that there
#   are none, which is not an error
cat >none.info <<'EOF'
TN:t1
SF:proj/r.c
FNL:0,1,1
FNA:0,4,callee
FNF:1
FNH:1
DA:1,4
LF:1
LH:1
end_of_record
EOF
runWarn none 'no call-site data was found in any input file' --callgraph \
    -a none.info -o none.out.info --ignore empty

# ----------------------------------------------------------------------
echo "*** 5. the options of scripts/unreach.pm"
# ----------------------------------------------------------------------
# What the script cannot parse is a usage message, and no callback
UNREACH="$SCRIPT_DIR/unreach.pm"
cat >proj/u.c <<'EOF'
int helper(int x)
{
    return x + 1;
}
int caller(int n)
{
    return helper(n);    // LCOV_EXCLUDE_CALL helper
}
EOF
cat >proj/uinc.h <<'EOF'
    helper(n);    // LCOV_EXCLUDE_CALL helper
EOF
# ..the site on line 1 of 'proj/uinc.h' is written in another file, and the one
#   on line 20 is past the end of the source:  neither has a line of 'proj/u.c'
#   to carry an annotation
cat >u.body <<'EOF'
TN:t1
SF:proj/u.c
FNL:0,1,4
FNA:0,3,helper
FNL:1,5,8
FNA:1,1,caller
FNC:1,7,12,0,1,helper
FNC:1@1,1,5,0,1,helper
FNC:1,20,5,0,1,helper
DA:1,3
DA:3,3
DA:5,1
DA:7,1
end_of_record
TN:t1
SF:1,proj/uinc.h
DA:1,1
end_of_record
EOF
withTotals < u.body > u.info

for opt in --bogus --help extra ; do
    checkFail uopt$opt 'usage:' --callgraph -a u.info -o uopt.info \
        --unreachable-script $UNREACH,$opt
done

# '--callgraph' alone, and the call data the only data:  the sites written
#   elsewhere and past the end are kept, and the annotated one goes
runWarn ucg "unknown line '20'" --callgraph -a u.info -o ucg.info \
    --unreachable-script $UNREACH,--callgraph --ignore range
checkCallRecords ucg ucg.info <<'EOF'
FNC:1@0,1,5,0,1,helper
FNC:1,20,5,0,1,helper
FNCF:2
FNCH:2
FNCF:0
FNCH:0
EOF

# '--callgraph' in a run which is not measuring calls, and MC/DC coverage as
#   the only other type:  neither has anything to exclude - and there is no
#   MC/DC data either
for opt in ,--callgraph ,--mcdc '' ; do
    runWarn umcdc$opt 'MC/DC coverage enabled but no corresponding' --mcdc \
        -a u.info -o umcdc.info --unreachable-script $UNREACH$opt --ignore empty
done

# ----------------------------------------------------------------------
echo "*** 6. the options of scripts/criteria.pm"
# ----------------------------------------------------------------------
# An argument which is not an option is an error when the script is a callback
checkFail crit 'unexpected option' --summary u.info \
    --criteria-script $SCRIPT_DIR/criteria.pm,extra
# ..and so is an option which it does not know
checkFail critopt 'unexpected option' --summary u.info \
    --criteria-script $SCRIPT_DIR/criteria.pm,--bogus

# ----------------------------------------------------------------------
echo "*** 6a. more removals of a site"
# ----------------------------------------------------------------------
# '--branch' given to the unreachable script, in a call graph run:  there is no
#   branch data to exclude
runWarn ubr 'branch coverage enabled but no corresponding' \
    --callgraph --branch -a u.info -o ubr.info \
    --unreachable-script $UNREACH,--callgraph,--branch --ignore range,empty

# with '--checksum', the brace on line 39 is removed along with its checksum
runLcov cksum --callgraph --branch -a e1.info -o cksum.info --checksum \
    --filter brace --rc derive_function_end_line=0 \
    --ignore unreachable,version,version
if [ -f cksum.info ] && grep -q -E '^DA:39,' cksum.info ; then
    fail cksum "line 39 is still there"
fi

# the function which carries a brace site is erased
runLcov erase --callgraph --branch -a em.info -o erase.info $BRACE \
    --ignore inconsistent --erase-functions '^adj$'
if [ -f erase.info ] && grep -q -E '^FNA:[0-9]+,[0-9]+,adj$' erase.info ; then
    fail erase "'adj' is still there"
fi

# ----------------------------------------------------------------------
echo "*** 7. the call site helpers, called directly"
# ----------------------------------------------------------------------
# Each fragment runs once with the XS data classes and once with the pure Perl
#   ones, and both have to print what is expected
runPerl()
{
    # runPerl label perl-code <<expected
    local label=$1
    local code=$2
    cat > $label.expect
    if [ ! -f $LCOV_HOME/lib/lcovutil.pm ] ; then
        # an installed lcov:  there is no library directory to point perl at
        return 0
    fi
    for backend in xs pure ; do
        local pure=
        [ $backend == pure ] && pure=1
        LCOV_PURE_PERL=$pure perl $PERL_COVER_ARGS -I$LCOV_HOME/lib \
            -e "$code" 2>&1 | grep -v '^Devel::Cover: ' > $label.$backend
        if ! diff -u $label.expect $label.$backend ; then
            fail $label "unexpected output from the $backend backend"
        fi
    done
}

# A map of one file:  'main' calls 'f' at 10:1 and 'g' at 11:1, and 'f' and 'g'
#   are called.  Prepended to the fragments which use it
BUILD='
use lcovutil;
sub build {
    my $map = FunctionMap->new("a.c");
    my $m = $map->define_function("main", 9, 20);
    $m->addAlias("main", 1);
    $m->addCallSite(10, 1, 0, 3, "f");
    $m->addCallSite(11, 1, 0, 2, "g");
    my $f = $map->define_function("f", 30, 31);
    $f->addAlias("f", 4);
    my $g = $map->define_function("g", 40, 41);
    $g->addAlias("g", 0);
    return $map;
}
sub show { print join(" ", map({ $_ // "undef" } @_)), "\n" }
# a per-testcase collection which only answers keylist and value:  one testcase
#   without a map, and the ones it is given
package Tests;
sub new { my ($class, %maps) = @_; return bless {%maps}, $class }
sub keylist { return sort(keys(%{$_[0]})) }
sub value { return $_[0]->{$_[1]} }
package main;
'

runPerl counts "$BUILD"'
show(lcovutil::site_count_unknown(undef), lcovutil::site_count_value(undef),
     lcovutil::add_site_count(3, undef), lcovutil::add_site_count(undef, "-"));
print lcovutil::coverpointName("nosuchtype"), "\n";
' <<'EOF'
1 0 3 undef
nosuchtype
EOF

runPerl external "$BUILD"'
my $map  = build();
my $main = $map->findKey(9);
my ($site) =
    grep({ ($main->callSiteData($_))[4] eq "f" } $main->callSiteKeys());
my $other = FunctionMap->new("a.c");
$other->define_function("f", 30, 31)->addAlias("f", 1);
my $tests = Tests->new(a => undef, b => $other, c => $map);
my $e = lcovutil::external_call("a.c", "f", undef, $tests, 9, $site);
show($e->[0], $e->[1], $e->[2],
     map({ "$_=$e->[3]->{$_}" } sort(keys(%{$e->[3]}))));
$e = lcovutil::external_call("a.c", "f", 5, undef, 9, $site);
show($e->[0], $e->[1], $e->[2], scalar(keys(%{$e->[3]})));
' <<'EOF'
a.c f - c=3
a.c f 5 0
EOF

# A site key no map has, a function key the summary does not have, and a site
#   the summary does not have and a testcase does:  only the last is removed,
#   and with no callee to read there is no call to record
runPerl exclude "$BUILD"'
my $map  = build();
my $main = $map->findKey(9);
my ($site) =
    grep({ ($main->callSiteData($_))[4] eq "g" } $main->callSiteKeys());
my $empty = FunctionMap->new("a.c");
$empty->define_function("main", 9, 20)->addAlias("main", 1);
my $tests = Tests->new(a => undef, b => $empty);
@lcovutil::excludedCallSites = ();
show(lcovutil::excludeCallSite($tests, $map, 9, "nosuchsite"),
     lcovutil::excludeCallSite($tests, $map, 99, $site),
     scalar(@lcovutil::excludedCallSites));
$tests = Tests->new(a => undef, b => $map);
show(lcovutil::excludeCallSite($tests, $empty, 9, $site),
     scalar(@lcovutil::excludedCallSites), scalar($main->callSiteKeys()));
' <<'EOF'
0 0 0
1 0 1
EOF

# A caller whose count is not known, and a function which was not entered but
#   has callers both known and outside the report
runPerl classify "$BUILD"'
my $map = build();
my $main = $map->findKey(9);
my $f = $map->findKey(30)->alias("f");
$f->clear_callers();
$f->add_caller($main, 10, 1, 0, undef);
show(lcovutil::classify_callers($f));
my $g = $map->findKey(40)->alias("g");
$g->clear_callers();
$g->add_caller($main, 11, 1, 0, 2);
$g->add_external_calls(1);
show(lcovutil::classify_callers($g));
' <<'EOF'
4 undef 0 undef
3 0 0 0
EOF

# Forgetting what a map does not have
runPerl forget "$BUILD"'
my $map = build();
show(0 + $map->_removeKey(99), 0 + $map->_unregisterName("nosuchname"));
' <<'EOF'
0 0
EOF

# The summary, with every type named rather than taken from the options
runPerl summary "$BUILD"'
my $trace = TraceFile->new();
$trace->print_summary(1, 0, 0, 0);
' <<'EOF'
Summary coverage rate:
  source files: 0
  lines.......: no data found
  functions...: no data found
EOF

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'callgraph_edges' $LOCAL_COVERAGE 0
fi

exit $STATUS
