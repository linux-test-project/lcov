#!/bin/bash
set +x

# ============================================================================
# part1 of the geninfo option tests (see setup_common.sh).
# Covers: '--gcov-tool' with arguments, an invalid '--test-name', the
#   '--compat' modes, '-o -', no '-o' (one .info per data file), 'sort_input',
#   a percentage 'geninfo_chunk_size', the 'geninfo_interval_update' progress
#   report, and gcov's own output echoed with '-v -v'
# ============================================================================

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    rm -rf part1.d
    exit 0
fi

WORKDIR=part1.d
source ./setup_common.sh

build_fixture src 10

#-----------------------------------------------------------------------
# '--gcov-tool' given more than once:  the tool, then arguments for it.  An
#   argument with whitespace in it is quoted, because the capabilities query
#   goes through the shell.  The wrapper drops that argument again and runs
#   the real gcov - geninfo asks a bare 'tool --version' for the version, so
#   that query has nothing to drop
#-----------------------------------------------------------------------
cat > wrap.sh <<EOF
#!/bin/bash
[ "\$1" != '--version' ] && shift
exec ${GCOV:-gcov} "\$@"
EOF
chmod +x wrap.sh

echo "*** --gcov-tool with an argument which contains whitespace"
$GENINFO src/f0.gcda -o tool.info --gcov-tool ./wrap.sh \
    --gcov-tool 'with space' > tool.log 2>&1
expect_status tool $? 0
expect_file tool tool.info

#-----------------------------------------------------------------------
# a test name with characters which are not allowed in one
#-----------------------------------------------------------------------
echo "*** --test-name with invalid characters"
$GENINFO src/f0.gcda -o tn.info --test-name 'my-test.1' > tn.log 2>&1
expect_status tn $? 0
expect_msg tn tn.log 'WARNING: \(format\) invalid characters removed from testname'
expect_msg tn tn.info '^TN:my_test_1$'

#-----------------------------------------------------------------------
# '--compat':  a mode with no value is turned on, 'off' turns one off, and
#   'auto' for a mode which is detected later says so
#-----------------------------------------------------------------------
for c in libtool:'Enabling compatibility mode .libtool.' \
         libtool=off:'Disabling compatibility mode .libtool.' \
         split_crc=auto:'Using delayed auto-detection for compatibility mode .split_crc.' ; do
    mode=${c%%:*}
    msg=${c#*:}
    label=compat_${mode/=/_}
    echo "*** --compat $mode"
    $GENINFO src/f0.gcda -o $label.info --compat $mode > $label.log 2>&1
    expect_status $label $? 0
    expect_msg $label $label.log "$msg"
    expect_file $label $label.info
done

#-----------------------------------------------------------------------
# '-o -':  the data goes to stdout, so the messages go to stderr instead
#-----------------------------------------------------------------------
echo "*** -o -"
$GENINFO src/f0.gcda -o - > stdout.info 2> stdout.log
expect_status stdout $? 0
expect_file stdout stdout.info
expect_msg stdout stdout.log 'Finished processing 1 GCDA file'
reject_msg stdout stdout.info 'Finished processing'

#-----------------------------------------------------------------------
# no '-o':  one .info file per data file, next to it
#-----------------------------------------------------------------------
echo "*** no -o"
mkdir -p noout
cp src/f1.c src/f1.gcda src/f1.gcno src/f2.c src/f2.gcda src/f2.gcno noout/
$GENINFO noout > noout.log 2>&1
expect_status noout $? 0
expect_file noout noout/f1.gcda.info
expect_file noout noout/f2.gcda.info

#-----------------------------------------------------------------------
# 'sort_input', with a chunk size which is a percentage of the file count:
#   the 11 data files in chunks of 50% - 5 each - make 3 chunks
#-----------------------------------------------------------------------
echo "*** sort_input and geninfo_chunk_size=50%"
$GENINFO src -o sorted.info --parallel 2 --rc sort_input=1 \
    --rc geninfo_chunk_size=50% > sorted.log 2>&1
expect_status sorted $? 0
expect_msg sorted sorted.log 'using: chunkSize: 5, nchunks:3'
expect_file sorted sorted.info

#-----------------------------------------------------------------------
# the progress report:  every 10% of the 11 files - so after each one - in
#   chunks of one file.  '-v' adds what each interval found
#-----------------------------------------------------------------------
echo "*** geninfo_interval_update"
$GENINFO src -o interval.info --parallel 4 --rc geninfo_chunk_size=1 \
    --rc geninfo_interval_update=10 -v > interval.log 2>&1
expect_status interval $? 0
expect_msg interval interval.log 'using: chunkSize: 1, nchunks:11, intervalLength:1'
expect_msg interval interval.log 'elapsed:[0-9.]+m: remaining:[0-9]+ files'
expect_msg interval interval.log 'added files:1 ln:[0-9]+ br:[0-9]+ fn:[0-9]+'
expect_file interval interval.info

#-----------------------------------------------------------------------
# '-v -v' echoes what gcov wrote to stdout, with the name of the temporary
#   copy it ran on replaced by the original.  '--preserve' makes gcov write a
#   file rather than to stdout - so that what it says is all that is there
#-----------------------------------------------------------------------
echo "*** -v -v echoes gcov's output"
mkdir -p tmpdir
$GENINFO src/f3.gcda -o verbose.info -v -v --preserve --tempdir `pwd`/tmpdir \
    > verbose.log 2>&1
expect_status verbose $? 0
expect_msg verbose verbose.log '^stdout:'
expect_file verbose verbose.info

finish geninfo_opts_part1
