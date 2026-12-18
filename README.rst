=================================================
README file for the LTP GCOV extension (LCOV)
=================================================

Last changes: 2026-12-15

Description
===========

LCOV is a tool to manipulate and display information about what parts of a
program are actually executed (*i.e.* "covered") while running a particular test
case or set of testcases. LCOV consists of a set of Perl scripts which build on
the text output of various coverage tools - *e.g.*, gcov, llvm-cov, Coverage.py,
Cobertura, Devel::Cover, Jacoco, etc. - to implement the following enhanced
functionality:

- **HTML based output**: coverage rates are indicated using bar graphs and
  specific colors in a hyperlinked coverage report, intended to enable the
  user to quickly diagnose and address coverage issues.

- **Support for large projects**: overview pages allow quick browsing of
  coverage data by providing a hierarchical directory structure view, a flat
  list of all source files in the project, or a three-level detail view:
  directory, file and source code view.

- **Support for multiple languages** - including C/C++, Perl, Python, and Java.

LCOV was initially designed to support Linux kernel coverage measurements,
but works as well for coverage measurements on standard user space applications.

LCOV supports differential coverage, as well as date- and owner-binning. See:

- https://arxiv.org/abs/2008.07947

or

- https://ieeexplore.ieee.org/document/9438597

for a detailed explanation of the concepts and several possible use models.

A video presentation of the basic ideas can be found at:

- http://doi.org/10.5281/zenodo.4653252

In addition, several other features and capabilities are available. See
section 6, below, for a brief description - and also see the man pages and
the test cases.

.. _table-of-contents:

Table of Contents
=================

1. `Included files <#section-1-included-files>`_
2. `Installing LCOV <#section-2-installing-lcov>`_
3. `Dependencies <#section-3-dependencies>`_
4. `How to access coverage data for a user space program
   <#section-4-user-space>`_
5. `How to access Linux kernel coverage data <#section-5-linux-kernel>`_
6. `LCOV Features <#section-6-lcov-features>`_
7. `Questions and comments <#section-7-questions-comments>`_
8. `Filing a new issue <#section-8-filing-issue>`_

.. _section-1-included-files:

1. Included files
=================

`Back to Table of Contents <#table-of-contents>`_

=================  ==========================================================
README.rst         This README file
bin/lcov           Tool to capture and manipulate LCOV coverage data
bin/genhtml        Tool to generate HTML report from LCOV data
bin/perl2lcov      Tool to translate Perl ``Devel::Cover`` data to lcov format
bin/llvm2lcov      Tool to translate LLVM ``llvm-cov`` JSON data to LCOV format
bin/py2lcov        Tool to translate Python ``Coverage.py`` to lcov format
bin/xml2lcov       Tool to translate Cobertura-like or JaCoCo XML coverage
                   data to lcov format
bin/jacoco2lcov    Tool to translate JaCoCo execution data to lcov format -
                   a wrapper which runs the JaCoCo command line interface and
                   ``xml2lcov`` in turn, and then ``lcov`` when there is an
                   ``lcov`` option for it to apply
bin/html2lcov      Tool to extract coverage data and source code diffs from
                   LCOV-generated HTML report - as input to new differential
                   coverage report, after code change.
bin/geninfo        Internal tool (creates LCOV data files)
bin/gendesc        Tool for creating description files as used by genhtml
bin/genpng         Internal tool (creates png overviews of source files)
lcovrc             Sample LCOV configuration file
docs               Directory containing documentation source
example            Directory containing examples which demonstrate LCOV
                   features
scripts            Example callback implementations - see
                   `section 4.e <#section-4e-callbacks>`_, below
tests              Directory containing lcov regression tests
Makefile           Makefile providing 'install' and 'uninstall' targets
=================  ==========================================================


.. _section-2-installing-lcov:

2. Installing LCOV
==================

`Back to Table of Contents <#table-of-contents>`_

The LCOV package is available as either RPM or tarball from:

https://github.com/linux-test-project/lcov/releases

To install the tarball, unpack it to a directory and run::

    make install [LCOV_NO_DOC=1] [LCOV_NO_XS=1]

If ``LCOV_NO_DOC`` is defined, then the install process will not build
or install documentation.  (By default, documentation is built and installed.)

Similarly, if ``LCOV_NO_XS`` is defined, then the install process will not build
the XS lcov package. If you pass the ``make COVERAGE=1 ...`` flag, then the XS
package will be built with coverage instrumentation.

The XS package is a C++ extension and needs a C++20-capable compiler;  see
`Selecting the compiler for the XS extension
<#selecting-the-compiler-for-the-xs-extension>`_ if the default compiler on your
``PATH`` is older than that.

Use Git for the most recent (but possibly unstable) version::

    git clone https://github.com/linux-test-project/lcov.git

Change to the resulting lcov directory and type::

    make install [LCOV_NO_DOC=1] [LCOV_NO_XS=1]

The default install location is /usr/local. Note that you may need to
have superuser permissions to write into system directories.

To install in a different location - for example, your home directory, run::

    make PREFIX=$HOME/my_lcov install [LCOV_NO_DOC=1] [LCOV_NO_XS=1]

Your PREFIX should be an absolute path.

After installation, the LCOV documentation can be found in both ``man`` and
``html`` formats.

  - **man**:
       $ export MANPATH=$MANPATH:$LCOV_HOME/share/lcov/man
       $ man lcov # or 'man genhtml', 'man llvm2lcov', etc.

  - **html**
       point your browser to ``$LCOV_HOME/share/lcov/html/index.html``

To run the LCOV regression test suite on your installation::

    $ cp -r $LCOV_HOME/share/test path/to/myTestDir
    $ cd path/to/myTestDir
    $ make [COVERAGE=1]

If desired, you can collect coverage data for the LCOV module by setting
the COVERAGE makefile variable.
Note that the Devel::Cover package must be installed if COVERAGE is enabled
or if you want to use the perl2lcov utility.
To view the collected coverage information, point your browser to
``.../lcov_coverage/index.html`` after running the tests.

Note that the testcases are primarily intended to test LCOV functionality
and not to be easily readable tutorial examples.


.. _section-3-dependencies:

3. Dependencies
===============

`Back to Table of Contents <#table-of-contents>`_

The lcov module is implemented primarily in Perl - and requires both a
moderately up-to-date Perl installation and multiple Perl packages.

These perl packages include:

- ``Capture::Tiny``
- ``DateTime``
- ``DateTime::Format::W3CDTF`` (required in order to run the lcov regression
  test suite, but not required in order to run the tool)
- ``Devel::Cover``
- ``Devel::Cover::DB``
- ``Devel::Cover::Truth_Table``
- ``Pod::Coverage``
- ``Devel::StackTrace``
- ``Digest::MD5``
- ``File::Spec``
- ``GD``
- at least one flavor of JSON module. In order of performance/preference:

  - ``JSON::XS``
  - ``Cpanel::JSON::XS``
  - ``JSON::PP``
  - ``JSON``

- ``Memory::Process``
- ``Module::Load::Conditional``
- ``Scalar::Util``
- ``Time::HiRes``
- ``TimeDate``
- ``POSIX``

If your system is missing any of these, then you may be able to install them
via::

    $ perl -MCPAN -e 'install(<packageName>)'

You will very likely need superuser access to be able to install Perl
modules.

To execute ``make install ...`` or ``make doc``, you will need:

  - sphinx-build

Some of the applications provided with the lcov module are written
in Python - and may require additional Python packages.
In particular, 'xlsxwriter' is required in order to generate any
of the spreadsheet reports, and Python packages 'xml' and 'zipfile' are
required in
order to be able to run regression tests.

To measure Python code coverage, users will need Python packages:

- Coverage.py

Certain tests use additional tools:

- ``jq`` - the command-line json parser - is required by some tests.
  ``make check`` fail if it is not found.
- ``py2lcov`` tests use Coverage.py; these tests will be skipped if
  the tool is not found in your environment.
- some LLVM-related tests (*e.g.*, the ``llvm2lcov`` tests) require
  ``clang`` and/or ``clang++``.  If these are not present in your
  environment, then the LLVM-related tests are skipped.

In addition, contributors will need:

- perltidy

Your platform may support other mechanisms to install and/or update
required packages.


.. _selecting-the-compiler-for-the-xs-extension:

Selecting the compiler for the XS extension
-------------------------------------------

Unless ``LCOV_NO_XS`` is set, ``make`` builds the ``LcovUtil`` XS extension - a
C++ library which implements the coverage data containers and which lcov uses
in preference to its pure-Perl equivalents.  Building it requires:

- **g++ 8 or later.**  g++ 14 or later is recommended:  that is the
  configuration lcov is developed and tested against, and it is also the
  minimum for ``COVERAGE=1`` builds to record MC/DC data for the XS extension
  itself.
- the Perl development headers (``ExtUtils::MakeMaker`` and the ``CORE``
  headers from your Perl installation).

By default the extension is built with whatever ``g++`` is first on your
``PATH``.  Set ``LCOV_CXX`` to name a different compiler - ``CXX`` is honored as
well, and ``LCOV_CXX`` takes precedence::

    make LCOV_CXX=/opt/gcc-14.2.0/bin/g++ install

If no suitable compiler can be found, the build will fail.  It does not
fall back to building nothing, because that failure mode is easy to
overlook:  lcov
loads the extension if it is present and *silently* uses its pure-Perl
implementation if it is not.  A missing or unloadable extension therefore does
not produce wrong output - only much slower execution.  To
build without the extension deliberately, set ``LCOV_NO_XS=1``.

To check which implementation a given installation is using::

    $ perl -I$LCOV_HOME/lib -e 'require lcovutil; \
        print $lcovutil::XS_LOADED ? "XS\n" : "pure Perl\n"'

Setting ``LCOV_PURE_PERL=1`` in the environment forces the pure-Perl
implementation at run time even when the extension is available;  this is
useful for confirming that a behavior difference is or is not attributable to
the accelerated path.

The compiled XS extension is specific to a particular Perl version.
If you want the lcov XS extension to support more than one Perl version, set
``XS_PERLS`` to the list of ``perl`` executables that you want to support::

    make XS_PERLS="/usr/bin/perl /opt/perl-5.42/bin/perl" install

If ``XS_PERLS`` is not set, then the default is to build the extension for the
``perl`` found in your ``$PATH``.

Each build is labelled with the Perl version and architecture and installed in
``lib/LcovUtil/xs/<version>-<archname>``.  At run time, lcov loads the build
which matches the Perl it is running in.  If no matching version is found, it
uses the pure-Perl implementation and variable ``$lcovutil::XS_LOAD_ERROR`` is
set to the list of extensions found and the Perl version they correspond to.


.. _section-4-user-space:

4. How to access coverage data for a user space program
=======================================================

`Back to Table of Contents <#table-of-contents>`_

a) Capture current coverage state to a file:

   i) C/C++ code:

      Compile your program using the '--coverage' GCC or LLVM
      option. During linking, make sure to specify '--coverage'::

          $ gcc -o myTest --coverage simple.c

      or::

          $ gcc -c file1.c file2.c ... --coverage
          $ gcc -o myOtherTest --coverage file1.o file2.o ....

      Alternately, LLVM users can use the 'profdata path' (rather than the
      'gcov path') to collect coverage data from their C/C++ code. See
      https://github.com/linux-test-project/lcov/discussions/234 for more
      information.

      Run your testcase at least once::

          $ path/to/my/testcase/myTest

      Capture the current coverage state to a file::

          $ lcov --directory path/to/my/testcase --capture \
                --output-file app.info

      (LLVM users using the 'profdata path' will use a somewhat different
      command for this step - see the discussion referenced above.)

      If you want to collect Modified Condition / Decision Coverage (MD/DC)
      data, then:

      - you must use ``gcc/14.2`` (or newer), or ``LLVM/18`` (or newer)
      - your GCC compile- and link command line must include flag
        ``-fcondition-coverage``.
      - LLVM users must use the 'profdata path' for coverage data collection,
        and your compile command line must include
        ``-fprofile-inst-generate -fcoverage-mapping -fcoverage-mcdc``.
        See the above referenced discussion for details.
      - your ``lcov`` and ``genhtml`` command line must include flag
        ``--mcdc-coverage``

      Similarly, if you want to collect function callee/caller coverage data,
      then:

      - you must use ``gcc/14`` (or newer); LLVM has no equivalent.  gcc/10
        writes the callgraph information, but the count of each call requires
        ``gcc/14`` and later.
      - your gcc compile command line must include flag
        ``-fcallgraph-info=su,da``.
      - a call which the compiler inlined is no longer in the caller's control
        flow graph, so compile with ``-O0``, ``-O1`` or
	``-fno-inline -fno-ipa-pure-const`` to
        collect call site data reliably.
      - your ``lcov`` and ``genhtml`` command line must include flag
        ``--callgraph-coverage``.

      See the ``--mcdc-coverage`` and ``--callgraph-coverage`` sections in 
      :manpage:`genhtml(1)` and :manpage:`geninfo(1)`.

      Note that runtime coverage data exists only after the application has
      been started and stopped at least once. Otherwise, no data will be found
      and lcov will abort with an error mentioning that there are no
      data/.gcda files.

      The coverage runtime emits data (the .gcda files) in an atexit
      callback. If your application exits abnormally or crashes before
      the callback is executed, then no coverage data will be available.

      For further information on the gcc profiling mechanism, please
      consult the gcov man page.

      See :manpage:`lcov(1)` for more information - especially if your
      build/test environment is not trivial.

   ii) Python code:

      - install the Coverage.py module

      - execute your testcase to produce python coverage data::

            $ COVERAGE_FILE=./pycov.dat coverage run --append --branch \
                myPythonScript [my script args]

      - translate Python coverage data to LCOV format::

            $ py2lcov -o pycov.info [py2lcov_options] pycov.dat [x.dat]+

      See 'py2lcov --help' and the Coverage.py documentation for more
      information.

   iii) Perl code:

      - install the Devel::Cover module

      - execute your testcase to produce perl coverage data::

            $ perl -MDevel::Cover=-db,perlcov_db,-coverage,statement,branch,condition,subroutine,-silent,1 myPerlTest.pl [my script args]

      - translate Perl coverage data to LCOV format::

            $ perl2lcov --output perlcov.info perlcov_db [perl2lcov options]

      See ``perl2lcov --help`` and the ``Devel::Cover`` documentation for more
      information.

   iv) XML data (for example, generated by Cobertura):

      - translate XML coverage data to LCOV format::

            $ xml2lcov --output myData.info coverage.xml [xml2lcov options]

      See ``xml2lcov --help`` and the Cobertura documentation for more
      information.

   v) Java code, using JaCoCo:

      - execute your testcase with the JaCoCo agent attached, to produce a
        ``jacoco.exec`` execution data file

      - turn the execution data into an XML report::

            $ java -jar jacococli.jar report jacoco.exec \
                --classfiles build/classes --xml jacoco.xml

      - translate the XML report to LCOV format.  Unlike Cobertura data, JaCoCo
        data does not say where the source files are, so you have to::

            $ xml2lcov --output myData.info --source-directory src jacoco.xml

      Or let ``jacoco2lcov`` run both of those steps for you - and, if you name
      an ``lcov`` option such as ``--exclude`` or ``--filter`` (or ``--lcov``
      itself), the ``lcov`` command which applies it::

            $ jacoco2lcov --output myData.info --source-directory src \
                --classpath build/classes jacoco.exec

      See ``jacoco2lcov --help``, ``xml2lcov --help``, the ``xml2lcov``
      and ``jacoco2lcov`` man pages, and the JaCoCo
      documentation for more information.

b) Generate an HTML coverage report:

   Generate an HTML report, combining all of your LCOV data files::

       $ genhtml -o html_report app.info pycov.info perlcov.info

   Point the web browser of your choice to the resulting file:
   html_report/index.html.

   See :manpage:`genhtml(1)` for more details.

c) Generate a differential coverage report:

   See the example in ``.../example`` (run ``make test_differential``)
   as well as the examples in ``.../tests/genhtml``.



.. _section-5-linux-kernel:

5. How to access Linux kernel coverage data
===========================================

`Back to Table of Contents <#table-of-contents>`_

Requirements: Follow the Linux kernel coverage setup instructions at:

https://docs.kernel.org/dev-tools/gcov.html

As root, do the following:

a) Resetting counters::

       lcov --zerocounters

b) Capturing the current coverage state to a file::

       lcov --capture --output-file kernel.info

c) Getting HTML output::

       genhtml kernel.info

Point the web browser of your choice to the resulting index.html file.


.. _section-6-lcov-features:

6. LCOV Features
================

`Back to Table of Contents <#table-of-contents>`_

LCOV features and capabilities fall into 7 major categories:

a) Categorization

   This refers primarily to differential coverage categorization as
   well as date- and owner-binning. See https://arxiv.org/abs/2008.07947
   or https://ieeexplore.ieee.org/document/9438597 for a detailed
   description of the concepts.

   Differential categorization and binning are orthogonal in the sense
   that you can generate differential report without binning as well
   as 'vanilla' coverage reports with binning. See the above papers
   and :manpage:`genhtml(1)` for details.

   Related options:

     ``--baseline-file``, ``--diff-file``, ``--annotate-script``,
     ``--select-script``, ``--date-bins``, ``--date-labels``,
     ``--new-file-as-baseline``, ``--elide-path-mismatch``

b) Error handling

   A generic - but very simple - error handler has been added to the
   lcov tool suite. The error handler is used to report exceptions,
   and provides a mechanism for the user to ignore the particular
   message if desired. Note that ignoring certain errors can cause
   subsequent errors and/or can result in inconsistent or confusing
   coverage reports.
   See :manpage:`genhtml(1)`/:manpage:`lcov(1)`/:manpage:`geninfo(1)`
   for details.

   Note that some errors are unrecoverable - and cannot be suppressed or
   ignored.

   If environment variable ``LCOV_SHOW_LOCATION`` is set to a non-zero
   integer, then the error manager will emit more detailed debugging
   information into the error log. Higher values generate more
   information.
   More detail is useful to developers in case of a bug in lcov - but is
   unlikely to helpful to regular users.

   Related options:

     ``--ignore-error``, ``--expect-message-count``, ``--keep-going``,
     ``--msg-log``

c) Navigation and display

   Navigation aids such as hyperlinks to the first uncovered region,
   to the next uncovered region, etc. have been implemented. Similarly,
   new tables, new columns, and new links between tables enable the
   user to identify the author of particular code (covered or not
   covered), as well as the time period when the code was written.

   Collectively, these features help the user to quickly identify the
   cause of code coverage issues, and to then decide what to do.

   An option to generate a 'hierarchical' coverage report (which follows
   the source code directory structure) or 'flat' (all files in top level
   of two-level report) as well as various other small features (tooltip
   popups, user-specified HTML header, footer, and table labels, etc.) are
   also available.

   See :manpage:`genhtml(1)` for some details, as well as the
   'gendiffcov/simple' testcases for some examples.

   Related options:

     ``--baseline-title``, ``--baseline-date``, ``--current-date``,
     ``--flat``, ``--hierarchical``,
     ``--show-owners``, ``--show-noncode``, ``--show-navigation``,
     ``--show-proportion``,
     ``--suppress-aliases``, ``--simplify-script``

d) Data manipulation

   Filters are used to suppress or remove certain coverage artifacts -
   for example, branches generated by the compiler (*e.g.*, for exception
   handling). These artifacts can overwhelm the user code and obscure
   coverage features that are interesting to the user.

   Other options are used to focus on or to exclude certain sections
   of code and/or particular expressions, as well as to do regexp
   replacement of file names - possibly using case-insensitive comparison.
   (Path munging is useful primarily when the build structure does
   not exactly match the layout in your revision control system; this
   is common in large projects with reusable components.)

   During coverage data capture, the --build-directory option can be used
   to specify a search path, to find the .gcno (compile-time coverage data)
   file corresponding to a particular .gcda (runtime coverage data) file.
   Similarly, the --source-directory option can be used to specify a
   search path for source files.

   See the lcov/geninfo/genhtml man pages for a detailed description of
   the available filters and manipulation features.

   Related options:

     ``--include``, ``--exclude``, ``--erase-functions``, ``--omit-lines``,
     ``--substitute``, ``--filter``, ``--build-directory``,
     ``--source-directory``

.. _section-4e-callbacks:

e) Callbacks/customization

   The user can supply callbacks which are used to:

   i) interface with the revision control system - to determine source
      code differences between versions and to find the author
      and date of the most recent edits.

      Sample scripts:

      - Perforce: see ``p4diff``, ``p4annotate.pm``, ``p4annotate``
      - Git: see ``gitdiff``, ``gitblame.pm``, ``gitblame``

   ii) verify that source code versions are compatible - *e.g.*,
       before aggregating coverage data or displaying source code.

       Sample scripts: ``get_signature``, ``P4version.pm``, ``getp4version``,
       ``gitversion``, ``gitversion.pm``, and ``batchGitVersion.pm``

   iii) enforce a desired code coverage criteria

        Sample script: ``criteria.pm``, ``criteria``

   iv) find source files in more complicated environments - where
       simple substitutions become complicated or unwieldy.

   v) select a subset of coverage data to display - *e.g.*, to
      use in a code review which wants to concentrate on only
      the changes caused by a particular commit or range of commits,
      or to review changes in a particular release.

      Sample script: ``select.pm``

   vi) keep track of environment and other settings - to aid
       infrastructure debugging in more complicated use cases.

       Sample script: ``context.pm``

   vii) compress the 'function detail' table to improve readability
        by shortening long C++ template and function names.

        Sample script: ``simplify.pm``

   viii) use history from previous execution to improve runtime
         performance of current execution by improving load balancing.

         Sample script: ``history.pm``

   ix) mark particular branch expressions and/or MC/DC conditions as
       'unreachable' - so they are excluded from the coverage DB.

       Sample script: ``unreach.pm``

   The callback may be any desired script or executable - but there
   may be performance advantages if it is written as a Perl module.
   See the "Additional considerations" and "Callbacks and parallel
   execution" discussion in :manpage:`genhtml(1)`.

   See :manpage:`genhtml(1)`/:manpage:`lcov(1)`/:manpage:`geninfo(1)`
   for details.

   Note that the various sample scripts are found in the source code
   'scripts' directory, but are installed in the
   $LCOV_HOME/share/lcov/support-scripts directory of the release.

   Related options:

     ``--annotate-script``, ``--criteria-script``, ``--version-script``,
     ``--resolve-script``, ``--select-script``, ``--context-script``,
     ``--simplify-script``, ``--history-script``, ``--unreachable-script``

f) Performance

   lcov/genhtml/geninfo have been refactored to parallelize computation
   across multiple cores, if requested.
   In general, this provides speedup that is nearly linear in the number
   of cores.
   There is also an option to throttle parallelism to not exceed peak
   memory consumption constraints, as well as options to enable simple
   profile data collection - so you can see where time is going and
   thus to hint at potential optimizations. The 'spreadsheet.py'
   script can be used to view generated profile data.

   There are several configuration file options which can be used to
   tweak certain parallelization parameters to optimize performance
   for your environment in cases that the default behaviour is suboptimal.
   See :manpage:`lcovrc(5)` for more information.

   See :manpage:`genhtml(1)`/:manpage:`lcov(1)`/:manpage:`geninfo(1)`
   for details.

   Related options: ``--parallel``, ``--memory``, ``--profile``,
   ``--history-script``

g) Language/tool support

   Added ``llvm2lcov``, ``py2lcov``, ``perl2lcov``, ``xml2lcov``,
   ``jacoco2lcov``, and ``html2lcov``  scripts.

   - **llvm2lcov**:

     translates JSON coverage data generated by
     ``llvm-cov export -format=text ...`` to lcov format.

     See ``llvm2lcov --help`` and :manpage:`llvm2lcov(1)` for brief
     instruction on how to use the
     translator. Note that llvm2lcov uses a similar set of command line
     and configuration file options as lcov, genhtml, and geninfo.

   - **py2lcov**:

     translates python ``Coverage.py`` XML data to lcov format.
     See ``py2lcov --help`` and :manpage:`py2lcov(1)` for more information.

     See the Coverage.py documentation at https://coverage.readthedocs.io,
     as well as ``.../py2lcov --help``

   - **perl2lcov**:

     translates Perl ``Devel::Cover`` data to lcov format.

     See the Devel::Cover documentation at
     https://metacpan.org/pod/Devel::Cover
     to find out how to generate coverage data for Perl code.

     See ``perl2lcov --help`` and :manpage:`perl2lcov(1)` for brief
     instructions on how to use the translator.
     Note that perl2lcov uses a similar set of command line and
     config file options as lcov, genhtml, and geninfo.

   - **xml2lcov**:

     translates XML coverage data to lcov format.
     The XML data may come from Cobertura or similar tools, or from
     JaCoCo - the schema is deduced from the root element of the
     input file, and ``--format`` overrides the deduction.
     JaCoCo data does not say where the source files are, so
     ``--source-directory`` has to.

     See ``xml2lcov --help`` and :manpage:`xml2lcov(1)` for brief
     instructions on how to use the translator.
     See the Cobertura or JaCoCo documentation for directions on how
     to generate XML data.

   - **jacoco2lcov**:

     translates JaCoCo execution data to lcov format.
     This is a wrapper rather than a translator: it runs
     ``java -jar jacococli.jar report`` to produce a JaCoCo XML report,
     ``xml2lcov`` to translate it, and - when you have named an option for it
     to apply, or asked for it with ``--lcov`` - ``lcov -a`` to apply
     filtering, exclusions and the rest of the options which ``xml2lcov`` does
     not implement itself.  Each of the three steps remains available on its
     own.

     See ``jacoco2lcov --help`` and :manpage:`jacoco2lcov(1)`
     for brief instructions on how to use it.

   - **html2lcov**:

     walk LCOV-generated HTML coverage report to recover source code
     differences and baseline coverage data - to be used as input
     to generate differential coverage report after un-tracked code changes
     (*i.e.*, not available from a revision control tool).

     See ``html2lcov --help`` and :manpage:`html2lcov(1)` for brief
     instructions on how to use
     the translator.  In particular: this tool enables a relatively
     simple entry into differential coverage reporting.

   Other languages can be integrated using a similar approach.

In general, the new features and options are implemented uniformly in lcov,
genhtml, and other tools. Most of the features can be enabled/disabled
using either command line options or by setting defaults in your 'lcovrc'
file. See :manpage:`lcovrc(5)` for details.


.. _section-7-questions-comments:

7. Questions and comments
=========================

`Back to Table of Contents <#table-of-contents>`_

See the included man pages for more information on how to use the LCOV tools.

In case of further questions, feel free to open a new issue or discussion using
the issue tracker on the LCOV code repository site at:

https://github.com/linux-test-project/lcov


.. _section-8-filing-issue:

8. Filing a new issue
=====================

`Back to Table of Contents <#table-of-contents>`_

Before filing a new issue - and if you are using an LCOV release (as opposed
to using a clone of the github repo) - please verify whether the issue is
still present in the LCOV master version. See section 2, above for
directions on how to clone and install the most up-to-date LCOV version.

If possible, please include a testcase which illustrates the problem
when you file an issue.
Please describe your environment (platform, compiler, perl, and python
versions, etc.). Please include a detailed description of the issue:
what you were trying to do (your goal - not the mechanics of your
procedure), what you did (the mechanics of your procedure), the result
you wanted to see vs. what actually happened.
Depending on the issue, your testcase may need to include source code and
compile/link command lines, directions for how to run your example, the
command lines used to capture and generate your lcov reports, etc.
In other cases, the captured '.info' files may be sufficient to reproduce
the issue.
When in doubt: more is better than less.

If you cannot include a testcase - *e.g.*, because you feel that it is
sensitive or proprietary - then your detailed description is even more
important.
Note that, without an example, it may be difficult or impossible to
diagnose or fix the problem.

Bear in mind that you are asking for help from volunteers. Your
priority might not be their priority. Civility, consideration and politeness
go a long way.

Please check back and verify the fix and close the issue once it has
been addressed.
Again: remember that you are asking for help from volunteers.
Make sure that you are doing your part.
