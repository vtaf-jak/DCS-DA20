// The view of the player whose computer does not move the aircraft (src/follow.h): does the meter find DCS's filter from what the two computers
// know, and does the inverse take the delay and the swing out?   Build: make test/followtest
#define main maneuvers_main
#include "maneuvers.cpp"
#undef main
#include "../src/follow.h"
#include <chrono>
#include <random>
#include <vector>

static int bad = 0;
static void check(bool ok, const char* what) { std::printf("  %s %s\n", ok ? "ok  " : "FAIL", what); if (!ok) ++bad; }

struct Line { std::vector<double> b; size_t i = 0; bool f = true; Line(double s) : b(size_t(std::max(0.0, s / 0.005 + 0.5)), 0) {} double operator()(double x) { if (b.empty()) return x; if (f) { std::fill(b.begin(), b.end(), x); f = false; } double y = b[i]; b[i] = x; i = (i + 1) % b.size(); return y; } };
struct Dcs { double k, d, v, w0, w1 = 0; Dcs(double k_, double d_, double v_, double x) : k(k_), d(d_), v(v_), w0(x / k_) {} double operator()(double u) { for (int i = 0; i < 5; ++i) { w1 += (u - d * w1 - k * w0) * 0.001; w0 += w1 * 0.001; } return v * w1 + k * w0; } };

// ---- 1. the meter: true attitude in packets (30 a second, late, jittery, some lost, from a computer with another clock), shown attitude once per picture
static bool measure(double k, double d, double v, double speed, double fps, double lost, double secs, da20::FollowMeter& m, double& worst) {
    std::mt19937 g(5); std::uniform_real_distribution<double> U(0, 1); std::normal_distribution<double> N(0, 1);
    Line net(0.013), late(0.045); Dcs sr(k, d, v, 0), sp(k, d, v, 0); Line lp(0.045);
    struct Pk { double at, t; float r, p; }; std::vector<Pk> air; double nextP = 0, nextF = 0; double tw = 100; worst = 0; int got = 0;
    double r = 0, p = 0, rr = 0, pr = 0, rc = 0, pc = 0, tc = 0;
    for (int i = 0; i < int(secs / 0.005); ++i, tw += 0.005) {
        if (tw > tc) { tc = tw + 0.6 + 2.2 * U(g); rc = 0.45 * N(g); pc = 0.10 * N(g); }                       // the other pilot flies turns, climbs ...
        rr += ((std::min(0.7, std::max(-0.7, rc)) - r) * 6.0 - rr * 4.0) * 0.005; r += rr * 0.005; pr += ((pc - p) * 9.0 - pr * 4.5) * 0.005; p += pr * 0.005;
        const double sR = sr(late(r)), sP = sp(lp(p));
        if (tw >= nextP) { nextP = tw + 0.0333; if (U(g) >= lost) air.push_back({tw + 0.013 + 0.010 * U(g) * U(g), tw + 777.0, float(r), float(p)}); }
        for (size_t j = 0; j < air.size();) if (air[j].at <= tw) { m.truth(air[j].t, tw, air[j].r, air[j].p); air.erase(air.begin() + j); } else ++j;
        if (tw >= nextF) { nextF = tw + 1.0 / fps * (0.8 + 0.4 * U(g)); for (int q = 0; q < 2; ++q) m.shown(tw + q * 0.0003, sR, sP, speed);
            for (int q = 0; q < 2; ++q) { const auto a = std::chrono::steady_clock::now(); if (m.work(tw)) ++got; worst = std::max(worst, std::chrono::duration<double>(std::chrono::steady_clock::now() - a).count()); } }
    }
    return got > 0; }
// largest difference between two filters in amplitude and phase, up to 1.6 swings a second (different numbers can mean the same filter)
static double apart(const da20::FollowModel& a, const da20::FollowModel& b) {
    double mx = 0; for (double w : {0.3, 0.6, 1.0, 1.7, 2.5, 4.0, 6.0, 10.0}) { double re[2], im[2]; const da20::FollowModel* f[2] = {&a, &b};
        for (int i = 0; i < 2; ++i) { const double nr = f[i]->k, ni = f[i]->v * w, dr = f[i]->k - w * w, di = f[i]->d * w, q = dr * dr + di * di; re[i] = (nr * dr + ni * di) / q; im[i] = (ni * dr - nr * di) / q; }
        mx = std::max(mx, std::hypot(re[0] - re[1], im[0] - im[1])); } return mx; }

// ---- 2. a stick movement through link, flight model and DCS, with and without the inverse: what the right seat sees against an aircraft without delay
static void trimLevel(Sim& m, double kcas) {
    m.start(1500, kcas, 0); Pilot pl; double it = 0;
    for (int i = 0; i < 200 * 60; ++i) { double ev = kcas - m.cas; it += ev * 0.005; m.ac.in.throttle = clampd(0.6 + 0.03 * ev + 0.01 * it, 0, 1); m.ac.in.roll = pl.bank(m, 0); m.ac.in.yaw = pl.ball(m); m.ac.in.pitch = pl.vsHold(m, 0, 0.0); m.step(); } }
static std::vector<double> view(const Sim& base, bool pitch, bool far, bool inverse, const da20::FollowModel& dcs, const da20::FollowModel& used, double& most) {
    Sim m = base; const double r0 = m.ac.in.roll, p0 = m.ac.in.pitch, y0 = m.ac.in.yaw; const double x0 = (pitch ? m.s.th : m.s.ph) / DEG;
    da20::FollowInverse inv; Line link(0.030), way(0.10); Dcs S(dcs.k, dcs.d, dcs.v, 0); std::vector<double> out; most = 0; double sent = 0; Pilot pl;
    for (int i = 0; i < 200 * 14; ++i) { const double t = i * 0.005;
        double u = pitch ? 0.10 * (t > 1 && t < 2 ? 1 : t > 4 && t < 5.5 ? -1.0 : t > 8 && t < 8.8 ? 1.3 : 0) : 0.45 * (t > 1 && t < 1.8 ? 1 : t > 3 && t < 4.6 ? -1 : t > 7 && t < 7.8 ? 1 : 0);
        static double soft = 0; if (i == 0) soft = 0; soft += (u - soft) * 0.005 / 0.07; u = soft;                   // (a hand, not a switch)
        if (far) { if (i % 2 == 0) sent = inverse ? clampd(inv.run(u, 0.010, used), -1, 1) : u; u = link(sent); }
        if (pitch) { m.ac.in.pitch = p0 + u; m.ac.in.roll = pl.bank(m, 0); } else { m.ac.in.roll = r0 + u; m.ac.in.pitch = p0; } m.ac.in.yaw = y0;
        m.step(); const double x = (pitch ? m.s.th : m.s.ph) / DEG - x0; most = std::max(most, std::fabs(m.nz - 1)); out.push_back(far ? S(way(x)) : x); }
    return out; }
static std::vector<double> rate(const std::vector<double>& v) { std::vector<double> r(v.size(), 0.0); for (size_t i = 6; i < v.size(); ++i) r[i] = (v[i] - v[i - 6]) / 0.03; return r; }
static void compare(const std::vector<double>& want_, const std::vector<double>& got_, double& lag, double& err) {     // (of the movement)
    const auto want = rate(want_), got = rate(got_);
    double best = 1e30, z = 0; for (double x : want) z += x * x;
    for (int k = 0; k <= 160; ++k) { double e = 0; for (int i = 0; i < int(want.size()); ++i) { const double q = got[i] - want[std::max(0, i - k)]; e += q * q; } if (e < best) { best = e; lag = k * 0.005; } }
    err = std::sqrt(best / z); }

int main() {
    static da20::FollowMeter m;
    std::printf("the meter: DCS's filter from the true attitude (link) and the shown one\n");
    struct { double k, d, v, speed, fps, lost; } q[] = {{6.4, 3.4, 5.0, 56, 78, 0}, {6.4, 3.4, 5.0, 56, 40, 0.10}, {3.0, 2.8, 3.2, 40, 60, 0}, {4.0, 4.0, 2.0, 35, 120, 0.02}, {16, 7, 9, 60, 78, 0}, {2.0, 2.0, 1.0, 30, 78, 0}};
    for (auto& c : q) { m = da20::FollowMeter(); double w; const bool ok = measure(c.k, c.d, c.v, c.speed, c.fps, c.lost, 60, m, w); const int g = c.speed > 50; const auto& e = m.m[g]; char t[200];
        da20::FollowModel real; real.k = c.k; real.d = c.d; real.v = c.v; const double far = apart(real, e);
        std::snprintf(t, sizeof t, "k %.1f d %.1f v %.1f: found %.2f %.2f %.2f, the same to %.1f %%, %.0f ms later than the link, error %.2f of %.1f deg, %d times; longest piece %.2f ms", c.k, c.d, c.v, e.k, e.d, e.v, 100 * far, 1000 * m.late[g], m.error[g], m.size[g], m.found[g], w * 1000);
        check(ok && far < 0.04 && m.found[!g] == 0, t); }
    { m = da20::FollowMeter(); double w; measure(6.4, 3.4, 5.0, 50.0, 78, 0, 40, m, w); check(!m.found[0] && !m.found[1], "at 180 km/h, where DCS changes its setting, nothing is measured"); }
    { m = da20::FollowMeter(); for (int i = 0; i < 4000; ++i) { const double t = i * 0.0128; m.truth(t, t + 0.02, 0.02, 0.03); m.shown(t, 0.02, 0.03, 60); m.work(t); } check(!m.found[1], "straight and level: nothing to measure"); }
    { m = da20::FollowMeter(); std::mt19937 g(1); std::normal_distribution<double> N(0, 1); double a = 0, b = 0; for (int i = 0; i < 6000; ++i) { const double t = i * 0.0128; a += -a * 0.01 + 0.03 * N(g); b += -b * 0.01 + 0.03 * N(g); m.truth(t, t + 0.02, a, 0.03); m.shown(t, b, 0.03, 60); m.work(t); } check(!m.found[1], "two attitudes that have nothing to do with each other: no result"); }

    std::printf("the inverse: what the right seat sees (against an aircraft without any delay)\n");
    Sim base; trimLevel(base, 100); const da20::FollowModel dcs;
    for (bool pitch : {false, true}) { double l0, e0, l1, e1, n0, n1, n2; const auto want = view(base, pitch, false, false, dcs, dcs, n0);
        compare(want, view(base, pitch, true, false, dcs, dcs, n1), l0, e0); compare(want, view(base, pitch, true, true, dcs, dcs, n2), l1, e1);
        char t[200]; std::snprintf(t, sizeof t, "%s: without %.0f ms late, shape wrong by %.0f %%; with %.0f ms and %.0f %%; largest load change %.2f / %.2f / %.2f g", pitch ? "pitch" : "roll", 1000 * l0, 100 * e0, 1000 * l1, 100 * e1, n0, n1, n2);
        check(l1 < 0.17 && l0 > l1 + 0.06 && e1 < 0.22 && e1 < 0.4 * e0, t); }
    { da20::FollowInverse i; double y = 0; const da20::FollowModel f; i.reset(0.2); for (int k = 0; k < 200; ++k) y = i.run(0.2, 0.0128, f); check(std::fabs(y - 0.2) < 1e-9, "a stick held still is passed on as it is");
      double mx = 0; for (int k = 0; k < 800; ++k) { y = i.run(k * 0.0128 < 1 ? 0.2 : 0.6, 0.0128, f); mx = std::max(mx, y); } char t[120]; std::snprintf(t, sizeof t, "a jump of the stick from 0.2 to 0.6: wants %.2f for a moment (the controls end at 1), %.3f in the end", mx, y); check(std::fabs(y - 0.6) < 0.002 && mx < 2.6, t);
      da20::FollowInverse j; j.reset(0); double a = 0, b = 0; for (int k = 0; k < 400; ++k) { const double u = 0.5 * std::sin(k * 0.05); a = i.run(u, 0.02, f); b = j.run(u, 0.01, f); b = j.run(u, 0.01, f); } check(std::fabs(a - b) < 0.03, "the frame rate makes no difference"); }
    std::printf(bad ? "FAILED: %d\n" : "ALL OK\n", bad);
    return bad ? 1 : 0;
}
