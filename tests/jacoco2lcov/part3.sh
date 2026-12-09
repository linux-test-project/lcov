#!/bin/bash
set +x

# ============================================================================
# part3 of the jacoco2lcov test (see setup_common.sh).
# Covers: cases 10, 11, 12 and 13
# ============================================================================

if [[ "x" == ${LCOV_HOME}x ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    chmod -R u+rwX part3.d 2> /dev/null
    rm -rf part3.d
    exit 0
fi

WORKDIR=part3.d
source ./setup_common.sh

# ---------------------------------------------------------------------------
# 10. the 'inconsistent' hint
# ---------------------------------------------------------------------------

# reading the translation back in is what objects to the derived data, and the
#  hint is jacoco2lcov's:  the error itself says nothing about JaCoCo, so
#  something has to say why a JaCoCo translation is the data most likely to
#  produce it
STUB_REPORT=inconsistent.xml
if run inconsistent 1 -o inconsistent.info -s src -c bin -jar $JAR \
       --java ./fakejava test.exec ; then
    expect_log inconsistent 'inconsistent'
    expect_log inconsistent "use '--ignore-errors=inconsistent'"
    #  and nothing was written:  the run failed
    if [ -f inconsistent.info ] ; then
        fail inconsistent 'an output file was written by a failed run'
    fi
fi

# and the option the hint names works, spelled the way the hint spells it
if run ignore 0 -o ignore.info -s src -c bin -jar $JAR --java ./fakejava \
       --ignore-errors=inconsistent test.exec ; then
    expect_data ignore ignore.info '^DA:5,1$'
    expect_data ignore ignore.info '^BRDA:5,0,0,0$'
fi

# function data disagreeing with line data gets the same hint:  the derived
#  extent of a method which was never entered reaches over a covered line
STUB_REPORT=inconsistentfunc.xml
if run inconsistentfunc 1 -o inconsistentfunc.info -s src -c bin -jar $JAR \
       --java ./fakejava test.exec ; then
    expect_log inconsistentfunc 'inconsistent'
    expect_log inconsistentfunc 'com.example.Widget.dead()V'
    expect_log inconsistentfunc 'line 8'
    expect_log inconsistentfunc "use '--ignore-errors=inconsistent'"
    if [ -f inconsistentfunc.info ] ; then
        fail inconsistentfunc 'an output file was written by a failed run'
    fi
fi

# accepting this one marks the function hit, which is the opposite of what
#  JaCoCo said about it - the behaviour the man pages warn about
if run ignorefunc 0 -o ignorefunc.info -s src -c bin -jar $JAR --java ./fakejava \
       --ignore-errors=inconsistent test.exec ; then
    expect_data ignorefunc ignorefunc.info '^FNA:1,1,com.example.Widget.dead()V$'
    expect_data ignorefunc ignorefunc.info '^FNH:2$'
fi
STUB_REPORT=

# ---------------------------------------------------------------------------
# 11. which java gets run
# ---------------------------------------------------------------------------

# every case above named the stub with '--java'.  Without that option,
#  jacoco2lcov runs $JAVA_HOME/bin/java when that is an executable and
#  otherwise leaves the plain name 'java' for the PATH to resolve - so put the
#  stub on the PATH as well, where the fallback can find it.  The stub logs the
#  name it was run by, which is how each of these says which java was chosen
SAVED_PATH=$PATH
export PATH=`pwd`/pathbin:$PATH

if run pathjava 0 -o pathjava.info -s src -c bin -jar $JAR test.exec ; then
    expect_java pathjava "`pwd`/pathbin/java -jar $JAR report test.exec --classfiles bin --sourcefiles src --xml TMPXML"
fi

# a JAVA_HOME with no java under it, and one whose java cannot be run:  both
#  fall back to the PATH rather than failing, because JAVA_HOME is set by
#  whoever installed the JDK and not by whoever is running jacoco2lcov, so a
#  stale one should not stop a run which has a usable java anyway
JAVA_HOME=`pwd`/nojavahome
export JAVA_HOME
if run nojavahome 0 -o nojavahome.info -s src -c bin -jar $JAR test.exec ; then
    expect_java nojavahome "`pwd`/pathbin/java -jar $JAR report test.exec --classfiles bin --sourcefiles src --xml TMPXML"
fi

JAVA_HOME=`pwd`/nonexecjavahome
if [ -x nonexecjavahome/bin/java ] ; then
    echo "skipping the 'nonexecjava' case - running as root?"
elif run nonexecjava 0 -o nonexecjava.info -s src -c bin -jar $JAR test.exec ; then
    expect_java nonexecjava "`pwd`/pathbin/java -jar $JAR report test.exec --classfiles bin --sourcefiles src --xml TMPXML"
fi

JAVA_HOME=`pwd`/javahome
if run javahome 0 -o javahome.info -s src -c bin -jar $JAR test.exec ; then
    expect_java javahome "`pwd`/javahome/bin/java -jar $JAR report test.exec --classfiles bin --sourcefiles src --xml TMPXML"
fi
unset JAVA_HOME
export PATH=$SAVED_PATH

# ---------------------------------------------------------------------------
# 12. --verbose and --keep-going
# ---------------------------------------------------------------------------

# '--verbose' prints each command before it runs it, which is the only way to
#  see what was asked of xml2lcov;  '--keep-going' reaches it, because it is a
#  separate process and an lcovrc or a command line which turned the error
#  handling off has to mean the same thing there
if run verbose 0 -o verbose.info -s src -c bin -jar $JAR --java ./fakejava \
       -v --keep-going test.exec ; then
    expect_log verbose "./fakejava -jar $JAR report test.exec"
    expect_log verbose "xml2lcov --format jacoco -o .*\.info -s src -v --keep-going"
    expect_log verbose "Wrote LCOV data to 'verbose.info'"
fi

# '-k' is the short form, which the common option does not have:  'lcov -k' is
#  '--kernel-directory', so this one is jacoco2lcov's own and has to reach the
#  same place
if run keepgoing 0 -o keepgoing.info -s src -c bin -jar $JAR \
       --java ./fakejava -v -k test.exec ; then
    expect_log keepgoing "xml2lcov --format jacoco -o .*\.info -s src -v --keep-going"
fi

# and the other way about:  the setting can be turned on as well as off, and
#  when it is on there is nothing to pass along - the step is to stop at the
#  first error, which is what it does with nothing said to it
if run stoponerror 0 -o stoponerror.info -s src -c bin -jar $JAR \
       --java ./fakejava -v --rc stop_on_error=1 test.exec ; then
    expect_log stoponerror "xml2lcov --format jacoco -o .*\.info -s src -v"
    reject_log stoponerror '\-\-keep-going'
fi

# ---------------------------------------------------------------------------
# 13. -d, the root directory
# ---------------------------------------------------------------------------

# a '-d' run works in another directory, so the things which belong to this one
#  - the stub and the report it writes - are named by absolute path from here on
SAVED_STUB_LOG=$STUB_LOG
export STUB_LOG=`pwd`/fakejava.log
export STUB_REPORT=`pwd`/nominal.xml
FAKEJAVA=`pwd`/fakejava
DROOT=`pwd`/droot

# '-d' says where to work:  the source, class and execution data paths are taken
#  relative to it, and so is the output file.  'execdir' is a directory of
#  execution data rather than a file, which stands for the '.exec' files below
#  it, sorted - and for nothing else in it
if run droot 0 -d droot -o d_out.info -s src/main/java -c target/classes \
       -jar $JAR --java $FAKEJAVA -v execdir ; then
    expect_log droot "working in root directory '$DROOT'"
    expect_java droot "$FAKEJAVA -jar $JAR report execdir/nested/first.exec execdir/second.exec --classfiles target/classes --sourcefiles src/main/java --xml TMPXML"
    if [ ! -f droot/d_out.info ] ; then
        fail droot 'the output file was not written below the root directory'
    else
        expect_data droot droot/d_out.info '^SF:src/main/java/com/example/Widget.java$'
    fi
fi

# an absolute path below the root directory is recorded relative to it, which is
#  what makes the names in the result line up with the rest of your coverage
#  data.  The output file is named absolutely here, which leaves it where it was
#  asked for rather than below the root
if run dabsolute 0 -d droot -o `pwd`/dabsolute.info -s $DROOT/src/main/java \
       -c $DROOT/target/classes -jar $JAR --java $FAKEJAVA \
       execdir/second.exec ; then
    expect_java dabsolute "$FAKEJAVA -jar $JAR report execdir/second.exec --classfiles target/classes --sourcefiles src/main/java --xml TMPXML"
    expect_data dabsolute dabsolute.info '^SF:src/main/java/com/example/Widget.java$'
fi

# an absolute path outside the root directory is left as it is:  no name
#  relative to the root would be any clearer than the absolute one.  This one
#  names this directory's own sources, which are the same files
if run doutside 0 -d droot -o `pwd`/doutside.info -s `pwd`/src \
       -c target/classes -jar $JAR --java $FAKEJAVA execdir/second.exec ; then
    expect_java doutside "$FAKEJAVA -jar $JAR report execdir/second.exec --classfiles target/classes --sourcefiles `pwd`/src --xml TMPXML"
    expect_data doutside doutside.info "^SF:`pwd`/src/com/example/Widget.java\$"
fi

# the search which '-p .' would do happens in the root directory too, which is
#  what this one is laid out the Maven way to show:  the directories it finds
#  are the root's and not this directory's
if run ddefault 0 -d droot -o ddefault.info -jar $JAR --java $FAKEJAVA \
       execdir/second.exec ; then
    expect_log ddefault "looking for source and class directories in the current directory"
    expect_java ddefault "$FAKEJAVA -jar $JAR report execdir/second.exec --classfiles target/classes --sourcefiles src/main/java --xml TMPXML"
fi

# a tool named without a directory is looked up on the PATH, which means the
#  same thing from any directory, so '-d' leaves such a name alone.  A relative
#  name with a directory in it is pinned down before the move instead - which is
#  why the cases above could name the stub as they did
SAVED_PATH=$PATH
export PATH=`pwd`/pathbin:$PATH
if run dpathjava 0 -d droot -o dpathjava.info -s src/main/java \
       -c target/classes -jar $JAR --java java execdir/second.exec ; then
    expect_java dpathjava "`pwd`/pathbin/java -jar $JAR report execdir/second.exec --classfiles target/classes --sourcefiles src/main/java --xml TMPXML"
fi
export PATH=$SAVED_PATH

if run dbadroot 1 -d nosuchdir -s src -c bin -jar $JAR --java $FAKEJAVA \
       test.exec ; then
    expect_log dbadroot "root directory 'nosuchdir' is not a directory"
fi

# a root directory which is one and cannot be entered.  Skipped when the test is
#  run by a user who can enter it anyway
if [ -x noreadplugins ] ; then
    echo "noreadplugins can be entered anyway - skipping"
elif run dnoenter 1 -d noreadplugins -s src -c bin -jar $JAR --java $FAKEJAVA \
         test.exec ; then
    expect_log dnoenter 'unable to work in root directory'
fi

# a directory of execution data with no '.exec' file below it is a warning, and
#  then the ordinary complaint about having nothing to translate
if run dnoexec 1 -d droot -s src/main/java -c target/classes -jar $JAR \
       --java $FAKEJAVA emptyexec ; then
    expect_log dnoexec "no '.exec' file found under the JaCoCo data directory 'emptyexec'"
    expect_log dnoexec 'no JaCoCo execution data file named'
fi

export STUB_LOG=$SAVED_STUB_LOG
STUB_REPORT=


restore_permissions

if [ $STATUS == 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'jacoco2lcov_3' $LOCAL_COVERAGE 0
fi

exit $STATUS
