# common utility for testing - mainly argument parsing

CLEAN_ONLY=0
COVER=

PARALLEL='--parallel 0'
PROFILE="--profile"
LOCAL_COVERAGE=1
KEEP_GOING=0

# ---------------------------------------------------------------------------
# Portable helpers
# ---------------------------------------------------------------------------

# BSD 'wc -l' left-pads its output, so a literal string comparison against an
# expected count fails even when the counts are numerically equal.  Always
# compare '$(count_lines FILE)' - awk prints a clean number everywhere.
# BSD/macOS has 'md5' (stdout) but not the GNU 'md5sum' that was forked in
# legacy scripts; compute the identical lowercase hex digest in-process using
# perl Digest::MD5 so tests agree with the tools on every platform.
compute_md5_hex()
{
    perl -MDigest::MD5 -e '
        $SIG{PIPE} = q{IGNORE};
        my $name = @ARGV && $ARGV[0] ne q{-} ? $ARGV[0] : q{-};
        binmode STDIN;
        my $self = Digest::MD5->new;
        $self->add(do { local $/; my $fh = $name eq q{-} ? *STDIN : do { open my $h, q{<}, $name or die qq{md5: $name: $!}; $h }; <$fh> });
        print $self->hexdigest, chr(10);
    ' "$@"
}

count_lines()
{
    awk 'END { print NR }' "$@"
}

# Prints the best way to invoke the python Coverage.py module - empty when
# the package isn't installed (callers should then SKIP, not fail).
find_python_coverage()
{
    if command -v coverage >/dev/null 2> /dev/null ; then
        echo "coverage"
    elif command -v python3-coverage >/dev/null 2> /dev/null ; then
        echo "python3-coverage"
    elif python3 -m coverage --version >/dev/null 2> /dev/null ; then
        echo "python3 -m coverage"
    fi
}

# The Devel::Cover options of every instrumented testsuite process:
#   'perl $(perl_cover_args DB) script ...'.
#   Coverage data goes to DB (when XS is enabled)  or DB_pp (if the process
#   runs under LCOV_PURE_PERL).
#   Without the suffix, an XS process and a pure-Perl one cannot share a
#   database without losing pure-Perl coverage when XS overwrites the pure perl
#   coverage data. See tests/lib/LcovTestCover.pm.
LCOV_TEST_LIB=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib
perl_cover_args()
{
    echo "-I${LCOV_TEST_LIB} -MLcovTestCover=-db,$1,-coverage,statement,branch,condition,subroutine,-silent,1"
}

# xs_inc:  the -I options which put the build of the XS extension for the
#   'perl' on PATH on the include path - the one lcovutil.pm would load - or
#   nothing when there is no such build.  An extension built for a different
#   perl must not be put there as perl will exit if it tries to load an
#   incompatible version
xs_inc()
{
    local build
    build=`LCOV_PURE_PERL=1 perl -I"$LCOV_HOME/lib" -e '
        require lcovutil;
        my ($build) = lcovutil::find_xs_build("$ARGV[0]/lib/LcovUtil");
        print($build // "");' "$LCOV_HOME"`
    if [ -n "$build" ] ; then
        echo "-I$build/lib -I$build/arch"
    fi
}

# the coverage databases a testcase writes to DB (for the XS processes) or
# DB_pp (for the pure-Perl ones).  see 'perl_cover_args'
cover_dbs()
{
    echo "$1 ${1}_pp"
}

# perl_cover_info OUT DB [perl2lcov options]
#   Write the coverage data a testcase wrote to DB into OUT.  The XS and the
#   pure-Perl database are translated separately - each has one consistent
#   structure - to OUT_xs.info and OUT_pp.info (less OUT's '.info'), and
#   the two are then merged.
#   A database with no runs in it is skipped:  a testcase which runs only one
#   backend can still leave the other one's database behind - for example, a
#   process which died while loading - and perl2lcov rejects an empty
#   database, which would lose the data from the other.
#   'cover' runs with -nogcov:  otherwise it runs gcov over any .gcda files it
#   finds - those of an instrumented XS build - and leaves the .gcov files in
#   the testcase directory.
perl_cover_info()
{
    local out=$1
    local db=$2
    shift 2
    local base=${out%.info}
    local info=
    local kind=xs
    local d
    for d in $(cover_dbs $db) ; do
        if [ -d $d/runs ] && [ -n "$(ls -A $d/runs)" ] ; then
            cover -nogcov $d >> cover.log 2>&1
            ${LCOV_HOME}/bin/perl2lcov -o ${base}_${kind}.info $d "$@" ||
                return 1
            info="$info -a ${base}_${kind}.info"
        fi
        kind=pp
    done
    if [ "x$info" == 'x' ] ; then
        echo "perl_cover_info: no coverage database '$db'"
        return 1
    fi
    ${LCOV_HOME}/bin/lcov -o $out $info --branch --ignore inconsistent
}

#echo "CMD:  $0 $@"

while [ $# -gt 0 ] ; do

    OPT=$1
    shift
    case $OPT in

        --clean | clean )
            CLEAN_ONLY=1
            ;;

        -v | --verbose | verbose )
            set -x
            ;;

        --keep-going | -k )
            KEEP_GOING=1
            ;;

        --coverage )
            if [[ "$1"x != 'x' && $1 != "-"*  ]] ; then
               COVER_DB=$1
               LOCAL_COVERAGE=0
               shift
            else
                COVER_DB='cover_db.dat'
            fi
            export PYCOV_DB="${COVER_DB}_py"
            PERL_COVER_ARGS="$(perl_cover_args ${COVER_DB}) "
            COVER="perl $PERL_COVER_ARGS"

            # A coverage run which was killed - a Ctrl-C, the harness
            # per-test timeout, the OOM killer - can leave a zero-length
            # 'digests' file behind:  Devel::Cover writes that file by
            # unlinking it, re-creating it empty and only then encoding into
            # it, and its reader checks that the file exists but not that it
            # has any content.  From then on every instrumented process using
            # this database aborts in BEGIN with "bad Sereal decoder usage",
            # so the testcase fails with whatever symptom that produces - an
            # exit status it did not expect, a tool which appears to have done
            # nothing - and stays failed on every later run until the database
            # is removed by hand.  The file is only a cache mapping a source
            # digest to the name coverage is recorded under, so dropping it
            # costs nothing:  Devel::Cover writes it again at exit.
            for db in $(cover_dbs "$COVER_DB") ; do
                if [ -d "$db" ] && [ -f "$db/digests" ] &&
                   [ ! -s "$db/digests" ] ; then
                    echo "removing empty $db/digests left by a killed run"
                    rm -f "$db/digests"
                fi
            done

            if [ '' != "${COVERAGE_COMMAND}" ] ; then
                CMD=${COVERAGE_COMMAND}
            else
                CMD='coverage'
                which $CMD
                if [ 0 != $? ] ; then
                    CMD='python3-coverage' # ubuntu?
                fi
            fi
            if ! command -v "$CMD" > /dev/null 2> /dev/null ; then
                if [ "python3 -m coverage" != "$CMD" ] &&
                   ! python3 -m coverage --version >/dev/null 2> /dev/null ; then
                    # Not a bug in the tools - run without coverage
                    #   instrumentation (see runtests.py: a missing Coverage.py
                    #   also counts as a platform skip there).
                    echo "python Coverage.py package not installed - running without runtime instrumentation"
                    CMD=''
                fi
            fi

            if [ '' != "$CMD" ] ; then
                PYCOVER="COVERAGE_FILE=$PYCOV_DB $CMD run --branch --append"
            fi
            ;;

        --home | -home )
            LCOV_HOME=$1
            shift
            if [ ! -f $LCOV_HOME/bin/lcov ] ; then
                echo "LCOV_HOME '$LCOV_HOME' does not exist"
                exit 1
            fi
            ;;

        --no-parallel )
            PARALLEL=''
            ;;

        --no-profile )
            PROFILE=''
            ;;

        --llvm )
            LLVM=1
            # the clang which is on the PATH:  the caller sets up the
            #   toolchain
            if ! command -v clang++ >/dev/null 2>&1 ; then
                echo "SKIP: --llvm:  no clang++ on the PATH"
                exit 0
            fi
            CXX="clang++"
            ;;

        * )
            echo "Error: unexpected option '$OPT'"
            exit 1
            ;;
    esac
done

if [[ "x" == ${LCOV_HOME}x ]] ; then
       if [ -f ../../../bin/lcov ] ; then
           LCOV_HOME=../../..
       else
           LCOV_HOME=../../../../releng/coverage/lcov
       fi
fi
LCOV_HOME=`(cd ${LCOV_HOME} ; pwd)`

if [[ ! ( -d $LCOV_HOME/bin && -d $LCOV_HOME/lib && -x $LCOV_HOME/bin/genhtml && ( -f $LCOV_HOME/lib/lcovutil.pm || -f $LCOV_HOME/lib/lcov/lcovutil.pm ) ) ]] ; then
    echo "LCOV_HOME '$LCOV_HOME' seems not to be valid"
    exit 1
fi

export PATH=${LCOV_HOME}/bin:${LCOV_HOME}/share:${PATH}
export MANPATH=${MANPATH}:${LCOV_HOME}/man

ROOT=`pwd`
PARENT=`(cd .. ; pwd)`
if [ -f $LCOV_HOME/scripts/getp4version ] ; then
    SCRIPT_DIR=$LCOV_HOME/scripts
else
    # running test from lcov install
    SCRIPT_DIR=$LCOV_HOME/share/lcov/support-scripts
    MD5_OPT='--version-script --md5'
fi
if [ 'x' == "x$GENHTML_TOOL" ] ; then
    GENHTML_TOOL=${LCOV_HOME}/bin/genhtml
    LCOV_TOOL=${LCOV_HOME}/bin/lcov
    GENINFO_TOOL=${LCOV_HOME}/bin/geninfo
    GENPNG_TOOL=${LCOV_HOME}/bin/genpng
    SPREADSHEET_TOOL=${SCRIPT_DIR}/spreadsheet.py
    LLVM2LCOV_TOOL=${LCOV_HOME}/bin/llvm2lcov
    PERL2LCOV_TOOL=${LCOV_HOME}/bin/perl2lcov
    PY2LCOV_TOOL=${LCOV_HOME}/bin/py2lcov
    XML2LCOV_TOOL=${LCOV_HOME}/bin/xml2lcov
    JACOCO2LCOV_TOOL=${LCOV_HOME}/bin/jacoco2lcov
    HTML2LCOV_TOOL=${LCOV_HOME}/bin/html2lcov
fi

# --------------------------------------------------------------------------
# Keep the gcov the tools capture with matched to the compiler the testcases
# build with.
#
# A testcase compiles its fixture with $CC or $CXX and then captures it with
# geninfo, whose gcov is whatever 'gcov' PATH happens to find first.  Those are
# the same toolchain only by convention:  'module load gcc/N' puts the matching
# gcc and gcov on PATH together, but naming a compiler directly - 'make
# CC=/usr/bin/gcc check' - leaves geninfo reading gcc 8's .gcno with, say, gcc
# 16's gcov.  The .gcno version tags do not match, geninfo raises
# ERROR_VERSION, and every test which captures real data fails for a reason
# which has nothing to do with what it tests.
#
# A compiler's own gcov is its sibling, so when that exists and reports a
# different version from the one on PATH, capture with it instead:
# 'geninfo_gcov_tool' goes on the capture tools below, where an explicit
# '--gcov-tool' still overrides it.  When the two agree - the usual case - $GCOV
# is simply the gcov already on PATH and nothing about the run changes.
#
# One gcov cannot match two toolchains, so if $CC and $CXX turn out to be
# different ones there is no setting which serves both:  $CC wins and the other
# is reported, because a C++ testcase failing on a .gcno version tag is a great
# deal harder to recognise than a line saying which gcov the run chose.
#
# $GCOV is exported because a testcase which asks gcov about itself has to ask
# the same one:  tests/lcov/coverage/geninfo.sh decides from 'gcov --help'
# whether the capture it is about to check can work at all, and answering that
# from the wrong gcov is as wrong as reading with it.
# --------------------------------------------------------------------------
GCOV=$(command -v gcov 2>/dev/null)
GCOV_TOOL_RC=
MATCHED_GCOV=
MATCHED_COMPILER=
for COMPILER in "${CC:-gcc}" "${CXX:-g++}" ; do
    RESOLVED=$(command -v "$COMPILER" 2>/dev/null)
    # a compiler named with flags ('CC=gcc -m32'), or one whose directory has
    #   no gcov of its own (a ccache wrapper, say), tells us nothing
    if [ -z "$RESOLVED" ] || [ ! -x "$(dirname "$RESOLVED")/gcov" ] ; then
        continue
    fi
    SIBLING=$(dirname "$RESOLVED")/gcov
    if [ -z "$MATCHED_GCOV" ] ; then
        MATCHED_GCOV=$SIBLING
        MATCHED_COMPILER=$RESOLVED
    elif [ "$SIBLING" != "$MATCHED_GCOV" ] ; then
        echo "warning: '$RESOLVED' is not the toolchain of '$MATCHED_COMPILER'"
        echo "warning: capturing with '$MATCHED_GCOV' - testcases built with" \
             "'$RESOLVED' may fail on the .gcno version"
    fi
done
if [ -n "$MATCHED_GCOV" ] && [ "$MATCHED_GCOV" != "$GCOV" ] &&
   [ "$("$MATCHED_GCOV" --version 2>/dev/null | head -1)" != \
     "$("$GCOV" --version 2>/dev/null | head -1)" ] ; then
    echo "using gcov '$MATCHED_GCOV' to match compiler '$MATCHED_COMPILER'"
    GCOV=$MATCHED_GCOV
    GCOV_TOOL_RC="--rc geninfo_gcov_tool=$GCOV"
fi
export GCOV
if [ -n "$GCOV_TOOL_RC" ] ; then
    LCOV_TOOL="$LCOV_TOOL $GCOV_TOOL_RC"
    GENINFO_TOOL="$GENINFO_TOOL $GCOV_TOOL_RC"
    # $LCOV is $LCOV_TOOL plus the testsuite lcovrc - it comes from
    #   common.mak, so it exists only when the test was started by 'make'
    if [ -n "$LCOV" ] ; then
        LCOV="$LCOV $GCOV_TOOL_RC"
    fi
fi

# is this git or P4?
IS_GIT=0
IS_P4=0
git -C . rev-parse > /dev/null 2>&1
if [ 0 == $? ] ; then
    # this is git
    IS_GIT=1
else
    p4 have ... > /dev/null 2>&1
    if [ 0 == $? ] ; then
        IS_P4=1
    fi
fi

if [ "$IS_GIT" == 1 ] || [ "$IS_P4" == 0 ] ; then
    USE_GIT=1
    GET_VERSION=${SCRIPT_DIR}/gitversion.pm
    GET_VERSION_EXE=${SCRIPT_DIR}/gitversion
    ANNOTATE=${SCRIPT_DIR}/gitblame.pm
else
    USE_P4=1
    GET_VERSION=${SCRIPT_DIR}/getp4version
    GET_VERSION_EXE=${SCRIPT_DIR}/getp4version
    ANNOTATE=${SCRIPT_DIR}/p4annotate.pm
fi
CRITERIA=${SCRIPT_DIR}/criteria
SELECT=${SCRIPT_DIR}/select.pm

function check_tla_css()
{
    # $1 = a genhtml report directory.  Zero if every differential-category class
    #   which any page in the report uses has a rule in that report's stylesheet.
    # A class with no rule is a silent failure:  the cell renders as ordinary
    #   text, in a column whose whole purpose is the color, and nothing warns.
    #   The list of categories which can appear in the data is not the list which
    #   is presented - an unreachable coverpoint is categorized 'ECC'/'EUC'
    #   whether or not there is a baseline to compare against - so this is worth
    #   asserting of any report rather than of one option combination
    local dir=$1
    local css=$dir/gcov.css
    if [ ! -f "$css" ] ; then
        echo "check_tla_css: no stylesheet in '$dir'"
        return 1
    fi
    local rc=0
    local class
    for class in `find $dir -name '*.html' -print0 |
                  xargs -0 -r grep -h -o -E 'class="[^"]+"' |
                  sed -e 's/class="//' -e 's/"$//' | tr ' ' '\n' |
                  grep -E '^tla(Bg)?[A-Z]' | sort -u` ; do
        if ! grep -E -q "(^|[[:space:]])(td|span|a)\.$class([^A-Za-z0-9]|\$)" \
            $css ; then
            echo "check_tla_css: no rule for '$class' in '$css'"
            rc=1
        fi
    done
    return $rc
}

function clean_cover()
{
    if [ "x$COVER" != 'x' ] && [ 0 != $LOCAL_COVERAGE ] ; then
        for db in $(cover_dbs $COVER_DB) ; do
            if [ -d $db ] ; then
                cover -delete -db $db
            fi
        done
        rm -rf $PYCOV_DB
        rm -f cover.log
    fi
}

function generate_coverage()
{
    TESTNAME=$1
    LOCAL_COVERAGE=$2
    PYCOV_COVERAGE=$3

    INFO_FILES='perlcov.info'
    echo "Generating coverage report for $TESTNAME"
    if [ "$PYCOV_COVERAGE" == 1 ] ; then
	echo ${LCOV_HOME}/bin/py2lcov -o pycov.info --test-name $TESTNAME --version-script $GET_VERSION $PYCOV_DB
	${LCOV_HOME}/bin/py2lcov -o pycov.info --test-name $TESTNAME --version-script $GET_VERSION $PYCOV_DB
	INFO_FILES="$INFO_FILES pycov.info"
    fi
    if [ 0 != "$LOCAL_COVERAGE" ] ; then
        rm -f cover.log
        perl_cover_info perlcov.info $COVER_DB --test-name $TESTNAME --version-script $GET_VERSION --ignore inconsistent
        ${LCOV_HOME}/bin/genhtml -o html_report $INFO_FILES --branch --flat --show-navigation --show-proportion --version-script $GET_VERSION --annotate-script $ANNOTATE --parallel --ignore empty,usage,inconsistent
        echo "see HTML report 'html_report'"
    fi
}
