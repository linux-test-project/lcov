include ../../common.mak

# The intent here is to have a stand-alone test which exercises every
# reachable line in the XS implementation.
#
# The former monolithic 'xs_test.sh' ran 233 perl fragments, each one twice (XS
# and LCOV_PURE_PERL=1) and, under --coverage, each of those under Devel::Cover.
# That was the whole cost of the test and it was strictly serial.  The fragments
# share no state, so the file was split into xs1..xs6 (~39 fragments each) which
# the harness runs in parallel.  Each part runs in its own working directory
# (xsN.d) via setup_common.sh, so they cannot collide on the fixed coverage
# output names.
#

# xs7 tests the loading of the extension rather than the classes it provides,
#   - is still a useful testcase even if we don't build XS
# xs8 and xs9 test the function related classes (FunctionAlias,
#   FunctionEntry, FunctionMap) - split in two because under --coverage on a
#   loaded node the one file took longer than the per-test timeout
# xs10..xs14 are the second halves of xs1, xs3, xs4, xs5 and xs6, split off
#   for the same reason - and xs15 that of xs2
# xs16 tests the native merges of the function classes against the Perl loops
#   they replace
# xs17 tests the argument shapes and XS guards of the function classes
# xs18 tests edge-case counts and shapes of the MC/DC, line and branch classes
TESTS := xs1.sh xs2.sh xs3.sh xs4.sh xs5.sh xs6.sh xs7.sh xs8.sh xs9.sh \
	xs10.sh xs11.sh xs12.sh xs13.sh xs14.sh xs15.sh xs16.sh \
	xs17.sh xs18.sh

clean:
	for t in $(TESTS) ; do ./$$t --clean ; done
	rm -f *.log *.dat
	rm -rf xs1.d xs2.d xs3.d xs4.d xs5.d xs6.d xs7.d xs8.d xs9.d \
	  xs10.d xs11.d xs12.d xs13.d xs14.d xs15.d xs16.d xs17.d xs18.d
