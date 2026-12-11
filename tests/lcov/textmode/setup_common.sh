# ============================================================================
# setup_common.sh -- shared setup for the geninfo text-format tests.
#
# geninfo reads gcov's text (.gcov) output, and the .gcno file itself, only
#   when 'geninfo_intermediate=0' - and refuses that for gcov 9 and newer, so
#   with a current toolchain neither reader can be reached through a real
#   gcov.  These tests use a synthetic .gcno (mkgcno.pl) and a stand-in gcov
#   (fakegcov.sh, which claims to be gcov 8 and writes canned .gcov files),
#   so that they do not depend on the compiler at all - and so run the same
#   way on every toolchain the suite runs with.
#   gcno.sh:  the .gcno reader - good, malformed and missing files
#   gcov.sh:  the .gcov reader, and the gcov tool's version/failure handling
#
# This file is *sourced* by each part after it has sourced ../../common.tst.
#   Callers set WORKDIR (e.g. WORKDIR=gcno.d) before sourcing.
# ============================================================================

if [ -z "$WORKDIR" ] ; then
    echo "setup_common.sh: WORKDIR not set" >&2
    exit 1
fi

if [ 'x' == "x$GENINFO_TOOL" ] ; then
    GENINFO_TOOL=${LCOV_HOME}/bin/geninfo
fi

HERE=`pwd`
MKGCNO="perl $HERE/mkgcno.pl"
FAKE_GCOV=$HERE/fakegcov.sh

rm -rf $WORKDIR
mkdir -p $WORKDIR
cd $WORKDIR || exit 1

clean_cover

STATUS=0

# our gcov claims to be older than 9, which cannot tell function end lines:
#   so every capture warns that it derives them instead
TEXT="--gcov-tool $FAKE_GCOV --rc geninfo_intermediate=0"

fail()
{
    # $1 = scenario label, $2.. = what went wrong
    local label=$1
    shift
    echo "ERROR ($label): $*"
    STATUS=1
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
}

expect_msg()
{
    # $1 = label, $2 = logfile, $3 = extended regexp which has to appear in it
    if ! grep -E -- "$3" $2 >/dev/null ; then
        cat $2
        fail $1 "expected /$3/ in $2"
    fi
}

reject_msg()
{
    # $1 = label, $2 = logfile, $3 = extended regexp which must NOT appear
    if grep -E -- "$3" $2 >/dev/null ; then
        cat $2
        fail $1 "unexpected /$3/ in $2"
    fi
}

expect_status()
{
    # $1 = label, $2 = the status we got, $3 = the status we wanted
    if [ "$2" != "$3" ] ; then
        fail $1 "exit status $2, expected $3"
    fi
}

expect_nonzero()
{
    # $1 = label, $2 = the status we got
    if [ "$2" == 0 ] ; then
        fail $1 "exit status 0, expected a failure"
    fi
}

finish()
{
    # $1 = this part's name, for the coverage report
    local log
    for log in *.log ; do
        reject_msg ${log%.log} $log 'Use of uninitialized value'
    done

    if [ $STATUS == 0 ] ; then
        echo "Tests passed"
    else
        echo "Tests failed"
    fi

    if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
        generate_coverage $1 $LOCAL_COVERAGE 0
    fi

    exit $STATUS
}

# capture LABEL DIR [geninfo options]:  capture DIR to LABEL.info, with the
#   log in LABEL.log, and leave the exit status in $RC
capture()
{
    local label=$1
    local dir=$2
    shift 2
    $COVER $GENINFO_TOOL $dir $TEXT -o $label.info "$@" > $label.log 2>&1
    RC=$?
}

# the source file the canned data below describes
write_source()
{
    # $1 = file name
    mkdir -p `dirname $1`
    cat > $1 <<'EOF'
int f(int x)
{
  return x;
}
int main()
{
  return f(0);
}
EOF
}

# the .gcno spec (see mkgcno.pl) of the source above, for file name $1
write_spec()
{
    cat <<EOF
fn f $1 1
lines $1 1 3
fn main $1 5
lines $1 5 7
EOF
}

# write_gcov DIR NAME SOURCE:  a .gcov file 'DIR/NAME' which gcov 8 might have
#   written for 'SOURCE'
write_gcov()
{
    mkdir -p $1
    cat > $1/$2 <<EOF
        -:    0:Source:$3
        -:    0:Graph:a.gcno
        -:    0:Data:a.gcda
        -:    0:Runs:1
function f called 1 returned 100% blocks executed 100%
function g called 1 returned 100% blocks executed 100%
        1:    1:int f(int x)
        -:    2:{
        1:    3:  return x;
        -:    4:}
function main called 1 returned 100% blocks executed 100%
        1:    5:int main()
        -:    6:{
        1:    7:  return f(0);
        -:    8:}
EOF
}

# make_dir DIR [mkgcno.pl options]:  a directory holding a.c, its .gcno and a
#   .gcda - which only gcov reads, and ours does not
make_dir()
{
    local dir=$1
    shift
    mkdir -p $dir
    write_source $dir/a.c
    write_spec a.c > $dir/a.spec
    $MKGCNO "$@" $dir/a.gcno $dir/a.spec || exit 1
    echo 'not really a data file' > $dir/a.gcda
}

# the canned gcov output for a.c, which most of the cases use
write_gcov $HERE/$WORKDIR/good a.c.gcov a.c
export FAKE_GCOV_OUT=$HERE/$WORKDIR/good
