# ============================================================================
# setup_common.sh -- shared setup for the split html2lcov tests.
#
# The test was split into part1.sh .. part5.sh so that its tool runs - the
#   whole cost - run as five tests in parallel:  the single script came close
#   to the harness timeout on a slow node, under coverage.  The scenarios
#   (numbered as below) are divided:
#     part1  1, 8, 1c, 2, 3, 14, --help/bad option
#     part2  4, 5, 6, 6b, 9, 7, 10, 10b, 11, 12, 12b
#     part3  13, 15, 16, 17, 18, 19, 20, 21, 22, 27, 30
#     part4  23, 24, 28, 29
#     part5  25, 26
#   Scenarios which use what another one made are in the same part.
#
# This file is *sourced* by each part after it has sourced ../common.tst.  It
#   creates and cd's into the part's private working directory - so that the
#   parts cannot collide on their fixed file names - then builds and runs the
#   test program, captures cov.info, saves the report 'rpt', and writes the
#   modified source trees 'src2' and 'more' which several scenarios diff
#   against.
#
# Callers set WORKDIR (e.g. WORKDIR=part1.d) before sourcing.
#
# Exercise the html2lcov tool, which screen-scrapes a genhtml-generated HTML
# report to recover (a) the saved .info coverage data and (b) the embedded
# source, then diffs that source against a --source-directory.  Scenarios:
#   1.  round-trip: geninfo -> genhtml --save -> html2lcov; recovered .info
#       matches the original DA records.
#   2.  report built WITHOUT --save => error (no .info in the report).
#   3.  source directory with no matching file => error.
#   4.  a file added under --source-directory is classified 'added'.
#   5.  a file removed from --source-directory is classified 'removed'.
#   6.  a changed file is classified 'changed' with +/- counts and a udiff.
#   7.  a whitespace-only / tab-vs-space change is classified 'unchanged'
#       (validates the 'diff -b' handling:  a tab and a run of spaces compare
#       equal, so no tab expansion is needed).
#   8.  --profile produces JSON; the JSON is consumable by spreadsheet.py.
#   9.  the udiff is valid 'diff -u' and is consumed by 'genhtml --diff';
#       udiff goes to stdout when -o is omitted.
#   10b. --include/--exclude are applied before a page is scraped:  the
#       excluded page is not in the profile's 'source' (scrape) timings, and an
#       --include matching nothing is not 'no source recovered'.
#   10. multiple --source-directory roots resolve by relative path; --exclude
#       affects file selection.
#   11. shared writer/reader contract: genhtml --save with a baseline writes
#       'current_'/'baseline_' prefixed files that html2lcov still locates.
#   12. report saved WITHOUT source pages (genhtml --no-sourceview): .info is
#       present but no source is scrapable => ERROR_SOURCE (ignorable).
#   13. index.html coverFile row missing its 'title=' attribute: fall back to
#       deriving the source path from the .gcov.html name relative to the root.
#   14. usage-error diagnostics (no report dir; a non-directory arg; no saved
#       .info in any report dir); '--ignore usage' downgrades them to warnings.
#   15. the underlying 'diff' invocation fails (exit status > 1) => reported and
#       fatal (a stub 'diff' that always exits 2 is shadowed onto PATH).
#   16. --current-file whitelist restricts the udiff to named SF: files;
#       multi-value + comma-separated option handling; abs + rel path match.
#   17. --current-file SF: path not on disk => ignorable ERROR_SOURCE; when
#       ignored the file is dropped from the udiff and the aggregated .info.
#   18. --current-file path-mismatch (shared basename) => ignorable warning.
#   19. --current-file validation: missing=fatal, empty=ERROR_EMPTY, no-SF=fatal.
#   20. a recovered source page with a non-contiguous (missing) line number is
#       back-filled with a blank line (gap-line handling).
#   21. --current-file whitelist + --exclude:  an 'added' whitelisted file that
#       matches an exclude pattern is skipped (not added).
#   22. source-text extraction with an in-source ' : ' (a C ternary 'a ? b : c')
#       must anchor on the count-column separator, not the last ' : ' on the
#       row, so identical source round-trips as 'unchanged' (regression).
#   23. the udiff feeds 'genhtml --diff-file/--baseline-file' for a file with a
#       DELETED line (the coverage.sh differential-report workflow):  both diff
#       headers must name the SAME path (equal to the .info 'SF:' record), or
#       genhtml cannot recover the deleted baseline line and dies with
#       "missing baseline line" (regression).
#   24. no-common-root fallback:  a report whose recovered source paths share no
#       common leading directory (here 'mr1/one.c' and 'mr2/two.c') makes
#       common_root() return undef, so files are keyed by their full recovered
#       path rather than a report-root-relative path.  Classification and the
#       udiff/.info paths must still be correct.
#   25. parallel scrape + diff:  a report with enough source files to be split
#       into more than one chunk is scraped and diffed in child processes, with
#       the chunks balanced by the size of the HTML pages they have to scrape.
#       The .info, .rpt and .udiff outputs must be byte-identical to the same
#       run with '--parallel 1' (which does the work in this process and forks
#       nothing).
#   26. ..and the failure arms of that fork/join loop:  a child which the OS
#       kills, a child which leaves no serialized data, a child which cannot
#       store what it computed, and a fork() which fails.  In every case the
#       chunk is requeued and the run produces exactly what the un-injected run
#       produced (see tests/lcov/parallel_fail for the injection mechanism).
#       Also a child which dumps its data and then exits non-zero (an error;
#       with '--ignore child' the data is still merged), and a memory throttle
#       forced to wait for a running child (LCOV_FORCE_THROTTLE_WAIT).
#   27. 'diff' killed by a signal (as opposed to scenario 15, where it exits
#       with an error status):  a signalled child's exit field is zero, so this
#       has to be recognised from the signal number or it reads as success and
#       every file compares equal.
#   28. a report file whose current version is found under a name which is not
#       its report-relative path - here via '--substitute'.  It has already been
#       compared against the report, so the walk for new files must not offer it
#       a second time as an 'added' file.
#   29. a report whose recovered source paths share only the filesystem root
#       (one under the test directory, one under /tmp).  'splitdir' of an
#       absolute path yields a leading empty component, so the two paths do have
#       a common component - which is not a common root.
#   30. '-o' with a dot in a directory component and none in the file name:
#       only the file name's extension may be stripped to make the output base.
# ============================================================================

if [ -z "$WORKDIR" ] ; then
    echo "setup_common.sh: WORKDIR not set" >&2
    exit 1
fi

rm -rf $WORKDIR
mkdir -p $WORKDIR
cd $WORKDIR || exit 1

clean_cover

if ! type ${CC} >/dev/null 2>&1 ; then
    echo "Missing tool: ${CC}" >&2
    exit 2
fi

if [ 'x' == "x$GENHTML_TOOL" ] ; then
    GENHTML_TOOL=${LCOV_HOME}/bin/genhtml
    LCOV_TOOL=${LCOV_HOME}/bin/lcov
    GENINFO_TOOL=${LCOV_HOME}/bin/geninfo
    HTML2LCOV_TOOL=${LCOV_HOME}/bin/html2lcov
fi

STATUS=0
fail() {
    echo "ERROR: $1"
    STATUS=1
    if [ $KEEP_GOING == 0 ] ; then
        exit 1
    fi
}

# a source tree with a subdirectory, so relative-path matching is exercised
mkdir -p src/sub
cat > src/a.c <<'EOF'
int gg(int x);
int fa(int x){ if (x > 0) return 1; return 0; }
int main(){ return fa(1) + gg(1); }
EOF
cat > src/sub/b.c <<'EOF'
int fb(int x){ if (x > 1) return 2; return 0; }
EOF
# a multi-line file whose modified copy (src2/big.c below) changes only
#   interior lines, leaving a common prefix, a common suffix, AND a matching
#   context line inside the differing window.  This exercises html2lcov's
#   'diff -b -u' hunk generation on a real multi-line change:  an interior
#   context line sitting between two changed regions, which must appear as a
#   leading-space line inside the '@@' hunk.
cat > src/big.c <<'EOF'
int gg(int x){
    int r = 0;
    if (x > 0)
        r = 1;
    else
        r = 2;
    return r;
}
EOF

${CC} --coverage -c src/a.c src/sub/b.c src/big.c
${CC} --coverage a.o b.o big.o -o a.out
./a.out

# capture coverage into an .info that references the real source paths
$COVER $GENINFO_TOOL . --parallel 0 -o cov.info --ignore empty,unused 2>&1 |
    tee geninfo.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "geninfo capture failed"
fi

#-----------------------------------------------------------------------
# build a saved HTML report (scenario 1/9/11 setup)
#-----------------------------------------------------------------------
$COVER $GENHTML_TOOL cov.info -o rpt --save \
    --ignore empty,inconsistent,unused 2>&1 | tee genhtml_save.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail "genhtml --save failed"
fi
# genhtml --save (no baseline) writes the .info with no prefix
if [ ! -f rpt/cov.info ] ; then
    fail "genhtml --save did not deposit cov.info in the report"
fi

#-----------------------------------------------------------------------
# the modified source trees:  src2 for scenarios 4/5/6/9 and most of those
#   which need real changes, 'more' for scenarios 7 and 10
#-----------------------------------------------------------------------
mkdir -p src2
cat > src2/a.c <<'EOF'
int gg(int x);
int fa(int x){ if (x >= 0) return 1; return 0; }
int main(){ return fa(2) + gg(1); }
EOF
cat > src2/c.c <<'EOF'
int fc(void){ return 42; }
EOF
# a non-source file in the source directory must be ignored (not classified as
#   'added') -- exercises the source-extension filter's reject path.
cat > src2/README.txt <<'EOF'
This is documentation, not source code.
EOF
# big.c with only interior lines changed:  the first line (common prefix) and
#   the last two lines (common suffix) are unchanged, and lines 3-5 in the
#   middle still match -- so the differing window has an interior context line.
#   This drives the 'diff -b -u' hunk generation (interior context inside a
#   single @@ hunk).
cat > src2/big.c <<'EOF'
int gg(int x){
    int r = 5;
    if (x > 0)
        r = 1;
    else
        r = 3;
    return r;
}
EOF
# note: src2 has no sub/b.c -> b.c must be 'removed'

mkdir -p more
# vary only INTERIOR whitespace:  an interior tab and extra interior spaces,
#   but the same (absent) leading indentation as the original.  'diff -b'
#   ignores changes in the amount of interior whitespace, so this is
#   'unchanged';  note that adding LEADING whitespace where there was none is a
#   real change under 'diff -b' (none is not "one or more"), so we must not do
#   that here.  The interior tab additionally confirms that 'diff -b' treats a
#   tab and a run of spaces as equal amounts of whitespace (so no tab expansion
#   is needed).
printf 'int gg(int x);\nint\tfa(int x){ if (x > 0)  return 1;   return 0; }\nint main(){ return fa(1) + gg(1); }\n' \
    > more/a.c
mkdir -p more/sub
cp src/sub/b.c more/sub/b.c
cp src/big.c more/big.c
