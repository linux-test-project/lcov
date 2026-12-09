include ../common.mak

# The test is split into part1..part5 so that its tool invocations - the whole
# cost - run as five independent tests in parallel.  Each part runs in its own
# working directory (partN.d) and builds the shared inputs there via
# setup_common.sh, so they cannot collide.
TESTS := part1.sh part2.sh part3.sh part4.sh part5.sh

clean:
	for t in $(TESTS) ; do ./$$t --clean ; done
	rm -rf part1.d part2.d part3.d part4.d part5.d
