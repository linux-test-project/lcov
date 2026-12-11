#!/bin/bash
set +x

# ============================================================================
# geninfo's reader of gcov's text (.gcov) output, which only the text-format
#   capture uses (see setup_common.sh):  .gcov files which do not describe what
#   the .gcno does, a gcov which fails, and gcov versions geninfo has to know
#   what to do with.
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf gcov.d
    exit 0
fi

WORKDIR=gcov.d
source ./setup_common.sh

make_dir good_dir
OUT=`pwd`

echo "*** baseline"
capture base good_dir
expect_status base $RC 0
expect_msg base base.info '^LH:4$'

#-----------------------------------------------------------------------
# .gcov files which do not fit the .gcno
#-----------------------------------------------------------------------
echo "*** .gcov with no 'Source:' header"
# so the source is named for the .gcov file - which is in the directory gcov
#   ran in, and not where the source is
mkdir -p noheader_out
grep -v ':Source:' good/a.c.gcov > noheader_out/a.c.gcov
FAKE_GCOV_OUT=$OUT/noheader_out capture noheader good_dir
expect_nonzero noheader $RC
expect_msg noheader noheader.log 'ERROR: \(mismatch\) cannot find an entry for .*a.c.gcov in .gcno file'

echo "*** .gcov for a source the .gcno does not have"
mkdir -p extra_out
cp good/a.c.gcov extra_out/
write_gcov extra_out x.c.gcov x.c
FAKE_GCOV_OUT=$OUT/extra_out capture extra good_dir
expect_nonzero extra $RC
expect_msg extra extra.log 'ERROR: \(mismatch\) cannot find an entry for .*x.c.gcov in .gcno file'
FAKE_GCOV_OUT=$OUT/extra_out capture extra_ign good_dir --ignore mismatch
expect_status extra_ign $RC 0
expect_msg extra_ign extra_ign.info '^LH:4$'
reject_msg extra_ign extra_ign.info 'x\.c$'

echo "*** .gcov with no instrumented lines"
mkdir -p noinstr_out
sed -e 's/^ *1:/        -:/' good/a.c.gcov > noinstr_out/a.c.gcov
FAKE_GCOV_OUT=$OUT/noinstr_out capture noinstr good_dir
expect_nonzero noinstr $RC
expect_msg noinstr noinstr.log 'ERROR: \(empty\) .*a.c.gcov is empty'
FAKE_GCOV_OUT=$OUT/noinstr_out capture noinstr_ign good_dir --ignore empty
expect_msg noinstr_ign noinstr_ign.log 'WARNING: \(empty\) .*a.c.gcov is empty'

echo "*** .gcov which has source after the end of the file"
# gcov writes '/*EOF*/' for the lines it knows of but cannot read:  real
#   source after one of those means the data is not what we think it is
mkdir -p eof_out
cp good/a.c.gcov eof_out/
cat >> eof_out/a.c.gcov <<'EOF'
        -:    9:/*EOF*/
        1:   10:/*EOF*/ but not really
EOF
FAKE_GCOV_OUT=$OUT/eof_out capture eof good_dir
expect_nonzero eof $RC
expect_msg eof eof.log 'ERROR: \(format\) non-EOF for .*a.c:10 at .*a.c.gcov'
# 'range':  line 10 is past the end of the source we have, too
FAKE_GCOV_OUT=$OUT/eof_out capture eof_ign good_dir --ignore format,range
expect_status eof_ign $RC 0
expect_msg eof_ign eof_ign.log 'WARNING: \(format\) non-EOF for .*a.c:10'
expect_msg eof_ign eof_ign.info '^DA:10,1$'

#-----------------------------------------------------------------------
# gcov fails
#-----------------------------------------------------------------------
echo "*** gcov fails:  data from another compiler version"
# what gcov says about the .gcno, in the version numbering of gcc 4
export FAKE_GCOV_RC=1
export FAKE_GCOV_STDERR="a.gcno:version '408*', prefer 'B42*'"
FAKE_GCOV_OUT= capture version good_dir
expect_nonzero version $RC
expect_msg version version.log 'ERROR: \(version\) Incompatible GCC/GCOV version found while processing .*a.gcda'
expect_msg version version.log "Your test was built with '4.8'"
expect_msg version version.log "which is version '14.2'"
# ..and about the .gcda, in that of a current gcc - and a vendor's tag
export FAKE_GCOV_STDERR="a.gcda:version 'B42*', prefer version 'A85R'"
FAKE_GCOV_OUT= capture version2 good_dir
expect_nonzero version2 $RC
expect_msg version2 version2.log "Your test was built with '14.2'"
expect_msg version2 version2.log "which is version '8.5'"

echo "*** gcov fails, and writes nothing"
FAKE_GCOV_OUT= capture gcovfail good_dir --ignore version
expect_nonzero gcovfail $RC
expect_msg gcovfail gcovfail.log 'ERROR: \(empty\) gcov did not create any files for .*a.gcda'
FAKE_GCOV_OUT= capture gcovfail2 good_dir --ignore version,empty
expect_nonzero gcovfail2 $RC
expect_msg gcovfail2 gcovfail2.log 'ERROR: \(utility\) GCOV command failed for .*a.gcda'
FAKE_GCOV_OUT= capture gcovfail3 good_dir --ignore version,empty,utility
expect_msg gcovfail3 gcovfail3.log 'WARNING: \(utility\) GCOV command failed for .*a.gcda'
unset FAKE_GCOV_RC FAKE_GCOV_STDERR

#-----------------------------------------------------------------------
# gcov versions
#-----------------------------------------------------------------------
echo "*** text format, with a gcov which does not write it"
FAKE_GCOV_VERSION='gcov (GCC) 9.2.0' capture gcov9 good_dir
expect_nonzero gcov9 $RC
expect_msg gcov9 gcov9.log "ERROR: \(unsupported\) geninfo does not support text format for gcov/9 or higher \(your version appears to be 'gcov  9.2.0'\)"

echo "*** an LLVM gcov"
FAKE_GCOV_VERSION='LLVM (http://llvm.org/):
  LLVM version 19.1.6' capture llvm good_dir
expect_status llvm $RC 0
expect_msg llvm llvm.log 'Found LLVM gcov version 19.1.6, which emulates gcov version 4.2.0'
expect_msg llvm llvm.info '^LH:4$'

echo "*** an LLVM gcov older than geninfo knows"
FAKE_GCOV_VERSION='LLVM version 3.2' capture llvm_old good_dir
expect_status llvm_old $RC 0
expect_msg llvm_old llvm_old.log "This version of LLVM's gcov is unknown.  Assuming it emulates GCC gcov version 4.2"
expect_msg llvm_old llvm_old.log 'Found LLVM gcov version 3.2.0, which emulates gcov version 4.2.0'

finish gcov
