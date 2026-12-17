#pragma once
// example 1: template function
// (padding so the start line is the same in v1 and v2)

template <typename T, typename U = long>
T tmplfunc(T x)
{
    T r = x + 1;
    U extra = 2;
    r += static_cast<T>(extra);
    return r;
}
