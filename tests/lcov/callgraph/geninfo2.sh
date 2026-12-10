#! /usr/bin/env bash

# Capturing callgraph coverage from a real compiler:  the cases 'geninfo.sh'
# leaves out because the compiler or gcov produces them too rarely to write a
# fixture for.  Each is either a source the compiler is asked to build, or what
# the compiler and gcov wrote, changed on its way into geninfo:  the callgraph
# info edited in place, and gcov's output by 'mutgcov.pl', a '--gcov-tool' which
# runs the real gcov and changes what it reports.
#
#   1. the 'pure' and 'const' declarations, in the spellings and layouts the
#      reader has to find them in - and the ones it must not
#   2. callgraph info a compiler did not quite write:  a label which is not a
#      location, a declaration at line 0
#   3. gcov's call data, in the shapes geninfo accepts but this gcov never
#      emits for this fixture
#   4. a '.gcno' reached through a symbolic link, and objects with no
#      callgraph info at all
#   5. the cache of a '.ci' which several copies share:  stored by one worker
#      and found by the next, and not stored after all
#   6. the '.ci' removed between finding it and reading it
#   7. gcov's output read from files rather than from its standard output
#   8. a relative source name which climbs out of two directories

source ../../common.tst

export LC_ALL=C

# This directory is shared with other testcases, so run in a private one
SRCDIR=`pwd`
if [ "x$COVER" != "x" ] ; then
    # a bare '--coverage' leaves COVER_DB relative to the invocation directory
    case "$COVER_DB" in
        /*) ;;
        *)  COVER_DB="$SRCDIR/$COVER_DB"
            export PYCOV_DB="${COVER_DB}_py"
            PERL_COVER_ARGS="-MDevel::Cover=-db,${COVER_DB},-coverage,statement,branch,condition,subroutine,-silent,1 "
            COVER="perl $PERL_COVER_ARGS"
            ;;
    esac
fi

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf geninfo2.d
    exit 0
fi

rm -rf geninfo2.d
mkdir geninfo2.d
cd geninfo2.d || exit 1

LCOV_OPTS="$PARALLEL $PROFILE"

STATUS=0

fail()
{
    # $1 = scenario label, $2.. = what went wrong
    local label=$1
    shift
    echo "ERROR ($label): $*"
    STATUS=1
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
}

expect()
{
    # $1 = label, $2 = actual, $3 = expected
    if ! diff -u $3 $2 ; then
        fail $1 "unexpected result"
    fi
}

# the call records of a '.info' as <caller index>|<callee>|<count>, sorted
calls()
{
    grep -E '^FNC:' $1 | sed -E 's/^FNC:([^,]*),[^,]*,[^,]*,[^,]*,([^,]*),(.*)$/\1|\3|\2/' |
        sort
}

# A feature probe, as in 'geninfo.sh'
cat >probe.c <<'EOF'
int main(void) { return 0; }
EOF
if ! ${CC} --coverage -fcallgraph-info=su,da -O0 -c probe.c -o probe.o \
     2>probe.log || [ ! -f probe.ci ] ; then
    echo "compiler '${CC}' does not support -fcallgraph-info" \
         "- skipping callgraph capture test"
    cat probe.log
    exit 0
fi
GCOV_VER=`${GCOV} --version 2>/dev/null | head -1 | sed -e 's/.* //'`
IFS='.' read -r -a GVER <<< "$GCOV_VER"
if [ "${GVER[0]}" -lt 14 ] ; then
    echo "gcov '${GCOV}' is version $GCOV_VER - skipping callgraph capture test"
    exit 0
fi

# ----------------------------------------------------------------------
echo "*** 1. how a 'pure' declaration is spelled and laid out"
# ----------------------------------------------------------------------
# The callees are defined in another unit, built without coverage, so the
#   callgraph info points at the declarations here:
#   - 'gp' is declared in the C23 spelling, '[[gnu::pure]]';
#   - 'ni' has an attribute which is not 'pure':  its calls are counted;
#   - 'eofpure' is declared on the last line of a header which does not end the
#     declaration - the ';' is in the file which includes it - so the reader
#     runs out of file before it finds the end;
#   - 'longdecl' is declared over more lines than the reader looks at, so its
#     attribute is not seen.  That is a limit and not a fix:  the call has no
#     arc and reads as a mismatch, and the message names the callee.
#   'other' calls nothing pure:  its sites are kept as they are.
mkdir pure
cat >pure/eof.h <<'EOF'
int eofpure(int x) __attribute__((pure))
EOF
cat >pure/lib.c <<'EOF'
int gp(int x) { return x; }
int ni(int x) { return x; }
int longdecl(int a, int b, int c, int d, int e, int f) { return a; }
int eofpure(int x) { return x; }
int zero(int x) { return x; }
EOF
cat >pure/pd.c <<'EOF'
#include "eof.h"
;
[[gnu::pure]] int gp(int x);
__attribute__((noinline)) int ni(int x);
int
longdecl(int a,
         int b,
         int c,
         int d,
         int e,
         int f) __attribute__((pure));
int zero(int x);
int other(int x)
{
    return ni(x) + zero(x);
}
int main(int argc, char **argv)
{
    int t = gp(argc);
    t += longdecl(1, 2, 3, 4, 5, 6);
    t += eofpure(argc);
    t += other(argc);
    return t == 0;
}
EOF
if ! ( cd pure && ${CC} -std=c2x --coverage -fcallgraph-info=su,da -O0 -c pd.c &&
       ${CC} -c lib.c && ${CC} --coverage pd.o lib.o -o pd && ./pd ) \
       > pure_build.log 2>&1 || [ ! -f pure/pd.ci ] ; then
    echo "compiler '${CC}' cannot build the 'pure' fixture - skipping it"
    cat pure_build.log
else
    # ..and the two things a compiler does not write but the reader is careful
    #   about:  'zero' declared at line 0, which no file has, and an edge whose
    #   label is not a location - which is no call site.  And a call site in a
    #   file named '0', a name which is false to perl
    perl -i -pe 's/(label: "zero\\n[^:"]*):\d+:/$1:0:/;
                 s/(sourcename: "[^"]*_sub_I_[^"]*" targetname: "[^"]*" label: )"[^"]*"/$1"<built-in>"/;
                 s/(sourcename: "[^"]*_sub_D_[^"]*" targetname: "[^"]*" label: )"[^":]*:/$1"0:/' \
        pure/pd.ci
    if ! grep -q -F -e 'pd.c:0:' pure/pd.ci ||
       ! grep -q -F -e 'label: "<built-in>"' pure/pd.ci ||
       ! grep -q -E 'label: "0:[0-9]+:[0-9]+"' pure/pd.ci ; then
        fail pure_edit "could not edit the callgraph info:" `cat pure/pd.ci`
    fi
    $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph -v --ignore-errors inconsistent \
        -o pure.info pure 2>&1 | tee pure.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail pure "geninfo failed:" `grep -E 'ERROR' pure.log`
    fi
    if ! grep -q -F -e "dropped 2 call site(s) to 2 function(s) declared 'pure' or 'const' (eofpure, gp)" \
            pure.log ; then
        fail pure "'gp' and 'eofpure' were not both dropped:" \
            `grep -F -e "declared 'pure'" pure.log`
    fi
    if ! grep -q -F -e "The call(s) with no arc go to: longdecl." pure.log ; then
        fail pure_long "the call to 'longdecl' was not reported:" \
            `grep -E '(ERROR|WARNING)' pure.log`
    fi
    # 'main' is dropped for the mismatch;  'other' keeps both of its calls
    cat >pure.expected <<'EOF'
0|ni|1
0|zero|1
EOF
    calls pure.info > pure.actual
    expect pure pure.actual pure.expected
fi

# ----------------------------------------------------------------------
echo "*** 2. gcov's call data, in the shapes geninfo accepts"
# ----------------------------------------------------------------------
# 'g's calls are all in an '#include'd fragment, which gcov reports with no
#   function, and the first of them under 'g's own line as well:  the fixture of
#   'geninfo.sh' scenario 13.  'mutgcov.pl' then changes what gcov says
mkdir frag
cat >frag/helper.c <<'EOF'
int f(int x)
{
    return x + 1;
}
int h(int x)
{
    return x * 2;
}
EOF
cat >frag/body.inc <<'EOF'
    int a = f(x);
    int b = h(x);
    return a + b;
EOF
cat >frag/m.c <<'EOF'
extern int f(int);
extern int h(int);
static int g(int x)
{
#include "body.inc"
}
int main(void)
{
    return g(3) == 10 ? 0 : 1;
}
EOF

MUTGCOV="$SRCDIR/mutgcov.pl"
export REAL_GCOV=$GCOV

# capture 'frag' through 'mutgcov.pl'
#   $1 = label, $2 = what to change, $3.. = more geninfo options
mutated()
{
    local label=$1
    local mutate=$2
    shift 2
    MUTATE=$mutate $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph \
        --gcov-tool $MUTGCOV --callgraph-partial-data \
        --ignore-errors inconsistent "$@" -o $label.info frag 2>&1 |
        tee $label.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail $label "geninfo failed:" `grep -E 'ERROR' $label.log`
    fi
}

if ! ( cd frag &&
       ${CC} --coverage -fcallgraph-info=su,da -O0 m.c helper.c -o m &&
       ./m ) ; then
    fail build_frag "could not build or run the '#include'd body fixture"
else
    $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph -o frag.info frag 2>&1 |
        tee frag.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail frag "geninfo failed:" `grep -E 'ERROR' frag.log`
    fi
    calls frag.info > frag.calls

    # A line with no calls may leave the key out, and a gcov which does not
    #   offer '--stdout' writes the JSON to a file:  the same capture
    mutated nocalls nocalls
    mutated nostdout nostdout
    for t in nocalls nostdout ; do
        if [ -f frag.info ] && ! diff -u frag.info $t.info ; then
            fail $t "the capture differs"
        fi
    done

    # One arc under two lines of its function:  one call, and one count
    mutated dupcall dupcall
    calls dupcall.info > dupcall.calls
    expect dupcall dupcall.calls frag.calls

    # A call with no count is a call which was not made
    mutated noreturned noreturned
    calls noreturned.info | sed -E 's/\|[0-9]+$/|0/' > noreturned.expected
    calls noreturned.info > noreturned.calls
    expect noreturned noreturned.calls noreturned.expected
    if ! grep -q -E '^FNC:' noreturned.info ; then
        fail noreturned "the calls are gone"
    fi

    # Every call of the fragment also reported under 'g's own line - so 'g'
    #   has an arc of each block already, and the fragment's lines claim them -
    #   and then the same with no counts at all
    mutated own own:m.c:3
    calls own.info > own.calls
    expect own own.calls frag.calls
    mutated own_noret own:m.c:3,noreturned
    if ! grep -q -E '^FNC:' own_noret.info ; then
        fail own_noret "the calls are gone"
    fi

    # 'g' reports no call of its own:  the fragment's lines are its only
    #   calls, which the callgraph info gives to it - and one of them reported
    #   under the fragment's next line too, which is still one arc
    mutated orphan orphan:g
    calls orphan.info > orphan.calls
    expect orphan orphan.calls frag.calls
    mutated orphan_copy orphan:g,copy:body.inc:1:2
    if ! grep -q -E '^FNC:' orphan_copy.info ; then
        fail orphan_copy "the calls are gone"
    fi

    # A call gcov attributes to no function, at a line the callgraph info has
    #   no edge at:  nothing says whose it is
    mutated noedge orphan:g,copy:body.inc:1:3
    if ! grep -q -E '^FNC:.*,g$' noedge.info ; then
        fail noedge "the call of 'g' is gone"
    fi

    # 'g' has its own arc of each of the fragment's blocks, but with another
    #   count:  not the fragment's arc, so not claimed - and not given to 'g'
    #   either, which has an arc of that block already
    mutated recount own:m.c:3,recount:m.c:3
    if grep -q -E '^FNC:.*,1,f$' recount.info ; then
        fail recount "the fragment's count was taken:" \
            `grep -E '^FNC' recount.info`
    fi

    # gcov's standard output which is not its JSON is fatal too, and is named
    #   for what it is
    MUTATE=garbage $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph \
        --gcov-tool $MUTGCOV -o garbage_out.info frag 2>&1 |
        tee garbage_out.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        fail garbage_out "geninfo did not fail on unreadable gcov output"
    fi
    if ! grep -q -F -e "Unrecognized JSON output format in gcov's standard output" \
            garbage_out.log ; then
        fail garbage_out "the unreadable output was not named:" \
            `grep -E '(ERROR|WARNING)' garbage_out.log`
    fi

    # ----------------------------------------------------------------------
    echo "*** 3. gcov's output read from files"
    # ----------------------------------------------------------------------
    # '--preserve' asks for the files, so gcov's standard output is not read.
    #   A file which is not gcov's JSON is reported by name, and is fatal..
    MUTATE=garbage $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph \
        --gcov-tool $MUTGCOV --preserve -o garbage.info frag 2>&1 |
        tee garbage.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        fail garbage "geninfo did not fail on an unreadable gcov file"
    fi
    if ! grep -q -E 'Unrecognized JSON output format in .*\.gcov\.json\.gz' \
            garbage.log ; then
        fail garbage "the unreadable file was not named:" \
            `grep -E '(ERROR|WARNING)' garbage.log`
    fi
    # ..and a gcov which writes the text format leaves the callgraph info
    #   with nothing to pair against:  the capture has no call records
    mutated text text --preserve --ignore-errors format,version
    if [ ! -f text.info ] || grep -q -E '^FNC' text.info ; then
        fail text "call records from a capture which has no call data"
    fi
    if ! grep -q -E '^SF:.*m\.c$' text.info ; then
        fail text "the text format capture lost its data"
    fi

    # ----------------------------------------------------------------------
    echo "*** 4. a '.gcno' reached through a symbolic link"
    # ----------------------------------------------------------------------
    # The '.ci' is beside the file the link names, not beside the link
    mkdir lnk
    ln -s `pwd`/frag/m-m.gcno lnk/m-m.gcno
    cp frag/m-m.gcda lnk/m-m.gcda
    $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph -o lnk.info lnk 2>&1 |
        tee lnk.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail lnk "geninfo failed:" `grep -E 'ERROR' lnk.log`
    fi
    if grep -q -F -e 'no callgraph info' lnk.log ||
       ! grep -q -E '^FNC:' lnk.info ; then
        fail lnk "the callgraph info was not found through the link"
    fi
fi

# ..and two objects with no callgraph info:  said once, not once per object.
#   Serially, in one process, which is where the second object is told
mkdir noci
cp frag/m.c frag/helper.c frag/body.inc noci
if ! ( cd noci && ${CC} --coverage -O0 m.c helper.c -o m && ./m ) ; then
    fail build_noci "could not build or run the fixture without callgraph info"
else
    env -u LCOV_FORCE_PARALLEL \
        $COVER $GENINFO_TOOL $LCOV_OPTS --parallel 1 --callgraph \
        --ignore-errors unsupported -o noci.info noci 2>&1 | tee noci.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail noci "geninfo failed:" `grep -E 'ERROR' noci.log`
    fi
    COUNT=`grep -c -F -e 'no callgraph info for' noci.log`
    if [ 1 != "$COUNT" ] ; then
        fail noci "expected the missing callgraph info to be said once, got $COUNT"
    fi
fi

# A fragment '#include'd into two functions:  each has an edge at its lines,
#   and nothing chooses between them - its calls stay unattributed
mkdir twice
cp frag/helper.c frag/body.inc twice
cat >twice/m.c <<'EOF'
extern int f(int);
extern int h(int);
static int g1(int x)
{
#include "body.inc"
}
static int g2(int x)
{
#include "body.inc"
}
int main(void)
{
    return g1(3) + g2(3) == 20 ? 0 : 1;
}
EOF
if ! ( cd twice &&
       ${CC} --coverage -fcallgraph-info=su,da -O0 m.c helper.c -o m &&
       ./m ) ; then
    fail build_twice "could not build or run the twice '#include'd fixture"
else
    $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph --callgraph-partial-data \
        --ignore-errors inconsistent -o twice.info twice 2>&1 | tee twice.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail twice "geninfo failed:" `grep -E 'ERROR' twice.log`
    fi
    # 'main' calls both, which is not in doubt
    if ! grep -q -E '^FNC:.*,1,g1$' twice.info ||
       ! grep -q -E '^FNC:.*,1,g2$' twice.info ; then
        fail twice "the calls of 'main' are gone:" `grep -E '^FNC' twice.info`
    fi
fi

# ----------------------------------------------------------------------
echo "*** 5. the parse of a shared '.ci', kept between the workers"
# ----------------------------------------------------------------------
# Three copies of one object tree, hard links to one '.gcno' and '.ci', and two
#   workers:  the third copy is captured after one of the first two has made
#   the directory the parse is kept in
mkdir shard shard/obj shard/a shard/b shard/c
cat >shard/s.c <<'EOF'
int f(int x)
{
    return x + 1;
}
int main(int argc, char **argv)
{
    return f(argc) == 2 ? 0 : 1;
}
EOF
if ! ( cd shard &&
       ${CC} --coverage -fcallgraph-info=su,da -O0 -c `pwd`/s.c -o obj/s.o &&
       ${CC} --coverage obj/s.o -o obj/s &&
       cd obj && ./s && for d in a b c ; do cp s.gcda ../$d &&
       ln s.gcno s.ci ../$d || exit 1 ; done ) ; then
    fail build_shard "could not build or run the copied object tree fixture"
else
    $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph --parallel 2 \
        --rc geninfo_chunk_size=1 -o shard.info shard/a shard/b shard/c 2>&1 |
        tee shard.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail shard "geninfo failed:" `grep -E 'ERROR' shard.log`
    fi
    if ! grep -q -E '^FNC:.*,3,f$' shard.info ; then
        fail shard "the three copies' calls were not all counted:" \
            `grep -E '^FNC' shard.info`
    fi

    # ..and a parse which is stored but cannot be put in place is not kept:  the
    #   next copy parses again.  The rename is made to fail from inside the
    #   process, by a module which is not itself to be covered
    mkdir -p hook_lib
    cat >hook_lib/NoRename.pm <<'EOF'
package NoRename;
BEGIN {
    *CORE::GLOBAL::rename = sub($$) {
        if ($_[1] =~ m{/callgraph/}) {
            $! = 28;    # ENOSPC
            return 0;
        }
        return CORE::rename($_[0], $_[1]);
    };
}
1;
EOF
    PERL5OPT="-I`pwd`/hook_lib -MNoRename" \
        DEVEL_COVER_OPTIONS="-ignore,NoRename" \
        $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph --parallel 1 -v \
        -o norename.info shard/a shard/b 2>&1 | tee norename.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail norename "geninfo failed:" `grep -E 'ERROR' norename.log`
    fi
    if grep -q -F -e "--callgraph-coverage: keeping the parse of" norename.log ||
       grep -q -F -e "--callgraph-coverage: reusing the parse of" norename.log
    then
        fail norename "a parse which could not be put in place was kept"
    fi
    if ! grep -q -E '^FNC:.*,2,f$' norename.info ; then
        fail norename "the two copies' calls were not both counted:" \
            `grep -E '^FNC' norename.info`
    fi

    # ----------------------------------------------------------------------
    echo "*** 6. the '.ci' removed between finding it and reading it"
    # ----------------------------------------------------------------------
    # Another process of the build can remove it at any time;  here the 'stat'
    #   which looks at its links does, from inside the process again
    mkdir gone
    cp shard/a/s.gcda shard/a/s.gcno shard/a/s.ci gone
    cat >hook_lib/Vanish.pm <<'EOF'
package Vanish;
BEGIN {
    *CORE::GLOBAL::stat = sub(;*) {
        my $f = @_ ? $_[0] : $_;
        unlink($f) if !ref($f) && $f =~ m{/gone/[^/]*\.ci$};
        return CORE::stat($f);
    };
}
1;
EOF
    PERL5OPT="-I`pwd`/hook_lib -MVanish" \
        DEVEL_COVER_OPTIONS="-ignore,Vanish" \
        $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph --parallel 1 \
        -o gone.info gone 2>&1 | tee gone.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        fail gone "geninfo did not fail on the missing callgraph info"
    fi
    if ! grep -q -F -e "cannot read callgraph info" gone.log ; then
        fail gone "the missing callgraph info was not reported:" \
            `grep -E '(ERROR|WARNING)' gone.log`
    fi

    # Demangling, in a unit which calls nothing it does not define:  no
    #   external name to ask the demangler about.  The edges to the coverage
    #   runtime are the only external ones the compiler wrote, and they are
    #   taken out
    mkdir local
    cp shard/a/s.gcda shard/a/s.gcno shard/a/s.ci local
    sed -i -e '/targetname: "__gcov_/d' local/s.ci
    $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph --demangle-cpp \
        -o local.info local 2>&1 | tee local.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail local "geninfo failed:" `grep -E 'ERROR' local.log`
    fi
    if ! grep -q -E '^FNC:.*,1,f$' local.info ; then
        fail local "the call did not pair:" `grep -E '^FNC' local.info`
    fi
fi

# ----------------------------------------------------------------------
echo "*** 7. a relative source name which climbs out of two directories"
# ----------------------------------------------------------------------
# '../../s.c':  the second '..' has only a '..' before it, which it cannot
#   collapse into
mkdir -p climb/a/b
cp shard/s.c climb
if ! ( cd climb/a/b &&
       ${CC} --coverage -fcallgraph-info=su,da -O0 -c ../../s.c -o s.o &&
       ${CC} --coverage s.o -o s && ./s ) ; then
    fail build_climb "could not build or run the '../..' fixture"
else
    $COVER $GENINFO_TOOL $LCOV_OPTS --callgraph -o climb.info climb/a/b 2>&1 |
        tee climb.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail climb "geninfo failed:" `grep -E 'ERROR' climb.log`
    fi
    if grep -q -E '(ERROR|WARNING)' climb.log ; then
        fail climb "the capture was not silent:" \
            `grep -E '(ERROR|WARNING)' climb.log`
    fi
    if ! grep -q -E '^FNC:.*,1,f$' climb.info ; then
        fail climb "the call did not pair:" `grep -E '^FNC' climb.info`
    fi
fi

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

cd $SRCDIR
if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    cover $COVER_DB > cover.log 2>&1
    ${LCOV_HOME}/bin/perl2lcov -o perlcov.info --test-name geninfo2 \
        --version-script $GET_VERSION $COVER_DB \
        --ignore inconsistent,range,unsupported
    echo "see 'perlcov.info'"
fi

exit $STATUS
