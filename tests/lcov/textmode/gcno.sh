#!/bin/bash
set +x

# ============================================================================
# geninfo's own .gcno reader, which only the text-format capture uses:  see
#   setup_common.sh.  Good files of several versions and both byte orders,
#   malformed ones, and the problems with the .gcno file that geninfo finds
#   before it runs gcov.
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf gcno.d
    exit 0
fi

WORKDIR=gcno.d
source ./setup_common.sh

#-----------------------------------------------------------------------
# a good file of the gcc 10 and later version numbering, which has a function
#   the compiler made (a static initializer, say) - which is not reported -
#   and a gcov which reports a function the .gcno does not have
#-----------------------------------------------------------------------
echo "*** good .gcno, gcc 11 version, with an artificial function"
make_dir good_dir
cat >> good_dir/a.spec <<'EOF'
fn _GLOBAL__sub_I_a a.c 7 artificial
lines a.c 7
EOF
$MKGCNO good_dir/a.gcno good_dir/a.spec || exit 1
capture good good_dir -v
expect_status good $RC 0
expect_msg good good.log "unknown function 'g' not in GCNO file"
expect_msg good good.info '^FNA:[0-9]+,1,main$'
reject_msg good good.info '_GLOBAL__sub_I_a'
expect_msg good good.info '^LH:4$'

echo "*** good .gcno, big endian"
make_dir be_dir --big-endian
# ..with a base directory for the relative source names
capture be be_dir -b `pwd`/be_dir
expect_status be $RC 0
expect_msg be be.info '^LH:4$'

echo "*** good .gcno, older than gcc 8"
make_dir old_dir --version '408*'
capture old old_dir
expect_status old $RC 0
expect_msg old old.info '^LH:4$'

echo "*** .gcno with a record which has content its reader does not know"
make_dir pad_dir
echo 'pad 3' >> pad_dir/a.spec
$MKGCNO pad_dir/a.gcno pad_dir/a.spec || exit 1
capture pad pad_dir
expect_status pad $RC 0
expect_msg pad pad.info '^LH:4$'

#-----------------------------------------------------------------------
# malformed files
#-----------------------------------------------------------------------
echo "*** .gcno which ends in the middle of a record header"
# 16 bytes of file header, then half of a record tag
make_dir short_dir --keep 18
capture short short_dir
expect_nonzero short $RC
expect_msg short short.log 'ERROR: \(graph\) .*a.gcno: reached unexpected end of file'
capture short_ign short_dir --ignore graph,mismatch,empty
expect_msg short_ign short_ign.log 'WARNING: \(graph\) .*reached unexpected end of file - skipping'
expect_msg short_ign short_ign.log 'WARNING: \(mismatch\) cannot find an entry for .*a.c.gcov'

echo "*** .gcno with the wrong magic"
make_dir magic_dir --bad-magic
capture magic magic_dir
expect_nonzero magic $RC
expect_msg magic magic.log 'ERROR: \(graph\) .*found unrecognized gcno file magic'

echo "*** .gcno with garbage at the end"
make_dir garbage_dir --garbage 16
capture garbage garbage_dir
expect_nonzero garbage $RC
expect_msg garbage garbage.log 'ERROR: \(format\) .*a.gcno: Overlong record at end of file'
capture garbage_ign garbage_dir --ignore format
expect_status garbage_ign $RC 0
expect_msg garbage_ign garbage_ign.info '^LH:4$'

echo "*** .gcno with a record longer than it says"
make_dir overrun_dir
echo 'overrun' >> overrun_dir/a.spec
$MKGCNO overrun_dir/a.gcno overrun_dir/a.spec || exit 1
capture overrun overrun_dir
expect_nonzero overrun $RC
expect_msg overrun overrun.log 'ERROR: \(graph\) .*found unrecognized record format'

#-----------------------------------------------------------------------
# what geninfo checks before it runs gcov
#-----------------------------------------------------------------------
echo "*** .gcno which is a link to one elsewhere"
make_dir store
mkdir -p link_dir
mv store/a.gcda link_dir/
write_source link_dir/a.c
# a relative link, through a second link:  each is resolved from where it is
ln -s ../store/a.gcno link_dir/b.gcno
ln -s b.gcno link_dir/a.gcno
capture link link_dir
expect_status link $RC 0
expect_msg link link.info '^LH:4$'

echo "*** empty .gcno"
make_dir empty_dir
: > empty_dir/a.gcno
capture empty empty_dir
expect_nonzero empty $RC
expect_msg empty empty.log 'ERROR: \(empty\) empty .*empty_dir/a.gcno'
# ..and a directory which has data, so that the capture has something to write
capture empty_ign "empty_dir good_dir" --ignore empty
expect_status empty_ign $RC 0
expect_msg empty_ign empty_ign.info '^LH:4$'
expect_msg empty_ign empty_ign.log 'WARNING: \(empty\) empty .*empty_dir/a.gcno'

#-----------------------------------------------------------------------
# two sources of the same name in different directories:  gcov names its
#   output for the one it describes, and the other must not match it
#-----------------------------------------------------------------------
echo "*** sources with the same name in different directories"
make_dir same_dir
write_source same_dir/d1/u.h
write_source same_dir/d2/u.h
cat >> same_dir/a.spec <<'EOF'
fn f d1/u.h 1
lines d1/u.h 1 3
fn main d2/u.h 5
lines d2/u.h 5 7
EOF
$MKGCNO same_dir/a.gcno same_dir/a.spec || exit 1
write_gcov same_out a.c.gcov a.c
write_gcov same_out u.h.gcov d2/u.h
FAKE_GCOV_OUT=`pwd`/same_out capture same same_dir
expect_status same $RC 0
expect_msg same same.info '^SF:.*same_dir/d2/u.h$'
reject_msg same same.info '^SF:.*same_dir/d1/u.h$'

# ..and a .gcov whose source matches both:  the name in its 'Source:' header is
#   absolute, which matches at most one, unless a substitution makes it a bare
#   file name.  The .gcno names its sources by absolute path, which the
#   substitution leaves alone
echo "*** a .gcov which matches two sources"
make_dir amb_dir
AMB=`pwd`/amb_dir
write_source amb_dir/d1/u.h
write_source amb_dir/d2/u.h
cat >> amb_dir/a.spec <<EOF
fn f $AMB/d1/u.h 1
lines $AMB/d1/u.h 1 3
fn main $AMB/d2/u.h 5
lines $AMB/d2/u.h 5 7
EOF
$MKGCNO amb_dir/a.gcno amb_dir/a.spec || exit 1
write_gcov amb_out a.c.gcov a.c
write_gcov amb_out u.h.gcov /GCOV/u.h
FAKE_GCOV_OUT=`pwd`/amb_out capture amb amb_dir --substitute 's#^/GCOV/##'
expect_nonzero amb $RC
expect_msg amb amb.log "ERROR: \(mismatch\) ambiguous entries for .*u.h.gcov in .gcno file: $AMB/d1/u.h, $AMB/d2/u.h"
FAKE_GCOV_OUT=`pwd`/amb_out capture amb_ign amb_dir --substitute 's#^/GCOV/##' \
    --ignore mismatch
expect_status amb_ign $RC 0
expect_msg amb_ign amb_ign.info '^SF:.*amb_dir/a.c$'
reject_msg amb_ign amb_ign.info 'u\.h$'

#-----------------------------------------------------------------------
# --initial:  the text-format capture reads the .gcno only, and does not run
#   gcov at all
#-----------------------------------------------------------------------
cat > version.sh <<'EOF'
#!/bin/bash
echo 'VER_1'
EOF
chmod +x version.sh

echo "*** --initial, with a base directory and a version script"
capture initial good_dir --initial -b `pwd`/good_dir \
    --version-script `pwd`/version.sh
expect_status initial $RC 0
expect_msg initial initial.info '^VER:VER_1$'
expect_msg initial initial.info '^LH:0$'
expect_msg initial initial.info '^LF:4$'
reject_msg initial initial.info '_GLOBAL__sub_I_a'

echo "*** --initial, empty .gcno"
capture initial_empty empty_dir --initial
expect_nonzero initial_empty $RC
expect_msg initial_empty initial_empty.log 'ERROR: \(empty\) empty .*empty_dir/a.gcno'
capture initial_empty_ign "empty_dir good_dir" --initial --ignore empty
expect_status initial_empty_ign $RC 0
expect_msg initial_empty_ign initial_empty_ign.log 'WARNING: \(empty\) empty .*empty_dir/a.gcno'

finish gcno
