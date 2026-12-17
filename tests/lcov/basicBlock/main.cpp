#include <cstdio>
#include "tmplfunc.h"
#include "lambda.h"
#include "member.h"
#include "moved.h"

int main(int argc, char** argv)
{
    int a = tmplfunc<int>(argc);
    int b = lamfunc<int>(argc);
    Box<int> box(argc);
    int c = box.get();
    int d = run_moved(argc);
    std::printf("%d %d %d %d\n", a, b, c, d);
    return 0;
}
