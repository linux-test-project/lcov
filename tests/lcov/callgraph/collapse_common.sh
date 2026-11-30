# Sourced by each part of the collapse test (collapse.sh, collapse2.sh,
#   collapse3.sh, collapse4.sh), with WORKDIR set to that part's own working
#   directory:  the callgraph helpers (setup_common.sh), the helpers more than
#   one part uses, and the hand-written fixtures every part reads.  See
#   collapse.sh for what the test is about.

source ./setup_common.sh

checkFunctionRecords()
{
    # checkFunctionRecords label file <<expected
    #   the function and call records of a '.info', against stdin
    local label=$1
    local file=$2
    if [ ! -f $file ] ; then
        fail $label "$file was not written"
        cat > /dev/null
        return
    fi
    cat > $label.expect
    grep -E '^(SF|FNA|FNM|FNC)' $file > $label.actual
    if ! diff -u $label.expect $label.actual ; then
        fail $label "unexpected function records in $file"
    fi
}

shown()
{
    # the pages '$@' without the tooltips of the merged-name marks:  the names
    #   they list are in the page, and are not where a name is shown
    perl -pe 's{<span class="mergedNamesList">.*?</sup>}{</sup>}g' "$@"
}

checkLog()
{
    # checkLog label log message...
    #   each message has to be in the log
    local label=$1
    local log=$2
    shift 2
    local message
    for message in "$@" ; do
        if ! grep -q -F -e "$message" $log ; then
            fail $label "expected '$message' in $log"
        fi
    done
}

# Every name in 'c.h' is a template with two instantiations, each pair made to
#   be merged or not for one reason:
#     f  calls 'g' from one place, and is called by 'k' from one place:  merged
#     k  is called from two places in 'main':  not merged - and the calls it
#        made to the two 'f's fold into one, once those are one
#     h  calls nothing and nothing calls it:  merged
#     m  one has external linkage ('e') and the other not:  not merged
#     n  one has callers outside the callgraph ('x') and the other not:  not
#        merged
#     p  both have 'x':  merged, with the sum
#     q  calls 's', which is ambiguous (two files define a file-local 's'):  a
#        call nobody can resolve is still the same call, so merged;  'w' calls
#        'q' from another file, and its two calls fold
#     r  calls 'v' and calls 'g' from the same place:  not merged
#     z  one name is also defined elsewhere:  left alone
cat >proj/c.h <<'EOF'
int g(int x) { return x; }
template <class T> int f(T x) { return g(x); }
template <class T> int k(T x) { return f(x); }
int main() { return k(1) + k('a'); }
template <class T> int h(T x) { return x; }
template <class T> int m(T x) { return x; }
template <class T> int n(T x) { return x; }
template <class T> int p(T x) { return x; }
template <class T> int q(T x) { return s(x); }
template <class T> int r(T x) { return sizeof(T) == 1 ? v(x) : g(x); }
template <class T> int z(T x) { return x; }
int v(int x) { return x; }
EOF
cat >proj/u.c <<'EOF'
#include "c.h"
template <class T> int w(T x) { return q(x); }
int use() { return w(1) + w('a'); }
EOF
printf 'static int s(int x) { return x; }\nint z_a() { return 0; }\n' \
    > proj/a1.c
cp proj/a1.c proj/a2.c

cat >c.info <<'EOF'
TN:
SF:proj/c.h
FNL:0,1,1
FNA:0,3,g
FNL:1,2,2
FNA:1,1,f<char>
FNA:1,1,f<int>
FNC:1,2,40,0,2,g
FNL:2,3,3
FNA:2,1,k<char>
FNA:2,1,k<int>
FNC:2#0,3,40,0,1,f<char>
FNC:2#1,3,40,1,1,f<int>
FNL:3,4,4
FNA:3,1,main
FNC:3,4,21,0,1,k<int>
FNC:3,4,28,0,1,k<char>
FNL:4,5,5
FNA:4,0,h<int>
FNA:4,0,h<long>
FNL:5,6,6
FNA:5e,1,m<char>
FNA:5,1,m<int>
FNL:6,7,7
FNA:6x2,2,n<char>
FNA:6,0,n<int>
FNL:7,8,8
FNA:7x1,1,p<a>
FNA:7x2,2,p<b>
FNL:8,9,9
FNA:8,1,q<char>
FNA:8,1,q<int>
FNC:8,9,40,0,2,s
FNL:9,10,10
FNA:9,1,r<char>
FNA:9,1,r<int>
FNC:9#0,10,40,0,1,v
FNC:9#1,10,40,1,1,g
FNL:10,11,11
FNA:10,1,z<a>
FNA:10,1,z<b>
FNL:11,12,12
FNA:11,1,v
FNF:12
FNH:11
FNCF:8
FNCH:8
DA:1,1
DA:2,1
DA:3,1
DA:4,1
DA:5,0
DA:6,1
DA:7,1
DA:8,1
DA:9,1
DA:10,1
DA:11,1
DA:12,1
LF:12
LH:11
end_of_record
TN:
SF:proj/u.c
FNL:0,2,2
FNA:0,1,w<char>
FNA:0,1,w<int>
FNC:0#0,2,40,0,1,q<char>
FNC:0#1,2,40,1,1,q<int>
FNL:1,3,3
FNA:1,1,use
FNC:1,3,20,0,1,w<int>
FNC:1,3,27,0,1,w<char>
FNF:2
FNH:2
FNCF:4
FNCH:4
DA:2,1
DA:3,1
LF:2
LH:2
end_of_record
EOF
for f in a1 a2 ; do
    cat >>c.info <<EOF
TN:
SF:proj/$f.c
FNL:0,1,1
FNA:0,1,s
FNL:1,2,2
FNA:1,1,z<a>
FNF:2
FNH:2
FNCF:0
FNCH:0
DA:1,1
DA:2,1
LF:2
LH:2
end_of_record
EOF
done

# the call to 's' cannot be resolved, whether or not the aliases are merged
AMBIGUOUS="call to 's' cannot be resolved"
# ..and the aliases are kept apart where this says so
APART='--rc collapse_callgraph_alias=0'

# the category of the row of function '$2' of the page '$1' (sections 6, 7)
fnTla()
{
    # the category of the row of function '$2' of the page '$1'
    grep -A1 -F ">$2</a>" $1 | grep -o 'tla[A-Z]*' | head -1
}
