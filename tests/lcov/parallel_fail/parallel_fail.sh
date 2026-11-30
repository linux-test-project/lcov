#!/bin/bash
set +x

# Failure injection into the fork/join loops - part 1 of 3:  site 2, the
#   chunk-split read.
#   See parallel_fail_common.sh for what the test is about.

source ../../common.tst

# what the test wrote here before it was split into parts
rm -rf *.info *.log *.json *.txt *.c *.o *.gcda *.gcno *.gcov a.out rpt_* \
    status.pl cover_db.dat html_report perlcov.info pycov.info __pycache__

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf parallel_fail.d
    exit 0
fi

WORKDIR=parallel_fail.d
source ./parallel_fail_common.sh

perl $GEN_INFO many.info 60 40

#-----------------------------------------------------------------------
# site 2:  the chunk-split read.  'parallel_parse_min_lines=1' makes this
#   small input "large" and 'dedicate_segment_line_estimate=10' lets it be cut
#   into several chunks
#-----------------------------------------------------------------------
PARSE="--parallel 4 --rc parallel_parse_min_lines=1 \
       --rc dedicate_segment_line_estimate=10"

echo "*** site 2: chunk-split read, no injected failure"
$COVER $LCOV_TOOL -a many.info $PARSE -o parse_base.info > parse_base.log 2>&1
expect_status parse_base $? 0
expect_msg parse_base parse_base.log 'in [0-9]+ chunks'

echo "*** site 2: fork() fails twice"
LCOV_FORCE_FORK_FAIL=2 $COVER $LCOV_TOOL -a many.info $PARSE $IGN \
    -o parse_ff.info > parse_ff.log 2>&1
expect_status parse_ff $? 0
expect_msg parse_ff parse_ff.log \
    '\(fork\) fork\(\) syscall failed while trying to read tracefile chunk'
expect_same parse_ff parse_base.info parse_ff.info

echo "*** site 2: two children killed by the OS"
LCOV_FORCE_CHILD_KILL=2 $COVER $LCOV_TOOL -a many.info $PARSE $IGN \
    -o parse_ck.info > parse_ck.log 2>&1
expect_status parse_ck $? 0
expect_msg parse_ck parse_ck.log \
    'read chunk [0-9]+: killed by OS - possibly due to out-of-memory'
expect_same parse_ck parse_base.info parse_ck.info

echo "*** site 2: two children leave no serialized data"
LCOV_FORCE_NO_DUMP=2 $COVER $LCOV_TOOL -a many.info $PARSE $IGN \
    -o parse_nd.info > parse_nd.log 2>&1
expect_status parse_nd $? 0
expect_msg parse_nd parse_nd.log \
    'read chunk [0-9]+: serialized data .*dumper_[0-9]+ not found'
# the children exited, they were not signalled, so the out-of-memory guess has
#   no business being here
reject_msg parse_nd parse_nd.log 'killed by OS'
expect_same parse_nd parse_base.info parse_nd.info

echo "*** site 2: a process the parent never forked"
LCOV_FORCE_ORPHAN=1 $COVER $LCOV_TOOL -a many.info $PARSE $ORPHAN \
    -o parse_orph.info > parse_orph.log 2>&1
expect_status parse_orph $? 0
expect_msg parse_orph parse_orph.log 'found unknown process [0-9]+ while waiting'
# it is not one of ours, so it must not be counted as one of the chunks we are
#   waiting for:  if it is, a chunk is never merged and data goes missing
expect_same parse_orph parse_base.info parse_orph.info

echo "*** site 2: a child which reports success but leaves unusable data"
# the child said it succeeded, so there is no status to blame the failure on:
#   the parent invents "exited with 1".  Handing the reporters an already
#   shifted status turns that into "died due to signal 1".
LCOV_FORCE_BAD_DATA=1 $COVER $LCOV_TOOL -a many.info $PARSE \
    -o parse_bd.info > parse_bd.log 2>&1
expect_nonzero parse_bd $?
expect_msg parse_bd parse_bd.log 'unable to merge chunk [0-9]+'
expect_msg parse_bd parse_bd.log 'returned non-zero exit status 1'
reject_msg parse_bd parse_bd.log 'due to signal'

echo "*** site 2: more consecutive fork() failures than max_fork_fails"
LCOV_FORCE_FORK_FAIL=3 $COVER $LCOV_TOOL -a many.info $PARSE $LOW \
    -o parse_ffx.info > parse_ffx.log 2>&1
expect_nonzero parse_ffx $?
expect_msg parse_ffx parse_ffx.log \
    'ERROR: \(parallel\) 3 consecutive fork\(\) failures'

echo "*** site 2: ..and that error is ignorable"
LCOV_FORCE_FORK_FAIL=3 $COVER $LCOV_TOOL -a many.info $PARSE $LOW \
    --ignore-errors parallel -o parse_ffi.info > parse_ffi.log 2>&1
expect_status parse_ffi $? 0
expect_msg parse_ffi parse_ffi.log \
    'WARNING: \(parallel\) 3 consecutive fork\(\) failures'
expect_same parse_ffi parse_base.info parse_ffi.info

echo "*** site 2: a chunk which is killed every time is not retried forever"
LCOV_FORCE_CHILD_KILL=20 $COVER $LCOV_TOOL -a many.info $PARSE $LOW \
    -o parse_ckx.info > parse_ckx.log 2>&1
expect_nonzero parse_ckx $?
expect_msg parse_ckx parse_ckx.log \
    'ERROR: \(parallel\) [0-9]+ consecutive fork\(\) failures'

finish parallel_fail
