#!/bin/bash
set +x

# ============================================================================
# part3 of the html2lcov test (see setup_common.sh).
# Covers: scenarios 13, 15, 16, 17, 18, 19, 20, 21, 22, 27 and 30
# ============================================================================

if [[ "x" == ${LCOV_HOME}x ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part3.d
    exit 0
fi

WORKDIR=part3.d
source ./setup_common.sh

#-----------------------------------------------------------------------
# 13. index.html coverFile row missing its 'title=' attribute:  html2lcov
#     must fall back to deriving the source path from the .gcov.html page
#     name relative to the report root.  Hand-hack a good report to remove
#     the title attribute (older/edited reports can lack it).
#-----------------------------------------------------------------------
rm -rf rpt_notitle
cp -r rpt rpt_notitle
find rpt_notitle -name 'index.html' -exec perl -i -pe \
    's/(<td class="coverFile"><a href="[^"]+")\s+title="Click to go to file [^"]*"/$1/g' \
    {} +
if grep -rq 'coverFile"><a href="[^"]*" *title=' rpt_notitle/*/index.html ; then
    fail "test setup: failed to strip title= from coverFile rows"
fi
# the fallback derives paths relative to the report root (src/a.c, ...), so the
#   recovered root is 'src'; match against --source-directory src
$COVER $HTML2LCOV_TOOL rpt_notitle --source-directory src -o out13 \
    --ignore empty,unused 2>&1 | tee html2lcov13.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov failed on a report whose rows lack a title attribute"
fi
# the path-fallback still recovers all files:  everything is 'unchanged'
grep -qE '^a\.c +unchanged'     out13.rpt || fail "title-fallback lost a.c"
grep -qE '^sub/b\.c +unchanged' out13.rpt || fail "title-fallback lost sub/b.c"

#-----------------------------------------------------------------------
# 15. the underlying 'diff' invocation fails (exit status > 1).  This is a
#     real user-site possibility (a broken/unavailable 'diff', a resource
#     limit, ...).  Shadow 'diff' with a stub that always exits 2 and confirm
#     html2lcov reports the failure and dies.  src2 has real changes, so the
#     'diff -b -u' path is actually reached for at least one file.
#-----------------------------------------------------------------------
mkdir -p fakebin
cat > fakebin/diff <<'EOF'
#!/bin/sh
exit 2
EOF
chmod +x fakebin/diff
PATH="`pwd`/fakebin:$PATH" $COVER $HTML2LCOV_TOOL rpt --source-directory src2 \
    -o err15 --ignore empty,unused 2>&1 | tee err15.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    fail "html2lcov should fail when 'diff' exits with an error status"
fi
grep -q "'diff' failed (status 2)" err15.log ||
    fail "missing expected \"'diff' failed\" diagnostic"

#-----------------------------------------------------------------------
# 16. --current-file whitelist:  only files named in a current .info 'SF:'
#     record may appear in the udiff.  A whitelisted file is diffed;  a report
#     file NOT whitelisted is 'removed';  a whitelisted file not in the report
#     is 'added';  a source-directory file that is NOT whitelisted (even a
#     real source file) is ignored.  Also exercises the multi-value + comma-
#     separated (split_char) option handling, and matching by BOTH the report's
#     recovered absolute path (first candidate) and its report-relative path
#     (second candidate).
#-----------------------------------------------------------------------
# a whitelisted-but-ignored real source file:  present on disk, NOT in the
#   current set, so it must NOT be picked up as 'added' (proves the whitelist
#   restricts added-file discovery, unlike default mode).
cat > src2/extra.c <<'EOF'
int fx(void){ return 7; }
EOF
# split the whitelist across two files, comma-joined into ONE --current-file
#   value, so both the '@'-repeat and the split_char expansion are exercised.
#   'a.c' is given by its absolute recovered path (matches the first match
#   candidate);  'big.c' and 'c.c' by relative path (matches the second).
ACPATH=`grep -E '^SF:.*/a\.c$' cov.info | head -1 | sed 's/^SF://'`
if [ -z "$ACPATH" ] ; then
    fail "could not determine recovered absolute path of a.c"
fi
cat > cur16a.info <<EOF
TN:whitelist
SF:$ACPATH
DA:1,1
LF:1
LH:1
end_of_record
SF:big.c
DA:1,1
LF:1
LH:1
end_of_record
EOF
cat > cur16b.info <<'EOF'
SF:c.c
DA:1,1
LF:1
LH:1
end_of_record
EOF
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 -o out16 \
    --current-file cur16a.info,cur16b.info \
    --ignore empty,unused 2>&1 | tee html2lcov16.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov --current-file run failed"
fi
grep -qE '^a\.c +changed'      out16.rpt || fail "16: a.c not 'changed'"
grep -qE '^big\.c +changed'    out16.rpt || fail "16: big.c not 'changed'"
grep -qE '^c\.c +added'        out16.rpt || fail "16: c.c not 'added'"
grep -qE 'b\.c +removed'       out16.rpt || fail "16: sub/b.c not 'removed'"
# extra.c is a real source file on disk but NOT whitelisted -> must be ignored
if grep -q 'extra\.c' out16.rpt ; then
    fail "16: non-whitelisted source extra.c wrongly included"
    cat out16.rpt
fi

#-----------------------------------------------------------------------
# 17. --current-file names a file that is not on disk.  For a file that IS in
#     the report (expected 'changed') this is a contradiction -> ERROR_SOURCE,
#     and when ignored the file is dropped from the udiff AND removed from the
#     aggregated .info.  For a file that is NOT in the report (expected 'added')
#     the same ERROR_SOURCE fires (removal from .info is a no-op).
#-----------------------------------------------------------------------
mkdir -p src_partial
# only a.c is present on disk (use the modified copy so the diff is non-empty)
cp src2/a.c src_partial/a.c
cat > cur17.info <<'EOF'
SF:a.c
DA:1,1
LF:1
LH:1
end_of_record
SF:big.c
DA:1,1
LF:1
LH:1
end_of_record
SF:ghost.c
DA:1,1
LF:1
LH:1
end_of_record
EOF
$COVER $HTML2LCOV_TOOL rpt --source-directory src_partial -o out17 \
    --current-file cur17.info --ignore empty,unused,source 2>&1 |
    tee html2lcov17.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov --current-file missing-source run failed"
fi
grep -q "'current' file '.*big\.c' not found" html2lcov17.log ||
    fail "17: missing 'current file not found' diagnostic for big.c"
grep -q "'current' file 'ghost\.c' not found" html2lcov17.log ||
    fail "17: missing 'current file not found' diagnostic for ghost.c"
# big.c must have been removed from the aggregated .info
if grep -qE '^SF:.*big\.c$' out17.info ; then
    fail "17: big.c not removed from aggregated .info after ERROR_SOURCE"
fi
# a.c (present + changed) is still there
grep -qE '^a\.c +changed' out17.rpt || fail "17: a.c should still be 'changed'"

#-----------------------------------------------------------------------
# 18. path-mismatch warning (D7):  a report file absent from the current set
#     whose basename matches a current file absent from the report is likely a
#     path mismatch -> ignorable 'mismatch' warning (behavior unchanged: still
#     a separate remove + add).
#-----------------------------------------------------------------------
mkdir -p src_mm/other src_mm/deep/nested
cp src/a.c src_mm/a.c
cp src/sub/b.c src_mm/other/b.c
cp src/sub/b.c src_mm/deep/nested/b.c
cat > cur18.info <<'EOF'
SF:a.c
DA:1,1
LF:1
LH:1
end_of_record
SF:other/b.c
DA:1,1
LF:1
LH:1
end_of_record
SF:deep/nested/b.c
DA:1,1
LF:1
LH:1
end_of_record
EOF
# do NOT ignore 'mismatch':  it is an ignorable_warning (non-fatal), and its
#   text is only emitted when it is not suppressed.
$COVER $HTML2LCOV_TOOL rpt --source-directory src_mm -o out18 \
    --current-file cur18.info --ignore empty,unused 2>&1 |
    tee html2lcov18.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov --current-file mismatch run failed"
fi
grep -q "Possible path mismatch" html2lcov18.log ||
    fail "18: missing expected path-mismatch warning"
grep -qE "WARNING: \(mismatch\)" html2lcov18.log ||
    fail "18: path mismatch should be a non-fatal warning"
# sub/b.c (report) is removed; other/b.c and deep/nested/b.c are added
grep -qE 'b\.c +removed' out18.rpt || fail "18: sub/b.c not 'removed'"
grep -qE 'other/b\.c +added' out18.rpt || fail "18: other/b.c not 'added'"

#-----------------------------------------------------------------------
# 19. --current-file validation:  missing file is fatal; empty file raises an
#     ignorable ERROR_EMPTY; a non-empty file with no 'SF:' record is fatal.
#-----------------------------------------------------------------------
# 19a. missing file -> fatal die
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 -o err19a \
    --current-file no_such.info --ignore empty,unused 2>&1 | tee err19a.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    fail "19a: missing --current-file should be fatal"
fi
grep -q "no_such.info' not found" err19a.log ||
    fail "19a: missing 'current-file not found' diagnostic"

# 19b. empty file -> ignorable ERROR_EMPTY (fatal by default, so ignore it).
#      With an empty whitelist every report file is 'removed'.
: > cur19b.info
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 -o err19b \
    --current-file cur19b.info --ignore unused 2>&1 | tee err19b.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    fail "19b: empty --current-file should raise a (fatal) ERROR_EMPTY"
fi
grep -q "cur19b.info' is empty" err19b.log ||
    fail "19b: missing 'current-file is empty' diagnostic"
# and it is downgraded to a warning under '--ignore empty'.  With an empty
#   whitelist every report file is 'removed', so nothing matches on disk -> the
#   'source' (no matching file) error also fires;  ignore it too.
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 -o out19b \
    --current-file cur19b.info --ignore empty,unused,source 2>&1 | tee out19b.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "19b: '--ignore empty' should downgrade the empty-current-file error"
fi
grep -qE "WARNING: \(empty\) --current-file 'cur19b.info' is empty" out19b.log ||
    fail "19b: empty --current-file should warn under '--ignore empty'"

# 19c. non-empty file with no SF: record -> fatal (not an LCOV file)
printf 'TN:foo\nFNF:0\n' > cur19c.info
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 -o err19c \
    --current-file cur19c.info --ignore empty,unused 2>&1 | tee err19c.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    fail "19c: --current-file with no SF: should be fatal"
fi
grep -q "contains no SF: records" err19c.log ||
    fail "19c: missing 'no SF: records' diagnostic"

#-----------------------------------------------------------------------
# 20. gap-line handling:  a recovered source page whose line-number anchors
#     are non-contiguous (a line is missing from the HTML) must be back-filled
#     with a blank line at the missing position, so the recovered array stays
#     line-number aligned.  Hand-hack a good report to delete the L2 row of
#     a.c, then diff against a source whose line 2 is blank -> 'unchanged'
#     (the gap fill produced a blank line that matches).
#-----------------------------------------------------------------------
rm -rf rpt_gap src_gap
cp -r rpt rpt_gap
find rpt_gap -name 'a.c.gcov.html' -exec perl -i -ne \
    'print unless /<span id="L2"/' {} +
if grep -q '<span id="L2"' rpt_gap/src/a.c.gcov.html ; then
    fail "test setup: failed to delete L2 row from a.c.gcov.html"
fi
# source whose middle line is blank, matching the back-filled gap
mkdir -p src_gap
printf 'int gg(int x);\n\nint main(){ return fa(1) + gg(1); }\n' > src_gap/a.c
$COVER $HTML2LCOV_TOOL rpt_gap --source-directory src_gap -o out20 \
    --ignore empty,unused 2>&1 | tee html2lcov20.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov failed on a report with a gap (missing) source line"
fi
# the gap-filled recovered a.c (blank line 2) equals src_gap/a.c under 'diff -b'
grep -qE '^a\.c +unchanged' out20.rpt ||
    fail "20: gap-filled a.c should be 'unchanged' vs a blank-line-2 source"

#-----------------------------------------------------------------------
# 21. --current-file whitelist + --exclude:  a whitelisted file that is NOT in
#     the report would normally be 'added', but if it matches an --exclude
#     pattern it must be skipped (not added).  a.c stays 'changed' so the run
#     still has a match.
#-----------------------------------------------------------------------
cat > src2/newmod.c <<'EOF'
int fn(void){ return 9; }
EOF
cat > cur21.info <<EOF
TN:whitelist
SF:$ACPATH
DA:1,1
LF:1
LH:1
end_of_record
SF:newmod.c
DA:1,1
LF:1
LH:1
end_of_record
EOF
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 -o out21 \
    --current-file cur21.info --exclude '*newmod.c' \
    --ignore empty,unused 2>&1 | tee html2lcov21.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "html2lcov --current-file + --exclude run failed"
fi
# newmod.c is whitelisted + on disk, but excluded -> must NOT be 'added'
if grep -q 'newmod\.c' out21.rpt ; then
    fail "21: excluded whitelisted file newmod.c should not be 'added'"
    cat out21.rpt
fi
# a.c is still matched and diffed
grep -qE '^a\.c +changed' out21.rpt || fail "21: a.c should still be 'changed'"

#-----------------------------------------------------------------------
# 22. source-text extraction with an embedded ' : ' (regression):  a source
#     line that contains a spaced colon -- here a C ternary 'a ? b : c' -- puts
#     a ' : ' INSIDE the source, to the right of the fixed count-column
#     separator that genhtml emits ("<gutter> : <source>").  The extractor must
#     anchor on the count separator (the rightmost ' : ' common to every row),
#     NOT on the last ' : ' of the row;  otherwise it recovers only the ': c'
#     suffix and reports a spurious 'changed' for identical source.  The ternary
#     also creates branch coverpoints, so the branch column is present -- the
#     exact condition that first exposed the bug.
#-----------------------------------------------------------------------
rm -rf src_tern
mkdir -p src_tern
cat > src_tern/tern.c <<'EOF'
int classify(int x);
int classify(int x){ int r = x > 0 ? x : -x; return r; }
int main(void){ return classify(-5) + classify(7); }
EOF
( cd src_tern && ${CC} --coverage -c tern.c && ${CC} --coverage tern.o -o t.out \
    && ./t.out ) > /dev/null 2>&1
$COVER $GENINFO_TOOL src_tern --parallel 0 --branch-coverage -o tern.info \
    --ignore empty,unused 2>&1 > /dev/null
$COVER $GENHTML_TOOL tern.info -o rpt_tern --save --branch-coverage \
    --ignore empty,inconsistent,unused 2>&1 > /dev/null
if [ ! -f rpt_tern/tern.info ] ; then
    fail "22: genhtml --save did not deposit tern.info"
fi
# sanity: the HTML row for the ternary line really does carry a ' : ' inside the
#   source (i.e. the report reproduces the bug's trigger), else the test is moot
if ! find rpt_tern -name 'tern.c.gcov.html' \
        -exec grep -ql ' ? x : -x' {} + ; then
    fail "22: test setup -- ternary ' : ' not present in the HTML source row"
fi
# diff the report's embedded source against the IDENTICAL on-disk source
$COVER $HTML2LCOV_TOOL rpt_tern --source-directory src_tern -o out22 \
    --branch-coverage --ignore empty,unused 2>&1 | tee html2lcov22.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "22: html2lcov run on a report with an in-source ' : ' failed"
fi
# identical source => empty udiff and 'unchanged'.  With the old (rindex) bug
#   the recovered ternary line was truncated to ': -x; return r; }' and the file
#   showed 'changed' with a spurious hunk.
if [ -s out22.udiff ] ; then
    fail "22: identical source produced a non-empty udiff (source mis-extracted)"
    cat out22.udiff
fi
grep -qE '^tern\.c +unchanged' out22.rpt ||
    fail "22: tern.c with an in-source ternary ' : ' should be 'unchanged'"

#-----------------------------------------------------------------------
# 27. 'diff' is killed by a signal.  Scenario 15 shadows a 'diff' which exits
#     2;  this one shadows a 'diff' which kills itself.  A signalled child
#     leaves the exit-status field of $? zero, so a status which is only shifted
#     down by 8 says the child succeeded - and the empty output it left behind
#     then says every file compares equal.
#-----------------------------------------------------------------------
mkdir -p fakekill
cat > fakekill/diff <<'EOF'
#!/bin/sh
kill -TERM $$
EOF
chmod +x fakekill/diff
PATH="`pwd`/fakekill:$PATH" $COVER $HTML2LCOV_TOOL rpt --source-directory src2 \
    -o err27 --ignore empty,unused 2>&1 | tee err27.log
if [ 0 == ${PIPESTATUS[0]} ] ; then
    fail "27: html2lcov should fail when 'diff' is killed"
fi
grep -q "'diff' died from signal 15" err27.log ||
    fail "27: missing expected \"'diff' died from signal\" diagnostic"
# and it must not be reported as an exit status, least of all a successful one
grep -q "'diff' failed (status" err27.log &&
    fail "27: a signalled 'diff' must not be blamed on its exit status"

#-----------------------------------------------------------------------
# 30. the output base is '-o' with the extension of its FILE NAME removed.  A
#     dot in a directory component is not an extension of anything.
#-----------------------------------------------------------------------
mkdir -p dot.d
$COVER $HTML2LCOV_TOOL rpt --source-directory src2 -o dot.d/report \
    --ignore empty,unused 2>&1 | tee html2lcov30.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "30: html2lcov run with a dotted output directory failed"
fi
for ext in info rpt udiff ; do
    if [ ! -f dot.d/report.$ext ] ; then
        ls dot.d
        fail "30: dot.d/report.$ext was not written"
    fi
done

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'html2lcov_3' $LOCAL_COVERAGE 0
fi

exit $STATUS
