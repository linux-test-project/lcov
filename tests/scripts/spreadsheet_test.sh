#!/usr/bin/env bash
#
# Test suite for scripts/spreadsheet.py:  how a profile is recognised and
# what its sheet is called.
#
# Tests:
#   1.  A profile from 'lcov --capture --profile' is written by the geninfo
#       child lcov runs ('--call-from-lcov'), so it is a 'geninfo' profile
#   2.  An older genhtml profile, which calls the elapsed time 'overall',
#       gets the glossary entry for 'total'
#   3.  A profile named '<tool>.json' is put on a sheet named for its
#       directory - and a second one whose directory has the same name gets
#       a '_0' suffix rather than replacing it
#   4.  A profile basename longer than 30 characters: the sheet is named for
#       the last 30
#

set +x

if [[ "x" == "${LCOV_HOME}x" ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

WORK=spreadsheet_test.d
rm -rf $WORK

if [[ 1 == $CLEAN_ONLY ]] ; then
    exit 0
fi

if ! python3 -c "import xlsxwriter" >/dev/null 2>&1 ; then
    echo "skipping spreadsheet test:  no xlsxwriter module"
    exit 0
fi

# under 'make', SPREADSHEET_TOOL already starts with the Coverage.py command
SPREADSHEET="$SPREADSHEET_TOOL"
if [ -n "$PYCOVER" ] && [[ "$SPREADSHEET_TOOL" != *" run "* ]] ; then
    SPREADSHEET="$PYCOVER $SPREADSHEET_TOOL"
fi

echo "spreadsheet command: $SPREADSHEET"
PASS=0
FAIL=0

pass() { echo "PASS: $1" ; ((PASS++)) ; }
fail() { echo "FAIL: $1" ; ((FAIL++)) ; if [ "$KEEP_GOING" != 1 ] ; then exit 1 ; fi ; }

# print the sheet names of workbook $1, one per line
sheet_names() {
    python3 - "$1" << 'EOF'
import re, sys, zipfile
wb = zipfile.ZipFile(sys.argv[1]).read('xl/workbook.xml').decode()
for n in re.findall(r'<sheet name="([^"]+)"', wb):
    print(n)
EOF
}

# exit status 0 if workbook $1 contains the string $2
has_string() {
    python3 - "$1" "$2" << 'EOF'
import sys, zipfile
s = zipfile.ZipFile(sys.argv[1]).read('xl/sharedStrings.xml').decode()
sys.exit(0 if sys.argv[2] in s else 1)
EOF
}

mkdir -p $WORK/report $WORK/other/report

# ---------------------------------------------------------------------------
# the profiles:  a capture, and a report - made in $WORK.  The spreadsheets
#   are made from here, where the Coverage.py data file is.
# ---------------------------------------------------------------------------
LONGNAME=a_profile_name_which_is_longer_than_thirty_characters.json
(
    cd $WORK || exit 1
    printf 'int main(void) { return 0; }\n' > main.c
    ${CC:-gcc} --coverage -o main main.c && ./main
    if [ 0 != $? ] ; then
        echo "ERROR: unable to build the capture fixture"
        exit 1
    fi
    $LCOV_TOOL --capture -d . -o capture.info --profile capture.json -q
    if [ 0 != $? ] || [ ! -f capture.json ] ; then
        echo "ERROR: lcov --capture --profile failed"
        exit 1
    fi
    $GENHTML_TOOL -o html capture.info --profile report/genhtml.json -q \
        --ignore empty
    if [ 0 != $? ] || [ ! -f report/genhtml.json ] ; then
        echo "ERROR: genhtml --profile failed"
        exit 1
    fi
    cp report/genhtml.json other/report/genhtml.json
    cp report/genhtml.json $LONGNAME
    # what an older genhtml wrote:  'overall' rather than 'total'
    python3 - << 'EOF'
import json
d = json.load(open('report/genhtml.json'))
d['overall'] = d.pop('total')
json.dump(d, open('old_genhtml.json', 'w'))
EOF
) || exit 1
cd $WORK
# ---------------------------------------------------------------------------
# Test 1: 'lcov --capture --profile' - a geninfo profile
# ---------------------------------------------------------------------------
(cd .. && eval $SPREADSHEET -o $WORK/capture.xlsx $WORK/capture.json) \
    > capture.log 2>&1
RC=$?
if [ $RC -ne 0 ] ; then
    fail "Test 1 capture profile: expected exit 0, got $RC; $(cat capture.log)"
elif ! grep -q -- '--call-from-lcov' capture.json ; then
    fail "Test 1 capture profile: profile is not from the geninfo child"
elif ! has_string capture.xlsx 'geninfo metrics - capture' ; then
    fail "Test 1 capture profile: not treated as a geninfo profile"
elif has_string capture.xlsx 'lcov metrics - aggregate' ; then
    fail "Test 1 capture profile: treated as an lcov aggregation profile"
else
    pass "Test 1: an 'lcov --capture' profile is a geninfo profile"
fi

# ---------------------------------------------------------------------------
# Test 2: an older genhtml profile - 'overall' is 'total'
# ---------------------------------------------------------------------------
(cd .. && eval $SPREADSHEET -o $WORK/old.xlsx $WORK/old_genhtml.json) \
    > old.log 2>&1
RC=$?
if [ $RC -ne 0 ] ; then
    fail "Test 2 'overall': expected exit 0, got $RC; $(cat old.log)"
elif ! has_string old.xlsx 'elapsed wall-clock time of the whole run' ; then
    fail "Test 2 'overall': no glossary entry for 'total'"
else
    pass "Test 2: an older profile's 'overall' gets the 'total' entry"
fi

# ---------------------------------------------------------------------------
# Tests 3, 4: sheet names
# ---------------------------------------------------------------------------
(cd .. && eval $SPREADSHEET -o $WORK/names.xlsx $WORK/report/genhtml.json \
    $WORK/other/report/genhtml.json $WORK/$LONGNAME) > names.log 2>&1
RC=$?
SHEETS=$(sheet_names names.xlsx)
if [ $RC -ne 0 ] ; then
    fail "Test 3 sheet names: expected exit 0, got $RC; $(cat names.log)"
elif ! echo "$SHEETS" | grep -qx 'report' ; then
    fail "Test 3 sheet names: no sheet named for the directory; got: $SHEETS"
elif ! echo "$SHEETS" | grep -qx 'report_0' ; then
    fail "Test 3 sheet names: no 'report_0' for the second profile; got: $SHEETS"
else
    pass "Test 3: '<tool>.json' is named for its directory, uniquely"
fi
if [ $RC -eq 0 ] ; then
    TAIL=${LONGNAME: -30}
    if ! echo "$SHEETS" | grep -qxF "$TAIL" ; then
        fail "Test 4 long name: expected a sheet '$TAIL'; got: $SHEETS"
    else
        pass "Test 4: a long profile name is cut to its last 30 characters"
    fi
fi

cd ..

# ===========================================================================
# Summary
# ===========================================================================
echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ $FAIL -ne 0 ] ; then
    echo "Tests FAILED"
else
    echo "Tests passed"
    rm -rf $WORK
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'spreadsheet' 0 1
fi

[ $FAIL -eq 0 ]
