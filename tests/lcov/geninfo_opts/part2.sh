#!/bin/bash
set +x

# ============================================================================
# part2 of the geninfo option tests (see setup_common.sh).
# Covers: a .gcno found through '--substitute' or '--build-directory', a
#   missing or unreadable .gcno, '--filter missing' for a source which was
#   deleted after the build, a gcov from another compiler release, LLVM's
#   gcov, and - for a gcov older than 9 - the '--initial' reader of the
#   .gcno and 'geninfo_auto_base'
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part2.d
    exit 0
fi

WORKDIR=part2.d
source ./setup_common.sh

build_fixture src 3

#-----------------------------------------------------------------------
# the .gcda is not next to its .gcno - as when the test ran somewhere else
#   than the build.  '--substitute' maps the .gcno name to where it is...
#   The sources are in 'src':  gcov 9 and later say where the compiler ran,
#   but the older ones do not, so name it
#-----------------------------------------------------------------------
mkdir -p run/sub build bdir
cp src/f1.gcda run/sub/
cp src/f1.gcno build/

echo "*** --substitute finds the .gcno"
$GENINFO run -o subst.info -b `pwd`/src --substitute 's#^run/sub/#build/#' -v \
    > subst.log 2>&1
expect_status subst $? 0
expect_msg subst subst.log "at 'build/f1.gcno'"
expect_file subst subst.info

#   ..and with '--build-directory', the substitution applies to the name in
#   the build directory - which is not there either
echo "*** --build-directory with --substitute"
$GENINFO run -o bdir.info -b `pwd`/src --build-directory bdir \
    --substitute 's#^bdir/sub/#build/#' -v > bdir.log 2>&1
expect_status bdir $? 0
expect_msg bdir bdir.log "at 'bdir/sub/f1.gcno'"
expect_msg bdir bdir.log "at 'build/f1.gcno'"
expect_file bdir bdir.info

#   ..and with neither, there is no .gcno:  with '--ignore path' the .gcda is
#   skipped, which leaves nothing to capture
echo "*** missing .gcno, --ignore path"
$GENINFO run -o missing.info --ignore path,empty > missing.log 2>&1
expect_msg missing missing.log \
    'WARNING: \(path\) skipping .gcda file run/sub/f1.gcda because corresponding .gcno file .* is missing'
reject_msg missing missing.log 'ERROR'

#-----------------------------------------------------------------------
# a .gcno which is a dangling symlink:  found, but not readable
#-----------------------------------------------------------------------
mkdir -p dangling
cp src/f2.gcda dangling/
ln -s `pwd`/no/such/f2.gcno dangling/f2.gcno
echo "*** dangling .gcno symlink"
$GENINFO dangling -o dangling.info > dangling.log 2>&1
expect_nonzero dangling $?
expect_msg dangling dangling.log 'f2.gcno does not exist/is not readable'
$GENINFO dangling -o dangling.info --ignore path,empty,gcov \
    > dangling_ign.log 2>&1
expect_msg dangling_ign dangling_ign.log \
    'WARNING: \(path\) .*f2.gcno does not exist/is not readable'

#-----------------------------------------------------------------------
# '--filter missing':  a source file deleted after the build is dropped from
#   the capture - whichever of gcov's formats it is read from
#-----------------------------------------------------------------------
mkdir -p deleted
(
    cd deleted
    printf 'int gone(int x)\n{\n  return x + 1;\n}\n' > gone.c
    printf 'int gone(int);\nint main()\n{\n  return gone(-1);\n}\n' > keep.c
    ${CC} --coverage -c gone.c && ${CC} --coverage -c keep.c &&
        ${CC} --coverage -o d.out gone.o keep.o && ./d.out
) || fail build 'unable to build the deleted-source fixture'
rm -f deleted/gone.c
echo "*** --filter missing"
$GENINFO deleted -o deleted.info --filter missing > deleted.log 2>&1
expect_status deleted $? 0
expect_msg deleted deleted.log 'Excluding ".*gone.c": does not exist/is not readable'
expect_msg deleted deleted.info '^SF:.*keep.c$'
reject_msg deleted deleted.info '^SF:.*gone.c$'

#-----------------------------------------------------------------------
# data from another compiler release:  geninfo explains the version
#   mismatch gcov reports.  The test uses only the gcov which matches the
#   compiler, so the data is a copy whose version stamp (the 4 bytes after
#   the magic) is changed to say gcc 9.2.  geninfo looks only when gcov fails
#   - which gcov 12 and later do, but older ones just warn and exit 0.  So
#   this is skipped unless the gcov here fails on the copy
#-----------------------------------------------------------------------
mkdir -p xver
cp src/f0.gcno src/f0.gcda xver/
for f in xver/f0.gcno xver/f0.gcda ; do
    # stored as a little-endian word:  'A92*' is release 9.2
    printf '*29A' | dd of=$f bs=1 seek=4 conv=notrunc 2>/dev/null
done
# gcov writes its output to the current directory
if (cd xver && ${GCOV:-gcov} -o . f0.gcda >probe.log 2>&1) ||
   ! grep -q "prefer" xver/probe.log ; then
    echo "*** SKIP: gcov $GCOV_MAJOR does not fail on data from another release"
else
    echo "*** capture data from gcov 9.2 with gcov $GCOV_MAJOR"
    $GENINFO xver/f0.gcda -o xver.info > xver.log 2>&1
    expect_nonzero xver $?
    expect_msg xver xver.log \
        'ERROR: \(version\) Incompatible GCC/GCOV version found while processing'
    expect_msg xver xver.log "Your test was built with '9.2'"
    $GENINFO xver/f0.gcda -o xver.info \
        --ignore version,empty > xver_ign.log 2>&1
    expect_msg xver_ign xver_ign.log \
        'WARNING: \(version\) Incompatible GCC/GCOV version found while processing'
fi

#-----------------------------------------------------------------------
# LLVM's gcov:  'llvm-cov gcov', through a wrapper because '--gcov-tool' is
#   one command.  Only the version detection is checked:  whether this
#   llvm-cov can read gcc's data depends on the two releases.  Only an
#   llvm-cov on the PATH - i.e., from a loaded llvm - is used
#-----------------------------------------------------------------------
LLVM_COV=`command -v llvm-cov 2>/dev/null`
if [ -z "$LLVM_COV" ] ; then
    echo "*** SKIP: no llvm-cov found"
else
    echo "*** --gcov-tool running '$LLVM_COV gcov'"
    printf '#!/bin/bash\nexec %s gcov "$@"\n' $LLVM_COV > llvm_gcov.sh
    chmod +x llvm_gcov.sh
    $GENINFO src/f0.gcda -o llvm.info --gcov-tool ./llvm_gcov.sh \
        --ignore empty,gcov,version,format,inconsistent,mismatch,source,utility \
        > llvm.log 2>&1
    expect_msg llvm llvm.log \
        'Found LLVM gcov version [0-9.]+, which emulates gcov version 4.2.0'
fi

#-----------------------------------------------------------------------
# a gcov older than 9 can be told not to use an intermediate format:  then
#   '--initial' reads the .gcno itself.  gcov 9 and later refuse the text
#   format, so this is for the older toolchains only
#-----------------------------------------------------------------------
if [ "$GCOV_MAJOR" -ge 9 ] ; then
    echo "*** SKIP: gcov $GCOV_MAJOR has no text format - not testing the .gcno reader"
else
    TEXT='--rc geninfo_intermediate=0 --ignore unsupported'

    echo "*** --initial with --base-directory"
    $GENINFO src --initial -b `pwd`/src -o initial_b.info $TEXT \
        > initial_b.log 2>&1
    expect_status initial_b $? 0
    expect_file initial_b initial_b.info

    echo "*** --initial with --version-script"
    cat > version.sh <<'EOF'
#!/bin/bash
# a version script:  report the same version for every file;  '--compare'
#   asks whether two versions match
if [ "$1" == '--compare' ] ; then
    [ "$2" == "$3" ]
    exit $?
fi
echo 'VERSION:1'
EOF
    chmod +x version.sh
    $GENINFO src --initial -o initial_v.info --version-script ./version.sh \
        $TEXT > initial_v.log 2>&1
    expect_status initial_v $? 0
    expect_msg initial_v initial_v.info '^VER:'

    echo "*** --initial with an empty .gcno"
    mkdir -p empty
    : > empty/e.gcno
    $GENINFO empty --initial -o initial_e.info $TEXT --ignore empty \
        > initial_e.log 2>&1
    expect_msg initial_e initial_e.log 'WARNING: \(empty\) empty .*e.gcno'

    # 'geninfo_auto_base' searches the parents of the build directory for a
    #   relative source name which the build directory does not resolve.  When
    #   none of them does, the one with the fewest misses is the best guess
    echo "*** geninfo_auto_base with a source which is nowhere"
    mkdir -p relative/build
    (
        cd relative/build
        mkdir -p ../src
        printf 'int main()\n{\n  return 0;\n}\n' > ../src/r.c
        ${CC} --coverage -c ../src/r.c && ${CC} --coverage -o r.out r.o &&
            ./r.out
    ) || fail build 'unable to build the relative-source fixture'
    rm -f relative/src/r.c
    $GENINFO relative/build -o autobase.info --rc geninfo_auto_base=1 \
        --initial $TEXT --ignore source,empty -v > autobase.log 2>&1
    expect_msg autobase autobase.log 'Processing'

    # a .gcov file which gcov wrote but which cannot be read:  the gcov tool
    #   is a wrapper around the gcov here which takes the read permission
    #   away from what it wrote.  With '--ignore gcov', geninfo goes on
    #   without the file's 'Source:' header
    echo "*** unreadable .gcov file"
    cat > noread_gcov.sh <<EOF
#!/bin/bash
${GCOV:-gcov} "\$@"
status=\$?
chmod 000 *.gcov 2>/dev/null
exit \$status
EOF
    chmod +x noread_gcov.sh
    touch noread_probe
    chmod 000 noread_probe
    if [ -r noread_probe ] ; then
        echo "*** SKIP: running as a user who can read anything"
    else
        $GENINFO src/f0.gcda -o noread.info $TEXT --gcov-tool ./noread_gcov.sh \
            --ignore gcov,mismatch,empty > noread.log 2>&1
        expect_msg noread noread.log 'WARNING: \(gcov\) cannot read .*\.gcov'
        $GENINFO src/f0.gcda -o noread.info $TEXT \
            --gcov-tool ./noread_gcov.sh > noread_err.log 2>&1
        expect_nonzero noread_err $?
        expect_msg noread_err noread_err.log 'ERROR: \(gcov\) cannot read .*\.gcov'
    fi
    chmod 644 noread_probe
fi

finish geninfo_opts_part2
