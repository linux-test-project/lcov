ifeq ($(COVERAGE), 1)
ifeq ($(COVER_DB),)
export COVER_DB := $(shell echo `pwd`/cover_db)
export PYCOV_DB := $(shell echo `pwd`/pycov.dat)
export HTML_RPT := $(shell echo `pwd`/lcov_coverage)
endif
# set to directory name - where to put individual testcase data
PER_TEST_COVERAGE =
endif

.PHONY: excel info report html

all: check report

include common.mak

TESTS := genhtml genpng scripts lcov html2lcov llvm2lcov py2lcov perl2lcov \
	 xml2lcov jacoco2lcov winpath

# there may or may not be some .info files generated for exported
#  tools - py2lcov, perl2lcov, etc.  We want them included in the
#  report - but they might not have been generated, so we need to
#  ignore the potential 'empty glob pattern' error message and a
#  potential remote repo timestamp issue
EXCLUDES =                                            \
	genError.pm brokenCallback.pm MsgContext.pm   \
	missingRestore.pm parallelFail.pm naivecb.pm  \
	filter.pl reader.pl writer.pl writer_modeb.pl \
	'*/tmp*' 'tests/*' scheduling
EXCL_OPTS = $(foreach e, $(EXCLUDES), --exclude $(e))
OMIT_OPTS = \
	--omit-lines 'ERROR_INTERNAL' \
	--omit-lines '\bdie\b'        \
	--omit-lines 'LCOV_TESTED_LINE'
IGNORE_OPTS = --ignore unsupported,unused,inconsistent,range
RC_OPTS = --rc merge_continuation_lines=1

# The coverage recipes below are each one long shell command, joined with ';' -
#  so only the exit status of the last thing they run would reach make, and one
#  of our own tools failing part way through would leave a truncated report and
#  a build which claimed to have succeeded.  Every call is followed by
#  'checkrc <what> $$?' instead:  it names what failed, where it failed, and
#  remembers that it did, so the recipe still runs to the end - the rest of the
#  report is worth having - and then exits non-zero.
#  Note the LcovUtil capture in 'info', which deliberately does not use this:
#  a '.gcda' which the gcov on PATH cannot read is expected there, and is
#  warned about rather than treated as a failure.  Any other failure of that
#  capture - a hit in an LCOV_UNREACHABLE region, say - is a failure:  skipping
#  it would silently drop every C++ coverpoint from the report.
CHECK_RC = rc=0 ;                                                    \
	checkrc() {                                                  \
	  if [ 0 != $$2 ] ; then                                     \
	    echo "*** ERROR: $$1 failed (exit $$2)" ;                \
	    rc=$$2 ;                                                 \
	  fi ;                                                       \
	} ;

excel:
	$(SPREADSHEET_TOOL) -o report.xlsx `find . -name "*.json"`

# note that there may be no GCDA files in the lib/LcovUtil
#  directory - if all tests ran with LCOV_PURE_PERL=1
# a run which was killed can leave a zero-length 'digests' in one of the
#  per-test databases;  'cover' cannot read that (see the comment in
#  common.tst), so drop it here too rather than lose the whole report
#  because one testcase was interrupted
# The XS and the pure-Perl processes write to separate Devel::Cover databases
#   - $(COVER_DB) and $(COVER_DB)_pp;  for a testcase, cover_db.d/<test> and
#   cover_db.d/<test>_pp - because a database first written by an XS process
#   drops the pure-Perl coverage of every lcovutil.pm sub the extension replaces
#   (see tests/lib/LcovTestCover.pm).  Each is merged and translated on its own,
#   and the two halves are added together, as .info data, into perlcov.info.
# $(MCDC_OPTS)/$(MCDC_FILTER) come from common.mak and are empty unless the
#  toolchain which built the extension can produce MC/DC data and the gcov
#  which reads it can report it;  see the comment there

info:
	$(CHECK_RC)                                                  \
	if [ "x$(COVERAGE)" != 'x' ] ; then                          \
	  if [ -d cover_db.d ] ; then                                \
	    rm -f cover_db.d/*.log ;                                 \
	    find cover_db.d $(COVER_DB) $(COVER_DB)_pp -maxdepth 2   \
	        -name digests -empty -print -delete 2>/dev/null ;    \
	    XS_DBS= ;                                                \
	    PP_DBS= ;                                                \
	    for db in cover_db.d/* ; do                              \
	      case $$db in                                           \
	        *_pp) PP_DBS="$$PP_DBS $$db" ;;                      \
	        *_py) ;;                                             \
	        *) XS_DBS="$$XS_DBS $$db" ;;                         \
	      esac ;                                                 \
	    done ;                                                   \
	    rm -f cover.log ;                                        \
	    if [ "x$$XS_DBS" != 'x' ] ; then                         \
	      cover -write $(COVER_DB) $$XS_DBS >> cover.log 2>&1 ;  \
	      checkrc "cover -write $(COVER_DB)" $$? ;               \
	    fi ;                                                     \
	    if [ "x$$PP_DBS" != 'x' ] ; then                         \
	      cover -write $(COVER_DB)_pp $$PP_DBS >> cover.log 2>&1 ; \
	      checkrc "cover -write $(COVER_DB)_pp" $$? ;            \
	    fi ;                                                     \
	    if [ "x$(PER_TEST_COVERAGE)" != 'x' ] ; then             \
	      mkdir -p $(PER_TEST_COVERAGE) ;                        \
	      for db in $$XS_DBS $$PP_DBS ; do                       \
	         echo ----- $$db ------------- ;                     \
	         cover $$db > $$db.log 2>&1 ;                        \
	         checkrc "cover $$db" $$? ;                          \
	         $(PERL2LCOV_TOOL) $(CAPTURE_OPTS)                   \
	           -o $(PER_TEST_COVERAGE)/`basename $$db`_cov.info $$db \
	           --version-script $(VERSION_SCRIPT)                \
		   $(EXCL_OPTS) $(OMIT_OPTS) $(IGNORE_OPTS) $(RC_OPTS) \
	           --filter region --include $(ROOT_DIR) ;           \
	         checkrc "perl2lcov $$db" $$? ;                      \
	      done ;                                                 \
	      ( cd $(PER_TEST_COVERAGE);                             \
	        $(LCOV_TOOL) $(CAPTURE_OPTS) -o total.info           \
		  --branch --keep-going $(IGNORE_OPTS)               \
		  --version-script $(VERSION_SCRIPT)                 \
		  `for f in *.info ; do echo "-a $$f" ; done`        \
	      ) ;                                                    \
	      checkrc "lcov -a in $(PER_TEST_COVERAGE)" $$? ;        \
	    fi ;                                                     \
	  fi ;                                                       \
	  PERL_INFO= ;                                               \
	  for db in $(COVER_DB) $(COVER_DB)_pp ; do                  \
	    if [ -d $$db ] ; then                                    \
	      info=`basename $$db`.info ;                            \
	      cover $$db >> cover.log 2>&1 ;                         \
	      checkrc "cover $$db" $$? ;                             \
	      $(PERL2LCOV_TOOL) $(CAPTURE_OPTS)                      \
	         -o $$info $$db                                      \
	         --version-script $(VERSION_SCRIPT)                  \
	         $(EXCL_OPTS) $(OMIT_OPTS) $(IGNORE_OPTS) $(RC_OPTS) \
	         --filter region --include $(ROOT_DIR) ;             \
	      checkrc "perl2lcov -o $$info" $$? ;                    \
	      PERL_INFO="$$PERL_INFO -a $$info" ;                    \
	    fi ;                                                     \
	  done ;                                                     \
	  $(LCOV_TOOL) $(CAPTURE_OPTS) -o perlcov.info $$PERL_INFO   \
	       --branch --version-script $(VERSION_SCRIPT)           \
	       $(IGNORE_OPTS) $(RC_OPTS) ;                           \
	  checkrc 'lcov -o perlcov.info' $$? ;                       \
	  if [ -f $(PYCOV_DB) ] ; then                               \
	    $(PY2LCOV_TOOL) $(CAPTURE_OPTS) -o pycov.info $(PYCOV_DB)\
                 --version-script $(VERSION_SCRIPT) $(RC_OPTS) ;     \
	    checkrc 'py2lcov -o pycov.info' $$? ;                    \
	  fi ;                                                       \
	  if [ "x$(PER_TEST_COVERAGE)" != 'x' ] ; then               \
	    cp perlcov.info $(PER_TEST_COVERAGE) ;                   \
	    if [ -f $(PYCOV_DB) ] ; then                             \
	      cp pycov.info $(PER_TEST_COVERAGE) ;                   \
	    fi                                                       \
	  fi ;                                                       \
	  if ls $(LCOVLIBDIR)/*.gcda >/dev/null 2>&1 ; then          \
	    if [ "x$(ENABLE_MCDC)" != 'x1' ] ; then                  \
	      echo "*** NOTE: capturing XS coverage without MC/DC - '$(MCDC_CXX)'" ; \
	      echo "***   or the gcov on PATH is older than 14" ;    \
	    fi ;                                                     \
	    if [ "x$(ENABLE_CALLGRAPH)" != 'x1' ] ; then             \
	      echo "*** NOTE: capturing XS coverage without callgraph - '$(MCDC_CXX)'" ; \
	      echo "***   or the gcov on PATH is older than 10" ;    \
	    fi ;                                                     \
	    $(LCOV_TOOL) $(CAPTURE_OPTS) -c -d $(LCOVLIBDIR)         \
	        -o LcovUtil.info --branch $(MCDC_OPTS) $(CALLGRAPH_OPTS) \
		--version-script $(VERSION_SCRIPT) --demangle        \
		--rc c_file_extensions=xs,h,c,cpp,icc,hpp            \
		--filter line,brace,branch,exception,region$(MCDC_FILTER) \
		--filter callgraph_region $(RC_OPTS)                 \
		--exclude 'tests/*' --exclude scheduling             \
		--omit '\bcroak\S*\(' --omit std::runtime_error      \
		--include $(LCOVLIBDIR)                              \
	        --ignore inconsistent,empty,unused > LcovUtil.log 2>&1 ; \
	    xsrc=$$? ;                                               \
	    cat LcovUtil.log ;                                       \
	    if [ 0 != $$xsrc ] ; then                                \
	      rm -f LcovUtil.info ;                                  \
	      if grep -q 'ERROR: (version)' LcovUtil.log ; then      \
	        echo "*** WARNING: skipping XS coverage - cannot read the .gcda in $(LCOVLIBDIR) with:" ; \
	        gcov --version | head -1 ;                           \
	        echo "***   the extension's .gcda can only be read by the gcov matching the g++" ; \
	        echo "***   which compiled it" ;                     \
	      else                                                   \
	        checkrc 'lcov -o LcovUtil.info (see LcovUtil.log)' $$xsrc ; \
	      fi ;                                                   \
	    fi ;                                                     \
	  fi ;                                                       \
	fi ;                                                         \
	exit $$rc

html:
	$(CHECK_RC)                                                  \
	if [ "x$(COVERAGE)" != 'x' ] ; then                          \
	  INFO="perlcov.info pycov.info" ;                           \
	  if [ -f LcovUtil.info ] ; then                             \
	     INFO="$$INFO LcovUtil.info" ;                           \
	  fi ;                                                       \
	  $(GENHTML_TOOL) --parallel -o $(HTML_RPT) $$INFO           \
              --save --title 'LCOV regression tests'                 \
              --show-navigation --flat --branch --show-proportion    \
              $(MCDC_OPTS) $(CALLGRAPH_OPTS)                         \
              --version-script $(VERSION_SCRIPT)                     \
              --annotate-script $(ANNOTATE_SCRIPT)                   \
              --filter region $(REPORT_OPTS) --demangle-cpp          \
              --rc ignore_lambda_consistency=0                       \
              --ignore empty,inconsistent,unreachable --keep-going ; \
	  checkrc 'genhtml -o $(HTML_RPT)' $$? ;                     \
	  if [ -d $(HTML_RPT) ] ; then                               \
	      cp $$INFO $(HTML_RPT) ;                                \
	      checkrc "cp $$INFO $(HTML_RPT)" $$? ;                  \
          fi ;                                                       \
	  echo "Wrote HTML report to ${HTML_RPT}" ;                  \
	fi ;                                                         \
	exit $$rc

report: excel info html

clean: clean_echo clean_subdirs
	rm -f *.info *.log *.counts *.gcov test.log test.time report.xlsx \
	    $(PYCOV_DB)
	rm -rf $(COVER_DB) $(COVER_DB)_pp $(HTML_RPT) $(PER_TEST_COVERAGE) cover_db.d src
