// Flies the training missions (.miz) without DCS: the real flight model, the mission's own triggers and lesson script, and a simple student pilot (tools/mission_test.lua).
// Build and run: make lessontest      (needs liblua5.1-0-dev, unzip)
#include "../src/fm_core.h"
#include <lua5.1/lua.hpp>
#include <cstdio>
#include <cstring>
#define main maneuvers_main
#include "maneuvers.cpp"
#undef main
static const double ALIGN_K = 0.10, ALIGN_D = 0.06;
static Sim* m = nullptr; static Pilot* pl = nullptr;
static double N, E, gnd = 0, vN = 0, vE = 0; static bool ground = false;
static double WN = 0, WE = 0;             // the wind blows towards this (m/s)
static int l_wind(lua_State* L) { WN = lua_tonumber(L, 1); WE = lua_tonumber(L, 2); return 0; }
static int l_start(lua_State* L) {      // north, east, altitude m, ground m, true heading, kcas, flaps, engine running
    delete m; delete pl; m = new Sim; pl = new Pilot; N = lua_tonumber(L, 1); E = lua_tonumber(L, 2); const double alt = lua_tonumber(L, 3); gnd = lua_tonumber(L, 4);
    m->start(alt / FT, std::max(0.5, lua_tonumber(L, 6)), lua_tonumber(L, 7)); m->s.ps = lua_tonumber(L, 5) * DEG; ground = alt - gnd < 1.0;
    if (ground) { m->s.alt = gnd + 0.90; m->s.th = 0.5 * DEG; m->s.v = Vec3(0.01, 0, 0); }
    m->groundAlt = gnd;
    if (!lua_toboolean(L, 8)) { m->ac = Aircraft(); m->ac.mass = m->mass; m->ac.unlimitedFuel = true; }
    return 0;
}
static double fld(lua_State* L, const char* k, double d) { lua_getfield(L, 1, k); const double v = lua_isnumber(L, -1) ? lua_tonumber(L, -1) : (lua_isboolean(L, -1) ? lua_toboolean(L, -1) : d); lua_pop(L, 1); return v; }
static int l_step(lua_State* L) {       // controls; flies 0.1 s
    static int lastMode = -1; static double lastVal = 0;
    const int mode = int(fld(L, "mode", 0)); const double val = fld(L, "val", 0), bank = fld(L, "bank", 0), thr = fld(L, "thr", 0);
    if (mode != lastMode) { pl->iV = pl->iTh = 0; pl->thCmd = 1e9; lastMode = mode; } (void)lastVal;
    auto& a = m->ac; auto& sw = a.sw;
    sw.bat = fld(L, "bat", 1) > 0; sw.gen = fld(L, "gen", 1) > 0; sw.avionics = fld(L, "av", 1) > 0; sw.fuelPump = fld(L, "pump", 1) > 0; sw.prime = fld(L, "prime", 0) > 0;
    sw.ignition = int(fld(L, "ign", 3)); sw.mixture = fld(L, "mix", 1); sw.flapSwitch = int(fld(L, "flap", 0));
    const double hcmd = fld(L, "steer", 0), brake = fld(L, "brake", 0);
    for (int i = 0; i < 20; ++i) {
        a.in.throttle = thr; ground = m->s.alt < gnd + 0.901;
        if (ground && a.in.throttle < 2 && !(m->vs > 0.3)) { a.in.pitch = mode == 1 ? 0.0 : fld(L, "stick", 0); a.in.roll = 0; a.in.yaw = 0.1; }
        else {
            a.in.roll = pl->bank(*m, bank); a.in.yaw = pl->ball(*m);
            if (mode == 1) a.in.pitch = pl->spdHold(*m, val, 0.1);
            else if (mode == 2) a.in.pitch = pl->vsHold(*m, val, 0.05);
            else if (mode == 3) a.in.pitch = pl->attHold(*m, val, 0.1);
            else if (mode == 5) a.in.pitch = clampd(0.15 + 0.3 * (3.0 - m->nz), -0.2, 0.6);      // 3 g pull-out
            { const double al = fld(L, "align", -1); if (al >= 0) { double e = std::fmod(al * DEG - m->s.ps, 2 * PI); if (e > PI) e -= 2 * PI; if (e < -PI) e += 2 * PI; a.in.yaw = clampd(ALIGN_K * e / DEG - ALIGN_D * m->rateDeg(1), -1, 1); } }
            if (mode < 1 || mode > 5 || mode == 4) { a.in.pitch = fld(L, "stick", 0); if (mode == 4) { a.in.roll = fld(L, "ail", 0); a.in.yaw = fld(L, "rud", 0); } }
        }
        m->step();
        auto& s = m->s;
        // world velocity (north, east)
        const double cp = std::cos(s.ps), sp = std::sin(s.ps), ct = std::cos(s.th), st = std::sin(s.th), cf = std::cos(s.ph), sf = std::sin(s.ph);
        const double u = s.v.x, v = s.v.z, w = -s.v.y;
        vN = u * ct * cp + v * (sf * st * cp - cf * sp) + w * (cf * st * cp + sf * sp);
        vE = u * ct * sp + v * (sf * st * sp + cf * cp) + w * (cf * st * sp - sf * cp);
        if (s.alt >= gnd + 0.901) { vN += WN; vE += WE; }              // (rolling: no drift across the wheels)
        N += vN * 0.005; E += vE * 0.005;
        if (s.alt < gnd + 0.90) {
            const double W = m->mass * G0 - a.out.force.y * std::cos(s.th), mu = 0.03 + 0.35 * brake;
            if (W > 0) { const double d = mu * W / m->mass * 0.005; s.v.x = s.v.x > d ? s.v.x - d : 0.0; }
            s.alt = gnd + 0.90; s.ph = 0; s.w.x = s.w.y = 0; s.v.z = 0; s.ps += hcmd * DEG * 0.005;
            if (s.th < 0.5 * DEG) { s.th = 0.5 * DEG; s.w.z = std::max(0.0, s.w.z); }
            const double vsb = s.v.x * std::sin(s.th) + s.v.y * std::cos(s.th); s.v.y -= vsb / std::cos(s.th);
        }
    }
    return 0;
}
static int l_get(lua_State* L) {
    lua_newtable(L); auto& s = m->s; auto& e = m->ac.engine.s;
    auto p = [&](const char* k, double v) { lua_pushnumber(L, v); lua_setfield(L, -2, k); };
    p("n", N); p("e", E); p("alt", s.alt); p("vn", vN); p("ve", vE); p("vu", s.alt <= gnd + 0.9001 ? 0 : m->vs); p("th", s.th); p("ph", s.ph); p("ps", s.ps); p("ias", m->ias); p("cas", m->cas);
    p("rpm", e.rpm); p("running", e.running); p("oil", e.oilP / 6894.76); p("flap", m->ac.flapPos); p("horn", m->ac.stallHorn); p("air", s.alt > gnd + 0.92); p("aoa", m->ac.alphaDeg);
    return 1;
}
int main(int argc, char** v) {
    lua_State* L = luaL_newstate(); luaL_openlibs(L);
    lua_register(L, "sim_start", l_start); lua_register(L, "sim_step", l_step); lua_register(L, "sim_get", l_get); lua_register(L, "sim_wind", l_wind);
    lua_newtable(L); for (int i = 1; i < argc; ++i) { lua_pushstring(L, v[i]); lua_rawseti(L, -2, i); } lua_setglobal(L, "arg");
    if (luaL_dofile(L, "../tools/mission_test.lua")) { std::printf("%s\n", lua_tostring(L, -1)); return 1; }
    return 0;
}
