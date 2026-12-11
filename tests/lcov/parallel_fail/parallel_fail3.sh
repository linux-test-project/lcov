#!/bin/bash
set +x

# Failure injection into the fork/join loops - part 3 of 3:  site 5, genhtml's
#   compute jobs, and the decode of a wait status with the core flag set.
#   See parallel_fail_common.sh for what the test is about.

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf parallel_fail3.d
    exit 0
fi

WORKDIR=parallel_fail3.d
source ./parallel_fail_common.sh

# the report reads the capture which part 2 checks:  remake it here
build_capture
$COVER $GENINFO_TOOL . --parallel 4 --rc geninfo_dedicate_segment_size=1 \
    --ignore empty -o cap_base.info > cap_base.log 2>&1 ||
    fail cap_base "the capture site 5 reads failed"

#-----------------------------------------------------------------------
# site 5:  genhtml's compute jobs.  The tiny line estimate and threshold give
#   each source file a segment of its own
#-----------------------------------------------------------------------
REPORT="--parallel 4 --rc dedicate_segment_line_estimate=1 \
        --rc dedicate_segment_threshold=1 --ignore empty,inconsistent"

# genhtml's HTML carries a timestamp, so compare the coverage it reported
#   rather than the files it wrote.  The per-directory lines are printed as the
#   children are merged, which is whatever order they finish in, so sort.
report_summary()
{
    grep -E '^  (lines|functions|branches)' $1 | sort
}

echo "*** site 5: report, no injected failure"
$COVER $GENHTML_TOOL cap_base.info $REPORT -o rpt_base > rpt_base.log 2>&1
expect_status rpt_base $? 0

echo "*** site 5: fork() fails twice"
LCOV_FORCE_FORK_FAIL=2 $COVER $GENHTML_TOOL cap_base.info $REPORT $IGN \
    -o rpt_ff > rpt_ff.log 2>&1
expect_status rpt_ff $? 0
expect_msg rpt_ff rpt_ff.log \
    '\(fork\) fork\(\) syscall failed while trying to process segment [0-9]+'
if ! diff <(report_summary rpt_base.log) <(report_summary rpt_ff.log) ; then
    fail rpt_ff "the run whose fork failed reported different coverage"
fi

echo "*** site 5: a compute child killed by the OS"
LCOV_FORCE_CHILD_KILL=1 $COVER $GENHTML_TOOL cap_base.info $REPORT $IGN \
    -o rpt_ck > rpt_ck.log 2>&1
expect_status rpt_ck $? 0
expect_msg rpt_ck rpt_ck.log '\(fork\) .*compute job [0-9]+ \(child [0-9]+\)'
if [ ! -f rpt_ck/index.html ] ; then
    fail rpt_ck "the retried run wrote no report"
fi
if ! diff <(report_summary rpt_base.log) <(report_summary rpt_ck.log) ; then
    fail rpt_ck "the retried run reported different coverage"
fi

echo "*** site 5: a compute child leaves no serialized data"
LCOV_FORCE_NO_DUMP=1 $COVER $GENHTML_TOOL cap_base.info $REPORT $IGN \
    -o rpt_nd > rpt_nd.log 2>&1
expect_status rpt_nd $? 0
expect_msg rpt_nd rpt_nd.log \
    'compute job [0-9]+ \(child [0-9]+\): serialized data .* not found'
if ! diff <(report_summary rpt_base.log) <(report_summary rpt_nd.log) ; then
    fail rpt_nd "the retried run reported different coverage"
fi

echo "*** site 5: a child which reports success but leaves unusable data"
# the data is readable, so there is nothing to retry:  the job is simply never
#   merged, and the report which would have been missing those pages is not
#   written at all
LCOV_FORCE_BAD_DATA=1 $COVER $GENHTML_TOOL cap_base.info $REPORT \
    -o rpt_bd > rpt_bd.log 2>&1
expect_nonzero rpt_bd $?
expect_msg rpt_bd rpt_bd.log 'unable to deserialize .*dumper_[0-9]+'
expect_msg rpt_bd rpt_bd.log 'returned non-zero exit status 1'
reject_msg rpt_bd rpt_bd.log 'due to signal'

echo "*** site 5: a process the parent never forked"
LCOV_FORCE_ORPHAN=1 $COVER $GENHTML_TOOL cap_base.info $REPORT $ORPHAN \
    -o rpt_orph > rpt_orph.log 2>&1
expect_status rpt_orph $? 0
expect_msg rpt_orph rpt_orph.log 'found unknown process [0-9]+ while waiting'
if ! diff <(report_summary rpt_base.log) <(report_summary rpt_orph.log) ; then
    fail rpt_orph "the run with an orphan reported different coverage"
fi

echo "*** site 5: the memory throttle waits for a running job"
LCOV_FORCE_THROTTLE_WAIT=1 $COVER $GENHTML_TOOL cap_base.info $REPORT -v \
    -o rpt_tw > rpt_tw.log 2>&1
expect_status rpt_tw $? 0
expect_msg rpt_tw rpt_tw.log \
    'LCOV_FORCE_THROTTLE_WAIT memory constraint violated: waiting.  [0-9]+ remaining'
if ! diff <(report_summary rpt_base.log) <(report_summary rpt_tw.log) ; then
    fail rpt_tw "the run which waited reported different coverage"
fi

echo "*** site 5: a child which leaves its data and then exits non-zero"
# the parent does not read the data of a child which failed, so the message
#   says that the job's data could not be used
LCOV_FORCE_CHILD_FAIL=1 $COVER $GENHTML_TOOL cap_base.info $REPORT \
    -o rpt_cf > rpt_cf.log 2>&1
expect_nonzero rpt_cf $?
expect_msg rpt_cf rpt_cf.log \
    "\(child\) genhtml: 'compute job [0-9]+: unable to deserialize .*dumper_[0-9]+': child [0-9]+ returned non-zero exit status 1"

echo "*** site 5: a job which is killed every time is not rescheduled forever"
# This is the one which needs the retry count to reach 'report_fork_failure':
#   with the count stuck at 0 the comparison against max_fork_fails is never
#   true, every kill is just another reschedule, and the run either finishes as
#   though nothing had happened or never finishes at all.
LCOV_FORCE_CHILD_KILL=20 $COVER $GENHTML_TOOL cap_base.info $REPORT $LOW \
    -o rpt_esc > rpt_esc.log 2>&1
expect_nonzero rpt_esc $?
expect_msg rpt_esc rpt_esc.log \
    'ERROR: \(parallel\) [0-9]+ consecutive fork\(\) failures'

#-----------------------------------------------------------------------
# the wait status itself:  a child which was killed by a signal AND dumped
#   core.  The signal number is the low 7 bits of the status and 0x80 is the
#   'dumped core' flag, so a mask of 0xFF turns SIGSEGV into "signal 139", for
#   which $Config{sig_name} has no entry at all - the name comes out empty and
#   lcov's own library complains about an uninitialized value while building
#   its message.
# This one is a direct call rather than an injected failure:  whether a core is
#   actually written depends on the process's core size limit, which the
#   testsuite does not control, so a child which really dumped core cannot be
#   arranged here.  Both decoders are called, because both had the mask.
#-----------------------------------------------------------------------
cat > status.pl <<'EOF'
use strict;
use warnings;
use lcovutil;

# ERROR_PARALLEL ignored, so that the message is reported and the probe lives
#   long enough to call the second decoder
my ($signum) = @ARGV;
$lcovutil::tool_name = 'lcov';
$lcovutil::ignore[$lcovutil::ERROR_PARALLEL] = 1;
my $status = $signum | 0x80;    # killed by $signum, and dumped core
lcovutil::report_exit_status($lcovutil::ERROR_PARALLEL, 'aggregate segment 0',
                             $status, 'child 12345', '');
# ..and the signal this one returns is what the caller retries on:  there is no
#   output to print, so name a prefix which has no log or err file
print('report_child_output returned ' .
          lcovutil::report_child_output('.', 'nosuchprefix', 12345, $status,
                                        'aggregate segment 0', 0, 0) .
          "\n");
EOF

for sig in 11:SIGSEGV 6:SIGABRT ; do
    signum=${sig%:*}
    signame=${sig#*:}
    perl $PERL_COVER_ARGS -I$LCOV_HOME/lib status.pl $signum \
        > status_$signum.log 2>&1
    expect_status status_$signum $? 0
    expect_msg status_$signum status_$signum.log \
        "died due to signal $signum \($signame\)"
    expect_msg status_$signum status_$signum.log \
        "report_child_output returned $signum"
    # the core flag is not part of the signal number, and a signal number which
    #   does not exist has no name to print
    reject_msg status_$signum status_$signum.log "signal $(($signum | 0x80))"
    reject_msg status_$signum status_$signum.log '\(SIG\)'
    reject_msg status_$signum status_$signum.log 'uninitialized value'
done

finish parallel_fail3
