#
# Makefile for LCOV
#
# Make targets:
#   - install:   install LCOV tools and man pages on the system
#   - uninstall: remove tools and man pages from the system
#   - dist:      create files required for distribution, i.e. the lcov.tar.gz
#                and the lcov.rpm file. Just make sure to adjust the VERSION
#                and RELEASE variables below - both version and date strings
#                will be updated in all necessary files.
#   - checkstyle: check source files for coding style issues
#                 MODE=(full|diff) [UPDATE=1]
#   - clean:     remove all generated files
#   - release:   finalize release and create git tag for specified VERSION
#   - test:      run regression tests.
#                additional Make variables:
#                  COVERAGE=1
#                     - enable perl coverage data collection
#                  TESTCASE_ARGS=string
#                     - pass these arguments to testcase script
#                       Sample args:
#                          --update      - overwrite GOLD file with
#                                          result
#                          --parallel n  - use --parallel flag
#                          --home path   - path to lcov script
#                          --llvm        - use LLVM rather than gcc
#                         --keep-going   - don't stop on error
#                         --verbose      - echo commands to test.log
#                   Note that not all tests have been updated to use
#                   all flags

VERSION := $(shell bin/get_version.sh --version)
RELEASE := $(shell bin/get_version.sh --release)
FULL    := $(shell bin/get_version.sh --full)
# Tool name - can be overridden from command line
TOOL_NAME ?= LCOV

# Set this variable during 'make install' to specify the interpreters used in
# installed scripts, or leave empty to keep the current interpreter.
export LCOV_PERL_PATH   := /usr/bin/perl
export LCOV_PYTHON_PATH := /usr/bin/python3

PREFIX  := /usr/local

FIRST_CHAR = $(shell echo "$(DESTDIR)$(PREFIX)" | cut -c 1)
ifneq ("$(FIRST_CHAR)", "/")
$(error "DESTDIR + PREFIX expected to be absolute path - found $(FIRST_CHAR)")
endif

CFG_DIR := $(PREFIX)/etc
BIN_DIR := $(PREFIX)/bin
LIB_DIR := $(PREFIX)/lib/lcov
MAN_DIR := $(PREFIX)/share/man
SHARE_DIR := $(PREFIX)/share/lcov
HTML_DIR := $(SHARE_DIR)/html
SCRIPT_DIR := $(SHARE_DIR)/support-scripts

CFG_INST_DIR := $(DESTDIR)$(CFG_DIR)
BIN_INST_DIR := $(DESTDIR)$(BIN_DIR)
LIB_INST_DIR := $(DESTDIR)$(LIB_DIR)
MAN_INST_DIR := $(DESTDIR)$(MAN_DIR)
HTML_INST_DIR := $(DESTDIR)$(HTML_DIR)
SHARE_INST_DIR := $(DESTDIR)$(SHARE_DIR)
SCRIPT_INST_DIR := $(SHARE_INST_DIR)/support-scripts

TMP_DIR := $(shell mktemp -d)
FILES   := README.rst Makefile lcovrc \
	   $(wildcard bin/*) $(wildcard example/*) $(wildcard lib/*) \
	   doc $(wildcard docs/man/*) $(wildcard docs/*.rst) docs/conf.py \
	   $(wildcard rpm/*) $(wildcard scripts/*)
DIST_CONTENT := CONTRIBUTING COPYING README.rst Makefile lcovrc \
	bin example lib docs rpm scripts tests

EXES = \
	lcov genhtml geninfo genpng gendesc \
	perl2lcov py2lcov xml2lcov xml2lcovutil.py jacoco2lcov \
	llvm2lcov html2lcov
# there may be both public and non-public user scripts - so lets not show
#   any of their names
SCRIPTS = $(shell ls scripts | grep -v -E '([\#\~]|\.orig|\.bak|\.BAK)' )
LIBS = lcovutil.pm
MAN_SECTIONS = 1 5
# similarly, lets not talk about man pages
MANPAGES = $(foreach s, $(MAN_SECTIONS), $(foreach m, $(shell cd docs/_build/man ; ls *.$(s) 2>/dev/null), docs/_build/man/$(m)))

# Program for checking coding style
CHECKSTYLE = $(CURDIR)/bin/checkstyle.sh

INSTALL = install
FIX = $(realpath bin/fix.pl)
RM = rm -f
RMDIR = rmdir

export V
ifeq ("${V}","1")
	echocmd=
else
	echocmd=echo $1 ;
.SILENT:
endif

.PHONY: all info clean install uninstall rpms test

all: info

info:
	@echo "Available make targets:"
	@echo "  install   : install binaries and man pages in DESTDIR (default /)"
	@echo "  uninstall : delete binaries and man pages from DESTDIR (default /)"
	@echo "  dist      : create packages (RPM, tarball) ready for distribution"
	@echo "  check     : perform self-tests"
	@echo "  checkstyle: check source files for coding style issues"
	@echo "  doc       : build man and HTML format documentation"
	@echo "  xs_lib    : build C++ utilities (for improved performance)"
	@echo "  release   : finalize release and create git tag for specified VERSION"
	@echo "  test      : same as 'make check'"

clean:
	$(call echocmd,"  CLEAN   lcov")
	$(RM) lcov-*.tar.gz lcov-*.rpm doc xs_lib
	$(RM) -r ./bin/__pycache__
	$(MAKE) -C example -s clean
	$(MAKE) -C tests -s clean
	$(MAKE) -C docs -s clean
	find . \( -name '*.tdy' -o -name '*.orig' -o -name '*.rej' \) -a -type f | xargs rm -f
ifndef LCOV_NO_XS
	[ ! -f lib/LcovUtil/Makefile ] || $(MAKE) -C lib/LcovUtil clean
	$(RM) -r lib/LcovUtil/xs lib/LcovUtil/blib
endif

ifdef LCOV_NO_DOC
.PHONY: doc
doc:
	echo "OK - as requested:  not building documentation"
else
DOC_DIR := ./docs
DOC_SOURCE := $(DOC_DIR)/conf.py $(wildcard $(DOC_DIR)/*.rst $(DOC_DIR)/man/*.rst)
doc: $(DOC_SOURCE)
	$(MAKE) -C docs RELEASE=${VERSION} TOOL_NAME=$(TOOL_NAME) man html
	find docs/_build -type d -exec chmod u+x {} \; # apparent permissions bug??
	touch doc
endif

# want explicit targets that 'install' can check - such that 'make install'
# does nothing but install stuff (not build too).

# Build the XS extension unless LCOV_NO_XS is set.
ifdef LCOV_NO_XS
.PHONY: xs_lib
xs_lib:
else
XSDIR = $(CURDIR)/lib/LcovUtil

# Toolchain for the XS extension.  The C++ sources need a C++20-capable
# compiler, but the default g++ on PATH is frequently older than that - notably
# under an environment-modules setup, where a login shell may preload an old
# gcc.  Building against it fails, and because lcovutil.pm silently falls back
# to pure Perl when the library is missing, the failure shows up only as a much
# slower run.
#
# Set LCOV_CXX=/path/to/g++ to name the compiler explicitly;  otherwise whatever
# g++ is on PATH is used.  Arranging for that PATH - loading an environment
# module, sourcing a setup script, whatever the site requires - is the caller's
# job, not this Makefile's:  those mechanisms are specific to the machine lcov
# happens to be built on, and this Makefile ships to everyone.
#
# The lcov XS extension can only be loaded into the perl it was built with.
# Set XS_PERLS to the perls you want to build with - e.g.,
#     make xs_lib XS_PERLS="/usr/bin/perl /opt/perl-5.42/bin/perl"
# (default:  the 'perl' on PATH).  Each build is labelled with its perl version
# and saved in lib/LcovUtil/xs/<tag>.
# On startup, lcovutil.pm loads the extension built for the perl we are running
# in, or falls back to the pure Perl implementation if no matching extension
# is found.
# 'lib/LcovUtil/blib' is the most recent of the builds (and is labelled as for
# no perl while a build is in progress - so that a failed build is not
# loaded).  A build is redone if the sources are newer than the build.
XS_PERLS ?= perl
XS_SOURCES = $(wildcard $(XSDIR)/*.hpp $(XSDIR)/*.cpp) $(XSDIR)/LcovUtil.xs \
	$(XSDIR)/Makefile.PL
# the label of the builds which 'perl' can load:  lcovutil.pm's own, so the
#   build and the search agree
XS_TAG_CMD = LCOV_PURE_PERL=1 $$p -I$(CURDIR)/lib \
	-e 'require lcovutil; print lcovutil::xs_perl_tag()'

.PHONY: xs_lib
xs_lib:
	@set -e ; for p in $(XS_PERLS) ; do                                 \
	  tag=`$(XS_TAG_CMD)` || tag='' ;                                   \
	  if [ -z "$$tag" ] ; then                                          \
	    echo "XS_PERLS: '$$p' cannot run lib/lcovutil.pm" >&2 ;         \
	    exit 1 ;                                                        \
	  fi ;                                                              \
	  stamp=$(XSDIR)/xs/$$tag/perl_tag ;                                \
	  if [ -f $$stamp ] &&                                              \
	     [ -z "`find $(XS_SOURCES) -newer $$stamp`" ] ; then            \
	    echo "  XS extension for perl $$tag is up to date" ;            \
	    continue ;                                                      \
	  fi ;                                                              \
	  echo "  BUILD   XS extension for perl $$tag ($$p)" ;              \
	  mkdir -p $(XSDIR)/blib ;                                          \
	  echo "(unfinished build for $$tag)" > $(XSDIR)/blib/perl_tag ;    \
	  ( cd $(XSDIR) &&                                                  \
	    COVERAGE=$(COVERAGE) LCOV_CXX="$(LCOV_CXX)" $$p Makefile.PL &&  \
	    $(MAKE) -C $(XSDIR) ) ;                                         \
	  echo $$tag > $(XSDIR)/blib/perl_tag ;                             \
	  rm -rf $(XSDIR)/xs/$$tag ;                                        \
	  mkdir -p $(XSDIR)/xs ;                                            \
	  cp -pR $(XSDIR)/blib $(XSDIR)/xs/$$tag ;                          \
	done
endif

install: doc xs_lib
	$(INSTALL) -d -m 755 $(BIN_INST_DIR)
	for b in $(EXES) ; do                                    \
		$(call echocmd,"  INSTALL $(BIN_INST_DIR)/$$b")  \
		$(INSTALL) -m 755 bin/$$b $(BIN_INST_DIR)/$$b ;  \
		$(FIX) --version $(VERSION) --release $(RELEASE) \
		       --libdir $(LIB_DIR) --bindir $(BIN_DIR)   \
		       --fixver --fixlibdir --fixbindir          \
		       --exec $(BIN_INST_DIR)/$$b ;              \
	done
	$(INSTALL) -d -m 755 $(SCRIPT_INST_DIR)
	for s in $(SCRIPTS) ; do                                       \
		$(call echocmd,"  INSTALL $(SCRIPT_INST_DIR)/$$s")     \
		$(INSTALL) -m 755 scripts/$$s $(SCRIPT_INST_DIR)/$$s ; \
		$(FIX) --version $(VERSION) --release $(RELEASE)       \
		       --libdir $(LIB_DIR) --bindir $(BIN_DIR)         \
		       --fixver --fixlibdir                            \
		       --fixscriptdir --scriptdir $(SCRIPT_DIR)        \
		       --exec $(SCRIPT_INST_DIR)/$$s ;                 \
	done
	$(INSTALL) -d -m 755 $(LIB_INST_DIR)
	for l in $(LIBS) ; do                                    \
		$(call echocmd,"  INSTALL $(LIB_INST_DIR)/$$l")  \
		$(INSTALL) -m 644 lib/$$l $(LIB_INST_DIR)/$$l ;  \
		$(FIX) --version $(VERSION) --release $(RELEASE) \
		       --libdir $(LIB_DIR) --bindir $(BIN_DIR)   \
		       --fixver --fixlibdir --fixbindir          \
		       --exec $(LIB_INST_DIR)/$$l ;              \
	done
ifeq ($(LCOV_NO_DOC),)
	for section in $(MAN_SECTIONS) ; do                    \
		DEST=$(MAN_INST_DIR)/man$$section ;            \
		$(INSTALL) -d -m 755 $$DEST ;                  \
		for m in docs/_build/man/*.$$section ; do      \
			F=`basename "$$m"` ;                      \
			$(call echocmd,"  INSTALL $$DEST/$$F")    \
			  $(INSTALL) -m 644 "docs/_build/man/$$F" \
			  "$$DEST/$$F" ;                          \
			$(FIX) --version $(VERSION) --fixver --fixdate \
		         --fixscriptdir --scriptdir $(SCRIPT_DIR)      \
		         --manpage "$$DEST/$$F" ;                      \
		done ;                                                 \
	done
	for f in `( cd ./docs/_build ; find html -type f )` ; do \
		DEST=$(SHARE_INST_DIR)/`dirname $$f` ;           \
		$(INSTALL) -d -m 755 $$DEST ;                    \
		$(INSTALL) -m 644 "./docs/_build/$$f" "$$DEST" ;     \
	done
endif
	for d in example tests ; do \
		$(MAKE) -C $$d clean ; \
		find $$d -type d -exec mkdir -p -m 755 "$(SHARE_INST_DIR)/{}" \; ; \
		find $$d -type f -exec $(INSTALL) -m 644 "{}" "$(SHARE_INST_DIR)/{}" \; ; \
	done
	@chmod -R ugo+x $(SHARE_INST_DIR)/tests/bin
	@find $(SHARE_INST_DIR)/tests \( -name '*.sh' -o -name '*.pl' \) -exec chmod ugo+x {} \;
#   the loop above installs everything mode 644:  the example has a driver
#   script in it too, and an installed copy which cannot be run is no use
	@find $(SHARE_INST_DIR)/example -name '*.sh' -exec chmod ugo+x {} \;
	$(INSTALL) -d -m 755 $(CFG_INST_DIR)
	$(call echocmd,"  INSTALL $(CFG_INST_DIR)/lcovrc")
	$(INSTALL) -m 644 lcovrc $(CFG_INST_DIR)/lcovrc
	$(call echocmd,"  done INSTALL")

ifndef LCOV_NO_XS
	$(call echocmd,"  INSTALL XS extension")
	@set -e ; for p in $(XS_PERLS) ; do                                 \
	  tag=`$(XS_TAG_CMD)` ;                                             \
	  dlext=`$$p -MConfig -e 'print $$Config{dlext}'` ;                 \
	  from=lib/LcovUtil/xs/$$tag ;                                      \
	  to=$(LIB_INST_DIR)/LcovUtil/xs/$$tag ;                            \
	  echo "  INSTALL $$to" ;                                           \
	  $(INSTALL) -d -m 755 $$to/lib $$to/arch/auto/LcovUtil ;           \
	  $(INSTALL) -m 644 $$from/lib/LcovUtil.pm $$to/lib/LcovUtil.pm ;   \
	  $(INSTALL) -m 755 $$from/arch/auto/LcovUtil/LcovUtil.$$dlext      \
	    $$to/arch/auto/LcovUtil/LcovUtil.$$dlext ;                      \
	  $(INSTALL) -m 644 $$from/perl_tag $$to/perl_tag ;                 \
	done
endif


uninstall:
	for b in $(EXES) ; do \
		$(call echocmd,"  UNINST  $(BIN_INST_DIR)/$$b") \
		$(RM) $(BIN_INST_DIR)/$$b ; \
	done
	$(RMDIR) $(BIN_INST_DIR) || true
	# .../lib/lcov installed by us - so safe to remove
	$(call echocmd,"  UNINST  $(LIB_INST_DIR)")
	$(RM) -r $(LIB_INST_DIR)
	$(call echocmd,"  UNINST  $(shell dirname $(LIB_INST_DIR)) (if empty)")
	$(RMDIR) `dirname $(LIB_INST_DIR)` || true
	# .../share/lcov installed by us - so safe to remove
	$(call echocmd,"  UNINST  $(SHARE_INST_DIR)")
	$(RM) -r $(SHARE_INST_DIR)
	$(call echocmd,"  UNINST  $(MAN_INST_DIR) pages")
	for section in $(MAN_SECTIONS) ; do         \
		DEST=$(MAN_INST_DIR)/man$$section ; \
		for m in man/*.$$section ; do       \
			F=`basename $$m` ;          \
			$(RM) $$DEST/$$F ;          \
		done ;                              \
		$(RMDIR) $$DEST || true;            \
	done
	$(call echocmd,"  UNINST $(MAN_INST_DIR) (if empty)")
	$(RMDIR) $(MAN_INST_DIR) || true;
	$(call echocmd,"  UNINST $(shell dirname $(SHARE_INST_DIR)) (if empty)")
	$(RMDIR) `dirname $(SHARE_INST_DIR)`
	$(call echocmd,"  UNINST  $(CFG_INST_DIR)/lcovrc")
	$(RM) $(CFG_INST_DIR)/lcovrc
	$(RMDIR) $(CFG_INST_DIR) || true
	$(call echocmd,"  UNINST  $(DESTDIR)/$(PREFIX)")
	$(RMDIR) $(DESTDIR)$(PREFIX) || true

dist: lcov-$(VERSION).tar.gz lcov-$(VERSION)-$(RELEASE).noarch.rpm \
      lcov-$(VERSION)-$(RELEASE).src.rpm

lcov-$(VERSION).tar.gz: $(FILES)
	$(call echocmd,"  DIST    lcov-$(VERSION).tar.gz")
	$(RM) -r $(TMP_DIR)/lcov-$(VERSION)
	mkdir -p -m 755 $(TMP_DIR)/lcov-$(VERSION)
	cp -r $(DIST_CONTENT) $(TMP_DIR)/lcov-$(VERSION)
	./bin/copy_dates.sh . $(TMP_DIR)/lcov-$(VERSION)
	$(MAKE) -s -C $(TMP_DIR)/lcov-$(VERSION) clean >/dev/null
	cd $(TMP_DIR)/lcov-$(VERSION) ; \
	$(FIX) --version $(VERSION) --release $(RELEASE) \
	       --verfile .version --fixver --fixdate     \
	       $(patsubst %,bin/%,$(EXES)) $(patsubst %,scripts/%,$(SCRIPTS)) \
	       $(patsubst %,lib/%,$(LIBS))               \
	       README.rst rpm/lcov.spec
	./bin/get_changes.sh > $(TMP_DIR)/lcov-$(VERSION)/CHANGES || true
	touch $(TMP_DIR)/lcov-$(VERSION)/doc
	cd $(TMP_DIR) ; \
	tar cfz $(TMP_DIR)/lcov-$(VERSION).tar.gz lcov-$(VERSION) \
	    --owner root --group root
	mv $(TMP_DIR)/lcov-$(VERSION).tar.gz .
	$(RM) -r $(TMP_DIR)

lcov-$(VERSION)-$(RELEASE).noarch.rpm: rpms
lcov-$(VERSION)-$(RELEASE).src.rpm: rpms

rpms: doc lcov-$(VERSION).tar.gz
	$(call echocmd,"  DIST    lcov-$(VERSION)-$(RELEASE).noarch.rpm")
	mkdir -p -m 755 $(TMP_DIR)
	mkdir -m 755 $(TMP_DIR)/BUILD
	mkdir -m 755 $(TMP_DIR)/RPMS
	mkdir -m 755 $(TMP_DIR)/SOURCES
	mkdir -m 755 $(TMP_DIR)/SRPMS
	cp lcov-$(VERSION).tar.gz $(TMP_DIR)/SOURCES
	( \
	  cd $(TMP_DIR)/BUILD ; \
	  tar xfz ../SOURCES/lcov-$(VERSION).tar.gz \
		lcov-$(VERSION)/rpm/lcov.spec \
	)
	rpmbuild --define '_topdir $(TMP_DIR)' --define '_buildhost localhost' \
		 --define "_target_os linux" \
		 --undefine vendor --undefine packager \
		 -ba $(TMP_DIR)/BUILD/lcov-$(VERSION)/rpm/lcov.spec --quiet
	mv $(TMP_DIR)/RPMS/noarch/lcov-$(VERSION)-$(RELEASE).noarch.rpm .
	$(call echocmd,"  DIST    lcov-$(VERSION)-$(RELEASE).src.rpm")
	mv $(TMP_DIR)/SRPMS/lcov-$(VERSION)-$(RELEASE).src.rpm .
	$(RM) -r $(TMP_DIR)

ifeq ($(COVERAGE), 1)
# write to .../tests/cover_db
export COVER_DB := $(shell echo `pwd`/tests/cover_db)
export PYCOV_DB := $(shell echo `pwd`/tests/pycov.dat)
export HTML_RPT := $(shell echo `pwd`/lcov_coverage)
#export LCOV_FORCE_PARALLEL = 1
endif
export TESTCASE_ARGS

test: check

# for COVERAGE mode check: run once with LCOV_FORCE_PARALLEL=1 and
#   once without - so we can merge the result
#
# Setting the first pass's test.log aside and appending it to the second's is
#   bookkeeping:  both passes report what they found through the sub-makes which
#   ran them, so a test.log which is not where it was left means something
#   happened to the logs and not to the tests.  Guard both moves, because 'rm
#   test.parallel.log' is the last command of the recipe line which merges them
#   and its exit status is therefore the exit status of 'check' - a missing file
#   fails the build, reported as an 'Error 1' a hundred lines below two passes
#   which both said everything passed.  Name what is missing instead, and leave
#   the target's exit status to the tests.
check: xs_lib
	if [ "x$(COVERAGE)" != 'x' ] ; then                                 \
	  mkdir -p -m 755 $(COVER_DB) ;                                     \
	  echo "*** Run once, force parallel ***" ;                         \
	  LCOV_FORCE_PARALLEL=1 $(MAKE) -s -C tests check LCOV_HOME=`pwd` ; \
	  LCOV_FORCE_PARALLEL=1 $(MAKE) -s -C example LCOV_HOME=`pwd` ;     \
	  if [ -f tests/test.log ] ; then                                   \
	    mv tests/test.log tests/test.parallel.log ;                     \
	  else                                                              \
	    echo "*** WARNING: the parallel pass left no tests/test.log" ;  \
	  fi ;                                                              \
	  echo "*** Run again, no force ***" ;                              \
	fi
	@$(MAKE) -s -C tests check LCOV_HOME=`pwd`
	@if [ "x$(COVERAGE)" != 'x' ] ; then                        \
	  $(MAKE) -s -C example LCOV_HOME=`pwd`;                    \
	  $(MAKE) -s -C tests report ;                              \
	  ( cd tests ;                                              \
	    if [ -f test.parallel.log ] ; then                      \
	      echo " ----- parallel execution ----" >> test.log ;   \
	      cat test.parallel.log >> test.log ;                   \
	      rm -f test.parallel.log ;                             \
	    else                                                    \
	      echo "*** WARNING: no tests/test.parallel.log -"      \
	           "test.log holds the serial pass only" ;          \
	    fi                                                      \
	  ) ;                                                       \
	fi
# 'grep' answers 0 for found, 1 for not found, and 2 for missing or
#    unreadable file
	grep uninitialized tests/test.log ;                        \
	RC=$$? ;                                                   \
	if [ 0 = $$RC ] ; then                                     \
	   echo "found 'uninitialized'" ;                          \
	elif [ 1 != $$RC ] ; then                                  \
	   echo "*** WARNING: skipped the 'uninitialized' check" ; \
	fi

# Files to be checked for coding style issue issues -
#   - anything containing "#!/usr/bin/env perl" or the like
#   - anything named *.pm - expected to be perl module
# ... as long as the name doesn't end in .tdy or .orig
checkstyle:
ifeq ($(MODE),full)
	@echo "Checking source files for coding style issues (MODE=full):"
else
	@echo "Checking changes in source files for coding style issues (MODE=diff):"
endif
	@RC=0 ;                                                  \
	CHECKFILES=`find bin lib scripts tests -path ./.git -prune -o \( \( -type f -exec grep -q '^#!.*perl' {} \; \) -o -name '*.pm' -type f \) -not \( -name '*.tdy' -o -name '*.orig' -o -name '*~' -o -name '*.sh' \) -print `; \
	for FILE in $$CHECKFILES ; do                            \
	  $(CHECKSTYLE) "$$FILE";                                \
	  if [ 0 != $$? ] ; then                                 \
	    RC=1;                                                \
	    echo "saw mismatch for $$FILE";                      \
	    if [ -f $$FILE.tdy -a "$(UPDATE)x" != 'x' ]; then    \
	      echo "updating $$FILE";                            \
	      mv $$FILE $$FILE.orig;                             \
	      mv $$FILE.tdy $$FILE ;                             \
	    fi                                                   \
	  fi                                                     \
	done ;                                                   \
	exit $$RC

release:
	@if [ "$(origin VERSION)" != "command line" ] ; then echo "Please specify new version number, e.g. VERSION=1.16" >&2 ; exit 1 ; fi
	@if [ -n "$$(git status --porcelain 2>&1)" ] ; then echo "The repository contains uncommitted changes" >&2 ; exit 1 ; fi
	@if [ -n "$$(git tag -l v$(VERSION))" ] ; then echo "A tag for the specified version already exists (v$(VERSION))" >&2 ; exit 1 ; fi
	@echo "Preparing release tag for version $(VERSION)"
	git checkout master
	bin/copy_dates.sh . .
	$(FIX) --version $(VERSION) --release $(RELEASE) \
	       --fixver --fixdate \
	       README.rst rpm/lcov.spec
	git commit -a -s -m "lcov: Finalize release $(VERSION)"
	git tag v$(VERSION) -m "LCOV version $(VERSION)"
	@echo "**********************************************"
	@echo "Release tag v$(VERSION) successfully created"
	@echo "Next steps:"
	@echo " - Review resulting commit and tag"
	@echo " - Publish with: git push origin master v$(VERSION)"
	@echo "**********************************************"

