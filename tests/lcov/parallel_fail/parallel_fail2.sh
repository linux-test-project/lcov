#!/bin/bash
set +x

# Failure injection into the fork/join loops - part 2 of 3:  site 1, the
#   filter worklist, site 3, the per-testcase merge segments, and site 4,
#   geninfo's compute chunks.
#   See parallel_fail_common.sh for what the test is about.

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf parallel_fail2.d
    exit 0
fi

WORKDIR=parallel_fail2.d
source ./parallel_fail_common.sh

perl $GEN_INFO many.info 60 40
perl $GEN_INFO a.info 4 20
perl $GEN_INFO b.info 4 20
# ..and a copy of the second one with a record which cannot be parsed, so that a
#   segment child exits non-zero rather than being signalled
BAD_LINE=`grep -n '^DA:' b.info | tail -1 | cut -d: -f1`
awk -v n=$BAD_LINE '{ print (NR == n ? "DA:oops" : $0) }' b.info > bad.info
build_capture

#-----------------------------------------------------------------------
# site 1:  the filter worklist.  'parallel_parse_min_lines=0' keeps the read
#   serial - so the filters run in the parent, which forks a worker per chunk
#   of the 60 files rather than filtering in the read children
#-----------------------------------------------------------------------
FILTER="--parallel 4 --rc parallel_parse_min_lines=0 --filter blank,brace"

echo "*** site 1: filter worklist, no injected failure"
$COVER $LCOV_TOOL -a many.info $FILTER -o filt_base.info > filt_base.log 2>&1
expect_status filt_base $? 0
expect_msg filt_base filt_base.log 'Filter: chunkSize [0-9]+ nChunks [0-9]+'

echo "*** site 1: two filter children killed by the OS"
LCOV_FORCE_CHILD_KILL=2 $COVER $LCOV_TOOL -a many.info $FILTER $IGN \
    -o filt_ck.info > filt_ck.log 2>&1
expect_status filt_ck $? 0
expect_msg filt_ck filt_ck.log \
    'filter segment [0-9]+: killed by OS - possibly due to out-of-memory'
expect_msg filt_ck filt_ck.log 'filter: a child was killed for want of memory'
expect_same filt_ck filt_base.info filt_ck.info

echo "*** site 1: two filter children leave no serialized data"
LCOV_FORCE_NO_DUMP=2 $COVER $LCOV_TOOL -a many.info $FILTER $IGN \
    -o filt_nd.info > filt_nd.log 2>&1
expect_status filt_nd $? 0
expect_msg filt_nd filt_nd.log \
    'filter segment [0-9]+: serialized data .*dumper_[0-9]+ not found'
reject_msg filt_nd filt_nd.log 'killed by OS'
# a child which left nothing behind did not run out of memory
reject_msg filt_nd filt_nd.log 'for want of memory'
expect_same filt_nd filt_base.info filt_nd.info

echo "*** site 1: fork() fails twice"
LCOV_FORCE_FORK_FAIL=2 $COVER $LCOV_TOOL -a many.info $FILTER $IGN \
    -o filt_ff.info > filt_ff.log 2>&1
expect_status filt_ff $? 0
expect_msg filt_ff filt_ff.log \
    '\(fork\) fork\(\) syscall failed while trying to process filter chunk'
# a unit which never ran is not a sign of too little memory
reject_msg filt_ff filt_ff.log 'for want of memory'
expect_same filt_ff filt_base.info filt_ff.info

echo "*** site 1: a process the parent never forked"
LCOV_FORCE_ORPHAN=1 $COVER $LCOV_TOOL -a many.info $FILTER $ORPHAN \
    -o filt_orph.info > filt_orph.log 2>&1
expect_status filt_orph $? 0
expect_msg filt_orph filt_orph.log 'found unknown process [0-9]+ while waiting'
expect_same filt_orph filt_base.info filt_orph.info


#-----------------------------------------------------------------------
# site 3:  one segment per testcase.  Two inputs, each with its own testname,
#   and 'parallel_parse_min_lines=0' so that the read is not chunk-split
#   instead
#-----------------------------------------------------------------------
SEG="--parallel 4 --rc parallel_parse_min_lines=0"

echo "*** site 3: segment read, no injected failure"
$COVER $LCOV_TOOL -a a.info -a b.info $SEG -o seg_base.info > seg_base.log 2>&1
expect_status seg_base $? 0
expect_msg seg_base seg_base.log 'Using 2 segments'

echo "*** site 3: both segment children killed by the OS"
LCOV_FORCE_CHILD_KILL=2 $COVER $LCOV_TOOL -a a.info -a b.info $SEG $IGN \
    -o seg_ck.info > seg_ck.log 2>&1
expect_status seg_ck $? 0
expect_msg seg_ck seg_ck.log \
    'aggregate segment [0-9]+: killed by OS - possibly due to out-of-memory'
# the retried segment is forked in a second pass of the outer loop:  reaping a
#   fixed count of children rather than the ones which are running asks wait()
#   for children which do not exist
reject_msg seg_ck seg_ck.log 'found unknown process'
expect_same seg_ck seg_base.info seg_ck.info

echo "*** site 3: both segment children leave no serialized data"
LCOV_FORCE_NO_DUMP=2 $COVER $LCOV_TOOL -a a.info -a b.info $SEG $IGN \
    -o seg_nd.info > seg_nd.log 2>&1
expect_status seg_nd $? 0
expect_msg seg_nd seg_nd.log \
    'aggregate segment [0-9]+: serialized data .*dumper_[0-9]+ not found'
reject_msg seg_nd seg_nd.log 'killed by OS'
expect_same seg_nd seg_base.info seg_nd.info

echo "*** site 3: a child which reports success but leaves unusable data"
LCOV_FORCE_BAD_DATA=1 $COVER $LCOV_TOOL -a a.info -a b.info $SEG \
    -o seg_bd.info > seg_bd.log 2>&1
expect_nonzero seg_bd $?
expect_msg seg_bd seg_bd.log 'unable to deserialize segment [0-9]+'
expect_msg seg_bd seg_bd.log 'returned non-zero exit status 1'
reject_msg seg_bd seg_bd.log 'due to signal'

echo "*** site 3: a child which cannot write the data it computed"
# a child which fails to dump must not report success:  the parent would look
#   for a file which is not there instead of running the segment again.  This is
#   the rule genhtml used to be alone in applying.
# One failure, not two:  a retried segment is forked after some other segment
#   has already been merged, and a child which merged into the parent's running
#   total handed that total back to be counted a second time.  Injecting a
#   failure for every segment hides it, because then nothing has been merged yet.
LCOV_FORCE_STORE_FAIL=1 $COVER $LCOV_TOOL -a a.info -a b.info $SEG $IGN \
    --ignore-errors parallel -o seg_sf.info > seg_sf.log 2>&1
expect_status seg_sf $? 0
expect_msg seg_sf seg_sf.log 'Child [0-9]+ serialize failed'
# no dumpfile, so the segment is retried rather than blamed on the child
expect_msg seg_sf seg_sf.log \
    'aggregate segment [0-9]+: serialized data .*dumper_[0-9]+ not found'
expect_same seg_sf seg_base.info seg_sf.info

echo "*** site 3: a process the parent never forked"
LCOV_FORCE_ORPHAN=1 $COVER $LCOV_TOOL -a a.info -a b.info $SEG $ORPHAN \
    -o seg_orph.info > seg_orph.log 2>&1
expect_status seg_orph $? 0
expect_msg seg_orph seg_orph.log 'found unknown process [0-9]+ while waiting'
expect_same seg_orph seg_base.info seg_orph.info

echo "*** site 3: a segment child which exits non-zero is not a signalled child"
$COVER $LCOV_TOOL -a a.info -a bad.info $SEG -o seg_bad.info \
    > seg_bad.log 2>&1
expect_nonzero seg_bad $?
expect_msg seg_bad seg_bad.log \
    "\(child\) aggregate: 'while processing segment [0-9]+'"
# the child exited with 1;  reporting the already-shifted wait status would
#   turn that into "died due to signal 1"
expect_msg seg_bad seg_bad.log 'returned non-zero exit status 1'
reject_msg seg_bad seg_bad.log 'due to signal'

#-----------------------------------------------------------------------
# site 4:  geninfo's compute chunks.  'geninfo_dedicate_segment_size=1' gives
#   each of the two .gcda a forked chunk of its own
#-----------------------------------------------------------------------
CAPTURE="--parallel 4 --rc geninfo_dedicate_segment_size=1 --ignore empty"

echo "*** site 4: capture, no injected failure"
$COVER $GENINFO_TOOL . $CAPTURE -o cap_base.info > cap_base.log 2>&1
expect_status cap_base $? 0

echo "*** site 4: fork() fails twice"
LCOV_FORCE_FORK_FAIL=2 $COVER $GENINFO_TOOL . $CAPTURE $IGN \
    -o cap_ff.info > cap_ff.log 2>&1
expect_status cap_ff $? 0
expect_msg cap_ff cap_ff.log \
    '\(fork\) fork\(\) syscall failed while trying to process chunk'
expect_same cap_ff cap_base.info cap_ff.info

echo "*** site 4: a compute child killed by the OS"
LCOV_FORCE_CHILD_KILL=1 $COVER $GENINFO_TOOL . $CAPTURE $IGN \
    -o cap_ck.info > cap_ck.log 2>&1
expect_status cap_ck $? 0
expect_msg cap_ck cap_ck.log \
    'compute job [0-9]+: killed by OS - possibly due to out-of-memory'
# the killed chunk was reaped, so the parent has to stop counting it:  counting
#   only the chunks which succeeded leaves it waiting for a child which is
#   already gone
reject_msg cap_ck cap_ck.log 'found unknown process'
# ..and a child the OS killed means we were running too many:  the retry, and
#   everything after it, runs with at most half as many as were running when it
#   was killed - how many that was is up to the scheduler
expect_msg cap_ck cap_ck.log \
    'geninfo: a child was killed for want of memory:  running at most [12] at once \(was 4\)'
expect_same cap_ck cap_base.info cap_ck.info

echo "*** site 4: a compute child which says it ran out of memory"
# geninfo is the only site which applies this rule:  a child which was not
#   signalled, but whose log says that an allocation failed, is treated as
#   though the OS had killed it, because that chunk is worth another try with
#   less parallelism.
LCOV_FORCE_OOM_MSG=1 $COVER $GENINFO_TOOL . $CAPTURE $IGN \
    -o cap_oom.info > cap_oom.log 2>&1
expect_status cap_oom $? 0
expect_msg cap_oom cap_oom.log 'std::bad_alloc'
expect_msg cap_oom cap_oom.log 'geninfo: a child was killed for want of memory'
expect_msg cap_oom cap_oom.log \
    'compute job [0-9]+: killed by OS - possibly due to out-of-memory'
expect_same cap_oom cap_base.info cap_oom.info

echo "*** site 4: a compute child which reports success but leaves unusable data"
# the parent finds the dumpfile, but cannot deserialize it:  that is the
#   'mergeFailMessage' of the capture, and an error rather than a retry
LCOV_FORCE_BAD_DATA=1 $COVER $GENINFO_TOOL . $CAPTURE \
    -o cap_bd.info > cap_bd.log 2>&1
expect_nonzero cap_bd $?
expect_msg cap_bd cap_bd.log 'unable to deserialize .*dumper_[0-9]+'
reject_msg cap_bd cap_bd.log 'due to signal'

echo "*** site 4: a process the parent never forked"
LCOV_FORCE_ORPHAN=1 $COVER $GENINFO_TOOL . $CAPTURE $ORPHAN \
    -o cap_orph.info > cap_orph.log 2>&1
expect_status cap_orph $? 0
expect_msg cap_orph cap_orph.log 'found unknown process [0-9]+ while waiting'
expect_same cap_orph cap_base.info cap_orph.info

echo "*** site 4: the memory throttle waits for a running chunk"
# the second chunk is dispatched while the first is still running (it has not
#   been reaped):  the injection makes the throttle treat it as too big, so the
#   parent waits for the first one and says how much work is left
LCOV_FORCE_THROTTLE_WAIT=1 $COVER $GENINFO_TOOL . $CAPTURE -v \
    -o cap_tw.info > cap_tw.log 2>&1
expect_status cap_tw $? 0
expect_msg cap_tw cap_tw.log \
    'LCOV_FORCE_THROTTLE_WAIT memory constraint violated: waiting.  [0-9]+ remaining'
expect_same cap_tw cap_base.info cap_tw.info

echo "*** site 4: a compute child which leaves its data and then exits non-zero"
# not a retry:  the parent says it ignores that chunk's data - an error unless
#   the 'child' category is ignored
LCOV_FORCE_CHILD_FAIL=1 $COVER $GENINFO_TOOL . $CAPTURE \
    -o cap_cf.info > cap_cf.log 2>&1
expect_nonzero cap_cf $?
expect_msg cap_cf cap_cf.log \
    "\(child\) .*'ignoring data in chunk [0-9]+': child [0-9]+ returned non-zero exit status 1"
LCOV_FORCE_CHILD_FAIL=1 $COVER $GENINFO_TOOL . $CAPTURE --ignore-errors child \
    -o cap_cfi.info > cap_cfi.log 2>&1
expect_status cap_cfi $? 0
expect_msg cap_cfi cap_cfi.log 'ignoring data in chunk [0-9]+'


finish parallel_fail2
