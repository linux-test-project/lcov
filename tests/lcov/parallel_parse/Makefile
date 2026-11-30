include ../../common.mak

# The test is split into parts to bound the time each one takes.  Each part
# runs in its own working directory (<part>.d) and shares its helpers via
# parallel_parse_common.sh, so they cannot collide.
TESTS := \
  parallel_parse.sh \
  parallel_parse2.sh

clean:
	for t in $(TESTS) ; do ./$$t --clean ; done
