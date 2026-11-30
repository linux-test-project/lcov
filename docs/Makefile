# Minimal makefile for Sphinx documentation
#

# You can set these variables from the command line.
RELEASE       ?= 2.5
TOOL_NAME     ?= LCOV
BUILD_DATE    ?= $(shell date +%Y-%m-%d)
SPHINXOPTS    ?= -D release=$(RELEASE) -D version=$(RELEASE) -D today=$(BUILD_DATE)
SPHINXBUILD   ?= sphinx-build
SOURCEDIR     = .
BUILDDIR      = _build

# Put it first so that "make" without argument is like "make help".
help:
	@LCOV_BUILD_DATE=$(BUILD_DATE) LCOV_RELEASE=$(RELEASE) TOOL_NAME=$(TOOL_NAME) $(SPHINXBUILD) -M help "$(SOURCEDIR)" "$(BUILDDIR)" $(SPHINXOPTS) $(O)

.PHONY: clean help Makefile

# Do not run the Sphinx builds in parallel:  every builder invoked via "-M"
#   shares $(BUILDDIR)/doctrees, and Sphinx rewrites those pickles in place
#   (non-atomically).  With "make -j ... man html", one build can read a doctree
#   the other has just truncated and die with "EOFError: Ran out of input".
#   Serial is also cheaper:  the second build reuses the first's doctrees
#   instead of re-parsing every source.
.NOTPARALLEL:

# Catch-all target: route all unknown targets to Sphinx using the new
# "make mode" option.  $(O) is meant as a shortcut for $(SPHINXOPTS).
%: Makefile
	@LCOV_BUILD_DATE=$(BUILD_DATE) LCOV_RELEASE=$(RELEASE) TOOL_NAME=$(TOOL_NAME) $(SPHINXBUILD) -M $@ "$(SOURCEDIR)" "$(BUILDDIR)" $(SPHINXOPTS) $(O)

clean:
	rm -rf __pycache__
