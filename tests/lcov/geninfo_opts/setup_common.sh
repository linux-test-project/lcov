# ============================================================================
# setup_common.sh -- shared setup for the geninfo option tests.
#
# geninfo is run directly - under $COVER - rather than through 'lcov
#   --capture', which system()s geninfo and so would leave it uninstrumented.
#   The scenarios are the option and error paths of the capture which no other
#   testcase reaches.  Split into parts which run in parallel:
#   part1: option handling - gcov tool arguments, test name, compatibility
#          modes, output to stdout and one .info per data file, input sort,
#          chunk size, the progress report, verbose gcov output
#   part2: finding the files - '--substitute' and '--build-directory' for a
#          .gcno somewhere else, missing and unreadable .gcno, '--filter
#          missing', a gcov from another compiler release, LLVM's gcov, and
#          the '.gcno' reader of a gcov which has no intermediate format
#
# This file is *sourced* by each part after it has sourced ../../common.tst.
#   It creates and cd's into the part's private working directory (WORKDIR,
#   set by the caller) so that the parts cannot collide on their file names.
# ============================================================================

if [ -z "$WORKDIR" ] ; then
    echo "setup_common.sh: WORKDIR not set" >&2
    exit 1
fi

if ! type ${CC} >/dev/null 2>&1 ; then
    echo "Missing tool: ${CC}" >&2
    exit 2
fi

if [ 'x' == "x$GENINFO_TOOL" ] ; then
    LCOV_TOOL=${LCOV_HOME}/bin/lcov
    GENINFO_TOOL=${LCOV_HOME}/bin/geninfo
fi

SRCDIR=`pwd`
rm -rf $WORKDIR
mkdir $WORKDIR
cd $WORKDIR || exit 1
if [ "x$COVER" != "x" ] ; then
    # a bare '--coverage' leaves COVER_DB relative to the invocation directory:
    #   give each part a database of its own, in its own working directory
    case "$COVER_DB" in
        /*) ;;
        *)  COVER_DB="`pwd`/$COVER_DB"
            export PYCOV_DB="${COVER_DB}_py"
            PERL_COVER_ARGS="$(perl_cover_args ${COVER_DB}) "
            COVER="perl $PERL_COVER_ARGS"
            ;;
    esac
fi

clean_cover

GENINFO="$COVER $GENINFO_TOOL"

# major version of the gcov geninfo will use - $GCOV comes from common.tst
GCOV_MAJOR=`${GCOV:-gcov} --version 2>/dev/null | head -1 | \
    sed -e 's/([^)]*)//g' | grep -oE '[0-9]+\.[0-9]+' | head -1 | cut -d. -f1`
if [ -z "$GCOV_MAJOR" ] ; then
    GCOV_MAJOR=0
fi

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

expect_msg()
{
    # $1 = label, $2 = logfile, $3 = extended regexp which has to appear in it
    if ! grep -E -- "$3" $2 >/dev/null ; then
        cat $2
        fail $1 "expected /$3/ in $2"
    fi
}

reject_msg()
{
    # $1 = label, $2 = logfile, $3 = extended regexp which must NOT appear
    if grep -E -- "$3" $2 >/dev/null ; then
        cat $2
        fail $1 "unexpected /$3/ in $2"
    fi
}

expect_status()
{
    # $1 = label, $2 = the status we got, $3 = the status we wanted
    if [ "$2" != "$3" ] ; then
        fail $1 "exit status $2, expected $3"
    fi
}

expect_nonzero()
{
    # $1 = label, $2 = the status we got
    if [ "$2" == 0 ] ; then
        fail $1 "exit status 0, expected a failure"
    fi
}

expect_file()
{
    # $1 = label, $2 = file which has to exist and hold a 'SF:' record
    if [ ! -f $2 ] ; then
        fail $1 "$2 was not written"
    elif ! grep -q '^SF:' $2 ; then
        cat $2
        fail $1 "$2 has no SF: record"
    fi
}

# build_fixture DIR N:  N small C files f0.c .. f<N-1>.c and a main.c calling
#   each of them, compiled one object per source in DIR (so that each source
#   has its own .gcda and .gcno there), linked, and run once
build_fixture()
{
    local dir=$1
    local n=$2
    local i
    mkdir -p $dir
    (
        cd $dir || exit 1
        local calls='0'
        for (( i = 0 ; i < n ; i++ )) ; do
            printf 'int f%d(int x)\n{\n  if (x > %d)\n    return x;\n  return 0;\n}\n' \
                $i $i > f$i.c
            echo "int f$i(int);" >> decl.h
            calls="$calls + f$i(c)"
        done
        printf '#include "decl.h"\nint main(int c, char **v)\n{\n  return (%s) > 1000;\n}\n' \
            "$calls" > main.c
        for f in *.c ; do
            ${CC} --coverage -c $f || exit 1
        done
        ${CC} --coverage -o a.out *.o || exit 1
        ./a.out
    ) || fail build "unable to build the fixture in $dir"
}

finish()
{
    # $1 = this part's name, for the coverage report
    local log
    for log in *.log ; do
        [ -f $log ] || continue
        reject_msg ${log%.log} $log 'Use of uninitialized value'
    done

    if [ $STATUS == 0 ] ; then
        echo "Tests passed"
    else
        echo "Tests failed"
    fi

    if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
        generate_coverage $1 $LOCAL_COVERAGE 0
    fi

    exit $STATUS
}
