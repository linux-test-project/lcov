#!/bin/bash
set +x

# ============================================================================
# The fallback date parser in 'lcovutil::parse_w3cdtf'.
#
# The annotate callback reports the date of each line in W3CDTF form.  genhtml
#   parses that with DateTime::Format::W3CDTF when it is installed and
#   otherwise with a local parser - which nothing in the suite reached, since
#   the package is installed wherever the suite runs.  Hide the package behind
#   a stub which refuses to load, and annotate a file with one date in each
#   form the local parser accepts:
#     YYYY, YYYY-MM, YYYY-MM-DD, YYYY-MM-DDThh:mm, YYYY-MM-DDThh:mm:ss,
#     YYYY-MM-DDThh:mm:ss.s - the time forms with and without a 'Z' or
#     '+hh:mm'/'-hh:mm' zone.
#   1. the run succeeds, says that it fell back, and gives every line the
#      same age (and so the same age bin) as the run which used the package
#   2. a date in none of those forms is an error
#   When the package is not installed, there is no reference run to compare
#   against:  then 1 checks only that the local parser bins the lines
# ============================================================================

source ../../common.tst

# the tools run from ./w3cdtf_work:  keep a relative coverage db where it is
if [ "x$COVER" != 'x' ] && [[ "$COVER_DB" != /* ]] ; then
    COVER_DB=`pwd`/$COVER_DB
    COVER="perl $(perl_cover_args $COVER_DB) "
fi

# everything is generated in ./w3cdtf_work, so this can run concurrently with
#   scriptargs.sh - which removes '*.info', '*.log', ... from this directory
rm -rf w3cdtf_work perlcov*.info html_report

clean_cover

if [[ 1 == $CLEAN_ONLY ]] ; then
    exit 0
fi

mkdir w3cdtf_work
cd w3cdtf_work

STATUS=0

fail()
{
    echo "ERROR: $*"
    STATUS=1
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
}

# the stub:  first on the path, and it will not load.  It holds nothing but
#   this one module, so the tool and its library are still found - and
#   instrumented - where they would have been
mkdir -p w3cdtf_stub/DateTime/Format
cat > w3cdtf_stub/DateTime/Format/W3CDTF.pm <<'EOF'
package DateTime::Format::W3CDTF;
die("DateTime::Format::W3CDTF hidden by the testcase\n");
1;
EOF

DATES="2001
2023-11
2003-04-05
2004-05-06T07:08
2023-11-10T08:09Z
2006-07-08T09:10+01:00
2007-08-09T10:11:12
2008-09-10T11:12:13-02:30
2023-10-30T12:13:14Z
2023-07-12T13:14:15.5
2011-12-13T14:15:16.123456789Z
2012-01-02T03:04:05.25+05:00"
NLINES=`echo "$DATES" | wc -l`

# one source line per date
i=1
while [ $i -le $NLINES ] ; do
    echo "int v$i = $i;"
    i=$(( $i + 1 ))
done > w3src.c

( echo 'TN:w3'
  echo "SF:`pwd`/w3src.c"
  i=1
  while [ $i -le $NLINES ] ; do
      echo "DA:$i,$(( $i % 2 ))"
      i=$(( $i + 1 ))
  done
  echo "LF:$NLINES"
  echo "LH:$(( $NLINES / 2 ))"
  echo end_of_record ) > w3.info

# annotate:  'commit|owner|when|text', with the dates in the file named by
#   W3_DATES
cat > w3annotate.sh <<'EOF'
#!/bin/bash
paste -d'|' <(sed -e 's/.*/c1/' "$1") <(sed -e 's/.*/w3user/' "$1") \
    "$W3_DATES" "$1"
EOF
chmod +x w3annotate.sh
echo "$DATES" > w3_dates.txt

# SOURCE_DATE_EPOCH fixes 'now', so the bins do not depend on the day the
#   test runs
export SOURCE_DATE_EPOCH=1700000000
OPTS="w3.info --annotate-script `pwd`/w3annotate.sh --show-owners all --ignore empty"

# the source lines of the file page - each with its age and its age bin - and
#   the bin rows of the top-level page:  the same with or without the package
bins()
{
    grep -E '<span id="L[0-9]+"' `find $1 -name w3src.c.gcov.html`
    grep -oE 'title="[^"]*days[^"]*"' $1/index.html | sort | uniq -c
}

if perl -MDateTime::Format::W3CDTF -e 1 >/dev/null 2>&1 ; then
    HAVE_W3CDTF=1
    echo "*** reference run, with DateTime::Format::W3CDTF"
    W3_DATES=`pwd`/w3_dates.txt $COVER $GENHTML_TOOL $OPTS -o w3_ref \
        > w3_ref.log 2>&1 ||
        fail "reference run failed"
    grep -q 'falling back to local implementation' w3_ref.log &&
        fail "the reference run did not use the package"
else
    HAVE_W3CDTF=0
    echo "*** SKIP: DateTime::Format::W3CDTF is not installed - no reference run"
fi

echo "*** 1: the local parser, every accepted form"
W3_DATES=`pwd`/w3_dates.txt PERL5LIB=`pwd`/w3cdtf_stub${PERL5LIB:+:$PERL5LIB} \
    $COVER $GENHTML_TOOL $OPTS -o w3_local > w3_local.log 2>&1 ||
    fail "1: run with the local parser failed"
grep -q 'package DateTime::Format::W3CDTF is not available - falling back to local implementation' w3_local.log ||
    fail "1: fallback to the local parser not reported"
bins w3_local > w3_local.bins
# the dates span more than one bin
if [ `grep -c 'coverage summary for the period' w3_local.bins` -lt 3 ] ; then
    fail "1: expected lines in at least 3 age bins in the local parser report"
fi
if [ 1 == $HAVE_W3CDTF ] ; then
    bins w3_ref > w3_ref.bins
    diff w3_ref.bins w3_local.bins ||
        fail "1: the local parser gave lines different ages"
fi

echo "*** 2: a date the local parser does not accept"
echo "$DATES" | sed -e '3s/.*/2003-04-05 07:08/' > w3_bad.txt
W3_DATES=`pwd`/w3_bad.txt PERL5LIB=`pwd`/w3cdtf_stub${PERL5LIB:+:$PERL5LIB} \
    $COVER $GENHTML_TOOL $OPTS -o w3_bad > w3_bad.log 2>&1 &&
    fail "2: an invalid date was accepted"
grep -q 'Invalid W3CDTF date format: 2003-04-05 07:08' w3_bad.log ||
    fail "2: invalid date not reported"

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

cd ..

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'w3cdtf' $LOCAL_COVERAGE 0
fi

exit $STATUS
