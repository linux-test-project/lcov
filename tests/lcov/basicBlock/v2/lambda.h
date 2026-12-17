#pragma once
// example 2: template function containing a lambda
// (padding so the start lines are the same in v1 and v2)

template <typename T>
T lamfunc(T x)
{
    auto f = [](T v) {
        T a = v;
        a += 1;
        return a * 2;
    };
    return f(x);
}
