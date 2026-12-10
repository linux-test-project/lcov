#!/usr/bin/env perl

# A '--gcov-tool' for 'geninfo2.sh':  runs the real gcov ($REAL_GCOV) and then
#   changes what it reports, to make the cases a real gcov produces too rarely to
#   write a fixture for - or not at all, but which geninfo is written to accept.
#   $MUTATE is a comma-separated list of:
#
#     nostdout        hide '--stdout' from '--help', as a gcov older than 9 does
#     nocalls         drop the 'calls' key of a line which has no calls
#     noreturned      drop the 'returned' count of every call
#     dupcall         repeat the calls of the first function line which has any
#                     on another line of that function:  one arc under two lines
#     own:FILE:LINE   also report the calls of every line gcov attributed to no
#                     function under line LINE of FILE, which must have a record
#     orphan:FUNC     drop the calls of every line of function FUNC
#     copy:FILE:A:B   also report the calls of line A of FILE under line B
#     recount:FILE:LINE  add one to the count of every call at line LINE of
#                     FILE - after 'own', so the copies there disagree with
#                     the calls they were copied from
#     garbage         gcov's JSON - on its standard output or in a file - is
#                     replaced by '{}'
#     text            the JSON gcov wrote to a file is replaced by the
#                     intermediate text format of gcov 8
#
#   'text' is for a capture which does not read gcov's standard output
#   (--preserve), 'garbage' for either, the others for one which does.

use strict;
use warnings;
use JSON::PP;
use IO::Compress::Gzip qw(gzip $GzipError);
use IO::Uncompress::Gunzip qw(gunzip $GunzipError);

my $gcov = $ENV{REAL_GCOV} or die("REAL_GCOV is not set\n");
my %mode;
foreach my $m (split(/,/, $ENV{MUTATE} // '')) {
    my ($k, @arg) = split(/:/, $m);
    push(@{$mode{$k}}, \@arg);
}

if (grep({ $_ eq '--help' } @ARGV)) {
    my $help = `$gcov --help`;
    $help =~ s/^.*--stdout.*\n//mg if exists($mode{nostdout});
    print($help);
    exit(0);
}

sub mutate
{
    my $json = shift;
    foreach my $f (@{$json->{files}}) {
        my $base = $f->{file};
        $base =~ s{^.*/}{};
        my %byLine = map({ $_->{line_number} => $_ } @{$f->{lines}});
        foreach my $l (@{$f->{lines}}) {
            delete($l->{calls})
                if exists($mode{nocalls}) && !@{$l->{calls} // []};
            if (exists($mode{noreturned})) {
                delete($_->{returned}) foreach (@{$l->{calls} // []});
            }
        }
        if (exists($mode{dupcall})) {
            my ($from) = grep({ defined($_->{function_name}) && @{$_->{calls}} }
                              @{$f->{lines}});
            if ($from) {
                my ($to) =
                    grep({ $_ != $from &&
                                 ($_->{function_name} // '') eq
                                 $from->{function_name} } @{$f->{lines}});
                push(@{$to->{calls}}, @{$from->{calls}}) if $to;
            }
        }
        foreach my $c (@{$mode{copy} // []}) {
            my ($file, $a, $b) = @$c;
            next unless $file eq $base;
            push(@{$byLine{$b}->{calls}}, @{$byLine{$a}->{calls}});
        }
        foreach my $o (@{$mode{orphan} // []}) {
            foreach my $l (@{$f->{lines}}) {
                $l->{calls} = []
                    if ($l->{function_name} // '') eq $o->[0];
            }
        }
    }
    foreach my $o (@{$mode{own} // []}) {
        my ($file, $line) = @$o;
        my @orphan;
        foreach my $f (@{$json->{files}}) {
            push(@orphan,
                 map({ map({ +{%$_} } @{$_->{calls} // []}) }
                     grep({ !defined($_->{function_name}) } @{$f->{lines}})));
        }
        foreach my $f (@{$json->{files}}) {
            next unless $f->{file} =~ m{(^|/)\Q$file\E$};
            foreach my $l (@{$f->{lines}}) {
                push(@{$l->{calls}}, @orphan) if $l->{line_number} == $line;
            }
        }
    }
    foreach my $r (@{$mode{recount} // []}) {
        my ($file, $line) = @$r;
        foreach my $f (@{$json->{files}}) {
            next unless $f->{file} =~ m{(^|/)\Q$file\E$};
            foreach my $l (@{$f->{lines}}) {
                next unless $l->{line_number} == $line;
                ++$_->{returned} foreach (@{$l->{calls} // []});
            }
        }
    }
    return $json;
}

# gcov 8's intermediate text, which is all geninfo reads of it:  the per-file
#   'file:', 'function:' and 'lcount:' records
sub to_text
{
    my $json = shift;
    my $text = '';
    foreach my $f (@{$json->{files}}) {
        $text .= "file:$f->{file}\n";
        foreach my $fn (@{$f->{functions}}) {
            $text .= "function:$fn->{start_line},$fn->{end_line}," .
                "$fn->{execution_count},$fn->{name}\n";
        }
        foreach my $l (@{$f->{lines}}) {
            $text .= "lcount:$l->{line_number},$l->{count}," .
                ($l->{unexecuted_block} ? 1 : 0) . "\n";
        }
    }
    return $text;
}

if (grep({ $_ eq '--stdout' || $_ eq '-t' } @ARGV)) {
    open(my $h, '-|', $gcov, @ARGV) or die("cannot run $gcov: $!\n");
    local $/;
    my $out = <$h>;
    close($h);
    my $rc = $?;
    if (0 == $rc) {
        print(exists($mode{garbage}) ? '{}' :
                  JSON::PP->new()->encode(mutate(JSON::PP->new()->decode($out)))
        );
    }
    exit($rc >> 8);
}

system($gcov, @ARGV);
my $rc = $?;
exit($rc >> 8) if $rc;
foreach my $j (glob('*.gcov.json.gz')) {
    if (exists($mode{garbage})) {
        my $empty = '{}';
        gzip(\$empty => $j) or die("gzip $j: $GzipError\n");
    } elsif (exists($mode{text})) {
        my $data;
        gunzip($j => \$data) or die("gunzip $j: $GunzipError\n");
        (my $t = $j) =~ s/\.json\.gz$//;
        open(my $o, '>', $t) or die("cannot write $t: $!\n");
        print($o to_text(JSON::PP->new()->decode($data)));
        close($o);
        unlink($j);
    }
}
exit(0);
