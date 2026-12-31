// Offline calibration / verification harness for the DA20-C1 EFM core.
// Compares the model against DA20-C1 AFM numbers.  Build: see Makefile (target "test").
#include "../src/fm_core.h"
#include <cstdio>
#include <cstring>
#include <vector>
#include <string>

using namespace da20;

// ISA atmosphere
static void isa(double h_m, double dT, double& rho, double& p, double& T, double& a) {
    T = 288.15 - 0.0065 * h_m + dT;
    p = 101325.0 * std::pow(1.0 - 0.0065 * h_m / 288.15, 5.2559);
    rho = p / (R_AIR * T);
    a = std::sqrt(1.4 * R_AIR * T);
}

struct Cond {
    double alt_ft = 2000, dT = 0, tas = 50, alpha = 3 * DEG, gamma = 0, stick = 0, throttle = 1, mass = 750;
    double cgx = 0.0; double flaps = 0; double ail = 0, rud = 0, p_rate = 0;
};

static Aircraft* g_ac = nullptr;

static void setupAircraft(Aircraft& ac, const Cond& c) {
    double rho, p, T, a;
    isa(c.alt_ft * FT, c.dT, rho, p, T, a);
    ac.env.rho = rho; ac.env.p = p; ac.env.T = T; ac.env.a = a;
    ac.env.h_msl = c.alt_ft * FT; ac.env.h_agl = 500.0;
    ac.env.v_air = Vec3(c.tas * std::cos(c.alpha), -c.tas * std::sin(c.alpha), 0);
    ac.env.omega = Vec3(c.p_rate, 0, 0);
    ac.env.pitch = c.alpha + c.gamma; ac.env.roll = 0;
    ac.cg = Vec3(c.cgx, 0, 0);
    ac.mass = c.mass;
    ac.in.pitch = c.stick; ac.in.throttle = c.throttle; ac.in.roll = c.ail; ac.in.yaw = c.rud;
    ac.sw.flapSwitch = c.flaps >= 0.99 ? 2 : (c.flaps > 0.01 ? 1 : 0);
    ac.flapPos = c.flaps;
}

// run sub-systems to steady state at fixed flight condition
static void settle(Aircraft& ac, const Cond& c, double seconds = 3.0) {
    setupAircraft(ac, c);
    int n = int(seconds / 0.005);
    for (int i = 0; i < n; ++i) { ac.step(0.005); ac.flapPos = c.flaps; }
}

// residuals of steady straight flight: body force balance + pitching moment
static void residual(Aircraft& ac, const Cond& c, double r[3]) {
    settle(ac, c, 1.5);
    const double th = c.alpha + c.gamma;
    Vec3 gB(-G0 * std::sin(th), -G0 * std::cos(th), 0);
    Vec3 F = ac.out.force + gB * c.mass;
    // project force on wind axes for better conditioning
    double ca = std::cos(c.alpha), sa = std::sin(c.alpha);
    double Fwind_x = F.x * ca - F.y * sa;     // along velocity
    double Fwind_n = F.x * sa + F.y * ca;     // normal
    r[0] = Fwind_x / (c.mass * G0);
    r[1] = Fwind_n / (c.mass * G0);
    r[2] = ac.out.moment.z / 1000.0;
}

// solve for alpha, stick and (gamma or throttle)
static bool trim(Aircraft& ac, Cond& c, bool solveGamma) {
    for (int it = 0; it < 40; ++it) {
        double r0[3];
        residual(ac, c, r0);
        double err = std::fabs(r0[0]) + std::fabs(r0[1]) + std::fabs(r0[2]);
        if (err < 2e-4) return true;
        double* vars[3] = {&c.alpha, &c.stick, solveGamma ? &c.gamma : &c.throttle};
        double hs[3] = {0.002, 0.004, solveGamma ? 0.002 : 0.004};
        double J[3][3];
        for (int j = 0; j < 3; ++j) {
            double save = *vars[j];
            *vars[j] = save + hs[j];
            double r1[3]; residual(ac, c, r1);
            *vars[j] = save;
            for (int i = 0; i < 3; ++i) J[i][j] = (r1[i] - r0[i]) / hs[j];
        }
        // solve J dx = -r0 (Cramer)
        auto det3 = [](double m[3][3]) {
            return m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0]) +
                   m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
        };
        double D = det3(J);
        if (std::fabs(D) < 1e-12) return false;
        double dx[3];
        for (int k = 0; k < 3; ++k) {
            double M[3][3];
            for (int i = 0; i < 3; ++i) for (int j = 0; j < 3; ++j) M[i][j] = (j == k) ? -r0[i] : J[i][j];
            dx[k] = det3(M) / D;
        }
        double lim[3] = {0.05, 0.15, 0.05};
        for (int k = 0; k < 3; ++k) *vars[k] += clamp(dx[k], -lim[k], lim[k]);
        c.stick = clamp(c.stick, -1.2, 1.2);
        c.throttle = clamp(c.throttle, 0.0, 1.0);
    }
    return false;
}

static double tasFromCas(double cas, double alt_ft, double dT) {
    double rho, p, T, a; isa(alt_ft * FT, dT, rho, p, T, a);
    // invert CAS formula
    const double p0 = 101325.0, a0 = 340.294;
    double qc = p0 * (std::pow(1.0 + 0.2 * sq(cas / a0), 3.5) - 1.0);
    double M = std::sqrt(5.0 * (std::pow(qc / p + 1.0, 2.0 / 7.0) - 1.0));
    return M * a;
}

int main() {
    Aircraft ac;
    ac.stallAsym = 0.0; ac.buildGeometry();
    g_ac = &ac;
    ac.sw.bat = true; ac.sw.gen = true; ac.sw.ignition = IGN_BOTH; ac.sw.mixture = 1.0; ac.sw.fuelPump = false;
    ac.unlimitedFuel = true;
    ac.env.T = 288.15;
    ac.hotStart(true);

    std::printf("==== DA20-C1 EFM calibration report ====\n");
    // ---------------------------------------------------------------- A. static RPM
    {
        Cond c; c.alt_ft = 0; c.tas = 0.01; c.alpha = 0; c.throttle = 1.0; c.mass = 750;
        ac.engine.hotStart(288.15, 2000);
        settle(ac, c, 12.0);
        std::printf("A  static full throttle SL ISA: %.0f rpm, thrust %.0f N (%.0f lbf), MAP %.1f inHg, FF %.1f gph   [target ~2350-2450 rpm]\n",
                    ac.engine.s.rpm, dot(ac.out.force, Vec3(1, 0, 0)), dot(ac.out.force, Vec3(1, 0, 0)) / 4.448,
                    ac.engine.s.map / INHG, ac.engine.s.fuelFlow * 3600 / AVGAS_KG_PER_L / USG);
        Cond ci = c; ci.throttle = 0.0;
        settle(ac, ci, 12.0);
        std::printf("   idle throttle SL static: %.0f rpm MAP %.1f inHg  [target about 975]\n", ac.engine.s.rpm, ac.engine.s.map / INHG);
        ac.engine.hotStart(288.15, 2400);
    }
    // ---------------------------------------------------------------- B. 2800 rpm cruise, 2000 ft
    {
        Cond c; c.alt_ft = 2000; c.mass = 750; c.tas = 128 * KT; c.alpha = 1 * DEG; c.throttle = 0.8; c.gamma = 0;
        // find throttle so that level flight gives 2800 rpm by sweeping speed
        double bestV = 0;
        for (double v = 110; v <= 145; v += 1.0) {
            c.tas = v * KT;
            if (!trim(ac, c, false)) continue;
            double rpm = ac.engine.s.rpm;
            if (rpm >= 2800 || c.throttle >= 0.999) {
                bestV = v;
                std::printf("B  level @2000ft: %.0f KTAS needs throttle %.2f -> %.0f rpm, %.0f hp (%.0f%%), FF %.1f gph, alpha %.1f deg, stick %.2f\n",
                            v, c.throttle, rpm, ac.engine.s.powerBrake / HP, ac.engine.s.powerBrake / HP / 1.25,
                            ac.engine.s.fuelFlow * 3600 / AVGAS_KG_PER_L / USG, c.alpha / DEG, c.stick);
                break;
            }
        }
        std::printf("   [AFM: 2800 rpm at 2000 ft -> 128-130 KTAS, 80-87%% power, 8.6-8.8 gph]\n");
        // full throttle level max speed
        Cond m = c; m.throttle = 1.0;
        for (double v = 120; v <= 160; v += 1.0) {
            m.tas = v * KT; m.gamma = 0;
            if (!trim(ac, m, true)) continue;
            if (m.gamma < 0) { std::printf("   full throttle level max: ~%.0f KTAS at %.0f rpm (would overspeed past 2800)\n", v - 1, ac.engine.s.rpm); break; }
        }
    }
    // ---------------------------------------------------------------- C. climb at Vy 75 KIAS full throttle
    for (double mass : {750.0, 800.0}) {
        Cond c; c.alt_ft = 2000; c.dT = 3; c.mass = mass; c.throttle = 1.0; c.alpha = 5 * DEG; c.gamma = 3 * DEG;
        c.tas = tasFromCas(75 * KT, 2000, 3);
        if (trim(ac, c, true)) {
            double roc = c.tas * std::sin(c.gamma) / FT * 60;
            std::printf("C  climb 75 KIAS 2000ft ISA+3, %.0f kg: %.0f fpm at %.0f rpm, alpha %.1f, stick %.2f, CHT est n/a   [AFM 1653lb: 830 fpm]\n",
                        mass, roc, ac.engine.s.rpm, c.alpha / DEG, c.stick);
        } else std::printf("C  climb trim failed\n");
    }
    // ---------------------------------------------------------------- D. glide 73 KIAS idle
    {
        Cond c; c.alt_ft = 3000; c.mass = 750; c.throttle = 0.0; c.alpha = 4 * DEG; c.gamma = -5 * DEG;
        c.tas = tasFromCas(73 * KT, 3000, 0);
        if (trim(ac, c, true)) {
            std::printf("D  glide 73 KIAS idle: L/D %.1f (gamma %.2f deg), %.0f fpm, prop %.0f rpm   [AFM 11:1]\n",
                        1.0 / std::tan(-c.gamma), c.gamma / DEG, c.tas * std::sin(c.gamma) / FT * 60, ac.engine.s.rpm);
        } else std::printf("D  glide trim failed\n");
        // engine failed (mixture cut-off): the propeller windmills, as in the AFM emergency glide
        ac.sw.mixture = 0.0;
        Cond d = c; d.tas = tasFromCas(73 * KT, 3000, 0);
        for (int k = 0; k < 3; ++k) settle(ac, d, 4.0);
        if (trim(ac, d, true))
            std::printf("D  glide 73 KIAS engine dead: L/D %.1f, %.0f fpm, windmilling %.0f rpm   [AFM 11:1]\n",
                        1.0 / std::tan(-d.gamma), d.tas * std::sin(d.gamma) / FT * 60, ac.engine.s.rpm);
        ac.sw.mixture = 1.0;
        ac.engine.hotStart(288.15, 2300);
    }
    // ---------------------------------------------------------------- E. stall speeds (forward CG, 750 kg)
    {
        const char* names[3] = {"CRUISE", "T/O", "LDG"};
        double flaps[3] = {0.0, 15.0 / 45.0, 1.0};
        double afmCAS[3] = {52, 48, 44}, afmIAS[3] = {42, 40, 34};
        for (int k = 0; k < 3; ++k) {
            double vmin = 0; double ias = 0;
            Cond best;
            for (double v = 62; v >= 36; v -= 0.5) {
                Cond c; c.alt_ft = 2000; c.mass = 750; c.cgx = 0.047; c.flaps = flaps[k]; c.throttle = 0.0;
                c.tas = tasFromCas(v * KT, 2000, 0); c.alpha = 8 * DEG; c.gamma = -4 * DEG;
                // max lift: sweep alpha at this speed, check whether n=1 achievable with gamma ~ steady descent
                double maxN = 0;
                for (double a = 4; a <= 22; a += 0.5) {
                    c.alpha = a * DEG;
                    // trim pitching moment with the stick (bisection)
                    double lo = -1.0, hi = 1.0;
                    for (int b = 0; b < 14; ++b) {
                        c.stick = 0.5 * (lo + hi);
                        settle(ac, c, 0.3);
                        if (ac.out.moment.z > 0) hi = c.stick; else lo = c.stick;
                    }
                    double ca = std::cos(c.alpha), sa = std::sin(c.alpha);
                    double Fn = ac.out.force.x * sa + ac.out.force.y * ca;
                    maxN = std::max(maxN, Fn / (c.mass * G0));
                }
                if (maxN < 0.995) { vmin = v + 0.5; ias = ac.air.ias / KT; break; }
            }
            std::printf("E  stall %-6s: %.1f KCAS  (indicated about %.0f KIAS)   [AFM %.0f KCAS / %.0f KIAS]\n", names[k], vmin,
                        vmin - (10.0 - (k == 1 ? 2.0 : 0.0)), afmCAS[k], afmIAS[k]);
        }
    }
    // ---------------------------------------------------------------- F. trim and stability at cruise
    {
        Cond c; c.alt_ft = 2000; c.mass = 750; c.tas = 110 * KT; c.alpha = 0.5 * DEG; c.throttle = 0.6; c.gamma = 0; c.stick = -0.2;
        if (trim(ac, c, false)) {
            std::printf("F  110 KTAS level: alpha %.2f deg, pitch %.2f deg, stick %.3f, throttle %.2f, rpm %.0f\n",
                        c.alpha / DEG, (c.alpha + c.gamma) / DEG, c.stick, c.throttle, ac.engine.s.rpm);
            // static margin from dCm/dCL at fixed stick
            Cond c2 = c; c2.alpha += 1.0 * DEG;
            settle(ac, c, 1.5); double Mz1 = ac.out.moment.z, Fy1 = ac.out.force.y;
            settle(ac, c2, 1.5); double Mz2 = ac.out.moment.z, Fy2 = ac.out.force.y;
            double q = 0.5 * ac.env.rho * sq(c.tas);
            double dCm = (Mz2 - Mz1) / (q * Aircraft::kWingArea * Aircraft::kMAC);
            double dCL = (Fy2 - Fy1) / (q * Aircraft::kWingArea);
            std::printf("   static margin (mid CG): %.1f%% MAC  (dCm/da %.3f /deg, dCL/da %.3f /deg)\n", -dCm / dCL * 100, dCm, dCL);
        }
        for (double cg : {0.047, -0.06}) {
            for (double v : {55.0, 75.0, 120.0}) {
                Cond k; k.alt_ft = 2000; k.mass = 750; k.cgx = cg; k.tas = tasFromCas(v * KT, 2000, 0); k.alpha = 4 * DEG;
                k.throttle = v > 100 ? 0.75 : 0.45; k.gamma = 0; k.flaps = v < 60 ? 1.0 : 0.0;
                if (trim(ac, k, false))
                    std::printf("   cg %+.3f  %3.0f KCAS flaps %s: stick %.2f (elev %.1f deg)\n", cg, v, v < 60 ? "LDG" : "UP ",
                                k.stick, ac.elevatorDeg);
            }
        }
    }
    // ---------------------------------------------------------------- G. roll rate
    {
        for (double v : {70.0, 100.0}) {
            Cond c; c.alt_ft = 2000; c.mass = 750; c.tas = tasFromCas(v * KT, 2000, 0); c.alpha = 3 * DEG; c.ail = 1.0; c.throttle = 0.6;
            double pLo = 0, pHi = 4.0;
            for (int it = 0; it < 30; ++it) {
                double pm = 0.5 * (pLo + pHi); c.p_rate = pm;
                settle(ac, c, 0.4);
                if (ac.out.moment.x > 0) pLo = pm; else pHi = pm;
            }
            std::printf("G  steady roll rate full aileron at %.0f KCAS: %.0f deg/s\n", v, 0.5 * (pLo + pHi) / DEG);
        }
    }
    // ---------------------------------------------------------------- H. take-off ground roll
    {
        for (double mass : {750.0, 800.0}) {
            Cond c; c.alt_ft = 0; c.mass = mass; c.throttle = 1.0; c.alpha = 1.0 * DEG; c.flaps = 15.0 / 45.0; c.tas = 0.1;
            ac.engine.hotStart(288.15, 2300);
            settle(ac, c, 8.0);
            double x = 0, v = 0.1, t = 0;
            const double mu = 0.035;
            while (v < 52 * KT && t < 60) {
                c.tas = v; setupAircraft(ac, c);
                ac.env.h_agl = 0.9;
                for (int i = 0; i < 10; ++i) { ac.step(0.005); ac.flapPos = c.flaps; }
                double L = ac.out.force.y;
                double F = ac.out.force.x - mu * std::max(0.0, mass * G0 - L);
                v += F / mass * 0.05; x += v * 0.05; t += 0.05;
            }
            std::printf("H  take-off roll to 52 KIAS, %.0f kg, flaps T/O, SL: %.0f ft in %.1f s   [AFM: ~1000 ft @1653lb, 1256 ft @1764lb]\n",
                        mass, x / FT, t);
        }
    }
    // ---------------------------------------------------------------- I. engine operating table
    {
        std::printf("I  engine: rpm / MAP / hp / FF at 5000 ft, 110 KTAS, various throttle, full rich vs leaned\n");
        for (double thr : {0.4, 0.6, 0.8, 1.0}) {
            for (double mix : {1.0, 0.72}) {
                Cond c; c.alt_ft = 5000; c.mass = 750; c.tas = 110 * KT * 1.08; c.alpha = 2 * DEG; c.throttle = thr;
                ac.sw.mixture = mix;
                settle(ac, c, 6.0);
                std::printf("   thr %.1f mix %.2f: %4.0f rpm  MAP %4.1f  %5.1f hp  FF %4.1f gph  phi %.2f  EGT %4.0f F\n", thr, mix,
                            ac.engine.s.rpm, ac.engine.s.map / INHG, ac.engine.s.powerBrake / HP,
                            ac.engine.s.fuelFlow * 3600 / AVGAS_KG_PER_L / USG, ac.engine.s.phi, CtoF(ac.engine.s.egt - 273.15));
            }
        }
        ac.sw.mixture = 1.0;
    }

    // ---------------------------------------------------------------- J. lateral rigging + 6-DOF modes
    {
        Cond c; c.alt_ft = 3000; c.mass = 750; c.tas = 110 * KT; c.alpha = 1.0 * DEG; c.throttle = 0.6; c.gamma = 0; c.stick = -0.2;
        trim(ac, c, false);
        // find aileron/rudder tab giving zero roll & yaw moment at 75% cruise
        double tabA = 0, tabR = 0;
        for (int it = 0; it < 30; ++it) {
            ac.aileronTabDeg = tabA; ac.rudderTabDeg = tabR; settle(ac, c, 0.6);
            double Mx = ac.out.moment.x, My = ac.out.moment.y;
            ac.aileronTabDeg = tabA + 0.2; settle(ac, c, 0.6);
            double dMxA = (ac.out.moment.x - Mx) / 0.2, dMyA = (ac.out.moment.y - My) / 0.2;
            ac.aileronTabDeg = tabA; ac.rudderTabDeg = tabR + 0.2; settle(ac, c, 0.6);
            double dMxR = (ac.out.moment.x - Mx) / 0.2, dMyR = (ac.out.moment.y - My) / 0.2;
            double D = dMxA * dMyR - dMxR * dMyA;
            double da = (-Mx * dMyR + My * dMxR) / D, dr = (-My * dMxA + Mx * dMyA) / D;
            tabA += clamp(da, -1.0, 1.0); tabR += clamp(dr, -1.0, 1.0);
            if (std::fabs(da) + std::fabs(dr) < 1e-3) break;
        }
        ac.aileronTabDeg = tabA; ac.rudderTabDeg = tabR;
        std::printf("J  rigging tabs for hands-off cruise: aileron %.2f deg, rudder %.2f deg\n", tabA, tabR);
        for (double vk : {65.0, 110.0}) {
            Cond k = c; k.tas = tasFromCas(vk * KT, 3000, 0); k.throttle = vk < 80 ? 1.0 : 0.6; k.gamma = vk < 80 ? 4 * DEG : 0; k.alpha = 4 * DEG;
            trim(ac, k, vk < 80);
            double lo = -1, hi = 1;
            for (int b = 0; b < 30; ++b) { k.rud = 0.5 * (lo + hi); settle(ac, k, 0.4); if (ac.out.moment.y < 0) hi = k.rud; else lo = k.rud; }
            std::printf("   rudder needed for zero yaw at %.0f KCAS %s: %.2f (%.1f deg)  [right rudder in climb expected]\n", vk,
                        vk < 80 ? "full-power climb" : "cruise", k.rud, k.rud * ac.rudderMaxDeg);
        }
        auto run = [&](const char* title, bool lonOnly, double tPulseE, double tPulseR, double tEnd, double printEvery) {
            Cond k = c; trim(ac, k, false);
            const double Ixx = 900, Iyy = 1850, Izz = 1150;
            Vec3 v = Vec3(k.tas * std::cos(k.alpha), -k.tas * std::sin(k.alpha), 0), w;
            double th = k.alpha, ph = 0, ps = 0, alt = k.alt_ft * FT, dt = 0.005;
            std::printf("   -- %s --\n", title);
            for (int i = 0; i <= int(tEnd / dt); ++i) {
                double t = i * dt, rho, p, T, a; isa(alt, 0, rho, p, T, a);
                ac.env.rho = rho; ac.env.p = p; ac.env.T = T; ac.env.a = a; ac.env.h_agl = 900;
                ac.env.v_air = v; ac.env.omega = w; ac.env.pitch = th; ac.env.roll = ph;
                ac.in.pitch = k.stick + ((t > tPulseE && t < tPulseE + 0.5) ? 0.3 : 0.0);
                ac.in.yaw = (t > tPulseR && t < tPulseR + 0.5) ? 0.5 : 0.0;
                ac.in.roll = 0; ac.in.throttle = k.throttle;
                ac.step(dt);
                Vec3 g(-G0 * std::sin(th), -G0 * std::cos(th) * std::cos(ph), G0 * std::cos(th) * std::sin(ph));
                Vec3 F = ac.out.force / k.mass + g;
                Vec3 dv = F - cross(w, v);
                Vec3 Iw(Ixx * w.x, Iyy * w.y, Izz * w.z);
                Vec3 Mn = ac.out.moment - cross(w, Iw);
                Vec3 dw(Mn.x / Ixx, Mn.y / Iyy, Mn.z / Izz);
                if (lonOnly) { dv.z = 0; v.z = 0; dw.x = dw.y = 0; w.x = w.y = 0; }
                v += dv * dt; w += dw * dt;
                double p_ = w.x, q_ = w.z, r_ = -w.y;
                double dph = p_ + std::tan(th) * (q_ * std::sin(ph) + r_ * std::cos(ph));
                double dth = q_ * std::cos(ph) - r_ * std::sin(ph);
                double dps = (q_ * std::sin(ph) + r_ * std::cos(ph)) / std::cos(th);
                ph += dph * dt; th += dth * dt; ps += dps * dt;
                double vz = v.x * std::sin(th) + v.y * std::cos(th) * std::cos(ph) - v.z * std::cos(th) * std::sin(ph);
                alt += vz * dt;
                if (i % int(printEvery / dt) == 0)
                    std::printf("   t %5.2f KTAS %5.1f alpha %5.2f pitch %6.2f q %6.2f | roll %6.2f hdg %7.2f beta %5.2f r %6.2f | alt %5.0f\n", t,
                                len(v) / KT, ac.alphaDeg, th / DEG, q_ / DEG, ph / DEG, ps / DEG, ac.betaDeg, r_ / DEG, alt / FT);
            }
        };
        run("short period (elevator pulse), longitudinal only", true, 0.5, 999, 4.0, 0.25);
        run("phugoid, longitudinal only", true, 0.5, 999, 90.0, 5.0);
        run("dutch roll + spiral (rudder pulse)", false, 999, 0.5, 6.0, 0.25);
        run("spiral (long)", false, 999, 0.5, 60.0, 5.0);
    }

    // ---------------------------------------------------------------- K. AFM cruise table check
    {
        std::printf("K  level flight vs AFM cruise table (ISA, Sensenich prop), best-power mixture unless noted\n");
        struct Row { double alt, rpm, ktas; };
        const Row rows[] = {{2000,2800,129},{2000,2600,119},{2000,2400,108},{4000,2700,122},{4000,2500,112},
                            {6000,2800,126},{6000,2600,116},{8000,2700,121},{10000,2800,125}};
        for (const Row& r : rows) {
            Cond c; c.alt_ft = r.alt; c.mass = 750; c.alpha = 1 * DEG; c.throttle = 0.7; c.gamma = 0;
            ac.sw.mixture = 0.72;
            // find the speed where level flight needs exactly r.rpm
            double lo = 85, hi = 140, vAt = 0, rpmAt = 0, thrAt = 0;
            for (int it = 0; it < 18; ++it) {
                double v = 0.5 * (lo + hi);
                c.tas = v * KT; c.gamma = 0;
                if (!trim(ac, c, false)) { hi = v; continue; }
                double rpm = ac.engine.s.rpm;
                vAt = v; rpmAt = rpm; thrAt = c.throttle;
                if (rpm > r.rpm) hi = v; else lo = v;
            }
            std::printf("   %5.0f ft %4.0f rpm: model %5.1f KTAS (thr %.2f, %4.0f rpm)   AFM %3.0f KTAS\n", r.alt, r.rpm, vAt, thrAt, rpmAt, r.ktas);
        }
        for (double alt : {0.0, 2000.0, 4000.0, 6000.0, 8000.0}) {
            for (double mix : {1.0, 0.72}) {
                ac.sw.mixture = mix;
                Cond m; m.alt_ft = alt; m.mass = 750; m.throttle = 1.0; m.alpha = 1 * DEG;
                double vmax = 0, rpmMax = 0;
                for (double v = 95; v <= 150; v += 1.0) {
                    m.tas = v * KT; m.gamma = 0;
                    if (!trim(ac, m, true)) continue;
                    if (m.gamma < 0) break;
                    vmax = v; rpmMax = ac.engine.s.rpm;
                }
                double rho, p, T, a; isa(alt * FT, 0, rho, p, T, a);
                std::printf("   full throttle level @%5.0f ft mix %.2f: %.0f KTAS (~%.0f KIAS) at %.0f rpm\n", alt, mix, vmax, vmax*std::sqrt(rho/1.225), rpmMax);
            }
        }
        ac.sw.mixture = 1.0;
    }
    return 0;
}
