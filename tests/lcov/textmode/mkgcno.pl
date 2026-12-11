#!/usr/bin/env perl

# Write a synthetic .gcno file, in the format geninfo's own .gcno reader
#   ('read_gcno') understands - so that the reader can be tested without a
#   compiler which writes that format.
#
#   mkgcno.pl [options] out.gcno spec
#
# 'spec' is a file of records, one per line:
#     fn NAME FILE LINE [artificial]   function record
#     lines FILE LINE...               lines record for the last function
#     pad N                            unknown record of N words, followed by
#                                      a function record whose declared length
#                                      is N words longer than its content
#     overrun                          function record whose declared length
#                                      is shorter than its content
# options:
#     --version V     4 character version string (default 'B12*': gcc 11.2)
#     --big-endian    write the file in big endian byte order
#     --bad-magic     write something other than the .gcno magic
#     --keep N        keep only the first N bytes of the file
#     --garbage N     append N bytes which claim to start an overlong record

use strict;
use warnings;
use Getopt::Long;

my $version = 'B12*';
my ($big, $badMagic, $keep, $garbage);
GetOptions('version=s'  => \$version,
           'big-endian' => \$big,
           'bad-magic'  => \$badMagic,
           'keep=i'     => \$keep,
           'garbage=i'  => \$garbage) or
    die("bad options\n");
die("usage: $0 [options] out.gcno spec\n") unless 2 == scalar(@ARGV);
my ($out, $spec) = @ARGV;

my $fmt = $big ? 'N' : 'V';

sub word
{
    return pack($fmt, $_[0]);
}

sub str
{
    my $s = shift;
    # at least one terminating NUL, padded to a whole number of words
    my $n = int((length($s) + 4) / 4);
    return word($n) . $s . ("\0" x ($n * 4 - length($s)));
}

sub record
{
    my ($tag, $body, $delta) = @_;
    $delta = 0 unless defined($delta);
    return word($tag) . word(length($body) / 4 + $delta) . $body;
}

my $major =
    ord(substr($version, 0, 1)) >= ord('A') ?
    (ord(substr($version, 0, 1)) - ord('A')) * 10 + substr($version, 1, 1) :
    substr($version, 0, 1);

sub function_body
{
    my ($name, $file, $line, $artificial) = @_;
    my $body = word(1) . word(2) . word(3) . str($name);
    $body .= word($artificial ? 1 : 0) if $major >= 8;
    $body .= str($file) . word($line);
    $body .= word(1) . word($line + 2) if $major >= 8;
    return $body;
}

my $data = word($badMagic ? 0x12345678 : 0x67636e6f);
$data .= word(unpack('N', $version));
$data .= word(0xabcd);                  # stamp
$data .= word(0) if $major >= 8;        # 'support unexecuted blocks' flag

open(SPEC, '<', $spec) or die("cannot read $spec: $!\n");
while (<SPEC>) {
    chomp;
    next if /^\s*(#|$)/;
    my @f    = split(' ', $_);
    my $kind = shift(@f);
    if ('fn' eq $kind) {
        my ($name, $file, $line, $art) = @f;
        $data .= record(0x01000000,
                        function_body($name, $file, $line,
                                      defined($art) && $art eq 'artificial'));
    } elsif ('lines' eq $kind) {
        my $file = shift(@f);
        my $body = word(0) . word(0) . str($file);
        $body .= word($_) foreach @f;
        $body .= word(0) . word(0);         # end of record:  an empty file name
        $data .= record(0x01450000, $body);
    } elsif ('pad' eq $kind) {
        $data .= record(0x01a10000, word(0) x $f[0]);
        $data .= record(0x01000000,
                       function_body('padded', 'pad.c', 1) . (word(0) x $f[0]));
    } elsif ('overrun' eq $kind) {
        $data .= record(0x01000000, function_body('overrun', 'over.c', 1), -2);
    } else {
        die("unknown record kind '$kind'\n");
    }
}
close(SPEC);

# a record header which claims more than the file holds
$data .= word(0x01a10000) . word(1000) . ("\0" x ($garbage - 8))
    if $garbage;
$data = substr($data, 0, $keep) if defined($keep);

open(OUT, '>', $out) or die("cannot write $out: $!\n");
binmode(OUT);
print(OUT $data);
close(OUT) or die("cannot close $out: $!\n");
