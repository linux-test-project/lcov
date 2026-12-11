#!/bin/bash

# A stand-in for gcov, for testing geninfo's text-format reader without a gcov
#   which writes the text format.  What it does is set by the environment:
#     FAKE_GCOV_VERSION  what '--version' prints (default: gcov 8)
#     FAKE_GCOV_OUT      directory whose '*.gcov' files are copied to the
#                        current directory - which is where gcov writes its
#                        output - when it is run on a data file
#     FAKE_GCOV_STDERR   written to stderr when run on a data file
#     FAKE_GCOV_RC       exit status when run on a data file (default 0)

case "$1" in
    --version)
        echo "${FAKE_GCOV_VERSION:-gcov (GCC) 8.5.0}"
        exit 0
        ;;
    --help)
        # the options of a gcov 8, plus two lines which name only a short
        #   option:  one geninfo knows the long name of, and one it does not
        cat <<'EOF'
Usage: gcov [OPTION...] SOURCE|OBJ...

Print code coverage information.

  -a, --all-blocks                Show information for every basic block
  -b, --branch-probabilities      Include branch probabilities in output
  -c, --branch-counts             Output counts of branches taken
                                    rather than percentages
  -d, --display-progress          Display progress information
  -f, --function-summaries        Output summaries for each function
  -h, --help                      Print this help, then exit
  -o, --object-directory DIR|FILE Search for object files in DIR or called FILE
  -p, --preserve-paths            Preserve all pathname components
  -v, --version                   Print version number, then exit
  -u                              Show unconditional branch information
  -z                              An option nobody knows about
EOF
        exit 0
        ;;
esac

if [ -n "$FAKE_GCOV_OUT" ] ; then
    cp "$FAKE_GCOV_OUT"/*.gcov .
fi
if [ -n "$FAKE_GCOV_STDERR" ] ; then
    echo "$FAKE_GCOV_STDERR" >&2
fi
exit ${FAKE_GCOV_RC:-0}
