==============================================================================
lcovrc - configuration file for |ToolName| tools: default options and settings
==============================================================================

:Manual section: 5
:Manual group: |ToolName| Configuration

NAME
----

lcovrc
 Configuration file for |ToolName| tools containing default options and
 settings.

DESCRIPTION
-----------

The *lcovrc* file contains configuration information for the ``lcov`` code
coverage tool (see ``lcov``\(1)).

The system-wide configuration file is located at *$|TOOL_NAME|_HOME/etc/lcovrc*.
This is typically either */etc/lcovrc* or */usr/local/etc/lcovrc* but may be
wherever you have installed the lcov package. To change settings for a single
user, place a customized copy of this file at location *\~/.lcovrc*. Where
available, command-line options override configuration file settings.

The *genhtml, lcov,* and *geninfo* commands also support the *\-\-config\-file*
option, which can be used to specify one or more files which should be used
instead of the system or user default rc files. Multiple options files may be
useful if you have both project- and team-specific common options and want to
ensure consistency across multiple users. If multiple \-\-config\-file options
are applied in the order they appear. Note that the "\-\-config\-file" option
name must be specified in full and cannot be abbreviated. An error will occur if
the option is not recognized.

Lines in a configuration file can either be:

- empty lines or lines consisting only of white space characters. These lines
  are ignored.

- comment lines which start with a hash sign ('#'). These are treated like empty
  lines and will be ignored.

- statements in the form 'key = value'.

- Values may be taken from environment variables via the syntax 'key = ...
  $ENV{ENV_VAR_NAME} ...'.

  The substring '$ENV{ENV_VAR_NAME}' is replaced by the value of the environment
  variable.

  One or more environment variables may be used to set the RC value. 'key' is
  ignored if any of the environment variables are not set in your user
  environment.

A list of valid statements and their description can be found in section
'OPTIONS' below.

``NOTE`` that there is no error checking of keys in the options file: spelling
errors are simply seen as values which are not used by some particular tool. If
you are unsure of whether your options file is read or its values applied, you
can use the *\-\-verbose \-\-verbose* flag to enable printing of option value
overrides. (The option appears twice to enable a higher level of verbosity.)

Both 'list' and 'scalar' (non list) options are supported in the lcovrc file.

For scalar (non list) options:

- if specified on the command line and in the lcovrc file, the value specified
  on the command line wins. The value from the RC file is ignored.

- Scalar options include: 'criteria\_script = ...', 'genhtml\_annotate\_script =
  ...', 'version\_script = ...', etc.

For list options:

- the RC file entry can be used multiple times; each use appends to the list.
  For example, the entry below will result in two 'omit' patterns which will
  both be checked:

  ::

    # note explicit start/end line markers in the regexp
    omit_lines = ^\\s+//\\s*MY_EXCLUDE_MARKER\\s*$
    # Note that the regexp below matches anywhere on the line
    omit_lines = NR_CM_DBG_PRINT

- If entries are specified on the command line, then the RC file entries are
  ignored: command line wins. If entries are specified in more than one RC file
  (*i.e.*, multiple \-\-config\-file arguments are supplied), then RC files are
  applied in order of appearance, and list entries are appended in order. For
  most list-type options, order is not important.

- list options include:

  ::

    filter = ...
    exclude = ...
    ignore = ...
    substitute = ...
    omit_lines = ...
    erase_functions = ...
    genhtml_annotate_script = ...

  *etc.* For a complete set of list options, see the documentation of each
  configuration option, below.

**Example configuration:**

Note that this example does not include all possible configuration options. In
general: (almost) all command line options can be specified in the configuration
file instead, whereas some configuration file options have no command line
equivalent.

See the OPTIONS section below for details.

::

  #
  # Example |ToolName| configuration file
  #
  # include some other config file
  #   e.g, user-specific options.  Note the environment variable expansion
  # config_file = $ENV{HOME}/.user_lcovrc
  #   or project specific - hard-coded from environment variable
  # config_file = /path/to/myproject/.lcovrc
  #   or in the current run directory
  # config_file = $ENV{PWD}/.lcovrc

  # External style sheet file
  #genhtml_css_file = gcov.css

  # Use 'dark' mode display (light foreground/dark background)
  # rather than default
  #genhtml_dark_mode = 1

  # Alternate header text to use at top of each page
  #genhtml_header = Coverage report for my project

  # Alternate footer text to use at the bottom of each page
  #genhtml_footer = My footer text

  # Coverage rate limits
  genhtml_hi_limit = 90
  genhtml_med_limit = 75

  # Ignore some errors (comma-separated list)
  #ignore_errors = empty,mismatch

  # Stop emitting message after this number have been printed
  # 0 == no limit
  max_message_count = 100

  # If nonzero, do not stop when an 'ignorable error' occurs - try
  #  to generate a result, however flawed.  This is equivalent to
  #  the '--keep-going' command line switch.
  # Default is 1:  stop when error occurs
  #stop_on_error = 1

  # If nonzero, treat warnings as error
  # note that ignored messages will still appear as warnings
  # Default is 0
  #treat_warning_as_error = 1

  # If set to non-zero, only issue particular warning once per file
  # Default is 1
  #warn_once_per_file = 1

  # extension associated with lcov trace files - glob match pattern
  # used as argument to 'find' - to find coverage files contained in
  # a directory argument
  #info_file_pattern = *.info

  # list of file extensions which should be treated as C/C++ code
  # (comma-separated list)
  #c_file_extensions = h,c,i,C,H,I,cpp,hpp,icc,cc,hh,cxx,hxx

  # list of file extensions which should be treated as RTL code
  # (*e.g.*, Verilog) (comma-separated list)
  #rtl_file_extensions = v,vh,sv

  # list of file extensions which should be treated as Java code
  #java_file_extensions = java

  # list of file extensions which should be treated as perl code
  #perl_file_extensions = pl,pm

  # list of file extensions which should be treated as python code
  #python_file_extensions = py

  # maximum number of lines to look at, when filtering bogus branch expressions
  # and when looking for multi-line statements
  #filter_lookahead = 5

  # if nonzero, bitwise operators '|', '&', '~' indicate conditional expressions
  #filter_bitwise_conditional = 1

  # if nonzero, '--filter blank' is applied to blank lines, regardless
  # of their hit count
  #filter_blank_aggressive = 1

  # if nonzero, the data of a statement which spans several lines is reported
  # on one line - termed the *anchor* or the *leader*, typically the first
  # (lowest numbered):  branch and MC/DC data on a line which does not itself
  # have a 'linecov' coverpoint is moved to the leader.
  # Further, if a middle line of the multi-line statement *has* a linecov
  # coverpoint and the count is 0 or is the same as the leader, then
  # the coverpoint on that middle line is removed (it may cause confusing
  # See :manpage:`geninfo(1)`
  #merge_continuation_lines = 1

  # if set, do not check branch/line consistency on lines holding a lambda
  #ignore_lambda_consistency = 1

  # Width of line coverage field in source code view
  genhtml_line_field_width = 12

  # Width of branch coverage field in source code view
  genhtml_branch_field_width = 16

  # Width of MC/DC coverage field in source code view
  genhtml_mcdc_field_width = 14

  # width of 'owner' field in source code view - default is 20
  genhtml_owner_field_width = 20
  # width of 'age' field in source code view - default is 5
  genhtml_age_field_width = 5

  # Width of overview image
  genhtml_overview_width = 80

  # Resolution of overview navigation
  genhtml_nav_resolution = 4

  # Offset for source code navigation
  genhtml_nav_offset = 10

  # Do not remove unused test descriptions if non-zero
  genhtml_keep_descriptions = 0

  # Do not remove prefix from directory names if non-zero
  genhtml_no_prefix = 0

  # Do not create source code view if non-zero
  genhtml_no_source = 0

  # Specify size of tabs
  genhtml_num_spaces = 8

  # Include color legend in HTML output if non-zero
  genhtml_legend = 0

  # Include HTML file at start of HTML output
  #genhtml_html_prolog = prolog.html

  # Include HTML file at end of HTML output
  #genhtml_html_epilog = epilog.html

  # Use custom HTML file extension
  #genhtml_html_extension = html

  # Compress all generated html files with gzip.
  #genhtml_html_gzip = 1

  # Include sorted overview pages
  genhtml_sort = 1

  # Order of the metric column groups in coverage tables
  #genhtml_metric_column_order = line,mcdc,branch,function,callgraph

  # Display coverage data in hierarchical directory structure
  # (rather than flat/3 level)
  #genhtml_hierarchical = 1

  # Display coverage data using 'flat' view
  #genhtml_flat_view = 1

  # Specify the character set of all generated HTML pages
  genhtml_charset=UTF-8

  # Allow HTML markup in test case description text if non-zero
  genhtml_desc_html=0

  # Specify the precision for coverage rates
  #genhtml_precision=1

  # Show missed counts instead of hit counts
  #genhtml_missed=1

  # group function aliases in report - see '--merge' section in :manpage:`genhtml(1)`
  #merge_function_aliases = 1

  # If set, suppress list of aliases in function detail table
  #suppress_function_aliases = 1

  # If set, show only the alias summary row on the caller and callee pages
  #  - do not show the individual alias groups
  #suppress_alias_groups = 0

  # If set, show a summary block above the alias groups of a function, and
  #   count its unique call sites in place of its groups
  #show_callgraph_summary = 1

  # If set, derive function end line from line coverpoint data - default ON
  #derive_function_end_line = 1

  # If set, derive function end lines for all file types.
  # By default, we derive end lines for C/C++ files only
  #
  #derive_end_line_all_files = 0

  # Maximum size of function (number lines) which will be checked by
  # '--filter trivial'
  #trivial_function_threshold = 5

  # Set threshold for hit count which tool should deem likely to indicate
  # a toolchain bug (corrupt coverage data)
  # excessive_count_threshold = number

  # Demangle C++ symbols
  # Call multiple times to specify command and command line arguments
  #  ('-Xlinker'-like behaviour)
  #demangle_cpp = c++filt

  # Location of the gcov tool
  #geninfo_gcov_tool = gcov

  # Adjust test names if non-zero
  #geninfo_adjust_testname = 0

  # Ignore testcase names in .info file
  forget_testcase_names = 0

  # Calculate and/or compute checksum for each line if non-zero
  checksum = 0

  # Enable libtool compatibility mode if non-zero
  geninfo_compat_libtool = 0

  # Specify whether to capture coverage data for external source
  # files
  #geninfo_external = 1

  # Specify whether to capture coverage data from compile-time data files
  # which have no corresponding runtime data.
  #geninfo_capture_all = 1

  # Use gcov's --all-blocks option if non-zero
  #geninfo_gcov_all_blocks = 1

  # Adjust 'executed' non-zero hit count of lines which contain no branches
  # and have attribute '"unexecuted_blocks": true'
  #geninfo_unexecuted_blocks = 0

  # Specify compatibility modes (same as \-\-compat option
  # of geninfo)
  #geninfo_compat = libtool=on, hammer=auto, split_crc=auto

  # Specify if geninfo should try to automatically determine
  # the base-directory when collecting coverage data.
  geninfo_auto_base = 1

  # Use gcov intermediate format? Valid values are 0, 1, auto
  geninfo_intermediate = auto

  # Specify if exception branches should be excluded from branch coverage.
  no_exception_branch = 0

  # Directory containing gcov kernel files
  lcov_gcov_dir = /proc/gcov

  # Location for temporary directories
  lcov_tmp_dir = /tmp

  # Show full paths during list operation if non-zero
  lcov_list_full_path = 0

  # Specify the maximum width for list output. This value is
  # ignored when lcov_list_full_path is non-zero.
  lcov_list_width = 80

  # Specify the maximum percentage of file names which may be
  # truncated when choosing a directory prefix in list output.
  # This value is ignored when lcov_list_full_path is non-zero.
  lcov_list_truncate_max = 20

  # Specify if function coverage data should be collected, processed, and
  # displayed.
  function_coverage = 1

  # Specify if branch coverage data should be collected, processed, and
  # displayed.
  branch_coverage = 0

  # Specify if Modified Condition / Decision Coverage data should be collected,
  #  processed, and displayed.
  mcdc_coverage = 0

  # Specify if callee (call site) data should be collected, processed, and
  # displayed.
  callgraph_coverage = 0

  # Specify whether a capture keeps the call sites of a function whose
  # callgraph info and gcov data do not describe the same calls.
  #callgraph_partial_data = 1

  # Specify whether the aliases of a function which the callgraph cannot tell
  # apart are merged into one.
  #collapse_callgraph_alias = 0

  # Specify how many names genhtml lists in the tooltip of a merged alias.
  #genhtml_alias_list_length = 10

  # Specify whether genhtml underlines a call in the source view only when the
  # text at the call's column names the callee.
  #strict_callee_match = 1

  # Ask lcov/genhtml/geninfo to return non-zero exit code if branch coverage is
  # below specified threshold percentage.
  #fail_under_branches = 75.0

  # Ask lcov/genhtml/geninfo to return non-zero exit code if line coverage is
  # below specified threshold percentage.
  #fail_under_lines = 97.5

  # Specify JSON module to use, or choose best available if
  # set to auto
  lcov_json_module = auto

  # Specify maximum number of parallel slaves
  # default: 1 (no parallelism)
  #parallel = 1

  # Specify maximum memory to use during parallel processing, in Mb.
  # Do not fork if estimated memory consumption exceeds this number.
  # default: 0 (no limit)
  #memory = 1024

  # Specify the number of consecutive fork() failures to allow before
  # giving up
  # max_fork_fails = 5

  # Seconds to wait after failing to fork() before retrying
  # fork_fail_timeout = 10

  # Throttling control:  specify a percentage of system memory to use as
  # maximum during parallel processing.
  # Do not fork if estimated memory consumption exceeds the maximum.
  # this value is used only if the maximum memory is not set.
  # default: not set
  #memory_percentage = 75

  # Character used to split list-type parameters
  #  - for example, the list of "--ignore_errors source,mismatch"
  # default: , (comma)
  #split_char = ,

  # use case insensitive compare to find matching files, for include/exclude
  #  directives, etc
  #case_insensitive = 0

  # read '.info' files - and genhtml udiff files - whose file names use the
  #  other platform's directory separator, translating them as they are read
  #cross_platform_read = 1

  # which platform's path convention this run works in:  auto, posix, windows,
  #  cygwin
  #path_style = auto

  # override line default line exclusion regexp
  #lcov_excl_line = LCOV_EXCL_LINE

  # override branch exclusion regexp
  #lcov_excl_br_line = LCOV_EXCL_BR_LINE

  # override exception branch exclusion regexp
  #lcov_excl_exception_br_line = LCOV_EXCL_EXCEPTION_BR_LINE

  # override start of exclude region regexp
  #lcov_excl_start = LCOV_EXCL_START

  # override end of exclude region regexp
  #lcov_excl_stop = LCOV_EXCL_STOP

  # override unreachable line default line exclusion regexp
  #lcov_unreachable_line = LCOV_UNREACHABLE_LINE

  # override start of unreachable region regexp
  #lcov_unreachable_start = LCOV_UNREACHABLE_START

  # override end of unreachable region regexp
  #lcov_unreachable_stop = LCOV_UNREACHABLE_STOP

  # override start of branch exclude region regexp
  #lcov_excl_br_start = LCOV_EXCL_BR_START

  # override start of exclude region regexp
  #lcov_excl_br_stop = LCOV_EXCL_BR_STOP

  # override start of exclude region regexp
  #lcov_excl_exception_br_start = LCOV_EXCL_EXCEPTION_BR_START

  # override start of exclude region regexp
  #lcov_excl_exception_br_stop = LCOV_EXCL_EXCEPTION_BR_STOP

  # override callgraph exclusion regexp
  #lcov_excl_callgraph_line = LCOV_EXCL_CALLGRAPH_LINE

  # override start of callgraph exclude region regexp
  #lcov_excl_callgraph_start = LCOV_EXCL_CALLGRAPH_START

  # override end of callgraph exclude region regexp
  #lcov_excl_callgraph_stop = LCOV_EXCL_CALLGRAPH_STOP


OPTIONS
-------

``config_file`` = *filename*
----------------------------

Include another config file.

Inclusion is equivalent to inserting the text from *filename* at this point in
the current file. As a result, settings from the included file are processed
after earlier settings in the current file, but before later settings from the
current file. As a result:

**Scalar options** set earlier in the current file are overridden by settings
from the included file, and scalar options from the included file are overridden
by later setting in the current file.

**Array options** from earlier in the current file appear before setting from
the included file, and array options from later in the current file appear
after.

Config file inclusion is recursive: an included config file may include another
file - and so on. Inclusion loops are not supported and will result in a *usage*
error.

The most common usecase for config file inclusion is so that a site-wide or
project-wide options file can include a user-specific or module-specific options
file - for example, as

::

   ...
   config_file = $ENV{HOME}/.lcovrc_user
   ...


``genhtml_css_file`` = *filename*
----------------------------------

Specify an external style sheet file. Use this option to modify the appearance
of the HTML output as generated by ``genhtml``. During output generation, a copy
of this file will be placed in the output directory.

This option corresponds to the \-\-css\-file command line option of ``genhtml``.

By default, a standard CSS file is generated.

``genhtml_header`` = *string*
-----------------------------

Specify header text to use at top of each HTML page.

This option corresponds to the \-\-header\-title command line option of
``genhtml``.

Default is "|ToolName| - (differential )? coverage report"

``genhtml_footer`` = *string*
-----------------------------

Specify footer text to use at bottom of each HTML page.

This option corresponds to the \-\-footer command line option of ``genhtml``.

Default is |ToolName| tool version string.

``genhtml_dark_mode`` = *0 | 1*
-------------------------------

If non-zero, display using light text on dark background rather than dark text
on light background.

This option corresponds to the \-\-dark\-mode command line option of
``genhtml``.

By default, a 'light' palette is used.

``genhtml_hi_limit``  = *hi_limit*
``genhtml_med_limit`` = *med_limit*
-----------------------------------

Specify coverage rate limits for classifying file entries. Use this option to
modify the coverage rates (in percent) for line, function and branch coverage at
which a result is classified as high, medium or low coverage. This
classification affects the color of the corresponding entries on the overview
pages of the HTML output:

::

  High:   hi_limit  <= rate <= 100        default color: green
  Medium: med_limit <= rate < hi_limit    default color: yellow
  Low:    0         <= rate < med_limit   default color: red

Defaults are 90 and 75 percent.

There are also options to configure different thresholds for line, branch,
function, and callgraph coverages. See below.

``genhtml_line_hi_limit``  = *line_hi_limit*
``genhtml_line_med_limit`` = *line_med_limit*
----------------------------------------------

Specify specific threshold for line coverage limits used to decide whether a
particular line coverage percentage is classified as high, medium, or low
coverage. If the line-specific values are not specified, then the default
*genhtml\_med\_limit* or *genhtml\_hi\_limit* values are used.

``genhtml_branch_hi_limit``  = *branch_hi_limit*
``genhtml_branch_med_limit`` = *branch_med_limit*
--------------------------------------------------

Specify specific threshold for branch coverage limits used to decide whether a
particular branch coverage percentage is classified as high, medium, or low
coverage. If the branch-specific values are not specified, then the default
*genhtml\_med\_limit* or *genhtml\_hi\_limit* values are used.

``genhtml_function_hi_limit``  = *function_hi_limit*
``genhtml_function_med_limit`` = *function_med_limit*
------------------------------------------------------

Specify specific threshold for function coverage limits used to decide whether a
particular function coverage percentage is classified as high, medium, or low
coverage. If the function-specific values are not specified, then the default
*genhtml\_med\_limit* or *genhtml\_hi\_limit* value is used.

``genhtml_callgraph_hi_limit``  = *callgraph_hi_limit*
``genhtml_callgraph_med_limit`` = *callgraph_med_limit*
--------------------------------------------------

Specify specific threshold for callee (call site) coverage limits used to decide
whether a particular callgraph coverage percentage is classified as high,
medium, or low coverage. If the callee-specific values are not specified, then
the default *genhtml\_med\_limit* or *genhtml\_hi\_limit* value is used.

``rtl_file_extensions`` = *str[,str]+*
--------------------------------------

Specify a comma-separated list of file extensions which should be assumed to be
RTL code (*e.g.*, Verilog).

If not specified, the default set is 'v,vh,sv,vhdl?'. There is no command line
option equivalent.

This option is used by genhtml and lcov.

``info_file_pattern`` = *str*
-----------------------------

Specify a glob-match pattern associated with lcov trace files (suitable as an
argument to 'find'. If not specified, the default is '\*.info'.

``c_file_extensions`` = *str[,str]+*
------------------------------------

Specify a comma-separated list of file extensions which should be assumed to be
C/C++ code.

If not specified, the default set is 'c,h,i,C,H,I,icc,cpp,cc,cxx,hh,hpp,hxx'. If
you want all files to be treated as C/C++ code, you can use:
*c\_file\_extensions = .\**

This parameter must be set from the lcovrc file or via the *\-\-rc name=value*
command line option; note that you may need to protect the value from shell
expansion in the latter case.

``java_file_extensions`` = *str[,str]+*
---------------------------------------

Specify a comma-separated list of file extensions which should be assumed to be
Java code.

If not specified, the default set is 'java'. If you want all files to be treated
as Java code, you can use: *java\_file\_extensions = .\**

This parameter must be set from the lcovrc file or via the *\-\-rc name=value*
command line option; note that you may need to protect the value from shell
expansion in the latter case.

``perl_file_extensions`` = *str[,str]+*
---------------------------------------

Specify a comma-separated list of file extensions which should be assumed to be
Perl code.

If not specified, the default set is 'pl,pm'. If you want all files to be
treated as Perl code, you can use: *perl\_file\_extensions = .\**

This parameter must be set from the lcovrc file or via the *\-\-rc name=value*
command line option; note that you may need to protect the value from shell
expansion in the latter case.

``python_file_extensions`` = *str[,str]+*
-----------------------------------------

Specify a comma-separated list of file extensions which should be assumed to be
Python code.

If not specified, the default set is 'py'. If you want all files to be treated
as Python code, you can use: *python\_file\_extensions = .\**

This parameter must be set from the lcovrc file or via the *\-\-rc name=value*
command line option; note that you may need to protect the value from shell
expansion in the latter case.

A file whose extension is not in any of the *\*\_file\_extensions* lists - a
script such as *bin/genhtml*, for example - is assumed to be Perl code if its
first line is a *#!* line which calls *perl* (*#!/usr/bin/perl*,
*#!/usr/bin/env perl*, *#!/usr/bin/perl5.26 -w*, ...), and Python code if it
calls *python* (*python3*, ...).  The file is read so that the first line
can be checked only when a
filter which reads the source is enabled - *\-\-filter region*,
*branch\_region*, *callgraph\_region*, *branch*, *blank*, *brace*, *line*,
*range*, *initializer*, *directive*, *trivial*, or *\-\-omit\-lines* - so
that exclusion markers in such a script are honored.

``filter_lookahead`` = *integer*
--------------------------------

Specify the maximum number of lines to look at when filtering bogus branch
expressions, and when identifying multi-line statemests (see the
*merge_continuation_lines* option, below). A larger number may catch more
cases, but will increase execution time.

If not specified, the default set is 10. There is no command line option
equivalent.

``filter_bitwise_conditional`` = *0|1*
---------------------------------------

If set to non-zero value, bogus branch filtering will assume that expressions
containing bitwise operators '&', '|', '~' are conditional expressions - and
will not filter them out.

If not specified, the default set is 0 (do not treat them as conditional). There
is no command line option equivalent.

This option is used by genhtml and lcov.

``filter_blank_aggressive`` = *0|1*
-----------------------------------

If set to non-zero value, then blank source lines will be ignored whether or not
their 'hit' count is zero. See the *\-\-filter blank* section in
:manpage:`genhtml(1)`.

If not specified, the default set is 0 (filter blank lines only if they are not
hit). There is no command line option equivalent.

``ignore_errors`` = *message_type(,message_type)\**
----------------------------------------------------

Specify a message type which should be ignored.

This option can be used multiple times in the lcovrc file to ignore multiple
message types.

This option is equivalent to the \-\-ignore\-errors option to geninfo, genhtml,
or lcov. Note that the lcovrc file message list is not applied (those messages
NOT ignored) if the '\-\-ignore\-errors' command line option is specified.

This option is used by genhtml, lcov, and geninfo.

``ignore_unreachable_flag`` = *0 | 1*
-------------------------------------

When parsing a trace file, ignore 'unreachable' flags on branch expressions and
MC/DC conditions - effectively, treating them as reachable.

Note that the *ignore\_unreachable\_flag* is used only when reading a trace
file. It has no effect on unreachable flags set by your *unreachable\_script*
callback. See the *unreachable\_script* section, below.

This option is used by genhtml, lcov, and geninfo.

``expect_message_count`` = *message_type:expr(,message_type:expr)\**
---------------------------------------------------------------------

Specify a constraint on the number of messages of one or more types which are
expected to be produced during tool execution. If the constraint is not true, an
error of type *count* will be generated.

Multiple constraints can be specified using a comma-separated list or by using
the option multiple times.

Substitutions are performed on the expression before it is evaluated:

For example:

-  ``expect_message_count = inconsistent : %C == 5``

   says that you expect exactly 5 messages of this type

-  ``expect_message_count inconsistent : %C > 6 && %C <= 10``

   says that you expect the number of messages to be in the range (6:10].

This option is useful if errors are caused by conditions that you cannot fix -
for example, due to inconsistent coverage data generated by your toolchain. In
those scenarios, you may decide:

-  to exclude the offending code, or

-  to exclude the entire offending file(s), or

-  to ignore the messages, either by converting them to warnings or suppressing
   them entirely.

In the latter case, this option provides some additional safety by warning you
when the count differs due to some change which occurred, giving you the
opportunity to diagnose the change and/or to review message changes.

This option is equivalent to the *\-\-expect\-message\-count* command line flag.

``max_message_count`` = *integer*
---------------------------------

Set the maximum number of warnings of any particular type which should be
emitted. This can be used to reduce the size of log files.

No more warnings will be printed after this number is reached. 0 (zero) is
interpreted as 'no limit'.

This option is used by genhtml, lcov, and geninfo.

``message_log`` = *filename*
----------------------------

Specify location to store error and warning messages (in addition to writing to
STDERR). If not specified, then the default location is used.

This attribute is equivalent to the *\-\-msg\-log* command line option. The
command line option takes precedence if both are specified.

``stop_on_error`` =  *0|1*
--------------------------

If set to 0, tell the tools to ignore errors and keep going to try to generate a
result - however flawed or incomplete that result might be. Note that some
errors cannot be ignored and that ignoring some errors may lead to other errors.

The tool will return a non-zero exit code if one or more errors are detected
during execution when *stop\_on\_error* is disabled. That is, the tool will
continue execution in the presence of errors but will return an exit status.

This is equivalent to the *'\-\-keep\-going'* command line option.

Default is 1: stop when error occurs.

If the *'ignore\_error msgType'* option is also used, then those messages will
be treated as warnings rather than errors (or will be entirely suppressed if the
message type appears multiple times in the ignore_messages option). Warnings do
not cause a non-zero exit status.

This option is used by genhtml, lcov, and geninfo.

``treat_warning_as_error`` =  *0|1*
-----------------------------------

If set to 1, tell the tools that messages which are normally treated as warnings
(*e.g.,* certain usage messages) should be treated as errors.

Note that ignored messages will still appear as warnings: see the
*ignore\_errors* entry, above.

This option is used by genhtml, lcov, and geninfo.

``warn_once_per_file`` =  *0|1*
--------------------------------

If set to 1, tell the tools to emit certain errors only once per file (rather
than multiple times, if the issue occurs multiple times in the same file).

Default is 1: do not report additional errors.

This option is used by genhtml, lcov, and geninfo.

``check_data_consistency`` =  *0|1*
-----------------------------------

If set to 1, tell the tools to execute certain data consistency checks - *e.g.,*
that function with a non-zero hit count contains at least one line with a
non-zero hit count - and vice versa.

It may be useful to use this option to disable checking if you have inconsistent
legacy data and have no way to correct or exclude it.

Default is 1: execute consistency checks.

See the *Data consistency* section of :manpage:`geninfo(1)` for a description
of the checks, and of the settings which control them.

This option is used by genhtml, lcov, and geninfo.

``fix_function_counts`` = *0|1*
-------------------------------

If set to 1, then inconsistent function coverage data in which the
function is hit but none of its constituent lines are hit or vice versa
(function not hit but some constituent line is hit) is updated to match
the constituent line data.

Also see ``ignore_lambda_consistency`` section of this page.

Default is 1:  fix the inconsistency.

``merge_continuation_lines`` =  *0|1*
-------------------------------------

If set to 1, report the data of a statement which spans several lines
(typically, an expression or a condition split across lines) on the first or,
failing that, the last line of the statement:

- move branch and MC/DC data on a line which has no line coverpoint to that
  line, and check that the counts on that line agree afterward;
- remove the line coverpoint of a later line of the statement if the later
  line's hit count is 0, or if both lines are hit and the later line's hit
  count is less than or equal to that line's, and move its branch and MC/DC
  data to that line;
- with callgraph coverage, count a call which is written on a line of the
  statement which has no line coverpoint with that line, while still showing
  it where it is written.
- move the line coverpoint of the statement to its first line, and record
  the statement's last line in the coverpoint's ``DA:`` record (its *span*);
  genhtml uses the span to categorize, date and attribute the statement as a
  whole - see *Statement spans* in :manpage:`genhtml(1)`.  Spans which are
  present in the coverage data file when it it read are retained and appled -
  regardless of whether this option is enabled.

The data is moved only when the source shows for certain which statement the
line belongs to.

At the end of the run, the number of continuation line coverpoints which were
removed and the number of statement lines they were merged into are reported
(unless ``-q -q`` is specified).  For example, if the coverpoints of lines 3
and 4 are merged into line 2, then 2 lines were merged into 1 statement line.

This option has an effect only if *check_data_consistency* is enabled.

See the *Data consistency* section of :manpage:`geninfo(1)` for details.

Default is 0: leave the data as it is.

``ignore_lambda_consistency`` =  *0|1*
--------------------------------------

If set to 1, do not check that the line hit count and the branch hit counts of
a line which holds a lambda agree:  a lambda body may be on the line which
defines it, so the counts need not be about the same code.
For the same reason, do not check that the hit count of the lambda function
matches the count of the line on which it is declared.

This setting applies to C/C++ and Java code.

See the *Data consistency* section of :manpage:`geninfo(1)` for details.
Also see the ``fix_function_counts`` section of this page.

Default is 0: check lines which hold a lambda.

This option is used by genhtml, lcov, and geninfo.

``genhtml_line_field_width`` = *number_of_characters*
------------------------------------------------------

Specify the width (in characters) of the source code view column containing line
coverage information.

Default is 12.

``genhtml_branch_field_width`` = *number_of_characters*
--------------------------------------------------------

Specify the width (in characters) of the source code view column containing
branch coverage information.

Default is 16.

``genhtml_mcdc_field_width`` = *number_of_characters*
------------------------------------------------------

Specify the width (in characters) of the source code view column containing
MC/DC coverage information.

Default is 14.

``genhtml_owner_field_width`` = *number_of_characters*
-------------------------------------------------------

Specify the width (in characters) of the source code view column containing
owner information (as reported by your annotation script. This option has an
effect only if you are using a source annotation script: see the
\-\-annotation-script option in :manpage:`genhtml(1)`.

Default is 20.

``genhtml_age_field_width`` = *number_of_characters*
------------------------------------------------------

Specify the width (in characters) of the source code view column containing age
of the corresponding block (as reported by your annotation script). This option
has an effect only if you are using a source annotation script: see the
\-\-annotation-script option in :manpage:`genhtml(1)`.

Default is 5.

``genhtml_frames`` = *0 | 1*
----------------------------

Specify whether the source detail view should display a navigable/clickable
code coverage overview image on the left hand side of the page.
See the *\-\-frames* entry in :manpage:`genhtml(1)`.

``genhtml_overview_width`` = *pixel_size*
------------------------------------------

Specify the width (in pixel) of the overview image created when generating HTML
output using the \-\-frames option of ``genhtml``.

Default is 80.

``genhtml_nav_resolution`` = *lines*
------------------------------------

Specify the resolution of overview navigation when generating HTML output using
the \-\-frames option of ``genhtml``. This number specifies the maximum
difference in lines between the position a user selected from the overview and
the position the source code view is scrolled to.

Default is 4.

``genhtml_nav_offset`` = *lines*
--------------------------------

Specify the overview navigation line offset as applied when generating HTML
output using the \-\-frames option of ``genhtml``.

Clicking a line in the overview image should show the source code view at a
position a bit further up, so that the requested line is not the first line in
the window. This number specifies that offset.

Default is 10.

``genhtml_keep_descriptions`` = *0 | 1*
---------------------------------------

If non-zero, keep unused test descriptions when generating HTML output using
``genhtml``.

This option corresponds to the \-\-keep\-descriptions option of ``genhtml``.

Default is 0.

``genhtml_no_prefix`` = *0 | 1*
--------------------------------

If non-zero, do not try to find and remove a common prefix from directory names.

This option corresponds to the \-\-no\-prefix option of ``genhtml``.

Default is 0.

``genhtml_no_source`` = *0 | 1*
--------------------------------

If non-zero, do not create a source code view when generating HTML output using
``genhtml``.

This option corresponds to the \-\-no\-source option of ``genhtml``.

Default is 0.

``genhtml_num_spaces`` = *num*
-------------------------------

Specify the number of spaces to use as replacement for tab characters in the
HTML source code view as generated by ``genhtml``.

This option corresponds to the \-\-num\-spaces option of ``genhtml``.

Default is 8.

``genhtml_legend`` = *0 | 1*
-----------------------------

If non-zero, include a legend explaining the meaning of color coding in the HTML
output as generated by ``genhtml``.

This option corresponds to the \-\-legend option of ``genhtml``.

Default is 0.

``genhtml_html_prolog`` = *filename*
------------------------------------

If set, include the contents of the specified file at the beginning of HTML
output.

This option corresponds to the \-\-html\-prolog option of ``genhtml``.

Default is to use no extra prolog.

``genhtml_html_epilog`` = *filename*
------------------------------------

If set, include the contents of the specified file at the end of HTML output.

This option corresponds to the \-\-html\-epilog option of ``genhtml``.

Default is to use no extra epilog.

``genhtml_html_extension`` = *extension*
----------------------------------------

If set, use the specified string as filename extension for generated HTML files.

This option corresponds to the \-\-html\-extension option of ``genhtml``.

Default extension is "html".

``genhtml_html_gzip`` = *0 | 1*
--------------------------------

If set, compress all html files using gzip.

This option corresponds to the \-\-html\-gzip option of ``genhtml``.

Default extension is 0.

``genhtml_sort`` = *0 | 1*
---------------------------

If non-zero, create overview pages sorted by coverage rates when generating HTML
output using ``genhtml``.

This option can be set to 0 by using the \-\-no\-sort option of ``genhtml``.

Default is 1.

``genhtml_metric_column_order`` = *metric[,metric...]*
-------------------------------------------------------

The order of the metric column groups in the coverage tables of the HTML
report:  the file and directory tables (including the tables keyed by owner
and by date, and their detail rows) and the function table of each source
file.  The metrics are ``line``, ``mcdc``, ``branch``, ``function`` and
``callgraph``.  The names are not case sensitive.

A table sorted by name is in this order.  A table sorted by a metric shows
that metric's columns first - so the metric which the reader sorted by is
easy to find in a wide table - followed by the others in the specified order.

A metric which is omitted from the list follows the listed metrics,
in the default order.  Disabled or empty metrics (*i.e.*, with no associated
data) do not appear in the tables.

In the function table, ``callgraph`` represents the two callgraph columns
(Callers, then Callgraph).

A name which is not a metric, or a metric named more than once, is an
error of type ``usage``.  If that error is ignored, the default order is used.

Default order is ``line,mcdc,branch,function,callgraph``.

``genhtml_hierarchical`` = *0 | 1*
-----------------------------------

If non-zero, the HTML report will follow the hierarchical directory structure of
the source code.

This option is equivalent to using the \-\-hierarchical command line option of
``genhtml``. 'Hierarchical' and 'flat' views are mutually exclusive.

Default is 0.

``genhtml_flat_view`` = *0 | 1*
--------------------------------

If non-zero, the top-level HTML table will contain all of the files in the
project and there will be no intermediate directory pages.

This option is equivalent to using the \-\-flat command line option of
``genhtml``. 'Hierarchical' and 'flat' views are mutually exclusive.

Default is 0.

``genhtml_show_navigation`` = *0 | 1*
--------------------------------------

If non-zero, the 'source code' view summary table will contain hyperlinks from
the number to the first source line in the corresponding category ('Hit' or 'Not
hit') in the non-differential coverage report. Source code hyperlinks are always
enabled in differential coverage reports.

This option is equivalent to using the \-\-show\-navigation command line option
of ``genhtml``.

Default is 0.

``genhtml_show_owner_table`` = *0 | 1 | all*
---------------------------------------------

If non-zero, equivalent to the genhtml *\-\-show\-owners* flag: see
:manpage:`genhtml(1)` for details.

Default is 0.

``compact_summary_tables`` = *0 | 1*
------------------------------------

If non-zero, suppress the 'Total' row in the 'date' and 'owner' summary table if
there is only one element in the corresponding bin.

When there are a large number of files with a single author, this can cut the
summary table size by almost half.

Default is 1 (enabled).

``owner_table_entries`` = *integer*
-----------------------------------

This option is used to tell genhtml the number of 'owner' table entries to
retain in the summary table (at the top of the page) if owner table truncation
is requested. Authors are sorted by quantity of un-exercised code - so elided
entries will be smaller offenders: maximal offenders are retained. If the option
is not set, then owner tables are not truncated.

This option has no effect unless *genhtml \-\-show\-owners* is enabled. See the
*\-\-show-owners* option in :manpage:`genhtml(1)` for details.

Default is not set (*i.e.,* do not truncate owner tables).

``truncate_owner_table`` = *comma_separated_list*
--------------------------------------------------

This option is used to tell genhtml whether to truncate the 'owner' table at the
top, directory, or file level. This option acts together with the
*owner\_table\_entries* parameter to determine how many author entries are
retained.

This option has no effect unless *genhtml \-\-show\-owners* is enabled and and
the *owner\_table\_entries* configuration is set.

If this option is set multiple times in the lcovrc file, the values are combined
to form the list of levels where truncation will occur. Similarly, if this
option is not set and *owner\_table\_entries* is set, then the table will be
truncated everywhere.

See the *\-\-show-owners* option in :manpage:`genhtml(1)` for details.

Default is to not truncate the list.

``genhtml_show_noncode_owners`` = *0 | 1*
-----------------------------------------

If non-zero, equivalent to the genhtml *\-\-show\-noncode* flag: see
:manpage:`genhtml(1)` for details.

Default is 0.

``genhtml_show_function_proportion`` = *0 | 1*
----------------------------------------------

If nonzero, add column to "function coverage detail" table to show the
proportion of lines and branches within the function which are exercised.

This option is equivalent to using the \-\-show\-proportion command line option
of ``genhtml``.

Default is 0.

``genhtml_synthesize_missing`` = *0 | 1*
----------------------------------------

If non-zero, equivalent to the genhtml *\-\-synthesize\-missing* flag: see
:manpage:`genhtml(1)` for details.

Default is 0.

``genhtml_charset`` = *charset*
--------------------------------

Specify the character set of all generated HTML pages.

Use this option if the source code contains characters which are not part of the
default character set. Note that this option is ignored when a custom HTML
prolog is specified (see also ``genhtml_html_prolog``).

Default is UTF-8.

``demangle_cpp`` = *c++filt*
-----------------------------

If set, this option tells genhtml/lcov/geninfo to demangle C++ function names in
function overviews, and gives the name of the tool used for demangling. Set this
option to one if you want to convert C++ internal function names to human
readable format for display on the HTML function overview page.

If the *demangle\_cpp* option is used multiple times, then the arguments are
concatenated when the callback is executed - similar to how the gcc *\-Xlinker*
parameter works. This provides a possibly easier way to pass arguments to your
tool, without requiring a wrapper script. In that case, your callback will be
executed as: *| tool\-0 'tool\-1; ...* Arguments are quoted when passed to the
shell, in order to handle parameters which contain spaces.

Note that the demangling tool is called via a pipe, and is expected to read from
stdin and write to stdout.

This option corresponds to the \-\-demangle\-cpp command line option of
``genhtml``.

Default is not set (C++ demangling is disabled).

``genhtml_desc_html`` = *0 | 1*
--------------------------------

If non-zero, test case descriptions may contain HTML markup.

Set this option to one if you want to embed HTML markup (for example to include
links) in test case descriptions. When set to zero, HTML markup characters will
be escaped to show up as plain text on the test case description page.

Default is 0.

``genhtml_precision`` =  *1 | 2 | 3 | 4*
-----------------------------------------

Specify how many digits after the decimal-point should be used for displaying
coverage rates.

Default is 1.

``merge_function_aliases`` =  *0 | 1*
-------------------------------------

If non-zero, group function aliases in the function detail table. See
:manpage:`genhtml(1)`.

Default is 0.

``genhtml_missed`` =  *0 | 1*
------------------------------

If non-zero, the count of missed lines, functions, or branches is shown as
negative numbers in overview pages.

Default is 0.

``suppress_function_aliases`` = *0 | 1*
---------------------------------------

If non-zero, do not show aliases in the function detail table.

If nonzero, implies that ``merge_function_aliases`` is enabled. See :manpage:`genhtml(1)` for more details.

Default is 0.

``derive_function_end_line`` =  *0 | 1*
----------------------------------------

If non-zero, use 'line' coverage data to deduce the end line of each function
definition. This is useful when excluding certain functions from your coverage
report. See the *\-\-erase\-functions,* *\-\-filter trivial* and *\
\-\-show\-proportion* options.

Default is 1.

This option is not required if you are using gcc/9 or newer; these versions
report function begin/end lines directly.

Note that end lines are derived only for C/C++ files unless the
*derive\_function\_end\_lines\_all\_files* option is enabled; see the
*c\_file\_extensions* setting, above, for the list of extensions used to
identify C/C++ these files.

Lambda functions are ignored during end line computation. Note that lambdas are
identified via function name matching - so you must enable demangling if your
toolchain is too old to report demangled names in the GCOV output. See the
*demangle\_cpp* setting, above.

For languages other than C/C++: end-line derivation may compute the wrong
value - *e.g.,* in cases where there are lines of code in global scope following
some function definition. In this case, lcov will incorrectly associate the
following code with the preceding function.

If this creates problems - for example, causes lcov to warn about inconsistent
coverage data - then there are several possible workarounds:

-  disable end-line derivation - *e.g.,* via *\-\-rc
   derive_function_end_line=0*.

-  exclude the offending code and/or then entire associated file.

-  ignore the error message, *e.g.,* via the *\-\-ignore\-errors* command line
   option

-  disable coverage DB consistency checks - *e.g.,* via *\-\-rc
   check_data_consistency=0*.

``derive_function_end_line_all_files`` =  *0 | 1*
-------------------------------------------------

If non-zero, derive end lines for all functions, regardless of source language.
By default, end lines are computed only in C/C++ files.

This option has no effect if *derive\_function\_end\_lines* is disabled.

Default is 0 (disabled).

``trivial_function_threshold`` =  *integer*
-------------------------------------------

Set the maximum size of function (in number of lines) which will be checked by
*\-\-filter trivial filter.*

Default is 5.

``excessive_count_threshold`` = *number*
----------------------------------------

Set the threshold for hit count that lcov deems excessive/unlikely/indicating a
bug somewhere in your toolchain.

For example, it is unlikely that your job can run long enough to rack up tens of
billions of hits.

Message type ``excessive`` is used to report potential issue - see
:manpage:`genhtml(1)`, :manpage:`lcov(1)`, and :manpage:`geninfo(1)`.

Default is not set. (Do not check for excessive counts.)

``geninfo_gcov_tool`` = *path_to_gcov*
---------------------------------------

Specify the location of the gcov tool (see ``gcov``\(1)) which is used to
generate coverage information from data files.

This option can be used multiple times - *e.g.*, to add arguments to the gcov
callback. See :manpage:`geninfo(1)` for details.

``geninfo_adjust_testname`` = *0 | 1*
-------------------------------------

If non-zero, adjust test names to include operating system information when
capturing coverage data.

Default is 0.

``forget_testcase_names`` = *0 | 1*
-----------------------------------

If non-zero, ignore testcase names in .info file. This may improve performance
and reduce memory consumption if user does not need per-testcase coverage
summary in coverage reports.

This is equivalent to the "\-\-forget\-test\-names" lcov/genhtml option.

Default is 0.

``checksum`` = *0 | 1*
-----------------------

If non-zero, generate source code checksums when capturing coverage data.
Checksums are useful to prevent merging coverage data from incompatible source
code versions but checksum generation increases the size of coverage files and
the time used to generate those files.

This option can be overridden by the \-\-checksum and \-\-no\-checksum command
line options.

Default is 0.

Note that this options is somewhat subsumed by the *version\_script* option -
which does something similar, but at the 'whole file' level.

``geninfo_compat_libtool`` = *0 | 1*
-------------------------------------

If non-zero, enable libtool compatibility mode. When libtool compatibility mode
is enabled, lcov will assume that the source code relating to a .da file located
in a directory named ".libs" can be found in its parent directory.

This option corresponds to the \-\-compat\-libtool and \-\-no\-compat\-libtool
command line option of ``geninfo``.

Default is 1.

``geninfo_external`` = *0 | 1*
--------------------------------

If non-zero, capture coverage data for external source files.

External source files are files which are not located in one of the directories
(including sub-directories) specified by the \-\-directory or
\-\-base\-directory options of ``lcov / geninfo``. Also see the *\-\-follow*
option and the *geninfo\_follow\_symlinks* and *geninfo\_follow\_file\_links*
for additional path controls.

Default is 1.

``geninfo_capture_all`` = *0 | 1*
---------------------------------

If non-zero, capture coverage data from both runtime data files as well as
compile time data files which have no corresponding runtime data. See the
*\-\-all* flag description in ``man(1) geninfo`` for more information.

Default is 0: do not process bare compile-time data files.

``geninfo_external`` = *0 | 1*
--------------------------------

If non-zero, capture coverage data for external source files.

External source files are files which are not located in one of the directories
(including sub-directories) specified by the \-\-directory or
\-\-base\-directory options of ``lcov / geninfo``. Also see the *\-\-follow*
option and the *geninfo\_follow\_file\_links* for additional path controls.

Default is 1.

``geninfo_follow_symlinks`` = *0 | 1*
--------------------------------------

Equivalent to the lcov/geninfo *\-\-follow* command line option. See
:manpage:`geninfo(1)` for details.

Default is 0: do not modify follow symbolic links.

``geninfo_follow_file_links`` = *0 | 1*
----------------------------------------

If non-zero and the lcov/geninfo *\-\-follow* command line option is specified,
then source file pathnames which contain symlinks are resolved to their actual
target. Note that the parent directory of the link target may be considered
'external' and thus be removed by the *\-\-no\-external* flag.

Default is 0: do not modify pathnames.

``geninfo_gcov_all_blocks`` = *0 | 1*
--------------------------------------

If non-zero, call the gcov tool with option --all-blocks.

Using --all-blocks will produce more detailed branch coverage information for
each line. Set this option to zero if you do not need detailed branch coverage
information to speed up the process of capturing code coverage or to work around
a bug in some versions of gcov which will cause it to endlessly loop when
analyzing some files.

Default is 1.

``geninfo_unexecuted_blocks`` = *0 | 1*
-----------------------------------------

gcov marks a line which contains a block that was never executed. Such a line
with a non-zero count is consistent if the block is one of its branches, or
the target of a branch of the statement it is part of. With gcov 14 and
later, that is a branch which was not taken and whose target is one of the
line's blocks; with earlier versions, it is assumed if the nearest line before
it which has a line coverpoint has branch data - see *Statement merging* in
:manpage:`geninfo(1)`. Otherwise geninfo reports it as an *inconsistent*
warning.

If non-zero, set the 'hit' count of such a line to zero instead: assume that
it was not executed.

The check is made only when branch coverage is enabled. It is not made for
data read in the intermediate text format of gcov versions 5 to 7 (see
``geninfo_intermediate``): that format does not mark the line.

Default is 0.

``geninfo_compat`` = *mode=value[, mode=value,...]*
----------------------------------------------------

Specify that geninfo should enable one or more compatibility modes when
capturing coverage data.

This option corresponds to the \-\-compat command line option of ``geninfo``.

Default is 'libtool=on, hammer=auto, split_crc=auto'.

``geninfo_adjust_src_path`` = *pattern* ``=>`` *replacement*
``geninfo_adjust_src_path`` = *pattern*
----------------------------------------

Adjust source paths when capturing coverage data.

Use this option in situations where geninfo cannot find the correct path to
source code files of a project. By providing a *pattern* in Perl regular
expression format (see ``perlre``\(1)) and an optional replacement string, you
can instruct geninfo to remove or change parts of the incorrect source path.

**Example:**

1. When geninfo reports that it cannot find source file

   ::

       /path/to/src/.libs/file.c

   while the file is actually located in

   ::

       /path/to/src/file.c

   use the following parameter:

   ::

       geninfo_adjust_src_path = /.libs

   This will remove all "/.libs" strings from the path.

2. When geninfo reports that it cannot find source file

   ::

       /tmp/build/file.c

   while the file is actually located in

   ::

       /usr/src/file.c

   use the following parameter:

   ::

       geninfo_adjust_src_path = /tmp/build => /usr/src

   This will change all "/tmp/build" strings in the path to "/usr/src".

The *adjust\_src\_path* option is similar to the *substitution = ...* option -
which is somewhat more general and allows you to specify multiple substitution
patterns. Also see the *resolve\_script* option.

``source_directory`` = *dirname*
--------------------------------

Add 'dirname' to the list of places to look for source files. Also see the
*\-\-source\-directory* entry in 
:manpage:`lcov(1)`, :manpage:`geninfo(1)`, and :manpage:`genhtml(1)`.

For relative source file paths *e.g.,* found in some *tracefile* or in gcov
output, first look for the path from 'cwd' (where genhtml was invoked) and then
from each alternate directory name in the order specified. The first location
matching location is used.

This option can be specified multiple times, to add more directories to the
source search path.

Note that the command line option overrides the RC file entries (if any).

``build_directory`` = *dirname*
--------------------------------

Add 'dirname' to the list of places to look for matching GCNO files (geninfo) or
source file soft links (genhtml). See the *\-\-build\-directory* description in
:manpage:`geninfo(1)` and :manpage:`genhtml(1)`.

This option can be specified multiple times, to add more directories to the
source search path.

Note that the command line option overrides the RC file entries (if any).

``geninfo_auto_base`` = *0 | 1*
--------------------------------

If non-zero, apply a heuristic to determine the base directory when collecting
coverage data.

Use this option when using geninfo on projects built with libtool or similar
build environments that work with multiple base directories, *i.e.*
environments, where the current working directory when invoking the compiler is
not the same directory in which the source code file is located, and in
addition, is different between files of the same project.

Default is 1.

``geninfo_intermediate`` = *0 | 1 | auto*
------------------------------------------

Specify whether to use gcov intermediate format

Use this option to control whether geninfo should use the gcov intermediate
format while collecting coverage data. The use of the gcov intermediate format
should increase processing speed. It also provides branch coverage data when
using the \-\-initial command line option.

Valid values are 0 for off, 1 for on, and "auto" to let geninfo automatically
use immediate format when supported by gcov.

Default is "auto".

``no_exception_branch`` = *0 | 1*
---------------------------------

Specify whether to exclude exception branches from branch coverage. Whether C++
exception branches are identified and removed is dependent on your
compiler/toolchain correctly marking them in the generated coverage data.

This option is used by lcov, geninfo, genhtml.

The value *no\_exception\_branch = 1* is equivalent to the *\-\-filter
exception* command line option.

Default is 0.

``geninfo_chunk_size`` = *integer [%]*
--------------------------------------

Specify the number of GCDA files which should be processed per-call in each
child process. This parameter affects the balance of CPU time spent in the child
and thus the number of completed child processes which are queued to be merged
into the parent - which then affects the queuing delay. Higher queuing delay
lowers the effective parallelism.

The default is 80% of *total\_number\_of\_gcda\_files /
maximum\_number\_of\_parallel\_children,* the average number of files expected
to be processed by each child. See the *\-\-parallel* entry in
:manpage:`geninfo(1)`.

The argument may be either an integer value to be used as the chunk size or a
percentage of the average number files processed per child.

This option has no effect unless the *\-\-parallel* option has been specified.

.. _geninfo_dedicate_segment_size:

``geninfo_dedicate_segment_size`` = *integer\_bytes*
-----------------------------------------------------

This is the geninfo analog of ``dedicate_segment_threshold``. At scheduling time
the ``.gcno``/``.gcda`` files have not yet been parsed, so - absent per-file
history - the only signal for how much work a compilation unit will require is
its on-disk size. A history-less coverage file at least this many bytes is given
its own dedicated child process (scheduled first), so a single huge compilation
unit does not serialize the tail of a parallel geninfo run. When per-file
history is available, ``dedicate_segment_threshold`` (a predicted-seconds
threshold) is used instead.

This is distinct from the *\-\-large\-file* option, which runs a matching file
serially in the parent process to avoid a memory spaceout - a memory-safety
control rather than a latency one. A file matched by *\-\-large\-file* is never
also given a dedicated child process.

Set to 0 to disable the feature. The default is 50000000 (50 MB).

This option has no effect unless the *\-\-parallel* option has been specified.

``geninfo_interval_update`` = *integer*
---------------------------------------

Set the percentage of GCDA files which should be processed between
console/progress updates. This setting may be useful for parameter tuning and
debugging apparent performance issues.

The default is 5%.

This option has no effect unless the *\-\-parallel* option has been specified.

``lcov_filter_chunk_size`` = *integer [%]*
-------------------------------------------

Specify the number of source files which should be processed per-call in each
child process when applying coverpoint filters - see the ``filter = ...``
parameter, below. This parameter affects the balance of CPU time spent in the
child and thus the number of completed child processes which are queued to be
merged into the parent - which then affects the queuing delay. Higher queuing
delay lowers the effective parallelism.

The default is 80% of *total\_number\_of\_source\_files /
maximum\_number\_of\_parallel\_children.*

The argument may be either an integer value to be used as the chunk size or a
percentage of the average number files processed per child.

This option has no effect unless the *\-\-parallel* option has been specified
and ``lcov_filter_parallel`` is not zero.

``lcov_filter_parallel`` = *0 | 1*
----------------------------------

This option specifies whether coverpoint filtering should be done serially or in
parallel. If the number of files to process is very large, then parallelization
may improve performance.
The continuation line merge (see ``merge_continuation_lines``) is done in the
same pass, so it is done in parallel too - even when no filter is enabled.

This option has no effect unless the *\-\-parallel* option has been specified.

The default is 1 (enabled).

``lcov_gcov_dir`` = *path_to_kernel_coverage_data*
---------------------------------------------------

Specify the path to the directory where kernel coverage data can be found or
leave undefined for auto-detection.

Default is auto-detection.

``lcov_tmp_dir`` = *temp*
--------------------------

Specify the parent directory that temporary and intermediate data is written
under.  A uniquely named subdirectory of *temp* is created for each run, so
several tools or several runs can share the same *temp* without colliding.
*temp* is created if it does not exist.

Unless \-\-preserve is specified, the generated subdirectory and its contents
are removed when the tool exits.

This option corresponds to the \-\-tempdir option of ``lcov``, ``geninfo``,
``genhtml`` and ``html2lcov``.

Default is the platform temporary directory: $TMPDIR, $TEMP or $TMP if one of
them names a writeable directory, otherwise '/tmp' on Unix or 'C:\\temp' on
Windows.

``lcov_list_full_path`` = *0 | 1*
---------------------------------

If non-zero, print the full path to source code files during a list operation.

This option corresponds to the \-\-list\-full\-path option of ``lcov``.

Default is 0.

``lcov_list_max_width`` = *width*
---------------------------------

Specify the maximum width for list output. This value is ignored when
lcov_list_full_path is non-zero.

Default is 80.

``lcov_list_truncate_max`` = *percentage*
-----------------------------------------

Specify the maximum percentage of file names which may be truncated when
choosing a directory prefix in list output. This value is ignored when
lcov_list_full_path is non-zero.

Default is 20.

``function_coverage`` = *0 | 1*
--------------------------------

Specify whether lcov/geninfo/genhtml should generate, process, and display
function coverage data.

Turning off function coverage by setting this option to 0 can slightly reduce
memory and CPU time consumption when lcov is collecting and processing coverage
data, as well as reduce the size of the resulting data files.

Function records in an input tracefile are then discarded without being checked,
so a malformed one is not reported - see the *TRACEFILE FORMAT* section of
:manpage:`geninfo(1)`.

This option can be overridden by the *\-\-function\-coverage* and
*\-\-no\-function\-coverage* command line options.

Default is 1.

``branch_coverage`` = *0 | 1*
-----------------------------

Specify whether lcov/geninfo should generate, process, and display branch
coverage data.

Turning off branch coverage by setting this option to 0 can reduce memory and
CPU time consumption when lcov is collecting and processing coverage data, as
well as reduce the size of the resulting data files.

``BRDA:`` records in an input tracefile are then discarded without being
checked, so a malformed one is not reported - see the *TRACEFILE FORMAT* section
of :manpage:`geninfo(1)`.

This option can be overridden by the *\-\-branch\-coverage* and
*\-\-no\-branch\-coverage* command line options.

Default is 0.

``mcdc_coverage`` = *0 | 1*
----------------------------

Specify whether lcov/geninfo should generate, process, and display Modified
Condition / Decision Coverage (MC/DC) coverage data.

Turning off MC/DC coverage by setting this option to 0 can reduce memory and CPU
time consumption when lcov is collecting and processing coverage data, as well
as reduce the size of the resulting data files.

``MCDC:`` records in an input tracefile are then discarded without being
checked, so a malformed one is not reported - see the *TRACEFILE FORMAT* section
of :manpage:`geninfo(1)`.

This option can be overridden by the *\-\-mcdc\-coverage* command line option.

Default is 0 (not enabled).

See the MC/DC section of :manpage:`genhtml(1)` for more details

``callgraph_coverage`` = *0 | 1*
--------------------------------

Specify whether lcov/geninfo should generate, process, and display callee (call
site) coverage data.

Turning off callgraph coverage by setting this option to 0 can reduce memory and
CPU time consumption when lcov is collecting and processing coverage data, as
well as reduce the size of the resulting data files.

``FNC:`` records in an input tracefile are then discarded without being checked,
so a malformed one is not reported - see the *TRACEFILE FORMAT* section of
:manpage:`geninfo(1)`. The flag letters of an ``FNL:`` or ``FNA:`` record are
checked whatever this option is set to, those records being read as part of
function coverage - but they are not written to the output.

This option can be overridden by the *\-\-callgraph\-coverage* command line
option.

Default is 0 (not enabled).

See the callgraph coverage sections of :manpage:`geninfo(1)` and
:manpage:`genhtml(1)` for more details

``callgraph_partial_data`` = *0 | 1*
------------------------------------

Specify what a capture keeps when the compiler's callgraph info and gcov do not
describe the same calls in some function.

See the ``--callgraph-partial-data`` section in :manpage:`geninfo(1)`
for details of what this flag does and why you might want to use it.

This option can be overridden by the *\-\-callgraph\-partial\-data* command line
option.

Default is 0 (not enabled).

``collapse_callgraph_alias`` = *0 | 1*
--------------------------------------

Specify whether the aliases of a function which the callgraph cannot
distinguish between are merged into one alias.
Each instantiation of a template, and each clone the compiler makes of a
function, is an alias of one function, and each call site records which of the
aliases made it - see the *alias position* of the ``FNC:`` record in
:manpage:`geninfo(1)`. Two aliases of one function are merged when both

- make the same calls: from the same file, line and column, to the same
  function - where a call to any alias of a function is a call to that
  function - and
- receive the same calls: from the same file, line and column, made by the
  same function,

and agree about the ``e`` flag and about having an ``x`` flag (see the
*TRACEFILE FORMAT* section of :manpage:`geninfo(1)`). The ordinal and the
count of a site are not compared. Two aliases which call nothing and are
called by nothing are merged - unless nothing about the calls of their file
was measured: the aliases of a file with no call site, and which nothing calls
into, are not merged since there is nothing to distinguish them.
An alias whose name is defined by more than one file is not merged.

The retained name is the shortest, then the first in sort order - a lambda
counting as longer than any name which is not one. It takes the sum of the
execution counts and of the ``x`` counts of the names
merged into it. Where the merged names were called from the same location,
those calls become one call site whose count is the sum. Each merge is
reported at verbosity level 1 (``-v``), as is each group of aliases which
would have been merged but for a different ``e`` or ``x`` flag.

The retained name remembers each alias merged into it - including those
an earlier merge folded into a name merged now - together with that name's
own execution count, and the tracefile records them as ``FNM:`` records (see
:manpage:`geninfo(1)`). No function coverage is lost: the count of each
instantiation is still in the data, and data merged when it was captured or
aggregated is shown the same way as data merged by :manpage:`genhtml(1)`.
What a merge does give up is which of the merged names made a call: their
call sites are the kept name's.

A call to a merged name - from data which still knows the function by that
name, such as a translation unit which declared the instantiation extern - is
recorded as a call to the retained name, unless some file defines the merged
name itself.

Wherever the HTML report shows a name representing a group of aliases -
the function table, the call site pages, the caption above the callers of
one alias - the
name is followed by a superscript count of alias group size, itself
included; its tooltip lists the merged names and their execution counts - as
many as ``genhtml_alias_list_length`` says, followed by "..." if there are
more.

The aliases which remain after the merge are the *alias groups* of the
function: each holds the names merged into it, and makes and receives calls
which no other group of the function makes and receives. Where a function has
more than one group, :manpage:`genhtml(1)` shows a row for each, indented
under the function, in the function table and on both call site pages - see
the callgraph section of :manpage:`genhtml(1)` and the
``suppress_alias_groups`` parameter, below.

The merge is made where the report is assembled - by :manpage:`lcov(1)` and
:manpage:`genhtml(1)` - and not by :manpage:`geninfo(1)`, which does not
resolve call sites. In a differential report, the baseline and the current
data are merged each on its own, and may keep different names for one
function - for example, because one of them has an instantiation which the
other does not, and that instantiation has the shortest name. The baseline
then takes the names the current data kept, so that the function and its
calls are compared with their counterparts in the current data. Aggregating
tracefiles which kept different names merges them again, by the same rules.

This setting has no effect unless callgraph coverage is enabled.

Default is 1 (enabled).


``suppress_alias_groups`` = *0 | 1*
-----------------------------------

If set to 1, the callers and callees pages of the HTML report do not show the
alias groups of a function (see ``merge_function_aliases`` above): each such
function shows only its summary block - one row per unique call site
of all of its groups - and its name is followed by the superscript count of
all the aliases of all of its groups, whose tooltip lists them. A page on
which at least one function would have shown alias groups contains a note
to tell the user that alias groups were suppressed.
See the callgraph section of :manpage:`genhtml(1)`.

It is an error to enable ``suppress_alias_groups`` and simultaneousely
disable ``show_callgraph_summary``.  If ignored, the tool ignores the
suppression directive.

This setting has no effect unless callgraph coverage is enabled.

Default is 0 (disabled): alias groups are shown.


``show_callgraph_summary`` = *0 | 1*
------------------------------------

If set to 1, the callers and callees pages of the HTML report show a
callsite "summary block" rather than the individual alias groups for
every function which has more than one salias group (see
 ``merge_function_aliases``.  The summary block contains one row per
*unique call site* across all of its groups, followed by the individual
groups, indented and set in subdued colours. (However - see
``suppress_alias_groups``, above, if you would like to see *only* the
summary block.)

In addition, the callgraph counts shown in the report - the callers and
callees page headers, the function table, the source view and index headers,
the coverage criteria callback, *etc.* - use the coverpoint numbers from
the summary blocks (*not* the counts from the individual alias groups)
to compute the totals shown.  Basically: the *unique* callsites are
counted, rather than the individual callsites from the unique alias groups.

If none of your functions has more than one alias group, then this
option has no effect on the callgraph view or the callgraph numbers.

If set to 0 (disabled), summary blocks are not shown. A function which has
multiple alias groups will show all of those groups in adjacent rows of the
callee/callgraph table - not indented, not with subdued colours, and not
with a distinctive background colour.  In an effort to emphasize information
that the user is most likely to care about, the alias groups of a particular
function are sorted by lowest rate first, then by number of callsites,

In either case, a callgraph count of :manpage:`genhtml(1)` counts call sites
as the callers and callees pages interprets them - one per location and called
function - and not the call records of the coverage data file, which
:manpage:`lcov(1)` reports.
	 
See the callgraph section of :manpage:`genhtml(1)` for more information.

This setting has no effect unless callgraph coverage is enabled.

Default is 1 (enabled).


``genhtml_alias_list_length`` = *integer*
------------------------------------------

Specify how many of the names an alias stands for are listed in the tooltip
of its mark in the HTML report (see ``collapse_callgraph_alias``), the alias
itself included. If there are more, the list ends with "...".

A value of 0 lists every name. A value of 1 lists the alias alone, so the mark
has no tooltip - only the count of the names it represents. A negative value
is a usage error.

Default is 10.

``strict_callee_match`` = *0 | 1*
---------------------------------

Specify how hard genhtml tries to underline a call in the source view.

A call site is a line and a column, and genhtml turns it into a hyperlink on
the source text at the corresponding location.
Exactly which text appears at the reported location depends on the compiler:
gcc reports the column of the callee's identifier for a C call, and the
column just past it for a C++ member or operator call, so genhtml reads
the identifier starting at the column and the identifier ending just left
of it, and takes whichever one spells one of the callee names recorded at
that site.

That check cannot succeed when the source text is not the callee's name - a
call through ``operator==``, a call whose callee is recorded as a mangled
symbol, or a call which the compiler generated.

Set this to 1 to leave those sites undecorated in the source text: they are
still reported, as a link in the line's annotation (in a trailing comment
generated for the purpose), and no hyperlink will ever be attached to the
wrong thing.

By default (0) such a mismatching site is underlined anyway, on the identifier
at the column, preferring the C++ reading and skipping a language keyword.
This is the reading a person makes of the same two numbers; it is not
verified against the actual callee, so on generated code the hyperlink can
be attached to a token which is merely next to the call.

A C++ report reads much better with *\-\-demangle\-cpp*: a demangled callee name
can be matched against the source text, so most of the sites which need the
relaxed reading are verified instead.

Default is 0 (relaxed matching).

See the callgraph coverage section of :manpage:`genhtml(1)` for more details

``lcov_excl_line`` = *expression*
---------------------------------

Specify the regular expression of lines to exclude. Line, branch, and function
coverpoints are associated with lines where this regexp is found are dropped.

There are at least 2 (moderately) common use cases for custom exclusion markers:

- You are using multiple tools for coverage analysis, each of which has its own
  directives, and you don't want to complicate your source code with directives
  for each of them.

- You want to exclude different regions/different types of code in different
  contexts - for example, to ignore or not ignore debug/trace code depending on
  your team.

Default is 'LCOV_EXCL_LINE'.

``lcov_excl_br_line`` = *expression*
------------------------------------

Specify the regular expression of lines to exclude from branch coverage. Branch
coverpoints are associated with lines where this regexp is found are dropped.
(Line and function coverpoints are not affected.)

Default is 'LCOV_EXCL_BR_LINE'.

``lcov_excl_exception_br_line`` = *expression*
------------------------------------------------

Specify the regular expression of lines to exclude from exception branch
coverage. Exception-related Branch coverpoints associated with lines where this
regexp is found are dropped. (Line, function coverpoints are not affected.
Branch coverpoints which are not associated with exceptions are also not
affected.)

Also see 'geninfo_no_exception_branch'; if nonzero, then all identified
exception branches will be removed.

Note that this feature requires support from your compiler - and thus may not
ignore all exception-related coverpoints.

Default is 'LCOV_EXCL_EXCEPTION_BR_LINE'.

``lcov_excl_start`` = *expression*
----------------------------------

Specify the regexp mark the start of an exception region All coverpoints within
exception regions are dropped.

Default is 'LCOV_EXCL_START'.

``lcov_excl_stop`` = *expression*
---------------------------------

Specify the regexp mark the end of an exception region

Default is 'LCOV_EXCL_STOP'.

``lcov_excl_br_start`` = *expression*
-------------------------------------

Specify the regexp used to mark the start of a region where branch coverpoints
are excluded. Line and function coverpoints within the region are not excluded.

Default is 'LCOV_EXCL_BR_START'.

``lcov_excl_br_stop`` = *expression*
------------------------------------

Specify the regexp used to mark the end of a region where branch coverpoints are
excluded.

Default is 'LCOV_EXCL_BR_STOP'.

``lcov_excl_exception_br_start`` = *expression*
-------------------------------------------------

Specify the regexp used to mark the start of a region where branch coverpoints
associated with exceptions are excluded. Line, function, and non-exception
branch coverpoints within the region are not excluded.

Also see 'geninfo_no_exception_branch'; if nonzero, then all identified
exception branches will be removed.

Note that exception branch coverpoint identification requires support from your
compiler - and thus may not ignore all exception-related coverpoints.

Default is 'LCOV_EXCL_EXCEPTION_BR_START'.

``lcov_excl_exception_br_stop`` = *expression*
------------------------------------------------

Specify the regexp used to mark the end of a region where exception-related
branch coverpoints are excluded.

Default is 'LCOV_EXCL_EXCEPTION_BR_STOP'.

``lcov_excl_callgraph_line`` = *expression*
-------------------------------------------

Specify the regular expression of lines to exclude from callgraph coverage.
Call sites on lines where this regexp is found are dropped. (Line, branch,
MC/DC and function coverpoints are not affected.)

Default is 'LCOV_EXCL_CALLGRAPH_LINE'.

``lcov_excl_callgraph_start`` = *expression*
--------------------------------------------

Specify the regexp used to mark the start of a region where call sites are
excluded. Line, branch, MC/DC and function coverpoints within the region are not
excluded.

Default is 'LCOV_EXCL_CALLGRAPH_START'.

``lcov_excl_callgraph_stop`` = *expression*
-------------------------------------------

Specify the regexp used to mark the end of a region where call sites are
excluded.

Default is 'LCOV_EXCL_CALLGRAPH_STOP'.

``lcov_unreachable_line`` = *expression*
-----------------------------------------

Specify the regular expression of unreachable line which should be excluded from
reporting, but should generate an "inconsistent" error if hit. That is: we
believe that the marked code is unreachable, so there is a bug in the code, the
placement of the directive, or both if the "unreachable" code is executed. Line,
branch, and function coverpoints are associated with lines where this regexp is
found are dropped.

Default is 'LCOV_UNREACHABLE_LINE'.

``lcov_unreachable_start`` = *expression*
-------------------------------------------

Specify the regexp mark the start of an unreachable code block. All coverpoints
within exception regions are dropped, but the tool will generate an
"inconsistent" error if any code in the block is executed.

Default is 'LCOV_UNREACHABLE_START'.

``lcov_unreachable_stop`` = *expression*
-----------------------------------------

Specify the regexp mark the end of the unreachable code block.

Default is 'LCOV_UNREACHABLE_STOP'.

``fail_under_branches`` = *percentage*
---------------------------------------

Specify branch coverage threshold: if the branch coverage is below this
threshold, lcov/genhtml/geninfo will generate all the normal result files and
messages, but will return a non-zero exit code.

This option is equivalent to the \-\-fail\-under\-branches lcov/genhtml/geninfo
command line argument. See :manpage:`lcov(1)` for more details.

The default is 0 (no threshold).

``retain_unreachable_coverpoints_if_executed`` = *[0 | 1]*
-----------------------------------------------------------

Specify whether coverpoints in "unreachable" regions which are 'hit' are
dropped (0) - because the region is excluded - or retained (1) - because the
directive appears to be incorrect. See the "Exclusion markers" section in
:manpage:`geninfo(1)` for more details.

The default is 1 (retain the coverpoints).

``fail_under_lines`` = *percentage*
-----------------------------------

Specify line coverage threshold to lcov. If the line coverage is below this
threshold, lcov/genhtml/geninfo will generate all the normal result files and
messages, but will return a non-zero exit code.

This option is equivalent to the \-\-fail\-under\-lines lcov/genhtml/geninfo
command line argument.

The default is 0 (no threshold).

``profile`` = *filename*
-------------------------

If set, tells genhtml, lcov, or geninfo to generate some execution time/profile
data which can be used to motivate future optimizations. It is equivalent to the
*\-\-profile* command line option.

If *filename* is empty, then the profile is written to the default location
chosen by the application.

This option is used by genhtml, lcov, and geninfo.

The default is unset: no data generated.

``parallel`` = *integer*
-------------------------

Tells genhtml, lcov, or geninfo the maximum number of simultaneous processes to
use. Zero means to use as many cores as are available on the machine. The
default is 1 (one) - which means to process sequentially (no parallelism).

This option is used by genhtml, lcov, and geninfo.

``memory`` = *integer\_Mb*
---------------------------

Tells genhtml, lcov, or geninfo the maximum memory to use during parallel
processing operations. Effectively, the process will not fork() if this limit
would be exceeded. Zero means that there is no limit. The default is 0 (zero) -
which that there is no explicit limit.

This option is used by genhtml, lcov, and geninfo.

``memory_percentage`` = *number*
--------------------------------

Tells genhtml, lcov, or geninfo the maximum memory to use during parallel
processing operations. Maximum is computed as a percentage of the total memory
available on the system; for example, '75' would use limit to 75% of total
memory, whereas 150.5 would limit to 150.5% (*i.e.,* larger than the total
available. Effectively, the process will not fork() if this limit would be
exceeded. Note that this value is used only if the maximum memory value is not
set explicitly - either by a the *\-\-memory* command line option or the *memory
= integer* configuration file setting.

The default is not set.

This option is used by genhtml, lcov, and geninfo.

``max_fork_fails`` = *integer*
--------------------------------

Tells genhtml, lcov, or geninfo the number of consecutive fork() failures to
ignore during *\-\-parallel* execution before giving up. Note that
genhtml/lcov/geninfo fail and stop immediately unless the *fork* error message
ignored - either via the *ignore\_errors* directive (above), the
*\-\-ignore\-errors* command line option, or if *stop\_on\_error* is disabled or
the *\-\-keep-going* command line option is used.

The default fork failure maximum is 5.

A child process which is killed by the operating system - or which reports that
it could not allocate memory - is also counted as a failure, and its work is
retried. Because running too many children at once is the usual reason for
that, the number of children which may run at the same time is halved each
time it happens (to a minimum of one) for the rest of that phase of the run.
On Linux, each child also raises its own *oom_score_adj*, so that when the
system runs out of memory, the kernel kills a child - whose work can be
retried - rather than the parent process.

Also, once the *memory* or *memory_percentage* limit would be exceeded, no
further child is started until a running one finishes: over the limit, work
is done one child at a time.

``fork_fail_timeout`` = *integer\_seconds*
-------------------------------------------

Tells genhtml, lcov, or geninfo how long to wait after a fork() failure before
retrying.

The default is 10 (seconds).

``max_tasks_per_core`` = *integer*
-----------------------------------

This is the maximum number of files that genhtml will handle in a single child
process during parallel execution.

The default is 20.

.. _dedicate_segment_threshold:

``dedicate_segment_threshold`` = *integer\_seconds*
----------------------------------------------------

During parallel execution, genhtml normally batches several files together into
each child process (see ``max_tasks_per_core``). A single very large source file
batched behind others can serialize the tail of the run. If a file is predicted
to take at least this many seconds, it is instead given its own dedicated child
process and scheduled first, so its processing overlaps the rest of the run.

The prediction is exact when per-file history is available (see the
*\-\-history\-script* option in :manpage:`genhtml(1)`); otherwise
it is estimated from the instrumented-line count - see
``dedicate_segment_line_estimate``.

Set to 0 to disable the feature (every file is batched normally). The default is
5 (seconds).

This option has no effect unless the *\-\-parallel* option has been specified.

.. _dedicate_segment_line_estimate:

``dedicate_segment_line_estimate`` = *integer*
-----------------------------------------------

When no per-file history is available, genhtml estimates a file's runtime from
its instrumented-line count: a file with at least this many instrumented lines
is treated as "large" and its runtime is estimated as *instrumented\_lines /
this\_value* seconds (compared against ``dedicate_segment_threshold``). Files
smaller than this are never estimated and are always batched normally.

Set to 0 to disable size-based estimation (only history predictions can trigger
a dedicated segment). The default is 50000.

This option has no effect unless the *\-\-parallel* option has been specified.

.. _parallel_parse_min_lines:

``parallel_parse_min_lines`` = *integer*
-----------------------------------------

When ``lcov`` is given several coverage files to combine, it reads each of them
in its own child process. A single coverage file would otherwise be read
serially, no matter how large it is: instead, a file with at least this many
lines is split at ``end_of_record`` boundaries and the pieces are read - and
filtered - by several children at once. Each source file's records are kept
together in one piece, so filtering, exclusion, and consistency checking see
exactly the same data they would have seen in a serial read.

The unit is lines rather than bytes because lines are the better predictor of
parse time: a 'DA:' record is about half the size of a 'BRDA:' record but costs
nearly the same to read.

The split is declined - and the file read serially, as before - if the file is
not seekable (standard input, a compressed file, or a file which has to be piped
through a demangler), if there is only one ``end_of_record`` section, or if one
source file accounts for so much of the file that splitting would not balance.

Set to 0 to disable the feature. The default is 500000 lines, which is roughly
3x the measured break-even point: below that, the pre-scan and the forks cost
more than the parse they save.

This option has no effect unless the *\-\-parallel* option has been specified.

.. _parallel_parse_chunks_per_worker:

``parallel_parse_chunks_per_worker`` = *integer*
------------------------------------------------

The number of pieces per child process to split a large coverage file into - see
``parallel_parse_min_lines``. More pieces than children costs nothing and buys
two things: a shorter tail, because the last piece to finish is a fraction of a
child's share rather than all of it, and a bound on how much parsed data is
resident at once, because a child holds only its current piece.

The default is 4.

This option has no effect unless the *\-\-parallel* option has been specified.

``genhtml_date_bins`` = *integer[,integer..]*
----------------------------------------------

This option is equivalent to the "genhtml \-\-date\-bins" option. See
:manpage:`genhtml(1)` for details.

This option can be used multiple times in the lcovrc file to set multiple
cutpoints.

``genhtml_datelabels`` = *string[,string..]*
--------------------------------------------

This option is equivalent to the "genhtml \-\-date\-labels" option. See
:manpage:`genhtml(1)` for details.

This option can be used multiple times in the lcovrc file to set multiple
labels. The number of labels should equal one greater than number of cutpoints.

``genhtml_annotate_script`` = *path_to_executable | parameter*
---------------------------------------------------------------

This option is equivalent to the "genhtml \-\-annotate\-script" option.

This option can be used multiple times in the lcovrc file to specify both an
annotation script and additional options which are passed to the script.

See the :manpage:`genhtml(1)` for details.

``genhtml_annotate_tooltip`` = *tooltip\_string*
-------------------------------------------------

This option sets the 'tooltip' popup which appears if user hovers mouse over the
associated source code. Note that the tooltip is generated only if the
annotation-script callback is successful and returns a commit ID other than
"NONE". Set *tooltip\_string* to "" (empty string) to force genhtml to not
produce the tooltip.

Substitutions are performed on *tooltip\_string:*

-  ``%C:`` commit ID (from annotate callback - see *\--annotate-script* entry in
   :manpage:`genhtml(1)`)

-  ``%U:`` commit author abbreviated name (returned by annotate callback)

-  ``%F:`` commit author full name (returned by annotate callback)

-  ``%D:`` commit date (as returned by annotate callback)

-  ``%d:`` commit date with time of day removed (*i.e.*, date part only)

-  ``%A:`` commit age.

-  ``%l`` source line number.

``context_script`` = *path_to_executable_or_module | parameter*
---------------------------------------------------------------

This option is equivalent to the *\-\-context\-script* option of
genhtml/lcov/geninfo

This option can be used multiple times in the lcovrc file to specify both a
criteria script and additional options which are passed to the script.

See :manpage:`genhtml(1)` for details.

``criteria_script`` = *path_to_executable_or_module | parameter*
----------------------------------------------------------------

This option is equivalent to the *\-\-criteria\-script* option of
genhtml/lcov/geninfo

This option can be used multiple times in the lcovrc file to specify both a
criteria script and additional options which are passed to the script.

See :manpage:`genhtml(1)` for details.

``criteria_callback_data`` = *comma_separated_list*
-----------------------------------------------------

This option is used to tell genhtml whether you want date and/or owner summary
data passed back to your criteria callback. Note that summary data is always
passed.

Note that lcov and geninfo do not record date or owner data - and so do not pass
it to the callback.

This option can be used multiple times in the lcovrc file to specify both date
and owner data should be returned, or you can specify both in a comma-separated
list. Date and/or owner data will be returned if and only if your genhtml
command has enabled annotation.

If this option is appears multiple times in the lcovrc file; the values are
combined to form the list of binning types which are passed to your callback.

See :manpage:`genhtml(1)` for details.

``criteria_callback_levels`` = *comma_separated_list*
------------------------------------------------------

This option is used to tell genhtml whether criteria callbacks should occur at
the top, directory, or file level.

If this option is appears multiple times in the lcovrc file, the values are
combined to form the list of report levels when your callback will be executed.

See :manpage:`genhtml(1)` for details.

``check_existence_before_callback`` = *0 | 1*
----------------------------------------------

This option configures the tool to check that the file exists before calling the
*annotate-script* or *version-script* callback. If set and file does not exist,
a ``source`` error is triggered. (Note that the error may be ignored - see the
*\-\-ignore\-error* option.)

You may want to NOT check for file existence if your callback looks up
information in a non-local repository.

The default is 1 (check for file existence).

``compute_file_version`` = *0 | 1*
-----------------------------------

This option is used to tell the tool to generate missing file version
information when reading a .info (coverage data) file. Version information may
be missing because the data was generated by a tool which did not support
versioning, or because the data was generated without the required
*\-\-version\-script* argument - or for some other reason.

Note that this option has no effect without a version\-script callback - defined
by either the *\-\-version\-script* command line option or the *version\_script*
config file option.

The default is 0: do not generate missing information.

:manpage:`jacoco2lcov(1)` is the exception: it turns this option on for itself
when a version script is named, because a JaCoCo report says nothing about which
version of the source it describes - so there the option is the only thing which
*\-\-version\-script* can mean. Set it to 0 explicitly if you want the callback
used for nothing but comparisons.

``version_script`` = *path_to_executable | parameter*
-----------------------------------------------------

This option is equivalent to the geninfo/lcov/genhtml "\-\-version\-script"
option.

This option can be used multiple times in the lcovrc file to specify both a
version script and additional options which are passed to the script.

See :manpage:`genhtml(1)` for details.

``resolve_script`` = *path_to_executable | parameter*
-----------------------------------------------------

This option is equivalent to the geninfo/lcov/genhtml "\-\-resolve\-script"
option.

This option can be used multiple times in the lcovrc file to specify both a
resolve script and additional options which are passed to the script.

The resolve script provides a mechanism to find a source or data file that
cannot be found by simply modify paths via substitution patterns (see
*"substitute = replace\_regexp"* above) and searching along the corresponding
directory list:

``geninfo``:
  the *"'build\_directory = dirname'"* config file entry or
  *\-\-build\=directory* command line option, used to search for GCNO files,

``geninfo/genhtml/lcov``:
  the *"'source\_directory = dirname'"* config file entry or
  *\-\-source\=directory* command line option, used to search for source files.

The resolve script is called as:

``resolve_script`` [callback_args] *file_name*

or

*$resolve_callback* = ``resolve_module`` ->new([callback_args])

to initialize the callback, then

*$resolve\_callback*->``resolve`` *(file_name)*

to find the actual file location.

If necessary, the callback can check the suffix of the filename to determine
whether it should look for either a source or data file.

The script should return either empty string (file not found/no such file) or
the actual path name. The returned path may be either absolute or relative to
CWD.

``select_script`` = *path_to_executable | parameter*
-----------------------------------------------------

This option is equivalent to the genhtml "\-\-select\-script" option.

This option can be used multiple times in the lcovrc file to specify both a
select script and additional options which are passed to the script.

The select script provides a mechanism to decide whether a particular source
line is interesting - whether it should be included in the generated coverage
report - or not.

Lines which are not selected but fall within *num\_context\_lines* of a selected
line are also included in the report. See below.

Note that selection is fundamentally intended to show regions of code with some
surrounding context. It might not do what you expect if there is no code -
*e.g.*, if the region of interest has been compiled out via compiler or
exclusion directives. For example: when selecting based on SHA or changelist ID,
an inserted comment will not be selected unless it is within
*num\_context\_lines* of an inserted or changed line of code.

The select script is called as:

``select_script`` [callback_args] *lineDataJson annotateDataJson fileName
lineNumber*

or as:

*$selectCallback* = ``select_module`` ->new([callback_args])

to initialize the callback object, then as

*$selectCallback* ``select`` *(lineDataRef annotateDataRef fileName lineNumber)*

to determine selection, where

- *fileName* is the name of the source file and

- *lineNumber* is the source file line number, indexed from zero,

- *lineDataJson* is a json-encoded LineData structure (see the lcovutil.pm
  source code), and

- *annotateDataJson* is the json-encoded data returned by your
  *annotate\-script* (see the *\-\-annotate\-script* parameter in
  :manpage:`genhtml(1)`.), or the empty string if there are no annotations for
  this file.

The four values are passed to the script as four separate arguments, without an
intervening shell - so the JSON quoting arrives as it was written, and
*annotateDataJson* is an empty argument rather than a missing one when there are
no annotations.

The module callback is similar except that is passed objects rather than JSON
encodings of the objects.

The module callback should return a true value if the line is to be included in
the report and a false value if it is not.

The script should write "1" (include this line) or "0" (do not) to stdout and
exit with a zero status.  Note that the answer is what the script writes, not
the status it exits with.

If the script cannot be executed, exits with a non-zero status, is killed by a
signal, or writes anything other than "1" or "0", then an ignorable *callback*
error is reported (see the *\-\-ignore\-errors* option) and the line is included
in the report - a callback which cannot be believed must not be able to silently
empty the report.

See example implementation
``$|TOOL_NAME|_HOME/share/lcov/support-scripts/select.pm``.

``unreachable_script`` = *path_to_module | parameter*
-----------------------------------------------------

This option is equivalent to the geninfo/lcov/genhtml "\-\-unreachable\-script"
option.

This option can be used multiple times in the lcovrc file to specify both a
module script and additional options which are passed to the callback.

See :manpage:`genhtml(1)` for details.

``num_context_lines`` =  *integer*
----------------------------------

Set the number of lines around each selected line which is included in the
report - see *select\_script = ...* above and the *\-\-select\-script* command
line option in :manpage:`genhtml(1)`.

``filter`` = *str[,str...]*
----------------------------

This option is equivalent to the \-\-filter option to geninfo, lcov, and
genhtml. See :manpage:`genhtml(1)` for details.

This option can be used multiple times in the lcovrc file to enable multiple
filters. The filters specified in the lcovrc file are appended to the list
specified on the command line.

This option is used by genhtml, lcov, and geninfo.

``exclude`` = *glob_pattern*
----------------------------

This option is equivalent to the \-\-exclude option to geninfo, lcov, and
genhtml. See :manpage:`lcov(1)` for details.

This option can be used multiple times in the lcovrc file to specify multiple
patterns to exclude. The patterns specified in the lcovrc file are appended to
the list specified on the command line.

This option is used by genhtml, lcov, and geninfo.

``include`` = *glob_pattern*
-----------------------------

This option is equivalent to the \-\-include option to geninfo, lcov, and
genhtml.
See :manpage:`lcov(1)` for details.

This option can be used multiple times in the lcovrc file to specify multiple
patterns to include. The patterns specified in the lcovrc file are appended to
the list specified on the command line.

This option is used by genhtml, lcov, and geninfo.

``simplify_script`` = *path_to_executable | parameter*
------------------------------------------------------

This option is equivalent to the genhtml *\-\-simplify\-script* option. This
option can be used multiple times in the lcovrc file to specify both a simplify
script and additional options which are passed to the script.

See :manpage:`genhtml(1)` for details.

``substitute`` = *regexp*
--------------------------

This option is equivalent to the \-\-substitute option to geninfo, lcov, and
genhtml.
See :manpage:`lcov(1)` for details.

This option can be used multiple times in the lcovrc file to specify multiple
substitution patterns. If patterns are specified on both the command line and in
the lcovrc file, then the command line patterns are used and the lcovrc patterns
are dropped.

This option is used by genhtml, lcov, and geninfo.

``omit_lines`` = *regexp*
--------------------------

This option is equivalent to the \-\-omit\-lines option to geninfo, lcov, and
genhtml.
See :manpage:`genhtml(1)` for details.

This option can be used multiple times in the lcovrc file to specify multiple
patterns to exclude. The patterns specified in the lcovrc file are appended to
the list specified on the command line.

This option is used by genhtml, lcov, and geninfo.

``erase_functions`` = *regexp*
-------------------------------

This option is equivalent to the \-\-erase\-functions option to geninfo, lcov,
and genhtml. See :manpage:`genhtml(1)` for details.

This option can be used multiple times in the lcovrc file to specify multiple
patterns to exclude. The patterns specified in the lcovrc file are appended to
the list specified on the command line.

This option is used by genhtml, lcov, and geninfo.

``lcov_json_module`` = *module | auto*
---------------------------------------

Specify the JSON module to use, or choose best available from a set of
alternatives if set to 'auto'. Note that some JSON modules are slower than
others (notably JSON::PP can be very slow compared to JSON::XS).

Default is 'auto'.

``split_char`` = *char*
------------------------

Specify the character (or regexp) used to split list-like parameters which have
been passed as a single string. This parameter is useful in the case that you
need want to use a multi-option string but one or more of the options contains a
comma character which would otherwise be seen as a delimiter.

Default is ',' (comma - no quotes).

``scope_regexp`` = *regexp*
----------------------------

Print debug messages for data in filenames which match *regexp.* Only certain
categories of message are logged; the set changes from time to time - depending
on debug need.

``case_insensitive`` = *[0|1]*
--------------------------------

Specify whether string comparison is case insensitive when finding matching
filenames, checking include/exclude directives, etc.

Note that mixed-case or lower-case pathnames may be passed to your
\-\-version\-script and \-\-annotate\-script callbacks when case-insensitive
matching is used. Your callbacks must handle potential differences in case.

Default is '0': case sensitive matching.

``cross_platform_read`` = *[0|1]*
------------------------------------

Specify whether to read coverage data ('.info') files whose source file names
use the directory separator of the other platform - *e.g.,* a file captured on
Windows, whose names look like *SF:C:\\proj\\src\\file.c,* being read on a POSIX
machine. The separator in each such name is translated to this platform's as the
name is read - before \-\-substitute patterns are applied and before the source
file is looked for, so that every option which takes a path, and every callback
which is passed one, sees names in the local convention. Run with \-\-verbose to
be told, once per input file, that names of that kind were found and normalized.

This applies to every '.info' file a run reads, including the one genhtml is
given for \-\-baseline\-file, and to the names in the udiff files which genhtml
reads for \-\-diff\-file: the 'Git Root:' record, the '===' unchanged-file entries,
and the '---' and '+++' entries of each diff section.

Note that the coverage data itself is portable; only the names are not.

Set this to '0' if the other platform's separator is a legal character in a file
name here and your names really do contain it - a backslash in a POSIX file
name. Then such a name is used exactly as it was read, and is an error of type
*"usage"* which says so. Ignore that error (\-\-ignore\-errors usage) if the
name is right exactly as it stands.

What a name left in the other platform's spelling costs is not the same for the
two kinds of input, so the *"usage"* error explains them separately. A '.info'
name is used to reach the file system, and cannot: the source file is not found,
and patterns written for this platform do not match. The report is not part of
that cost: genhtml decomposes a name into directories as though it were spelled
the way this platform spells it - 'C:\\proj\\src\\file.c' as
'/C:/proj/src/file.c', which is absolute on both platforms - so the hierarchy it
builds, the page names, the relative links between them and what \-\-prefix
matches do not depend on this setting, and \-\-prefix may be written in either
spelling. It is that decomposed spelling which the pages display; the name as it
was read is what the coverage data keeps, and what is written back out. A udiff
name is instead matched against the source file names in the coverage data, and
does not match: that entry's differences are dropped, and every line of every
file is categorized as though the code had not changed at all - a report which
cannot be seen to be wrong. Nor does the path consistency check notice, since it
compares the last element of each name and a Windows name whose separators are
not separators here has only one element.

The other direction needs no setting at all: Windows accepts '/' as a directory
separator as well as '\\', so a POSIX name read there opens the file it names -
no error, no warning. Such a name is normalized to '\\' whether or not this is
enabled: only the file system takes both spellings, and the tool has to work in
one so that its own path handling and the path modules it uses agree about where
the name's directories divide. Run with \-\-verbose if you want to be told, once
per input file, that names of that kind were found and normalized.

Nor does a Windows name read on Cygwin or MSYS. Those platforms write POSIX
names, so nothing of theirs is translated on the way out, but their path layer
accepts a Windows name on the way in - drive letter and all - so the file such a
name refers to opens, and reporting it would be reporting a name which works.
They are treated the same way Windows treats a POSIX name: no error, noted at
\-\-verbose, and normalized to '/' whether or not this setting asks for it.

A name which uses *both* separators - *e.g.,* 'C:\\proj/src\\file.c' - is an
error of type *"usage"* when it is read on a POSIX machine, whether or not this
is enabled: a backslash is a legal character in a file name there, so there is
no way to tell which of the two characters divides the name's directories, and
the translation cannot help - it turns one separator into the other, which needs
the name to use only one of them. If you know what the name should be, then
rewrite it yourself with a ``substitute`` pattern - *e.g.,* ``substitute`` =
s#\\\\#/#g to treat every backslash as a separator. Substitutions are applied
after this check, so the *"usage"* error has to be ignored as well; ignoring it
is also the right answer if the name is correct exactly as it stands. Read on
Windows the same name is unremarkable, since every one of the separators in it
is a separator there.

A name which is already in this platform's terms is unaffected by the setting,
so input of either kind - or a mix of both in the same run - is read the same
way.

A leading Windows drive letter is kept as an ordinary leading path element -
*SF:C:\\proj\\src\\file.c* becomes *C:/proj/src/file.c.* No attempt is made to
guess which directory on this machine a drive letter corresponds to, so removing
it is the user's job: use a ``substitute`` pattern (or the \-\-substitute
command line option)

::

   substitute = s#^C:/##

or, for whatever drive letter the input happens to use

::

   substitute = s#^[A-Za-z]:/##

together with ``source_directory`` or ``resolve_script`` to say where the source
files are here. The substitution is applied after the separator translation, so
the pattern is written with '/' rather than with the backslashes in the input
file. In genhtml it is applied to the \-\-diff\-file entries as well as to the
coverage data, so both sides of that comparison are rewritten the same way.

Until the drive letter is removed, the name is not much use for finding a file
on a POSIX machine: 'C:/proj/src/file.c' does not begin with '/', so the source
lookup takes it relative to the current directory. The report layout does not: a
name which begins with a drive letter is decomposed as an absolute name, so the
hierarchy genhtml builds from it is the same wherever the tool is run - use
\-\-prefix to drop the letter from that hierarchy.

The letter is kept rather than removed automatically so that the translation is
reversible and lossless: the result can be written out, read back, and matched
against the Windows original, and a run which reads both a translated and an
untranslated copy of the same data sees the same names.

There is no command line option for this setting: put it in a configuration
file, or write \-\-rc cross_platform_read=0 to change it for a single run.
Windows input usually wants ``case_insensitive`` = 1 as well.

Default is '1': the names are translated.

``path_style`` = *[auto|posix|windows|cygwin]*
-----------------------------------------------

Specify which platform's path convention this run works in: 'auto' - the
platform we are running on - or 'posix', 'windows' or 'cygwin'.

Only 'auto' makes sense in production, because the directory separator has to be
the one the file system really uses. The other three values force it, so that
the regression tests can drive every direction of the ``cross_platform_read``
translation above from whichever platform they happen to run on. There are three
conventions rather than two: 'cygwin' is the POSIX separator with the Windows
one accepted as well, which is neither of the others - see above. Nothing else
about the run changes.

Default is 'auto'.

``sort_input`` = *[0|1]*
--------------------------

Specify whether to sort file names before capture and/or aggregation. Sorting
reduces certain types of processing order-dependent output differences - *e.g.,*
due to ambiguities in branch data generated by gcc.

Default is '0': no sorting - process files in the order they were specified on
the command line and/or were found during traversal of the filesystem.


FILES
-----

*$|TOOL_NAME|_HOME/etc/lcovrc*
   The system-wide ``lcov`` configuration file.

*\~/.lcovrc*
   The individual per-user configuration file.

SEE ALSO
--------

:manpage:`lcov(1)`, :manpage:`genhtml(1)`, :manpage:`geninfo(1)`,
:manpage:`gcov(1)`
