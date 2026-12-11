ifeq ($(COVERAGE), 1)
ifeq ($(COVER_DB),)
export COVER_DB := $(shell pwd)/cover_db
export PYCOV_DB := $(shell pwd)/pycov.dat
endif
endif

include ../common.mak

# separate lines - so new tests can be added without conflict
TESTS := \
  analyzeInfoFiles_test.sh \
  annotateutil_test.sh \
  get_signature_test.sh \
  gitblame_test.sh \
  gitdiff_test.sh \
  gitversion_test.sh \
  batchgitversion_test.sh \
  p4annotate_test.sh \
  p4udiff_test.sh \
  p4version_test.sh \
  spreadsheet_test.sh

# runtests.py resolves test names relative to TOPDIR (tests/).
# When invoked directly from this subdirectory, prefix each name with
# the relative path from TOPDIR to here so the scripts can be found.
RELPREFIX := $(patsubst %/,%,$(TESTDIR:$(TOPDIR)%=%))
PREFIXED_TESTS := $(addprefix $(RELPREFIX)/,$(TESTS))

# the XS and the pure-Perl testcase databases are merged separately and only
#   their .info data is added together:  see the 'info' target in ../Makefile
check:
	$(TOPDIR)/bin/runtests.py $(PREFIXED_TESTS) $(OPTS)
ifneq ($(COVER_DB),)
	if [ -d $(TOPDIR)/cover_db.d ] ; then                          \
	  XS_DBS= ; PP_DBS= ;                                          \
	  for db in $(TOPDIR)/cover_db.d/* ; do                        \
	    case $$db in                                               \
	      *_pp) PP_DBS="$$PP_DBS $$db" ;;                          \
	      *_py) ;;                                                 \
	      *) XS_DBS="$$XS_DBS $$db" ;;                             \
	    esac ;                                                     \
	  done ;                                                       \
	  rm -f cover.log ;                                            \
	  INFO= ;                                                      \
	  for kind in xs pp ; do                                       \
	    if [ $$kind = xs ] ; then                                  \
	      db=$(COVER_DB) ; DBS=$$XS_DBS ;                          \
	    else                                                       \
	      db=$(COVER_DB)_pp ; DBS=$$PP_DBS ;                       \
	    fi ;                                                       \
	    if [ "x$$DBS" != 'x' ] ; then                              \
	      cover -write $$db $$DBS >> cover.log 2>&1 ;              \
	      cover $$db >> cover.log 2>&1 ;                           \
	      $(PERL2LCOV_TOOL) -o $(COVER_DB)/perlcov_$$kind.info $$db \
	        --ignore-errors unsupported,unused,inconsistent,empty  \
	        --keep-going ;                                         \
	      INFO="$$INFO -a $(COVER_DB)/perlcov_$$kind.info" ;       \
	    fi ;                                                       \
	  done ;                                                       \
	  $(LCOV_TOOL) -o $(COVER_DB)/perlcov.info $$INFO --branch     \
	    --ignore-errors inconsistent,empty --keep-going ;          \
	  if [ -f $(COVER_DB)/perlcov.info ] ; then                    \
	    $(GENHTML_TOOL) -o $(COVER_DB)/report $(COVER_DB)/perlcov.info \
	      --flat --show-navigation --branch                        \
	      --ignore-errors inconsistent,corrupt --keep-going ;      \
	  fi ;                                                         \
	fi
endif

clean:
	rm -f *.log
	rm -rf cover_db cover_db_pp cover_db.dat cover_db.dat_pp cover_db.dat_py
	rm -rf spreadsheet_test.d

.PHONY: check clean
