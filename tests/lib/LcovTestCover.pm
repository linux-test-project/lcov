# Copyright (c) MediaTek USA Inc., 2026
#
# This program is free software;  you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or (at
# your option) any later version.
#
# This program is distributed in the hope that it will be useful, but
# WITHOUT ANY WARRANTY;  without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
# General Public License for more details.
#
# LcovTestCover:  load Devel::Cover for a testsuite process, with a separate
#   coverage database for each lcovutil backend.
#
#   perl -I<tests>/lib -MLcovTestCover=-db,DB,<other Devel::Cover options> ...
#
# is 'perl -MDevel::Cover=-db,DB,...', except that a process which runs with
# LCOV_PURE_PERL set (true, in the Perl sense - as lcovutil.pm tests it)
# writes to 'DB_pp' instead of 'DB'.
#
# Why:  when lcovutil.pm loads the XS extension, the XSUBs replace a number of
# its Perl subs, so an XS process's view of lcovutil.pm has no statements for
# those subs.  A Devel::Cover database keeps the structure of whichever process
# wrote a file first:  if that was an XS process, the hits a later pure-Perl
# process records in a replaced sub are dropped, and the sub's lines are
# reported not hit - or not reported at all.  Many testcases run both
# backends - some deliberately, whatever LCOV_PURE_PERL was set to when the
# suite started - so the backend has to choose the database, process by
# process.  Each database then holds one consistent structure;  they are
# translated separately and merged as .info data, where the structure no
# longer matters (see the 'info' target in tests/Makefile and
# 'generate_coverage' in tests/common.tst).
#
# A process whose XS load fails silently also runs pure Perl, but writes to
# 'DB':  that is harmless, as a database whose first writer was pure Perl
# records every line correctly.

package LcovTestCover;

use strict;
use warnings;

sub db_suffix
{
    return $ENV{LCOV_PURE_PERL} ? '_pp' : '';
}

sub import
{
    my ($class, @args) = @_;
    my $suffix = db_suffix();
    if ($suffix) {
        my $found;
        for (my $i = 0; $i < $#args; ++$i) {
            if ($args[$i] eq '-db') {
                $args[$i + 1] .= $suffix;
                $found = 1;
                last;
            }
        }
        # Devel::Cover's own default is 'cover_db'
        push(@args, '-db', 'cover_db' . $suffix) unless $found;
    }
    require Devel::Cover;
    Devel::Cover->import(@args);
}

1;
