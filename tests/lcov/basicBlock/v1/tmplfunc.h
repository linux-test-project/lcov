#pragma once
// example 1: template function
// (padding so the start line is the same in v1 and v2)

template <typename T>
T tmplfunc(T x)
{
    T r = x + 1;
    return r;
}
