include ../../common.mak

# Split into parts to balance execution time and allow parallelism.  Each part
#   runs in its own working directory (<part>.d), so they cannot collide.
TESTS := parallel_fail.sh parallel_fail2.sh parallel_fail3.sh

clean:
	for t in $(TESTS) ; do ./$$t --clean ; done
