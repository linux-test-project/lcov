include ../../common.mak

# Split into parts which run in parallel.  Each part runs in its own working
#   directory (<part>.d), so they cannot collide.
TESTS := gcno.sh gcov.sh

clean:
	for t in $(TESTS) ; do ./$$t --clean ; done
