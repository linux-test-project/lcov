#!/bin/bash
set +x

# ============================================================================
# part3 of the lcov format test (see setup_common.sh).
# Covers: records of a cover type which is turned off, and the skipped-record
#   notes
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part3.d
    exit 0
fi

WORKDIR=part3.d
source ./setup_common.sh

#
# Records of a cover type which is turned off.
#
# Such a record is dropped as soon as its tag is recognized - before the
# regular expression which would parse it is run - because there is nowhere to
# put the data and that expression is essentially the whole cost of reading the
# record.  It is also the whole of the validation, so the visible consequence is
# that a malformed record of a disabled type is accepted in silence.  Each case
# below is run twice: with its cover type enabled, where the malformed record is
# an ERROR_FORMAT, and with it disabled, where the same input is read cleanly.
#
# What is NOT conditional is where a record appears: the type is checked after
# the section structure is, so a coverpoint record outside any section is still
# an error with its cover type turned off.  That is the last case.
#

BASE_OPTS="$PARALLEL $PROFILE"

# each entry, '|' separated:  name, the option which enables the cover type, the
#  option which disables it (MC/DC is off by default and has no '--no-' option),
#  the message the reader must produce when the type is enabled
SKIP_CASES=(
    "skip_brda|--branch-coverage|--no-branch-coverage|\"skip_brda.info\":4: unexpected .info file record 'BRDA:x,0,0,1' in the section for 'test.c' beginning at line 2"
    "skip_mcdc|--mcdc-coverage||\"skip_mcdc.info\":4: unexpected .info file record 'MCDC:x,3,t,1,0,a>0' in the section for 'test.c' beginning at line 2"
    "skip_fn|--function-coverage|--no-function-coverage|\"skip_fn.info\":4: unexpected .info file record 'FN:x,myFunc' in the section for 'test.c' beginning at line 2"
)

# a malformed 'BRDA:' record - the tag is one the reader knows, the payload is
#  not something it can parse
cat > skip_brda.info <<'EOF'
TN:test_a
SF:test.c
DA:2,7
BRDA:x,0,0,1
DA:3,4
BRF:1
BRH:1
LF:2
LH:2
end_of_record
EOF

# ...and the same for 'MCDC:'
cat > skip_mcdc.info <<'EOF'
TN:test_a
SF:test.c
DA:2,7
MCDC:x,3,t,1,0,a>0
DA:3,4
MCF:1
MCH:1
LF:2
LH:2
end_of_record
EOF

# ...and for 'FN:', whose cover type is the one which is enabled by default
cat > skip_fn.info <<'EOF'
TN:test_a
SF:test.c
DA:2,7
FN:x,myFunc
DA:3,4
FNF:1
FNH:0
LF:2
LH:2
end_of_record
EOF

for CASE in "${SKIP_CASES[@]}" ; do
    NAME=${CASE%%|*}
    REST=${CASE#*|}
    ENABLE=${REST%%|*}
    REST=${REST#*|}
    DISABLE=${REST%%|*}
    MSG=${REST#*|}

    # with the cover type enabled, the malformed record is an error
    $COVER $LCOV_TOOL $BASE_OPTS $ENABLE --summary $NAME.info 2>&1 | tee $NAME.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        echo "Error:  expected a format error for '$NAME $ENABLE'"
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
    grep -qF "$MSG" $NAME.log
    if [ 0 != $? ] ; then
        echo "Error:  wrong or missing format message for '$NAME $ENABLE'; expected:"
        echo "  $MSG"
        cat $NAME.log
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi

    # ...and with it disabled, the record is dropped without being looked at:
    #  no message, no error exit - and the data which is still wanted is read
    rm -f ${NAME}_out.info
    #  ('empty' is ignored because these inputs carry only the one cover type
    #   under test, plus line data)
    $COVER $LCOV_TOOL $BASE_OPTS $DISABLE -o ${NAME}_out.info -a $NAME.info \
        --ignore empty,empty 2>&1 | tee ${NAME}_skip.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "Error:  unexpected error from lcov -a for '$NAME $DISABLE'"
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
    COUNT=`grep -c '(format)' ${NAME}_skip.log`
    if [ "$COUNT" != 0 ] ; then
        echo "Error:  '$NAME $DISABLE' should not check the record, but got $COUNT messages"
        cat ${NAME}_skip.log
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
    for EXPECT in 'SF:test.c' 'DA:2,7' 'DA:3,4' ; do
        grep -qxF "$EXPECT" ${NAME}_out.info
        if [ 0 != $? ] ; then
            echo "Error:  '$NAME $DISABLE' output is missing '$EXPECT':"
            cat ${NAME}_out.info
            if [ $KEEP_GOING == 0 ] ; then
                exit 1
            fi
        fi
    done
done

# A well-formed record of a disabled cover type, in a place where no coverpoint
#  record may appear.  Dropping the record because its type is off must not
#  swallow the structural error: the type is checked only after the record has
#  been found to be somewhere it belongs.
cat > skip_place.info <<'EOF'
BRDA:2,0,0,1
TN:test_a
SF:test.c
DA:2,7
LF:1
LH:1
end_of_record
EOF

MSG="\"skip_place.info\":1: unexpected .info file record 'BRDA:2,0,0,1' outside of a section:  expected 'TN:' or 'SF:'"
$COVER $LCOV_TOOL $BASE_OPTS --no-branch-coverage --summary skip_place.info 2>&1 | \
    tee skip_place.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected a format error for an out-of-section 'BRDA:' record"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
grep -qF "$MSG" skip_place.log
if [ 0 != $? ] ; then
    echo "Error:  wrong or missing message for an out-of-section 'BRDA:' record; expected:"
    echo "  $MSG"
    cat skip_place.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

#
# A note about data which the input carries and the command line throws away.
#
# The reader remembers which coverpoint types it saw, whether or not the type is
#  enabled - a record of a disabled type is dropped unparsed, but its tag is
#  still recognized, and that is all this needs - so that the point where the
#  report is finished can say which types went in and came out again.  Nearly
#  always the '--<type>-coverage' option is simply missing from the command line
#  rather than the user having meant to discard the data.
#

# one section carrying every coverpoint type there is
cat > skip_note.info <<'EOF'
TN:test_a
SF:test.c
FNL:0c,2,3
FNA:0,7,myFunc
FNC:0,2,10,0,1,callee
DA:2,7
BRDA:2,0,0,1
BRDA:2,0,1,0
MCDC:2,3,t,1,0,a>0
DA:3,4
FNF:1
FNH:1
FNCF:1
FNCH:1
BRF:2
BRH:1
MCF:1
MCH:1
LF:2
LH:2
end_of_record
EOF

# 'function' is the only one which is on by default, so turn it off too: with
#  nothing but line coverage enabled, all four types should be mentioned
$COVER $LCOV_TOOL $BASE_OPTS --no-function-coverage -o skip_note_out.info \
    -a skip_note.info 2>&1 | tee skip_note.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  unexpected error from lcov -a for skip_note"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
# each entry, '|' separated:  the type as the note names it, and the option the
#  note has to suggest
for CASE in 'function|--function-coverage' 'branch|--branch-coverage' \
            'MC/DC|--mcdc-coverage' 'callgraph|--callgraph-coverage' ; do
    TYPE=${CASE%%|*}
    OPT=${CASE#*|}
    for EXPECT in \
        "Note: $TYPE records were found in the input data, but $TYPE coverage is not enabled" \
        "- '$OPT' may be missing from the command line." ; do
        grep -qF -- "$EXPECT" skip_note.log
        if [ 0 != $? ] ; then
            echo "Error:  skip_note is missing '$EXPECT':"
            cat skip_note.log
            if [ $KEEP_GOING == 0 ] ; then
                exit 1
            fi
        fi
    done
done

# ...and with every type enabled, there is nothing to say
$COVER $LCOV_TOOL $BASE_OPTS --branch-coverage --mcdc-coverage \
    --callgraph-coverage -o skip_note_all_out.info -a skip_note.info $IGNORE \
    2>&1 | tee skip_note_all.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  unexpected error from lcov -a for skip_note, all types enabled"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
COUNT=`grep -c 'records were found in the input data' skip_note_all.log`
if [ "$COUNT" != 0 ] ; then
    echo "Error:  nothing is being thrown away, but got $COUNT notes"
    cat skip_note_all.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
# ...and exactly once, not once per type per place we ask:  '-a' reads the input
#  and then writes the result, and both of those are points where the question
#  gets asked
COUNT=`grep -c 'records were found in the input data' skip_note.log`
if [ "$COUNT" != 4 ] ; then
    echo "Error:  expected 4 notes (one per type), got $COUNT"
    cat skip_note.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

#
# The same question, asked by the operations which read '.info' files and never
#  write one.  The check belongs wherever a set of inputs has been read and
#  filtered - before the tool acts on it - and not only where a tracefile is
#  written, or 'lcov --summary', 'lcov --list' and genhtml would silently drop
#  the data and say nothing about it.
#
for CASE in "summary|$LCOV_TOOL $BASE_OPTS --summary skip_note.info" \
            "list|$LCOV_TOOL $BASE_OPTS --list skip_note.info" \
            "genhtml|$GENHTML_TOOL $BASE_OPTS -o skip_note_html skip_note.info --synthesize-missing --ignore source" ; do
    NAME=${CASE%%|*}
    CMD=${CASE#*|}
    rm -rf skip_note_html
    # 'function' is on by default:  turn it off so that this input, which
    #  carries every type there is, has all four to complain about
    $COVER $CMD --no-function-coverage 2>&1 | tee skip_note_$NAME.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "Error:  unexpected error from $NAME for skip_note"
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
    COUNT=`grep -c 'records were found in the input data' skip_note_$NAME.log`
    if [ "$COUNT" != 4 ] ; then
        echo "Error:  expected 4 notes from $NAME, got $COUNT"
        cat skip_note_$NAME.log
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done

# The other half of the same check:  a type which IS enabled and which the input
#  has no coverpoints for at all.  That is an 'empty' error, and it too used to
#  be reachable only on a write path.
cat > skip_note_lines.info <<'EOF'
TN:test_a
SF:test.c
DA:2,7
DA:3,4
LF:2
LH:2
end_of_record
EOF

for CASE in "summary|$LCOV_TOOL $BASE_OPTS --summary skip_note_lines.info" \
            "list|$LCOV_TOOL $BASE_OPTS --list skip_note_lines.info" \
            "genhtml|$GENHTML_TOOL $BASE_OPTS -o skip_note_html skip_note_lines.info --synthesize-missing --ignore source" ; do
    NAME=${CASE%%|*}
    CMD=${CASE#*|}
    rm -rf skip_note_html
    $COVER $CMD --branch-coverage --mcdc-coverage 2>&1 | \
        tee skip_note_empty_$NAME.log
    if [ 0 == ${PIPESTATUS[0]} ] ; then
        echo "Error:  expected an 'empty' error from $NAME but didn't see it"
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
    grep -qF "ERROR: (empty)" skip_note_empty_$NAME.log
    if [ 0 != $? ] ; then
        echo "Error:  no 'empty' error from $NAME for a lines-only input:"
        cat skip_note_empty_$NAME.log
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done

# ...and '--extract'/'--remove', which is the one read that does not go through
#  the shared merge:  the patterns are applied as the file is read, so the answer
#  is final where that read finishes and nowhere earlier.  Both halves, because
#  this is a different call site and not a different question
$COVER $LCOV_TOOL $BASE_OPTS --extract skip_note.info '*test.c' \
    -o skip_note_extract_out.info --no-function-coverage 2>&1 |
    tee skip_note_extract.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  unexpected error from lcov --extract for skip_note"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
COUNT=`grep -c 'records were found in the input data' skip_note_extract.log`
if [ "$COUNT" != 4 ] ; then
    echo "Error:  expected 4 notes from --extract, got $COUNT"
    cat skip_note_extract.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

$COVER $LCOV_TOOL $BASE_OPTS --remove skip_note_lines.info '*nosuch.c' \
    -o skip_note_remove_out.info --branch-coverage --mcdc-coverage \
    --ignore unused 2>&1 | tee skip_note_remove.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected an 'empty' error from lcov --remove but didn't see it"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
grep -qF "ERROR: (empty)" skip_note_remove.log
if [ 0 != $? ] ; then
    echo "Error:  no 'empty' error from --remove for a lines-only input:"
    cat skip_note_remove.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

#
# ...and the case which is not an error at all:  code which the producer did
#  measure for a type and which has none of it.  A Java application with no
#  branch in it is the example which found this - jacoco2lcov writes 'BRF:0' for
#  such a file - but plain C has the same shape as soon as a report is narrowed
#  to one straight-line file.  'no data found' is the summary's answer to that,
#  not an error's.
#
# What tells the cases apart is the count records, summed over the inputs:
#  'BRF:0' says the branches of this file were counted and there were none, a
#  total which is not zero says they were counted and this run lost them, and no
#  'BRF:' at all says nothing either way.  Only the first of the three is excused
#  - see '@lcovutil::coverTypeInputTotal'.
#
# 'function' deliberately has no such record:  'FNF:0' is what an ordinary
#  header of macros says about itself, and lcov writes it for every section, so
#  it cannot carry this meaning.
#
cat > skip_note_counted.info <<'EOF'
TN:test_a
SF:test.c
FNL:0,2,3
FNA:0,7,myFunc
DA:2,7
DA:3,4
LF:2
LH:2
FNF:1
FNH:1
BRF:0
BRH:0
MCF:0
MCH:0
FNCF:0
FNCH:0
end_of_record
EOF

# every type enabled, and every one of them counted and empty:  no message at
#  all.  '--callgraph-coverage' needs function coverage, so that one stays on -
#  and this input has a function for it
ALL_TYPES="--branch-coverage --mcdc-coverage --callgraph-coverage"
for CASE in "aggregate|$LCOV_TOOL $BASE_OPTS -a skip_note_counted.info -o skip_note_counted_out.info" \
            "summary|$LCOV_TOOL $BASE_OPTS --summary skip_note_counted.info" \
            "list|$LCOV_TOOL $BASE_OPTS --list skip_note_counted.info" \
            "extract|$LCOV_TOOL $BASE_OPTS --extract skip_note_counted.info '*test.c' -o skip_note_counted_extract.info" \
            "genhtml|$GENHTML_TOOL $BASE_OPTS -o skip_note_counted_html skip_note_counted.info --synthesize-missing --ignore source" ; do
    NAME=${CASE%%|*}
    CMD=${CASE#*|}
    rm -rf skip_note_counted_html
    eval $COVER $CMD $ALL_TYPES 2>&1 | tee skip_note_counted_$NAME.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        echo "Error:  unexpected error from $NAME for a counted-empty input"
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
    grep -qF "(empty)" skip_note_counted_$NAME.log
    if [ 0 == $? ] ; then
        echo "Error:  $NAME reported 'empty' for a type the input counted:"
        cat skip_note_counted_$NAME.log
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done

# the assertion has to survive being written back out, or the next tool in the
#  pipeline sees the file the error was written for.  (lcov used to drop a zero
#  'BRF:'/'MCF:' pair on the floor - the count is recomputed from the
#  coverpoints, so the pair looked like pure redundancy)
for TAG in BRF BRH MCF MCH FNCF FNCH ; do
    grep -qE "^$TAG:0\$" skip_note_counted_out.info
    if [ 0 != $? ] ; then
        echo "Error:  'lcov -a' dropped the '$TAG:0' assertion:"
        cat skip_note_counted_out.info
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done
$COVER $GENHTML_TOOL $BASE_OPTS -o skip_note_counted_rt_html \
    skip_note_counted_out.info $ALL_TYPES --synthesize-missing --ignore source \
    2>&1 | tee skip_note_counted_rt.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  genhtml of the round-tripped counted-empty input failed"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

# ...and the counts have to cross the fork boundary too, or a parallel read
#  loses them and the error comes back for exactly the input which said it
#  should not.  Two inputs and '--parallel 2', so that at least one of them is
#  counted by a child and handed back
sed -e 's/SF:test.c/SF:test2.c/' skip_note_counted.info > skip_note_counted2.info
$COVER $LCOV_TOOL $BASE_OPTS -a skip_note_counted.info \
    -a skip_note_counted2.info --parallel 2 -o skip_note_counted_par.info \
    $ALL_TYPES 2>&1 | tee skip_note_counted_par.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  unexpected error from a parallel read of a counted-empty input"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
grep -qF "(empty)" skip_note_counted_par.log
if [ 0 == $? ] ; then
    echo "Error:  the counts did not survive the fork:"
    cat skip_note_counted_par.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

# ...and we pass on only the assertions we were given:  with no count record in
#  the input, a report with no coverpoints still gets written without one
$COVER $LCOV_TOOL $BASE_OPTS -a skip_note_lines.info \
    -o skip_note_uncounted_out.info --branch-coverage --mcdc-coverage \
    --ignore-errors empty 2>&1 | tee skip_note_uncounted.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  unexpected error from lcov -a for skip_note_uncounted"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
grep -qE '^(BRF|MCF):' skip_note_uncounted_out.info
if [ 0 == $? ] ; then
    echo "Error:  wrote a zero count record for a type nothing counted:"
    cat skip_note_uncounted_out.info
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

# one type at a time, to show the excuse is per type and not a blanket one:
#  strip the MC/DC and callgraph pairs and those two are reported while 'branch'
#  is not.  '--ignore-errors empty' so that all of them get as far as being said
grep -vE '^(MCF|MCH|FNCF|FNCH):' skip_note_counted.info > skip_note_branch.info
$COVER $LCOV_TOOL $BASE_OPTS --summary skip_note_branch.info $ALL_TYPES \
    --ignore-errors empty 2>&1 | tee skip_note_branch.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    echo "Error:  unexpected error from lcov --summary for skip_note_branch"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
for EXPECT in 'MC/DC coverage enabled but no corresponding coverpoints found' \
              'no call-site data was found in any input file' ; do
    grep -qF -- "$EXPECT" skip_note_branch.log
    if [ 0 != $? ] ; then
        echo "Error:  skip_note_branch is missing '$EXPECT':"
        cat skip_note_branch.log
        if [ $KEEP_GOING == 0 ] ; then
            exit 1
        fi
    fi
done
grep -qF 'branch coverage enabled but no corresponding coverpoints found' \
    skip_note_branch.log
if [ 0 == $? ] ; then
    echo "Error:  'branch' was counted empty but still reported:"
    cat skip_note_branch.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

# ...and the case the count is there to keep reporting:  coverpoints which the
#  input counted and which this run's filters then removed.  'BRF:2' says the
#  branches were there, the report has none, and the difference is the filter -
#  which is the thing a report with no branches in it ought to be saying.
cat > skip_note_filtered.c <<'EOF'
int f(int x) {
  return x;
}
EOF
cat > skip_note_filtered.info <<'EOF'
TN:test_a
SF:skip_note_filtered.c
FNL:0,1,3
FNA:0,7,f
DA:2,7
BRDA:2,0,0,1
BRDA:2,0,1,0
LF:1
LH:1
FNF:1
FNH:1
BRF:2
BRH:1
end_of_record
EOF
$COVER $LCOV_TOOL $BASE_OPTS -a skip_note_filtered.info \
    -o skip_note_filtered_out.info --branch-coverage --filter branch 2>&1 | \
    tee skip_note_filtered.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected an 'empty' error for filtered-away branches"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
grep -qF "ERROR: (empty) branch coverage enabled" skip_note_filtered.log
if [ 0 != $? ] ; then
    echo "Error:  no 'empty' error when the filter removed every branch:"
    cat skip_note_filtered.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi

# ...and 'function' is not excusable:  'FNF:0' is not one of these assertions
cat > skip_note_nofunc.info <<'EOF'
TN:test_a
SF:test.c
DA:2,7
DA:3,4
LF:2
LH:2
FNF:0
FNH:0
end_of_record
EOF
$COVER $LCOV_TOOL $BASE_OPTS --summary skip_note_nofunc.info 2>&1 | \
    tee skip_note_nofunc.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    echo "Error:  expected an 'empty' error for 'FNF:0' but didn't see it"
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi
grep -qF "ERROR: (empty) function coverage enabled" skip_note_nofunc.log
if [ 0 != $? ] ; then
    echo "Error:  wrong or missing 'empty' error for 'FNF:0':"
    cat skip_note_nofunc.log
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
fi


echo "Tests passed"

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'format_3' $LOCAL_COVERAGE 0
fi
