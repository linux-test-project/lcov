# Sourced by each part of the parallel-parse test (parallel_parse.sh,
#   parallel_parse2.sh), with WORKDIR set to that part's own working
#   directory:  the helpers every part uses.  See parallel_parse.sh for what
#   the test is about.

rm -rf $WORKDIR
mkdir $WORKDIR
cd $WORKDIR || exit 1

if [ 'x' == "x$LCOV_TOOL" ] ; then
    LCOV_TOOL=${LCOV_HOME}/bin/lcov
fi

STATUS=0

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

# read the file serially:  the reference for every case
SERIAL="--parallel 1 --rc parallel_parse_min_lines=0"
# ..and read it in parallel.  These inputs are small, so lower both thresholds:
#   'parallel_parse_min_lines' to make the file "large", and
#   'dedicate_segment_line_estimate' because it also bounds the chunk count.
SPLIT="--parallel 4 --rc parallel_parse_min_lines=1 \
       --rc dedicate_segment_line_estimate=10"

norm_log()
{
    # The chunk count is expected to differ (the serial read does not print it)
    #   and the children finish in whatever order they finish in, so sort.
    # A message from a child never carries the "(use --ignore-errors ..)" hint
    #   - see '$lcovutil::in_child_process' in 'lcovutil::ignorable_error':
    #   several children would each print it, and each one counts occurrences
    #   only within itself.  The same is true of the existing one-child-per-
    #   input-file read, so drop the hint rather than treat it as a difference.
    # 'Merging <input>..N remaining' counts the inputs down within whichever
    #   process is reading them, so with more than one input its text depends on
    #   how the work was divided - as it already did for the one-child-per-input
    #   read.  The chunk children do not print it at all.
    # 'Filter: chunkSize .. nChunks ..' announces the chunking of the SEPARATE
    #   filter pass, which only the unsplit read has - a split read filters in
    #   the read children and never gets there.  With '--parallel 1' that pass
    #   normally says nothing, but 'LCOV_FORCE_PARALLEL' makes it chunk and
    #   announce anyway, so the line has to be dropped rather than compared.
    # 'Devel::Cover: ..' is the coverage harness talking about itself, not lcov:
    #   under '--coverage' it writes to the same stderr, and it says things which
    #   depend on the state of its database rather than on the run - "Deleting
    #   old coverage for changed file .." on the first run after a source file
    #   changed, and nothing on the next.  Whichever of the two runs happens to
    #   be first would then differ from the other.
    grep -v -E 'in [0-9]+ chunk|^Removing temporary directories' $1 |
        grep -v -E '^	\(use "|^Merging .* remaining|^Using [0-9]+ segment' |
        grep -v -E '^Filter: chunkSize|^Devel::Cover: ' |
        sort
}

chunk_count()
{
    # how many pieces the file was split into, 0 if it was not split
    local n
    n=`grep -oE 'in [0-9]+ chunks' $1 | grep -oE '[0-9]+'`
    echo ${n:-0}
}

run_multi()
{
    # $1 = scenario label, $2 = the input tracefiles, space separated, $3.. =
    #   extra lcov arguments.
    # Read the inputs both ways and require the same result.  Both runs write to
    #   the same output name, so that the log text can be compared directly.
    local label=$1 inputs=$2
    shift 2
    local args= f
    for f in $inputs ; do
        args="$args -a $f"
    done
    rm -f out.info
    echo "$LCOV_TOOL $args -o out.info $SERIAL $@"
    $COVER $LCOV_TOOL $args -o out.info $SERIAL "$@" \
        > ${label}_serial.log 2>&1
    local serialStatus=$?
    if [ -f out.info ] ; then
        mv out.info ${label}_serial.info
    fi
    echo "$LCOV_TOOL $args -o out.info $SPLIT $@"
    $COVER $LCOV_TOOL $args -o out.info $SPLIT "$@" \
        > ${label}_split.log 2>&1
    local splitStatus=$?
    if [ -f out.info ] ; then
        mv out.info ${label}_split.info
    fi

    if [ $serialStatus != $splitStatus ] ; then
        fail $label "exit status $splitStatus, expected $serialStatus"
    fi
    if [ -f ${label}_serial.info ] || [ -f ${label}_split.info ] ; then
        if ! diff ${label}_serial.info ${label}_split.info ; then
            fail $label "split read produced different data"
        fi
    fi
    if ! diff <(norm_log ${label}_serial.log) \
              <(norm_log ${label}_split.log) ; then
        fail $label "split read produced different messages"
    fi
}

run_pair()
{
    # $1 = scenario label, $2 = input tracefile, $3.. = extra lcov arguments
    local label=$1 input=$2
    shift 2
    run_multi $label "$input" "$@"
}

# the filters which the filter fusion cases (8, 14 and 16) run
FILTERS="--filter line,function,branch,trivial,brace,blank \
         --ignore-errors usage,usage"
