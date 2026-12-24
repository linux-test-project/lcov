#!/bin/bash
set +x

# ============================================================================
# part1 of the html2lcov test (see setup_common.sh).
# Covers: scenarios 1, 8, 1c, 2, 3, 14 (incl. 14d: frameset reports) and --help/bad option
# ============================================================================

if [[ "x" == ${LCOV_HOME}x ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part1.d
    exit 0
fi

WORKDIR=part1.d
source ./setup_common.sh

#-----------------------------------------------------------------------
# 1. round-trip + 8. profile:  unmodified source => all 'unchanged',
#    recovered .info DA records match the original.  An empty udiff (the
#    current source is identical to the report) is a NORMAL, expected outcome:
#    html2lcov reports it as a non-fatal 'empty' WARNING and still exits 0.
#    (The recovered .info has no branch data, so the unrelated branch-coverage
#    'empty' warning is also emitted;  both share the 'empty' class, so we
#    '--ignore empty' here -- the point is simply that the run succeeds.)
#    We pass '-o out1.xyz' (with an extension) to exercise the base-name
#    derivation:  the trailing '.xyz' must be stripped so the artifacts land at
#    out1.info / out1.rpt / out1.udiff / out1.json (base == 'out1').
#-----------------------------------------------------------------------
$COVER $HTML2LCOV_TOOL rpt --source-directory src -o out1.xyz \
    --profile --ignore empty,unused 2>&1 | tee html2lcov1.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov round-trip run failed"
fi
# the '.xyz' extension must have been stripped:  no artifact keeps it
if ls out1.xyz* >/dev/null 2>&1 ; then
    fail "extension not stripped from -o argument (found out1.xyz* artifacts)"
fi
for f in out1.udiff out1.info out1.rpt out1.json ; do
    if [ ! -f $f ] ; then
        fail "expected artifact '$f' not produced"
    fi
done
# unmodified source: udiff must be empty
if [ -s out1.udiff ] ; then
    fail "udiff for unmodified source should be empty"
fi
# recovered coverage must match the original DA records
diff <(grep -E '^DA:' cov.info | sort) \
     <(grep -E '^DA:' out1.info | sort) > da.diff
if [ 0 != $? ] ; then
    fail "recovered .info DA records do not match the original"
    cat da.diff
fi
# every file should be reported 'unchanged'
if grep -qE 'changed|added|removed' out1.rpt ; then
    # 'unchanged' contains 'changed' as a substring; check the summary counts
    if ! grep -q '0 changed, 0 added, 0 removed' out1.rpt ; then
        fail "unmodified source should report no changes"
        cat out1.rpt
    fi
fi

# 8b. the html2lcov --profile JSON must be consumable by spreadsheet.py (which
#     recognizes tool == 'html2lcov' and emits its source/diff/info sections).
#     Use the profile from a run with real changes (src2 below is built later,
#     but src alone still yields 'source'/'parse'/'append' sections).  Skip
#     gracefully if the xlsxwriter module is unavailable.
if python3 -c 'import xlsxwriter' 2>/dev/null ; then
    eval ${PYCOVER} ${SPREADSHEET_TOOL} -o out8.xlsx out1.json 2>&1 |
        tee spreadsheet8.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail "spreadsheet.py failed on an html2lcov profile"
    fi
    if [ ! -s out8.xlsx ] ; then
        fail "spreadsheet.py produced no output for an html2lcov profile"
    fi
    if grep -qi 'not sure what to do\|unknown tool\|not lcov performance' \
        spreadsheet8.log ; then
        fail "spreadsheet.py did not recognize the html2lcov profile"
        cat spreadsheet8.log
    fi
    # a trimmed profile that omits a whole section group (no 'diff') exercises
    #   the section-skip path;  a single .info exercises the <2-samples (no
    #   stddev) path.
    cat > cur8b.json <<EOF
{ "config": { "tool": "html2lcov" }, "total": 0.5, "aggregate": 0.1,
  "source": { "a.c": 0.01 }, "check_consistency": { "a.c": 0.02 },
  "parse": { "x.info": 0.03 }, "append": { "x.info": 0.04 } }
EOF
    eval ${PYCOVER} ${SPREADSHEET_TOOL} -o out8b.xlsx cur8b.json 2>&1 |
        tee spreadsheet8b.log
    if [ 0 != ${PIPESTATUS[0]} ] || [ ! -s out8b.xlsx ] ; then
        fail "spreadsheet.py failed on a trimmed html2lcov profile"
    fi
    # the sections it did write must have the shape every sub-table has - a
    #   descriptive title saying what one row of the table is, a title row whose
    #   columns link to the glossary, the statistics rows, then the element rows.
    #   Both tables are one row long, so the sheet needs no index of them.  Uses
    #   the lcov scheduling test's generic checkers.
    CHECKERS=../../lcov/scheduling
    python3 $CHECKERS/check_table_layout.py out8b.xlsx cur8b.json source info
    if [ 0 != $? ] ; then
        fail "html2lcov sub-table layout"
    fi
    python3 $CHECKERS/check_table_index.py out8b.xlsx cur8b.json noindex
    if [ 0 != $? ] ; then
        fail "html2lcov sub-table index"
    fi
else
    echo "skipping spreadsheet.py check: xlsxwriter not installed"
fi

# 1c. an empty udiff is NOT fatal:  it is a normal/expected outcome, reported
#     as a non-fatal 'empty' WARNING, and the tool still exits 0.  Here we
#     confirm the exit status and the warning text.  We build a report whose
#     saved .info carries branch data (--branch-coverage on capture) so the
#     unrelated 'no branch coverpoints' empty warning does NOT fire and we can
#     leave 'empty' un-ignored to observe the empty-udiff warning itself.
$COVER $GENINFO_TOOL . --parallel 0 --branch-coverage -o covbr.info \
    --ignore empty,unused 2>&1 > /dev/null
$COVER $GENHTML_TOOL covbr.info -o rpt_br --save --branch-coverage \
    --ignore empty,inconsistent,unused 2>&1 > /dev/null
$COVER $HTML2LCOV_TOOL rpt_br --source-directory src -o out1c --branch-coverage \
    --ignore unused 2>&1 | tee html2lcov1c.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "empty udiff should be non-fatal (a warning), so the run must succeed"
fi
grep -q "WARNING: (empty) No source code differences found" html2lcov1c.log ||
    fail "empty udiff should be reported as a non-fatal 'empty' warning"
# and '--ignore empty' suppresses the message entirely (still exits 0)
$COVER $HTML2LCOV_TOOL rpt_br --source-directory src -o out1d --branch-coverage \
    --ignore empty,unused 2>&1 | tee html2lcov1d.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "empty udiff run with '--ignore empty' should succeed"
fi
if grep -q "No source code differences found" html2lcov1d.log ; then
    fail "'--ignore empty' should suppress the empty-udiff message"
fi

#-----------------------------------------------------------------------
# 2. report built WITHOUT --save => error (no .info recoverable)
#-----------------------------------------------------------------------
$COVER $GENHTML_TOOL cov.info -o rpt_nosave \
    --ignore empty,inconsistent,unused 2>&1 > /dev/null
$COVER $HTML2LCOV_TOOL rpt_nosave --source-directory src -o err2 \
    --ignore empty,unused 2>&1 | tee err2.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    fail "expected error for report without --save"
fi
grep -q "run with '--save'" err2.log ||
    fail "missing expected 'no saved .info' diagnostic"

#-----------------------------------------------------------------------
# 3. source directory with no matching file => error
#-----------------------------------------------------------------------
mkdir -p empty_src
$COVER $HTML2LCOV_TOOL rpt --source-directory empty_src -o err3 \
    --ignore empty,unused 2>&1 | tee err3.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    fail "expected error when no source matches"
fi
grep -q "no file under --source-directory matches" err3.log ||
    fail "missing expected 'no matching source' diagnostic"

#-----------------------------------------------------------------------
# 14. usage-error diagnostics.  These are fatal by default (ERROR_USAGE),
#     but '--ignore usage' downgrades them to warnings so the tool keeps
#     going -- which exercises the continue/skip branches after each check.
#-----------------------------------------------------------------------
# 14a. no report directory named at all
$COVER $HTML2LCOV_TOOL --source-directory src -o err14a \
    --ignore empty,unused,usage 2>&1 | tee err14a.log
grep -q "no HTML report directory specified" err14a.log ||
    fail "missing 'no HTML report directory' diagnostic"

# 14b. a non-directory argument is skipped with a warning; a good report that
#      follows it is still processed (so the run succeeds).
touch notadir.txt
$COVER $HTML2LCOV_TOOL notadir.txt rpt --source-directory src -o out14b \
    --ignore empty,unused,usage 2>&1 | tee html2lcov14b.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov should skip a non-directory arg and process the good one"
fi
grep -q "'notadir.txt' is not a directory" html2lcov14b.log ||
    fail "missing 'not a directory' diagnostic"
if [ ! -f out14b.info ] ; then
    fail "the valid report after a bad arg was not processed"
fi

# 14c. only a report(s) lacking saved .info => the aggregate 'no .info in any
#      report directory' error (distinct from the per-directory message).
$COVER $HTML2LCOV_TOOL rpt_nosave --source-directory src -o err14c \
    --ignore empty,unused,usage 2>&1 | tee err14c.log
grep -q "no saved .info coverage data found in any" err14c.log ||
    fail "missing aggregate 'no .info in any report directory' diagnostic"

# 14d. a 'genhtml --frames' report written by an older genhtml:  its directory
#      table links to frameset pages, which html2lcov no longer reads.  Make one
#      from 'rpt' by pointing the file links at frameset pages
rm -rf rpt_frameset
cp -r rpt rpt_frameset
find rpt_frameset -name 'index*.html' | xargs sed -i -E 's/(<td class="coverFile"><a href="[^"]*)\.gcov\.html"/\1.gcov.frameset.html"/'
grep -r -q 'class="coverFile"><a href="[^"]*\.gcov\.frameset\.html"' rpt_frameset ||
    fail "14d: could not make a frameset report"
$COVER $HTML2LCOV_TOOL rpt_frameset --source-directory src -o err14d \
    --ignore empty,unused 2>&1 | tee err14d.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    fail "14d: expected error for a frameset report"
fi
grep -q "ERROR: (usage) .*frameset page of a 'genhtml --frames' report.*no longer supported - please use a previous release" err14d.log ||
    fail "14d: missing 'frameset no longer supported' diagnostic"
# ..and with '--ignore usage', the file is skipped with a warning
$COVER $HTML2LCOV_TOOL rpt_frameset --source-directory src -o err14d2 \
    --ignore empty,unused,usage,source 2>&1 | tee err14d2.log
grep -q "WARNING: (usage) .*frameset page of a 'genhtml --frames' report" err14d2.log ||
    fail "14d: missing ignored 'frameset no longer supported' diagnostic"

#-----------------------------------------------------------------------
# help + bad option
#-----------------------------------------------------------------------
$COVER $HTML2LCOV_TOOL --help > /dev/null 2>&1 || fail "--help failed"
$COVER $HTML2LCOV_TOOL --unsupported-option > /dev/null 2>&1 &&
    fail "did not reject an unsupported option"

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    # the third argument is 1 because this part runs spreadsheet.py
    #   under $PYCOVER - see section 8 - so there is python coverage
    #   data to report
    generate_coverage 'html2lcov_1' $LOCAL_COVERAGE 1
fi

exit $STATUS
