#!/bin/bash
set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part5.d
    exit 0
fi

# ===========================================================================
# Part 5 of the split msgtest.sh:
#   deprecated-RC loops (--rc and included config file), MC/DC error checks
#   - peeled off msgtest4, whose genhtml loops came close to the harness
#   timeout on a slow coverage leg.
#
# Shared setup (compile + run test.cpp, capture initial.info/version.info)
# lives in setup_common.sh; this part runs in its own working directory
# (part5.d) so it cannot collide with the other parts.
# ===========================================================================
WORKDIR=part5.d
source ./setup_common.sh

for opt in 'genhtml_demangle_cpp'        \
           'genhtml_demangle_cpp_tool'   \
           'genhtml_demangle_cpp_params' \
           'geninfo_checksum'            \
           'geninfo_no_exception_branch' \
           'geninfo_adjust_src_path'     \
           'lcov_branch_coverage'        \
           'lcov_function_coverage'      \
           'genhtml_function_coverage'   \
           'genhtml_branch_coverage'     \
           'genhtml_criteria_script'     \
           'lcov_fail_under_lines'       \
           'lcov_func_coverage'          \
           'lcov_br_coverage'            \
           'geninfo_adjust_src_path'     \
           'geninfo_no_exception_branch' \
	   ; do

    echo genhtml $DIFFCOV_OPTS initial.info -o rcErr --rc "$opt=err"
    $COVER $GENHTML_TOOL $DIFFCOV_OPTS initial.info -o rcErr --rc "$opt=err" 2>&1 | tee rcOptErr.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        echo "ERROR: no error for deprecated RC opt $opt"
        if [ 0 == $KEEP_GOING ] ; then
            exit 1
        fi
    fi
    grep -E "$opt.+is deprecated.+ use" rcOptErr.log
    if [ 0 != $? ] ; then
        echo "ERROR: didn't find expected message for $opt"
        if [ 0 == $KEEP_GOING ] ; then
            exit 1
        fi
    fi
done


echo "config_file = configErr.rc" > incFile.rc
for opt in 'lcov_func_coverage' ; do
    echo "$opt = 1" > configErr.rc

    echo genhtml $DIFFCOV_OPTS initial.info -o rcErr --config-file incFile.rc "$opt=err"
    $COVER $GENHTML_TOOL $DIFFCOV_OPTS initial.info -o rcErr --config-file incFile.rc "$opt=err" 2>&1 | tee rcOptErr2.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        echo "ERROR: no error for included deprecated RC opt $opt"
        if [ 0 == $KEEP_GOING ] ; then
            exit 1
        fi
    fi
    grep -E "$opt.+is deprecated.+ use" rcOptErr2.log
    if [ 0 != $? ] ; then
        echo "ERROR: didn't find expected message for included RC $opt"
        if [ 0 == $KEEP_GOING ] ; then
            exit 1
        fi
    fi
done



if [ "$ENABLE_MCDC" != 1 ] ; then
    $COVER $GENINFO_TOOL . -o mcdc --mcdc-coverage $LCOV_OPTS --msg-log mcdc_errs.log
    if [ 0 == $? ] ; then
        echo "ERROR: no error for unsupported MC/DC"
        if [ 0 == $KEEP_GOING ] ; then
            exit 1
        fi
    fi

    grep -E "MC/DC coverage enabled .* does not support the .* option" mcdc_errs.log
    if [ 0 != $? ] ; then
        echo "ERROR: didn't find expected MCDC error"
        if [ 0 == $KEEP_GOING ] ; then
            exit 1
        fi
    fi

fi

$COVER $LCOV_TOOL -o err.info -a mcdc_errs.dat --mcdc-coverage $LCOV_OPTS --msg-log mcdc_expr.log --ignore format,inconsistent,source
if [ 0 != $? ] ; then
    echo "ERROR: didn't ignore MC/DC errors"
    if [ 0 == $KEEP_GOING ] ; then
        exit 1
    fi
fi
grep -E "MC/DC group .* expression .* changed from" mcdc_expr.log
if [ 0 != $? ] ; then
    echo "ERROR: did not see MC/DC expression error"
    if [ 0 == $KEEP_GOING ] ; then
        exit 1
    fi
fi
grep -E "MC/DC group .* non-contiguous expression .* found" mcdc_expr.log
if [ 0 != $? ] ; then
    echo "ERROR: did not see MC/DC contiguous error"
    if [ 0 == $KEEP_GOING ] ; then
        exit 1
    fi
fi
grep -E "unexpected line number .* in condition data record .*" mcdc_expr.log
if [ 0 != $? ] ; then
    echo "ERROR: did not see MC/DC contiguous error"
    if [ 0 == $KEEP_GOING ] ; then
        exit 1
    fi
fi

if [ -d mycache ] ; then
    find mycache -type f -exec chmod ugo+r {} \;
fi

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'message_5' $LOCAL_COVERAGE
fi

echo "Tests passed"
