# Sourced by each part of the parallel_fail test (parallel_fail.sh,
#   parallel_fail2.sh, parallel_fail3.sh) after '../../common.tst', with WORKDIR
#   set to that part's own working directory:  the guards, the helpers and the
#   input generators the parts share.  The parts run concurrently, so each one
#   works in its own WORKDIR and writes nothing to this directory.
#
#   parallel_fail.sh   site 2 (chunk-split read)
#   parallel_fail2.sh  site 1 (filter worklist), site 3 (merge segments) and
#                      site 4 (geninfo chunks)
#   parallel_fail3.sh  site 5 (genhtml scheduler) and the wait-status decode
#
# Exercise the failure arms of every fork/join loop in the toolchain:  a fork()
#   which fails, a child which the OS kills, and a child which leaves no
#   serialized data behind.  None of these is reachable by running the tools
#   normally - they need a machine which has really run out of process slots or
#   memory - so 'lcovutil::fork_child' injects them on request:
#
#     LCOV_FORCE_FORK_FAIL=N   the next N fork() calls report failure
#     LCOV_FORCE_CHILD_KILL=N  the next N children SIGKILL themselves before
#                              doing any work
#     LCOV_FORCE_NO_DUMP=N     the next N children exit(0) before doing any
#                              work, so the parent finds nothing to merge
#     LCOV_FORCE_ORPHAN=N      the next N forks leave behind an extra process
#                              which the parent is not tracking, which is what
#                              a callback module that leaks a child looks like
#     LCOV_FORCE_OOM_MSG=N     the next N children write an out-of-memory
#                              complaint to the log the parent reads and exit
#                              non-zero without being signalled (geninfo only)
#     LCOV_FORCE_BAD_DATA=N    the next N children exit(0) after leaving data
#                              behind which the parent can read but cannot use
#     LCOV_FORCE_STORE_FAIL=N  the next N children cannot write the data they
#                              computed, which is what a full or read-only
#                              filesystem looks like (ForkManager::fork_one)
#     LCOV_FORCE_CHILD_FAIL=N  the next N children leave their data and then
#                              exit non-zero (ForkManager::fork_one;  site 5)
#     LCOV_FORCE_THROTTLE_WAIT=N the next N times a memory-throttled loop
#                              dispatches while one of its children is still
#                              running, it waits as though memory were short
#                              (ForkManager::throttle;  sites 4 and 5)
#
#   There are five such loops and each one is driven here:
#     site 1  TraceFile::_processFilterWorklist  ('lcov -a --filter', >50 files)
#     site 2  AggregateTraces::_parallel_parse   ('lcov -a', input split into
#                                                 chunks)
#     site 3  AggregateTraces::merge segments    ('lcov -a', one segment per
#                                                 testcase, no chunk split)
#     site 4  geninfo's compute-chunk loop
#     site 5  genhtml's compute-job scheduler
#
#   In each case the assertions are:
#     - the unit is put back on the worklist and the run still succeeds
#     - the retried run produces exactly what the un-injected run produced
#     - the message says which unit failed, and why:  'killed by OS' only for a
#       child which was signalled, never for one which exited
#     - the same unit failing more than 'max_fork_fails' times escalates to
#       ERROR_PARALLEL instead of being retried forever, and that error is
#       ignorable
#     - a process which the parent never forked is reported and otherwise
#       ignored:  it is not one of ours, so it does not reduce the number of
#       children we are still waiting for, and the run still produces
#       everything
#
#   ..and, at the end, the decoding of the wait status which every one of those
#   messages is built from:  a child which was signalled and dumped core.
#
#   The escalation case is what genhtml could not do:  it passed the retry count
#   to 'report_fork_failure' in the wrong argument slot, so the count it tested
#   was always the literal 0 and a job which failed every time was rescheduled
#   forever.

if ! type ${CC} >/dev/null 2>&1 ; then
    echo "Missing tool: ${CC}" >&2
    exit 2
fi

if [ 'x' == "x$LCOV_TOOL" ] ; then
    LCOV_TOOL=${LCOV_HOME}/bin/lcov
    GENINFO_TOOL=${LCOV_HOME}/bin/geninfo
    GENHTML_TOOL=${LCOV_HOME}/bin/genhtml
fi

# Each case below chooses which of the five loops the injected failure lands in,
#   and LCOV_FORCE_PARALLEL moves that choice:  it makes the read split its
#   input where this test wants the read to be serial, and it makes a child fork
#   filter workers of its own - so the injected failure would be spent
#   somewhere other than the loop the case is about.  The suite runs the whole
#   testsuite with the variable set, so drop it rather than let it decide.
unset LCOV_FORCE_PARALLEL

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
    if ! grep -E "$3" $2 >/dev/null ; then
        cat $2
        fail $1 "expected /$3/ in $2"
    fi
}

reject_msg()
{
    # $1 = label, $2 = logfile, $3 = extended regexp which must NOT appear
    if grep -E "$3" $2 >/dev/null ; then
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

expect_same()
{
    # $1 = label, $2 = reference file, $3 = the file the injected run wrote
    if [ ! -f $3 ] ; then
        fail $1 "$3 was not written"
    elif ! diff $2 $3 ; then
        fail $1 "the retried run produced different data"
    fi
}

# 'fork_fail_timeout' is how long the parent sleeps before re-trying;  every
#   case here injects several failures, so leave it at 0 rather than spend the
#   default 10 seconds per failure.  'max_fork_fails' is left alone except in
#   the escalation cases, which set it explicitly.
IGN="--ignore-errors fork --rc fork_fail_timeout=0"
LOW="--rc max_fork_fails=2 $IGN"
# an untracked process is ERROR_CHILD rather than ERROR_FORK:  nothing failed,
#   the parent just reaped something which was not its own
ORPHAN="--ignore-errors child"

#-----------------------------------------------------------------------
# the inputs:  one large tracefile for the chunk-split read and the filter
#   worklist, two small ones for the per-testcase segment path, and a real
#   capture for geninfo and genhtml.  Each part makes only the ones it reads.
#-----------------------------------------------------------------------
GEN_INFO=$SRCDIR/../parallel_parse/gen_info.pl

build_capture()
{
    cat > cc1.c <<'EOF'
int fa(int x){ if (x > 0) return 1; return 0; }
int main(){ return fa(1) - 1; }
EOF
    cat > cc2.c <<'EOF'
int fb(int x){ if (x > 1) return 2; return 0; }
EOF
    ${CC} --coverage -c cc1.c cc2.c
    ${CC} --coverage cc1.o cc2.o -o a.out
    ./a.out
}

finish()
{
    # $1 = this part's name, for the coverage report
    # Every requeue says why:  a client which asks - geninfo reuses the id of a
    #   chunk it never managed to fork - used to be handed nothing, and perl
    #   said so in every log whose run retried anything.
    local log
    for log in *.log ; do
        reject_msg ${log%.log} $log 'Use of uninitialized value'
    done

    echo "*** done"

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
