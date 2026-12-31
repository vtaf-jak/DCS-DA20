// DA20-C1 EFM - small math helpers
// Body axes follow DCS: X forward, Y up, Z right (right-handed).
// +omega.x = roll right, +omega.y = yaw LEFT (nose left), +omega.z = pitch up.
#pragma once
#include <cmath>
#include <algorithm>

namespace da20 {

constexpr double PI      = 3.14159265358979323846;
constexpr double DEG     = PI / 180.0;
constexpr double G0      = 9.80665;
constexpr double KT      = 0.514444;      // m/s per knot
constexpr double FT      = 0.3048;        // m per foot
constexpr double INHG    = 3386.389;      // Pa per inHg
constexpr double PSI     = 6894.757;      // Pa per psi
constexpr double USG     = 3.785411784;   // litres per US gallon
constexpr double AVGAS_KG_PER_L = 0.719;
constexpr double HP      = 745.6999;      // W per hp
constexpr double R_AIR   = 287.053;

struct Vec3 {
    double x = 0, y = 0, z = 0;
    Vec3() = default;
    Vec3(double X, double Y, double Z) : x(X), y(Y), z(Z) {}
    Vec3 operator+(const Vec3& o) const { return {x + o.x, y + o.y, z + o.z}; }
    Vec3 operator-(const Vec3& o) const { return {x - o.x, y - o.y, z - o.z}; }
    Vec3 operator*(double s) const { return {x * s, y * s, z * s}; }
    Vec3 operator/(double s) const { return {x / s, y / s, z / s}; }
    Vec3 operator-() const { return {-x, -y, -z}; }
    Vec3& operator+=(const Vec3& o) { x += o.x; y += o.y; z += o.z; return *this; }
    Vec3& operator-=(const Vec3& o) { x -= o.x; y -= o.y; z -= o.z; return *this; }
    Vec3& operator*=(double s) { x *= s; y *= s; z *= s; return *this; }
};
inline double dot(const Vec3& a, const Vec3& b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline Vec3 cross(const Vec3& a, const Vec3& b) {
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}
inline double len(const Vec3& a) { return std::sqrt(dot(a, a)); }
inline Vec3 normalize(const Vec3& a) { double l = len(a); return l > 1e-12 ? a / l : Vec3(0, 0, 0); }

template <class T> inline T clamp(T v, T lo, T hi) { return v < lo ? lo : (v > hi ? hi : v); }
inline double lerp(double a, double b, double t) { return a + (b - a) * t; }
inline double sq(double v) { return v * v; }
inline double sgn(double v) { return v > 0 ? 1.0 : (v < 0 ? -1.0 : 0.0); }
inline double smoothstep(double e0, double e1, double x) {
    double t = clamp((x - e0) / (e1 - e0), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}
// first-order lag toward target with time constant tau (s)
inline double lag(double cur, double target, double tau, double dt) {
    if (tau <= 1e-6) return target;
    return cur + (target - cur) * (1.0 - std::exp(-dt / tau));
}
// move toward target at a maximum rate (units/s)
inline double slew(double cur, double target, double rate, double dt) {
    double d = target - cur, m = rate * dt;
    if (d > m) return cur + m;
    if (d < -m) return cur - m;
    return target;
}
// piecewise linear table lookup (x ascending), clamped at the ends
inline double interp(const double* xs, const double* ys, int n, double x) {
    if (x <= xs[0]) return ys[0];
    if (x >= xs[n - 1]) return ys[n - 1];
    for (int i = 1; i < n; ++i) {
        if (x <= xs[i]) {
            double t = (x - xs[i - 1]) / (xs[i] - xs[i - 1]);
            return ys[i - 1] + (ys[i] - ys[i - 1]) * t;
        }
    }
    return ys[n - 1];
}
inline double wrapPi(double a) {
    while (a > PI) a -= 2 * PI;
    while (a < -PI) a += 2 * PI;
    return a;
}
inline double CtoF(double c) { return c * 9.0 / 5.0 + 32.0; }
inline double FtoC(double f) { return (f - 32.0) * 5.0 / 9.0; }

} // namespace da20
