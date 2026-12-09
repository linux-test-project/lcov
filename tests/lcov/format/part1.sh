#!/bin/bash
set +x

# ============================================================================
# part1 of the lcov format test (see setup_common.sh).
# Covers: the format/negative/excessive checks on format.info, count
#   canonicalization (XS vs pure Perl), and what the diagnostics say
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part1.d
    exit 0
fi

WORKDIR=part1.d
source ./setup_common.sh


$COVER $LCOV_TOOL $LCOV_OPTS --summary format.info 2>&1 | tee err1.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected error from lcov --summary but didn't see it"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
ERRS=`grep -c 'ERROR: (negative)' err1.log`
if [ "$ERRS" != 1 ] ; then
    echo "didn't see expected 'negative' error"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

$COVER $LCOV_TOOL $LCOV_OPTS --summary format.info --ignore negative 2>&1 | tee err2.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected error from lcov --summary negative but didn't see it"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
ERRS=`grep -c 'ERROR: (format)' err2.log`
if [ "$ERRS" != 1 ] ; then
    echo "didn't see expected 'format' error"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

$COVER $LCOV_TOOL $LCOV_OPTS -o out.info -a format.info --ignore format,negative 2>&1 | tee warn.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  unexpected error from lcov -add"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
for type in format negative ; do
    COUNT=`grep -c "WARNING: ($type)" warn.log`
    if [ "$COUNT" != 3 ] ; then
        echo "didn't see expected '$type' warnings: $COUNT"
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
    # and look for the summary count:
    grep "$type: 3" warn.log
    if [ 0 != $? ] ; then
        echo "didn't see Type summary count"
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done


# the file we wrote should be clean
$COVER $LCOV_TOOL $LCOV_OPTS --summary out.info
if [ 0 != $? ] ; then
    echo "Error:  unexpected error from lcov --summary"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

rm -f out2.info
# test excessive count messages
$COVER $LCOV_TOOL $LCOV_OPTS -o out2.info -a format.info --ignore format,format,negative,negative --rc excessive_count_threshold=1000000 2>&1 | tee excessive.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected excessive hit count message"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
grep "ERROR: (excessive) Unexpected excessive hit count" excessive.log
if [ 0 != $? ] ; then
    echo "Error:  expected excessive hit count message but didn't find it"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
if [ -e out2.info ] ; then
    echo "Error: expected error to terminate processing - but out2.info generated"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

# check that --keep-going works as expected
$COVER $LCOV_TOOL $LCOV_OPTS -o out2.info -a format.info --ignore format,format,negative,negative --rc excessive_count_threshold=1000000 --keep-going 2>&1 | tee keepGoing.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected excessive hit count message"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
grep "ERROR: (excessive) Unexpected excessive hit count" keepGoing.log
if [ 0 != $? ] ; then
    echo "Error:  expected excessive hit count message but didn't find it"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
if [ ! -e out2.info ] ; then
    echo "Error: expected --keep-going to continue execution - but out2.info not found"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
diff out.info out2.info
if [ 0 != $? ] ; then
    echo "Error: mismatched output generated"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

$COVER $LCOV_TOOL $LCOV_OPTS -o out.info -a format.info --ignore format,format,negative,negative,excessive --rc excessive_count_threshold=1000000 2>&1 | tee warnExcessive.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected to warn"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
COUNT=`grep -c -E 'WARNING: \(excessive\) Unexpected excessive .+ count' warnExcessive.log`
if [ $COUNT -lt 3 ] ; then
    echo "Error:  unexpectedly found only $COUNT messages"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

#
# Count canonicalization, and the XS/pure-Perl agreement that depends on it.
#
# A count field is an integer of a bounded width - the XS implementation stores
# it in an int64 - but the reader used to accept anything
# Scalar::Util::looks_like_number would take and, in pure Perl, store it
# verbatim.  So the same tracefile produced different numbers depending on
# whether XSLoader::load had succeeded:
#
#   - '1.5' was stored as 1 by XS and as 1.5 by pure Perl
#   - '1.67e+20' was clamped by XS and written back out by pure Perl AS
#     '1.67e+20', a count field the format does not have
#   - '-0' was normalized to 0 by XS and kept as '-0' by pure Perl
#   - 'nan' and 'inf' pass looks_like_number and fail no test below it: in XS the
#     narrowing conversion turned either into INT64_MIN, which for a branch was
#     the '-' (not evaluated) marker
#   - merging two counts near the top of the range overflowed in XS (undefined
#     behaviour) and promoted to a float in pure Perl
#
# Each case below is checked two ways.  Against the value it must produce, which
# is what the reader owes its caller;  and against the other backend, byte for
# byte in both the tracefile and the diagnostics, because "which numbers are
# right" is not a question a user can be asked to answer by rebuilding.
#
# The comparison legs are skipped when XS is not built (both legs would be pure
# Perl and would trivially agree), but the value assertions run either way.
#

CANON_OPTS="$PARALLEL $PROFILE --branch-coverage --mcdc-coverage"

XS_BUILT=`perl -I$LCOV_HOME/lib -e 'use lcovutil; print $lcovutil::XS_LOADED ? 1 : 0;' 2>/dev/null`

# run one input under both backends; on return $can_out holds the XS (or, when
# XS is not built, the only) tracefile and $can_log its diagnostics
run_both()
{
    local name="$1" ; shift

    can_out=${name}_out.info
    can_log=${name}.log
    rm -f $can_out ${name}_pp_out.info

    $COVER $LCOV_TOOL $CANON_OPTS -o $can_out "$@" 2>&1 | tee $can_log
    can_rc=${PIPESTATUS[0]}

    if [ "$XS_BUILT" == "1" ] ; then
        LCOV_PURE_PERL=1 $COVER $LCOV_TOOL $CANON_OPTS -o ${name}_pp_out.info \
            "$@" 2>&1 | tee ${name}_pp.log
        if [ "${PIPESTATUS[0]}" != "$can_rc" ] ; then
            echo "Error:  '$name' exit status differs between backends:" \
                 "XS=$can_rc pure-Perl=${PIPESTATUS[0]}"
            if [ $KEEP_GOING == 0 ] ; then
                exit 1
            fi
        fi
        diff $can_out ${name}_pp_out.info
        if [ 0 != $? ] ; then
            echo "Error:  '$name' tracefile differs between XS and pure Perl"
            if [ $KEEP_GOING == 0 ] ; then
                exit 1
            fi
        fi
        # the diagnostics are compared as well as the data:  a file which one
        #  backend complains about and the other accepts is the same defect.
        #  The only licensed difference is the name of the file being written,
        #  which the two legs cannot share.
        sed -e "s/${name}_pp_out\.info/${name}_out.info/" ${name}_pp.log \
            > ${name}_pp_cmp.log
        diff $can_log ${name}_pp_cmp.log
        if [ 0 != $? ] ; then
            echo "Error:  '$name' diagnostics differ between XS and pure Perl"
            if [ $KEEP_GOING == 0 ] ; then
                exit 1
            fi
        fi
    fi
}

# every one of these records is 'a number' by looks_like_number, and none of
#  them is a count the .info format can carry
cat > canon.info <<'EOF'
TN:test_a
SF:test.c
DA:2,1.5
DA:3,1.67e+20
DA:4,-0
BRDA:2,0,0,1.5
BRDA:2,0,1,9223372036854775808
BRDA:2,0,2,-0
MCDC:3,2,t,99999999999999999999999,0,a
MCDC:3,2,f,1,1,b
BRF:3
BRH:2
MCF:2
MCH:2
LF:3
LH:2
end_of_record
EOF

# 'empty' is ignored throughout this section: these inputs carry no function
#  data, which is a cover type that is on by default
run_both canon -a canon.info --ignore empty,empty
if [ 0 != $can_rc ] ; then
    echo "Error:  unexpected error reading canon.info"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
# truncated toward zero, clamped at 9223372036854775807, and '-0' is 0 - with no
#  diagnostic, because none of these is out of range for the format, only for
#  the field width
for EXPECT in 'DA:2,1' 'DA:3,9223372036854775807' 'DA:4,0' \
              'BRDA:2,0,0,1' 'BRDA:2,0,1,9223372036854775807' 'BRDA:2,0,2,0' \
              'MCDC:3,2,t,9223372036854775807,0,a' ; do
    grep -qxF "$EXPECT" $can_out
    if [ 0 != $? ] ; then
        echo "Error:  canon.info output is missing '$EXPECT':"
        cat $can_out
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done
# and nothing was written that is not an integer
grep -E '^(DA|BRDA|MCDC):.*[.eE+]' $can_out
if [ 0 == $? ] ; then
    echo "Error:  canon.info output has a non-integer count:"
    cat $can_out
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

# merging two counts at the top of the range.  Reading either file on its own
#  needs no arithmetic;  it is the merge which used to overflow.
cat > sat.info <<'EOF'
TN:test_a
SF:test.c
DA:2,9223372036854775807
DA:3,9223372036854775807
BRDA:2,0,0,9223372036854775807
BRDA:2,0,1,9223372036854775807
MCDC:3,2,t,9223372036854775807,0,a
MCDC:3,2,f,9223372036854775807,1,b
BRF:2
BRH:2
MCF:2
MCH:2
LF:2
LH:2
end_of_record
EOF

run_both sat -a sat.info -a sat.info --ignore empty,empty
if [ 0 != $can_rc ] ; then
    echo "Error:  unexpected error merging sat.info with itself"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
# held at the top of the range rather than wrapping negative (XS) or turning
#  into 1.8446744073709552e+19 (pure Perl)
for EXPECT in 'DA:2,9223372036854775807' 'DA:3,9223372036854775807' \
              'BRDA:2,0,0,9223372036854775807' \
              'BRDA:2,0,1,9223372036854775807' \
              'MCDC:3,2,t,9223372036854775807,0,a' \
              'MCDC:3,2,f,9223372036854775807,1,b' ; do
    grep -qxF "$EXPECT" $can_out
    if [ 0 != $? ] ; then
        echo "Error:  saturating merge produced the wrong count, expected '$EXPECT':"
        cat $can_out
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done

# 'nan' and 'inf' - numbers by looks_like_number, not counts
cat > notacount.info <<'EOF'
TN:test_a
SF:test.c
DA:2,nan
DA:3,inf
BRDA:2,0,0,nan
BRDA:2,0,1,inf
BRF:2
BRH:1
LF:2
LH:1
end_of_record
EOF

# reported, and reported as a format error rather than as anything to do with
#  the value's sign or size
$COVER $LCOV_TOOL $CANON_OPTS --summary notacount.info 2>&1 | tee notacount.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected a format error for a 'nan' count"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
grep -qF "non-integer hit count 'nan'" notacount.log
if [ 0 != $? ] ; then
    echo "Error:  missing 'non-integer hit count' message:"
    cat notacount.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

# ...and when the user chooses to accept the file anyway, the count is zero in
#  both backends - not INT64_MIN, and for a branch not the '-' marker
#  'format' is named only once, so the warnings are printed rather than merely
#  counted
run_both notacount_ignore -a notacount.info --ignore empty,empty,format
if [ 0 != $can_rc ] ; then
    echo "Error:  unexpected error reading notacount.info with 'format' ignored"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
# the first error above aborts the read, so the remaining records are only
#  visible on this leg.  All four are reported, and all four as 'format'.
for MSG in "non-integer hit count 'nan'" "non-integer hit count 'inf'" \
           "non-integer taken count 'nan'" "non-integer taken count 'inf'" ; do
    grep -qF "$MSG" $can_log
    if [ 0 != $? ] ; then
        echo "Error:  missing message \"$MSG\":"
        cat $can_log
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done
for EXPECT in 'DA:2,0' 'DA:3,0' 'BRDA:2,0,0,0' 'BRDA:2,0,1,0' ; do
    grep -qxF "$EXPECT" $can_out
    if [ 0 != $? ] ; then
        echo "Error:  a rejected count should be 0, expected '$EXPECT':"
        cat $can_out
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done

#
# What the diagnostics say.
#
# Each of the three below is a message a user reads in order to find out which of
# two versions of a file they are looking at, or what the name of their testcase
# has become.  The message is the whole of the fix, so the message is what is
# asserted - none of these changes any data.
#
# 1. '--checksum' against a line the source file does not have.  The range
#    message is built around a noun for the kind of coverpoint whose line number
#    is out of range, and that noun is optional - the caller which hashes a 'DA:'
#    record does not pass one.  With no default it produced two 'uninitialized
#    value' warnings out of the library and then a message with a hole where the
#    noun belongs.
# 2. the checksum mismatch itself, which read 'mismatch at between source' - the
#    words of two versions of the message, run together.
# 3. the 'TN:' record whose testcase name contains a character which cannot
#    appear in one.  The character is replaced and the replacement reported,
#    because the name in the report is then not the name the user wrote.  The
#    report was built at end of file out of the name in force there, which is
#    whatever the LAST 'TN:' record set:  in a tracefile with more than one
#    section it named a substitution which had never been made.
#

printf 'line one\nline two\nline three\n' > chksrc.c

# line 1's checksum is simply wrong, and line 99 is not a line of the file - the
#  reader hashes 'no such line' as 0 - so one input reaches both messages
cat > chk.info <<'EOF'
TN:test_a
SF:chksrc.c
DA:1,1,AAAAAAAAAAAAAAAAAAAAAA
DA:99,1,BBBBBBBBBBBBBBBBBBBBBB
LF:2
LH:2
end_of_record
EOF

# 'version' and 'range' are each named once, so both messages are printed rather
#  than merely counted
$COVER $LCOV_TOOL $BASE_OPTS --summary chk.info --checksum \
    --ignore version,range,empty,empty 2>&1 | tee chk.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  unexpected error reading chk.info"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
for MSG in \
    "checksum mismatch between source chksrc.c:1 and chk.info: AAAAAAAAAAAAAAAAAAAAAA -> " \
    "unknown line '99' in chksrc.c: there are only 3 lines in the file." ; do
    grep -qF "$MSG" chk.log
    if [ 0 != $? ] ; then
        echo "Error:  wrong or missing '--checksum' message; expected:"
        echo "  $MSG"
        cat chk.log
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done
# the noun is 'line', not nothing, and getting there does not warn on the way
for NOT in 'mismatch at between' 'unknown  at line' 'uninitialized value' ; do
    grep -qF "$NOT" chk.log
    if [ 0 == $? ] ; then
        echo "Error:  chk.log contains '$NOT':"
        cat chk.log
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done

# two sections, and only the first one's 'TN:' record has a character in it which
#  has to be replaced
cat > tn.info <<'EOF'
TN:bad name
SF:test.c
DA:2,7
LF:1
LH:1
end_of_record
TN:goodname
SF:other.c
DA:1,9
LF:1
LH:1
end_of_record
EOF

$COVER $LCOV_TOOL $BASE_OPTS -o tn_out.info -a tn.info \
    --ignore empty,empty 2>&1 | tee tn.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  unexpected error reading tn.info"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
MSG="invalid characters removed from testname in tracefile tn.info: 'bad name'->'bad_name'"
grep -qF "$MSG" tn.log
if [ 0 != $? ] ; then
    echo "Error:  wrong or missing testname message; expected:"
    echo "  $MSG"
    cat tn.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
# the name of the OTHER section is not what 'bad name' was replaced by
grep -qF "goodname'" tn.log
if [ 0 == $? ] ; then
    echo "Error:  the testname message names a section it is not about:"
    cat tn.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
# ..and the name the message reports is the name the data is written under
for EXPECT in 'TN:bad_name' 'TN:goodname' ; do
    grep -qxF "$EXPECT" tn_out.info
    if [ 0 != $? ] ; then
        echo "Error:  tn.info output is missing '$EXPECT':"
        cat tn_out.info
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done

#
# A section which carries a coverpoint of some type has to carry that type's
#  pair of count records too - only their presence is checked, not their value.
#  One section per type, each missing some of its pair; the last section is
#  complete, and its 'FNCF:'/'FNCH:' pair with no 'FNC:' beside it is a
#  measurement of none, which is legal.  'branch' is turned off for the second
#  run:  the pair is a property of the file, so it is still required.
cat > count_records.info <<'EOF'
TN:
SF:noLine.c
DA:1,1
LH:1
end_of_record
SF:noFunction.c
FN:1,2,blandings
FNDA:1,blandings
DA:1,1
LF:1
LH:1
end_of_record
SF:noBranch.c
DA:1,1
LF:1
LH:1
BRDA:1,0,0,1
BRDA:1,0,1,0
end_of_record
SF:noMcdc.c
DA:1,1
LF:1
LH:1
MCDC:1,2,t,1,0,a
MCDC:1,2,f,0,0,a
MCF:2
end_of_record
SF:noCalls.c
FNL:0,1,2
FNA:0,1,emsworth
FNF:1
FNH:1
FNC:0,1,5,0,1,callee
FNCH:1
DA:1,1
LF:1
LH:1
end_of_record
SF:complete.c
FNL:0,1,2
FNA:0,1,callee
FNF:1
FNH:1
FNCF:0
FNCH:0
DA:1,1
LF:1
LH:1
end_of_record
EOF

$COVER $LCOV_TOOL $BASE_OPTS -a count_records.info -o count_records_out.info \
    --branch-coverage --mcdc-coverage --callgraph-coverage 2>&1 | \
    tee count_records.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected a 'format' error for missing count records"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

for BRANCH in --branch-coverage --no-branch-coverage ; do
    $COVER $LCOV_TOOL $BASE_OPTS -a count_records.info \
        -o count_records_out.info $BRANCH --mcdc-coverage \
        --callgraph-coverage --ignore format 2>&1 | \
        tee count_records$BRANCH.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "Error:  unexpected error for missing count records $BRANCH"
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
    for EXPECT in \
        "\"count_records.info\":5: missing 'LF:' count record for the line coverpoints in the section for 'noLine.c' beginning at line 2" \
        "\"count_records.info\":12: missing 'FNF:' and 'FNH:' count records for the function coverpoints in the section for 'noFunction.c' beginning at line 6" \
        "\"count_records.info\":19: missing 'BRF:' and 'BRH:' count records for the branch coverpoints in the section for 'noBranch.c' beginning at line 13" \
        "\"count_records.info\":27: missing 'MCH:' count record for the MC/DC coverpoints in the section for 'noMcdc.c' beginning at line 20" \
        "\"count_records.info\":38: missing 'FNCF:' count record for the call site coverpoints in the section for 'noCalls.c' beginning at line 28" ; do
        grep -qF "$EXPECT" count_records$BRANCH.log
        if [ 0 != $? ] ; then
            echo "Error:  missing message $BRANCH: $EXPECT"
            if [ $KEEP_GOING == 0 ] ; then
                exit 1
            fi
        fi
    done
    COUNT=`grep -c 'count record' count_records$BRANCH.log`
    if [ "$COUNT" != 5 ] ; then
        echo "Error:  expected 5 count record messages $BRANCH, got $COUNT"
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done

echo "Tests passed"

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'format_1' $LOCAL_COVERAGE 0
fi
