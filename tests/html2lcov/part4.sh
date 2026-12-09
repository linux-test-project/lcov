#!/bin/bash
set +x

# ============================================================================
# part4 of the html2lcov test (see setup_common.sh).
# Covers: scenarios 23, 24, 28 and 29
# ============================================================================

if [[ "x" == ${LCOV_HOME}x ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

# the second filesystem root scenario 29 needs (see there).  Named after the
#   user, since it is not under this test's directory and two users may well
#   run the suite on the same machine
OTHER_ROOT=/tmp/html2lcov_disjoint_`id -u`

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part4.d
    rm -rf $OTHER_ROOT
    exit 0
fi

WORKDIR=part4.d
source ./setup_common.sh

#-----------------------------------------------------------------------
# 23. differential-report workflow:  edit the source IN PLACE
#     (delete a line), recover the baseline via html2lcov, and feed the udiff +
#     recovered .info to 'genhtml --diff-file/--baseline-file'.  genhtml stores
#     each deleted line's TEXT keyed by the udiff '---' name but looks it up by
#     the '+++' name;  a mixed absolute/relative header pair (as html2lcov used
#     to emit) makes that lookup miss and genhtml dies "missing baseline line".
#     Both headers must name the same path -- the same absolute 'SF:' path in
#     the recovered .info -- so genhtml can reconstruct the deleted line.
#-----------------------------------------------------------------------
rm -rf src_del rpt_del diffrpt_del
mkdir -p src_del
# a multi-line file so the deletion leaves surrounding context (real diff hunk)
cat > src_del/del.c <<'EOF'
int f(int x){
    int y = x + 1;
    int z = y * 2;
    return z;
}
int main(void){ return f(3); }
EOF
( cd src_del && ${CC} --coverage -c del.c && ${CC} --coverage del.o -o d.out \
    && ./d.out ) > /dev/null 2>&1
# capture references the absolute source path; save it into the HTML report
$COVER $GENINFO_TOOL src_del --parallel 0 -o del.info \
    --ignore empty,unused 2>&1 > /dev/null
$COVER $GENHTML_TOOL del.info -o rpt_del --save \
    --ignore empty,inconsistent,unused 2>&1 > /dev/null
if [ ! -f rpt_del/del.info ] ; then
    fail "23: genhtml --save did not deposit del.info"
fi
# now DELETE a line in the source, in place (drop 'int z = y * 2;' and use y)
cat > src_del/del.c <<'EOF'
int f(int x){
    int y = x + 1;
    return y;
}
int main(void){ return f(3); }
EOF
# recapture coverage for the modified source -> the 'current' .info (matches the
#   current 5-line source), (coverage.sh workflow)
( cd src_del && rm -f *.gcda *.gcno *.o d.out \
    && ${CC} --coverage -c del.c && ${CC} --coverage del.o -o d.out \
    && ./d.out ) > /dev/null 2>&1
$COVER $GENINFO_TOOL src_del --parallel 0 -o del_cur.info \
    --ignore empty,unused 2>&1 > /dev/null
# recover the baseline .info + the source udiff for the in-place change
$COVER $HTML2LCOV_TOOL rpt_del --source-directory src_del -o out23 \
    --diff-file out23.udiff --ignore empty,unused 2>&1 | tee html2lcov23.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "23: html2lcov run for the deleted-line workflow failed"
fi
# the deletion must produce a real udiff hunk
grep -q '^@@ ' out23.udiff ||
    fail "23: expected a udiff hunk for the deleted line"
# both diff headers must name the SAME path (no absolute/relative mix)
del_old=`grep -m1 '^--- ' out23.udiff | sed 's/^--- //'`
del_new=`grep -m1 '^+++ ' out23.udiff | sed 's/^+++ //'`
if [ "$del_old" != "$del_new" ] ; then
    fail "23: udiff '---' ($del_old) and '+++' ($del_new) headers must match"
fi
# and that path must be the recovered baseline .info 'SF:' path so genhtml can
#   associate the diff with the baseline coverage
if ! grep -q "^SF:$del_new\$" out23.info ; then
    fail "23: udiff header path '$del_new' must equal the recovered SF: record"
fi
# THE regression check:  genhtml should handle the CURRENT coverage +
#  recovered --baseline-file + the udiff without assert
$COVER $GENHTML_TOOL del_cur.info --baseline-file out23.info \
    --diff-file out23.udiff -o diffrpt_del \
    --ignore empty,inconsistent,unused 2>&1 | tee gendiff23.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "23: genhtml could not consume the html2lcov deleted-line udiff"
fi
if grep -q 'missing baseline line' gendiff23.log ; then
    fail "23: genhtml failed to recover the deleted baseline line"
    cat gendiff23.log
fi

#-----------------------------------------------------------------------
# 24. no-common-root fallback:  recover a report whose source files live under
#     two sibling directories with NO shared leading component ('mr1/one.c' and
#     'mr2/two.c').  common_root() returns undef, so html2lcov keys each file by
#     its full recovered path instead of a report-root-relative one.  We strip
#     the 'title=' attribute (as in scenario 13) so the recovered paths are the
#     report-relative page paths ('mr1/one.c', 'mr2/two.c') -- absolute 'SF:'
#     title paths would always share the leading '/' and never hit the fallback.
#     The report is built under a scratch 'mr_build' dir:  the recovered relative
#     paths ('mr1/one.c', ...) must NOT exist in the test cwd, or resolve_path()
#     would match them there and bypass --source-directory.
#-----------------------------------------------------------------------
rm -rf mr_build src_mr
mkdir -p mr_build/mr1 mr_build/mr2
cat > mr_build/mr1/one.c <<'EOF'
int one(int x){ if (x > 0) return 1; return 0; }
int main(){ return one(1); }
EOF
cat > mr_build/mr2/two.c <<'EOF'
int two(int x){ return x + 2; }
EOF
# a synthetic .info naming the two files by sibling relative paths
cat > mr_build/multiroot.info <<'EOF'
SF:mr1/one.c
DA:1,1
DA:2,1
LF:2
LH:2
end_of_record
SF:mr2/two.c
DA:1,1
LF:1
LH:1
end_of_record
EOF
( cd mr_build &&
  $COVER $GENHTML_TOOL multiroot.info -o rpt_mr --save \
      --ignore empty,inconsistent,unused 2>&1 ) > genhtml_mr.log 2>&1
if [ ! -f mr_build/rpt_mr/multiroot.info ] ; then
    fail "24: genhtml --save did not deposit multiroot.info"
fi
# strip title= so recovery falls back to report-relative page paths (no common root)
find mr_build/rpt_mr -name 'index.html' -exec perl -i -pe \
    's/(<td class="coverFile"><a href="[^"]+")\s+title="Click to go to file [^"]*"/$1/g' \
    {} +
# current source:  one.c changed ('return 1' -> 'return 99'), two.c identical
mkdir -p src_mr/mr1 src_mr/mr2
cat > src_mr/mr1/one.c <<'EOF'
int one(int x){ if (x > 0) return 99; return 0; }
int main(){ return one(1); }
EOF
cp mr_build/mr2/two.c src_mr/mr2/two.c
$COVER $HTML2LCOV_TOOL mr_build/rpt_mr --source-directory src_mr -o out24 \
    --ignore empty,unused 2>&1 | tee html2lcov24.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "24: html2lcov no-common-root run failed"
fi
# fallback keys files by their full recovered path (no common root stripped),
#   so classification is still correct:  one.c changed, two.c unchanged
grep -qE '^mr1/one\.c +changed'   out24.rpt || fail "24: mr1/one.c not 'changed'"
grep -qE '^mr2/two\.c +unchanged' out24.rpt || fail "24: mr2/two.c not 'unchanged'"
# the changed-file udiff headers name the recovered (root-less) path, matching
grep -q '^--- mr1/one\.c$' out24.udiff || fail "24: udiff '---' header wrong"
grep -q '^+++ mr1/one\.c$' out24.udiff || fail "24: udiff '+++' header wrong"

#-----------------------------------------------------------------------
# 28. a file which is found under a name other than its report-relative path.
#     '--substitute' rewrites 'mr1/one.c' to 'alt1/one.c' before the current
#     version is looked for, so the file is compared against the report as
#     'src_sub/alt1/one.c' while the report still knows it as 'mr1/one.c'.  The
#     walk which looks for files the report does not mention sees 'alt1/one.c'
#     and has to recognise it as a file which was already compared - by what it
#     is on disk, the only name the two agree on.  Reuses scenario 24's report,
#     whose recovered paths have a leading directory to substitute.
#-----------------------------------------------------------------------
mkdir -p src_sub/alt1 src_sub/alt2
cp src_mr/mr1/one.c src_sub/alt1/one.c
cp src_mr/mr2/two.c src_sub/alt2/two.c
$COVER $HTML2LCOV_TOOL mr_build/rpt_mr --source-directory src_sub \
    --substitute 's#^mr1/#alt1/#' --substitute 's#^mr2/#alt2/#' \
    -o out28 --ignore empty,unused 2>&1 | tee html2lcov28.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "28: html2lcov run with substituted source paths failed"
fi
# one.c differs from the report (scenario 24 changed it), two.c does not, and
#   nothing was added:  both files are accounted for exactly once
grep -qE '^  1 changed, 0 added, 0 removed, 1 unchanged' out28.rpt ||
    fail "28: a file already compared was offered again as 'added'"
grep -qE '^alt[12]/' out28.rpt &&
    fail "28: a substituted path appears as a file of its own"

#-----------------------------------------------------------------------
# 29. a report whose files share only the filesystem root.  Both recovered
#     paths are absolute, in different top-level directories, so the only
#     component they have in common is the empty one 'splitdir' puts in front
#     of an absolute path.  That is not a root to key files by:  taken as one,
#     it is the empty string, which every later path operation reads as 'the
#     current directory' - and nothing in the report matches anything.
#-----------------------------------------------------------------------
if ! mkdir -p $OTHER_ROOT/two_root 2>/dev/null ; then
    echo "29: cannot create $OTHER_ROOT - skipping"
elif [ "`echo $PWD | cut -d/ -f2`" == "`echo $OTHER_ROOT | cut -d/ -f2`" ] ;
then
    # the tests are running under the same top-level directory, so the two
    #   paths would have a genuine common root
    echo "29: $OTHER_ROOT is not a second root here - skipping"
else
    mkdir -p dup_build/one_root
    cat > dup_build/one_root/one.c <<'EOF'
int one(int x){ if (x > 0) return 1; return 0; }
int main(){ return one(1); }
EOF
    cat > $OTHER_ROOT/two_root/two.c <<'EOF'
int two(int x){ return x + 2; }
EOF
    ( echo "SF:`pwd`/dup_build/one_root/one.c"
      echo "DA:1,1"
      echo "DA:2,1"
      echo "LF:2"
      echo "LH:2"
      echo "end_of_record"
      echo "SF:$OTHER_ROOT/two_root/two.c"
      echo "DA:1,1"
      echo "LF:1"
      echo "LH:1"
      echo "end_of_record" ) > dup_build/dup.info
    $COVER $GENHTML_TOOL dup_build/dup.info -o dup_build/rpt_dup --save \
        --ignore empty,inconsistent,unused > genhtml_dup.log 2>&1
    if [ ! -f dup_build/rpt_dup/dup.info ] ; then
        fail "29: genhtml --save did not deposit dup.info"
        cat genhtml_dup.log
    fi
    # the current source is the same tree, with one.c changed in place;  with no
    #   root to key by, each file is keyed by its whole recovered path, which is
    #   absolute and therefore resolves to itself
    perl -i -pe 's/return 1;/return 42;/' dup_build/one_root/one.c
    $COVER $HTML2LCOV_TOOL dup_build/rpt_dup -o out29 --ignore empty,unused \
        2>&1 | tee html2lcov29.log
    if [ 0 != ${PIPESTATUS[0]} ] ; then
        fail "29: html2lcov run over two filesystem roots failed"
    fi
    grep -qE '^  1 changed, 0 added, 0 removed, 1 unchanged' out29.rpt ||
        fail "29: unexpected classification counts over two roots"
    # the report's first column is the key the file was classified under - here
    #   its whole path, which is longer than the column and so runs into the
    #   next one;  match on the fields, not on the layout
    st=`awk -v p="$PWD/dup_build/one_root/one.c" '$1 == p {print $2}' out29.rpt`
    if [ "changed" != "$st" ] ; then
        cat out29.rpt
        fail "29: one.c is '$st', not keyed by its full path and 'changed'"
    fi
    st=`awk -v p="$OTHER_ROOT/two_root/two.c" '$1 == p {print $2}' out29.rpt`
    if [ "unchanged" != "$st" ] ; then
        cat out29.rpt
        fail "29: two.c is '$st', not keyed by its full path and 'unchanged'"
    fi
fi
rm -rf $OTHER_ROOT

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'html2lcov_4' $LOCAL_COVERAGE 0
fi

exit $STATUS
