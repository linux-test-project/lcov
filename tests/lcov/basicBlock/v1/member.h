#pragma once
// example 3: class template with a regular member function
// (padding so the start lines are the same in v1 and v2)

template <typename T>
class Box
{
public:
    Box(T v) : m_v(v) {}
    T get() const
    {
        return m_v;
    }
private:
    T m_v;
};
