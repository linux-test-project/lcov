#!/bin/bash
set +x

# ============================================================================
# part2 of the jacoco2lcov test (see setup_common.sh).
# Covers: cases 3, 4, 5, 6, 7, 8 and 9
# ============================================================================

if [[ "x" == ${LCOV_HOME}x ]] ; then
    if [ -f ../../bin/lcov ] ; then
        LCOV_HOME=../..
    fi
fi
source ../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    chmod -R u+rwX part2.d 2> /dev/null
    rm -rf part2.d
    exit 0
fi

WORKDIR=part2.d
source ./setup_common.sh

# ---------------------------------------------------------------------------
# 3. the java command line, and 4. the coverage type defaults
# ---------------------------------------------------------------------------

# note the single-dash '-jar', which is how the jacococli and jacoco2lcov jars
#  are invoked and so what a user is likely to type
if run nominal 0 -o nominal.info -t mytest -s src -c bin -c extra/classes.jar \
       -jar $JAR --java ./fakejava test.exec test.exec ; then
    expect_java nominal "./fakejava -jar $JAR report test.exec test.exec --classfiles bin --classfiles extra/classes.jar --sourcefiles src --xml TMPXML"
    expect_data nominal nominal.info '^TN:mytest$'
    expect_data nominal nominal.info '^SF:src/com/example/Widget.java$'
    expect_data nominal nominal.info '^SF:src/com/example/Helper.java$'
    expect_data nominal nominal.info '^BRDA:5,0,0,1$'
    expect_data nominal nominal.info '^BRDA:5,0,1,0$'
    expect_data nominal nominal.info '^FNA:0,1,com.example.Widget.run()V$'
    # the intermediate files were temporary
    if [ -e jacoco.xml ] ; then
        fail nominal "the intermediate XML report was left behind"
    fi
fi

# a coverage type which is off is dropped as the translation is read back in.
#  Both are on by default here - the nominal case above has the 'BRDA:' and the
#  'FNA:' to verify - so each of these turns one of them off again
if run nobranch 0 -o nobranch.info -s src -c bin -jar $JAR \
       --java ./fakejava --no-branch-coverage test.exec ; then
    expect_data nobranch nobranch.info '^DA:5,1$'
    expect_data nobranch nobranch.info 'com.example.Widget.run()V'
    reject_data nobranch nobranch.info '^BRDA:'
fi

if run nofunc 0 -o nofunc.info -s src -c bin -jar $JAR \
       --java ./fakejava --no-function-coverage test.exec ; then
    expect_data nofunc nofunc.info '^BRDA:5,0,0,1$'
    reject_data nofunc nofunc.info 'com.example.Widget.run()V'
fi

# and the config file settings the same options set are the same
if run rcnobranch 0 -o rcnobranch.info -s src -c bin -jar $JAR \
       --java ./fakejava --rc branch_coverage=0 test.exec ; then
    expect_data rcnobranch rcnobranch.info '^DA:5,1$'
    expect_data rcnobranch rcnobranch.info 'com.example.Widget.run()V'
    reject_data rcnobranch rcnobranch.info '^BRDA:'
fi

if run rcnofunc 0 -o rcnofunc.info -s src -c bin -jar $JAR \
       --java ./fakejava --rc function_coverage=0 test.exec ; then
    expect_data rcnofunc rcnofunc.info '^BRDA:5,0,0,1$'
    reject_data rcnofunc rcnofunc.info 'com.example.Widget.run()V'
fi

# ---------------------------------------------------------------------------
# 5. the common options, and 6. what names an .exec file
# ---------------------------------------------------------------------------

# the common options are applied to the translated data here, by the same code
#  which applies them to a .info file from any other source - so what this has
#  to show is that they reach it.  '--exclude' drops a file, and the branch data
#  survives, which is jacoco2lcov's coverage type default at work
if run exclude 0 -o exclude.info -s src -c bin -jar $JAR --java ./fakejava \
       --exclude='*/Helper.java' test.exec ; then
    expect_data exclude exclude.info '^SF:src/com/example/Widget.java$'
    reject_data exclude exclude.info 'Helper.java'
    expect_data exclude exclude.info '^BRDA:5,0,0,1$'
fi

# the value of such an option may be written as a separate argument:
#  it is not confused with an .exec file name, and the result is the run above
if run splitvalue 0 -o splitvalue.info -s src -c bin -jar $JAR \
       --java ./fakejava --exclude '*/Helper.java' test.exec ; then
    expect_data splitvalue splitvalue.info '^SF:src/com/example/Widget.java$'
    reject_data splitvalue splitvalue.info 'Helper.java'
fi

# a pattern which matched nothing is reported, and a filter which removed
#  nothing is summarized:  both belong to the common option handling, and both
#  have to survive the fact that the data came from a translation.  An unused
#  pattern is an error of its own, so this asks for it to be ignored - which
#  also shows that the common '--ignore-errors' handles errors raised after the
#  translation as well as during it
if run unusedpattern 0 -o unusedpattern.info -s src -c bin -jar $JAR \
       --java ./fakejava --exclude='*/NoSuchFile.java' --filter=branch \
       --ignore-errors=unused test.exec ; then
    expect_log unusedpattern 'NoSuchFile.java'
    expect_data unusedpattern unusedpattern.info '^SF:src/com/example/Widget.java$'
fi

# '--comment' is a common option whose effect is visible in the file itself
if run comment 0 -o comment.info -s src -c bin -jar $JAR --java ./fakejava \
       --comment 'translated from JaCoCo' test.exec ; then
    expect_data comment comment.info 'translated from JaCoCo'
fi

# every argument which is not an option names an execution data file, whatever
#  it is called:  '.exec' is a convention, and nothing here depends on it.  A
#  common option may be written after it, and '--forget-test-names' is one whose
#  effect can be seen in spite of '-t'
if run commonopts 0 -o commonopts.info -t mytest -s src -c bin -jar $JAR \
       --java ./fakejava -v plaindata --forget-test-names ; then
    expect_java commonopts "./fakejava -jar $JAR report plaindata --classfiles bin --sourcefiles src --xml TMPXML"
    expect_data commonopts commonopts.info '^TN:$'
    reject_data commonopts commonopts.info '^TN:mytest$'
fi

# '--' ends the options, and what follows it is execution data like every other
#  argument which is not an option - so an option written after it is looked for
#  as a file and not found
if run endofoptions 1 -o endofoptions.info -s src -c bin -jar $JAR \
       --java ./fakejava -- --forget-test-names test.exec ; then
    expect_log endofoptions "'--forget-test-names' is not a readable file"
fi

# ---------------------------------------------------------------------------
# 7. a run which asks nothing of the data, and --xml
# ---------------------------------------------------------------------------

# with nothing asked of it, the answer is the translation and nothing else -
#  which is checked against a hand-run xml2lcov on the report '--xml' kept.
#  '-v' is there to see which commands ran:  those two and no other
if run plainrun 0 -o plainrun.info -t mytest -s src -c bin -jar $JAR \
       --java ./fakejava -v --xml kept.xml test.exec ; then
    if [ ! -f kept.xml ] ; then
        fail plainrun "'--xml kept.xml' did not keep the XML report"
    elif ! diff nominal.xml kept.xml > /dev/null ; then
        fail plainrun "the kept XML report is not the one JaCoCo wrote"
    fi
    eval ${PYCOVER} $XML2LCOV_TOOL --format jacoco -o direct.info -t mytest \
        -s src kept.xml
    if [ 0 != $? ] ; then
        fail plainrun "xml2lcov failed on the kept report"
    elif ! diff <(canonical_info direct.info) \
                <(canonical_info plainrun.info) ; then
        fail plainrun "the answer is not what xml2lcov wrote"
    fi
    #  and the test name '-t' asked for survives the trip through the reader
    expect_data plainrun plainrun.info '^TN:mytest$'
fi

# ---------------------------------------------------------------------------
# 8. -p, the Eclipse/Maven plugin shorthand
# ---------------------------------------------------------------------------

# 'plugins' is not a plugin itself - it has no sources - so its children are
#  the plugins, and each contributes the conventional directories it has.
#  pluginA is in the Maven layout, so its source root is 'src/main/java' and
#  not the 'src' above it;  pluginB is in the Eclipse layout, where 'src' is
#  the source root
if run plugins 0 -o plugins.info -p plugins -jar $JAR --java ./fakejava \
       test.exec ; then
    expect_java plugins "./fakejava -jar $JAR report test.exec --classfiles plugins/pluginA/target/classes --classfiles plugins/pluginB/bin --sourcefiles plugins/pluginA/src/main/java --sourcefiles plugins/pluginB/src --xml TMPXML"
    expect_data plugins plugins.info '^SF:plugins/pluginA/src/main/java/com/example/Widget.java$'
    expect_data plugins plugins.info '^SF:plugins/pluginB/src/com/example/Helper.java$'
fi

# '-p' can equally name one plugin directly.  Only Widget.java is reachable
#  from pluginA, so Helper.java is dropped and the run is still a success
if run oneplugin 0 -o oneplugin.info -p plugins/pluginA -jar $JAR \
       --java ./fakejava test.exec ; then
    expect_java oneplugin "./fakejava -jar $JAR report test.exec --classfiles plugins/pluginA/target/classes --sourcefiles plugins/pluginA/src/main/java --xml TMPXML"
    expect_log oneplugin '1 source file(s) not found in the search path'
fi

# a '-p' which finds nothing is a warning and then the ordinary complaint about
#  having nothing to work with.  Note that naming it is not the same as naming
#  nothing at all:  the current directory is searched only when the command line
#  said nothing about where to look, and this one said 'emptyplugins'
if run noplugin 1 -p emptyplugins -jar $JAR --java ./fakejava test.exec ; then
    expect_log noplugin "no Eclipse/Maven plugin with sources found in 'emptyplugins'"
    expect_log noplugin 'no class files named'
    reject_log noplugin 'looking for source and class directories'
fi

if run noclassplugin 1 -p noclassplugin -jar $JAR --java ./fakejava \
       test.exec ; then
    expect_log noclassplugin "no class directory found in plugin directory 'noclassplugin'"
    expect_log noclassplugin 'no class files named'
fi

if run badplugin 1 -p test.exec -jar $JAR --java ./fakejava test.exec ; then
    expect_log badplugin "'test.exec' is not a directory"
fi

# a plugin root which cannot be read is the same warning:  there is nothing in
#  it as far as this can tell.  Skipped when the test is run by a user who can
#  read a directory whatever its mode says
if [ -r noreadplugins ] ; then
    echo "noreadplugins is readable anyway - skipping"
elif run noreadplugins 1 -p noreadplugins -c bin -jar $JAR --java ./fakejava \
         test.exec ; then
    expect_log noreadplugins "no Eclipse/Maven plugin with sources found in 'noreadplugins'"
fi

# with none of '-s', '-c' and '-p' named, the current directory is searched the
#  way '-p .' would search it.  This one holds 'src' and 'bin' - the Eclipse
#  layout - so those are what the run uses, without the './' the search finds
#  them under
if run defaultdirs 0 -o defaultdirs.info -jar $JAR --java ./fakejava \
       test.exec ; then
    expect_log defaultdirs "no '-s', '-c' or '-p' option: looking for source and class directories in the current directory"
    expect_java defaultdirs "./fakejava -jar $JAR report test.exec --classfiles bin --sourcefiles src --xml TMPXML"
    expect_data defaultdirs defaultdirs.info '^SF:src/com/example/Widget.java$'
fi

# ---------------------------------------------------------------------------
# 9. a subcommand which fails
# ---------------------------------------------------------------------------

STUB_STATUS=3
if run javastatus 1 -o javastatus.info -s src -c bin -jar $JAR \
       --java ./fakejava test.exec ; then
    expect_log javastatus 'the JaCoCo XML report step returned exit status 3'
fi
STUB_STATUS=

STUB_SIGNAL=TERM
if run javasignal 1 -o javasignal.info -s src -c bin -jar $JAR \
       --java ./fakejava test.exec ; then
    expect_log javasignal 'the JaCoCo XML report step terminated by signal 15'
fi
STUB_SIGNAL=

if run nojava 1 -o nojava.info -s src -c bin -jar $JAR \
       --java ./nosuchjava test.exec ; then
    expect_log nojava "unable to execute './nosuchjava'"
fi

# an executable which is not one is a jacoco2lcov error rather than a failure
#  of the step, because it is found before anything is run - whether the name
#  is not a file at all, or is a file which cannot be run
if run badtool 1 -o badtool.info -s src -c bin -jar $JAR --java ./fakejava \
       --xml2lcov src test.exec ; then
    expect_log badtool "'src' is not an executable file"
    expect_log badtool "use '--xml2lcov'"
fi

STUB_REPORT=notxml.xml
if run notxml 1 -o notxml.info -s src -c bin -jar $JAR --java ./fakejava \
       test.exec ; then
    expect_log notxml 'the xml2lcov translation step returned exit status 1'
fi
STUB_REPORT=


restore_permissions

if [ $STATUS == 0 ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'jacoco2lcov_2' $LOCAL_COVERAGE 0
fi

exit $STATUS
