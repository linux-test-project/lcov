#!/bin/bash
set +x

# The parallel read of the '.info' files 'lcov -a' is given - part 2 of 2:
#   cases 14 (scattered sections) to 19 (a function whose end line is
#   unknown).
#   See parallel_parse.sh.

source ../../common.tst

clean_cover

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf parallel_parse2.d
    exit 0
fi

WORKDIR=parallel_parse2.d
source ./parallel_parse_common.sh

# Cases 1 to 13 (parallel_parse.sh) run both backends in case 1 and leave
#   LCOV_PURE_PERL unset for everything after it;  so do the same here.
unset LCOV_PURE_PERL

# the inputs and the reference result which the cases here share with the
#   first part:  the 8-section file of case 1 and its serial read, its
#   compressed copy (case 7) and the large file of case 10
perl ../gen_info.pl multi.info 8 40
$COVER $LCOV_TOOL -a multi.info -o identity_xs_serial.info $SERIAL \
    > identity_xs_serial.log 2>&1
if [ 0 != $? ] ; then
    cat identity_xs_serial.log
    fail setup "serial read of multi.info failed"
fi
gzip -c multi.info > multi.info.gz
perl ../gen_info.pl big.info 40 8000

#-----------------------------------------------------------------------
# 14. scattered sections:  one source file appears several times, under
#     different testnames and more than once under the same testname, at
#     irregular places in the file.  All of it still has to go to one child -
#     both so that the counts are summed once and so that the fused filters see
#     the whole file - so the chunk's byte ranges are not contiguous
#-----------------------------------------------------------------------
perl ../gen_info.pl scatter.info 8 40 scatter
run_pair scatter scatter.info
count=`chunk_count scatter_split.log`
if [ "$count" != 8 ] ; then
    fail scatter "split into $count chunks, expected one per source file (8)"
fi
for t in t1 t2 t3 ; do
    if ! grep -x "TN:$t" scatter_split.info >/dev/null ; then
        fail scatter "testcase $t is missing from the merged result"
    fi
done
# ..and again with the filters, which run in the child:  a chunk holds several
#   testcases of the same file, so the child sees the whole file
run_pair scatter_filter scatter.info $FILTERS
count=`grep -c 'Apply filtering' scatter_filter_split.log`
if [ "$count" != 1 ] ; then
    fail scatter_filter "'Apply filtering' appears $count times, expected once"
fi

#-----------------------------------------------------------------------
# 15. profile data:  every phase is reported where it happened.  A serial read
#     reads whole input files, so what reading and merging each of them cost is
#     reported against that file, and the filter step which follows is one
#     whole-job number.  A split read reports all three against the chunk which
#     did them - a chunk is a part of an input, and the chunks holding the rest
#     of it read at the same time, so there is nothing per input file to say -
#     plus the pre-scan, which is per input file either way.
#     And the spreadsheet made from that data, which used to show neither the
#     chunks the read was split into nor - for any run which was divided up at
#     all - the per-input table the read times live in.
#-----------------------------------------------------------------------
$COVER $LCOV_TOOL -a big.info -o prof.info $SERIAL --profile prof_serial.json \
    > prof_serial.log 2>&1
if [ 0 != $? ] ; then
    cat prof_serial.log
    fail profile "serial read with '--profile' failed"
fi
$COVER $LCOV_TOOL -a big.info -o prof.info $SPLIT --profile prof_split.json \
    > prof_split.log 2>&1
if [ 0 != $? ] ; then
    cat prof_split.log
    fail profile "split read with '--profile' failed"
fi
check_profile()
{
    # $1 = profile, $2 = 1 if the file was split.  Print what is wrong, if
    #   anything:  the caller turns any output into a failure
    perl -e 'use JSON::PP;
             my ($f, $split) = @ARGV;
             local $/;
             open(P, "<", $f) or die("cannot read $f: $!\n");
             my $p = JSON::PP->new->decode(<P>);
             print("no total in $f\n") unless exists($p->{total});
             # ..only the split read pre-scans for the record boundaries it
             #   divides the inputs at
             print("scan " . ($split ? "missing from" : "found in") . " $f\n")
                 if ($split xor exists($p->{scan}));
             # ..and only a read of whole input files has anything to say about
             #   what reading and merging one of them cost:  a split read
             #   reports both against the chunk which did them, below
             foreach my $key (qw(parse append)) {
                 print("per-input $key " .
                       ($split ? "found in" : "missing from") . " $f\n")
                     if ($split xor !exists($p->{$key}));
             }
             # Filtering:  a split read has no separate filter step - each chunk
             #   child filters what it read, as it reads it - so what it cost is
             #   reported with the rest of what that chunk cost, and is a part of
             #   it.  An unsplit read filters once, afterwards, over everything
             #   it read, and so reports one number for the whole job.
             if ($split) {
                 print("whole-job filter time in $f\n") if exists($p->{filter});
                 my $nJobs = 0;
                 foreach my $job (sort(grep(/^\d+$/, keys(%$p)))) {
                     my $d = $p->{$job};
                     next unless ("HASH" eq ref($d) && exists($d->{total}));
                     ++$nJobs;
                     # Reading its piece, merging what it read into its own
                     #   total and filtering the result all happened inside this
                     #   chunk, so all three are reported here - and none of
                     #   them can have cost more than the chunk itself did.
                     foreach my $key (qw(parse append filter)) {
                         unless (exists($d->{$key})) {
                             print("no $key time for chunk $job in $f\n");
                             next;
                         }
                         print("chunk $job $key $d->{$key} exceeds its total " .
                               "$d->{total} in $f\n")
                             if ($d->{$key} > $d->{total});
                     }
                 }
                 print("no chunk data in $f\n") unless $nJobs;
             } elsif (!exists($p->{filter})) {
                 print("no whole-job filter time in $f\n");
             } else {
                 print("filter $p->{filter} exceeds total $p->{total} in $f\n")
                     if ($p->{filter} > $p->{total});
             }
             exit(0) if $split;
             # one input, read as a whole:  one per-input read time, and it
             #   cannot exceed what the whole run took
             my $parse = $p->{parse};
             print("no parse time in $f\n"), exit(0)
                 unless ($parse && 1 == scalar(keys(%$parse)));
             my ($t) = values(%$parse);
             print("parse $t exceeds total $p->{total} in $f\n")
                 if ($t > $p->{total});' $1 $2
}
problem=`check_profile prof_serial.json 0`
if [ -n "$problem" ] ; then
    fail profile "serial profile: $problem"
fi
problem=`check_profile prof_split.json 1`
if [ -n "$problem" ] ; then
    fail profile "split profile: $problem"
fi

# ...and the spreadsheet made from those profiles.  The lcov sheet used to show
#   neither the chunks a split read was divided into - it looked only for the
#   'segments' a divided-by-input run has - nor, for any run which was divided
#   up at all, the per-input table the read times themselves live in.  Every
#   sub-table has one shape, so the check is the scheduling test's generic
#   layout checker;  it needs xlsxwriter (spreadsheet.py) but nothing to read
#   the result back.
if ! python3 -c "import xlsxwriter" >/dev/null 2>&1 ; then
    echo "skipping spreadsheet check:  no xlsxwriter module"
else
    LAYOUT=../../scheduling/check_table_layout.py
    INDEX=../../scheduling/check_table_index.py
    COLUMN=../../scheduling/check_table_column.py
    SCALAR=../../scheduling/check_scalar_row.py
    echo $SPREADSHEET_TOOL -o prof.xlsx prof_split.json prof_serial.json
    eval ${PYCOVER} $SPREADSHEET_TOOL -o prof.xlsx prof_split.json \
        prof_serial.json 2>&1 | tee prof_spreadsheet.log
    if [ 0 != ${PIPESTATUS[0]} ] || [ ! -f prof.xlsx ] ; then
        fail profile "spreadsheet generation from the read profiles failed"
    else
        # the split read:  one row per chunk, then the input file and source
        # file tables
        python3 $LAYOUT prof.xlsx prof_split.json chunks info source
        if [ 0 != $? ] ; then
            fail profile "split read spreadsheet layout"
        fi
        # ...and the serial read has those same two tables, and no chunks
        python3 $LAYOUT prof.xlsx prof_serial.json info source
        if [ 0 != $? ] ; then
            fail profile "serial read spreadsheet layout"
        fi
        # Where the filtering is reported follows where it happened.  The split
        # read filtered in its chunk children, so every chunk row says what that
        # cost - and the per-input table says nothing about it, because a source
        # file is filtered once no matter how many inputs mention it.
        python3 $COLUMN prof.xlsx prof_split.json chunks filter
        if [ 0 != $? ] ; then
            fail profile "split read filter time is not reported per chunk"
        fi
        python3 $COLUMN prof.xlsx prof_split.json info -filter
        if [ 0 != $? ] ; then
            fail profile "split read reports filter time per input file"
        fi
        # The read itself follows the same rule.  The chunk children read and
        # merged their own piece, so every chunk row says what each of those
        # cost - and the per-input table is left with the pre-scan alone, since
        # several chunks read the same input at the same time and what one of
        # them spent on it is not what reading that input cost.
        python3 $COLUMN prof.xlsx prof_split.json chunks parse append
        if [ 0 != $? ] ; then
            fail profile "split read time is not reported per chunk"
        fi
        python3 $COLUMN prof.xlsx prof_split.json info scan -parse -append
        if [ 0 != $? ] ; then
            fail profile "split read reports read time per input file"
        fi
        # ...while the serial read read whole input files, so there it is the
        # per-input table which says what reading and merging each of them cost
        python3 $COLUMN prof.xlsx prof_serial.json info parse append
        if [ 0 != $? ] ; then
            fail profile "serial read time is not reported per input file"
        fi
        # ...while the serial read filtered once, after reading and merging
        # everything:  one number for the whole job, on a row of its own
        python3 $SCALAR prof.xlsx prof_serial.json filter
        if [ 0 != $? ] ; then
            fail profile "serial read whole-job filter time"
        fi
        # These are the sheets in the suite long enough to need an index of
        # their tables:  a reader looking for the source file table should not
        # have to scroll past 16 chunks - or 40 source files - to find out it is
        # there.  The checker re-derives whether the sheet needs one, so it fails
        # both if the index is missing and if it is there when it should not be.
        for f in prof_split.json prof_serial.json ; do
            python3 $INDEX prof.xlsx $f index
            if [ 0 != $? ] ; then
                fail profile "$f spreadsheet table index"
            fi
        done
        # a well-formed profile must produce no warning at all - the keys the
        # lcov sheet did not know about used to be reported as unwritable
        if grep -E 'unable to write|not sure what to do with' \
                prof_spreadsheet.log ; then
            fail profile "spreadsheet warning from a well-formed profile"
        fi
    fi
fi

#-----------------------------------------------------------------------
# 16. several inputs:  the work is divided over the whole set rather than one
#     input at a time, so a chunk can hold sections from more than one input -
#     and the sections naming one source file still all go to one child, even
#     when they are in different inputs
#-----------------------------------------------------------------------
# (a) the same 8 source files in two inputs, under different testnames and in
#     opposite orders:  a group spans both inputs, so every chunk reads both
perl ../gen_info.pl cross_a.info 8 40
awk '/^TN:/ { ++n } { s[n] = s[n] $0 "\n" }
     END { for (i = n; i >= 1; --i) printf("%s", s[i]) }' \
    cross_a.info | sed 's/^TN:tmain$/TN:tsecond/' > cross_b.info
if [ `grep -c '^SF:' cross_b.info` != 8 ] ; then
    fail cross "cross_b.info does not have the 8 sections of cross_a.info"
fi
run_multi cross "cross_a.info cross_b.info"
count=`chunk_count cross_split.log`
if [ "$count" != 8 ] ; then
    fail cross "split into $count chunks, expected one per source file (8)"
fi
for t in tmain tsecond ; do
    if ! grep -x "TN:$t" cross_split.info >/dev/null ; then
        fail cross "testcase $t is missing from the merged result"
    fi
done
# ..and the chunks say so:  '--verbose' lists what each of them reads
$COVER $LCOV_TOOL -a cross_a.info -a cross_b.info -o cross_v.info $SPLIT \
    --verbose > cross_v.log 2>&1
if [ 0 != $? ] ; then
    cat cross_v.log
    fail cross "verbose split read of two inputs failed"
fi
count=`grep -c -E '^Chunk [0-9]+: cross_a.info \(1 runs\), cross_b.info \(1 runs\)$' \
    cross_v.log`
if [ "$count" != 8 ] ; then
    cat cross_v.log
    fail cross "$count of 8 chunks read both inputs"
fi
# ..and with the filters, which the children run:  a chunk holds all of a source
#   file's data across the inputs, which is what makes that legal
run_multi cross_filter "cross_a.info cross_b.info" $FILTERS
count=`grep -c 'Apply filtering' cross_filter_split.log`
if [ "$count" != 1 ] ; then
    fail cross_filter "'Apply filtering' appears $count times, expected once"
fi

# (b) one large input and many small ones:  there are more source files than
#     chunks, so the small inputs' files have to share a chunk with each other
#     and with the large input's.  One chunk per worker rather than the usual
#     four, so that there are fewer chunks than groups whatever the machine is
PACKED="--rc parallel_parse_chunks_per_worker=1"
perl ../gen_info.pl pack_big.info 4 2000
SMALL=
for i in 1 2 3 4 5 6 ; do
    perl ../gen_info.pl pack_s$i.info 2 20
    SMALL="$SMALL pack_s$i.info"
done
run_multi pack "pack_big.info $SMALL" $PACKED
$COVER $LCOV_TOOL -a pack_big.info `for f in $SMALL ; do echo -a $f ; done` \
    -o pack_v.info $SPLIT $PACKED --verbose > pack_v.log 2>&1
if [ 0 != $? ] ; then
    cat pack_v.log
    fail pack "verbose split read of many inputs failed"
fi
if ! grep -E '^Chunk [0-9]+:.*runs\).*,.*runs\)' pack_v.log >/dev/null ; then
    cat pack_v.log
    fail pack "no chunk holds sections from more than one input"
fi

# (c) an input which cannot be split costs the whole set its split:  a source
#     file in the compressed input could belong to any group, so the guarantee
#     that one child sees all of a file cannot be kept
run_multi mixed "cross_a.info multi.info.gz"
if [ 0 != `chunk_count mixed_split.log` ] ; then
    fail mixed "the set was split although one input is compressed"
fi

# (d) a bad record in the second input:  the message has to name that input and
#     the line the record is really on
BAD_LINE=`grep -n '^DA:' cross_b.info | tail -1 | cut -d: -f1`
BAD_SECTION=`grep -n '^SF:' cross_b.info | tail -1 | cut -d: -f1`
awk -v n=$BAD_LINE '{ print (NR == n ? "DA:oops" : $0) }' cross_b.info \
    > cross_bad.info
run_multi cross_bad "cross_a.info cross_bad.info" --ignore-errors corrupt,format
for f in cross_bad_serial.log cross_bad_split.log ; do
    if ! grep -E "\"cross_bad.info\":$BAD_LINE: unexpected .info file record 'DA:oops'.* beginning at line $BAD_SECTION" $f >/dev/null ; then
        cat $f
        fail cross_bad \
            "$f does not report line $BAD_LINE of cross_bad.info"
    fi
done

# (e) '--prune-tests' asks which inputs contributed coverage no other input had.
#     A child answers for its own chunk, having seen every input's data for the
#     files in it - so a duplicated input is recognized as redundant, which the
#     one-child-per-input read cannot do when the copies land in different
#     children
cp cross_a.info cross_dup.info
PRUNE="-a cross_a.info -a cross_dup.info -a cross_b.info"
$COVER $LCOV_TOOL $PRUNE -o prune_serial.txt $SERIAL --prune-tests \
    > prune_serial.log 2>&1
if [ 0 != $? ] ; then
    cat prune_serial.log
    fail prune "serial '--prune-tests' failed"
fi
$COVER $LCOV_TOOL $PRUNE -o prune_split.txt $SPLIT --prune-tests \
    > prune_split.log 2>&1
if [ 0 != $? ] ; then
    cat prune_split.log
    fail prune "split '--prune-tests' failed"
fi
if [ 0 == `chunk_count prune_split.log` ] ; then
    fail prune "the set was not split"
fi
if ! diff prune_serial.txt prune_split.txt ; then
    fail prune "split '--prune-tests' retained a different set of inputs"
fi
if grep -x 'cross_dup.info' prune_split.txt >/dev/null ; then
    cat prune_split.txt
    fail prune "the duplicated input was reported as effective"
fi

# (f) nothing survives:  exclude every source file, so no chunk returns any
#     data.  A child cannot tell "my chunk is empty" from "the input is empty",
#     so the parent makes the check once, for the whole set - and then has to
#     name every input, as the serial read does, rather than just the first
run_multi excl "cross_a.info cross_b.info" --exclude '*' --ignore-errors empty
if [ 0 == `chunk_count excl_split.log` ] ; then
    fail excl "the set was not split"
fi
for f in cross_a.info cross_b.info ; do
    if ! grep -E "\(empty\) no valid records found in tracefile $f" \
        excl_split.log >/dev/null ; then
        cat excl_split.log
        fail excl "the split read does not report $f as empty"
    fi
done

#-----------------------------------------------------------------------
# 17. two spellings of one source file name.  The partitioner groups sections
#     by source file, and what it groups by has to be the name the READER ends
#     up using:  the reader strips trailing whitespace from the record, then
#     normalizes the directory separator, then applies '--substitute'.  A name
#     which two of the sections spell differently and which is one source file
#     after that is one atom of work, and a chunk which holds part of a source
#     file breaks all three of the things the grouping buys - the parent's merge
#     is no longer free, '--map-functions' lists the input once per child which
#     saw the function, '--prune-tests' calls two copies of the same data
#     'effective', and the fused filters each see a partial file
#-----------------------------------------------------------------------
# (a) '--substitute':  aggregating captures made in different build
#     directories, which is what the option is for.  Every section appears
#     twice, under two directory names which the substitution removes
sed -e "s#^SF:$PWD/#SF:$PWD/b1/#" multi.info  > subst.info
sed -e "s#^SF:$PWD/#SF:$PWD/b2/#" multi.info >> subst.info
SUBST="-a subst.info --substitute s#/b[12]/#/#"
$COVER $LCOV_TOOL $SUBST -o subst_serial.txt $SERIAL --map-functions \
    > subst_serial.log 2>&1
if [ 0 != $? ] ; then
    cat subst_serial.log
    fail subst "serial read of the substituted names failed"
fi
$COVER $LCOV_TOOL $SUBST -o subst_split.txt $SPLIT --map-functions \
    > subst_split.log 2>&1
if [ 0 != $? ] ; then
    cat subst_split.log
    fail subst "split read of the substituted names failed"
fi
if [ 0 == `chunk_count subst_split.log` ] ; then
    fail subst "the input was not split"
fi
if ! diff <(sort subst_serial.txt) <(sort subst_split.txt) ; then
    fail subst "split read produced a different function table"
fi
# each function is in the one input, so it must be listed against it once:  the
#   indented lines of the table are its input names
count=`grep -c '^  ' subst_split.txt`
functions=`grep -c '^[^ ]' subst_split.txt`
if [ "$count" != "$functions" ] ; then
    cat subst_split.txt
    fail subst "$count input names for $functions functions - expected one each"
fi

# (b) a CRLF input beside the same data written with LF.  No option is needed
#     for this one:  "SF:foo.c\r" and 'SF:foo.c' are one source file to the
#     reader.  '--prune-tests' is the assertion, because it is exactly the
#     question "did any other input already have this data?"
sed -e 's/$/\r/' multi.info > crlf.info
CRLF="-a crlf.info -a multi.info"
$COVER $LCOV_TOOL $CRLF -o crlf_serial.txt $SERIAL --prune-tests \
    > crlf_serial.log 2>&1
if [ 0 != $? ] ; then
    cat crlf_serial.log
    fail crlf "serial read of the CRLF input failed"
fi
$COVER $LCOV_TOOL $CRLF -o crlf_split.txt $SPLIT --prune-tests \
    > crlf_split.log 2>&1
if [ 0 != $? ] ; then
    cat crlf_split.log
    fail crlf "split read of the CRLF input failed"
fi
if [ 0 == `chunk_count crlf_split.log` ] ; then
    fail crlf "the set was not split"
fi
for f in crlf_serial crlf_split ; do
    if ! grep -x 'Pruned result: retained 1 of 2 files' ${f}.log >/dev/null ; then
        cat ${f}.log
        fail crlf "$f does not report one of the two inputs as redundant"
    fi
done
if ! diff crlf_serial.txt crlf_split.txt ; then
    fail crlf "split read retained a different set of inputs"
fi

# (c) '--source-directory' is the third transformation the reader applies, and
#     the partitioner does not apply it:  finding the file would cost a stat per
#     section and would consume the state the reader's own 'unused source
#     directory' report is built from.  So the set is not split at all when a
#     source directory search could rename a file - including under
#     LCOV_FORCE_PARALLEL, which overrides the size threshold and not this
mkdir -p srcdir
$COVER $LCOV_TOOL -a multi.info -o srcdir.info $SPLIT \
    --source-directory srcdir --ignore-errors unused > srcdir.log 2>&1
if [ 0 != $? ] ; then
    cat srcdir.log
    fail srcdir "read with '--source-directory' failed"
fi
if [ 0 != `chunk_count srcdir.log` ] ; then
    cat srcdir.log
    fail srcdir "the input was split despite '--source-directory'"
fi
if ! diff identity_xs_serial.info srcdir.info ; then
    fail srcdir "unsplit read produced different data"
fi

#-----------------------------------------------------------------------
# 18. a message which the SEPARATE filter pass produces.  That pass runs after
#     the read, in the parent, and reports what the filters find in the data -
#     here an out-of-range line, which needs the source file to be recognized
#     at all.
#     Deferred (warn-once) messages are parked and handed back to the parent by
#     whoever forked the process which parked them, so only a child may defer:
#     a message the parent parks has no-one to unpark it.  The parent used to
#     start deferring as soon as it forked anything - which the read above just
#     did - so this message was neither printed nor counted, and the run
#     reported success.
#     Two inputs, so that the read forks a segment for each of them, and no
#     LCOV_FORCE_PARALLEL, because that makes the filter pass chunk:  the
#     message would then come back from a child, which is the arm that always
#     worked.
#-----------------------------------------------------------------------
perl ../gen_info.pl range.info 2 20
perl ../gen_info.pl range2.info 2 20
awk 'BEGIN { done = 0 }
     /^SF:/ && !done { print ; print "DA:100000,1" ; done = 1 ; next }
     { print }' range.info > range_bad.info
RANGE="-a range_bad.info -a range2.info --parallel 2 --filter line"
env -u LCOV_FORCE_PARALLEL $COVER $LCOV_TOOL $RANGE -o range_err.info \
    > range_err.log 2>&1
if [ 0 == $? ] ; then
    cat range_err.log
    fail range "out-of-range line in the parent's own data did not fail the run"
fi
if ! grep -E "ERROR: \(range\) unknown line '100000' in .*range_f0.c" \
    range_err.log > /dev/null ; then
    cat range_err.log
    fail range "the out-of-range line was not reported"
fi
# ..and when it is ignored it is still counted:  "no messages were reported" is
#   what a dropped message looks like
env -u LCOV_FORCE_PARALLEL $COVER $LCOV_TOOL $RANGE -o range_ign.info \
    --ignore-errors range > range_ign.log 2>&1
if [ 0 != $? ] ; then
    cat range_ign.log
    fail range_ign "run with '--ignore-errors range' failed"
fi
if ! grep -E "WARNING: \(range\) unknown line '100000'" range_ign.log \
    > /dev/null ; then
    cat range_ign.log
    fail range_ign "the ignored out-of-range line was not reported"
fi
if ! grep -x '    range: 1' range_ign.log > /dev/null ; then
    cat range_ign.log
    fail range_ign "the message summary does not count the ignored message"
fi
# the same data with the filter pass chunked:  the child's message is deferred,
#   handed back, and reported exactly once
LCOV_FORCE_PARALLEL=1 $COVER $LCOV_TOOL $RANGE -o range_par.info \
    --ignore-errors range > range_par.log 2>&1
if [ 0 != $? ] ; then
    cat range_par.log
    fail range_par "forced-parallel run with '--ignore-errors range' failed"
fi
count=`grep -c "WARNING: (range) unknown line '100000'" range_par.log`
if [ "$count" != 1 ] ; then
    cat range_par.log
    fail range_par "reported the out-of-range line $count times, expected once"
fi

#-----------------------------------------------------------------------
# 19. a function whose end line is unknown, in a run where the filters changed
#     nothing.  Whether the tracefile holds such a function is a property of
#     the run, not of a file the filters happened to rewrite - and the case in
#     which the user most needs to be told is exactly the one where nothing was
#     excluded, so nothing was modified, and there is no file update to hang
#     the message on.  It used to be reported from the update, so an
#     '--erase-functions' pattern which matched nothing silenced it.
#     The sources are python:  end lines are derived for c/java/perl, and a
#     derived end line is reported by the deriving code instead.
#-----------------------------------------------------------------------
for f in a b ; do
    cat > noend_$f.py <<'EOF'
def alpha():
    return 1

def beta():
    return 2
EOF
done
rm -f noend.info
for f in a b ; do
    cat >> noend.info <<EOF
TN:tpy
SF:$PWD/noend_$f.py
FN:1,alpha
FNDA:3,alpha
FN:4,beta
FNDA:1,beta
FNF:2
FNH:2
DA:1,3
DA:2,3
DA:4,1
DA:5,1
LF:4
LH:4
end_of_record
EOF
done
NOEND="-a noend.info --erase-functions nomatch --ignore-errors unused"
NOEND_MSG='Function begin/end line exclusions not supported'
# the pattern matches nothing, so no file is modified..
env -u LCOV_FORCE_PARALLEL $COVER $LCOV_TOOL $NOEND -o noend_serial.info \
    > noend_serial.log 2>&1
if [ 0 != $? ] ; then
    cat noend_serial.log
    fail noend "run over data with no function end lines failed"
fi
if ! grep -F 'Omitted 0 total functions matching' noend_serial.log \
    > /dev/null ; then
    cat noend_serial.log
    fail noend "the '--erase-functions' pattern removed something"
fi
# ..and the message is reported once, and counted
count=`grep -c "$NOEND_MSG" noend_serial.log`
if [ "$count" != 1 ] ; then
    cat noend_serial.log
    fail noend "reported the unknown end line $count times, expected once"
fi
if ! grep -x '    unsupported: 1' noend_serial.log > /dev/null ; then
    cat noend_serial.log
    fail noend "the message summary does not count the unsupported message"
fi
# the same, with the filter pass chunked:  the flag comes back inside each
#   child's payload, and the parent reports it once for the whole run
LCOV_FORCE_PARALLEL=1 $COVER $LCOV_TOOL $NOEND -o noend_par.info \
    --parallel 4 --rc parallel_parse_min_lines=0 > noend_par.log 2>&1
if [ 0 != $? ] ; then
    cat noend_par.log
    fail noend_par "chunked filter run over data with no end lines failed"
fi
if ! grep '^Filter: chunkSize' noend_par.log > /dev/null ; then
    cat noend_par.log
    fail noend_par "the filter pass did not chunk"
fi
count=`grep -c "$NOEND_MSG" noend_par.log`
if [ "$count" != 1 ] ; then
    cat noend_par.log
    fail noend_par "reported the unknown end line $count times, expected once"
fi
if ! diff noend_serial.info noend_par.info ; then
    fail noend_par "chunked filter pass produced different data"
fi

if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ]; then
    # '1':  case 15 runs spreadsheet.py, so there is python coverage too
    generate_coverage 'parallel_parse2' $LOCAL_COVERAGE 1
fi

exit $STATUS
