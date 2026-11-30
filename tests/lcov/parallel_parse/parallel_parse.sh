#!/bin/bash
set +x

# Exercise the parallel read of the '.info' files 'lcov -a' is given:  it used
#   to fork a child per input file, so one input file was read serially no matter
#   how large it was, and a set of inputs was divided by input rather than by
#   work.  The inputs are now scanned, split at 'end_of_record' boundaries, and
#   the pieces read - and filtered - by several children at once (see
#   '$lcovutil::parallel_parse_min_lines' and
#   'AggregateTraces::_parallel_parse').  A chunk can hold sections from more
#   than one input, and holds all of the sections naming any source file it
#   holds a section for, wherever in the set they are.
#
# In every case the assertion that matters is that the split read produces
#   exactly what the serial read produced - the same data, the same messages,
#   the same exit status:
#   1. identity, in both the XS and the pure-Perl backend
#   2. a testname inherited from the top of the file by a section which a later
#      chunk reads
#   3. line numbers in diagnostics are file-relative, not chunk-relative
#   4. a source file which appears under several testnames is not split across
#      chunks
#   5. a skewed file - one source file with most of the lines - either splits
#      into fewer pieces or is not split at all
#   6. a file below the threshold is not split, and LCOV_FORCE_PARALLEL says to
#      split it anyway
#   7. a compressed (unseekable) file falls back to the serial read.  Note that
#      'lcov -a' cannot read standard input at all ("'-' ... is not a readable
#      file"), so the '-' case in the seekability check is unreachable from here
#   8. the filters run in the read children, once - not again in the parent
#   9. a truncated final section is the same format error as before
#  10. an input larger than the scanner's read buffer, an 'end_of_record' which
#      is not at the start of a line, and comments after the last section
#  11. '--memory' throttles the read
#  12. a chunk which cannot be read at all
#  13. '--map-functions', which merges into a table rather than a tracefile
#  14. a source file whose sections are scattered through the file, under
#      several testnames and more than once under one of them
#  15. the '--profile' data reports each phase where it happened - per chunk
#      when the chunks did it, per input file when whole files were read - and
#      the spreadsheet made from it shows the chunks and both of those tables
#  16. several inputs at once:  one source file carried by two of them, a large
#      input packed together with many small ones, an input which cannot be
#      split, a bad record in the second input, '--prune-tests', and a set from
#      which every source file is excluded
#  17. two spellings of one source file name:  the group key has to be the name
#      the reader will use, not the text of the 'SF:' record
#  18. a message which the separate filter pass produces in the parent is
#      printed and counted, not deferred to a child which does not exist
#  19. a run in which the filters changed nothing still reports a function
#      whose end line is unknown

# The test is in two parts, to bound the time each one takes:  this one is
#   cases 1 to 13, and parallel_parse2.sh is cases 14 to 19.  Each part runs
#   in its own working directory (parallel_parse.d, parallel_parse2.d), with
#   the helpers both of them use in parallel_parse_common.sh.

source ../../common.tst

# what this test wrote into the test directory itself before it was split
#   into parts which each have their own working directory
rm -rf *.info *.info.gz *.log *.json *.txt *.c *.py *.xlsx cover_db.dat \
    html_report perlcov.info pycov.info __pycache__ srcdir

clean_cover

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf parallel_parse.d
    exit 0
fi

WORKDIR=parallel_parse.d
source ./parallel_parse_common.sh

#-----------------------------------------------------------------------
# 1. identity:  8 sections, in both backends - and the two backends have to
#    agree with each other as well as with their own serial read
#-----------------------------------------------------------------------
perl ../gen_info.pl multi.info 8 40
for backend in xs pure_perl ; do
    if [ $backend == pure_perl ] ; then
        export LCOV_PURE_PERL=1
    else
        unset LCOV_PURE_PERL
    fi
    run_pair identity_$backend multi.info
    if [ 0 == `chunk_count identity_${backend}_split.log` ] ; then
        fail identity_$backend "file was not split"
    fi
done
unset LCOV_PURE_PERL
if ! diff identity_xs_split.info identity_pure_perl_split.info ; then
    fail identity "XS and pure-Perl split reads disagree"
fi

#-----------------------------------------------------------------------
# 2. inherited testname:  one 'TN:' at the top of the file, so every section
#    but the first - and thus every chunk but the first - has to be told which
#    testcase it belongs to
#-----------------------------------------------------------------------
perl ../gen_info.pl inherit.info 8 40 inherit
run_pair inherit inherit.info
if ! grep -x 'TN:tinherit' inherit_split.info >/dev/null ; then
    fail inherit "testname was not inherited by the chunks"
fi

#-----------------------------------------------------------------------
# 3. line numbers in diagnostics:  break a record in the LAST section, which
#    lands in a late chunk.  The reported line has to be the line in the file,
#    not the line in the chunk
#-----------------------------------------------------------------------
BAD_LINE=`grep -n '^DA:' multi.info | tail -1 | cut -d: -f1`
BAD_SECTION=`grep -n '^SF:' multi.info | tail -1 | cut -d: -f1`
awk -v n=$BAD_LINE '{ print (NR == n ? "DA:oops" : $0) }' multi.info > bad.info
# ..listing each error only once:  twice means 'do not even mention it'
run_pair bad bad.info --ignore-errors corrupt,format
for f in bad_serial.log bad_split.log ; do
    if ! grep -E "\"bad.info\":$BAD_LINE: unexpected .info file record 'DA:oops'.* beginning at line $BAD_SECTION" $f >/dev/null ; then
        cat $f
        fail bad "$f does not report line $BAD_LINE of section at $BAD_SECTION"
    fi
done

#-----------------------------------------------------------------------
# 4. repeated 'SF:':  three testnames, each with a section for every source
#    file.  All the sections for one source file have to be read by the same
#    child, so there are as many chunks as there are source files - not as
#    many as there are sections
#-----------------------------------------------------------------------
perl ../gen_info.pl repeat.info 8 40 repeat
run_pair repeat repeat.info
count=`chunk_count repeat_split.log`
if [ "$count" != 8 ] ; then
    fail repeat "split into $count chunks, expected one per source file (8)"
fi
for t in t1 t2 t3 ; do
    if ! grep -x "TN:$t" repeat_split.info >/dev/null ; then
        fail repeat "testcase $t is missing from the merged result"
    fi
done

#-----------------------------------------------------------------------
# 5. skew:  one source file with most of the lines cannot be split, so there is
#    no point in asking for one chunk per worker.  A moderate skew is split
#    into fewer chunks than there are source files;  an extreme one is not
#    split at all
#-----------------------------------------------------------------------
perl ../gen_info.pl skew.info 31 10 plain 15
run_pair skew skew.info
count=`chunk_count skew_split.log`
if [ "$count" == 0 ] || [ "$count" -ge 31 ] ; then
    fail skew "split into $count chunks, expected fewer than one per file (31)"
fi
perl ../gen_info.pl dominant.info 4 10 plain 200
run_pair dominant dominant.info
count=`chunk_count dominant_split.log`
if [ "$count" != 0 ] ; then
    fail dominant "split into $count chunks; one file has all the lines"
fi

#-----------------------------------------------------------------------
# 6. thresholds:  a small file is not split (the default
#    'parallel_parse_min_lines'), LCOV_FORCE_PARALLEL says to split it anyway,
#    and '--parallel 1' never splits
#-----------------------------------------------------------------------
# 'LCOV_FORCE_PARALLEL' has to be out of the environment for this one:  it is
#   exactly the override the next case exercises, and 'make check' sets it for
#   the whole suite in one of its two passes - so inheriting it here would turn
#   this assertion false by design.
env -u LCOV_FORCE_PARALLEL $COVER $LCOV_TOOL -a multi.info -o small.info \
    --parallel 4 > small.log 2>&1
if [ 0 != $? ] ; then
    cat small.log
    fail threshold "read of small file failed"
fi
if [ 0 != `chunk_count small.log` ] ; then
    fail threshold "small file was split"
fi
if ! diff identity_xs_serial.info small.info ; then
    fail threshold "unsplit read produced different data"
fi
LCOV_FORCE_PARALLEL=1 $COVER $LCOV_TOOL -a multi.info -o forced.info \
    --parallel 4 --rc dedicate_segment_line_estimate=10 > forced.log 2>&1
if [ 0 != $? ] ; then
    cat forced.log
    fail forced "forced parallel read failed"
fi
if [ 0 == `chunk_count forced.log` ] ; then
    fail forced "LCOV_FORCE_PARALLEL did not split the file"
fi
if ! diff identity_xs_serial.info forced.info ; then
    fail forced "forced split read produced different data"
fi
$COVER $LCOV_TOOL -a multi.info -o serial1.info --parallel 1 \
    --rc parallel_parse_min_lines=1 --rc dedicate_segment_line_estimate=10 \
    > serial1.log 2>&1
if [ 0 != `chunk_count serial1.log` ] ; then
    fail serial1 "file was split despite '--parallel 1'"
fi

#-----------------------------------------------------------------------
# 7. unseekable input:  a compressed file has to fall back to the serial read
#-----------------------------------------------------------------------
gzip -c multi.info > multi.info.gz
$COVER $LCOV_TOOL -a multi.info.gz -o gz.info --parallel 4 \
    --rc parallel_parse_min_lines=1 --rc dedicate_segment_line_estimate=10 \
    > gz.log 2>&1
if [ 0 != $? ] ; then
    cat gz.log
    fail gzip "read of compressed file failed"
fi
if [ 0 != `chunk_count gz.log` ] ; then
    fail gzip "compressed file was split"
fi
if ! diff identity_xs_serial.info gz.info ; then
    fail gzip "compressed read produced different data"
fi

#-----------------------------------------------------------------------
# 8. filter fusion:  the read children filter their own data, so the filters
#    run once - the counts are not doubled and the parent does not filter again
#-----------------------------------------------------------------------
run_pair filter multi.info $FILTERS --profile filter.json
count=`grep -c 'Apply filtering' filter_split.log`
if [ "$count" != 1 ] ; then
    fail filter "'Apply filtering' appears $count times, expected once"
fi
for f in blank brace ; do
    if ! grep -A1 "^  $f:" filter_split.log | grep -E '[0-9]+ instance' \
        >/dev/null ; then
        cat filter_split.log
        fail filter "the '$f' filter did not fire"
    fi
done
if [ ! -f filter.json ] ; then
    fail filter "no profile was written"
elif ! grep -E '"chunks"' filter.json >/dev/null ; then
    cat filter.json
    fail filter "the profile does not report the chunk count"
else
    # ..and the profile of that read says what the filters cost where they ran:
    #   in each chunk, as a part of what the chunk cost.  These filters really do
    #   fire - see the loop above - so the number has to be a positive one, and
    #   not the near-zero an unfiltered run would report.
    # 'filter.json' is the split read: 'run_pair' reads serially first and both
    #   runs are given the same '--profile' name, so the split read overwrote it.
    problem=`perl -e 'use JSON::PP;
             local $/;
             open(P, "<", $ARGV[0]) or die("cannot read $ARGV[0]: $!\n");
             my $p = JSON::PP->new->decode(<P>);
             my $n = 0;
             foreach my $job (sort(grep(/^\d+$/, keys(%$p)))) {
                 next unless ("HASH" eq ref($p->{$job}));
                 ++$n;
                 my $t = $p->{$job}->{filter};
                 print("chunk $job filter time is " .
                       (defined($t) ? $t : "missing") . "\n")
                     unless (defined($t) && $t > 0);
             }
             print("no chunk data at all\n") unless $n;' filter.json`
    if [ -n "$problem" ] ; then
        fail filter "profile of the filtered split read: $problem"
    fi
fi

#-----------------------------------------------------------------------
# 9. truncated final section:  the same format error as a serial read, with
#    the same line numbers
#-----------------------------------------------------------------------
sed '$ d' multi.info > trunc.info
run_pair trunc trunc.info --ignore-errors corrupt,format
for f in trunc_serial.log trunc_split.log ; do
    if ! grep -E "unexpected end of file: missing 'end_of_record'" $f \
        >/dev/null ; then
        cat $f
        fail trunc "$f does not report the missing 'end_of_record'"
    fi
done

#-----------------------------------------------------------------------
# 10. the scanner:  a file larger than the scanner's read buffer (so that a
#     section straddles two buffers and a buffer ends in mid-line), an
#     'end_of_record' which is not at the start of a line - the reader ignores
#     it, so the scanner has to as well - and comments after the last section
#-----------------------------------------------------------------------
perl ../gen_info.pl big.info 40 8000
if [ 4194304 -ge `wc -c < big.info` ] ; then
    fail big "big.info is not larger than the scanner's read buffer"
fi
run_pair big big.info

awk '{ print ; if ($0 ~ /^FNH:/) print "# not an end_of_record here" }' \
    multi.info > oddities.info
echo '# trailing comment' >> oddities.info
echo '' >> oddities.info
run_pair oddities oddities.info
if [ 0 == `chunk_count oddities_split.log` ] ; then
    fail oddities "file was not split"
fi

#-----------------------------------------------------------------------
# 11. memory constraint:  a chunk costs memory too, so '--memory' throttles the
#     read the same way it throttles any other parallel phase
#-----------------------------------------------------------------------
$COVER $LCOV_TOOL -a multi.info -o mem.info $SPLIT --memory 1 > mem.log 2>&1
if [ 0 != $? ] ; then
    cat mem.log
    fail memory "read with '--memory 1' failed"
fi
if ! grep 'Throttling to ' mem.log >/dev/null ; then
    cat mem.log
    fail memory "'--memory 1' did not throttle the read"
fi
if ! diff identity_xs_serial.info mem.info ; then
    fail memory "throttled read produced different data"
fi

#-----------------------------------------------------------------------
# 12. a chunk which cannot be read at all:  the child's message is the serial
#     message, and the parent says which chunk died
#-----------------------------------------------------------------------
$COVER $LCOV_TOOL -a bad.info -o fatal.info $SERIAL > fatal_serial.log 2>&1
serialStatus=$?
$COVER $LCOV_TOOL -a bad.info -o fatal.info $SPLIT > fatal_split.log 2>&1
splitStatus=$?
if [ 0 == $serialStatus ] || [ $serialStatus != $splitStatus ] ; then
    fail fatal "exit status $splitStatus, expected the serial status" \
        "$serialStatus (and not 0)"
fi
if ! grep -E "\(corrupt\) unable to read trace file 'bad.info'" \
    fatal_split.log >/dev/null ; then
    cat fatal_split.log
    fail fatal "the split read does not report the unreadable file"
fi
if ! grep -E "\(child\) aggregate: 'while reading chunk [0-9]+'" \
    fatal_split.log >/dev/null ; then
    cat fatal_split.log
    fail fatal "the split read does not say which chunk died"
fi
# ..and not the "possibly killed by OS due to out-of-memory" guess:  the child
#   exited, it was not signalled
if grep 'killed by OS' fatal_split.log >/dev/null ; then
    cat fatal_split.log
    fail fatal "an ordinary child exit was reported as a signal"
fi

#-----------------------------------------------------------------------
# 13. '--map-functions' builds its own table rather than a tracefile, so the
#     chunks are merged into that table instead.  The order of the table is not
#     defined (it is a hash), so compare it sorted
#-----------------------------------------------------------------------
$COVER $LCOV_TOOL -a multi.info -o map_serial.txt $SERIAL --map-functions \
    > map_serial.log 2>&1
if [ 0 != $? ] ; then
    cat map_serial.log
    fail map "serial '--map-functions' failed"
fi
$COVER $LCOV_TOOL -a multi.info -o map_split.txt $SPLIT --map-functions \
    > map_split.log 2>&1
if [ 0 != $? ] ; then
    cat map_split.log
    fail map "split '--map-functions' failed"
fi
if [ 0 == `chunk_count map_split.log` ] ; then
    fail map "file was not split"
fi
if ! diff <(sort map_serial.txt) <(sort map_split.txt) ; then
    fail map "split '--map-functions' produced a different table"
fi

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    generate_coverage 'parallel_parse' $LOCAL_COVERAGE 0
fi

exit $STATUS
