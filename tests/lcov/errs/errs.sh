#!/bin/bash
set +x

source ../../common.tst

rm -f  *.log *.json dumper* *.out emptyDir.info noEndLine.info
rm -rf emptyDir

clean_cover

if [[ 1 == $CLEAN_ONLY ]] ; then
    exit 0
fi

if ! type ${CXX} >/dev/null 2>&1 ; then
        echo "Missing tool: ${CXX}" >&2
        exit 2
fi

LCOV_OPTS="--branch $PARALLEL $PROFILE"
# gcc/4.8.5 (and possibly other old versions) generate inconsistent line/function data
IFS='.' read -r -a VER <<< `${CC} -dumpversion`
if [ "${VER[0]}" -lt 5 ] ; then
    IGNORE="--ignore inconsistent"
    # and filter exception branches to avoid spurious differences for old compiler
    FILTER='--filter branch'
fi

status=0

for f in badFncLine badFncEndLine badBranchLine badLine ; do
    echo lcov $LCOV_OPTS --summary $f.info
    $COVER $LCOV_TOOL $LCOV_OPTS --summary $f.info 2>&1 | tee $f.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        echo "failed to notice incorrect decl in $f"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
    grep -E '(unexpected|mismatched) .*line' $f.log
    if [ 0 != $? ] ; then
        echo "missing error message"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi

    echo lcov $LCOV_OPTS --summary $f.info --ignore inconsistent,format
    $COVER $LCOV_TOOL $LCOV_OPTS --summary $f.info --ignore format,inconsistent 2>&1 | tee ${f}2.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "failed to ignore message ${f}2.log"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
    # and print the data out again..
    echo lcov $LCOV_OPTS -o $f.out -a $f.info --ignore format,inconsistent
    $COVER $LCOV_TOOL $LCOV_OPTS -o $f.out -a $f.info --ignore format,inconsistent --msg-log ${f}3.log
    if [ 0 != $? ] ; then
        echo "failed to ignore message ${f}3.log"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi

done

for f in fncMismatch ; do
    echo lcov $LCOV_OPTS --summary $f.info
    $COVER $LCOV_TOOL $LCOV_OPTS --summary $f.info 2>&1 | tee $f.log
    if [ 1 == ${PIPESTATUS[0]} ] ; then
        echo "failed to notice incorrect decl in $f"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
    grep -E '\(multiple\) another block' $f.log
    if [ 0 != $? ] ; then
        echo "missing warning message"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi

    echo lcov $LCOV_OPTS --summary $f.info --ignore inconsistent,format
    $COVER $LCOV_TOOL $LCOV_OPTS --summary $f.info --ignore format,inconsistent 2>&1 | tee ${f}2.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "failed to ignore message ${f}2.log"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
    # and print the data out again..
    echo lcov $LCOV_OPTS -o $f.out -a $f.info --ignore format,inconsistent
    $COVER $LCOV_TOOL $LCOV_OPTS -o $f.out -a $f.info --ignore format,inconsistent --msg-log ${f}3.log
    if [ 0 != $? ] ; then
        echo "failed to ignore message ${f}3.log"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi

done

for f in noFunc ; do
    echo lcov $LCOV_OPTS --summary $f.info
    $COVER $LCOV_TOOL $LCOV_OPTS --summary $f.info 2>&1 | tee $f.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        echo "failed to notice incorrect decl in $f"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
    grep -E 'unknown function' $f.log
    if [ 0 != $? ] ; then
        echo "missing error message"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi

    echo lcov $LCOV_OPTS --summary $f.info --ignore mismatch
    $COVER $LCOV_TOOL $LCOV_OPTS --summary $f.info --ignore mismatch 2>&1 | tee ${f}2.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "failed to ignore message ${f}2.log"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
done

for f in emptyFileRecord ; do
    echo lcov $LCOV_OPTS --summary $f.info
    $COVER $LCOV_TOOL $LCOV_OPTS --summary $f.info 2>&1 | tee $f.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        echo "failed to notice incorrect decl in $f"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
    grep -E 'unexpected empty file name' $f.log
    if [ 0 != $? ] ; then
        echo "missing error message"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi

    echo lcov $LCOV_OPTS --summary $f.info --ignore mismatch
    $COVER $LCOV_TOOL $LCOV_OPTS --summary $f.info --ignore format 2>&1 | tee ${f}2.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "failed to ignore message ${f}2.log"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
done


for f in exceptionBranch ; do
    # this test no longer errors out:  instead, builds different blocks
    #  for the different exception markers
    echo lcov $LCOV_OPTS -a ${f}1.info -a ${f}2.info -o $f.out
    $COVER $LCOV_TOOL $LCOV_OPTS -a ${f}1.info -a ${f}2.info -o $f.out 2>&1 | tee $f.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "failed to handle differing exception branches in $f"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
    grep "3 of 8 branches" $f.log
    if [ 0 != $? ] ; then
        echo "didn't split exception branches $f.log"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi

done

mkdir -p emptyDir

echo lcov $LCOV_OPTS -a emptyDir -a exceptionBranch1.info -o emptyDir.info
$COVER $LCOV_TOOL $LCOV_OPTS -a emptyDir -a exceptionBranch1.info -o emptyDir.info 2>&1 | tee emptyDir.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "failed to notice empty dir"
    status=1
    if [ 0 == $KEEP_GOING ] ; then
        exit $status
    fi
fi
grep 'no files matching' emptyDir.log
if [ 0 != $? ] ; then
    echo "did not find expected empty dir message"
    status=1
fi
echo lcov $LCOV_OPTS -a emptyDir -a exceptionBranch1.info -o emptyDir.info --ignore empty
$COVER $LCOV_TOOL $LCOV_OPTS -a emptyDir -a exceptionBranch1.info -o emptyDir.info --ignore empty 2>&1 | tee emptyDir2.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "failed to ignore empty dir"
    status=1
    if [ 0 == $KEEP_GOING ] ; then
        exit $status
    fi
fi

# trigger error from unreadable directory
chmod ugo-rx emptyDir
echo lcov $LCOV_OPTS -a emptyDir -a exceptionBranch1.info -o emptyDir.info
$COVER $LCOV_TOOL $LCOV_OPTS -a emptyDir -a exceptionBranch1.info -o emptyDir.info 2>&1 | tee noRead.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "failed to notice unreadable"
    status=1
    if [ 0 == $KEEP_GOING ] ; then
        exit $status
    fi
fi
grep 'error in "find' noRead.log
if [ 0 != $? ] ; then
    echo "did not find expected unreadable dir message"
    status=1
fi
echo lcov $LCOV_OPTS -a emptyDir -a exceptionBranch1.info -o emptyDir.info --ignore utility,empty
$COVER $LCOV_TOOL $LCOV_OPTS -a emptyDir -a exceptionBranch1.info -o emptyDir.info --ignore utility,empty 2>&1 | tee noRead2.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "failed to ignore unreadable dir"
    status=1
    if [ 0 == $KEEP_GOING ] ; then
        exit $status
    fi
fi
chmod ugo+rx emptyDir

# data consistency errors:
#  - function marked 'hit' but no contained lines are hit
#  - function marked 'not hit' but some contained line is hit
#  - line marked 'hit' but no contained branches have been evaluated
#  - line marked 'not hit' but at least one contained branch has been evaluated
for i in funcNoLine lineNoFunc branchNoLine lineNoBranch ; do

    $COVER $LCOV_TOOL $LCOV_OPTS --summary $i.info 2>&1 | tee $i.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        echo "failed to see error ${i}.log"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
    $COVER $LCOV_TOOL $LCOV_OPTS --summary $i.info 2>&1 --ignore inconsistent | tee ${i}2.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "failed to ignore error ${i}2.log"
        status=1
        if [ 0 == $KEEP_GOING ] ; then
            exit $status
        fi
    fi
done

# the ignored function inconsistencies:  with 'fix_function_counts' on (the
#   default), the function count is set to match its lines and the message
#   says so;  with it off, the count is left as it was.  Both in the serial
#   consistency check and in the forked one ('merge_continuation_lines')
# "file fixed-count original-count message:suffix"
for t in "funcNoLine 0 1 is hit but no contained lines are hit:function marked 'not hit'" \
         "lineNoFunc 10 0 is not hit but line 22 is:function marked 'hit'" ; do
    read -r i fixed orig msg <<< "$t"
    suffix=${msg#*:}
    msg=${msg%%:*}
    for fix in 1 0 ; do
        for fork in 0 1 ; do
            out=${i}_fix${fix}_fork${fork}
            $COVER $LCOV_TOOL $LCOV_OPTS -o $out.out -a $i.info \
                --ignore inconsistent --rc fix_function_counts=$fix \
                --rc merge_continuation_lines=$fork > $out.log 2>&1
            if [ 0 != $? ] ; then
                cat $out.log
                echo "failed to ignore error $out.log"
                status=1
            fi
            if [ 1 == $fix ] ; then
                expect=$fixed
                grep -q -F "$msg: $suffix." $out.log
            else
                expect=$orig
                grep -q -F "$msg." $out.log
            fi
            if [ 0 != $? ] ; then
                echo "$out: wrong or missing inconsistency message"
                status=1
            fi
            if [ 1 == $fork ] && ! grep -q -F 'Apply filtering' $out.log ; then
                echo "$out: expected the forked consistency check"
                status=1
            fi
            if ! grep -q -E "^FNA:0,$expect,main$" $out.out ; then
                echo "$out: expected main count $expect:" `grep FNA $out.out`
                status=1
            fi
            if [ 0 != $status -a 0 == $KEEP_GOING ] ; then
                exit $status
            fi
        done
    done
done

# A function whose own first line has no line coverpoint, with the next one
#   after the start of the function which follows it:  the only line left to
#   end it on is before its start, so its end line cannot be derived - see
#   'derive_function_end_line' in lcovrc(5)
cat >noEndLine.info <<'EOF'
TN:
SF:noEndLine.c
FN:5,f
FN:7,g
FNDA:1,f
FNDA:1,g
FNF:2
FNH:2
DA:1,1
DA:10,1
LF:2
LH:2
BRDA:10,0,0,1
BRDA:10,0,1,0
BRF:2
BRH:1
end_of_record
EOF
$COVER $LCOV_TOOL $LCOV_OPTS -a noEndLine.info -o noEndLine.out 2>&1 |
    tee noEndLine.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "failed to see error noEndLine.log"
    status=1
    if [ 0 == $KEEP_GOING ] ; then
        exit $status
    fi
fi
$COVER $LCOV_TOOL $LCOV_OPTS -a noEndLine.info -o noEndLine.out \
    --ignore inconsistent 2>&1 | tee noEndLine2.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "failed to ignore error noEndLine2.log"
    status=1
    if [ 0 == $KEEP_GOING ] ; then
        exit $status
    fi
fi
if ! grep -q 'failed to set end line for function f\.' noEndLine2.log ; then
    echo "missing 'failed to set end line' message in noEndLine2.log"
    status=1
    if [ 0 == $KEEP_GOING ] ; then
        exit $status
    fi
fi
# ..and 'g', which has a line to end on, still gets one
if ! grep -q '^FNL:1,7,10$' noEndLine.out ; then
    echo "expected end line 10 for 'g' in noEndLine.out"
    status=1
    if [ 0 == $KEEP_GOING ] ; then
        exit $status
    fi
fi

if [ 0 == $status ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    cover
fi

exit $status
