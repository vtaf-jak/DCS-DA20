// Structure: what breaks the wings and the flaps, and what must not
#define main maneuvers_main
#include "maneuvers.cpp"
#undef main
#define CHECK(c) do { if (!(c)) { std::printf("FAIL line %d: %s\n", __LINE__, #c); return 1; } } while (0)
// pull (or push) to a load factor and hold it for a while
static double pull(Sim& m, double g, double sec, double stickMax = 1.0) {
    double top = 0;
    for (int i = 0; i < int(sec / 0.005); ++i) {
        m.ac.in.pitch = clampd(m.ac.in.pitch + (g - m.nz) * 0.0012, -stickMax, stickMax); m.ac.in.roll = clampd(-0.03 * m.s.ph / DEG, -1, 1); m.ac.in.yaw = 0; m.step();
        if (std::fabs(m.nz) > std::fabs(top)) top = m.nz;
        if (m.ac.wingGone[0] || m.ac.wingGone[1]) break;
    }
    return top;
}
static bool broken(const Sim& m) { return m.ac.wingGone[0] || m.ac.wingGone[1]; }
int main() {
    { Sim m; m.mass = 800; m.start(4000, 100, 0); Pilot p; for (int i = 0; i < 4000; ++i) { m.ac.in.throttle = 0.7; m.ac.in.roll = p.bank(m, 0); m.ac.in.yaw = p.ball(m); m.ac.in.pitch = p.vsHold(m, 0, 0.0); m.step(); }
      std::printf("level flight at 800 kg: %.2f g, wing load %.3f / %.3f\n", m.nz, m.ac.wingLoad[0], m.ac.wingLoad[1]); CHECK(std::fabs(m.ac.wingLoad[0] - m.nz) < 0.08 && std::fabs(m.ac.wingLoad[1] - m.nz) < 0.08); }
    for (double v : {80.0, 106.0, 125.0, 150.0, 164.0}) {       // full back stick
        Sim m; m.start(5000, v, 0); m.ac.simTime = 10; for (int i = 0; i < 40; ++i) { m.ac.in.pitch = 0; m.step(); }
        const double k0 = m.cas; double top = 0; for (int i = 0; i < 500 && !broken(m); ++i) { m.ac.in.pitch = std::min(1.0, i * 0.02); m.step(); top = std::max(top, m.nz); }
        std::printf("full back stick at %3.0f kt: %.1f g, %s, strain %.2f\n", k0, top, broken(m) ? "WING BROKEN" : "holds", m.ac.strain);
        if (v < 110) CHECK(!broken(m));
    }
    for (double g : {3.8, 4.4, 5.5, 7.0, -2.0, -4.0}) {
        Sim m; m.mass = 750; m.start(6000, 155, 0); m.ac.simTime = 10; for (int i = 0; i < 40; ++i) m.step();
        const double top = pull(m, g, 1.5); std::printf("%.1f g wanted at 150 kt: %.1f reached, %s, strain %.2f\n", g, top, broken(m) ? "WING BROKEN" : "holds", m.ac.strain);
        if (g == 3.8 || g == 4.4 || g == -2.0) CHECK(!broken(m));
    }
    double tFl = -1; { Sim m; m.start(9000, 150, 0, -35); Pilot p; for (int i = 0; i < 12000 && !broken(m); ++i) { m.ac.in.throttle = 1; m.ac.in.pitch = p.attHold(m, -45, 0); m.ac.in.roll = p.bank(m, 0); m.step(); if (m.cas > 164 && tFl < 0) tFl = m.s.t; }
      std::printf("dive: broke at %.0f kt, %.1f s after VNE, flutter %.2f\n", m.cas, m.s.t - tFl, m.ac.flutter); CHECK(broken(m) && m.cas > 176); }
    { Sim m; m.start(9000, 150, 0, -10); Pilot p; for (int i = 0; i < 4000; ++i) { m.ac.in.throttle = 0.5; m.ac.in.roll = p.bank(m, 0); m.ac.in.pitch = p.spdHold(m, 164, 0); m.step(); }
      std::printf("20 s at VNE: %.0f kt, %s\n", m.cas, broken(m) ? "BROKEN" : "holds"); CHECK(!broken(m)); }
    struct { double kt, f; bool jam; } fl[] = {{100, 1 / 3.0, false}, {104, 1 / 3.0, false}, {120, 1 / 3.0, true}, {78, 1, false}, {100, 1, true}, {130, 1, true}};
    for (auto& c : fl) { Aircraft a; a.simTime = 10; a.flapPos = c.f; a.air.cas = c.kt * KT; for (int i = 0; i < 1600; ++i) a.structure(0.005);
        std::printf("flaps %.2f at %.0f kt for 8 s: jam %d, torn %d %d\n", c.f, c.kt, a.flapJam, a.flapGone[0], a.flapGone[1]); CHECK(a.flapJam == c.jam); }
    { Sim m; m.start(4000, 90, 0); for (int i = 0; i < 800; ++i) m.step(); m.ac.breakWing(0); double pk = 0; for (int i = 0; i < 400; ++i) { m.step(); pk = std::min(pk, m.rateDeg(0)); }
      std::printf("left wing gone for 2 s at 90 kt: fastest roll %.0f deg/s\n", pk); CHECK(pk < -40); m.ac.repair(); CHECK(!broken(m) && m.ac.strips[7].integrity == 1.0); }
    std::printf("structure: ALL OK\n"); return 0;
}
