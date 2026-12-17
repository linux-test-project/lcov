#pragma once
// example 3: class template with a regular member function
// (padding so the start lines are the same in v1 and v2)

template <typename T, typename U = int>
class Box
{
public:
    Box(T v) : m_v(v) {}
    T get() const
    {
        U extra = 3;
        return m_v + static_cast<T>(extra);
    }
private:
    T m_v;
};
