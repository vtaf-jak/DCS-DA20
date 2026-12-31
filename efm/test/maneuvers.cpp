// 6-DOF manoeuvre checks for the DA20-C1 EFM against the AFM and pilot reports:
// take-off and climb-out, climb vs altitude, steep turns, stalls (power off / power on / turning), spins and landing approach.
// Build: make test (target test/maneuvers)
#include "../src/fm_core.h"
#include <cstdio>
#include <functional>

using namespace da20;

static void isa(double h_m, double dT, double& rho, double& p, double& T, double& a) {
    T = 288.15 - 0.0065 * h_m + dT;
    p = 101325.0 * std::pow(1.0 - 0.0065 * h_m / 288.15, 5.2559);
    rho = p / (R_AIR * T);
    a = std::sqrt(1.4 * R_AIR * T);
}

// aircraft state for the integrator (body axes: x fwd, y up, z right; w = (p, -r, q))
struct State {
    Vec3 v, w;
    double th = 0, ph = 0, ps = 0, alt = 0, x = 0, t = 0;
    double kias() const { return 0; }
};

struct Sim {
    Aircraft ac;
    State s;
    double mass = 750, dT = 0, groundAlt = -1e9;
    const double Ixx = 900, Iyy = 1850, Izz = 1150;
    double cas = 0, nz = 1, vs = 0, ias = 0;
    Sim() {
        ac.sw.bat = ac.sw.gen = ac.sw.avionics = true;
        ac.sw.ignition = IGN_BOTH; ac.sw.fuelPump = true; ac.sw.mixture = 1.0;
        ac.unlimitedFuel = true;
        ac.engine.hotStart(288.15, 2300);
        ac.mass = mass;
    }
    void start(double alt_ft, double kcas, double flaps01, double gamma_deg = 0) {
        double rho, p, T, a; isa(alt_ft * FT, dT, rho, p, T, a);
        double tas = kcas * KT * std::sqrt(1.225 / rho);
        s = State(); s.alt = alt_ft * FT;
        double al = 3 * DEG;
        s.v = Vec3(tas * std::cos(al), -tas * std::sin(al), 0);
        s.th = al + gamma_deg * DEG;
        ac.flapPos = flaps01; ac.sw.flapSwitch = flaps01 > 0.99 ? 2 : (flaps01 > 0.01 ? 1 : 0);
        ac.mass = mass;
    }
    // one 5 ms step; controls are set by the caller in ac.in
    void step() {
        const double dt = 0.005;
        double rho, p, T, a; isa(s.alt, dT, rho, p, T, a);
        ac.env.rho = rho; ac.env.p = p; ac.env.T = T; ac.env.a = a; ac.env.h_msl = s.alt;
        ac.env.h_agl = groundAlt > -1e8 ? s.alt - groundAlt : 900.0;
        ac.env.v_air = s.v; ac.env.omega = s.w; ac.env.pitch = s.th; ac.env.roll = s.ph;
        ac.step(dt);
        Vec3 g(-G0 * std::sin(s.th), -G0 * std::cos(s.th) * std::cos(s.ph), G0 * std::cos(s.th) * std::sin(s.ph));
        Vec3 F = ac.out.force / mass + g;
        nz = ac.out.force.y / (mass * G0);
        Vec3 dv = F - cross(s.w, s.v);
        Vec3 Iw(Ixx * s.w.x, Iyy * s.w.y, Izz * s.w.z);
        Vec3 Mn = ac.out.moment - cross(s.w, Iw);
        Vec3 dw(Mn.x / Ixx, Mn.y / Iyy, Mn.z / Izz);
        s.v += dv * dt; s.w += dw * dt;
        double p_ = s.w.x, q_ = s.w.z, r_ = -s.w.y;
        double dph = p_ + std::tan(s.th) * (q_ * std::sin(s.ph) + r_ * std::cos(s.ph));
        double dth = q_ * std::cos(s.ph) - r_ * std::sin(s.ph);
        double dps = (q_ * std::sin(s.ph) + r_ * std::cos(s.ph)) / std::cos(s.th);
        s.ph += dph * dt; s.th += dth * dt; s.ps += dps * dt;
        if (s.ph > PI) s.ph -= 2 * PI;
        if (s.ph < -PI) s.ph += 2 * PI;
        vs = s.v.x * std::sin(s.th) + s.v.y * std::cos(s.th) * std::cos(s.ph) - s.v.z * std::cos(s.th) * std::sin(s.ph);
        double vh = std::sqrt(std::max(0.0, dot(s.v, s.v) - vs * vs));
        s.alt += vs * dt; s.x += vh * dt; s.t += dt;
        cas = len(s.v) * std::sqrt(rho / 1.225) / KT;
        ias = ac.air.ias / KT;
    }
    double alpha() const { return ac.alphaDeg; }
    double beta() const { return ac.betaDeg; }
    double rateDeg(int axis) const { return axis == 0 ? s.w.x / DEG : (axis == 1 ? -s.w.y / DEG : s.w.z / DEG); }
};

static double clampd(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }

// simple pilot: holds bank, speed (via pitch) or vertical speed, ball centred
struct Pilot {
    double iPh = 0, iV = 0, iB = 0, lastErr = 0;
    void reset() { iPh = iV = iB = iTh = 0; thCmd = 1e9; }
    double bank(Sim& m, double phCmdDeg) {
        double e = phCmdDeg - m.s.ph / DEG;
        iPh = clampd(iPh + e * 0.005, -20, 20);
        return clampd(0.045 * e + 0.004 * iPh - 0.025 * m.rateDeg(0), -1, 1);
    }
    double ball(Sim& m) {
        iB = clampd(iB + m.beta() * 0.005, -10, 10);
        return clampd(0.12 * m.beta() + 0.05 * iB, -1, 1);
    }
    // stick to hold a vertical speed (fpm)
    double vsHold(Sim& m, double fpm, double base) {
        double e = fpm - m.vs / FT * 60;
        iV = clampd(iV + e * 0.005, -3000, 3000);
        return clampd(base + 0.00025 * e + 0.00008 * iV - 0.04 * m.rateDeg(2), -1, 1);
    }
    // stick to hold a pitch attitude (deg)
    double iTh = 0;
    double attHold(Sim& m, double thDeg, double base) {
        double e = thDeg - m.s.th / DEG;
        iTh = clampd(iTh + e * 0.005, -40, 40);
        return clampd(base + 0.06 * e + 0.03 * iTh - 0.03 * m.rateDeg(2), -1, 1);
    }
    // stick to hold a calibrated airspeed: slow outer loop on the attitude target (pitch for speed)
    double thCmd = 1e9;
    double spdHold(Sim& m, double kcas, double base) {
        if (thCmd > 1e8) thCmd = m.s.th / DEG;
        double e = m.cas - kcas;
        double gs = -m.vs / std::max(10.0, len(m.s.v));   // feed-forward: speed trend
        (void)gs;
        thCmd = clampd(thCmd + (0.35 * e) * 0.005 - 0.0 , -30, 30);
        double lead = 0.6 * e;
        return attHold(m, clampd(thCmd + lead, -30, 30), base);
    }
};

int main() {
    std::printf("==== DA20-C1 manoeuvre checks (6-DOF, 750 kg unless noted) ====\n");

    // ---------------------------------------------------------- take-off: roll, rotate 44 KIAS, climb at 58 KIAS over 50 ft
    for (double mass : {750.0, 800.0}) {
        Sim m; m.mass = mass; m.groundAlt = 0;
        m.start(0, 0.5, 1.0 / 3.0);
        m.s.alt = 0.90; m.s.th = 0.5 * DEG; m.s.v = Vec3(0.3, 0, 0);
        Pilot pl;
        double xLift = -1, x50 = -1, tLift = 0;
        // ground: the harness models the runway as a reaction on the gear (no pitching moment), mu 0.03
        while (m.s.t < 80 && x50 < 0) {
            m.ac.in.throttle = 1.0;
            bool onGround = m.s.alt < 0.901;
            if (onGround) {
                m.ac.in.pitch = m.ias > 44 ? 0.45 : 0.0;
                m.ac.in.roll = 0; m.ac.in.yaw = 0.15;
            } else {
                if (xLift < 0) { xLift = m.s.x; tLift = m.s.t; }
                m.ac.in.pitch = pl.spdHold(m, 58 + 4, 0.2);
                m.ac.in.roll = pl.bank(m, 0); m.ac.in.yaw = pl.ball(m);
            }
            m.step();
            if (m.s.alt < 0.90) {   // runway reaction: normal load, rolling friction, nose-wheel keeps pitch >= 0.5 deg
                double W = mass * G0 - m.ac.out.force.y * std::cos(m.s.th);
                double mu = 0.030;
                double vx = m.s.v.x;
                if (W > 0 && vx > 0.05) m.s.v.x -= mu * W / mass * 0.005;
                m.s.alt = 0.90; m.s.v.y = std::max(m.s.v.y, -std::tan(m.s.th) * m.s.v.x * 0.0);
                m.s.ph = 0; m.s.w.x = 0; m.s.w.y = 0; m.s.v.z = 0;
                if (m.s.th < 0.5 * DEG) { m.s.th = 0.5 * DEG; m.s.w.z = std::max(0.0, m.s.w.z); }
                // vertical velocity of the CG is zero on the runway
                double vsb = m.s.v.x * std::sin(m.s.th) + m.s.v.y * std::cos(m.s.th);
                m.s.v.y -= vsb / std::cos(m.s.th);
            }
            if (m.s.alt > 50 * FT + 0.9 && x50 < 0) x50 = m.s.x;
        }
        std::printf("TO  %.0f kg flaps T/O SL ISA: lift-off %.0f ft (%.1f s), 50 ft %.0f ft   [AFM 1653 lb ~1000-1100 / 1470-1640 ft; 1764 lb 1256 / 1640 ft]\n",
                    mass, xLift / FT, tLift, x50 / FT);
    }

    // ---------------------------------------------------------- climb at Vy 75 KIAS full throttle vs altitude, and ceiling
    {
        std::printf("CLB full throttle 75 KIAS, flaps CRUISE, 750 kg, ISA, best-power mixture above 5000 ft:\n");
        for (double alt : {0.0, 2000.0, 4000.0, 6000.0, 8000.0, 10000.0, 12000.0, 13120.0}) {
            Sim m; m.start(alt, 75 + 6, 0, 3);
            m.ac.sw.mixture = alt > 5000 ? 0.80 : 1.0;
            Pilot pl;
            double sumVs = 0; int n = 0;
            for (int i = 0; i < int(40 / 0.005); ++i) {
                m.ac.in.throttle = 1.0;
                m.ac.in.pitch = pl.spdHold(m, 75 + 6, 0.0);
                m.ac.in.roll = pl.bank(m, 0); m.ac.in.yaw = pl.ball(m);
                m.step();
                m.s.alt = alt * FT;   // hold the altitude band
                if (m.s.t > 25) { sumVs += m.vs; ++n; }
            }
            std::printf("    %5.0f ft: %4.0f fpm  %4.0f rpm\n", alt, sumVs / n / FT * 60, m.ac.engine.s.rpm);
        }
        std::printf("    [AFM 830 fpm @2000 ft 65F; brochure 920-1000 fpm SL; max operating altitude 13,120 ft]\n");
    }

    // ---------------------------------------------------------- steep turns, 100 KIAS entry, hold altitude
    for (double bankDeg : {45.0, 60.0}) {
        Sim m; m.start(3000, 100 + 3, 0);
        Pilot pl;
        double thr = 0.80, maxStick = 0, minCas = 999, altMin = 1e9, altMax = -1e9, nzS = 0; int n = 0;
        double ps0 = 0;
        for (int i = 0; i < int(45 / 0.005); ++i) {
            m.ac.in.throttle = thr;
            m.ac.in.roll = pl.bank(m, bankDeg);
            m.ac.in.yaw = pl.ball(m);
            m.ac.in.pitch = pl.vsHold(m, 0, 0.0);
            m.step();
            if (m.s.t > 12) {
                maxStick = std::max(maxStick, m.ac.in.pitch); minCas = std::min(minCas, m.cas);
                altMin = std::min(altMin, m.s.alt); altMax = std::max(altMax, m.s.alt); nzS += m.nz; ++n;
                if (ps0 == 0) ps0 = m.s.ps;
            }
        }
        double turnRate = (m.s.ps - ps0) / DEG / (45 - 12);
        double vsAcc = 52 * std::sqrt(1.0 / std::cos(bankDeg * DEG));
        std::printf("TURN %2.0f deg bank, throttle %.2f: %.2f g, %.1f deg/s, speed settles %.0f KCAS, stick %.2f, alt band %.0f ft"
                    "   [accelerated stall here: %.0f KCAS (AFM table %s)]\n",
                    bankDeg, thr, nzS / n, turnRate, minCas, maxStick, (altMax - altMin) / FT, vsAcc, bankDeg < 50 ? "62" : "73");
    }

    // ---------------------------------------------------------- neutral-stick bank hold (pilot report: holds bank, no tendency)
    {
        Sim m; m.start(3000, 100 + 3, 0);
        Pilot pl;
        for (int i = 0; i < int(15 / 0.005); ++i) {
            m.ac.in.throttle = 0.80; m.ac.in.roll = pl.bank(m, 30); m.ac.in.yaw = pl.ball(m); m.ac.in.pitch = pl.vsHold(m, 0, 0);
            m.step();
        }
        double stick = m.ac.in.pitch, ph0 = m.s.ph / DEG;
        for (int i = 0; i < int(20 / 0.005); ++i) {
            m.ac.in.roll = 0; m.ac.in.yaw = 0; m.ac.in.pitch = stick; m.step();
        }
        std::printf("BANK 30 deg released (stick fixed): bank %.0f -> %.0f deg after 20 s   [pilot report: holds bank angle]\n", ph0, m.s.ph / DEG);
    }

    // ---------------------------------------------------------- stalls
    // entry like a pilot: power off -> hold altitude and let the speed bleed (~1 kt/s); power on -> raise the nose to 20 deg.
    // at the break hold full aft stick 1.5 s, then recover (release, level the wings, full power)
    auto stall = [&](const char* name, double flaps, double thr, double bankDeg, double cgx, bool noRudder) {
        Sim m; m.start(4000, 70 + 3, flaps); m.ac.cg = Vec3(cgx, 0, 0);
        Pilot pl;
        double hornIas = -1, hornCas = -1, brkIas = -1, brkCas = -1, alt0 = 0, minAlt = 1e9, maxRoll = 0, minQ = 0, tB = -1, recT = -1;
        double maxStickT = 0, sinkMush = 0;
        for (int i = 0; i < int(90 / 0.005); ++i) {
            double t = m.s.t;
            if (recT < 0) {
                m.ac.in.throttle = t < 3 ? 0.35 : thr;
                double st;
                if (thr > 0.5 && t > 3) st = pl.attHold(m, std::min(20.0, 6.0 + (t - 3) * 2.0), 0.1);
                else st = pl.vsHold(m, 0, 0.1);
                // slow the bleed-off near the stall to about 1 kt/s like the AFM procedure
                m.ac.in.pitch = st;
                m.ac.in.roll = pl.bank(m, bankDeg);
                m.ac.in.yaw = noRudder ? 0.0 : pl.ball(m);
                if (m.ac.stallHorn > 0.5 && hornIas < 0 && t > 1) { hornIas = m.ias; hornCas = m.cas; }
                if (m.ac.in.pitch > 0.98) maxStickT += 0.005;
                bool broke = (m.alpha() > 13 && m.rateDeg(2) < -3) || std::fabs(m.s.ph / DEG - bankDeg) > 15 || maxStickT > 3.0;
                if (t > 5 && broke && tB < 0) { tB = t; brkIas = m.ias; brkCas = m.cas; alt0 = m.s.alt; }
                if (tB > 0) {
                    m.ac.in.pitch = 1.0; m.ac.in.roll = 0; m.ac.in.yaw = noRudder ? 0.0 : pl.ball(m);
                    if (t - tB > 1.5) { recT = t; pl.reset(); }
                }
            } else {
                double tr = t - recT;
                m.ac.in.throttle = 1.0;
                m.ac.in.pitch = tr < 1.2 ? -0.2 : pl.attHold(m, 8, 0.1);
                m.ac.in.roll = pl.bank(m, 0); m.ac.in.yaw = pl.ball(m);
                if (tr > 2.0 && m.vs > 0) break;
                if (tr > 20) break;
            }
            m.step();
            if (tB > 0) {
                minAlt = std::min(minAlt, m.s.alt);
                if (recT < 0) { maxRoll = std::max(maxRoll, std::fabs(m.s.ph / DEG - bankDeg)); minQ = std::min(minQ, m.rateDeg(2)); sinkMush = m.vs / FT * 60; }
            }
        }
        std::printf("STALL %-27s horn %4.1f KIAS (%4.1f KCAS), break %4.1f KIAS (%4.1f KCAS) | wing drop %3.0f deg, nose-down rate %4.0f deg/s, sink at full aft %5.0f fpm, alt lost %3.0f ft\n",
                    name, hornIas, hornCas, brkIas, brkCas, maxRoll, minQ, sinkMush, (alt0 - minAlt) / FT);
    };
    stall("power off, flaps CRUISE", 0.0, 0.0, 0, 0, false);
    stall("power off, flaps T/O", 1.0 / 3.0, 0.0, 0, 0, false);
    stall("power off, flaps LDG", 1.0, 0.0, 0, 0, false);
    stall("power off, CRUISE, aft CG", 0.0, 0.0, 0, -0.06, false);
    stall("power on (departure), T/O", 1.0 / 3.0, 1.0, 0, 0, false);
    stall("power on, CRUISE", 0.0, 1.0, 0, 0, false);
    stall("30 deg bank, power off", 0.0, 0.0, 30, 0, false);
    stall("skid, 20 deg bank no rudder", 0.0, 0.0, 20, 0, true);
    std::printf("      [AFM idle stall KIAS(KCAS): CRUISE 42(52), T/O 40(48), LDG 34(44); 30 deg bank CRUISE 47(56); horn ~5 kt before; reports:\n"
                "       clear aerodynamic warning, breaks straight ahead with little fuss, little nose drop (T-tail), departure stall can drop a wing]\n");

    // ---------------------------------------------------------- spins (AFM 4.4.16 entry, flaps CRUISE, idle)
    for (int dir : {-1, 1}) for (double cgx : {0.0, -0.06}) {
        Sim m; m.start(8000, 61, 0);
        m.ac.cg = Vec3(cgx, 0, 0);
        Pilot pl;
        double entryT = -1, altE = 0, psE = 0, recT = -1, psR = 0, altR = 0, stopT = -1, psStop = 0, altEnd = 0, maxCas = 0;
        double sumRate = 0, sumSink = 0, maxCasFirst = 0, maxG = 0; int nr = 0;
        for (int i = 0; i < int(120 / 0.005); ++i) {
            m.ac.in.throttle = 0.0;
            double t = m.s.t;
            if (entryT < 0) {
                m.ac.in.pitch = pl.vsHold(m, 0, 0.1);
                m.ac.in.roll = pl.bank(m, 0); m.ac.in.yaw = pl.ball(m);
                if (m.ac.stallHorn > 0.5 && t > 3) { entryT = t; altE = m.s.alt; psE = m.s.ps; }
            } else if (recT < 0) {
                m.ac.in.pitch = 1.0; m.ac.in.roll = 0; m.ac.in.yaw = dir;
                double turns = std::fabs(m.s.ps - psE) / (2 * PI);
                if (turns < 1.0) maxCasFirst = std::max(maxCasFirst, m.ias);
                if (turns > 1.5) { sumRate += std::fabs(m.rateDeg(1)); sumSink += m.vs; ++nr; }
                if (turns >= 3.0 || t - entryT > 45) { recT = t; psR = m.s.ps; altR = m.s.alt; }
            } else if (stopT < 0) {
                m.ac.in.yaw = -dir; m.ac.in.pitch = -0.6; m.ac.in.roll = 0;
                if (std::fabs(m.rateDeg(1)) < 15 && t - recT > 0.5) { stopT = t; psStop = m.s.ps; }
                if (t - recT > 20) { stopT = t; psStop = m.s.ps; }
            } else {
                m.ac.in.yaw = 0; m.ac.in.roll = pl.bank(m, 0);
                m.ac.in.pitch = clampd(0.15 + 0.3 * (3.0 - m.nz), -0.2, 0.6);
                maxCas = std::max(maxCas, m.cas); maxG = std::max(maxG, m.nz);
                if (m.vs > 0 || t - stopT > 15) { altEnd = m.s.alt; break; }
            }
            m.step();
        }
        double spinTime = recT - entryT;
        double turnsSpun = std::fabs(psR - psE) / (2 * PI);
        double recTurns = std::fabs(psStop - psR) / (2 * PI);
        std::printf("SPIN %s cg %+.2f: %.1f turns in %4.1f s (%.1f s/turn, steady yaw %3.0f deg/s, sink %5.0f fpm, %3.0f ft/turn) %s\n"
                    "                    recovery %.2f turns (%.1f s), pull-out %.0f KCAS %.1f g, total loss %4.0f ft\n",
                    dir < 0 ? "LEFT " : "RIGHT", cgx, turnsSpun, spinTime, turnsSpun > 0 ? spinTime / turnsSpun : 0, nr ? sumRate / nr : 0,
                    nr ? sumSink / nr / FT * 60 : 0, turnsSpun > 0 ? (altE - altR) / FT / turnsSpun : 0,
                    maxCasFirst > 65 ? "-> SPIRAL (>65 KIAS in 1st turn)" : "(max IAS 1st turn below 65 kt: a spin)", recTurns, stopT - recT, maxCas, maxG, (altE - altEnd) / FT);
    }
    std::printf("      [AFM: if 65 KIAS in first turn it is a spiral, recover; aft-CG spins may oscillate; trainers ~2-3 s and ~300-500 ft per turn,\n"
                "       certified recovery within 1 additional turn]\n");

    // ---------------------------------------------------------- approach: 52 KIAS flaps LDG, 3 deg glide path (pitch for path, power for speed)
    {
        Sim m; m.start(1000, 58, 1.0, -3);
        Pilot pl;
        double thr = 0.3, iT = 0;
        for (int i = 0; i < int(60 / 0.005); ++i) {
            double fpm = -m.cas * KT * std::sin(3 * DEG) / FT * 60;
            m.ac.in.pitch = pl.vsHold(m, fpm, 0.15);
            double e = (52 + 6) - m.cas; iT = clampd(iT + e * 0.005, -50, 50);
            thr = clampd(0.3 + 0.04 * e + 0.02 * iT, 0, 1);
            m.ac.in.throttle = thr; m.ac.in.roll = pl.bank(m, 0); m.ac.in.yaw = pl.ball(m);
            m.step(); m.s.alt = 1000 * FT;
        }
        std::printf("APP 52 KIAS (%.0f KCAS) flaps LDG, 3 deg: throttle %.2f, %.0f rpm, %.0f fpm, pitch %.1f deg, alpha %.1f deg\n",
                    m.cas, thr, m.ac.engine.s.rpm, m.vs / FT * 60, m.s.th / DEG, m.alpha());
    }
    return 0;
}
