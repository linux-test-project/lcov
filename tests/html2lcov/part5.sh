#!/bin/bash
set +x

# ============================================================================
# part5 of the html2lcov test (see setup_common.sh).
# Covers: scenarios 25 and 26
# ============================================================================

if [[ "x" == ${LCOV_HOME}x ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part5.d
    exit 0
fi

WORKDIR=part5.d
source ./setup_common.sh

#-----------------------------------------------------------------------
# 25. parallel scrape + diff:  build a report with enough files that
#     'partition_files' splits them into more than one chunk (the tool leaves a
#     report with fewer than 8 files per chunk in this process:  forking costs
#     more than the ~20ms a file takes).  Everything about the output has to be
#     independent of '--parallel':  the chunks are contiguous runs of the sorted
#     file list, and the parent keys its tables by path and prints them sorted,
#     so the order in which the children finish cannot matter.
#
#     The files vary in length so that the pages the partitioner balances by are
#     not all the same size, and the current tree exercises all four
#     classifications at once (3 changed, 1 removed, 1 added, the rest
#     unchanged).  The report is built under a scratch 'par_build' dir with
#     absolute 'SF:' paths, so the report-relative paths ('f0.c', ...) do not
#     exist in the test cwd and must be resolved through --source-directory
#     (see scenario 24).
#-----------------------------------------------------------------------
rm -rf par_build src_par2
mkdir -p par_build/src_par
i=0
while [ $i -lt 24 ] ; do
    lines=$(( 5 + ($i % 7) * 4 ))
    ( echo "int f$i(int x){"
      j=0
      while [ $j -lt $lines ] ; do
          echo "    x += $j;   /* line $j of f$i */"
          j=$(( $j + 1 ))
      done
      echo "    return x;"
      echo "}" ) > par_build/src_par/f$i.c
    i=$(( $i + 1 ))
done
# a synthetic .info naming every file by absolute path, with a hit count on
#   every line
( for f in par_build/src_par/f*.c ; do
      echo "SF:`pwd`/$f"
      n=`wc -l < $f`
      k=1
      hit=0
      while [ $k -le $n ] ; do
          echo "DA:$k,$(( $k % 3 ))"
          [ 0 != $(( $k % 3 )) ] && hit=$(( $hit + 1 ))
          k=$(( $k + 1 ))
      done
      echo "LF:$n"
      echo "LH:$hit"
      echo end_of_record
  done ) > par_build/par.info
$COVER $GENHTML_TOOL par_build/par.info -o par_build/rpt_par --save \
    --ignore empty,inconsistent,unused > genhtml_par.log 2>&1
if [ ! -f par_build/rpt_par/par.info ] ; then
    fail "25: genhtml --save did not deposit par.info"
    cat genhtml_par.log
fi
# the current source:  three files changed, one removed, one added
mkdir -p src_par2
cp par_build/src_par/*.c src_par2/
for i in 3 11 19 ; do
    perl -i -pe 's/x \+= 0;/x += 100;/' src_par2/f$i.c
done
rm src_par2/f23.c
echo 'int extra(int x){ return x; }' > src_par2/extra.c

H2LPAR="par_build/rpt_par --source-directory src_par2 --ignore empty,unused"
# serial:  no child, and the reference the parallel runs have to reproduce
$COVER $HTML2LCOV_TOOL $H2LPAR -o out25s --parallel 1 2>&1 | tee out25s.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "25: serial html2lcov run failed"
fi
grep -qE '^  3 changed, 1 added, 1 removed, 20 unchanged' out25s.rpt ||
    fail "25: unexpected classification counts in the serial run"
# '--parallel 1' does the work here, so it never announces chunks
grep -q 'Scraping .* chunks' out25s.log &&
    fail "25: '--parallel 1' should not have forked a scrape child"

for p in 2 4 ; do
    $COVER $HTML2LCOV_TOOL $H2LPAR -o out25p$p --parallel $p 2>&1 |
        tee out25p$p.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail "25: html2lcov --parallel $p failed"
    fi
    # it really did split the work:  more than one chunk, so more than one child
    nchunks=`sed -nE 's/^Scraping 24 files in ([0-9]+) chunks.*/\1/p' \
        out25p$p.log | tail -1`
    if [ "x$nchunks" == 'x' ] || [ $nchunks -lt 2 ] ; then
        fail "25: --parallel $p did not split the scrape into chunks"
        cat out25p$p.log
    fi
    for ext in info rpt udiff ; do
        cmp -s out25s.$ext out25p$p.$ext ||
            fail "25: --parallel $p .$ext differs from the serial run"
    done
done

#-----------------------------------------------------------------------
# 26. the failure arms of the scrape loop.  'parallel_parse_min_lines=0' keeps
#     the .info read serial, so the injected failure is spent on a scrape child
#     and not on a read child;  LCOV_FORCE_PARALLEL would do the opposite (see
#     tests/lcov/parallel_fail), so drop it for these runs.
#-----------------------------------------------------------------------
save_force_parallel=$LCOV_FORCE_PARALLEL
unset LCOV_FORCE_PARALLEL
PAR26="$H2LPAR --parallel 4 --rc parallel_parse_min_lines=0"
IGN26="--ignore-errors fork --rc fork_fail_timeout=0"

echo "*** 26: a child killed by the OS"
LCOV_FORCE_CHILD_KILL=1 $COVER $HTML2LCOV_TOOL $PAR26 $IGN26 \
    -o out26ck > out26ck.log 2>&1
if [ 0 != $? ] ; then
    fail "26: run with a killed scrape child failed"
    cat out26ck.log
fi
grep -qE 'scrape chunk [0-9]+: killed by OS' out26ck.log ||
    fail "26: killed scrape child not reported"
for ext in info rpt udiff ; do
    cmp -s out25s.$ext out26ck.$ext ||
        fail "26: .$ext differs after a killed scrape child"
done

echo "*** 26: a child which leaves no serialized data"
LCOV_FORCE_NO_DUMP=1 $COVER $HTML2LCOV_TOOL $PAR26 $IGN26 \
    -o out26nd > out26nd.log 2>&1
if [ 0 != $? ] ; then
    fail "26: run with a scrape child that dumped nothing failed"
    cat out26nd.log
fi
grep -qE 'scrape chunk [0-9]+: serialized data .* not found' out26nd.log ||
    fail "26: scrape child with no data not reported"
# it exited rather than being signalled, so the out-of-memory guess must not
#   appear
grep -q 'killed by OS' out26nd.log &&
    fail "26: an exited scrape child must not be blamed on the OS"
for ext in info rpt udiff ; do
    cmp -s out25s.$ext out26nd.$ext ||
        fail "26: .$ext differs after a scrape child dumped nothing"
done

echo "*** 26: a child which cannot store what it computed"
LCOV_FORCE_STORE_FAIL=1 $COVER $HTML2LCOV_TOOL $PAR26 $IGN26 \
    --ignore-errors parallel -o out26sf > out26sf.log 2>&1
if [ 0 != $? ] ; then
    fail "26: run with a scrape child that could not store failed"
    cat out26sf.log
fi
grep -qE 'Child [0-9]+ serialize failed' out26sf.log ||
    fail "26: scrape child serialize failure not reported"
for ext in info rpt udiff ; do
    cmp -s out25s.$ext out26sf.$ext ||
        fail "26: .$ext differs after a scrape child could not store"
done

echo "*** 26: a child which leaves data the parent cannot use"
# the child reported success, so there is nothing to retry:  this one is fatal,
#   and it is blamed on an exit status rather than on a signal
LCOV_FORCE_BAD_DATA=1 $COVER $HTML2LCOV_TOOL $PAR26 $IGN26 \
    -o out26bd > out26bd.log 2>&1
if [ 0 == $? ] ; then
    fail "26: unusable scraped data should not have been silently accepted"
fi
grep -qE 'unable to deserialize .*dumper_[0-9]+' out26bd.log ||
    fail "26: unusable scraped data not reported"
grep -qE 'returned non-zero exit status 1' out26bd.log ||
    fail "26: a child which exited should not be blamed on a signal"
grep -q 'due to signal' out26bd.log &&
    fail "26: a child which exited must not be reported as signalled"

echo "*** 26: fork() fails"
LCOV_FORCE_FORK_FAIL=1 $COVER $HTML2LCOV_TOOL $PAR26 $IGN26 \
    -o out26ff > out26ff.log 2>&1
if [ 0 != $? ] ; then
    fail "26: run with a failed fork() failed"
    cat out26ff.log
fi
grep -qE 'fork\(\) syscall failed while trying to scrape chunk' out26ff.log ||
    fail "26: failed fork() for a scrape chunk not reported"
for ext in info rpt udiff ; do
    cmp -s out25s.$ext out26ff.$ext ||
        fail "26: .$ext differs after a fork() failure"
done

echo "*** 26: a child which leaves its data and then exits non-zero"
# the child's exit status is an ignorable 'child' error, and what it scraped
#   is not used - so the files of that chunk are no longer in the report
LCOV_FORCE_CHILD_FAIL=1 $COVER $HTML2LCOV_TOOL $PAR26 $IGN26 \
    -o out26cf > out26cf.log 2>&1
if [ 0 == $? ] ; then
    fail "26: a failed scrape child should be an error"
fi
grep -qE "ignoring scraped data from chunk [0-9]+" out26cf.log ||
    fail "26: failed scrape child not reported"
LCOV_FORCE_CHILD_FAIL=1 $COVER $HTML2LCOV_TOOL $PAR26 $IGN26 \
    --ignore-errors child -o out26cfi > out26cfi.log 2>&1
if [ 0 != $? ] ; then
    fail "26: '--ignore child' run with a failed scrape child failed"
    cat out26cfi.log
fi
grep -qE "ignoring scraped data from chunk [0-9]+" out26cfi.log ||
    fail "26: ignored failed scrape child not reported"
cmp -s out25s.rpt out26cfi.rpt &&
    fail "26: data from a failed scrape child should not have been used"

echo "*** 26: the memory throttle waits for a child to finish"
LCOV_FORCE_THROTTLE_WAIT=2 $COVER $HTML2LCOV_TOOL $PAR26 -v \
    -o out26tw > out26tw.log 2>&1
if [ 0 != $? ] ; then
    fail "26: run with a forced throttle wait failed"
    cat out26tw.log
fi
grep -qE 'LCOV_FORCE_THROTTLE_WAIT memory constraint violated: waiting.  [0-9]+ remaining' out26tw.log ||
    fail "26: forced throttle wait not reported"
for ext in info rpt udiff ; do
    cmp -s out25s.$ext out26tw.$ext ||
        fail "26: .$ext differs after a throttle wait"
done

if [ "x$save_force_parallel" != 'x' ] ; then
    export LCOV_FORCE_PARALLEL=$save_force_parallel
fi

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'html2lcov_5' $LOCAL_COVERAGE 0
fi

exit $STATUS
