#!/bin/bash
set +x

# ============================================================================
# part2 of the html2lcov test (see setup_common.sh).
# Covers: scenarios 4, 5, 6, 6b, 9, 7, 10, 10b, 11, 12 and 12b
# ============================================================================

if [[ "x" == ${LCOV_HOME}x ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part2.d
    exit 0
fi

WORKDIR=part2.d
source ./setup_common.sh

#-----------------------------------------------------------------------
# 4/5/6/9. changed + added + removed:  edit a.c, add c.c, drop b.c
#-----------------------------------------------------------------------
# (src2 and 'more' are written by setup_common.sh)
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 -o out2 \
    --ignore empty,unused 2>&1 | tee html2lcov2.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov changed/added/removed run failed"
fi
grep -qE '^a\.c +changed' out2.rpt || fail "a.c not classified 'changed'"
grep -qE '^big\.c +changed' out2.rpt || fail "big.c not classified 'changed'"
grep -qE '^c\.c +added' out2.rpt || fail "c.c not classified 'added'"
grep -qE 'b\.c +removed' out2.rpt || fail "b.c not classified 'removed'"
# the non-source README.txt must NOT be picked up as an 'added' source file
grep -q 'README' out2.rpt && fail "non-source README.txt wrongly classified"
# big.c drives the interior-change diff path:  its hunk must contain an
#   interior context line (a leading-space line sitting between two changes),
#   which confirms 'diff -b -u' emitted a single hunk with interior context.
# interior context = a change, then a leading-space line, then another change
if ! awk '
    /^--- .*big\.c/ { inbig = 1 }
    inbig && /^\+\+\+/ { active = 1; next }
    active && /^--- /  { active = 0; inbig = 0 }
    active && /^[-+]/  { if (ctx_after_chg) interior = 1; seenchg = 1 }
    active && /^ /     { if (seenchg) ctx_after_chg = 1 }
    END { exit !interior }
' out2.udiff ; then
    fail "big.c udiff has no interior context line (diff -b -u hunk not exercised)"
    cat out2.udiff
fi
# udiff must be a well-formed unified diff:  a changed hunk and a /dev/null add
grep -q '^@@ ' out2.udiff || fail "udiff has no hunk header"
grep -q '^--- /dev/null' out2.udiff || fail "added file not shown against /dev/null"
# deletions must precede additions inside the changed hunk
if ! awk '/^-int fa/{d=NR} /^\+int fa/{a=NR} END{exit !(d && a && d < a)}' out2.udiff
then
    fail "udiff does not order deletions before additions"
fi

# 6b. --diff-file redirects the udiff away from the default <base>.udiff to the
#     named file;  the derived <base>.rpt (human report) and <base>.info are
#     still produced, and the default <base>.udiff is NOT written.  (src2 has
#     real changes, so there is a non-empty udiff to redirect.)
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 -o out6b \
    --diff-file out6b_alt.udiff --ignore empty,unused 2>&1 | tee html2lcov6b.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov --diff-file run failed"
fi
# the udiff went to the --diff-file target, not the default <base>.udiff
grep -q '^@@ ' out6b_alt.udiff ||
    fail "--diff-file did not receive the universal diff"
if [ -f out6b.udiff ] ; then
    fail "--diff-file should suppress the default <base>.udiff output"
fi
# the derived <base>.rpt still holds the human-readable report
grep -q 'html2lcov difference report' out6b.rpt ||
    fail "<base>.rpt should hold the human report when --diff-file is used"
if grep -q '^@@ ' out6b.rpt ; then
    fail "<base>.rpt should not contain the udiff"
fi

# 9. the udiff round-trips through 'genhtml --diff' without error.  html2lcov
#    emits both diff headers ('---' and '+++') as the SAME path -- the report's
#    original source path, which is exactly the 'SF:' record in the recovered
#    .info -- so genhtml associates the diff with the coverage data with no
#    path mismatch and no basename-collision guessing.  (Scenario 23 exercises
#    the same round-trip for a DELETED line, where a mismatched header pair
#    would make genhtml die "missing baseline line".)
$COVER $GENHTML_TOOL out2.info -o diffrpt --diff-file out2.udiff \
    --ignore empty,inconsistent,unused 2>&1 | tee gendiff.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "genhtml could not consume the html2lcov udiff"
fi
# the headers matched the .info SF records, so no path/mismatch warning fired
if grep -qiE 'mismatch|ERROR: .*path' gendiff.log ; then
    fail "genhtml reported a path mismatch consuming the html2lcov udiff"
    cat gendiff.log
fi

# 9. udiff goes to stdout when -o is omitted; base name is 'html2lcov'
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 \
    --ignore empty,unused > stdout.udiff 2> stdout.err
grep -q '^@@ ' stdout.udiff || fail "udiff not written to stdout when -o omitted"
if [ ! -f html2lcov.info ] ; then
    fail "default base name 'html2lcov' not used for .info"
fi

#-----------------------------------------------------------------------
# 7. whitespace-only / tab change => 'unchanged'
#-----------------------------------------------------------------------
# (src2 and 'more' are written by setup_common.sh)
$COVER $HTML2LCOV_TOOL rpt --source-directory more -o out7 \
    --ignore empty,unused 2>&1 | tee html2lcov7.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov whitespace run failed"
fi
if [ -s out7.udiff ] ; then
    fail "whitespace-only change should produce an empty udiff"
    cat out7.udiff
fi
grep -q '0 changed' out7.rpt ||
    fail "whitespace-only change should report 0 changed"

#-----------------------------------------------------------------------
# 10. multiple --source-directory + --exclude
#-----------------------------------------------------------------------
# split the current sources across two roots; a.c under src2, b.c under more
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 --source-directory more \
    -o out10 --exclude '*/sub/b.c' --profile --ignore empty,unused 2>&1 |
    tee html2lcov10.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov multi-source run failed"
fi
# b.c was excluded -> must not appear in the report
if grep -qE '(^|/)b\.c' out10.rpt ; then
    fail "--exclude did not drop b.c"
    cat out10.rpt
fi

#-----------------------------------------------------------------------
# 10b. --include/--exclude select the pages before any is scraped
#-----------------------------------------------------------------------
# the excluded b.c page was never scraped:  it has no 'source' (scrape) time,
#   and is not counted in the work that was divided up ('nFiles')
python3 - out10.json <<'PYEOF' || fail "--exclude: excluded page was scraped"
import json, sys
d = json.load(open(sys.argv[1]))
src = d.get('source', {})
assert not any(k.endswith('/b.c') for k in src), sorted(src)
assert any(k.endswith('/a.c') for k in src), sorted(src)
assert d['nFiles'] == 2, d['nFiles']
PYEOF
# an --include which selects none of the report's files:  no page is
#   scraped, so the error is that nothing matched - not that the report has
#   no source
$COVER $HTML2LCOV_TOOL rpt --source-directory src -o out10b \
    --include '*/no_such_file.c' --ignore empty,unused,source 2>&1 |
    tee html2lcov10b.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov --include (nothing selected) run failed"
fi
if grep -q 'no source recovered' html2lcov10b.log ; then
    fail "--include selecting nothing reported 'no source recovered'"
fi
grep -q 'no file under --source-directory matches' html2lcov10b.log ||
    fail "--include selecting nothing:  missing 'no file ... matches' error"

#-----------------------------------------------------------------------
# 11. shared writer/reader contract with a baseline (current_/baseline_)
#-----------------------------------------------------------------------
# build a baseline .info (fewer hits) and a report that saves both
cp cov.info baseline.info
$COVER $GENHTML_TOOL cov.info --baseline-file baseline.info -o rpt_base \
    --save --ignore empty,inconsistent,unused 2>&1 > /dev/null
# with a baseline, genhtml --save prefixes the current file 'current_'
if ! ls rpt_base/current_*.info >/dev/null 2>&1 ; then
    fail "genhtml --save did not write current_ prefixed .info with a baseline"
fi
$COVER $HTML2LCOV_TOOL rpt_base --source-directory src -o out11 \
    --ignore empty,unused 2>&1 | tee html2lcov11.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov could not read a baselined saved report"
fi
# it must find the current_ file and NOT mistake baseline_ for current
diff <(grep -E '^DA:' cov.info | sort) \
     <(grep -E '^DA:' out11.info | sort) > da11.diff
if [ 0 != $? ] ; then
    fail "recovered .info from baselined report does not match current data"
    cat da11.diff
fi

#-----------------------------------------------------------------------
# 12. report saved WITHOUT source pages (genhtml --no-sourceview):  the .info
#     is present but no .gcov.html source can be scraped.  This is a real
#     user-site situation and must be reported as an ERROR_SOURCE.
#-----------------------------------------------------------------------
$COVER $GENHTML_TOOL cov.info -o rpt_nosrc --save --no-sourceview \
    --ignore empty,inconsistent,unused 2>&1 > /dev/null
if [ -n "$(find rpt_nosrc -name '*.gcov.html' 2>/dev/null)" ] ; then
    fail "--no-sourceview unexpectedly wrote source pages"
fi
# fatal by default: 'no source recovered from HTML report'
$COVER $HTML2LCOV_TOOL rpt_nosrc --source-directory src -o err12 \
    --ignore empty,unused 2>&1 | tee err12.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    fail "expected error when the report has no scrapable source"
fi
grep -q "no source recovered from HTML report" err12.log ||
    fail "missing expected 'no source recovered' diagnostic"

# (scenario 3, in part1, made this directory in the single script)
mkdir -p empty_src
# 12b. with '--ignore source' the run continues; because no report source AND
#      no matching source were found, the .txt report shows the empty-set path.
$COVER $HTML2LCOV_TOOL rpt_nosrc --source-directory empty_src -o out12b \
    --ignore empty,unused,source 2>&1 | tee html2lcov12b.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov should continue past 'no source' when it is ignored"
fi
grep -q 'no source files recovered' out12b.rpt ||
    fail "empty difference report should say '(no source files recovered)'"

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'html2lcov_2' $LOCAL_COVERAGE 0
fi

exit $STATUS
