#! /usr/bin/env bash
# The 'collapse_callgraph_alias' setting - part 3 of 4:  section 7, how genhtml
#   marks a merged name.
#   See collapse.sh.

source ../../common.tst

if [[ 1 == $CLEAN_ONLY ]] ; then
    clean_cover
    rm -rf collapse3.d
    exit 0
fi

WORKDIR=collapse3.d
source ./collapse_common.sh

# the merged data of section 1, which this part starts from
runWarn collapse "$AMBIGUOUS" --callgraph -v -a c.info -o collapse.info
# ..and the union of section 6, with the aliases kept apart
runWarn fnm_union "$AMBIGUOUS" --callgraph $APART -a collapse.info -a c.info \
    -o fnm_union.info

# ----------------------------------------------------------------------
echo "*** 7. genhtml marks a name with the number of names it stands for"
# ----------------------------------------------------------------------
mark()
{
    # the HTML of name '$1' marked as standing for itself and the names '$2' -
    #   a ','-separated list of 'name (count)' - after its link, or inside it if
    #   '$3' says so:  a callee cell names every symbol which leads to its
    #   destination, inside the one link
    local n=$((`echo "$2" | tr ',' '\n' | wc -l` + 1))
    local name=`echo "$1" | sed -e 's/</\&lt;/g' -e 's/>/\&gt;/g'`
    local end='</a>'
    [ "x$3" == xinside ] && end=
    local -a rows
    local item
    while read -r item ; do
        rows+=("${item##*(}")
        rows[-1]="${rows[-1]%)}:${item% (*}"
    done < <(echo "$2" | tr ',' '\n' | sed -e 's/^ *//')
    echo "$name$end`markList "$1" $n "${rows[@]}"`"
}
markList()
{
    # markList name total rows...:  the HTML of the mark of 'name', which stands
    #   for 'total' names, listing 'rows' - each 'count:name', or '...' -  as one
    #   row of the tooltip each, the rows in alternating colors
    local name=`echo "$1" | sed -e 's/</\&lt;/g' -e 's/>/\&gt;/g'`
    local n=$2
    shift 2
    local html="<sup class=\"mergedNames\">$n<span class=\"mergedNamesList\"><span class=\"mergedNamesHead\">$name stands for $n names - merged into it:</span>"
    local alt=
    local row count
    for row in "$@" ; do
        if [ "x$row" == 'x...' ] ; then
            count=
        else
            count="${row%%:*}:"
            row="${row#*:}"
        fi
        row=`echo "$row" | sed -e 's/</\&lt;/g' -e 's/>/\&gt;/g'`
        html="$html<span class=\"mergedNamesRow$alt\"><span class=\"mergedNamesCount\">$count</span><span class=\"mergedNamesName\">$row</span></span>"
        [ -z "$alt" ] && alt=Alt || alt=
    done
    echo "$html</span></sup>"
}
checkMark()
{
    # checkMark label page name names [inside]:  the page marks the name
    local m=`mark "$3" "$4" $5`
    if ! grep -q -F -e "$m" $2 ; then
        fail $1 "expected '$m' in $2"
    fi
}
F=`mark 'f<int>' 'f<char> (1)'`
runGenhtml marks --callgraph --ignore-errors inconsistent -o html_marks \
    collapse.info
# ..in the function table, as the function and as the caller of 'g' and the
#   callee of 'k<int>' on the call site pages - one call site and its caller
#   in another file included - and the function itself, on its callers page
checkMark marks html_marks/proj/c.h.func.html 'f<int>' 'f<char> (1)'
checkMark marks html_marks/proj/c.h.func.html 'h<int>' 'h<long> (0)'
checkMark marks html_marks/proj/c.h.callees.html 'f<int>' 'f<char> (1)' inside
checkMark marks html_marks/proj/u.c.callees.html 'q<int>' 'q<char> (1)' inside
checkMark marks html_marks/proj/c.h.callers.html 'p<a>' 'p<b> (2)'
if [ 2 != `grep -c -F -e "$F" html_marks/proj/c.h.callers.html` ] ; then
    fail marks "expected 'f<int>' marked as callee and as caller"
fi
# ..and nothing where nothing was merged
if grep -q -E '(k|m|n|r|z)&lt;[a-z]*&gt;(</a>)?<sup' html_marks/proj/*.html ; then
    fail marks "a name which nothing was merged into was marked"
fi

# ..on the row of each alias, where the function has several, and in the
#   caption of its callers
runGenhtml marks_union --callgraph $APART --ignore-errors inconsistent \
    -o html_marks_union fnm_union.info
checkMark marks_union html_marks_union/proj/c.h.func.html \
    'f<int>' 'f<char> (1)'
if ! grep -q -F -e "Callers of alias f&lt;int&gt;<sup class=\"mergedNames\"" \
        html_marks_union/proj/c.h.callers.html ; then
    fail marks_union "the caption of 'f<int>' was not marked"
fi

# ..with as many names as there are, and the tooltip lists the first few:  ten,
#   the name itself included, unless 'genhtml_alias_list_length' says otherwise
awk '{ print } $0 == "FNA:1,1,f<char>" {
         for (i = 1; i <= 10; ++i) printf("FNM:1#0,0,f<b%02d>\n", i) }' \
    c.info > many.info
B='0:f<b01> 0:f<b02>'
NINE="$B 0:f<b03> 0:f<b04> 0:f<b05> 0:f<b06> 0:f<b07> 0:f<b08> 0:f<b09>"
ALL="$NINE 0:f<b10> 1:f<char>"
checkAliasList()
{
    # checkAliasList label expected-sup [genhtml-opts]:  the mark of 'f<int>'
    local label=$1
    local sup=$2
    shift 2
    runGenhtml $label --callgraph --ignore-errors inconsistent "$@" \
        -o html_$label many.info || return
    if ! grep -q -F -e "f&lt;int&gt;</a>$sup" html_$label/proj/c.h.func.html
    then
        fail $label "expected '$sup' as the mark of 'f<int>'"
    fi
}
DEFAULT=`markList 'f<int>' 12 $NINE ...`
checkAliasList marks_many "$DEFAULT"
checkAliasList marks_three "`markList 'f<int>' 12 $B ...`" \
    --rc genhtml_alias_list_length=3
checkAliasList marks_all "`markList 'f<int>' 12 $ALL`" \
    --rc genhtml_alias_list_length=0
checkAliasList marks_leader '<sup class="mergedNames">12</sup>' \
    --rc genhtml_alias_list_length=1
# ..and a negative length is a usage error - which, ignored, is the default
$COVER $GENHTML_TOOL $LCOV_OPTS --callgraph --ignore-errors inconsistent \
    --rc genhtml_alias_list_length=-1 -o html_marks_neg many.info \
    > marks_neg.log 2>&1
if [ 0 == $? ] ; then
    fail marks_neg "expected genhtml to fail"
elif ! grep -q -F "Unsupported value 'genhtml_alias_list_length = -1'" \
        marks_neg.log ; then
    fail marks_neg "expected a usage error but got:" `grep ERROR marks_neg.log`
fi
runGenhtmlWarn marks_neg_ign \
    "Unsupported value 'genhtml_alias_list_length = -1'" \
    --callgraph --ignore-errors inconsistent,usage \
    --rc genhtml_alias_list_length=-1 -o html_marks_neg_ign many.info
if ! grep -q -F -e "f&lt;int&gt;</a>$DEFAULT" \
        html_marks_neg_ign/proj/c.h.func.html ; then
    fail marks_neg_ign "an ignored bad length was not the default"
fi

# ..and, in a differential report, the names merged in the version whose count
#   is shown:  here the baseline knows 'h<int>' as 'h<short>', and keeps
#   'h<long>' with 'h<short>' merged into it - while the current data merged
#   'h<long>' into 'h<int>', so the two are one function, shown as the current
#   data shows it;  and the baseline ran 'q<char>' more often
sed -e 's/h<int>/h<short>/' -e 's/^FNA:8,1,q<char>$/FNA:8,5,q<char>/' \
    c.info > base2.info
$COVER $GENHTML_TOOL $LCOV_OPTS --callgraph \
    --ignore-errors inconsistent --baseline-file base2.info \
    -o html_marks_base c.info 2>&1 | tee html_marks_base.log
if [ 0 != ${PIPESTATUS[0]} ] ; then
    fail html_marks_base "genhtml failed:" `grep -E 'ERROR' html_marks_base.log`
fi
checkMark marks_base html_marks_base/proj/c.h.func.html 'h<int>' 'h<long> (0)'
if [ "`fnTla html_marks_base/proj/c.h.func.html 'h&lt;int&gt;'`" != tlaUBC ] ||
    grep -q -F '>h&lt;long&gt;</a>' html_marks_base/proj/c.h.func.html ; then
    fail marks_base "the baseline's 'h<long>' was not compared with 'h<int>'"
fi
checkMark marks_base html_marks_base/proj/c.h.func.html 'f<int>' 'f<char> (1)'
checkMark marks_base html_marks_base/proj/c.h.func.html 'q<int>' 'q<char> (1)'

# ----------------------------------------------------------------------
if [ 0 == $STATUS ] ; then
    echo "Tests passed"
else
    echo "Tests failed"
fi

if [ "x$COVER" != "x" ] && [ $LOCAL_COVERAGE == 1 ] ; then
    generate_coverage 'collapse3' $LOCAL_COVERAGE 0
fi

exit $STATUS
