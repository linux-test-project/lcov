#!/bin/bash
set +x

source ../../common.tst

# This test attempts to look like an invalid merge of coverage data from
# two builds which (accidentally) are using different source code versions.
# This is the scenario that the '--version-script' checks are intended to
# address - but the user might not know about that feature or might not
# be using ig - and we want to report that something funky is happening.

# Merge two captures of the 'same' program where function end lines differ
#   between the two versions, while the start lines do not:
#     1. template function which gains a defaulted template parameter
#     2. template function containing a lambda which gains statements
#     3. class template (gains a defaulted parameter) with a regular member
#   lcov is expected to report an 'inconsistent' error for each.  And one
#   whose start line does differ:
#     4. template function which moves down a line, and gains an
#        instantiation - so its names are aliases of one definition

LCOV_OPTS="--branch-coverage --no-external $PARALLEL $PROFILE"
MERGE_OPTS="--branch-coverage $PARALLEL $PROFILE"

rm -rf *.gcda *.gcno a.out *.info* *.log src

clean_cover

if [[ 1 == $CLEAN_ONLY ]] ; then
    exit 0
fi

if ! type ${CXX} >/dev/null 2>&1 ; then
    echo "Missing tool: ${CXX}" >&2
    exit 2
fi

if [ 'x' == "x$GENHTML_TOOL" ] ; then
    GENHTML_TOOL=${LCOV_HOME}/bin/genhtml
    LCOV_TOOL=${LCOV_HOME}/bin/lcov
    GENINFO_TOOL=${LCOV_HOME}/bin/geninfo
fi
if [ "$COVER" != '' ] ; then
    CAPTURE=$GENINFO_TOOL
else
    CAPTURE="$LCOV_TOOL --capture --directory"
fi

IFS='.' read -r -a VER <<< `${CC} -dumpversion`
if [ "${VER[0]}" -lt 5 ] ; then
    echo "SKIP: need at least gcc/5 to run this test: -std=c++11"
    exit 0
fi

# build and capture one version.  Both versions use the same header path
#   (src/), so that the SF: names in the two .info files are identical.
capture_version() {
    ver=$1
    rm -rf src *.gcda *.gcno a.out
    mkdir src
    cp $ver/*.h src/
    ${CXX} -std=c++11 --coverage -I src main.cpp -o a.out
    if [ 0 != $? ] ; then
        echo "compile of $ver failed"
        exit 1
    fi
    ./a.out 1
    if [ 0 != $? ] ; then
        echo "execute of $ver failed"
        exit 1
    fi
    $COVER $CAPTURE . $LCOV_OPTS -o $ver.info --ignore empty
    if [ 0 != $? ] ; then
        echo "capture of $ver failed"
        exit 1
    fi
}

capture_version v1
capture_version v2

for ver in v1 v2 ; do
    for f in tmplfunc lambda member moved ; do
        grep -q "^SF:.*src/$f.h" $ver.info
        if [ 0 != $? ] ; then
            echo "src/$f.h not found in $ver.info"
            exit 1
        fi
    done
done

# gcov 8 and later record where each function ends.  For older ones, lcov
#   derives the end from the last line with data in the function - which is
#   the line before the closing brace in each of these examples
if [ "${VER[0]}" -lt 8 ] ; then
    END_ADJUST=1
else
    END_ADJUST=0
fi

# 'check_end info header start,end ...':  info has a function at start,end in
#   src/header.h - where 'end' is the closing brace
check_end() {
    local info=$1
    shift
    while [ $# -gt 0 ] ; do
        local start=${2%,*}
        local end=$(( ${2#*,} - END_ADJUST ))
        awk -v h="src/$1.h" -v r="$start,$end" '
            /^SF:/ { inF = (substr($0, length($0) - length(h) + 1) == h) }
            inF && /^FNL:/ { split(substr($0, 5), a, ",");
                             if (a[2] "," a[3] == r) found = 1 }
            END { exit !found }' $info
        if [ 0 != $? ] ; then
            echo "$info: expected a function at $start,$end in $1.h"
            exit 1
        fi
        shift 2
    done
}

# the merge checks, without and with demangling:  the names - and so which
#   definitions match - differ
for DEMANGLE in '' '--demangle-cpp' ; do
    echo "*** merge checks ${DEMANGLE:-without demangling}"
    MOPTS="$MERGE_OPTS $DEMANGLE"
    # merge without ignoring the inconsistency:  expect failure
    $COVER $LCOV_TOOL $MOPTS -a v1.info -a v2.info -o merged.info --msg-log merge_err.log
    if [ 0 == $? ] ; then
        echo "expected merge to fail"
        exit 1
    fi
    grep -E 'ERROR: \(inconsistent\)' merge_err.log
    if [ 0 != $? ] ; then
        echo "did not find expected inconsistent error"
        exit 1
    fi

    # now ignore it: expect a warning for each example
    $COVER $LCOV_TOOL $MOPTS -a v1.info -a v2.info -o merged.info --ignore inconsistent --msg-log merge_warn.log
    if [ 0 != $? ] ; then
        echo "merge with --ignore inconsistent failed"
        exit 1
    fi
    for fn in tmplfunc lamfunc get ; do
        grep -E "WARNING: \(inconsistent\).*mismatched end line for .*$fn" merge_warn.log
        if [ 0 != $? ] ; then
            echo "did not find inconsistent warning for $fn"
            exit 1
        fi
    done

    # one message per function:  the per-testcase function data, merged after
    #   the summary, does not say it again
    for fn in tmplfunc lamfunc get ; do
        N=`grep -c -E "WARNING: \(inconsistent\).*mismatched end line for .*$fn" merge_warn.log`
        if [ 1 != "$N" ] ; then
            echo "expected one end line warning for $fn, found $N"
            exit 1
        fi
    done

    # the merged definition keeps the larger end line
    check_end merged.info tmplfunc 6,12 lambda 6,14 member 10,14

    # intersect and subtract compare the same definitions
    $COVER $LCOV_TOOL $MOPTS --intersect v2.info -o intersect.info --msg-log intersect_err.log v1.info
    if [ 0 == $? ] ; then
        echo "expected intersect to fail"
        exit 1
    fi
    grep -E 'ERROR: \(inconsistent\)' intersect_err.log
    if [ 0 != $? ] ; then
        echo "did not find expected intersect inconsistent error"
        exit 1
    fi
    for op in intersect subtract ; do
        $COVER $LCOV_TOOL $MOPTS --$op v2.info -o $op.info --ignore inconsistent,empty --msg-log ${op}_warn.log v1.info
        if [ 0 != $? ] ; then
            echo "$op with --ignore inconsistent failed"
            exit 1
        fi
        for fn in tmplfunc lamfunc get ; do
            grep -E "WARNING: \(inconsistent\).*mismatched end line for .*$fn" ${op}_warn.log
            if [ 0 != $? ] ; then
                echo "did not find $op inconsistent warning for $fn"
                exit 1
            fi
        done
    done
    # tmplfunc and Box::get are different instantiations - different names - in
    #   the two versions, so only lamfunc is common to both
    check_end intersect.info lambda 6,14

    # 'moved' starts on line 13 in v1, 14 in v2:  one message, whichever
    #   way round the two are merged
    N=`grep -c -E "WARNING: \(inconsistent\).*duplicate function '[^']*moved.* starts on line .*:(13 but previous definition started on 14|14 but previous definition started on 13)" merge_warn.log`
    if [ 1 != "$N" ] ; then
        echo "expected one duplicate function warning for moved, found $N"
        exit 1
    fi
    for op in intersect subtract ; do
        grep -E "WARNING: \(inconsistent\).*duplicate function '[^']*moved.* starts on line .*:13 but previous definition started on 14" ${op}_warn.log
        if [ 0 != $? ] ; then
            echo "did not find $op duplicate function warning for moved"
            exit 1
        fi
    done
done

echo "Tests passed"

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'basicBlock' $LOCAL_COVERAGE 1
fi
