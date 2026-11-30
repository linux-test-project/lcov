#!/usr/bin/env python3
"""
Parallel test driver for LCOV test infrastructure.

Replaces shell-based runtests with Python implementation supporting
parallel execution via -j N flag.

Default execution is serial. Use -j N for parallel execution.
-j 0 uses number of available CPU cores.
"""

import argparse
import json
import os
import sys
import re
import time
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor, as_completed
import threading
import subprocess

# Import local utilities
sys.path.insert(0, str(Path(__file__).parent))
from common import (
    timestamp, detail, marker, find_topdir, get_parallel_default,
    BOLD, GREEN, RED, BLUE, RESET,
)
from test_worker import run_test_worker, TestResult


def parse_args():
    """Parse command-line arguments."""
    parser = argparse.ArgumentParser(
        description='Run LCOV tests in parallel',
        usage='%(prog)s [MAKE] [TESTS...] [OPTIONS]'
    )
    
    # First positional arg might be 'make' (for backward compat with shell script)
    # We'll filter it out later if needed
    parser.add_argument('tests', nargs='*', default=[],
                        help='Specific tests to run (default: from Makefile)')
    
    parser.add_argument('-j', '--parallel', type=int, default=None,
                        help='Number of parallel workers (default: serial; 0=CPU count)')
    
    parser.add_argument('--coverage', metavar='DB',
                        help='Enable coverage mode with database path')
    
    parser.add_argument('--script-args', dest='script_args',
                        help='Arguments to pass to test scripts')
    
    parser.add_argument('--keep-logs', action='store_true',
                        help='Keep per-test log files after merge')
    
    parser.add_argument('-k', '--keep-going', action='store_true',
                        help='Continue on test failure')
    
    parser.add_argument('-v', '--verbose', action='store_true',
                        help='Verbose output')
    
    parser.add_argument('--list', action='store_true',
                        help='List discovered tests without running')
    
    parser.add_argument('--timeout', type=int, default=None,
                        help='Per-test timeout in seconds (default: 1200s if coverage, 300s otherwise)')
    
    parser.add_argument('--record-times', dest='record_times', metavar='FILE',
                        help='Write the duration of each test of this run to FILE (JSON)')

    parser.add_argument('--expected-times', dest='expected_times', metavar='FILE',
                        help='Start the tests longest first, by the durations in FILE'
                             ' (as written by --record-times)')

    parser.add_argument('-s', '--silent', action='store_true',
                        help='Silent mode (for Makefile compatibility)')
    
    parser.add_argument('--debug', action='store_true',
                        help='Enable debug output')
    
    args = parser.parse_args()

    if not args.timeout:
        args.timeout = 1200 if args.coverage else 300
    
    # Filter out 'make' from tests (backward compat with original shell script)
    # Original: runtests "$(MAKE)" $(TESTS) $(OPTS)
    if args.tests and args.tests[0] in ('make', 'gmake', 'gnumake'):
        args.tests = args.tests[1:]

    return args




class TestRunner:
    """Main test runner class."""
    
    def __init__(self, args):
        self.args = args
        self.topdir = find_topdir()
        self.log_dir = self.topdir / 'test.log.d'
        self.coverage_dir = self.topdir / 'cover_db.d'
        # Default: serial (parallel=1)
        # --parallel 0: use CPU count
        # --parallel N: use N
        if args.parallel is None:
            self.parallel = 1
        elif args.parallel == 0:
            self.parallel = get_parallel_default()
        else:
            self.parallel = args.parallel
        self.results = []
        self.results_lock = threading.Lock()
        self.print_lock = threading.Lock()
        self.start_time = None
        
    def setup(self):
        """Initialize test environment."""
        # Create log directory
        self.log_dir.mkdir(parents=True, exist_ok=True)
        
        # Clean old logs
        for f in self.log_dir.glob('*.log'):
            f.unlink()
        
        # Create coverage directory if needed
        if self.args.coverage:
            self.coverage_dir.mkdir(parents=True, exist_ok=True)
        
        # Initialize main log file.  Each test's log is appended to it as soon
        #   as the test finishes (see _append_log), in completion order, so a
        #   long run can be followed - and what finished survives if the run is
        #   killed.
        log_file = self.topdir / 'test.log'
        with open(log_file, 'w') as f:
            f.write(marker() + '\n')
            f.write(detail('DATE', timestamp()) + '\n')
            f.write(detail('TOOL', 'runtests.py') + '\n')
            f.write('\n')
        
        # Run testsuite_init
        self._run_init_script()
        
        self.start_time = time.time()
    
    def _run_init_script(self):
        """Run testsuite_init to capture system info."""
        init_script = self.topdir / 'bin' / 'testsuite_init'
        if init_script.exists():
            try:
                subprocess.run([str(init_script)], check=True,
                              stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, cwd=str(self.topdir))
            except subprocess.CalledProcessError:
                pass  # Non-fatal if init fails
    
    def _resolve_test_arg(self, t: str):
        """
        Resolve one command-line test argument to (name, path).

        A test may be named relative to the tests topdir ('lcov/xs_test') or
        relative to the current directory -- the latter is what 'make check' in
        a leaf directory produces, because common.mak passes the directory's own
        $(TESTS) ('xs1.sh') to a driver that used to look only under
        topdir.  That mismatch made every leaf-directory 'make check' report
        "No tests found".  Try topdir first (the historical behaviour, and the
        form a user typing a path from the tests root uses), then the
        invocation directory.

        The returned NAME is always relative to topdir, so the per-test log
        file and coverage database are identified the same way no matter which
        directory the run was launched from.
        """
        for base in (self.topdir, Path.cwd()):
            path = (base / t)
            if not path.exists():
                continue
            path = path.resolve()
            try:
                name = str(path.relative_to(self.topdir.resolve()))
            except ValueError:
                # Outside the tests tree: fall back to the name as given.
                name = t
            return name, path
        return None, None

    def discover_tests(self, makefile_path: Path = None):
        """
        Discover tests from Makefile TESTS variable or command line.
        Returns list of (test_name, test_path) tuples.
        """
        tests = []

        if self.args.tests:
            # Explicit tests from command line
            for t in self.args.tests:
                name, test_path = self._resolve_test_arg(t)
                if test_path is None:
                    print(f"Warning: test '{t}' not found", file=sys.stderr)
                    continue
                if test_path.is_dir():
                    # Check if it has a Makefile with TESTS
                    sub_makefile = test_path / 'Makefile'
                    if sub_makefile.exists():
                        sub_tests = self._parse_tests_variable(sub_makefile)
                        if sub_tests:
                            # Recurse into this directory
                            tests.extend(self._discover_from_makefile(sub_makefile, name))
                        else:
                            # Leaf directory - find scripts
                            tests.extend(self._discover_in_dir(test_path, name))
                    else:
                        # No Makefile, find scripts
                        tests.extend(self._discover_in_dir(test_path, name))
                else:
                    tests.append((name, test_path))
        else:
            # Discover from Makefile
            makefile = makefile_path or (self.topdir / 'Makefile')
            if makefile.exists():
                tests = self._discover_from_makefile(makefile, '')
        
        return tests
    
    def _discover_from_makefile(self, makefile: Path, prefix: str):
        """Recursively discover tests from a Makefile."""
        tests = []
        
        # Parse TESTS variable
        tests_var = self._parse_tests_variable(makefile)
        
        for test_name in tests_var:
            test_path = makefile.parent / test_name
            rel_name = f"{prefix}/{test_name}" if prefix else test_name
            
            if test_path.is_dir():
                # Check for sub-Makefile
                sub_makefile = test_path / 'Makefile'
                if sub_makefile.exists():
                    # Check if this Makefile has its own TESTS
                    sub_tests = self._parse_tests_variable(sub_makefile)
                    if sub_tests:
                        # Recurse into subdirectory
                        tests.extend(self._discover_from_makefile(sub_makefile, rel_name))
                    else:
                        # Leaf directory - find .sh scripts
                        tests.extend(self._discover_in_dir(test_path, rel_name))
                else:
                    # No Makefile, find .sh scripts
                    tests.extend(self._discover_in_dir(test_path, rel_name))
            else:
                # It's a file (script)
                tests.append((rel_name.rstrip('/'), test_path))
        
        return tests
    
    def _discover_in_dir(self, dir_path: Path, prefix: str):
        """Discover test scripts in a directory."""
        tests = []
        for f in sorted(dir_path.iterdir()):
            if f.is_file() and f.suffix == '.sh':
                rel_name = f"{prefix}/{f.name}" if prefix else f.name
                tests.append((rel_name, f))
        return tests
    
    def _parse_tests_variable(self, makefile: Path) -> list:
        """Parse TESTS variable from Makefile."""
        tests = []
        try:
            content = makefile.read_text()
            # Handle line continuations (backslash at end of line)
            content = re.sub(r'\\\n\s*', ' ', content)
            # Match: TESTS := a b c or TESTS = a b c
            match = re.search(r'^TESTS\s*[:?]?=\s*(.+?)$', content, re.MULTILINE)
            if match:
                # Split on whitespace, filter empty and backslashes
                tests = [t.rstrip('/') for t in match.group(1).split() if t and t != '\\']
        except Exception:
            pass
        return tests

    def run_all_tests(self, tests: list):
        """
        Run all tests in parallel using ThreadPoolExecutor.
        tests: list of (test_name, test_path) tuples
        """
        total = len(tests)
        if total == 0:
            return
        
        if not self.args.silent:
            with self.print_lock:
                parallel_str = f"parallel={self.parallel}" if self.parallel > 1 else "serial"
                print(f"{BOLD}Starting tests{RESET} ({parallel_str})")
        
        # Debug output
        if self.args.debug:
            print(f"DEBUG: Creating ThreadPoolExecutor with max_workers={self.parallel}", file=sys.stderr)
            sys.stderr.flush()
        
        # Use ThreadPoolExecutor - threads don't have pickling issues
        # and the worker function uses subprocess.run() for actual test execution
        with ThreadPoolExecutor(max_workers=self.parallel) as executor:
            if self.args.debug:
                print(f"DEBUG: ThreadPoolExecutor created, submitting {total} tests", file=sys.stderr)
                sys.stderr.flush()
            
            # Use map for simpler parallel execution
            test_args = [
                (test_name, str(test_path), str(self.log_dir), str(self.topdir),
                 str(self.coverage_dir), self.args.script_args, self.args.timeout,
                 self.args.coverage, self.args.debug)
                for test_name, test_path in tests
            ]
            
            # Submit all tests
            futures = [executor.submit(run_test_worker, *args) for args in test_args]
            if self.args.debug:
                print(f"DEBUG: All tests submitted, waiting for completion", file=sys.stderr)
                sys.stderr.flush()
            
            # Collect results as they complete
            for future in as_completed(futures):
                try:
                    result = future.result()
                    with self.results_lock:
                        self.results.append(result)
                    self._append_log(result)
                    self._print_result(result)
                except Exception as e:
                    # Find which test failed
                    idx = futures.index(future)
                    test_name, test_path = tests[idx]
                    error_result = TestResult(
                        name=test_name,
                        result='fail',
                        exit_code=1,
                        duration_ms=0,
                        memory_kb=0,
                        error_msg=str(e)
                    )
                    with self.results_lock:
                        self.results.append(error_result)
                    self._append_log(error_result)
                    self._print_result(error_result)

    def order_tests(self, tests: list):
        """Order the tests longest first, by the --expected-times durations.

        The executor starts the tests in list order.  In discovery order the
        longest tests tend to be last (lcov/xs_test, lcov/parallel_*, ...) -
        they then all run at the same time, at the end, on a fully loaded
        machine, and are those which hit the timeout.  Starting them first
        lets the short tests fill in around them, and shortens the run.

        Tests which have no recorded time - new ones - go first:  nothing is
        known about them, and starting a short test early costs nothing.  A
        missing or unreadable file leaves the order unchanged:  the first run
        after the tests are added has nothing to go by.
        """
        path = self.args.expected_times
        if not path:
            return tests
        try:
            with open(path) as f:
                expected = json.load(f)['times']
        except FileNotFoundError:
            if not self.args.silent:
                print(f"Info: no expected test times '{path}' - running in default order")
            return tests
        except Exception as e:
            print(f"Warning: cannot read expected test times '{path}': {e}"
                  " - running in default order")
            return tests
        # sorted() is stable:  equal and unknown times keep the default order
        return sorted(tests, key=lambda t: -float(expected.get(t[0], float('inf'))))

    def record_times(self):
        """Write the duration of each test which ran, for --expected-times.

        A test which was killed is recorded with the time it ran for - the
        timeout:  less than it needs, but enough to start it early next time.
        """
        path = self.args.record_times
        if not path:
            return
        with self.results_lock:
            times = {r.name: round(r.duration_ms / 1000.0, 1) for r in self.results}
            results = {r.name: r.result for r in self.results}
        data = {'parallel': self.parallel,
                'timeout': self.args.timeout,
                'times': times,
                'results': results}
        try:
            tmp = path + '.tmp'
            with open(tmp, 'w') as f:
                json.dump(data, f, indent=1, sort_keys=True)
                f.write('\n')
            os.replace(tmp, path)
        except Exception as e:
            print(f"Warning: cannot write test times '{path}': {e}")

    def _append_log(self, result: TestResult):
        """Append the log of a test which just finished to test.log."""
        log_file = self.topdir / 'test.log'
        with self.results_lock:
            with open(log_file, 'a') as f:
                if result.log_file and result.log_file.exists():
                    f.write(result.log_file.read_text())
                else:
                    # the worker itself failed, so there is no per-test log
                    f.write(marker() + '\n')
                    f.write(detail('TESTNAME', result.name) + '\n')
                    f.write(detail('ERROR', result.error_msg or 'no log') + '\n')
                f.write('\n')
    
    def _print_result(self, result: TestResult):
        """Print test result (thread-safe)."""
        if self.args.silent:
            return
        
        fieldWidth = 35
        name = result.name
        if len(name) > fieldWidth:
            name = '...' + name[-(fieldWidth-3):]
        else:
            name += '.' * (fieldWidth - len(name))
        
        if result.result == 'pass':
            color = GREEN
        elif result.result == 'skip':
            color = BLUE
        else:
            color = RED
        
        timing = ''
        if result.duration_ms > 0:
            sec = result.duration_ms / 1000
            timing = f" (time {sec:.1f}s"
            if result.memory_kb > 0:
                mem_mb = result.memory_kb / 1024
                timing += f", mem {mem_mb:.1f}MB"
            timing += ")"
        
        with self.print_lock:
            print(f"{name} [{color}{result.result}{RESET}]{timing}")
    
    def merge_logs(self):
        """Remove the per-test logs:  each is already in test.log."""
        # Clean up per-test logs unless keeping
        if not self.args.keep_logs:
            for f in self.log_dir.glob('*.log'):
                f.unlink()
            try:
                self.log_dir.rmdir()
            except OSError:
                pass
    
    def merge_coverage(self):
        """Merge all per-test coverage databases."""
        if not self.args.coverage:
            return
        
        # For Perl coverage: we need to merge cover_db.d/* into cover_db
        # Devel::Cover doesn't have a simple merge command, so we use
        # the approach of pointing to the directory and letting 'cover' find all
        
        # Write a note about per-test coverage
        log_file = self.topdir / 'test.log'
        with open(log_file, 'a') as f:
            f.write(marker() + '\n')
            f.write(detail('COVERAGE', 'Per-test databases in cover_db.d/') + '\n')
        
        # For Python coverage: combine using coverage command
        pycov_files = list(self.coverage_dir.glob('*_py'))
        if pycov_files:
            try:
                # Create .coverage file by combining
                result = subprocess.run(
                    ['coverage', 'combine'] + [str(f) for f in pycov_files],
                    cwd=str(self.topdir),
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                    check=False
                )
                if result.returncode != 0 and self.args.verbose:
                    print(f"Warning: coverage combine failed (exit {result.returncode})")
                # Move to expected location
                coverage_file = self.topdir / '.coverage'
                pycov_file = self.topdir / 'pycov.dat'
                if coverage_file.exists() and not pycov_file.exists():
                    coverage_file.rename(pycov_file)
            except Exception as e:
                if self.args.verbose:
                    print(f"Warning: coverage combine failed: {e}")
    
    def print_summary(self):
        """Print test summary and return exit code."""
        passed = sum(1 for r in self.results if r.result == 'pass')
        failed = sum(1 for r in self.results if r.result == 'fail')
        skipped = sum(1 for r in self.results if r.result == 'skip')
        killed = sum(1 for r in self.results if r.result == 'kill')
        total = len(self.results)
        
        total_time_ms = sum(r.duration_ms for r in self.results)
        total_mem_kb = sum(r.memory_kb for r in self.results)
        
        # Write counts file
        counts_file = self.topdir / 'test.counts'
        with open(counts_file, 'w') as f:
            f.write(f"start_time {self.start_time}\n")
            for r in self.results:
                f.write(f"{r.result} {r.name}\n")
                if r.duration_ms > 0:
                    f.write(f"elapsed {r.name} {r.duration_ms}\n")
                if r.memory_kb > 0:
                    f.write(f"resident {r.name} {r.memory_kb}\n")
            f.write(f"end_time {time.time()}\n")
        
        # Print summary
        if not self.args.silent:
            total_sec = total_time_ms / 1000
            mem_mb = total_mem_kb / 1024
            
            msg = f"{BOLD}{total} tests executed{RESET}"
            pass_str = f"{GREEN}{passed} passed{RESET}" if passed > 0 else f"{passed} passed"
            fail_str = f"{RED}{failed} failed{RESET}" if failed > 0 else f"{failed} failed"
            skip_str = f"{BLUE}{skipped} skipped{RESET}" if skipped > 0 else f"{skipped} skipped"
            
            print(f"{msg}, {pass_str}, {fail_str}, {skip_str}{RESET}")
            if killed > 0:
                print(f"  {RED}{killed} tests killed (timeout){RESET}")
            print(f"Result log stored in {self.topdir}/test.log")
        
        # Return exit code
        if failed > 0 or killed > 0:
            return 1
        elif skipped > 0:
            return 2
        return 0
    
    def cleanup(self):
        """Cleanup on exit."""
        # Run testsuite_exit
        exit_script = self.topdir / 'bin' / 'testsuite_exit'
        if exit_script.exists():
            try:
                subprocess.run([str(exit_script)], check=False,
                              stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, cwd=str(self.topdir))
            except Exception:
                pass
    
    def run(self):
        """Main entry point."""
        try:
            self.setup()
            
            # Discover tests
            tests = self.discover_tests()
            
            if self.args.list:
                # Just list and exit
                for name, path in tests:
                    print(name)
                return 0
            
            if not tests:
                if not self.args.silent:
                    print("No tests found")
                return 0
            
            # Run tests
            tests = self.order_tests(tests)
            self.run_all_tests(tests)
            self.record_times()
            
            # Merge results
            self.merge_logs()
            self.merge_coverage()
            
            # Print summary
            return self.print_summary()
            
        finally:
            self.cleanup()


def main():
    args = parse_args()
    runner = TestRunner(args)
    sys.exit(runner.run())


if __name__ == '__main__':
    main()
