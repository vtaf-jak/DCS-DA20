// Torture test: flight model DLL code + every cockpit script, random operation of every control, faster than real time.
// usage: soak <mod folder> <seed> <minutes> <GROUND_COLD|GROUND_HOT|AIR_HOT>
//        soak <mod folder> auto: automatic start and shutdown, standing on the ground
#include "../src/crew_link.h"
#include <lua5.1/lua.hpp>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <map>
#include <memory>
#include <random>
#include <set>
#include <string>
#include <vector>
// "nan", "inf" as a printed number, not as a part of a word
static bool nanText(const std::string& s) {
    for (const char* w : {"nan", "inf", "-1.#"})
        for (size_t k = s.find(w); k != std::string::npos; k = s.find(w, k + 1)) {
            const size_t e = k + std::strlen(w);
            if (w[0] == '-' || !((k > 0 && std::isalpha((unsigned char)s[k - 1])) || (e < s.size() && std::isalpha((unsigned char)s[e])))) return true;
        }
    return false;
}
extern "C" {
void ed_fm_simulate(double); void ed_fm_set_command(int, float); void ed_fm_set_draw_args_v2(float*, size_t); void ed_fm_hot_start_in_air(); void ed_fm_hot_start(); void ed_fm_cold_start();
void ed_fm_set_plugin_data_install_path(const char*); void ed_fm_set_internal_fuel(double); void ed_fm_release(); void ed_fm_on_planned_failure(const char*); void ed_fm_repair();
void ed_fm_set_atmosphere(double, double, double, double, double, double, double, double);
void ed_fm_set_current_mass_state(double, double, double, double, double, double, double);
void ed_fm_set_current_state(double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double);
void ed_fm_set_current_state_body_axis(double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double);
void ed_fm_set_surface(double, double, unsigned, double, double, double);
void ed_fm_add_local_force(double&, double&, double&, double&, double&, double&); void ed_fm_add_local_moment(double&, double&, double&);
}
struct Val { bool text = false; double n = 0; std::string s; };
static std::map<std::string, std::unique_ptr<Val>> g_par;
static std::set<std::string> g_bad;
static double T = 0;
static void bad(const std::string& s) { if (g_bad.insert(s).second) std::printf("  t %.1f  %s\n", T, s.c_str()); }
static Val* par(const char* n) { auto& p = g_par[n]; if (!p) p.reset(new Val); return p.get(); }
static std::string nameOf(void* h) { for (auto& e : g_par) if (e.second.get() == h) return e.first; return "?"; }
da20::ParamApi g_testApi = {
    [](const char* n) -> void* { return par(n); },
    [](void* h, double v) { auto* p = (Val*)h; p->text = false; p->n = v; if (!std::isfinite(v)) bad("not a number from the flight model: " + nameOf(h)); },
    [](void* h, const char* s) { auto* p = (Val*)h; p->text = true; p->s = s; },
    [](const void* h, double& v, bool) { auto* p = (const Val*)h; if (p->text) return false; v = p->n; return true; },
    [](const void* h, char* b, unsigned n) { auto* p = (const Val*)h; std::snprintf(b, n, "%s", p->s.c_str()); return true; } };
struct Dev { std::string name; lua_State* L; double dt, next; std::vector<int> cmds; };
static std::vector<Dev> D;
static std::map<int, std::string> cmdName;
static std::mt19937 R;
static double U(double a, double b) { return a + (b - a) * (R() / 4294967296.0); }
static double px, py = 300, pz, vx, vy, vz, pit, rol, hdg = 1;
static std::string last;
static void call(Dev& d, const char* f, int c, double v, int args) {
    lua_getglobal(d.L, f); if (!lua_isfunction(d.L, -1)) { lua_pop(d.L, 1); return; }
    if (args) { lua_pushinteger(d.L, c); lua_pushnumber(d.L, v); }
    if (lua_pcall(d.L, args, 0, 0)) { std::string e = lua_tostring(d.L, -1); lua_pop(d.L, 1); bad("SCRIPT ERROR " + d.name + "." + f + ": " + e + "   (last: " + last + ")"); }
}
static bool AUTO = false;
int main(int ac, char** v) {
    static char a3[] = "5", a4[] = "GROUND_COLD", a2[] = "1"; static char* w[5];
    if (ac > 2 && !std::strcmp(v[2], "auto")) { AUTO = true; w[1] = v[1]; w[2] = a2; w[3] = a3; w[4] = a4; v = w; }
    const std::string mod = v[1]; R.seed(std::atoi(v[2])); const double END = 60 * std::atof(v[3]); const std::string birth = v[4];
    std::printf("seed %s, %s min, %s\n", v[2], v[3], v[4]);
    px = -50000; pz = 600000;
    if (birth == "GROUND_COLD") ed_fm_cold_start(); else if (birth == "GROUND_HOT") ed_fm_hot_start(); else ed_fm_hot_start_in_air();
    ed_fm_set_internal_fuel(U(5, 66));
    for (const char* n : {"elec", "engine_ctrl", "flight_ctrl", "g500", "stby", "gns430", "audio_panel", "xpdr", "sounds", "clock", "sl40", "elt", "autostart"}) {
        lua_State* L = luaL_newstate(); luaL_openlibs(L);
        lua_pushstring(L, (mod + "/Cockpit/Scripts/").c_str()); lua_setglobal(L, "SCRIPTS"); lua_pushboolean(L, AUTO); lua_setglobal(L, "ECHO");
        lua_pushstring(L, birth.c_str()); lua_setglobal(L, "BIRTH");
        lua_register(L, "h_get", [](lua_State* L) { Val* p = par(lua_tostring(L, 1)); if (p->text) lua_pushstring(L, p->s.c_str()); else lua_pushnumber(L, p->n); return 1; });
        lua_register(L, "h_set", [](lua_State* L) {
            const char* n = lua_tostring(L, 1); Val* p = par(n);
            if (lua_type(L, 2) == LUA_TSTRING) { p->text = true; p->s = lua_tostring(L, 2); if (nanText(p->s)) bad(std::string("text shows not-a-number: ") + n + " = " + p->s); }
            else if (lua_isnumber(L, 2)) { p->text = false; p->n = lua_tonumber(L, 2); if (!std::isfinite(p->n)) bad(std::string("not a number: ") + n); }
            else return luaL_error(L, "bad value for %s", n);
            return 0; });
        lua_register(L, "h_click", [](lua_State*) { return 0; });
        lua_register(L, "h_dispatch", [](lua_State* L) { ed_fm_set_command(int(lua_tointeger(L, 1)), float(lua_tonumber(L, 2))); return 0; });
        lua_register(L, "h_time", [](lua_State* L) { lua_pushnumber(L, T); return 1; });
        lua_register(L, "h_seat", [](lua_State* L) { lua_pushnumber(L, 0); return 1; });
        lua_register(L, "h_say", [](lua_State* L) { if (AUTO) std::printf("  %6.1f  %s\n", T, lua_tostring(L, 1)); return 0; });
        lua_register(L, "h_state", [](lua_State* L) { for (double x : {pit, rol, hdg, px, py, pz, vx, vy, vz}) lua_pushnumber(L, x); return 9; });
        if (luaL_dofile(L, "test/crew_prelude.lua") || luaL_dostring(L,
            "LockOn_Options.init_conditions.birth_place = BIRTH\n"
            "get_base_data = function() return { getPitch = function() return (h_state()) end, getRoll = function() return (select(2, h_state())) end,"
            " getHeading = function() return (-select(3, h_state())) % (2 * math.pi) end, getTrueHeading = function() return (select(3, h_state())) end,"
            " getMagneticHeading = function() return (select(3, h_state()) - 0.1) % (2 * math.pi) end,"
            " getSelfCoordinates = function() local _, _, _, x, y, z = h_state(); return x, y, z end,"
            " getSelfVelocity = function() return select(7, h_state()) end } end"))
            { std::printf("prelude: %s\n", lua_tostring(L, -1)); return 2; }
        if (luaL_dofile(L, (mod + "/Cockpit/Scripts/Systems/" + n + ".lua").c_str())) { std::printf("%s: %s\n", n, lua_tostring(L, -1)); return 2; }
        lua_getglobal(L, "DEVICE_DT"); Dev d{n, L, lua_tonumber(L, -1), 0, {}}; lua_pop(L, 1);
        lua_getglobal(L, "device_commands"); lua_pushnil(L);
        while (lua_next(L, -2)) { const int c = int(lua_tointeger(L, -1)); const std::string nm = lua_tostring(L, -2); lua_pop(L, 1); cmdName[c] = nm;
            lua_getglobal(L, "h_listens"); lua_pushinteger(L, c); lua_call(L, 1, 1); if (lua_toboolean(L, -1) && nm.compare(0, 4, "tfc_")) d.cmds.push_back(c); lua_pop(L, 1); }
        lua_pop(L, 1); D.push_back(d);
    }
    for (auto& d : D) call(d, "post_initialize", 0, 0, 0);
    const double SHOT = std::getenv("SHOT") ? std::atof(std::getenv("SHOT")) : 0; double nextShot = SHOT; int shotN = 0;
    double nextCmd = 2, nextFlight = 0, tPit = 0, tRol = 0, tSpd = 45, tVs = 0, spd = birth == "AIR_HOT" ? 45 : 0, tl = 0, nextCb = 60; float data[500] = {0};
    std::vector<std::pair<double, std::pair<int, int>>> release;     // when, device, command
    const char* FAIL[] = {"ENGINE_ROUGH", "MAGNETO_L", "GENERATOR", "FLAP_MOTOR", "PITOT_BLOCKED", "STATIC_BLOCKED", "AHRS", "ADC", "ENGINE_FAILURE"};
    std::map<int, bool> cb;
    while (T < END) {
        const double dt = 0.01;
        if (AUTO) {
            pit = rol = 0; spd = tSpd = tVs = vy = 0; py = 0.87; nextFlight = 1e9; nextCmd = 1e9; tPit = tRol = 0;
            static int stage = 0; Dev& d = D.back(); auto G = [](const char* n) { return par(n)->n; }; auto CMD = [&](const char* n) { for (auto& e : cmdName) if (e.second == n) call(d, "SetCommand", e.first, 1, 2); };
            auto show = [&] { std::printf("  %6.1f  rpm %.0f thr %.2f bat %g gen %g av %g pump %g prime %g mix %g ign %g flap %.2f trim %.2f park %g com1 %g com2 %g xpdr %g strobe %g oil %.0f\n", T, G("DA20_RPM"), G("DA20_THROTTLE_POS"), G("DA20_SW_BAT"), G("DA20_SW_GEN"), G("DA20_SW_AVMASTER"), G("DA20_SW_FUELPUMP"), G("DA20_SW_PRIME"), G("DA20_MIXTURE"), G("DA20_IGNITION"), G("DA20_FLAP_POS"), G("DA20_TRIM_POS"), G("DA20_PARK_BRAKE"), G("DA20_COM1_PWR"), G("DA20_COM2_PWR"), G("DA20_XPDR_ACTIVE"), G("DA20_SW_STROBE"), G("DA20_OIL_P_PSI")); };
            if (stage == 0 && T > 3) { stage = 1; CMD("auto_start"); }
            if (stage == 1 && T > 140) { stage = 2; show();
                if (!(G("DA20_RPM") > 800 && G("DA20_RPM") < 1300 && G("DA20_COM1_PWR") > 0 && G("DA20_COM2_PWR") > 0 && G("DA20_XPDR_ACTIVE") > 0 && G("DA20_SW_PRIME") == 0 && G("DA20_IGNITION") == 3 && std::fabs(G("DA20_TRIM_POS") - 0.3) < 0.07)) bad("automatic start did not do its job");
                CMD("auto_stop"); }
            if (stage == 2 && T > 185) { stage = 3; show(); if (G("DA20_RPM") > 5 || G("DA20_SW_BAT") || G("DA20_SW_AVMASTER") || G("DA20_IGNITION") || G("DA20_MIXTURE") > 0.01 || G("DA20_SW_STROBE")) bad("automatic shutdown did not do its job");
                CMD("auto_start"); }
            if (stage == 3 && T > 192) { stage = 4; CMD("auto_start"); }                    // pressed again: stops
            if (stage == 4 && T > 200) { show(); if (G("DA20_SW_PRIME") || G("DA20_IGNITION") == 4) bad("something stays on after stopping it"); break; }
        }
        if (T > nextFlight) { nextFlight = T + U(5, 40); tPit = U(-0.4, 0.5); tRol = R() % 6 == 0 ? U(-3.1, 3.1) : U(-0.7, 0.7); tSpd = R() % 5 == 0 ? U(0, 12) : U(25, 75); tVs = U(-12, 6); }
        pit += (tPit - pit) * dt * 0.5; rol += (tRol - rol) * dt * 0.5; spd += (tSpd - spd) * dt * 0.2; hdg = std::fmod(hdg + 0.15 * std::sin(rol) * dt + 6.28318530718, 6.28318530718);
        vx = spd * std::cos(hdg); vz = spd * std::sin(hdg); vy = tVs; px += vx * dt * 5; pz += vz * dt * 5; py = std::min(4500.0, std::max(spd < 15 ? 0.87 : -20.0, py + vy * dt));
        const double Tk = 288.15 - 0.0065 * py, p = 101325 * std::pow(1 - 0.0065 * py / 288.15, 5.2559);
        ed_fm_set_atmosphere(py, Tk, 340, p / 287.05 / Tk, p, 0, 0, 0); ed_fm_set_current_mass_state(720, 0, 0, 0, 1, 1, 1); ed_fm_set_surface(std::min(0.0, py - 1), 0, 1, 0, 1, 0);
        ed_fm_set_current_state(0, 0, 0, vx, vy, vz, px, py, pz, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1);
        ed_fm_set_current_state_body_axis(AUTO ? 0 : U(-1, 1), AUTO ? 0 : U(-1, 1), 0, spd, -spd * 0.05, spd * U(-0.02, 0.02), 0, 0, 0, 0, 0, 0, 0, 0, 0, hdg, pit, rol, 0.05, 0);
        ed_fm_simulate(dt); ed_fm_set_draw_args_v2(data, 500);
        for (int i = 0; i < 500; ++i) if (!std::isfinite(data[i])) bad("outside argument " + std::to_string(i) + " not a number");
        double f[6], m[3]; ed_fm_add_local_force(f[0], f[1], f[2], f[3], f[4], f[5]); ed_fm_add_local_moment(m[0], m[1], m[2]);
        if (!std::isfinite(f[0] + f[1] + f[2] + m[0] + m[1] + m[2])) bad("force or moment not a number");
        T += dt;
        if (SHOT > 0 && T >= nextShot) {        // cockpit parameters for tools/page_render.py
            nextShot += SHOT; char fn[200]; std::snprintf(fn, sizeof fn, "%s/shot_%s_%02d.json", std::getenv("SHOTDIR"), v[2], shotN++);
            if (FILE* f = std::fopen(fn, "w")) { std::fputs("{", f); bool first = true; for (auto& e : g_par) { std::fprintf(f, "%s\"%s\": ", first ? "" : ",\n", e.first.c_str()); first = false;
                if (!e.second->text) std::fprintf(f, "%.10g", e.second->n); else { std::fputc('"', f); for (char c : e.second->s) { if (c == '"' || c == '\\') std::fputc('\\', f); std::fputc(c, f); } std::fputc('"', f); } } std::fputs("}", f); std::fclose(f); }
        }
        for (; tl < T; tl += 0.01) for (auto& d : D) if (tl >= d.next) { d.next += d.dt; call(d, "update", 0, 0, 0); }
        for (size_t i = 0; i < release.size();) if (T >= release[i].first) { call(D[release[i].second.first], "SetCommand", release[i].second.second, 0, 2); release.erase(release.begin() + i); } else ++i;
        if (T > nextCmd) {
            nextCmd = T + U(0.02, 0.5);
            const int di = int(R() % D.size()); auto& d = D[di]; if (d.cmds.empty()) continue;
            const int c = d.cmds[R() % d.cmds.size()]; const std::string& n = cmdName[c]; double val; bool rel = false;
            static const bool KEEP = std::getenv("KEEP") != nullptr;      // leave the power on (for pictures of the screens)
            if (KEEP && (n.compare(0, 3, "cb_") == 0 || n.compare(0, 3, "sw_") == 0 || n.find("_toggle") != std::string::npos || n == "gns_compwr" || n == "sl40_vol" || n == "xpdr_off" || n == "ignition")) continue;
            auto has = [&](const char* s) { return n.find(s) != std::string::npos; };
            if (n.compare(0, 3, "cb_") == 0) { if (T < nextCb && !cb[c]) continue; cb[c] = !cb[c]; val = cb[c]; if (cb[c]) nextCb = T + 25; else nextCb = T; }
            else if (n == "sw_bat" || n == "sw_gen" || n == "sw_avionics" || n == "master_toggle" || n == "bat_toggle" || n == "gen_toggle" || n == "avionics_toggle" || n == "gns_compwr" || n == "xpdr_off") { if (R() % 12) continue; val = has("compwr") ? U(0, 1) : (R() % 4 ? 1 : 0); }
            else if (n.compare(0, 3, "sw_") == 0) val = R() % 2;
            else if (n == "ignition") val = 0.25 * (R() % 5); else if (n == "flap_switch" || n == "elt_switch") val = 0.5 * (R() % 3);
            else if (has("knob_out") || has("knob_in") || has("gps_out") || has("gps_in") || n == "pfd_knob" || n == "mfd_knob" || n == "stby_baro") val = R() % 2 ? 0.05 : -0.05;
            else if (has("vol") || n == "inst_lt" || has("_click") || n == "cabin_heat" || n == "defrost") val = U(0, 1);
            else if (n == "mixture_axis") val = U(-1, 1); else if (n == "trim") { val = double(R() % 3) - 1; rel = true; }
            else { val = 1; rel = true; }
            last = n + "=" + std::to_string(val); call(d, "SetCommand", c, val, 2);
            if (rel) release.push_back({T + (R() % 10 == 0 ? U(1, 3) : U(0.02, 0.3)), {di, c}});
            if (R() % 400 == 0) ed_fm_on_planned_failure(FAIL[R() % 9]); if (R() % 700 == 0) ed_fm_repair();
            if (R() % 60 == 0) ed_fm_set_command(2004, float(U(-1, 1)));
        }
    }
    // shapes of the texts: anything longer than its box?
    std::printf("%zu problem(s)\n", g_bad.size()); ed_fm_release();
    return g_bad.empty() ? 0 : 1;
}
