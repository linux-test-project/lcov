#!/bin/bash
set +x

# ============================================================================
# part1 of the jacoco2lcov test (see setup_common.sh).
# Covers: cases 1 and 2
# ============================================================================

if [[ "x" == ${LCOV_HOME}x ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    chmod -R u+rwX part1.d 2> /dev/null
    rm -rf part1.d
    exit 0
fi

WORKDIR=part1.d
source ./setup_common.sh

# ---------------------------------------------------------------------------
# 1. --help and the usage errors
# ---------------------------------------------------------------------------

if run help 0 --help ; then
    expect_log help 'Usage: jacoco2lcov'
    expect_log help 'plugin-directory'
    #  every option says whether it is optional or required and what it
    #   defaults to
    undocumented=`undocumented_options help`
    if [ -n "$undocumented" ] ; then
        fail help "options which the usage message does not fully document:
$undocumented"
    fi
fi

if run noargs 1 ; then
    expect_log noargs 'no JaCoCo execution data file named'
    expect_log noargs 'Usage: jacoco2lcov'
fi

if run noexec 1 -s src -c bin nosuchfile.exec ; then
    expect_log noexec "'nosuchfile.exec' is not a readable file"
fi

# an .exec file which is there and cannot be read is the same complaint.
#  Skipped when the test is run by a user who can read a file whatever its mode
#  says
if [ -r noread.exec ] ; then
    echo "noread.exec is readable anyway - skipping"
elif run noreadexec 1 -s src -c bin noread.exec ; then
    expect_log noreadexec "'noread.exec' is not a readable file"
fi

if run noclass 1 -s src test.exec ; then
    expect_log noclass 'no class files named'
fi

if run nosource 1 -c bin test.exec ; then
    expect_log nosource 'no source directory named'
fi

# an option written in a way Getopt::Long cannot use stops the run:  it is
#  neither an option this can act on nor the name of an execution data file, and
#  guessing which was meant would run the wrong translation.  '-o' takes a value
#  and has none here;  '--verbose' takes none and was given one
if run novalue 1 -s src -c bin test.exec -o ; then
    expect_log novalue 'requires an argument'
    expect_log novalue "Use 'jacoco2lcov --help'"
fi

if run unwantedvalue 1 -s src -c bin --verbose=3 test.exec ; then
    expect_log unwantedvalue 'does not take an argument'
    expect_log unwantedvalue "Use 'jacoco2lcov --help'"
fi

# an option which is nobody's is an error too:  every option jacoco2lcov
#  understands is either its own or one of the common ones, and there is nothing
#  left for it to be forwarded to
if run unknownopt 1 -s src -c bin --nosuchoption test.exec ; then
    expect_log unknownopt 'Unknown option'
    expect_log unknownopt "Use 'jacoco2lcov --help'"
fi

# a class location which is not there is a warning:  a build tree can
#  legitimately be missing one of several - and JaCoCo doesn't complain about
#  ones it did not find.  A source directory which is not there is the common
#  '--source-directory' option's own 'path' error - the same error, and the same
#  way of accepting it, as in every other tool of the suite
if run missingdirs 0 -o missingdirs.info -s src -s nosuchdir -c bin \
       -c nosuchbin --ignore-errors=path --jar $JAR --java ./fakejava \
       test.exec ; then
    expect_log missingdirs "source directory 'nosuchdir' is not a directory"
    expect_log missingdirs "class location 'nosuchbin' does not exist"
    expect_data missingdirs missingdirs.info '^SF:src/com/example/Widget.java$'
fi

# and without that, it stops the run
if run badsourcedir 2 -o badsourcedir.info -s nosuchdir -c bin --jar $JAR \
       --java ./fakejava test.exec ; then
    expect_log badsourcedir "source directory 'nosuchdir' is not a directory"
fi

# ---------------------------------------------------------------------------
# 2. finding jacococli.jar
# ---------------------------------------------------------------------------

if run nojar 1 -s src -c bin test.exec ; then
    expect_log nojar 'unable to find jacococli.jar'
fi

if run badjar 1 -s src -c bin --jar nosuch.jar test.exec ; then
    expect_log badjar "'nosuch.jar' is not a readable file"
fi

export JACOCOCLI_JAR=nosuch.jar
if run badenvjar 1 -s src -c bin test.exec ; then
    expect_log badenvjar "JACOCOCLI_JAR names 'nosuch.jar'"
fi

# a jar which is there and cannot be read, from each of the two places it can
#  be named
if [ -r noread.jar ] ; then
    echo "noread.jar is readable anyway - skipping"
else
    JACOCOCLI_JAR=noread.jar
    if run noreadenvjar 1 -s src -c bin test.exec ; then
        expect_log noreadenvjar "JACOCOCLI_JAR names 'noread.jar'"
    fi
    unset JACOCOCLI_JAR
    if run noreadjar 1 -s src -c bin --jar noread.jar test.exec ; then
        expect_log noreadjar "'noread.jar' is not a readable file"
    fi
    # a JACOCO_HOME whose jar cannot be read holds no usable jar
    export JACOCO_HOME=noreadhome
    if run noreadhome 1 -s src -c bin test.exec ; then
        expect_log noreadhome 'no jacococli.jar found under the JACOCO_HOME'
    fi
    unset JACOCO_HOME
fi
export JACOCOCLI_JAR
JACOCOCLI_JAR=$JAR
if run envjar 0 -o envjar.info -s src -c bin --java ./fakejava test.exec ; then
    expect_java envjar "./fakejava -jar $JAR report test.exec --classfiles bin --sourcefiles src --xml TMPXML"
fi
unset JACOCOCLI_JAR

export JACOCO_HOME=emptyhome
if run emptyhome 1 -s src -c bin test.exec ; then
    expect_log emptyhome 'no jacococli.jar found under the JACOCO_HOME'
fi

JACOCO_HOME=libhome
if run libhome 0 -o libhome.info -s src -c bin --java ./fakejava test.exec ; then
    expect_java libhome "./fakejava -jar libhome/lib/jacococli.jar report test.exec --classfiles bin --sourcefiles src --xml TMPXML"
fi

JACOCO_HOME=jarhome
if run jarhome 0 -o jarhome.info -s src -c bin --java ./fakejava test.exec ; then
    expect_java jarhome "./fakejava -jar jarhome/jacococli.jar report test.exec --classfiles bin --sourcefiles src --xml TMPXML"
fi
unset JACOCO_HOME


restore_permissions

if [ $STATUS == 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'jacoco2lcov_1' $LOCAL_COVERAGE 0
fi

exit $STATUS
