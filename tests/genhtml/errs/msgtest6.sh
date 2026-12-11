#!/bin/bash
set +x

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part6.d
    exit 0
fi

# ===========================================================================
# Part 6 of the 'errs' messages test:  option and input error paths of
#   genhtml which need nothing but small synthetic inputs - so this part does
#   not use setup_common.sh (no compiler, no revision control).
#     1.  --keep-going implies --synthesize-missing
#     2.  an unparsable --baseline-date falls back to the file date
#     3.  --serialize to a path which cannot be written
#     4.  no common filename prefix (a file in the root directory)
#     5.  a --prefix which is reduced to nothing is skipped
#     6.  one glob pattern which matches several .info files names the report
#     7.  --description-file:  a test name with invalid characters, and a
#         description before any test name
#     8.  a negative --num-spaces (tab size)
#     9.  --no-sourceview with owner and date tables (secondary rows which
#         name a file but have no source page to link to);  an owner's file
#         whose coverpoints are all hit is elided without '--show-owners all'
#     10. a hit count too wide for the count column
#     11. --show-zero-columns
#     12. --hierarchical with a --prefix which is itself a directory entry
#     13. an annotation date in the future (--ignore inconsistent)
#     14. a source file which does not exist, no annotate script,
#         no --synthesize-missing:  --ignore source
#     15. an annotate module which dies:  --ignore callback
#     16. a --prefix which is equal to a source file name
# ===========================================================================

WORKDIR=part6.d
SRCDIR=`pwd`
rm -rf $WORKDIR
mkdir -p $WORKDIR
cd $WORKDIR

STATUS=0
fail()
{
    echo "ERROR: $1"
    STATUS=1
    if [ 0 == $KEEP_GOING ] ; then
        exit 1
    fi
}
expect_msg()
{
    # $1 = scenario, $2 = log, $3 = regexp
    grep -qE -- "$3" $2 || fail "$1: did not find '$3' in $2"
}

ROOT_DIR=`pwd`
mkdir -p src/sub
for f in src/a.c src/b.c src/sub/c.c ; do
    ( for i in 1 2 3 4 5 6 ; do echo "int line$i;" ; done ) > $f
done
# a.c has a miss and a count too wide for its column;  b.c is all hit
cat > a.info <<EOF
TN:
SF:$ROOT_DIR/src/a.c
DA:1,1
DA:2,99999999999999
DA:3,0
LF:3
LH:2
end_of_record
TN:
SF:$ROOT_DIR/src/b.c
DA:1,1
DA:2,1
LF:2
LH:2
end_of_record
TN:
SF:$ROOT_DIR/src/sub/c.c
DA:1,1
DA:2,0
LF:2
LH:1
end_of_record
EOF
cp a.info g1.info
cp a.info g2.info

# annotations:  a.c and c.c belong to 'alice' - except the missed line 3 of
#   a.c, which belongs to 'bob' - and b.c (all hit) belongs to 'bob';  so bob
#   has a miss in a.c and none in b.c.  c.c was committed in the future
cat > annotate.sh <<'EOF'
#!/bin/bash
case $1 in
    *b.c) who=bob ; when=2020-01-01T00:00:00-00:00 ;;
    *c.c) who=alice ; when=2999-01-01T00:00:00-00:00 ;;
    *) who=alice ; when=2020-01-01T00:00:00-00:00 ;;
esac
n=0
while IFS= read -r line ; do
    n=$((n + 1))
    owner=$who
    case $1 in
        *a.c) [ 3 == $n ] && owner=bob ;;
    esac
    echo "abc123|$owner|$when|$line"
done < $1
exit 0
EOF
chmod +x annotate.sh

G="$COVER $GENHTML_TOOL --ignore empty,usage"

echo "*** 1: --keep-going"
cat > missing.info <<EOF
SF:$ROOT_DIR/no_such_dir/no_such_file.c
DA:1,1
LF:1
LH:1
end_of_record
EOF
# the error is still counted, so the exit status is non-zero - but the report
#   is written
$G missing.info --keep-going -o kg > kg.log 2>&1
[ -f kg/index.html ] || fail "1: --keep-going wrote no report"

echo "*** 2: unparsable --baseline-date"
$G a.info --baseline-file a.info --baseline-date 'not a date at all' \
    -o bdate > bdate.log 2>&1 ||
    fail "2: unparsable --baseline-date run failed"
expect_msg 2 bdate.log "failed to parse date 'not a date at all'"

echo "*** 3: --serialize to an unwritable path"
$G a.info --serialize $ROOT_DIR/no_such_dir/x/data.dat -o serial > serial.log 2>&1
[ 0 != $? ] || fail "3: a failed --serialize should be an error"
expect_msg 3 serial.log 'unable to serialize coverage data'

echo "*** 4: no common filename prefix"
# Only a file directly in '/' leaves no prefix:  '/' itself is a prefix of
#   anything deeper.  The exit status is not checked - the report layout does
#   not handle a file without a parent directory (it stops with 'file error
#   for lcov_no_such_root_file.c') - only that the prefix search gave up.
cat > root.info <<EOF
SF:/lcov_no_such_root_file.c
DA:1,1
LF:1
LH:1
end_of_record
EOF
$G root.info --synthesize-missing -o noprefix > noprefix.log 2>&1
expect_msg 4 noprefix.log 'No common filename prefix found'

echo "*** 5: a --prefix which reduces to nothing"
$G a.info --prefix / -o rootprefix > rootprefix.log 2>&1 ||
    fail "5: --prefix / failed"
expect_msg 5 rootprefix.log 'skipping prefix /'

echo "*** 6: one pattern matching several .info files"
$G "$ROOT_DIR/g*.info" -o glob > glob.log 2>&1 ||
    fail "6: glob pattern run failed"
grep -q 'g\*.info' glob/index.html ||
    fail "6: report title is not the (relative) pattern"

echo "*** 7: --description-file errors"
cat > desc1.txt <<'EOF'
TN: bad name!
TD: a test name with invalid characters
EOF
cat > desc2.txt <<'EOF'
TD: a description before any test name
TN: good
TD: text
EOF
$G a.info --description-file desc1.txt -o desc1 > desc1.log 2>&1
[ 0 != $? ] || fail "7: invalid test name should be an error"
expect_msg 7 desc1.log 'invalid characters removed from testname'
$G a.info --description-file desc2.txt --ignore format -o desc2 \
    > desc2.log 2>&1 || fail "7: --ignore format run failed"
expect_msg 7 desc2.log 'Found test description without prior test name'

echo "*** 8: negative --num-spaces"
$G a.info --num-spaces -4 -o tabs > tabs.log 2>&1 ||
    fail "8: negative --num-spaces failed"
grep -q 'tab-size: *4' tabs/gcov.css || fail "8: tab size not in gcov.css"

echo "*** 9: --no-sourceview owner/date tables"
$G a.info --annotate-script ./annotate.sh --show-owners --show-noncode \
    --no-sourceview --baseline-file a.info --ignore inconsistent \
    -o owners > owners.log 2>&1 || fail "9: --no-sourceview owners failed"
# flat, unprefixed:  the top-level owner table lists files by their full name
$G a.info --annotate-script ./annotate.sh --show-owners --no-sourceview \
    --flat --no-prefix --ignore inconsistent -o ownersflat \
    > ownersflat.log 2>&1 || fail "9: --no-sourceview --flat owners failed"
grep -q '&lowast;' ownersflat/index-owner.html ||
    fail "9: elided owner file row not marked"

echo "*** 10: count wider than its column"
$G a.info -o wide > wide.log 2>&1 || fail "10: huge count run failed"
grep -qF '10^' wide/src/a.c.gcov.html ||
    fail "10: wide count not abbreviated"

echo "*** 11: --show-zero-columns"
$G a.info --baseline-file a.info --show-zero-columns -o zero > zero.log 2>&1 ||
    fail "11: --show-zero-columns failed"

echo "*** 12: --hierarchical with a --prefix which is an entry"
$G a.info --hierarchical --prefix $ROOT_DIR/src -o hier > hier.log 2>&1 ||
    fail "12: --hierarchical --prefix failed"

echo "*** 13: annotation date in the future"
$G a.info --annotate-script ./annotate.sh --ignore inconsistent \
    -o future > future.log 2>&1 || fail "13: future annotate date failed"
expect_msg 13 future.log 'is older than annotate time'

echo "*** 14: missing source, --ignore source"
$G missing.info --ignore source --no-sourceview -o nosrc > nosrc.log 2>&1 ||
    fail "14: --ignore source run failed"
expect_msg 14 nosrc.log 'does not exist: .*--synthesize-missing option'

echo "*** 15: annotate module dies"
$G a.info --annotate-script $SRCDIR/genError.pm --ignore callback,annotate \
    -o anndie > anndie.log 2>&1 || fail "15: --ignore callback run failed"
expect_msg 15 anndie.log 'annotate\(.*\) failed.*die in annotate'

echo "*** 16: a --prefix equal to a source file name"
# the file name reduces to 'root' - which has no parent directory, so the
#   report layout stops as in scenario 4
$G a.info --prefix $ROOT_DIR/src/b.c -o fileprefix > fileprefix.log 2>&1
[ 0 != $? ] || fail "16: --prefix equal to a file name should fail"
expect_msg 16 fileprefix.log 'file error for root'

if [ "x$COVER" != "x" ] ; then
    generate_coverage 'message_6' $LOCAL_COVERAGE
fi

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi
exit $STATUS
