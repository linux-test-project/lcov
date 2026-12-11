#!/usr/bin/env bash
#
# gendesc:  command line handling (bad option, --help, --version, missing
#   input) and the conversion itself - to a file with -o and to stdout
#   without it, including a paragraph break inside a description, which is
#   kept as an empty 'TD:' line.
#
# (tests/winpath/winpath.sh runs gendesc too, but only with Windows path names)

source ../../common.tst

GENDESC_TOOL=${LCOV_HOME}/bin/gendesc
GENDESC="$COVER $GENDESC_TOOL"

rm -f gd_*.log gd_desc.txt gd_desc.out

if [[ 1 == $CLEAN_ONLY ]] ; then
        exit 0
fi

STATUS=0

fail()
{
        # $1 = scenario label, $2.. = what went wrong
        local label=$1
        shift
        echo "ERROR ($label): $*"
        STATUS=1
        if [ "$KEEP_GOING" == 0 ] ; then
                exit 1
        fi
}

# 1. unknown option:  exit status 1 and a pointer to --help
$GENDESC --no-such-option gd_desc.txt > gd_badopt.log 2>&1
if [ 1 != $? ] ; then
        cat gd_badopt.log
        fail badopt "unknown option did not exit with status 1"
fi
if ! grep -q -- '--help to get usage' gd_badopt.log ; then
        cat gd_badopt.log
        fail badopt "missing usage hint"
fi

# 2. --help:  usage on stdout, status 0
$GENDESC --help > gd_help.log 2>/dev/null
if [ 0 != $? ] ; then
        fail help "--help exit status"
fi
if ! grep -q '^Usage: gendesc' gd_help.log ; then
        cat gd_help.log
        fail help "no usage text"
fi

# 3. --version
$GENDESC --version > gd_version.log 2>/dev/null
if [ 0 != $? ] ; then
        fail version "--version exit status"
fi
if ! grep -q '^gendesc: ' gd_version.log ; then
        cat gd_version.log
        fail version "no version string"
fi

# 4. no input file
$GENDESC > gd_noinput.log 2>&1
if [ 0 == $? ] ; then
        cat gd_noinput.log
        fail noinput "missing input file was accepted"
fi
if ! grep -q 'No input filename specified' gd_noinput.log ; then
        cat gd_noinput.log
        fail noinput "missing error message"
fi

# 5. conversion:  an empty line between two description lines is kept,
#    an empty line after the test name is not
cat > gd_desc.txt <<'EOF'
test_one

    first paragraph

    second paragraph
test_two
    only line
EOF
# (the kept empty line is 'TD: ' - with a trailing blank)
printf 'TN: test_one\nTD: first paragraph\nTD: \nTD: second paragraph\nTN: test_two\nTD: only line\n' \
        > gd_expect.log

$GENDESC gd_desc.txt -o gd_desc.out > gd_file.log 2>&1
if [ 0 != $? ] ; then
        cat gd_file.log
        fail file "conversion to file failed"
fi
if ! diff gd_expect.log gd_desc.out ; then
        fail file "unexpected output file content"
fi

# 6. no -o:  the same result on stdout
$GENDESC gd_desc.txt > gd_stdout.log 2>/dev/null
if [ 0 != $? ] ; then
        fail stdout "conversion to stdout failed"
fi
if ! diff gd_expect.log gd_stdout.log ; then
        fail stdout "unexpected stdout content"
fi

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
        echo "Tests passed"
else
        echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
        generate_coverage 'gendesc' $LOCAL_COVERAGE 0
fi

exit $STATUS
