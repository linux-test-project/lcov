#!/usr/bin/env bash
set +x

# ============================================================================
# Which language a source file is taken to be written in, which is decided by
#   its extension.  Several filters apply only to C/C++ - the close-brace
#   filter used here among them - so the answer decides whether they run.
#
# The extension list is a literal alternation, and it was matched literally
#   even when the user said that names are not case sensitive:  on a
#   filesystem which does not distinguish them, 'FOO.CPP' and 'foo.cpp' are one
#   file, and only one of the two spellings was C++.
#
# The cases:
#   1. a lower-case extension:  filtered (the control)
#   2. the same extension in upper case:  not filtered, since names are case
#      sensitive by default and the list does not contain that spelling
#   3. the same file with '--rc case_insensitive=1':  filtered
#
# A file whose extension is in no list - a script in 'bin/' - was in no
#   language, so it was not filtered at all:  its exclusion markers were
#   ignored.  It is now Perl or Python if its '#!' line says so - looked up
#   only when a filter which reads the source is enabled.
#   4. scripts with no extension, '--filter region':  the region is excluded
#      for '#!' lines which name perl or python - directly or via 'env' - and
#      kept for any other interpreter, for no '#!' line, and for a file which
#      is empty, unreadable or missing
#   5. the same perl script with only a filter which does not read the
#      source:  the file is not looked at, and the region is kept
#   6. genhtml, '--filter region':  the region is not in the report
#   7. as 4, with the parallel (forked) code paths forced
#   8. '--omit-lines' with no '--filter':  it reads the source, so the perl
#      script's line which matches it is removed
#   9. relative names and '--source-directory':  a script found there is
#      looked at, a name found nowhere is not
# ============================================================================

source ../../common.tst

# $LCOV_TOOL is set by the test Makefile;  fall back to the tool in $LCOV_HOME
# when this script is run standalone (notably ./language.sh --coverage)
if [ 'x' == "x$LCOV_TOOL" ] ; then
    LCOV_TOOL=${LCOV_HOME}/bin/lcov
fi
if [ 'x' == "x$GENHTML_TOOL" ] ; then
    GENHTML_TOOL=${LCOV_HOME}/bin/genhtml
fi

if [ -d lang_script.d ] ; then
    chmod -R u+rwX lang_script.d
fi
rm -rf lang_*.log lang_*.info brace.cpp brace.CPP lang_script.d lang_html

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

# the source, in both spellings.  Line 6 holds nothing but the closing brace
#   and was not hit, while line 5 was:  that is what the close-brace filter
#   removes
for f in brace.cpp brace.CPP ; do
    cat > $f <<'EOF'
int f(int a)
{
    if (a > 0)
        return 1;
    return 0;
}
EOF
done

# a tracefile for source file $2, written to $1.  The name is relative:  with
#   'case_insensitive' set, the name lcov opens is the lower case of this one,
#   and every component of an absolute path would be folded along with the
#   extension - which the case sensitive filesystem this may be running on
#   would then not find
mkinfo()
{
    cat > "$1" <<EOF
TN:
SF:$2
DA:1,1
DA:3,1
DA:4,0
DA:5,1
DA:6,0
LF:5
LH:3
end_of_record
EOF
}

# $1 = label, $2 = the tracefile lcov wrote, $3 = 'filtered' or 'kept'
check_brace()
{
    local n=`grep -c -E '^DA:6,' $2`
    if [ 'filtered' == "$3" ] ; then
        if [ 0 != "$n" ] ; then
            cat $2
            fail $1 "the close brace on line 6 was not filtered out"
        fi
    elif [ 1 != "$n" ] ; then
        cat $2
        fail $1 "the close brace on line 6 was filtered out anyway"
    fi
}

# ----------------------------------------------------------------------
echo "*** 1. a lower-case extension"
# ----------------------------------------------------------------------
mkinfo lang_lower_in.info brace.cpp
$COVER $LCOV_TOOL -a lang_lower_in.info -o lang_lower.info --filter brace \
    --ignore-errors empty > lang_lower.log 2>&1
if [ 0 != $? ] ; then
    cat lang_lower.log
    fail lower "lcov failed for brace.cpp"
fi
check_brace lower lang_lower.info filtered

# ----------------------------------------------------------------------
echo "*** 2. an upper-case extension, names case sensitive"
# ----------------------------------------------------------------------
mkinfo lang_upper_in.info brace.CPP
$COVER $LCOV_TOOL -a lang_upper_in.info -o lang_upper.info --filter brace \
    --ignore-errors empty > lang_upper.log 2>&1
if [ 0 != $? ] ; then
    cat lang_upper.log
    fail upper "lcov failed for brace.CPP"
fi
check_brace upper lang_upper.info kept

# ----------------------------------------------------------------------
echo "*** 3. an upper-case extension, names not case sensitive"
# ----------------------------------------------------------------------
$COVER $LCOV_TOOL -a lang_upper_in.info -o lang_insens.info --filter brace \
    --rc case_insensitive=1 --ignore-errors empty > lang_insens.log 2>&1
if [ 0 != $? ] ; then
    cat lang_insens.log
    fail insens "lcov failed for brace.CPP with case_insensitive=1"
fi
check_brace insens lang_insens.info filtered

# ----------------------------------------------------------------------
echo "*** 4. scripts with no extension:  the '#!' line says what they are"
# ----------------------------------------------------------------------
# line 4 is in an exclusion region and was not hit;  lines 2 and 6 were
mkdir lang_script.d
SCRIPTDIR=`pwd`/lang_script.d
# $1 = file name, $2 = its first line ('' for none)
mkscript()
{
    local f=$SCRIPTDIR/$1
    if [ 'x' != "x$2" ] ; then
        echo "$2" > $f
    else
        echo 'use strict;' > $f
    fi
    cat >> $f <<'EOF'
my $x = 1;
# LCOV_EXCL_START
my $y = 2;
# LCOV_EXCL_STOP
print $x;
EOF
}
# $1 = tracefile, $2.. = the source files
mkscriptinfo()
{
    local out=$1
    shift
    rm -f $out
    for f in "$@" ; do
        cat >> $out <<EOF
TN:
SF:$SCRIPTDIR/$f
DA:2,1
DA:4,0
DA:6,1
LF:3
LH:2
end_of_record
EOF
    done
}
# $1 = label, $2 = the tracefile lcov wrote, $3 = source file,
#   $4 = 'filtered' or 'kept'
check_region()
{
    local n=`awk -v sf="SF:$SCRIPTDIR/$3" '/^SF:/ { inside = ($0 == sf) }
                inside && /^DA:4,/ { n++ }  END { print n + 0 }' $2`
    if [ 'filtered' == "$4" ] ; then
        if [ 0 != "$n" ] ; then
            cat $2
            fail $1 "$3: the excluded line 4 was not filtered out"
        fi
    elif [ 1 != "$n" ] ; then
        cat $2
        fail $1 "$3: the excluded line 4 was filtered out anyway"
    fi
}

mkscript env_perl     '#!/usr/bin/env perl'
mkscript perl_args    '#!/usr/bin/perl5.26.1 -w'
mkscript env_python   '#!/usr/bin/env -S PYTHONUNBUFFERED=1 python3 -u'
mkscript shell        '#!/bin/sh'
mkscript env_only     '#!/usr/bin/env -i FOO=1'
mkscript no_shebang   ''
mkscript unreadable   '#!/usr/bin/env perl'
chmod 000 $SCRIPTDIR/unreadable
: > $SCRIPTDIR/empty
FILTERED="env_perl perl_args env_python"
KEPT="shell env_only no_shebang unreadable empty missing"
mkscriptinfo lang_script_in.info $FILTERED $KEPT

# $1 = label, the rest are extra options
run_scripts()
{
    local label=$1
    shift
    $COVER $LCOV_TOOL -a lang_script_in.info -o lang_$label.info \
        --filter region --ignore-errors empty,source "$@" \
        > lang_$label.log 2>&1
    if [ 0 != $? ] ; then
        cat lang_$label.log
        fail $label "lcov failed for the scripts"
    fi
    for f in $FILTERED ; do
        check_region $label lang_$label.info $f filtered
    done
    for f in $KEPT ; do
        check_region $label lang_$label.info $f kept
    done
}
run_scripts script

# ----------------------------------------------------------------------
echo "*** 5. a script with no extension, no filter which reads the source"
# ----------------------------------------------------------------------
mkscriptinfo lang_nosrc_in.info env_perl
$COVER $LCOV_TOOL -a lang_nosrc_in.info -o lang_nosrc.info --filter function \
    --ignore-errors empty > lang_nosrc.log 2>&1
if [ 0 != $? ] ; then
    cat lang_nosrc.log
    fail nosrc "lcov failed for env_perl"
fi
check_region nosrc lang_nosrc.info env_perl kept

# ----------------------------------------------------------------------
echo "*** 6. genhtml:  the region of a script with no extension is excluded"
# ----------------------------------------------------------------------
$COVER $GENHTML_TOOL -o lang_html lang_nosrc_in.info --filter region \
    --ignore-errors empty > lang_html.log 2>&1
if [ 0 != $? ] ; then
    cat lang_html.log
    fail html "genhtml failed for env_perl"
fi
if ! grep -E -q 'lines\.+: 100\.0% \(2 of 2 lines\)' lang_html.log ; then
    cat lang_html.log
    fail html "the excluded line 4 is in the report"
fi

# ----------------------------------------------------------------------
echo "*** 7. as 4, the parallel code paths forced"
# ----------------------------------------------------------------------
SAVE_FORCE=$LCOV_FORCE_PARALLEL
export LCOV_FORCE_PARALLEL=1
run_scripts parallel --parallel 2
export LCOV_FORCE_PARALLEL=$SAVE_FORCE

# ----------------------------------------------------------------------
echo "*** 8. '--omit-lines' alone reads the source too"
# ----------------------------------------------------------------------
$COVER $LCOV_TOOL -a lang_nosrc_in.info -o lang_omit.info \
    --omit-lines 'my \$y = 2' --ignore-errors empty > lang_omit.log 2>&1
if [ 0 != $? ] ; then
    cat lang_omit.log
    fail omit "lcov failed for env_perl"
fi
check_region omit lang_omit.info env_perl filtered

# ----------------------------------------------------------------------
echo "*** 9. relative names, found - or not - in '--source-directory'"
# ----------------------------------------------------------------------
cat > lang_rel_in.info <<EOF
TN:
SF:env_perl
DA:2,1
DA:4,0
DA:6,1
LF:3
LH:2
end_of_record
TN:
SF:nowhere
DA:2,1
DA:4,0
DA:6,1
LF:3
LH:2
end_of_record
EOF
$COVER $LCOV_TOOL -a lang_rel_in.info -o lang_rel.info --filter region \
    --source-directory $SCRIPTDIR --ignore-errors empty,source \
    > lang_rel.log 2>&1
if [ 0 != $? ] ; then
    cat lang_rel.log
    fail rel "lcov failed for the relative names"
fi
# a name which is found is written out as the path it was found at
for f in env_perl:0 nowhere:1 ; do
    n=`awk -v sf="${f%:*}" '/^SF:/ { seen = seen + (inside = \
                ($0 == "SF:" sf || substr($0, length($0) - length(sf)) == "/" sf)) }
            inside && /^DA:4,/ { n++ }
            END { print (seen == 1 ? n + 0 : "no record") }' lang_rel.info`
    if [ "${f#*:}" != "$n" ] ; then
        cat lang_rel.info
        fail rel "${f%:*}: expected ${f#*:} records for line 4, found $n"
    fi
done

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'language' $LOCAL_COVERAGE 0
fi

exit $STATUS
