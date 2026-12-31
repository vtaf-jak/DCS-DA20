// Prop strike and ELT g-switch checks
#include "../src/fm_core.h"
#include <cstdio>
using namespace da20;
#define CHECK(c) do { if (!(c)) { std::printf("FAIL line %d: %s\n", __LINE__, #c); return 1; } } while (0)

static void air(Aircraft& a, double h, double pitchDeg, double v) {
    a.env.rho = 1.225; a.env.p = 101325; a.env.T = 288.15; a.env.a = 340.3; a.env.h_msl = h; a.env.h_agl = h;
    a.env.pitch = pitchDeg * DEG; a.env.roll = 0; a.env.v_air = Vec3(v, 0, 0); a.env.omega = Vec3(); a.env.accel = Vec3();
}
static void ready(Aircraft& a) {
    a.sw.bat = a.sw.gen = a.sw.avionics = true; a.sw.ignition = IGN_BOTH; a.sw.mixture = 1.0; a.sw.fuelPump = true;
    a.unlimitedFuel = true; a.engine.hotStart(288.15, 2300); a.in.throttle = 1.0;
}
static void run(Aircraft& a, double s) { for (int i = 0; i < int(s / 0.005); ++i) a.step(0.005); }

int main() {
    Aircraft a; ready(a); air(a, 0.93, 0, 20);
    run(a, 6);
    std::printf("clearance level %.2f m", a.propClearance());
    for (double p : {-5.0, -10.0, -15.0, -20.0, -25.0}) { a.env.pitch = p * DEG; std::printf(", %.0f deg %.2f", p, a.propClearance()); }
    std::printf("\n");
    // hard braking and porpoising must not count as a strike
    for (double p = 0; p > -12; p -= 0.5) for (double h : {0.93, 0.85}) { air(a, h, p, 15); a.step(0.005); }
    CHECK(a.prop.strike == 0.0 && a.tachError == 0.0);
    air(a, 0.93, 0, 25); run(a, 3);
    const double T0 = a.prop.evaluate(Vec3(25, 0, 0), a.engine.s.omega, 1.225, 340, 0.005).thrust, r0 = a.engine.s.rpm;
    // nose-over
    air(a, 0.80, -27, 8); run(a, 0.2);
    CHECK(a.prop.strike > 0.8);
    run(a, 2.0);
    std::printf("nose-over: severity %.2f, engine now %.0f rpm (was %.0f)\n", a.prop.strike, a.engine.s.rpm, r0);
    CHECK(a.engine.s.rpm < 100);
    // blades clear of the ground again and the engine restarted: weak, shaking
    air(a, 300, 2, 35); a.engine.hotStart(288.15, 2000); run(a, 8);
    const double T1 = a.prop.evaluate(Vec3(25, 0, 0), a.engine.s.omega, 1.225, 340, 0.005).thrust;
    double lo = 1e9, hi = -1e9;
    for (int i = 0; i < 2000; ++i) { a.step(0.005); lo = std::min(lo, a.tachError); hi = std::max(hi, a.tachError); }
    std::printf("bent propeller: thrust %.0f N (was %.0f N), engine %.0f rpm, tach needle error %.0f..%+.0f rpm\n", T1, T0, a.engine.s.rpm, lo, hi);
    CHECK(T1 < 0.55 * T0 && T1 > 0.0 && lo < -100 && hi > 100);
    a.repair(); run(a, 3);
    CHECK(a.prop.strike == 0.0 && std::abs(a.tachError) < 1.0);
    // touching something while taxiing slowly, as DCS reports it
    Aircraft b; ready(b); b.in.throttle = 0.1; b.engine.hotStart(288.15, 900); air(b, 0.93, 0, 4); run(b, 5);
    b.onDamage(66, 0.6);
    std::printf("taxi speed contact at %.0f rpm: severity %.2f\n", b.engine.s.rpm, b.prop.strike);
    CHECK(b.prop.strike > 0.3 && b.prop.strike < 0.8);
    Aircraft c; ready(c); air(c, 0.93, 0, 20); run(c, 5); c.onDamage(0, 0.5); CHECK(c.prop.strike == 0.0);   // bullet in the nose
    c.env.accel = Vec3(-40, 0, 0); c.onDamage(0, 0.5); CHECK(c.prop.strike > 0.0);                          // nose into a wall
    // ELT: braking and a firm landing no, crash yes
    Aircraft d; ready(d); air(d, 0.93, 0, 25); run(d, 5);
    d.env.accel = Vec3(-6, 0, 0); run(d, 3); CHECK(d.impactCount == 0);
    d.env.accel = Vec3(-4, 25, 0); run(d, 0.15); CHECK(d.impactCount == 0);
    d.env.accel = Vec3(-60, 10, 0); run(d, 0.1); CHECK(d.impactCount == 1);
    d.env.accel = Vec3(); run(d, 3); CHECK(d.impactCount == 1);
    std::printf("prop strike / g-switch: ALL OK\n");
    return 0;
}
