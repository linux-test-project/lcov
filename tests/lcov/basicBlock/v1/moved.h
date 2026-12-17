#pragma once
// example 4: a template function which moves down a line in v2
template <typename T> T moved(T x);

inline int run_moved(int x)
{
    return moved<int>(x);
}

// (padding:  v2 has one more line here)

template <typename T>
T moved(T x)
{
    return x + 1;
}
