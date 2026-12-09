# ============================================================================
# setup_common.sh -- shared setup for the split lcov format tests:  various
#   errors in .info data.
#
# The test was split into part1.sh .. part3.sh so that its lcov runs - the
#   whole cost - run as three tests in parallel:  the single script came
#   close to the harness timeout on a slow node, under coverage.
#   part1: the format/negative/excessive checks on format.info, count
#          canonicalization (XS vs pure Perl), and what the diagnostics say
#   part2: section structure
#   part3: records of a cover type which is turned off, and the skipped-
#          record notes
#
# This file is *sourced* by each part after it has sourced ../../common.tst.
#   It creates and cd's into the part's private working directory - so that
#   the parts cannot collide on their fixed file names - and copies in the
#   checked-in format.info.
#
# Callers set WORKDIR (e.g. WORKDIR=part1.d) before sourcing.
# ============================================================================

if [ -z "$WORKDIR" ] ; then
    echo "setup_common.sh: WORKDIR not set" >&2
    exit 1
fi


LCOV_OPTS="--branch $PARALLEL $PROFILE"
# gcc/4.8.5 (and possibly other old versions) generate inconsistent line/function data
IFS='.' read -r -a VER <<< `${CC} -dumpversion`
if [ "${VER[0]}" -lt 5 ] ; then
    IGNORE="--ignore inconsistent"
    # and filter exception branches to avoid spurious differences for old compiler
    FILTER='--filter branch'
fi

rm -rf $WORKDIR
mkdir -p $WORKDIR
cp format.info $WORKDIR/
cd $WORKDIR || exit 1

clean_cover

if ! type ${CXX} >/dev/null 2>&1 ; then
        echo "Missing tool: ${CXX}" >&2
        exit 2
fi
