#!/usr/bin/env bash
#
# Exercise the kernel- and package-related code paths in bin/lcov using fake
# gcov kernel data directories built from a real --coverage compile:
#   - kernel_reset()                       (lcov -z with a fake gcov dir)
#   - kernel_capture() / adjust_kernel_dir() / get_base() / apply_base_dir()
#     / copy_gcov_dir() / lcov_copy*()     (lcov -c [-k subdir...])
#   - kernel_capture_initial()             (lcov -c -i [-b dir] [-k ...])
#   - create_package()/get_package() for kernel data, package_capture() with
#     -k, and with data that has to be linked next to its graph files
#   - the lcov --capture options which are passed through to geninfo
#   - userspace_reset() with a non-directory argument
#   - shorten_number() 'k' and 'M' suffixes  (lcov --list, narrow columns)
#
# Layout of the fake upstream (debugfs, 'GKV_SYS') gcov directory - it mirrors
#   /sys/kernel/debug/gcov:  a 'reset' control file, and below it the absolute
#   path of the kernel build directory holding each .gcda next to a symlink to
#   its .gcno in the build tree.  kernel/gcov/base.gcno is the marker lcov
#   uses to find the build directory.
# The fake external ('GKV_PROC', /proc/gcov) directory has a 'vmlinux' control
#   file and the data at paths relative to the build directory.
#
# Everything is generated in ./kernel_work, so this can run concurrently with
#   the other tests in this directory.

set +x

source ../../common.tst

# the tools run from ./kernel_work:  keep a relative coverage db where it is
if [ "x$COVER" != 'x' ] && [[ "$COVER_DB" != /* ]] ; then
    COVER_DB=`pwd`/$COVER_DB
    COVER="perl $(perl_cover_args $COVER_DB) "
fi

rm -rf kernel_work

clean_cover

if [[ 1 == $CLEAN_ONLY ]] ; then
    exit 0
fi

LCOV_OPTS="$PARALLEL $PROFILE"
PASS=0
FAIL=0

die() {
    echo "Error: $*" >&2
    if [[ $KEEP_GOING != 1 ]]; then
        exit 1
    fi
    FAIL=$((FAIL + 1))
}

pass() {
    PASS=$((PASS + 1))
}

# run lcov under coverage:  'run <log> <args...>' - returns lcov's status
run() {
    local log=$1
    shift
    echo "lcov $*" >$log
    $COVER $LCOV_TOOL $LCOV_OPTS "$@" >>$log 2>&1
}

# 'expect_ok <name> <log> <args...>' / 'expect_fail <name> <log> <msg> <args..>'
expect_ok() {
    local name=$1 log=$2
    shift 2
    if ! run $log "$@" ; then
        die "$name failed - see $log"
        return 1
    fi
    return 0
}

expect_fail() {
    local name=$1 log=$2 msg=$3
    shift 3
    if run $log "$@" ; then
        die "$name unexpectedly succeeded - see $log"
        return 1
    fi
    if ! grep -q -- "$msg" $log ; then
        die "$name missing expected message '$msg' - see $log"
        return 1
    fi
    return 0
}

# 'has_hello <name> <info>':  the capture found the data in drv/hello.c
has_hello() {
    if ! grep -q "^SF:.*drv/hello.c" $2 ; then
        die "$1: $2 has no data for drv/hello.c"
        return 1
    fi
    return 0
}

if ! type ${CC} >/dev/null 2>&1; then
    echo "SKIP: no C compiler found"
    exit 0
fi

mkdir kernel_work
cd kernel_work
W=`pwd`
KBUILD=$W/kbuild
# the build directory as it appears below the debugfs gcov dir
KREL=${KBUILD#/}

# -----------------------------------------------------------------------
# build a fake 'kernel':  kernel/gcov/base.c is the marker file, drv/hello.c
#   the instrumented code
# -----------------------------------------------------------------------
mkdir -p $KBUILD/kernel/gcov $KBUILD/drv
cat >$KBUILD/kernel/gcov/base.c <<'EOF'
int gcov_base(int x)
{
    return x + 1;
}
EOF
cat >$KBUILD/drv/hello.c <<'EOF'
#include <stdio.h>
int gcov_base(int x);
int main(void)
{
    printf("hello %d\n", gcov_base(1));
    return 0;
}
EOF
(cd $KBUILD &&
     ${CC} --coverage -c kernel/gcov/base.c -o kernel/gcov/base.o &&
     ${CC} --coverage -c drv/hello.c -o drv/hello.o &&
     ${CC} --coverage kernel/gcov/base.o drv/hello.o -o vmlinux &&
     ./vmlinux) >compile.log 2>&1
if [ 0 != $? ] || [ ! -f $KBUILD/drv/hello.gcda ] ; then
    echo "SKIP: compiler does not support --coverage"
    exit 0
fi

# gcov from gcc 5 and 6 produces no data from a .gcno without a .gcda, so
#   initial capture finds nothing and lcov fails:  still run it there (for
#   the lcov code paths) but do not insist on the status or the result
IFS='.' read -r -a VER <<< `${CC} -dumpversion`
NO_INITIAL_CAPTURE=0
if [[ "${VER[0]}" -gt 4 && "${VER[0]}" -lt 7 ]] ; then
    NO_INITIAL_CAPTURE=1
fi

# 'initial_ok <name> <log> <args...>':  expect_ok, if initial capture works
initial_ok() {
    if [ 1 == $NO_INITIAL_CAPTURE ] ; then
        run $2 "${@:3}"
        return 0
    fi
    expect_ok "$@"
}

# 'initial_hello <name> <info>':  has_hello, if initial capture works
initial_hello() {
    if [ 1 == $NO_INITIAL_CAPTURE ] ; then
        return 0
    fi
    has_hello "$@"
}

# fake debugfs dir:  data at <abs build path>/..., .gcno as symlinks
FS=$W/fakesys
touch_layout() {
    # touch_layout <gcov dir> <data subdir> <marker subdir> <marker target>
    local dir=$1 sub=$2 marker=$3 target=$4
    mkdir -p $dir/$sub/drv $dir/$marker/kernel/gcov
    cp $KBUILD/drv/hello.gcda $dir/$sub/drv/hello.gcda
    ln -s $KBUILD/drv/hello.gcno $dir/$sub/drv/hello.gcno
    if [ "$sub" == "$marker" ] ; then
        cp $KBUILD/kernel/gcov/base.gcda $dir/$sub/kernel/gcov/base.gcda
    fi
    ln -s $target $dir/$marker/kernel/gcov/base.gcno
}
mkdir -p $FS
touch $FS/reset
touch_layout $FS $KREL $KREL $KBUILD/kernel/gcov/base.gcno

# a second one whose marker is not in the build directory path:  -k dirs are
#   then found only relative to -b or to the build directory
FS2=$W/fakesys2
mkdir -p $FS2
touch $FS2/reset
touch_layout $FS2 $KREL mk $KBUILD/kernel/gcov/base.gcno

# ..and a third whose marker link is relative:  a relative build directory
FS3=$W/fakesys3
mkdir -p $FS3
touch $FS3/reset
touch_layout $FS3 rel mk rel/kernel/gcov/base.gcno

# fake /proc/gcov:  data relative to the build directory, no marker
FP=$W/fakeproc
mkdir -p $FP/drv
touch $FP/vmlinux
cp $KBUILD/drv/hello.gcda $FP/drv/hello.gcda
ln -s $KBUILD/drv/hello.gcno $FP/drv/hello.gcno

# the build directory holds graph files only from here on
rm -f $KBUILD/drv/hello.gcda $KBUILD/kernel/gcov/base.gcda

# -----------------------------------------------------------------------
echo "=== Test 1: kernel reset (lcov -z) via fake gcov dirs ==="
if expect_ok "lcov -z (sys)" reset_sys.log -z --rc lcov_gcov_dir=$FS &&
       expect_ok "lcov -z (proc)" reset_proc.log -z --rc lcov_gcov_dir=$FP ; then
    if [ "0" != "`cat $FS/reset`" ] || [ "0" != "`cat $FP/vmlinux`" ] ; then
        die "kernel reset did not write the reset control file"
    elif ! grep -q "Resetting kernel execution counters" reset_sys.log ; then
        die "kernel reset message missing"
    else
        pass
    fi
fi

echo "=== Test 2: lcov -z -d <non-directory> ==="
touch notadir
if expect_ok "lcov -z -d file" reset_file.log -z -d notadir \
       --ignore-errors usage,empty ; then
    if ! grep -q "notadir is not a directory" reset_file.log ; then
        die "lcov -z -d file: missing 'is not a directory' message"
    else
        pass
    fi
fi

# -----------------------------------------------------------------------
echo "=== Test 3: kernel capture (upstream gcov dir, auto-detected build) ==="
if expect_ok "kernel capture" cap_sys.log -c --rc lcov_gcov_dir=$FS \
       -o cap_sys.info &&
       has_hello "kernel capture" cap_sys.info ; then
    if ! grep -q "^SF:.*kernel/gcov/base.c" cap_sys.info ; then
        die "kernel capture: no data for kernel/gcov/base.c"
    else
        pass
    fi
fi

echo "=== Test 4: kernel capture -k (subdirs relative to sysfs base/data) ==="
# 'drv' is relative to the auto-detected base, '$KREL/kernel' to the data dir
if expect_ok "kernel capture -k" cap_k.log -c -k --rc lcov_gcov_dir=$FS \
       -o cap_k.info drv $KREL/kernel &&
       has_hello "kernel capture -k" cap_k.info ; then
    pass
fi

echo "=== Test 5: kernel -k subdirs relative to -b / build dir (to-package) ==="
# absolute -b, then relative -b, then the build directory from the marker
if expect_ok "-k relative to absolute -b" pkg_b.log -c -k \
       --rc lcov_gcov_dir=$FS2 -b $KBUILD --to-package pkg_b.tgz drv &&
       expect_ok "-k relative to relative -b" pkg_relb.log -c -k \
       --rc lcov_gcov_dir=$FS2 -b $KREL --to-package pkg_relb.tgz drv &&
       expect_ok "-k relative to build dir" pkg_build.log -c -k \
       --rc lcov_gcov_dir=$FS2 --to-package pkg_build.tgz drv &&
       expect_ok "-k relative to relative build dir" pkg_relbuild.log -c -k \
       --rc lcov_gcov_dir=$FS3 --to-package pkg_relbuild.tgz drv &&
       expect_fail "-k unknown subdir" pkg_nosub.log \
       "subdirectory nosuchdir not found" -c -k \
       --rc lcov_gcov_dir=$FS2 --to-package pkg_nosub.tgz nosuchdir ; then
    for p in pkg_b pkg_relb pkg_build pkg_relbuild ; do
        if ! tar tfz $p.tgz | grep -q 'drv/hello.gcda' ; then
            die "$p.tgz has no drv/hello.gcda"
        fi
    done
    pass
fi

echo "=== Test 6: kernel capture from fake /proc/gcov dir (-b, -k) ==="
if expect_ok "proc capture" cap_proc.log -c --rc lcov_gcov_dir=$FP \
       -b $KBUILD -o cap_proc.info &&
       has_hello "proc capture" cap_proc.info &&
       expect_ok "proc capture -k" cap_proc_k.log -c -k \
       --rc lcov_gcov_dir=$FP -b $KBUILD -o cap_proc_k.info drv &&
       has_hello "proc capture -k" cap_proc_k.info ; then
    pass
fi

# -----------------------------------------------------------------------
echo "=== Test 7: kernel capture --initial ==="
if initial_ok "initial (auto build)" init.log -c -i --rc lcov_gcov_dir=$FS \
       -o init.info &&
       initial_hello "initial" init.info &&
       initial_ok "initial -b -k" init_k.log -c -i -k --rc lcov_gcov_dir=$FS \
       -b $KBUILD -o init_k.info drv &&
       initial_hello "initial -b -k" init_k.info &&
       expect_fail "initial without marker" init_nomarker.log \
       "could not auto-detect build directory" -c -i \
       --rc lcov_gcov_dir=$FP -o init_nomarker.info ; then
    if [ -f init_k.info ] &&
           grep -q "^SF:.*kernel/gcov/base.c" init_k.info ; then
        die "initial -k drv: unexpected data outside of drv"
    elif ! grep -q "(auto-detected)" init.log ||
            ! grep -q "(specified)" init_k.log ; then
        die "initial: missing build directory source message"
    else
        pass
    fi
fi

# -----------------------------------------------------------------------
echo "=== Test 8: kernel --to-package / --from-package ==="
if expect_ok "kernel to-package" kpkg.log -c --rc lcov_gcov_dir=$FS \
       --to-package kpkg.tgz &&
       expect_ok "kernel from-package" kpkg_from.log -c \
       --from-package kpkg.tgz -o kpkg.info &&
       has_hello "kernel from-package" kpkg.info &&
       expect_ok "kernel from-package -k" kpkg_from_k.log -c -k \
       --from-package kpkg.tgz -o kpkg_k.info drv &&
       has_hello "kernel from-package -k" kpkg_k.info &&
       expect_ok "proc to-package" ppkg.log -c --rc lcov_gcov_dir=$FP \
       -b $KBUILD --to-package ppkg.tgz &&
       expect_ok "proc from-package" ppkg_from.log -c \
       --from-package ppkg.tgz -o ppkg.info &&
       has_hello "proc from-package" ppkg.info ; then
    if ! grep -q "content type .*: kernel data" kpkg.log ||
            ! grep -q "content type .*: kernel data" kpkg_from.log ; then
        die "kernel package: missing 'kernel data' content type"
    elif grep -q "^SF:.*kernel/gcov/base.c" kpkg_k.info ; then
        die "kernel from-package -k drv: unexpected data outside of drv"
    else
        pass
    fi
fi

echo "=== Test 9: package with an unsupported gcov kernel version ==="
mkdir -p badpkg/drv
cp $FP/drv/hello.gcda badpkg/drv/
echo 7 >badpkg/.gcov_kernel_version
(cd badpkg && tar cfz ../badpkg.tgz .)
if expect_fail "bad gkv package" badpkg.log \
       "unsupported gcov kernel version found (7)" -c \
       --from-package badpkg.tgz -o badpkg.info ; then
    pass
fi

echo "=== Test 10: user package without graph files (linked into -b dir) ==="
mkdir -p udata/drv
cp $FP/drv/hello.gcda udata/drv/
# a broken link left behind by an interrupted run is replaced
ln -s $W/no/such/file $KBUILD/drv/hello.gcda
if expect_ok "user to-package" upkg.log -c -d udata \
       --to-package upkg.tgz &&
       expect_ok "user from-package -b" upkg_from.log -c \
       --from-package upkg.tgz -b $KBUILD -o upkg.info &&
       has_hello "user from-package -b" upkg.info ; then
    if [ -e $KBUILD/drv/hello.gcda ] || [ -L $KBUILD/drv/hello.gcda ] ; then
        die "user from-package: data link not removed from build dir"
    else
        pass
    fi
fi

# -----------------------------------------------------------------------
echo "=== Test 11: --capture options passed through to geninfo ==="
mkdir -p udir
cp $KBUILD/drv/hello.c $KBUILD/drv/hello.gcno udir/
cp $FP/drv/hello.gcda udir/
if expect_ok "capture pass-through 1" pass1.log -c -d udir -b $KBUILD \
       --checksum --compat-libtool --keep-going --no-recursion --all \
       --no-markers --debug --external --compat libtool=off -o pass1.info &&
       has_hello "capture pass-through 1" pass1.info &&
       expect_ok "capture pass-through 2" pass2.log -c -d udir -b $KBUILD \
       --no-compat-libtool --no-checksum -o pass2.info &&
       has_hello "capture pass-through 2" pass2.info &&
       expect_ok "capture pass-through -q" pass_q.log -c -d udir -b $KBUILD \
       -q -o pass_q.info &&
       has_hello "capture pass-through -q" pass_q.info ; then
    for o in --checksum --compat-libtool --keep-going --no-recursion \
             --all --no-markers --debug --external --compat ; do
        if ! grep -q "geninfo cmd: .* $o" pass1.log ; then
            die "capture pass-through: geninfo did not get $o"
        fi
    done
    if ! grep -q "geninfo cmd: .* --no-compat-libtool" pass2.log ||
            ! grep -q "geninfo cmd: .* --no-checksum" pass2.log ; then
        die "capture pass-through: geninfo did not get the --no-* options"
    fi
    if grep -q "Capturing coverage data" pass_q.log ; then
        die "capture pass-through: -q did not silence lcov"
    fi
    # geninfo no longer has --derive-func-data, so lcov does not accept it
    #   either - rather than forwarding it to a capture which then fails
    if run pass_derive.log -c -d udir -b $KBUILD --derive-func-data \
        -o pass_derive.info ; then
        die "capture pass-through: lcov accepted --derive-func-data"
    elif grep -q "geninfo cmd: " pass_derive.log ; then
        die "capture pass-through: lcov ran geninfo with --derive-func-data"
    fi
    pass
fi

# -----------------------------------------------------------------------
echo "=== Test 12: --list with counts too wide for the column (k/M) ==="
# 100000 functions:  narrow function count column is 3 wide - '0M';
#   the 5 wide line count column shows '100k'
awk 'BEGIN{
  n = 100000
  print "TN:"
  print "SF:/src/a_very_long_source_file_name_for_narrow_columns.c"
  for (i = 1; i <= n; i++) { print "FN:" i ",f" i; print "FNDA:0,f" i }
  print "FNF:" n
  print "FNH:0"
  for (i = 1; i <= n; i++) print "DA:" i ",0"
  print "LF:" n
  print "LH:0"
  print "end_of_record"
}' >wide.info
if expect_ok "list wide counts" list_wide.log --list wide.info \
       --ignore-errors unsupported ; then
    if ! grep -q "Total:.* 100k.* 0M" list_wide.log ; then
        die "list wide counts: expected '100k' and '0M' in the totals"
    else
        pass
    fi
fi

cd ..

echo ""
echo "Results: $PASS passed, $FAIL failed"

if [[ $FAIL -gt 0 && $KEEP_GOING != 1 ]]; then
    exit 1
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'kernel' $LOCAL_COVERAGE 0
fi

exit 0
