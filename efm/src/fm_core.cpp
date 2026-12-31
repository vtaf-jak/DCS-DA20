// DA20-C1 Eclipse EFM - core simulation
#include "fm_core.h"
#include <cstring>
#include <chrono>

namespace da20 {

const char* const kBreakerNames[CB_COUNT] = {
    "GEN", "PFD", "ENG_INST", "FUEL_PUMP", "FLAPS", "TRIM", "STARTER", "AVIONICS",
    "COM_NAV", "XPDR", "AUDIO", "NAV_LT", "STROBE", "LAND_LT", "TAXI_LT", "INST_LT",
    "BATTERY", "GEN_CONTROL", "MASTER_CTRL", "COM1", "COM2", "AH", "TAS", "COOLING", "FUEL_PRESS",
    "EGT", "FUEL_QTY", "ADC", "AHRS"};

// DCS damage cell numbers (Scripts/Aircrafts/_Common/Damage.lua)
enum DmgCell {
    DMG_ENGINE = 11, DMG_WING_L_OUT = 23, DMG_WING_R_OUT = 24, DMG_AILERON_L = 25, DMG_AILERON_R = 26,
    DMG_WING_L_CENTER = 29, DMG_WING_R_CENTER = 30, DMG_WING_L_IN = 35, DMG_WING_R_IN = 36,
    DMG_FLAP_L = 37, DMG_FLAP_R = 38, DMG_STAB_L = 47, DMG_STAB_R = 48, DMG_ELEV_L = 51, DMG_ELEV_R = 52,
    DMG_RUDDER = 53, DMG_TAIL = 55, DMG_NOSE = 0, DMG_ROTOR = 63, DMG_BLADE_FIRST = 64, DMG_BLADE_LAST = 69
};

// ==========================================================================================
// Aircraft geometry
// ==========================================================================================
Aircraft::Aircraft() { init(); }

void Aircraft::init() {
    // Wing: modified Wortmann FX 63-137/20 HOAC (highly cambered, gentle trailing edge stall)
    foilWing = {6.0, -5.2 * DEG, 1.53, -0.80, 0.0080, 0.0090, 0.55, -0.085};
    // Tail surfaces: symmetric section
    foilTail = {6.0, 0.0, 1.25, -1.25, 0.0085, 0.0080, 0.0, 0.0};
    // per-flight random stall asymmetry (which wing drops first)
    unsigned long long t = (unsigned long long)std::chrono::high_resolution_clock::now().time_since_epoch().count();
    stallAsym = double((t >> 7) % 2001) / 1000.0 - 1.0;
    buildGeometry();
    prop.init();
    engine.coldStart(288.15);
}

static double flapTau(double cf) {
    double th = std::acos(2.0 * cf - 1.0);
    return 1.0 - (th - std::sin(th)) / PI;
}

void Aircraft::buildGeometry() {
    nStrips = 0;
    // ---------------- main wing ----------------
    const double b2 = kSpan / 2.0, cr = 1.37, ct = 0.764;
    const double xLEroot = 0.30, sweepLE = 1.0 * DEG, yRoot = -0.33, dih = 4.0 * DEG;
    const double iRoot = -0.5 * DEG, iTip = -2.5 * DEG;  // 2 deg washout
    const double bnd[] = {0.0, 0.55, 1.30, 2.05, 2.80, 3.55, 4.30, 5.05, b2};
    const int nb = 8;
    auto chordAt = [&](double s) { return cr + (ct - cr) * s / b2; };
    for (int side = -1; side <= 1; side += 2) {
        for (int k = 0; k < nb; ++k) {
            Strip& s = strips[nStrips++];
            double s0 = bnd[k], s1 = bnd[k + 1], sm = 0.5 * (s0 + s1);
            double c = chordAt(sm);
            s.kind = SURF_WING;
            s.side = side;
            s.chord = c;
            s.area = 0.5 * (chordAt(s0) + chordAt(s1)) * (s1 - s0);
            double xLE = xLEroot - std::tan(sweepLE) * sm;
            s.pos = Vec3(xLE - 0.25 * c, yRoot + std::tan(dih) * sm, side * sm);
            s.span = Vec3(0, std::sin(dih), side * std::cos(dih));
            s.normal0 = Vec3(0, std::cos(dih), -side * std::sin(dih));
            s.incidence = lerp(iRoot, iTip, sm / b2);
            if (k >= 1 && k <= 3) { s.ctrl = CTRL_FLAP; s.ctrlChordFrac = 0.25; }
            else if (k >= 4 && k <= 6) { s.ctrl = side < 0 ? CTRL_AILERON_L : CTRL_AILERON_R; s.ctrlChordFrac = 0.24; }
            else { s.ctrl = CTRL_NONE; s.ctrlChordFrac = 0.0; }
            // the triangular vortex generator on the outboard leading edge (DA20-C1) acts as an air fence: the stall starts
            // inboard and is kept off the aileron span, so the break is straight ahead and the ailerons keep working
            static const double kClmaxSpan[8] = {1.0, 1.0, 1.0, 1.0, 1.03, 1.06, 1.06, 1.01};
            double cmf = kClmaxSpan[k];
            s.clmaxFactor = cmf * (1.0 + side * stallAsym * 0.006);
            s.slipFactor = (k == 0) ? 0.60 : (k == 1 ? 0.25 : 0.0);
            if (k <= 2) s.damageCell = side < 0 ? DMG_WING_L_IN : DMG_WING_R_IN;
            else if (k <= 4) s.damageCell = side < 0 ? DMG_WING_L_CENTER : DMG_WING_R_CENTER;
            else s.damageCell = side < 0 ? DMG_WING_L_OUT : DMG_WING_R_OUT;
        }
    }
    nWingStrips = nStrips;
    // ---------------- horizontal tail (T-tail) ----------------
    {
        const double hb2 = 1.33, hcr = 0.70, hct = 0.50, xLE = -4.15, sw = 6.0 * DEG, y = 1.18, inc = -4.0 * DEG;
        const double hb[] = {0.0, 0.45, 0.90, hb2};
        auto hch = [&](double s) { return hcr + (hct - hcr) * s / hb2; };
        for (int side = -1; side <= 1; side += 2)
            for (int k = 0; k < 3; ++k) {
                Strip& s = strips[nStrips++];
                double s0 = hb[k], s1 = hb[k + 1], sm = 0.5 * (s0 + s1), c = hch(sm);
                s.kind = SURF_HTAIL; s.side = side; s.chord = c;
                s.area = 0.5 * (hch(s0) + hch(s1)) * (s1 - s0);
                s.pos = Vec3(xLE - std::tan(sw) * sm - 0.25 * c, y, side * sm);
                s.span = Vec3(0, 0, side);
                s.normal0 = Vec3(0, 1, 0);
                s.incidence = inc;
                s.ctrl = CTRL_ELEVATOR; s.ctrlChordFrac = 0.42;
                s.clmaxFactor = 1.0; s.slipFactor = 0.0;
                s.damageCell = side < 0 ? DMG_STAB_L : DMG_STAB_R;
            }
    }
    // ---------------- vertical fin + rudder ----------------
    {
        const double h = 0.97, vcr = 1.35, vct = 0.85, xLEroot = -3.78, xLEtip = -4.28, y0 = 0.18;
        const double vb[] = {0.0, 0.33, 0.66, h};
        const double slip[] = {0.70, 0.35, 0.05};
        auto vch = [&](double s) { return vcr + (vct - vcr) * s / h; };
        for (int k = 0; k < 3; ++k) {
            Strip& s = strips[nStrips++];
            double s0 = vb[k], s1 = vb[k + 1], sm = 0.5 * (s0 + s1), c = vch(sm);
            s.kind = SURF_VTAIL; s.side = 0; s.chord = c;
            s.area = 0.5 * (vch(s0) + vch(s1)) * (s1 - s0);
            s.pos = Vec3(lerp(xLEroot, xLEtip, sm / h) - 0.25 * c, y0 + sm, 0.0);
            s.span = Vec3(0, 1, 0);
            s.normal0 = Vec3(0, 0, 1);    // positive "lift" pushes the tail to the right
            s.incidence = 0.0;
            s.ctrl = CTRL_RUDDER; s.ctrlChordFrac = 0.42;
            s.clmaxFactor = 1.0; s.slipFactor = slip[k];
            s.damageCell = (k == 0) ? DMG_TAIL : DMG_RUDDER;
        }
    }
}

// ==========================================================================================
// 2D section coefficients with smooth stall and post stall flat-plate behaviour
// ==========================================================================================
double Aircraft::airfoilCl(const AirfoilData& f, double alpha, double dAlpha0, double dClmax, double clmaxFactor,
                           double& cd, double& cm, double& linRatio, bool& stalled, double ctrlCdIncr) const {
    const double a = wrapPi(alpha);
    const double a0 = f.alpha0 - dAlpha0;
    const double clmax = std::max(0.3, (f.clmax + dClmax) * clmaxFactor);
    const double clmin = std::min(-0.3, (f.clmin + 0.5 * dClmax) * clmaxFactor);
    const double clLin = f.a0 * (a - a0);
    const double n = 10.0;
    double clPre;
    if (clLin >= 0) clPre = clLin / std::pow(1.0 + std::pow(clLin / (clmax * 1.06), n), 1.0 / n);
    else clPre = clLin / std::pow(1.0 + std::pow(clLin / (clmin * 1.06), n), 1.0 / n);

    // stall angles where the linear curve exceeds the limit
    const double aStallP = a0 + clmax * 1.04 / f.a0;
    const double aStallN = a0 + clmin * 1.04 / f.a0;
    const double width = 3.5 * DEG;
    double w = 0.0, clPost = 0.0;
    const double clFp = 1.9 * std::sin(a) * std::cos(a);
    if (a > aStallP) {
        w = smoothstep(aStallP, aStallP + width, a);
        double fpAtStall = 1.9 * std::sin(aStallP) * std::cos(aStallP);
        clPost = clFp + (0.88 * clmax - fpAtStall) * std::exp(-(a - aStallP) / (12.0 * DEG));
    } else if (a < aStallN) {
        w = smoothstep(aStallN, aStallN - width, a);
        double fpAtStall = 1.9 * std::sin(aStallN) * std::cos(aStallN);
        clPost = clFp + (0.88 * clmin - fpAtStall) * std::exp(-(aStallN - a) / (12.0 * DEG));
    }
    // reversed flow (|a| > 90 deg): pure flat plate
    if (std::fabs(a) > 60.0 * DEG) { w = 1.0; clPost = clFp; }

    const double cl = (1.0 - w) * clPre + w * clPost;
    const double cdPre = f.cd0 + f.cdk * sq(clPre - f.clOpt) + ctrlCdIncr;
    const double cdPost = f.cd0 + 1.95 * sq(std::sin(a)) + 0.5 * ctrlCdIncr;
    cd = (1.0 - w) * cdPre + w * std::max(cdPost, cdPre);
    const double cn = cl * std::cos(a) + cd * std::sin(a);
    const double cmPost = 0.5 * f.cm0 - 0.17 * cn;
    cm = (1.0 - w) * f.cm0 + w * cmPost;
    linRatio = clLin >= 0 ? clLin / clmax : clLin / clmin;
    stalled = w > 0.5;
    return cl;
}

// ==========================================================================================
// Aerodynamic forces and moments (about the current CG)
// ==========================================================================================
void Aircraft::computeAero(Vec3& F, Vec3& M, double slipDV, double swirl) {
    F = Vec3(); M = Vec3();
    const double rho = env.rho;
    const Vec3 V = env.v_air;
    const double Vmag = len(V);
    const double AR = kSpan * kSpan / kWingArea;
    const double ARh = 2.66 * 2.66 / 1.596, ARv = 1.6;

    // ground effect on the wing (wing about 0.33 m below the reference point)
    double hw = std::max(0.25, env.h_agl - 0.33);
    double hb = 16.0 * hw / kSpan;
    double ge = clamp(sq(hb) / (1.0 + sq(hb)), 0.05, 1.0);

    const double epsW = CLw_prev / (PI * wingE * AR) * ge;
    const double epsH = CLh_prev / (PI * 0.9 * ARh);
    const double epsV = CLv_prev / (PI * 0.9 * ARv);

    double sumW = 0, sumWA = 0, sumH = 0, sumHA = 0, sumV = 0, sumVA = 0;
    int stalledCount = 0;
    double hornRatio = 0;
    double bend[2] = {0, 0};

    const double tauFlap = flapTau(0.25), tauAil = flapTau(0.24), tauElev = flapTau(0.42);
    const double trimEq = trimPos >= 0 ? -trimPos * trimEquivUpDeg : -trimPos * trimEquivDownDeg;

    for (int i = 0; i < nStrips; ++i) {
        Strip& s = strips[i];
        const Vec3 r = s.pos - cg;
        Vec3 Vloc = V + cross(env.omega, r);
        if (s.slipFactor > 0.0) {
            Vloc.x += slipDV * s.slipFactor;
            if (s.kind == SURF_VTAIL) Vloc.z -= swirl * s.slipFactor;
        }
        // control surface deflection (positive = trailing edge toward -normal, i.e. more "lift")
        double dDeg = 0.0, tau = 0.0;
        const AirfoilData& foil = (s.kind == SURF_WING) ? foilWing : foilTail;
        switch (s.ctrl) {
            case CTRL_FLAP: dDeg = flapGone[s.side > 0] ? 0.0 : flapDeg; tau = tauFlap; break;
            case CTRL_AILERON_L: dDeg = aileronLDeg + aileronTabDeg; tau = tauAil; break;
            case CTRL_AILERON_R: dDeg = aileronRDeg - aileronTabDeg; tau = tauAil; break;
            case CTRL_ELEVATOR: dDeg = elevatorDeg + trimEq; tau = tauElev; break;
            case CTRL_RUDDER: dDeg = rudderDeg + rudderTabDeg; tau = tauElev; break;
            default: break;
        }
        double dA0 = 0, dClmax = 0, dCm = 0, cdInc = 0;
        if (dDeg != 0.0 && s.ctrlChordFrac > 0) {
            const double d = dDeg * DEG;
            const double eta = 1.0 / std::sqrt(1.0 + sq(dDeg / 45.0));
            dA0 = tau * eta * d;
            const double dClLin = foil.a0 * dA0;
            dClmax = dDeg > 0 ? 0.85 * dClLin : 0.45 * dClLin;
            dCm = -0.18 * dClLin;
            cdInc = 1.2 * std::pow(s.ctrlChordFrac, 1.38) * sq(std::sin(d));
        }
        const double ci = std::cos(s.incidence), si = std::sin(s.incidence);
        const Vec3 chordDir = Vec3(ci, 0, 0) + s.normal0 * si;
        const Vec3 nrm = s.normal0 * ci - Vec3(si, 0, 0);
        const Vec3 Vp = Vloc - s.span * dot(Vloc, s.span);
        const double vp = len(Vp);
        if (vp < 0.5) continue;
        double alpha = std::atan2(-dot(Vp, nrm), dot(Vp, chordDir));
        double epsLoc = (s.kind == SURF_WING) ? epsW : (s.kind == SURF_HTAIL ? epsH + tailDownwash : epsV);
        alpha -= epsLoc;

        double cd, cm, linRatio; bool st;
        double cl = airfoilCl(foil, alpha, dA0, dClmax, s.clmaxFactor, cd, cm, linRatio, st, cdInc);
        cm += dCm;
        const double q = 0.5 * rho * vp * vp;
        const Vec3 vhat = Vp / vp;
        const Vec3 Lhat = normalize(nrm - vhat * dot(nrm, vhat));
        const double k = q * s.area * s.integrity;
        // lift is perpendicular to the LOCAL (downwash deflected) flow -> induced drag
        const double ce = std::cos(epsLoc), se = std::sin(epsLoc);
        const Vec3 Fs = Lhat * (cl * k * ce) - vhat * (cd * k + cl * k * se);
        F += Fs;
        M += cross(r, Fs) + cross(chordDir, nrm) * (cm * k * s.chord);
        s.alpha = alpha; s.cl = cl; s.q = q; s.clLinRatio = linRatio; s.stalled = st;
        if (s.kind == SURF_WING) {
            bend[s.side > 0] += Fs.y * std::fabs(s.pos.z);
            sumW += cl * s.area; sumWA += s.area;
            if (st) ++stalledCount;
            // stall warning: suction port on the LEFT wing leading edge, inboard of the aileron
            if (s.side < 0 && (i == 2 || i == 3)) hornRatio = std::max(hornRatio, linRatio);
        } else if (s.kind == SURF_HTAIL) { sumH += cl * s.area; sumHA += s.area; }
        else { sumV += cl * s.area; sumVA += s.area; }
    }
    // update induced-angle memories (light relaxation for stability)
    if (sumWA > 0) CLw_prev = lerp(CLw_prev, sumW / sumWA, 0.5);
    if (sumHA > 0) CLh_prev = lerp(CLh_prev, sumH / sumHA, 0.5);
    if (sumVA > 0) CLv_prev = lerp(CLv_prev, sumV / sumVA, 0.5);
    wingCL = CLw_prev;
    for (int k = 0; k < 2; ++k) bend_[k] = bend[k];
    // a broken wing is a blunt stump in the airflow
    for (int k = 0; k < 2; ++k) if (wingGone[k] && Vmag > 1.0) {
        const Vec3 r = Vec3(-0.1, -0.13, k ? 2.85 : -2.85) - cg, D = V * (-0.5 * rho * Vmag * 0.10);
        F += D; M += cross(r, D);
    }
    // shaking comes from separated air with some force in it: a parked aircraft in a breeze (a tail wind "stalls" every strip) stands still
    const double blow = smoothstep(9.0, 19.0, Vmag);
    buffet = blow * clamp(stalledCount / 6.0, 0.0, 1.0);
    stallHorn = (hornRatio > 0.84 && Vmag > 8.0) ? 1.0 : 0.0;   // sounds below about 1.1 Vs

    // ---------------- fuselage, gear, cowling: parasite drag and Munk moments ----------------
    if (Vmag > 0.5) {
        const double q = 0.5 * rho * Vmag * Vmag;
        const double ab = std::atan2(-V.y, V.x);
        const double bb = std::asin(clamp(V.z / Vmag, -1.0, 1.0));
        const Vec3 vhat = V / Vmag;
        const double cdp = cd0Parasite * (1.0 + 1.5 * sq(std::sin(ab)) + 2.5 * sq(std::sin(bb)));
        F += vhat * (-q * kWingArea * cdp);
        // fuselage side force from crossflow
        F.z += -q * kWingArea * 0.15 * std::sin(bb) * std::fabs(std::cos(bb));
        // destabilising fuselage moments
        M.z += q * kWingArea * kMAC * cmAlphaFus * 0.5 * std::sin(2.0 * ab);
        M.y += q * kWingArea * kSpan * cnBetaFus * 0.5 * std::sin(2.0 * bb);
        // canopy open in flight: big drag + buffet. The DA20 canopy is hinged at the rear and opens into the airflow:
        // fully open it is torn off at about 65 KIAS (equivalent airspeed), partly open at a higher speed
        // (the load grows with the opening: 65 kt / sqrt(opening)); a canopy that has just unlocked survives longer.
        const double veasKt = std::sqrt(std::max(0.0, 2.0 * q / 1.225)) / KT;
        if (!canopyGone && sw.canopy > 0.05 && veasKt * std::sqrt(sw.canopy) > 65.0) canopyGone = true;
        if (canopyGone) {
            F += vhat * (-q * 0.10);                // open cockpit: extra drag, a little buffet
            buffet = std::max(buffet, 0.15 * blow);
        } else if (sw.canopy > 0.05) {
            F += vhat * (-q * 0.35 * sw.canopy);
            buffet = std::max(buffet, 0.4 * sw.canopy * blow);
        }
    }
}

// ==========================================================================================
// Propeller: blade element theory with uniform momentum inflow, 6 azimuth stations
// ==========================================================================================
void Propeller::init() {
    const double R = D / 2.0;
    const double P = pitchIn * 0.0254;
    const double x0 = 0.18, x1 = 0.98;
    for (int i = 0; i < NR; ++i) {
        const double x = x0 + (x1 - x0) * (i + 0.5) / NR;
        r_[i] = x * R;
        dr_[i] = (x1 - x0) / NR * R;
        double cR = 0.072 + 0.058 * std::sin(PI * clamp((x - 0.12) / 0.80, 0.0, 1.0));
        if (x > 0.88) cR *= 1.0 - 2.2 * std::pow(x - 0.88, 1.5);
        c_[i] = cR * R * chordScale;
        beta_[i] = std::atan(P / (2.0 * PI * r_[i]));
    }
    const double down = 2.0 * DEG, right = 1.5 * DEG;
    axis = normalize(Vec3(std::cos(down) * std::cos(right), -std::sin(down), std::sin(right)));
}

static double bladeCd0 = 0.0165;
static void bladeSection(double alpha, double mach, double& cl, double& cd) {
    // Clark Y-like wooden propeller section
    const double a0 = -3.5 * DEG, clmax = 1.55, clmin = -0.75;
    double pg = 1.0 / std::sqrt(std::max(0.35, 1.0 - mach * mach));
    double clLin = 5.9 * (alpha - a0) * pg;
    double aS = a0 + clmax / 5.9, aSn = a0 + clmin / 5.9;
    double fp = 1.9 * std::sin(alpha) * std::cos(alpha);
    if (alpha > aS) {
        double w = smoothstep(aS, aS + 4.0 * DEG, alpha);
        cl = (1 - w) * std::min(clLin, clmax) + w * (fp + (0.92 * clmax - 1.9 * std::sin(aS) * std::cos(aS)) * std::exp(-(alpha - aS) / (15 * DEG)));
        cd = (1 - w) * (0.012 + 0.012 * sq(clmax - 0.4)) + w * (0.02 + 1.9 * sq(std::sin(alpha)));
    } else if (alpha < aSn) {
        double w = smoothstep(aSn, aSn - 4.0 * DEG, alpha);
        cl = (1 - w) * std::max(clLin, clmin) + w * (fp + (0.85 * clmin - 1.9 * std::sin(aSn) * std::cos(aSn)) * std::exp(-(aSn - alpha) / (15 * DEG)));
        cd = (1 - w) * (0.012 + 0.012 * sq(clmin - 0.4)) + w * (0.02 + 1.9 * sq(std::sin(alpha)));
    } else {
        cl = clLin;
        cd = bladeCd0 + 0.012 * sq(cl - 0.40);
    }
    if (mach > 0.75) cd += 0.4 * sq(mach - 0.75);
}

PropResult Propeller::evaluate(const Vec3& vHub, double omega, double rho, double aSound, double dt) {
    PropResult res;
    const double R = D / 2.0, A = PI * R * R;
    const double Va = dot(vHub, axis);
    const Vec3 Vperp = vHub - axis * Va;
    if (omega < 0.2 && std::fabs(Va) < 0.5) {
        for (int i = 0; i < NR; ++i) { va_[i] *= 0.9; vt_[i] *= 0.9; }
        vi *= 0.9;
        return res;
    }
    const Vec3 up = normalize(Vec3(0, 1, 0) - axis * axis.y);
    const Vec3 rt = cross(axis, up);

    // ---- 1) annular blade-element / momentum solution for the axisymmetric induced flow ----
    for (int i = 0; i < NR; ++i) {
        const double r = r_[i];
        double va = va_[i], vt = vt_[i];
        for (int it = 0; it < 4; ++it) {
            const double Ua = Va + va;
            const double Ut = omega * r - vt;
            const double W2 = Ua * Ua + Ut * Ut;
            if (W2 < 1e-4) break;
            const double phi = std::atan2(Ua, Ut);
            const double sphi = std::max(std::fabs(std::sin(phi)), 0.02);
            const double f = blades / 2.0 * (R - r) / (r * sphi);
            const double F = clamp(2.0 / PI * std::acos(clamp(std::exp(-f), 0.0, 1.0)), 0.05, 1.0);
            double cl, cd;
            bladeSection(beta_[i] - phi, std::sqrt(W2) / aSound, cl, cd);
            const double qc = 0.5 * rho * W2 * c_[i] * blades;
            const double dTdr = qc * (cl * std::cos(phi) - cd * std::sin(phi));
            const double dQdr = qc * (cl * std::sin(phi) + cd * std::cos(phi)) * r;
            // momentum: dT/dr = 4 pi r rho F va |Va + va| ; dQ/dr = 4 pi r^2 rho F vt |Va + va|
            double Um = std::fabs(Va + va);
            // static / low inflow: use the induced velocity itself to avoid the singularity
            Um = std::max(Um, 0.5);
            double vaNew = dTdr / (4.0 * PI * r * rho * F * Um);
            double vtNew = dQdr / (4.0 * PI * r * r * rho * F * Um);
            if (Va > 1.0) vaNew = std::max(vaNew, -0.45 * Va);
            vaNew = clamp(vaNew, -40.0, 80.0);
            vtNew = clamp(vtNew, -0.3 * omega * r, 0.3 * omega * r);
            va = lerp(va, vaNew, 0.4);
            vt = lerp(vt, vtNew, 0.4);
        }
        va_[i] = va; vt_[i] = vt;
    }

    // ---- 2) blade element loads around the disc including the crossflow (P-factor, normal force) ----
    double T = 0, Q = 0;
    Vec3 H, Mm;
    double viSum = 0, wSum = 0;
    for (int j = 0; j < NAZ; ++j) {
        const double psi = 2.0 * PI * (j + 0.5) / NAZ;
        const Vec3 rhat = up * std::cos(psi) + rt * std::sin(psi);
        const Vec3 that = cross(axis, rhat);   // blade motion direction for +omega about axis
        const double vtCross = dot(Vperp, that);
        for (int i = 0; i < NR; ++i) {
            const double Ua = Va + va_[i];
            const double Ut = omega * r_[i] - vt_[i] + vtCross;
            const double W2 = Ua * Ua + Ut * Ut;
            if (W2 < 1e-4) continue;
            const double phi = std::atan2(Ua, Ut);
            double cl, cd;
            bladeSection(beta_[i] - phi, std::sqrt(W2) / aSound, cl, cd);
            const double qd = 0.5 * rho * W2 * c_[i] * dr_[i];
            const double dL = qd * cl, dD = qd * cd;
            const double cphi = std::cos(phi), sphi = std::sin(phi);
            const double dT = dL * cphi - dD * sphi;
            const double dFt = dL * sphi + dD * cphi;
            T += dT;
            Q += dFt * r_[i];
            H += that * (-dFt);
            Mm += cross(rhat * r_[i], axis * dT);
        }
    }
    for (int i = 0; i < NR; ++i) { viSum += va_[i] * r_[i] * dr_[i]; wSum += r_[i] * dr_[i]; }
    const double k = double(blades) / NAZ * integrity;
    T *= k; Q *= k; H *= k; Mm *= k;
    // bent blades: most of the lift is gone, and they drag more
    if (strike > 0.0) { T *= 1.0 - 0.62 * strike; H *= 1.0 - 0.62 * strike; Q *= 1.0 + 0.25 * strike; }
    // empirical static/low-advance correction: stalled blade roots, spinner/cowl blockage and
    // recirculation absorb extra power at low J (makes static rpm lower than climb rpm, as measured)
    {
        const double nn = omega / (2.0 * PI);
        const double Jx = nn > 0.5 ? std::max(0.0, Va) / (nn * D) : 0.0;
        const double kq = 1.0 + staticTorqueGain * std::exp(-sq(Jx / 0.26));
        const double km = 1.0 - midJRelief * std::exp(-sq((Jx - 0.50) / 0.18));
        Q *= kq * km; H *= kq * km;
        T *= (1.0 - 0.25 * std::exp(-sq(Jx / 0.36))) * km;
    }
    res.thrust = T; res.torque = Q;
    res.force = axis * T + H;
    res.moment = Mm;
    vi = wSum > 0 ? viSum / wSum : 0.0;   // area-weighted mean axial induced velocity
    res.vInduced = vi;
    const double n = omega / (2.0 * PI);
    res.J = n > 0.1 ? Va / (n * D) : 99.0;
    res.efficiency = (omega > 1.0 && res.torque > 1.0) ? clamp(res.thrust * Va / (res.torque * omega), -2.0, 1.0) : 0.0;
    (void)dt; (void)A;
    return res;
}

// ==========================================================================================
// Engine: Continental IO-240-B, 4 cyl, 239.8 cu in, 125 hp @ 2800 rpm
// ==========================================================================================
namespace eng {
constexpr double Vd = 239.8 * 16.387064e-6;  // m3
constexpr double QindRef = 357.0;            // N.m indicated torque at full charge (calibrated)
constexpr double X0 = 0.20;                  // charge intercept (residual gas, throttling losses)
constexpr double kAir = 6.82e-5;             // throttle/airflow constant (calibrated)
constexpr double AthrMinGround = 0.0405;     // closed throttle: idle about 975 rpm on the ground (AFM run-up: 975 rpm or more)
constexpr double AthrMinFlight = 0.0215;     // ... and less in flight, which keeps the idle glide near the AFM's 11:1
constexpr double LHV = 43.5e6;
constexpr double STOICH = 0.0667;
constexpr double Ccyl = 38000.0, Coil = 45000.0;
constexpr double hAcyl0 = 279.0, hAoil0 = 185.0;
}

static double powerFactor(double phi) {
    static const double xs[] = {0.0, 0.58, 0.65, 0.70, 0.80, 0.90, 1.00, 1.10, 1.20, 1.30, 1.40, 1.50, 1.60, 1.70, 1.80, 1.90, 2.0};
    static const double ys[] = {0.0, 0.00, 0.40, 0.60, 0.82, 0.92, 0.965, 0.993, 1.00, 0.99, 0.965, 0.925, 0.86, 0.74, 0.52, 0.20, 0.0};
    return interp(xs, ys, 17, phi);
}

void Engine::coldStart(double ambientK) {
    s = EngineState();
    s.cht = s.oilT = s.egt = s.egtProbe = ambientK;
    s.map = 101325;
}

void Engine::hotStart(double ambientK, double rpm) {
    s = EngineState();
    s.omega = rpm * 2.0 * PI / 60.0;
    s.rpm = rpm;
    s.running = true;
    s.combustion = 1.0;
    s.cht = ambientK + 170.0;
    s.oilT = ambientK + 70.0;
    s.egt = s.egtProbe = ambientK + 650.0;
    s.lineFuel = 0.12;
}

void Engine::step(double dt, const Environment& env, double throttle, const Switches& sw, double busVolts,
                  bool starterPowered, bool pumpLow, bool pumpHigh, double tankUsableKg, double propTorque,
                  double inertia, double vCooling, double vSlip, double& omega, double& fuelUsed) {
    using namespace eng;
    fuelUsed = 0.0;
    const double rpm = omega * 60.0 / (2.0 * PI);
    s.rpm = rpm;
    const double Tamb = env.T;
    const double pAmb = env.p;
    // ---------- induction / manifold pressure ----------
    const double qRam = 0.5 * env.rho * sq(std::max(0.0, vCooling));
    double pInlet = pAmb + 0.55 * qRam;
    if (sw.altAir) pInlet -= 0.03 * pAmb;          // unfiltered alternate air door: ~1 inHg loss
    else pInlet -= 0.006 * pAmb;                    // air filter loss
    const double th = clamp(throttle, 0.0, 1.0);
    const double AthrMin = lerp(AthrMinGround, AthrMinFlight, clamp((env.v_air.x / KT - 15.0) / 20.0, 0.0, 1.0));
    const double At = AthrMin + (1.0 - AthrMin) * (1.0 - std::cos(th * PI / 2.0));
    const double a = kAir * std::max(rpm, 0.0) / At;
    double x = 1.0;
    if (a > 1e-6) x = (-1.0 + std::sqrt(1.0 + 4.0 * a * a)) / (2.0 * a * a);
    s.map = lag(s.map, pInlet * x, 0.08, dt);
    const double Tman = Tamb + (sw.altAir ? 22.0 : 6.0);
    const double etaV = 0.80 + 0.08 * clamp(rpm / 2800.0, 0.0, 1.1);
    s.airFlow = etaV * (s.map / (R_AIR * Tman)) * Vd * std::max(rpm, 0.0) / 120.0;

    // ---------- fuel delivery ----------
    const bool supply = sw.fuelValveOpen && tankUsableKg > 0.0;
    const double mechPsi = (s.seized || mechPumpFail) ? 0.0 : 2.5 * clamp(rpm / 250.0, 0.0, 1.0) + 7.5 * clamp(rpm / 2800.0, 0.0, 1.2);
    const double elecPsi = pumpHigh ? 13.0 : (pumpLow ? 5.5 : 0.0);
    double fpPsi = std::max(mechPsi, elecPsi) + 0.25 * std::min(mechPsi, elecPsi);
    if (!supply) {
        if (s.lineFuel <= 0.0) fpPsi = 0.0;
        else fpPsi *= clamp(s.lineFuel / 0.03, 0.0, 1.0);
    } else {
        s.lineFuel = std::min(0.12, s.lineFuel + 0.02 * dt);
    }
    s.fuelP = lag(s.fuelP, fpPsi * PSI, 0.25, dt);
    const double pressureFactor = clamp(fpPsi / 3.0, 0.0, 1.0);

    const double m = clamp(sw.mixture, 0.0, 1.0);
    const double mixFactor = m < 0.05 ? 0.0 : 0.30 + 0.70 * std::pow((m - 0.05) / 0.95, 0.9);
    const double farFullRich = 0.0875 * std::pow(1.225 / std::max(env.rho, 0.3), 0.50);
    double farSet = farFullRich * mixFactor * (pumpHigh ? 1.18 : 1.0);
    // at cranking speed the engine-driven pump makes almost no pressure: unless the high-speed
    // electric pump (FUEL PRIME) runs, the metering unit delivers only a fraction of the scheduled flow
    const double crankMeter = rpm < 500.0 ? lerp(pumpHigh ? 1.0 : 0.30, 1.0, clamp((rpm - 350.0) / 150.0, 0.0, 1.0)) : 1.0;
    double fuelMetered = farSet * s.airFlow * pressureFactor * crankMeter;

    // priming: injector nozzles spray into the intake ports when the electric pump runs
    if ((pumpHigh || pumpLow) && mixFactor > 0.2 && fpPsi > 2.0) {
        const double meter = 0.15 + 0.85 * th;
        const double primeFlow = (pumpHigh ? 0.80e-3 : 0.15e-3) * meter * mixFactor;
        if (rpm < 400.0) { s.wetFuel += primeFlow * dt; fuelUsed += primeFlow * dt; }
    }
    // cylinder temperature dependent vaporisation (cold engines need priming, hot ones flood easily)
    const double TcylC = s.cht - 273.15;
    const double vap = clamp(0.55 + 0.0115 * TcylC, 0.30, 1.0);
    // wet fuel is drawn in while cranking/running, and slowly evaporates/drains when stopped
    const double ingest = s.wetFuel * clamp(rpm / 250.0, 0.0, 6.0) * 0.30;
    s.wetFuel = std::max(0.0, s.wetFuel - (ingest + s.wetFuel * 0.004) * dt);
    s.wetFuel = std::min(s.wetFuel, 0.030);
    double fuelToCyl = fuelMetered + ingest;
    if (!supply && s.lineFuel <= 0.0) fuelToCyl = ingest;
    double phi = s.airFlow > 1e-5 ? (fuelToCyl / s.airFlow) / STOICH : 0.0;
    double phiVap = phi * (rpm < 600 ? vap : lerp(vap, 1.0, clamp((rpm - 600) / 400.0, 0.0, 1.0)));
    s.phi = phiVap;

    // ---------- ignition ----------
    const bool magL = !magLFail && (sw.ignition == IGN_L || sw.ignition == IGN_BOTH || sw.ignition == IGN_START);
    const bool magR = !magRFail && (sw.ignition == IGN_R || sw.ignition == IGN_BOTH);
    double spark = 0.0;
    if (magL && rpm > 50.0) spark += 0.5;   // left magneto has the impulse coupling
    if (magR && rpm > 160.0) spark += 0.5;
    const double sparkPower = spark >= 1.0 ? 1.0 : (spark > 0 ? 0.962 : 0.0);

    double comb = 0.0;
    if (!s.seized && !dead && sparkPower > 0.0 && phiVap > 0.58 && phiVap < 1.95) comb = powerFactor(phiVap) > 0.05 ? 1.0 : 0.0;
    // roughness near the flammability limits and on a single magneto
    double rough = 0.0;
    if (comb > 0) {
        rough = std::max(smoothstep(0.78, 0.62, phiVap), smoothstep(1.55, 1.85, phiVap));
        if (spark < 1.0) rough = std::max(rough, 0.15);
        if (this->rough) rough = std::max(rough, 0.45);
    }
    s.roughness = lag(s.roughness, rough, 0.3, dt);
    s.combustion = lag(s.combustion, comb * (1.0 - 0.35 * s.roughness), comb > s.combustion ? 0.04 : 0.10, dt);
    s.running = s.combustion > 0.5 && rpm > 350.0;

    // ---------- torque ----------
    const double charge = (s.map / 101325.0) * (288.15 / Tman);
    // the intercept comes from residual gas and exhaust back-pressure, which fall with ambient
    // pressure: this gives the usual full-throttle altitude lapse (~1.13 sigma - 0.13)
    const double X0eff = X0 * (pAmb / 101325.0);
    double Qind = QindRef * std::max(0.0, charge - X0eff) / (1.0 - X0) * (etaV / 0.88) * powerFactor(phiVap) * sparkPower * s.combustion;
    // misfire roughness: random-ish torque ripple
    if (s.roughness > 0.02) Qind *= 1.0 - s.roughness * 0.35 * (0.5 + 0.5 * std::sin(rpm * 0.37 + s.oilT));
    Qind *= (1.0 - 0.45 * s.damage);
    const double oilC = s.oilT - 273.15;
    const double visc = clamp(std::exp((80.0 - oilC) / 40.0), 0.6, 3.5);
    const double coldFactor = 1.0 + 0.30 * (visc - 1.0);
    double Qfr = (16.0 + 0.0055 * rpm + 5.0e-7 * rpm * rpm) * coldFactor * (1.0 + 2.0 * s.damage);
    if (rpm < 5.0) Qfr *= rpm / 5.0;   // static friction handled as a dead band
    const double Qpump = std::max(0.0, 1.02 * pAmb - s.map) * Vd / (4.0 * PI) * clamp(rpm / 100.0, 0.0, 1.0);
    s.torqueBrake = Qind - Qfr - Qpump;

    // ---------- starter ----------
    s.starterEngaged = (sw.ignition == IGN_START) && starterPowered;
    s.starterTorque = 0.0;
    if (s.starterEngaged && rpm < 480.0) s.starterTorque = 82.0 * (1.0 - rpm / 480.0) * clamp(busVolts / 12.0, 0.0, 1.1);

    // ---------- shaft dynamics ----------
    double Qnet = s.torqueBrake + s.starterTorque - propTorque;
    // Compression holds a stopped engine: below about 40 rpm, without starter or combustion, the shaft comes to rest and
    // stays there until the airflow (about 60 kt) or the starter overcomes the breakaway torque.
    const double Qbreak = 30.0;
    if (s.seized) { omega = std::max(0.0, omega - 200.0 * dt); }
    else if (rpm < 40.0 && s.starterTorque <= 0.0 && s.combustion < 0.1 && std::fabs(propTorque) < Qbreak) {
        omega = std::max(0.0, omega - (Qbreak + propTorque) / inertia * dt);
    } else {
        omega += Qnet / inertia * dt;
        if (omega < 0.0) omega = 0.0;
    }
    s.omega = omega;
    s.rpm = omega * 60.0 / (2.0 * PI);
    s.powerBrake = s.torqueBrake * omega;

    // ---------- fuel consumed ----------
    double burned = std::min(fuelMetered, s.airFlow * STOICH * 2.2);
    if (supply) fuelUsed += burned * dt;
    else s.lineFuel = std::max(0.0, s.lineFuel - burned * dt);
    s.fuelFlow = burned;

    // ---------- temperatures ----------
    const double fuelBurnt = std::min(fuelToCyl, s.airFlow * STOICH) * s.combustion;
    const double E = fuelBurnt * LHV;
    const double load = clamp(Qind / QindRef, 0.0, 1.2);
    double hc = phiVap >= 1.0 ? std::max(0.18, 0.30 - 0.18 * (phiVap - 1.0)) : 0.30 - 0.10 * (1.0 - phiVap);
    hc += 0.15 * (1.0 - load);
    const double Pfric = std::max(0.0, Qfr * omega);
    const double dpCool = 0.5 * env.rho * (sq(std::max(0.0, vCooling)) + 0.8 * std::max(0.0, sq(vSlip) - sq(std::max(0.0, vCooling)))) + 40.0;
    const double coolF = std::pow(dpCool / 1000.0, 0.25);
    const double hAc = hAcyl0 * coolF, hAo = hAoil0 * coolF + 5.0;
    s.cht += (E * hc + 0.2 * Pfric - hAc * (s.cht - Tamb)) / Ccyl * dt;
    s.oilT += (0.045 * E + 0.7 * Pfric + 0.04 * hAc * std::max(0.0, s.cht - s.oilT) - hAo * (s.oilT - Tamb)) / Coil * dt;
    double g = phiVap >= 1.0 ? 1.0 - 0.45 * (phiVap - 1.0) : 1.0 - 1.2 * sq(1.0 - phiVap);
    double egtTarget = (s.combustion > 0.1) ? Tman + 860.0 * clamp(g, 0.3, 1.0) * (0.78 + 0.22 * load) * s.combustion
                                            : std::max(Tamb, s.cht - 30.0);
    s.egt = lag(s.egt, egtTarget, s.combustion > 0.1 ? 0.6 : 8.0, dt);
    s.egtProbe = lag(s.egtProbe, s.egt, 3.5, dt);

    // ---------- oil pressure ----------
    const double relief = 62.0 + 10.0 * clamp(visc - 1.0, 0.0, 2.5);
    double opPsi = std::min(relief, 0.030 * s.rpm * visc);
    if (oilC > 125.0) opPsi *= clamp(1.0 - (oilC - 125.0) / 40.0, 0.2, 1.0);
    s.oilP = lag(s.oilP, opPsi * PSI, 0.4, dt);

    // ---------- abuse / damage ----------
    const double chtF = CtoF(s.cht - 273.15), oilF = CtoF(oilC);
    s.chtHotTime = chtF > 500.0 ? s.chtHotTime + dt : std::max(0.0, s.chtHotTime - dt);
    s.oilHotTime = oilF > 255.0 ? s.oilHotTime + dt : std::max(0.0, s.oilHotTime - dt);
    s.overspeedTime = s.rpm > 3050.0 ? s.overspeedTime + dt : std::max(0.0, s.overspeedTime - dt);
    if (s.chtHotTime > 90.0) s.damage += 0.004 * dt;
    if (s.oilHotTime > 240.0) s.damage += 0.003 * dt;
    if (s.overspeedTime > 20.0 || s.rpm > 3400.0) s.damage += 0.01 * dt;
    // detonation: high power, lean, hot
    if (load > 0.75 && phiVap < 1.02 && chtF > 440.0) s.damage += 0.002 * dt;
    if (s.damage >= 1.0) { s.damage = 1.0; s.seized = true; }
}

// ==========================================================================================
// Electrical system
// ==========================================================================================
void Electrical::step(double dt, const Switches& sw, double rpm, double loads, double avLoads, bool starterDemand) {
    const double Voc = 11.9 + 1.0 * clamp(soc, 0.0, 1.0);
    const double Rint = 0.016;
    // battery -> master relay (BAT switch) -> 50 A BATTERY breaker -> bus; generator -> 50 A GEN breaker -> bus
    const bool batOn = sw.bat && sw.cb[CB_BATTERY];
    // GEN CONTROL feeds the regulator and with it the generator's field: pulled = no output. The field is started from
    // the bus, so a generator that is off line cannot come back without the battery.
    // GEN and BAT are two rockers: with BAT off a running generator keeps feeding the bus, as when the BATTERY breaker is pulled.
    genOnline = sw.gen && sw.cb[CB_GEN] && sw.cb[CB_GEN_CONTROL] && !genFail && (batOn || genOnline) &&
                (rpm > 640.0 || (genOnline && rpm > 520.0));
    starterPowered = (batOn || genOnline) && sw.bat && sw.cb[CB_STARTER] && starterDemand;
    // the avionics relay is held in through the 2 A MASTER CONTROL breaker; the bus itself is fed by the 20 A MASTER breaker
    const bool avOn = sw.avionics && sw.cb[CB_AVIONICS] && sw.cb[CB_MASTER_CTRL];
    double load = loads + (avOn ? avLoads : 0.0) + (starterPowered ? 145.0 : 0.0);
    loadAmps = load;
    if (!batOn && !genOnline) {
        busVolts = 0.0; batteryAmps = 0.0; genAmps = 0.0;
    } else if (!batOn) {
        // generator alone (BAT off or BATTERY breaker pulled): nothing to charge and nothing to help out above 40 A
        batteryAmps = 0.0;
        genAmps = std::min(load, 40.0);
        busVolts = load > 40.0 ? 14.2 * 40.0 / load : 14.2;
        if (busVolts < 9.0) { genOnline = false; busVolts = 0.0; genAmps = 0.0; }
    } else if (genOnline) {
        const double Vreg = 14.2;
        double charge = clamp(220.0 * (1.0 - soc), 0.5, 25.0);     // tapers off as the battery fills: about 10 A after a start, 1 A when full
        double genOut = load + std::max(charge, 0.0);
        if (genOut > 40.0) {   // generator saturated - battery makes up the difference
            genOut = 40.0;
            double deficit = load - 40.0;
            if (deficit > 0) { batteryAmps = -deficit; busVolts = Voc - deficit * Rint; }
            else { batteryAmps = 40.0 - load; busVolts = Vreg; }
        } else {
            batteryAmps = std::max(charge, 0.0);
            busVolts = Vreg;
        }
        genAmps = genOut;
    } else {
        genAmps = 0.0;
        batteryAmps = -load;
        busVolts = std::max(0.0, Voc - load * Rint - (soc < 0.05 ? 6.0 : 0.0));
    }
    // battery charge bookkeeping
    if (batteryAmps < 0) soc -= (-batteryAmps) * dt / 3600.0 / capacityAh;
    else soc += batteryAmps * 0.9 * dt / 3600.0 / capacityAh;
    soc = clamp(soc, 0.0, 1.0);
    avVolts = avOn ? busVolts : 0.0;
}

// ==========================================================================================
// Air data
// ==========================================================================================
void Aircraft::updateAirData(double dt) {
    const Vec3 probe(0.10, -0.50, -2.0);   // pitot-static probe under the left wing
    const Vec3 vp = env.v_air + cross(env.omega, probe - cg);
    const double vAx = std::max(0.0, vp.x);
    const double M = vAx / env.a;
    // static port: frozen when blocked
    if (!fail.staticBlocked) air.frozenP = env.p;
    const double pStatic = air.frozenP;
    double ptot = env.p * std::pow(1.0 + 0.2 * M * M, 3.5);
    // pitot blocked (with drain hole open): total pressure bleeds to static -> airspeed decays to zero
    if (fail.pitotBlocked) air.frozenQc = lag(air.frozenQc, 0.0, 6.0, dt);
    else air.frozenQc = ptot - env.p;
    const double qc = std::max(0.0, env.p + air.frozenQc - pStatic);
    const double p0 = 101325.0, a0 = 340.294;
    double cas = a0 * std::sqrt(std::max(0.0, 5.0 * (std::pow(qc / p0 + 1.0, 2.0 / 7.0) - 1.0)));
    // AFM airspeed calibration: indicated reads ~10 kt low near the stall
    const double aW = strips[2].alpha / DEG + 0.5;
    double errKt = (10.0 - 2.0 * smoothstep(0.0, 0.4, flapPos) * (1.0 - smoothstep(0.4, 0.9, flapPos)))
                   * smoothstep(2.5, 13.5, aW);
    double ias = std::max(0.0, cas - errKt * KT * smoothstep(5.0, 20.0, cas / KT));
    air.cas = cas;
    air.ias = lag(air.ias, ias, 0.15, dt);
    air.tas = len(env.v_air);
    air.mach = air.tas / env.a;
    air.oatC = env.T - 273.15;
    air.tatC = air.oatC + 0.95 * sq(air.tas) / (2.0 * 1005.0);
    air.pressureAltFt = (1.0 - std::pow(pStatic / 101325.0, 0.190263)) * 145442.16;
    const double setPa = clamp(sw.baroInHg, 27.5, 31.5) * INHG;
    air.baroAltFt = (1.0 - std::pow(pStatic / setPa, 0.190263)) * 145442.16;
    const double setPa2 = clamp(sw.stbyBaroInHg, 27.5, 31.5) * INHG;
    double stby = (1.0 - std::pow(pStatic / setPa2, 0.190263)) * 145442.16;
    air.stbyAltFt = lag(air.stbyAltFt, stby, 0.4, dt);   // mechanical lag
    if (!air.init) { air.lastAlt = air.pressureAltFt; air.init = true; air.stbyAltFt = stby; }
    double vs = dt > 1e-4 ? (air.pressureAltFt - air.lastAlt) / dt * 60.0 : 0.0;
    air.lastAlt = air.pressureAltFt;        // (not the set altitude: turning the baro knob is no climb)
    air.vsFilt = lag(air.vsFilt, clamp(vs, -20000.0, 20000.0), 0.8, dt);
    air.vsFpm = air.vsFilt;
}

// ==========================================================================================
// Main step
// ==========================================================================================
double Aircraft::flapTarget() const {
    if (sw.flapSwitch <= 0) return 0.0;
    if (sw.flapSwitch == 1) return kFlapTODeg / kFlapMaxDeg;
    return 1.0;
}

void Aircraft::step(double dt) {
    if (dt <= 0.0) return;
    dt = std::min(dt, 0.05);
    simTime += dt;
    const bool busOK = elec.busVolts > 9.0;

    // ---------------- primary flight controls ----------------
    const double p = clamp(in.pitch, -1.0, 1.0), r = clamp(in.roll, -1.0, 1.0), y = clamp(in.yaw, -1.0, 1.0);
    elevatorDeg = p >= 0 ? -p * elevUpDeg : -p * elevDownDeg;
    aileronRDeg = r >= 0 ? -r * ailUpDeg : -r * ailDownDeg;
    aileronLDeg = r >= 0 ? r * ailDownDeg : r * ailUpDeg;
    rudderDeg = -y * rudderMaxDeg;
    if (wingGone[0] || wingGone[1]) { aileronLDeg *= 0.35; aileronRDeg *= 0.35; }      // the push rods end in the broken wing
    // fixed rigging tabs (bent at the factory so the aeroplane flies hands-off in cruise)

    // ---------------- electric flaps (5 A CB, ~10 s full travel) ----------------
    const bool flapPower = busOK && sw.cb[CB_FLAPS] && !fail.flapMotor && !flapJam;
    double ft = flapTarget();
    bool flapMoving = false;
    if (flapPower && std::fabs(ft - flapPos) > 1e-4) { flapPos = slew(flapPos, ft, 0.10, dt); flapMoving = true; }
    flapDeg = flapPos * kFlapMaxDeg;

    // starting in the air: trimmed for hands-off level flight at the speed the aircraft begins with (positions from test/maneuvers.cpp's simulation)
    if (trimToSpeed && air.cas > 25.0) {
        static const double kt[] = {60, 65, 70, 75, 80, 85, 90, 95, 100, 105, 110, 120, 130}, tp[] = {0.25, 0.137, 0.035, -0.066, -0.168, -0.254, -0.324, -0.387, -0.441, -0.488, -0.527, -0.590, -0.605};
        const double v = clamp(air.cas / KT, 60.0, 130.0);
        int k = 0; while (k < 11 && v > kt[k + 1]) ++k;
        trimPos = lerp(tp[k], tp[k + 1], (v - kt[k]) / (kt[k + 1] - kt[k]));
        trimToSpeed = false;
    }
    // ---------------- electric pitch trim ----------------
    bool trimMoving = false;
    const int trimCmd = fail.trimRunaway ? 1 : sw.trimSwitch;
    if (busOK && sw.cb[CB_TRIM] && trimCmd != 0) {
        trimPos = clamp(trimPos + trimCmd * dt / 7.0, -1.0, 1.0);
        trimMoving = true;
    }

    // ---------------- brakes ----------------
    double park = sw.parkingBrake ? 0.85 : 0.0;
    brakeL = std::max({clamp(in.brakeL, 0.0, 1.0), keyBrakes ? 0.9 : 0.0, park});
    brakeR = std::max({clamp(in.brakeR, 0.0, 1.0), keyBrakes ? 0.9 : 0.0, park});

    // ---------------- propeller + engine ----------------
    const Vec3 rHub = prop.hub - cg;
    const Vec3 vHub = env.v_air + cross(env.omega, rHub);
    double omegaShaft = engine.s.omega;
    PropResult pr = prop.evaluate(vHub, omegaShaft, env.rho, env.a, dt);
    const double A = PI * sq(prop.D / 2.0);
    const double Va = std::max(0.0, dot(vHub, prop.axis));
    const double vFar = Va + 2.0 * std::max(0.0, pr.vInduced);
    const double slipDV = std::max(0.0, vFar - Va);
    double swirl = 0.0;
    if (pr.torque > 0.0) swirl = clamp(pr.torque / (env.rho * A * std::max(vFar, 4.0) * 0.38 * prop.D / 2.0), 0.0, 14.0);

    engine.magLFail = fail.magL; engine.magRFail = fail.magR; engine.mechPumpFail = fail.mechPump;
    engine.rough = fail.roughEngine || prop.strike > 0.5;
    engine.dead = fail.engine;                    // planned failure: it stops, and will not start again
    elec.genFail = fail.generator;
    const bool pumpLow = busOK && sw.fuelPump && sw.cb[CB_FUEL_PUMP] && !fail.elecPump;
    const bool pumpHigh = busOK && sw.prime && sw.cb[CB_FUEL_PUMP] && !fail.elecPump;
    double fuelUsed = 0.0;
    const double usable = unlimitedFuel ? 50.0 : std::max(0.0, fuelKg - kFuelUnusableKg);
    // ---------------- prop strike: the disc reaches the ground (nose-over, collapsed nose gear, hard nose-low landing) ----
    double propDig = 0.0;
    if (!immortal && simTime > 2.0 && env.h_agl < 4.0) {
        const double clear = propClearance();
        if (clear < 0.0) {
            if (engine.s.rpm > 30.0) strikeProp();
            propDig = 1100.0 * clamp(-clear / 0.10, 0.25, 1.0) * clamp(engine.s.rpm / 60.0, 0.0, 1.0);   // blades digging in
        }
    }
    // imbalance of a bent propeller: the whole aeroplane shakes, and the needles with it
    if (prop.strike > 0.0 && engine.s.rpm > 60.0) {
        if (simTime > needleNext) {
            needleHold = 2.0 * double((noiseSeed = noiseSeed * 1103515245u + 12345u) >> 16 & 0x7fff) / 32767.0 - 1.0;
            needleNext = simTime + 0.12 + 0.35 * std::fabs(needleHold);
        }
        const double w = 0.30 * std::sin(19.0 * simTime) + 0.20 * std::sin(47.3 * simTime + 1.0) + 0.60 * needleHold;
        needleShake = lag(needleShake, clamp(w, -1.0, 1.0), 0.04, dt);
        tachError = needleShake * prop.strike * 380.0 * clamp(engine.s.rpm / 1400.0, 0.15, 1.0);
    } else { needleShake = lag(needleShake, 0.0, 0.2, dt); tachError = lag(tachError, 0.0, 0.2, dt); }

    // ---------------- ELT g-switch: a crash is a quick loss of forward speed (4.5 ft/s above 2.3 g), or a very hard blow ----
    if (simTime > 4.0) {
        const Vec3 up(std::sin(env.pitch), std::cos(env.pitch) * std::cos(env.roll), -std::cos(env.pitch) * std::sin(env.roll));
        const Vec3 felt = env.accel + up * G0;
        const double decel = -felt.x;
        gSwitchDv = decel > 2.3 * G0 ? gSwitchDv + decel * dt : std::max(0.0, gSwitchDv - 6.0 * dt);
        const bool closed = gSwitchDv > 1.37 || len(felt) > 9.0 * G0;
        if (closed && !gSwitchClosed) ++impactCount;
        gSwitchClosed = closed;
    }

    omegaShaft = engine.s.omega;      // a strike slows the shaft at once
    const double wear = engine.s.damage;
    engine.step(dt, env, in.throttle, sw, elec.busVolts, elec.starterPowered, pumpLow, pumpHigh, usable,
                pr.torque + propDig, prop.inertia, std::max(0.0, env.v_air.x), vFar, omegaShaft, fuelUsed);
    if (immortal) { engine.s.damage = wear; engine.s.seized = false; }      // "immortal": heat and overspeed do no harm
    if (!unlimitedFuel) {
        fuelUsed = std::min(fuelUsed, fuelKg);
        fuelKg -= fuelUsed;
    }
    lowFuel = (fuelKg - kFuelUnusableKg) < 3.0 * USG * AVGAS_KG_PER_L;
    propPhase = std::fmod(propPhase + engine.s.omega / (2.0 * PI) * dt, 1.0);
    if (engine.s.rpm > 300.0) hobbsHours += dt / 3600.0;
    tachHours += std::max(0.0, engine.s.rpm) / 2400.0 * dt / 3600.0;      // one hour at a cruise speed of 2400 rpm

    // ---------------- electrical loads (amps @ 14 V) ----------------
    double loads = 0.0;
    if (sw.cb[CB_PFD]) loads += 2.5;                     // GDU 620
    if (sw.cb[CB_AHRS]) loads += 0.9;                    // GRS 77 + GMU 44
    if (sw.cb[CB_ADC]) loads += 0.4;                     // GDC 74A
    if (sw.cb[CB_AH]) loads += 0.7;                      // standby horizon gyro
    if (sw.cb[CB_ENG_INST]) loads += 0.2;                // CHT gauge, ammeter
    if (sw.cb[CB_FUEL_PRESS]) loads += 0.2;              // fuel and oil pressure gauges
    if (sw.cb[CB_EGT]) loads += 0.2;                     // EGT and oil temperature gauges
    if (sw.cb[CB_FUEL_QTY]) loads += 0.1;                // fuel quantity gauge
    if (pumpHigh) loads += 4.5; else if (pumpLow) loads += 2.5;
    if (flapMoving) loads += 6.0;
    else if (flapJam && busOK && sw.cb[CB_FLAPS] && std::fabs(ft - flapPos) > 0.01) loads += 16.0;   // the motor pushes against a jam
    if (trimMoving) loads += 1.0;
    if (sw.nav && sw.cb[CB_NAV_LT]) loads += 2.8;
    if (sw.strobe && sw.cb[CB_STROBE]) loads += 2.4;
    if (sw.landing && sw.cb[CB_LAND_LT]) loads += 7.1;
    if (sw.taxi && sw.cb[CB_TAXI_LT]) loads += 5.0;
    if (sw.map && sw.cb[CB_TAXI_LT]) loads += 0.4;
    if (sw.cb[CB_INST_LT]) loads += 1.2 * sw.instLights;
    double avLoads = 0.0;
    if (sw.cb[CB_COM_NAV]) avLoads += 1.4;   // GNS 430W: GPS / NAV side and display
    if (sw.cb[CB_COM1]) avLoads += 0.6;      // GNS 430W: COM transceiver (receiving)
    if (sw.cb[CB_COM2]) avLoads += 0.4;      // SL40
    if (sw.cb[CB_TAS]) avLoads += 1.0;       // traffic processor
    if (sw.cb[CB_COOLING]) avLoads += 0.3;   // avionics cooling fan
    if (sw.cb[CB_XPDR]) avLoads += 1.6;      // GTX 330
    if (sw.cb[CB_AUDIO]) avLoads += 0.5;     // GMA 340
    elec.step(dt, sw, engine.s.rpm, loads, avLoads, sw.ignition == IGN_START);

    // ---------------- aerodynamics ----------------
    // downwash at the tail lags the wing by the tail transport time (alpha-dot damping)
    {
        const double AR = kSpan * kSpan / kWingArea;
        double hw = std::max(0.25, env.h_agl - 0.33);
        double hb = 16.0 * hw / kSpan;
        double ge = clamp(sq(hb) / (1.0 + sq(hb)), 0.05, 1.0);
        double target = downwashK * 2.0 * CLw_prev / (PI * AR) * (0.4 + 0.6 * ge);
        double V = std::max(len(env.v_air), 5.0);
        tailDownwash = lag(tailDownwash, target, 4.6 / V, dt);
    }
    Vec3 Fa, Ma;
    computeAero(Fa, Ma, slipDV, swirl);

    structure(dt);

    // propeller forces, engine torque reaction and gyroscopic coupling
    Vec3 Fp = pr.force;
    Vec3 Mp = cross(rHub, Fp) + pr.moment;
    Vec3 reaction = prop.axis * (-(engine.s.torqueBrake + engine.s.starterTorque));
    Vec3 H = prop.axis * (prop.inertia * engine.s.omega);
    Vec3 gyro = cross(H, env.omega);

    out.force = Fa + Fp;
    out.moment = Ma + Mp + reaction + gyro;

    // ---------------- wing bending ----------------
    // The tips rise about 9 cm at 1 g in flight. The wing is a spring with little damping (about 3.5 Hz), so gusts, touchdowns and
    // rough ground make it swing a little.
    {
        const double lift = out.force.y / (750.0 * G0), bump = clamp(env.accel.y / G0, -4.0, 4.0);
        const double want = clamp(0.225 * lift - 0.05 * bump, -0.5, 1.0), w0 = 2.0 * PI * 3.5;
        const int n = std::max(1, int(std::ceil(dt / 0.004)));
        for (int i = 0; i < n; ++i) {
            const double h = dt / n;
            wingFlexRate += (w0 * w0 * (want - wingFlex) - 2.0 * 0.12 * w0 * wingFlexRate) * h;
            wingFlex += wingFlexRate * h;
        }
        if (!std::isfinite(wingFlex) || std::fabs(wingFlex) > 1.5) { wingFlex = clamp(want, -0.5, 1.0); wingFlexRate = 0.0; }
    }

    // ---------------- derived indications ----------------
    const double Vm = len(env.v_air);
    alphaDeg = Vm > 1.0 ? std::atan2(-env.v_air.y, env.v_air.x) / DEG : 0.0;
    betaDeg = Vm > 1.0 ? std::asin(clamp(env.v_air.z / Vm, -1.0, 1.0)) / DEG : 0.0;
    // specific force for slip ball / g meter
    Vec3 f;
    if (env.h_agl > 2.5) f = out.force / std::max(mass, 300.0);
    else {
        Vec3 gB(-G0 * std::sin(env.pitch), -G0 * std::cos(env.pitch) * std::cos(env.roll), G0 * std::cos(env.pitch) * std::sin(env.roll));
        f = env.accel - gB;
    }
    gForce = lag(gForce, f.y / G0, 0.1, dt);
    nBody.x = lag(nBody.x, clamp(f.x / G0, -4.0, 4.0), 0.12, dt); nBody.y = lag(nBody.y, clamp(f.y / G0, -4.0, 8.0), 0.12, dt); nBody.z = lag(nBody.z, clamp(f.z / G0, -4.0, 4.0), 0.12, dt);
    slipBall = lag(slipBall, clamp(-f.z / G0 * 4.0, -1.0, 1.0), 0.25, dt);
    updateAirData(dt);
    strobePhase = std::fmod(simTime, 1.2) / 1.2;
}

// ==========================================================================================
// Start states, damage
// ==========================================================================================
void Aircraft::coldStart() {
    engine.coldStart(env.T);
    prop.vi = 0.0;
    flapPos = 0.0; trimPos = 0.0;
    elec.soc = 0.95;
    tailDownwash = 0.0; CLw_prev = 0.3; CLh_prev = 0.0; CLv_prev = 0.0;
}

void Aircraft::hotStart(bool inAir) {
    engine.hotStart(env.T, inAir ? 2450.0 : 1000.0);
    elec.soc = 0.98;
    flapPos = 0.0;
    trimPos = inAir ? -0.39 : 0.30;  // ground: take-off trim mark; in the air: about 95 kt, then set for the real speed below
    trimToSpeed = inAir;
    prop.vi = inAir ? 4.0 : 8.0;
}

double Aircraft::propClearance() const {
    const Vec3 up(std::sin(env.pitch), std::cos(env.pitch) * std::cos(env.roll), -std::cos(env.pitch) * std::sin(env.roll));
    const Vec3 hub(kPropX - cg.x, kPropY - cg.y, -cg.z);
    const double n = dot(prop.axis, up);
    return env.h_agl + dot(hub, up) - kPropR * std::sqrt(std::max(0.0, 1.0 - n * n));
}

void Aircraft::breakWing(int side) {
    if (immortal || wingGone[side]) return;
    wingGone[side] = true; breakAge[side] = 0.0; ++crackCount;
    for (int i = 0; i < nWingStrips; ++i)
        if (strips[i].side == (side ? 1 : -1)) {
            const double z = std::fabs(strips[i].pos.z);
            if (z > 2.85) strips[i].integrity = 0.0; else if (z > 1.3) strips[i].integrity = std::min(strips[i].integrity, 0.75);   // torn skin next to the break
        }
}

void Aircraft::matchDamage() {
    for (int k = 0; k < 2; ++k)
        for (int i = 0; i < nWingStrips; ++i)
            if (strips[i].side == (k ? 1 : -1) && std::fabs(strips[i].pos.z) > 2.85 && wingGone[k] != (strips[i].integrity == 0.0)) strips[i].integrity = wingGone[k] ? 0.0 : 1.0;
}

void Aircraft::structure(double dt) {
    for (int k = 0; k < 2; ++k) if (wingGone[k]) breakAge[k] = std::min(breakAge[k] + dt, 60.0);
    // bending moment of each wing from its lift; one g of level flight at 800 kg is half the weight at 2.26 m from the centre line
    for (int k = 0; k < 2; ++k) wingLoad[k] = lag(wingLoad[k], bend_[k] / (0.5 * 800.0 * G0 * kLiftArm), 0.04, dt);
    const double kias = air.cas / KT;
    flutter = lag(flutter, smoothstep(168.0, 186.0, kias), 0.3, dt);
    if (flutter > 0.02) buffet = std::max(buffet, 0.9 * flutter);
    if (structHold) return;
    if (immortal || simTime < 3.0) { overT = flutterT = flapT = 0.0; return; }
    // over the limit load (4.4 g) cracks grow, and with them the wing breaks below its ultimate load (6.6 g)
    double worst = 0.0; int side = stallAsym > 0 ? 1 : 0;
    for (int k = 0; k < 2; ++k) if (!wingGone[k]) {
        const double n = wingLoad[k], r = n >= 0 ? n / 4.4 : -n / 2.2;
        if (r > worst + 0.01) { worst = r; side = k; }
    }
    if (worst > 1.0) strain = std::min(1.0, strain + sq((worst - 1.0) / 0.5) * dt / 1.5);
    overT = worst > 1.5 - 0.35 * strain ? overT + dt : 0.0;
    if (overT > 0.05) { breakWing(side); overT = 0.0; strain = 1.0; }
    // beyond VNE the wings and ailerons start to flutter; from about 1.1 VNE it tears them apart within seconds
    flutterT = kias > 176.0 ? flutterT + dt * clamp((kias - 176.0) / 8.0, 0.0, 3.0) : std::max(0.0, flutterT - 0.2 * dt);
    if (flutterT > 2.0) { flutterT = 0.0; breakWing(wingGone[side] ? 1 - side : side); }
    // flaps: too fast for the position they are in, or too much g with them out
    if (flapPos > 0.04 && !(flapGone[0] && flapGone[1])) {
        const double vfe = flapPos <= 0.334 ? 100.0 : lerp(100.0, 78.0, clamp((flapPos - 0.334) / 0.666, 0.0, 1.0));
        const double over = std::max(kias / vfe - 1.0, 0.25 * (std::max(wingLoad[0], wingLoad[1]) / 2.0 - 1.15));
        flapT = over > 0.15 ? flapT + dt * (over - 0.15) / 0.10 : std::max(0.0, flapT - 0.1 * dt);
        if (flapT > 1.5 && !flapJam) { flapJam = true; ++crackCount; }
        if (over > 0.50 && flapT > 3.0) { const int k = flapGone[side] ? 1 - side : side; flapGone[k] = true; flapJam = true; ++crackCount; flapT = 1.6; }
    } else flapT = 0.0;
}

void Aircraft::strikeProp(double extra) {
    if (immortal) return;
    // the faster it turns, the worse it bends; a stopped propeller only gets a kink
    const double sev = clamp(0.30 + 0.70 * engine.s.rpm / 2300.0 + extra, 0.30, 1.0);
    if (sev > prop.strike) {
        engine.s.damage = std::max(engine.s.damage, 0.20 * sev);     // sudden stoppage
        engine.s.omega *= 1.0 - 0.5 * (sev - prop.strike);
        prop.strike = sev;
    }
}

void Aircraft::onDamage(int element, double integrity) {
    integrity = clamp(integrity, 0.0, 1.0);
    // DCS reports the propeller cells when the blades touch anything (ground, building, tree, other aircraft)
    if (element == DMG_ROTOR || (element >= DMG_BLADE_FIRST && element <= DMG_BLADE_LAST)) {
        if (integrity < 0.999) strikeProp(0.3 * (1.0 - integrity));
        return;
    }
    // flying nose first into something takes the propeller with it (bullets don't: they don't stop the aeroplane)
    if ((element == DMG_NOSE || element == DMG_ENGINE) && integrity < 0.98 && env.accel.x < -2.0 * G0) strikeProp(0.3);
    for (int i = 0; i < nStrips; ++i)
        if (strips[i].damageCell == element) strips[i].integrity = std::min(strips[i].integrity, std::max(0.05, integrity));
    if (integrity < 0.03) {                       // shot or knocked off
        if (element == DMG_WING_L_OUT || element == DMG_WING_L_CENTER || element == DMG_WING_L_IN) breakWing(0);
        if (element == DMG_WING_R_OUT || element == DMG_WING_R_CENTER || element == DMG_WING_R_IN) breakWing(1);
    }
    if (element == DMG_ENGINE) engine.s.damage = std::max(engine.s.damage, 1.0 - integrity);
    if (element == DMG_FLAP_L || element == DMG_FLAP_R || element == DMG_AILERON_L || element == DMG_AILERON_R) {
        for (int i = 0; i < nWingStrips; ++i) {
            Strip& s = strips[i];
            bool left = s.side < 0;
            if ((element == DMG_FLAP_L && left && s.ctrl == CTRL_FLAP) || (element == DMG_FLAP_R && !left && s.ctrl == CTRL_FLAP) ||
                (element == DMG_AILERON_L && s.ctrl == CTRL_AILERON_L) || (element == DMG_AILERON_R && s.ctrl == CTRL_AILERON_R))
                s.integrity = std::min(s.integrity, std::max(0.4, integrity));
        }
    }
}

void Aircraft::setFailure(const std::string& id, bool on) {
    if (id == "ENGINE_FAILURE") fail.engine = on;
    else if (id == "ENGINE_ROUGH") fail.roughEngine = on;
    else if (id == "MAGNETO_L") fail.magL = on;
    else if (id == "MAGNETO_R") fail.magR = on;
    else if (id == "FUEL_PUMP_ENGINE") fail.mechPump = on;
    else if (id == "FUEL_PUMP_ELECTRIC") fail.elecPump = on;
    else if (id == "GENERATOR") fail.generator = on;
    else if (id == "FLAP_MOTOR") fail.flapMotor = on;
    else if (id == "TRIM_RUNAWAY") fail.trimRunaway = on;
    else if (id == "PITOT_BLOCKED") fail.pitotBlocked = on;
    else if (id == "STATIC_BLOCKED") fail.staticBlocked = on;
    else if (id == "AHRS") fail.ahrs = on;
    else if (id == "ADC") fail.adc = on;
}

void Aircraft::repair() {
    fail = Failures();
    for (int i = 0; i < nStrips; ++i) strips[i].integrity = 1.0;
    engine.s.damage = 0.0; engine.s.seized = false;
    prop.integrity = 1.0;
    prop.strike = 0.0;
    tachError = needleShake = 0.0;
    canopyGone = false;
    for (int k = 0; k < 2; ++k) { wingGone[k] = flapGone[k] = false; breakAge[k] = 0.0; }
    flapJam = false; strain = overT = flutterT = flapT = 0.0;
}

} // namespace da20
