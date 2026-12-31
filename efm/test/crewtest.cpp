// Two players in one DA20, offline: two processes, each with the whole flight model DLL code and the real cockpit scripts, joined by the
// real network link over UDP (with packet loss). A piece of shared memory plays DCS: true position, the outside parts of the
// aircraft, and who has the controls.   usage: crewtest <mod folder> [loss] [echo] [way]
// way: udp (the direct link only), dcs (only DCS's own connection between the crew), both (DCS's first, the direct one is found too and then dies),
//      native (dcs, and DCS moves the aircraft to the computer of the player who presses C; it shows the right seat the left one's outside parts all the time)
#include "../src/crew_link.h"
#include <lua5.1/lua.hpp>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <map>
#include <memory>
#include <string>
#include <sys/mman.h>
#include <sys/wait.h>
#include <thread>
#include <unistd.h>
#include <vector>

extern "C" {
void ed_fm_simulate(double); void ed_fm_set_command(int, float); void ed_fm_set_draw_args_v2(float*, size_t); void ed_fm_hot_start_in_air(); void ed_fm_cold_start();
void ed_fm_set_plugin_data_install_path(const char*); void ed_fm_set_internal_fuel(double); double ed_fm_get_param(unsigned); void ed_fm_release();
void ed_fm_set_atmosphere(double, double, double, double, double, double, double, double);
void ed_fm_set_current_mass_state(double, double, double, double, double, double, double);
void ed_fm_set_current_state(double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double);
void ed_fm_set_current_state_body_axis(double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double, double);
void ed_fm_set_surface(double, double, unsigned, double, double, double);
}
// ---------------------------------------------------------------- cockpit parameters
struct Val { bool text = false; double n = 0; std::string s; };
static std::map<std::string, std::unique_ptr<Val>> g_par;
static Val* par(const char* n) { auto& p = g_par[n]; if (!p) p.reset(new Val); return p.get(); }
da20::ParamApi g_testApi = {
    [](const char* n) -> void* { return par(n); },
    [](void* h, double v) { auto* p = (Val*)h; p->text = false; p->n = v; },
    [](void* h, const char* s) { auto* p = (Val*)h; char* e; double d = std::strtod(s, &e); if (*s && !*e) { p->text = false; p->n = d; } else { p->text = true; p->s = s; } },
    [](const void* h, double& v, bool) { auto* p = (const Val*)h; if (p->text) return false; v = p->n; return true; },
    [](const void* h, char* b, unsigned n) { auto* p = (const Val*)h; if (!p->text) std::snprintf(b, n, "%g", p->n); else std::snprintf(b, n, "%s", p->s.c_str()); return true; } };

// ---------------------------------------------------------------- what both processes and the test share
struct Pipe { volatile unsigned head, tail; volatile double freeAt; struct { double due; unsigned n; unsigned char b[1300]; } q[512]; };
struct Shared {
    Pipe pipe[2]; volatile int dcs, udp; volatile double late, rate; volatile unsigned piped;      // pipe[k]: towards seat k
    volatile double ext[500]; volatile int owner; volatile int quit;
    volatile int native, refuse; volatile double ownerAt;       // DCS hands the aircraft over (unless it refuses); when it did so last
    volatile double hand[2][3];                    // where the sticks of the two players stand
    volatile double pauseUntil;                    // the server has paused the game
    struct Side {
        volatile int joined; volatile int req; volatile int done; char what; int cmd; double val; char name[64];   // one request at a time
        double out; char text[700]; char say[2000];
    } side[2];
    char dump[2][400000];
};
static Shared* S;
static int me;
static double now() { static auto t0 = std::chrono::steady_clock::now(); return std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count(); }
static double g_epoch;                       // same clock for both
static double world() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count() - g_epoch; }
static std::map<int, double> g_click;        // where the click elements stand (moved by the mouse or by the scripts)
// the attitude of the aircraft on the computer that moves it, and what DCS makes of it on the other one (efm/src/follow.h; other numbers than the ones
// the mod starts with, which it has to find out)
static const double DCS_K = 4.4, DCS_D = 2.6, DCS_V = 3.9;
static double trueRoll(double w) { return 0.35 * std::sin(0.7 * w) + 0.15 * std::sin(1.9 * w + 1); }
static double truePitch(double w) { return 0.03 + 0.05 * std::sin(0.9 * w); }
static double g_pitch = 0, g_roll = 0;       // the attitude DCS shows on this computer
struct Shown { double w0 = 0, w1 = 0, t = -1; double to(double now, double (*f)(double)) {
    if (t < 0) { t = now; w0 = f(now) / DCS_K; w1 = 0; }
    while (t < now) { const double u = f(t - 0.045); w1 += (u - DCS_D * w1 - DCS_K * w0) * 0.001; w0 += w1 * 0.001; t += 0.001; }
    return DCS_V * w1 + DCS_K * w0; } };

// whose computer moves the aircraft, as this one has been told: the loser hears of it a little later
static bool owns() { return !S->native || world() - S->ownerAt > 0.12 ? S->owner == me : true; }
// DCS's own connection between the crew
static bool pipeReady() { return S->dcs && S->side[1].joined; }
static size_t pipeWaiting() { const Pipe& p = S->pipe[1 - me]; const double w = p.freeAt - world(); return w > 0 ? size_t(w * S->rate) : 0; }
static bool pipeSend(const uint8_t* b, size_t n) {
    Pipe& p = S->pipe[1 - me]; if (!pipeReady() || n > sizeof p.q[0].b || p.head - p.tail >= 500) return false;
    const double w = world(); p.freeAt = std::max(double(p.freeAt), w) + double(n + 20) / S->rate; S->piped = S->piped + unsigned(n);
    auto& q = p.q[p.head & 511]; q.due = p.freeAt + S->late; q.n = unsigned(n); std::memcpy(q.b, b, n); __sync_synchronize(); p.head = p.head + 1; return true;
}
static size_t pipeReceive(uint8_t* b, size_t max) {
    Pipe& p = S->pipe[me]; if (p.head == p.tail || !S->dcs) return 0;
    auto& q = p.q[p.tail & 511]; if (q.due > world()) return 0;
    const size_t n = q.n <= max ? q.n : 0; std::memcpy(b, q.b, n); __sync_synchronize(); p.tail = p.tail + 1; return n;
}
static const da20::CrewChannel g_pipe = {pipeReady, pipeSend, pipeReceive, pipeWaiting, [] { return "test"; }, [] { return S->native ? int(owns()) : -1; }};

struct Dev { std::string name; lua_State* L; double dt, next; };
static std::vector<Dev> g_dev;
static void fail(lua_State* L, const char* w) { std::fprintf(stderr, "seat %d LUA ERROR %s: %s\n", me, w, lua_tostring(L, -1)); std::fflush(stderr); _exit(3); }
static void load(const std::string& mod, const std::string& name, bool echo) {
    lua_State* L = luaL_newstate(); luaL_openlibs(L);
    lua_pushstring(L, (mod + "/Cockpit/Scripts/").c_str()); lua_setglobal(L, "SCRIPTS");
    lua_pushboolean(L, echo); lua_setglobal(L, "ECHO");
    lua_register(L, "h_get", [](lua_State* L) { Val* p = par(lua_tostring(L, 1)); if (p->text) lua_pushstring(L, p->s.c_str()); else lua_pushnumber(L, p->n); return 1; });
    lua_register(L, "h_set", [](lua_State* L) { Val* p = par(lua_tostring(L, 1)); if (lua_type(L, 2) == LUA_TSTRING) { p->text = true; p->s = lua_tostring(L, 2); } else if (lua_isnumber(L, 2)) { p->text = false; p->n = lua_tonumber(L, 2); } else return luaL_error(L, "bad value for %s", lua_tostring(L, 1)); return 0; });
    lua_register(L, "h_click", [](lua_State* L) { g_click[int(lua_tointeger(L, 1))] = lua_tonumber(L, 2); return 0; });
    lua_register(L, "h_dispatch", [](lua_State* L) { ed_fm_set_command(int(lua_tointeger(L, 1)), float(lua_tonumber(L, 2))); return 0; });
    lua_register(L, "h_time", [](lua_State* L) { lua_pushnumber(L, world()); return 1; });
    lua_register(L, "h_att", [](lua_State* L) { lua_pushnumber(L, g_pitch); lua_pushnumber(L, g_roll); return 2; });
    lua_register(L, "h_seat", [](lua_State* L) { lua_pushnumber(L, me); return 1; });
    lua_register(L, "h_say", [](lua_State* L) { char* t = S->side[me].say; size_t n = std::strlen(t); std::snprintf(t + n, sizeof S->side[me].say - n, "%s\n", lua_tostring(L, 1)); return 0; });
    if (luaL_dofile(L, "test/crew_prelude.lua")) fail(L, "prelude");
    if (luaL_dofile(L, (mod + "/Cockpit/Scripts/Systems/" + name + ".lua").c_str())) fail(L, name.c_str());
    lua_getglobal(L, "DEVICE_DT"); const double dt = lua_tonumber(L, -1); lua_pop(L, 1);
    g_dev.push_back({name, L, dt, 0});
}
static void call(Dev& d, const char* f, int c = 0, double v = 0, int args = 0) {
    lua_getglobal(d.L, f);
    if (!lua_isfunction(d.L, -1)) { lua_pop(d.L, 1); return; }
    if (args) { lua_pushinteger(d.L, c); lua_pushnumber(d.L, v); }
    if (lua_pcall(d.L, args, 0, 0)) fail(d.L, (d.name + "." + f).c_str());
}
static int cmdId(const char* n) {
    lua_State* L = g_dev[0].L; lua_getglobal(L, "device_commands"); lua_getfield(L, -1, n); const int c = int(lua_tointeger(L, -1)); lua_pop(L, 2); return c;
}
// ---------------------------------------------------------------- one player's game
static void game(const std::string& mod, double loss, bool echo, double joinAt) {
    extern void crewTestLink(double, unsigned short);
    std::this_thread::sleep_for(std::chrono::milliseconds(int(joinAt * 1000)));
    char dir[64]; std::snprintf(dir, sizeof dir, "/tmp/crewtest%d", me);
    std::string mk = std::string("rm -rf ") + dir + "; mkdir -p " + dir + "; ln -s " + mod + "/Cockpit " + dir + "/Cockpit";
    if (std::system(mk.c_str())) _exit(4);
    extern void crewTestChannel(const da20::CrewChannel*); extern void crewTestDeaf(bool);
    if (S->dcs) crewTestChannel(&g_pipe);
    crewTestDeaf(!S->udp);
    ed_fm_set_plugin_data_install_path(dir);
    ed_fm_set_internal_fuel(me == 0 ? 50 : 60);
    if (me == 0) ed_fm_hot_start_in_air(); else ed_fm_cold_start();           // (the second player's copy may start differently)
    for (const char* n : {"elec", "engine_ctrl", "flight_ctrl", "g500", "stby", "gns430", "audio_panel", "xpdr", "sounds", "clock", "sl40", "elt", "autostart"}) load(mod, n, echo);
    for (auto& d : g_dev) call(d, "post_initialize");
    float data[500] = {0};
    const double DT = 0.006;
    double t = world(), tl = t; crewTestLink(loss, me == 0 || !S->udp ? 0 : 10309);
    S->side[me].joined = 1;
    int lastReq = 0; double row = 0, asked = 0; Shown seeR, seeP;
    while (!S->quit) {
        if (world() < S->pauseUntil) { std::this_thread::sleep_for(std::chrono::milliseconds(20)); t = tl = world(); continue; }
        const double w = world(), x = -50000 + 40 * w, z = 600000 + 20 * w;
        if (asked > 0 && w >= asked) { asked = 0; if (!S->refuse && S->owner != me) { S->ownerAt = w; S->owner = me; } }
        const bool mine = owns(); const double roll = mine ? trueRoll(w) : seeR.to(w, trueRoll), pitch = mine ? truePitch(w) : seeP.to(w, truePitch);
        g_pitch = pitch; g_roll = roll;
        // DCS hands the stick of the player whose computer moves the aircraft to the other one's flight model
        if (!mine && w >= row) { row = w + 0.049; const int o = 1 - me; for (int i = 0; i < 3; ++i) ed_fm_set_command(2001 + i, float(S->hand[o][i])); ed_fm_set_command(2005, 1.0f); }
        ed_fm_set_atmosphere(300, 286, 339, 1.19, 97770, 0, 0, 0);
        ed_fm_set_current_mass_state(720, 0, 0, 0, 1, 1, 1);
        ed_fm_set_surface(100, 100, 1, 0, 1, 0);
        ed_fm_set_current_state(0, 0, 0, 40, 0, 20, x, 300, z, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1);
        // the computer that only watches gets speeds that do not quite fit the attitude: its own angle of attack and accelerations are nonsense
        static double jx = 0, jy = 0, jz = 0, jn = 0; if (w >= jn) { jn = w + 0.05; auto u = [] { return 2.0 * std::rand() / RAND_MAX - 1.0; }; jx = mine ? 0 : 1.5 * u(); jy = mine ? 0 : 6 * u(); jz = mine ? 0 : 4 * u(); }
        ed_fm_set_current_state_body_axis(0, 0, 0, 44.7 + jx, -1.2 + jy, jz, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, pitch, roll, 0.03, 0);
        while (t < w) { ed_fm_simulate(DT); t += DT; }
        while (tl < w) { tl += 0.01; for (auto& d : g_dev) if (tl >= d.next) { d.next = std::max(d.next + d.dt, tl - 0.05); call(d, "update"); } }
        // DCS: the player without the controls is shown the other one's outside parts (coarsely rounded, as measured)
        if (S->native ? me == 1 : S->owner != me) for (int i = 0; i < 500; ++i) data[i] = float(std::round(S->ext[i] * 2047) / 2047);
        ed_fm_set_draw_args_v2(data, 500);
        if (S->native ? me == 0 : S->owner == me) for (int i = 0; i < 500; ++i) S->ext[i] = data[i];
        auto& q = S->side[me];
        if (q.req != lastReq) {
            lastReq = q.req;
            const int c = q.name[0] && q.what != 'p' ? cmdId(q.name) : q.cmd;
            if (q.what == 'c' && S->native && !std::strcmp(q.name, "crew_take")) {   // the key goes to DCS; the flight model of the left seat hears it at once, the other one only when it is let go
                if (me == 0) ed_fm_set_command(1672, 1.0f);
                ed_fm_set_command(10111, 0.0f); asked = w + 0.25; q.out = 1;
            } else if (q.what == 's') { par(q.name)->n = q.val; par(q.name)->text = false; }
            else if (q.what == 'c') {                                            // a click or key of this player
                g_click[c] = q.val; int n = 0;
                for (auto& d : g_dev) { lua_getglobal(d.L, "h_listens"); lua_pushinteger(d.L, c); lua_call(d.L, 1, 1); const bool l = lua_toboolean(d.L, -1); lua_pop(d.L, 1); if (l) { call(d, "SetCommand", c, q.val, 2); ++n; } }
                q.out = n;
            } else if (q.what == 'e') { ed_fm_set_command(q.cmd, float(q.val)); if (q.cmd >= 2001 && q.cmd <= 2003) S->hand[me][q.cmd - 2001] = q.val; }   // hardware axis / flight model key
            else if (q.what == 'a') q.out = (g_roll - par("PFD_ROLL")->n) * 57.3;
            else if (q.what == 'b') q.out = (g_roll - par("DA20_STBY_ATT_ROLL")->n) * 57.3;
            else if (q.what == 'r') q.out = g_roll * 57.3;
            else if (q.what == 'k') q.out = g_click.count(c) ? g_click[c] : -99;
            else if (q.what == 'p') { Val* p = par(q.name); q.out = p->text ? -99 : p->n; std::snprintf(q.text, sizeof q.text, "%s", p->text ? p->s.c_str() : ""); }
            else if (q.what == 'd') { std::string o; char b[900]; for (auto& e : g_par) { std::snprintf(b, sizeof b, "%s\t%c%s\n", e.first.c_str(), e.second->text ? 's' : 'n', e.second->text ? e.second->s.c_str() : std::to_string(e.second->n).c_str()); o += b; } std::snprintf(S->dump[me], sizeof S->dump[me], "%s", o.c_str()); }
            else if (q.what == 'l') crewTestLink(q.val, 0);
            else if (q.what == 'u') crewTestDeaf(q.val > 0.5);
            else if (q.what == 'n') { extern bool crewTestThroughDcs(); q.out = crewTestThroughDcs(); }
            else if (q.what == 'x') { ed_fm_release(); q.done = q.req; _exit(0); }
            q.done = q.req;
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(8));
    }
    ed_fm_release();
    _exit(0);
}
// ---------------------------------------------------------------- the test
static int bad = 0;
static double ask(int s, char what, const char* name, double val = 0, int cmd = 0) {
    auto& q = S->side[s]; q.what = what; std::snprintf(q.name, sizeof q.name, "%s", name); q.val = val; q.cmd = cmd; q.req = q.req + 1;
    for (int i = 0; i < 3000 && q.done != q.req; ++i) usleep(1000);
    if (q.done != q.req) { std::printf("  FAIL seat %d does not answer (%s)\n", s, name); ++bad; std::exit(1); }
    return q.out;
}
static void click(int s, const char* c, double v) { if (ask(s, 'c', c, v) < 1) { std::printf("  FAIL nobody listens to %s\n", c); ++bad; } }
static double P(int s, const char* n) { return ask(s, 'p', n); }
static double K(int s, const char* n) { return ask(s, 'k', n); }
static void wait(double s) { usleep(unsigned(s * 1e6)); }
static void check(bool ok, const char* what) { std::printf("  %s %s\n", ok ? "ok  " : "FAIL", what); std::fflush(stdout); if (!ok) ++bad; }
static bool near(double a, double b, double e) { return std::fabs(a - b) <= e; }
static bool both(const char* n, double v, double e = 0.01) { const double a = P(0, n), b = P(1, n); if (near(a, v, e) && near(b, v, e)) return true; std::printf("       %s: left %g right %g, expected %g\n", n, a, b, v); return false; }

int main(int argc, char** argv) {
    const std::string mod = argc > 1 ? argv[1] : "../mod/DA20-C1";
    const double loss = argc > 2 ? std::atof(argv[2]) : 0.0; const bool echo = argc > 3 && std::atoi(argv[3]);
    S = (Shared*)mmap(nullptr, sizeof(Shared), PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    const std::string way = argc > 4 ? argv[4] : "udp";
    S->dcs = way != "udp"; S->udp = way != "dcs" && way != "native"; S->native = S->refuse = way == "native" || way == "nativeboth"; S->late = argc > 5 ? std::atof(argv[5]) : 0.07; S->rate = argc > 6 ? std::atof(argv[6]) : 20000;
    if (S->dcs) std::printf("DCS's own connection: %.0f ms, %.0f bytes a second; direct link: %s\n", S->late * 1000, double(S->rate), S->udp ? "yes" : "no");
    char full[4096]; if (!realpath(mod.c_str(), full)) return 2;
    g_epoch = std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
    std::printf("two players, packet loss %.0f %%, game answers its own click moves: %s\n", loss * 100, echo ? "yes" : "no"); std::fflush(stdout);
    for (int s = 0; s < 2; ++s) if (fork() == 0) { me = s; game(full, loss, echo, s ? 4.0 : 0.0); }
    while (!S->side[0].joined) usleep(1000);
    wait(1.0);
    ask(0, 'e', "", 0.3, 2004);                     // left: throttle axis to 35 %
    click(0, "flap_switch", 0.5); click(0, "cb_xpdr", 1); click(0, "sw_land", 1);     // before the other player joins
    click(0, "sl40_knob_out", 0.05); click(0, "sl40_knob_out", 0.05);
    while (!S->side[1].joined) usleep(1000);
    { const double t0 = world(); while (world() - t0 < 20 && !(P(1, "DA20_LINK_MODE") == 2)) wait(0.1); std::printf("       linked %.1f s after the right seat came in\n", world() - t0); }
    wait(6.0);
    check(P(0, "DA20_LINK_MODE") == 1 && P(1, "DA20_LINK_MODE") == 2, "linked: left runs the systems, right mirrors them");
    check(P(1, "DA20_LINK_FLY") == 0 && P(0, "DA20_LINK_FLY") == 1, "left has the controls");
    check(both("DA20_FLAP_SW", 1) && K(1, "flap_switch") == 0.5 && both("DA20_CB_XPDR_PULLED", 1) && K(1, "cb_xpdr") == 1 && K(1, "sw_land") == 1, "late joiner gets the flap selector, breaker and light switch as they are");
    check(both("DA20_FLAP_POS", 1.0 / 3.0, 0.02), "flaps in the same place on both");
    check(near(P(0, "DA20_THROTTLE_POS"), 0.35, 0.01) && near(P(1, "DA20_THROTTLE_POS"), 0.35, 0.02) && near(K(1, "throttle_click"), 0.35, 0.03), "right seat sees the throttle at 35 %, not idle");
    { const double a = P(0, "DA20_RPM"), b = P(1, "DA20_RPM"); check(a > 1200 && near(a, b, 40), "same engine rpm"); std::printf("       rpm %.0f / %.0f, fuel %.2f / %.2f kg\n", a, b, P(0, "DA20_FUEL_KG"), P(1, "DA20_FUEL_KG")); check(near(P(0, "DA20_FUEL_KG"), P(1, "DA20_FUEL_KG"), 0.02), "same fuel"); }
    {   // the map picture of the MFD: not sent, both computers draw it for themselves from the same description of the view
        int n[2] = {0, 0}; std::map<std::string, std::string> row[2]; std::string view[2]; ask(0, 'd', ""); ask(1, 'd', "");
        for (int s = 0; s < 2; ++s) { char* sv; for (char* l = strtok_r(S->dump[s], "\n", &sv); l; l = strtok_r(nullptr, "\n", &sv)) { char* t = std::strchr(l, '\t'); if (!t) continue; *t = 0;
            if (!std::strncmp(l, "MB", 2) && l[2] >= '0' && l[2] <= '9' && std::strlen(t + 1) > 20) { row[s][l] = t + 1; ++n[s]; } else if (!std::strcmp(l, "MFD_VW")) view[s] = t + 1; } }
        int same = 0; std::map<std::string, int> have; for (auto& e : row[1]) ++have[e.second]; for (auto& e : row[0]) if (have.count(e.second)) ++same;
        std::printf("       map rows drawn: %d / %d, %d found on both; view %s | %s\n", n[0], n[1], same, view[0].c_str(), view[1].c_str());
        check(n[0] > 700 && std::abs(n[0] - n[1]) < 200 && same > n[0] * 3 / 4 && view[1].size() > 20, "the right seat draws the same map picture");
    }
    // the three things from the first flight with two players
    click(1, "flap_switch", 1.0); wait(loss > 0 ? 1.2 : 0.5); check(P(0, "DA20_FLAP_SW") == 2 && K(0, "flap_switch") == 1.0, "right seat sets flaps LDG: the left selector moves"); wait(8);
    check(both("DA20_FLAP_POS", 1.0, 0.02) && near(S->ext[9], 1.0, 0.02), "... and the flaps go down for both, outside too");
    click(1, "cb_pfd", 1); wait(1.0); check(K(0, "cb_pfd") == 1 && P(0, "G500_PWR") == 0 && P(1, "G500_PWR") == 0, "right seat pulls the PFD breaker: G500 dark for both");
    click(0, "cb_pfd", 0); wait(1.0); check(K(1, "cb_pfd") == 0 && P(0, "G500_PWR") == 1 && P(1, "G500_PWR") == 1, "left seat pushes it in: G500 back for both");
    click(1, "sw_gen", 0); wait(0.4); click(1, "sw_bat", 0); wait(1.4); check(both("DA20_SW_BAT", 0) && both("DA20_SW_GEN", 0), "right seat switches the master off");
    click(1, "sw_gen", 1); wait(1.6); check(both("DA20_SW_BAT", 0) && both("DA20_SW_GEN", 1) && K(0, "sw_bat") == 0, "GEN on leaves BAT alone on both panels");
    click(1, "sw_bat", 1); wait(1.6); check(both("DA20_SW_BAT", 1) && both("DA20_SW_GEN", 1) && K(0, "sw_bat") == 1 && K(1, "sw_bat") == 1, "BAT on, seen on both panels");
    wait(1); click(0, "cb_xpdr", 0);
    for (int i = 0; i < 12; ++i) { click(1, "sl40_knob_out", 0.05); usleep(30000); }
    wait(0.8); ask(0, 'p', "SL40_TXT"); { std::string a = S->side[0].text; ask(1, 'p', "SL40_TXT"); std::string b = S->side[1].text; std::printf("       SL40 '%s' / '%s'\n", a.c_str(), b.c_str()); }
    click(0, "mixture_click", 0.62); wait(1.3); check(near(K(1, "mixture_click"), 0.62, 0.005) && both("DA20_MIXTURE", 0.62), "left mixture lever moves the right one");
    click(1, "mixture_axis", 0.9); wait(0.6); check(both("DA20_MIXTURE", 0.62), "an unmoved mixture axis of the right seat does nothing");
    click(1, "mixture_axis", -1.0); wait(0.8); check(both("DA20_MIXTURE", 1.0), "... moved, it works");
    { const double t0 = P(0, "DA20_TRIM_POS"); click(1, "trim_up", 1); wait(1.5); click(1, "trim_stop", 1); wait(0.5); const double a = P(0, "DA20_TRIM_POS"), b = P(1, "DA20_TRIM_POS"); wait(1.0);
      check(a > t0 + 0.05 && near(a, b, 0.03) && near(P(0, "DA20_TRIM_POS"), a, 0.02), "right seat trims, and it stops when the key is let go"); }
    // the mouse on the throttle in the right seat, then the left seat's own lever
    click(1, "throttle_click", 0.6); wait(1.2); check(both("DA20_THROTTLE_POS", 0.6, 0.02), "right seat drags the throttle to 60 %");
    ask(0, 'e', "", 0.2, 2004); wait(1.5); check(both("DA20_THROTTLE_POS", 0.4, 0.02), "left seat moves his own lever: throttle follows it (40 %)");
    // handover
    ask(1, 'e', "", 1.0, 2004);                    // the right seat's own lever stands at idle
    ask(0, 'e', "", 0.3, 2001); wait(0.5); check(near(P(1, "DA20_STICK_PITCH") - P(0, "DA20_STICK_PITCH"), 0, 0.03), "stick moves on both sides");
    // C in the right seat: as in the real game nothing changes on the DCS side, the aircraft stays with the left seat's computer
    click(1, "crew_take", 1); wait(1.6);
    check(P(1, "DA20_LINK_FLY") == 1 && P(0, "DA20_LINK_FLY") == 0, "C: the right seat has the controls");
    check(both("DA20_THROTTLE_POS", 0.4, 0.02), "throttle did not jump although his lever is at idle");
    ask(0, 'e', "", 0.9, 2001); ask(1, 'e', "", -0.5, 2001); ask(1, 'e', "", 0.6, 2002); wait(0.8);
    { const double p = P(0, "DA20_STICK_PITCH"), r = P(0, "DA20_STICK_ROLL"); std::printf("       stick on the left seat's computer: pitch %.2f roll %.2f, on the right %.2f %.2f\n", p, r, P(1, "DA20_STICK_PITCH"), P(1, "DA20_STICK_ROLL"));
      check(near(p, P(1, "DA20_STICK_PITCH"), 0.02) && near(r, P(1, "DA20_STICK_ROLL"), 0.02) && std::fabs(r) > 0.2 && near(P(0, "DA20_THROTTLE_POS"), 0.4, 0.02), "the aircraft follows the right stick and not the left one"); }
    // a stick that is held still: DCS keeps handing the left pilot's stick to the right seat's flight model
    { double lo[2] = {9, 9}, hi[2] = {-9, -9}; for (int i = 0; i < 60; ++i) { for (int s = 0; s < 2; ++s) { const double r = P(s, "DA20_STICK_ROLL"); lo[s] = std::min(lo[s], r); hi[s] = std::max(hi[s], r); } usleep(9000); }
      std::printf("       roll stick held at 0.6: %.2f to %.2f on the left, %.2f to %.2f on the right\n", lo[0], hi[0], lo[1], hi[1]);
      check(lo[0] > 0.57 && lo[1] > 0.57 && hi[0] < 0.63 && hi[1] < 0.63, "a stick held still stays where it is"); }
    // a quick movement: the aircraft gets it with a push (against the delay of the picture), the stick in the cockpit moves as his hand does
    { ask(1, 'e', "", 0.0, 2002); wait(2.5); const double rest = S->ext[12]; double most = 0, stick = 0; ask(1, 'e', "", 0.3, 2002);
      for (int i = 0; i < 60; ++i) { most = std::max(most, std::fabs(S->ext[12] - rest)); stick = std::max(stick, std::fabs(P(0, "DA20_STICK_ROLL"))); usleep(4000); }
      wait(4.0); const double end = std::fabs(S->ext[12] - rest); std::printf("       stick to 0.3: aileron moves by %.2f for a moment, %.2f in the end; stick in the left cockpit never beyond %.2f\n", most, end, stick);
      check(most > 1.8 * end && end > 0.15 && stick < 0.33, "the aircraft gets the push, the drawn stick does not"); }
    // the server pauses the game: the controls stay where they are
    S->pauseUntil = world() + 3.5; wait(4.6); check(P(1, "DA20_LINK_FLY") == 1 && P(0, "DA20_LINK_FLY") == 0 && P(1, "DA20_LINK_MODE") == 2, "after a pause of 3.5 s the right seat still has the controls");
    S->pauseUntil = world() + 7.0; wait(8.6); check(P(1, "DA20_LINK_FLY") == 1 && P(0, "DA20_LINK_FLY") == 0 && P(1, "DA20_LINK_MODE") == 2 && P(0, "DA20_LINK_MODE") == 1, "... and after one of 7 s, and the link holds");
    ask(1, 'e', "", 0.6, 2002);
    ask(1, 'e', "", -0.4, 2004); wait(2.0); check(both("DA20_THROTTLE_POS", 0.7, 0.02), "his lever takes over once he moves it (70 %)");
    click(0, "throttle_click", 0.5); wait(1.2); check(both("DA20_THROTTLE_POS", 0.5, 0.02), "the left seat may still push the throttle with the mouse (50 %)");
    ask(1, 'e', "", -0.5, 2004); wait(1.5); check(both("DA20_THROTTLE_POS", 0.75, 0.02), "and the right lever takes it back (75 %)");
    { const double a = P(0, "DA20_RPM"), b = P(1, "DA20_RPM"); check(near(a, b, 40), "one engine for both"); }
    click(0, "flap_switch", 0.0); wait(12.0); check(both("DA20_FLAP_POS", 0.0, 0.02) && near(S->ext[9], 0, 0.02), "left seat raises the flaps while the right seat flies");
    ask(0, 'e', "", 0.0, 2001); ask(1, 'e', "", 0.0, 2001); ask(1, 'e', "", 0.0, 2002);
    click(0, "crew_take", 1); wait(1.6); S->pauseUntil = world() + 3.5; wait(4.6); check(P(0, "DA20_LINK_FLY") == 1 && P(1, "DA20_LINK_FLY") == 0 && both("DA20_THROTTLE_POS", 0.75, 0.02), "C in the left seat: he has them back, no jump");
    // both at the same moment: exactly one gets them
    for (int s = 0; s < 2; ++s) { auto& q = S->side[s]; q.what = 'c'; std::snprintf(q.name, sizeof q.name, "crew_take"); q.val = 1; q.req = q.req + 1; } wait(1.5);
    check(P(0, "DA20_LINK_FLY") + P(1, "DA20_LINK_FLY") == 1, "C on both sides at once: one of them has the controls");
    click(1, "crew_take", 1); wait(1.0);
    // a DCS that does move the aircraft to the other computer
    S->owner = 1; wait(1.6); check(P(1, "DA20_LINK_FLY") == 1 && both("DA20_THROTTLE_POS", 0.75, 0.02), "aircraft moved to the other computer: controls stay where they are");
    click(0, "crew_take", 1); wait(1.0); ask(0, 'e', "", 0.5, 2002); wait(0.6); check(near(P(1, "DA20_STICK_ROLL"), P(0, "DA20_STICK_ROLL"), 0.02) && std::fabs(P(1, "DA20_STICK_ROLL")) > 0.15, "and C works in that direction too");
    ask(0, 'e', "", 0.0, 2002); S->owner = 0; wait(1.6); check(P(0, "DA20_LINK_FLY") == 1 && both("DA20_THROTTLE_POS", 0.75, 0.02), "back again");
    {   // what the right seat has found out about DCS's picture of the aircraft
        double k = 0, d = 0, v = 0; char ln[200]; if (FILE* f = std::fopen("/tmp/crewtest1/DA20_follow.txt", "r")) { while (std::fgets(ln, sizeof ln, f)) std::sscanf(ln, "slow %lf %lf %lf", &k, &d, &v); std::fclose(f); }
        std::printf("       DCS's filter: k %.2f d %.2f v %.2f (really %.2f %.2f %.2f)\n", k, d, v, DCS_K, DCS_D, DCS_V);
        check(near(k, DCS_K, 0.5) && near(d, DCS_D, 0.35) && near(v, DCS_V, 0.45), "the right seat has measured how DCS shows the aircraft"); }
    {   // both horizons of either seat agree with the picture outside, although the right seat gets that later and rounder
        double pfd = 0, stby = 0, apart = 0;
        for (int i = 0; i < 60; ++i) { for (int s = 0; s < 2; ++s) { pfd = std::max(pfd, std::fabs(ask(s, 'a', ""))); stby = std::max(stby, std::fabs(ask(s, 'b', ""))); } apart = std::max(apart, std::fabs(ask(0, 'r', "") - ask(1, 'r', ""))); usleep(20000); }
        std::printf("       bank outside: up to %.1f deg between the seats; G500 off by up to %.1f, standby horizon %.1f deg\n", apart, pfd, stby);
        check(apart > 4 && pfd < 1.2 && stby < 3.0, "the horizons agree with the outside in both seats"); }
    // speed, ball, the sideways force that swings the compass: steady and the same in both seats, whoever flies (the compass itself swings here: the aircraft rolls all the time)
    auto steady = [&](const char* who) {
        const char* n[] = {"DA20_STBY_ASI", "PFD_IAS", "DA20_NZ", "DA20_SLIP", "PFD_SLIP", "DA20_STALL_HORN"}; const double most[] = {0.6, 0.6, 0.02, 0.05, 0.05, 0.1}; bool ok = true; std::string text;
        double jump[2][6] = {}, was[2][6], apart = 0; for (int s = 0; s < 2; ++s) for (int k = 0; k < 6; ++k) was[s][k] = P(s, n[k]);
        for (int i = 0; i < 50; ++i) { usleep(40000); for (int s = 0; s < 2; ++s) for (int k = 0; k < 6; ++k) { const double x = P(s, n[k]); double d = std::fabs(x - was[s][k]); jump[s][k] = std::max(jump[s][k], d); was[s][k] = x; }
            apart = std::max(apart, std::fabs(was[0][0] - was[1][0])); }
        for (int k = 0; k < 6; ++k) { char b[90]; std::snprintf(b, sizeof b, "  %s %.2f / %.2f", n[k], jump[0][k], jump[1][k]); text += b; ok = ok && jump[0][k] < most[k] && jump[1][k] < most[k]; }
        std::printf("       largest jumps, left / right:%s, airspeeds apart by up to %.1f kt\n", text.c_str(), apart); check(ok && apart < 1.0, who); };
    steady("the left seat's computer flies: airspeed, compass and ball are steady in both seats");
    if (S->native) {                                                             // so far DCS has refused. From here on it does what it is asked for
        auto here = [&](int s) { return P(s, "DA20_LINK_HERE") == 1 && P(1 - s, "DA20_LINK_HERE") == 0 && P(s, "DA20_LINK_FLY") == 1 && P(1 - s, "DA20_LINK_FLY") == 0; };
        auto engine = [&](const char* when) { const double a = P(0, "DA20_RPM"), b = P(1, "DA20_RPM"), f = P(0, "DA20_FUEL_KG"), g = P(1, "DA20_FUEL_KG");
            std::printf("       %s: rpm %.0f / %.0f, fuel %.2f / %.2f kg, throttle %.2f / %.2f\n", when, a, b, f, g, P(0, "DA20_THROTTLE_POS"), P(1, "DA20_THROTTLE_POS"));
            check(a > 1500 && near(a, b, 40) && near(f, g, 0.05) && P(0, "DA20_ENGINE_RUNNING") == 1 && P(1, "DA20_ENGINE_RUNNING") == 1, "one engine and one tank for both"); return a; };
        S->refuse = 0; click(0, "crew_take", 1); wait(1.5); check(here(0), "the left seat has the aircraft and the controls");
        click(1, "flap_switch", 0.5); wait(5.0); const double r0 = engine("before");
        // right seat: DCS hands over the aircraft. While it does, nothing may jump
        double lo = 1e9, hi = 0; click(1, "crew_take", 1);
        for (int i = 0; i < 80; ++i) { for (int s = 0; s < 2; ++s) { const double r = P(s, "DA20_RPM"); lo = std::min(lo, r); hi = std::max(hi, r); } usleep(15000); }
        std::printf("       rpm during the change: %.0f to %.0f\n", lo, hi); check(hi - lo < 60 && near(lo, r0, 60), "the engine runs on through the change");
        check(here(1), "C: DCS hands the aircraft to the right seat's computer, and the controls go with it");
        check(both("DA20_THROTTLE_POS", 0.75, 0.02) && both("DA20_FLAP_POS", 1.0 / 3.0, 0.02), "throttle and flaps stay where they were");
        ask(0, 'e', "", 0.7, 2002); ask(1, 'e', "", 0.4, 2002); { const double t0 = world(); double r = 0; while (world() - t0 < 1 && r < 0.35) r = P(1, "DA20_STICK_ROLL"); std::printf("       his stick after %.0f ms\n", 1000 * (world() - t0)); check(world() - t0 < 0.1, "the right seat's own stick works at once"); }
        wait(0.8); { double a = 9, z = -9; for (int i = 0; i < 60; ++i) { for (int s = 0; s < 2; ++s) { const double r = P(s, "DA20_STICK_ROLL"); a = std::min(a, r); z = std::max(z, r); } usleep(9000); } check(a > 0.37 && z < 0.43, "... stays where he holds it, and the left seat sees it (his own does nothing)"); }
        ask(0, 'e', "", 0.0, 2002); ask(1, 'e', "", 0.0, 2002);
        click(0, "flap_switch", 1.0); wait(9.0); check(both("DA20_FLAP_POS", 1.0, 0.02) && near(S->ext[9], 1.0, 0.02), "left seat sets flaps LDG: they move for both and for everybody outside");
        click(1, "sw_strobe", 1); wait(1.0); { const bool on = both("DA20_SW_STROBE", 1); click(1, "sw_strobe", 0); wait(1.0); check(on && both("DA20_SW_STROBE", 0), "the right seat's switches still work"); }
        click(0, "throttle_click", 0.5); wait(1.2); check(both("DA20_THROTTLE_POS", 0.5, 0.02), "the left seat may push the throttle with the mouse");
        ask(1, 'e', "", -0.6, 2004); wait(1.5); check(both("DA20_THROTTLE_POS", 0.8, 0.02), "his lever takes it back (80 %)");
        ask(0, 'p', "DA20_FUEL_KG"); click(0, "mixture_click", 0.0); wait(4.0); check(P(0, "DA20_COMBUSTION") < 0.05 && P(1, "DA20_COMBUSTION") < 0.05, "left seat pulls the mixture: the engine stops for both");
        click(0, "mixture_click", 1.0); wait(4.0); check(P(0, "DA20_ENGINE_RUNNING") == 1 && P(1, "DA20_ENGINE_RUNNING") == 1, "... and pushed in again it runs on (the propeller still turned)"); wait(3.0); engine("after");
        S->pauseUntil = world() + 3.5; wait(4.6); check(here(1), "after a pause everything stays with the right seat");
        {   double pfd = 0, stby = 0; for (int i = 0; i < 60; ++i) { for (int s = 0; s < 2; ++s) { pfd = std::max(pfd, std::fabs(ask(s, 'a', ""))); stby = std::max(stby, std::fabs(ask(s, 'b', ""))); } usleep(20000); }
            std::printf("       G500 off by up to %.1f, standby horizon %.1f deg\n", pfd, stby); check(pfd < 1.2 && stby < 3.0, "the horizons agree with the outside in both seats"); }
        steady("the right seat's computer flies: airspeed, compass and ball are steady in both seats");
        click(0, "crew_take", 1); wait(1.5); check(here(0) && both("DA20_THROTTLE_POS", 0.8, 0.02), "C in the left seat: aircraft and controls are back"); engine("back on the left");
        // the mission wants the other player to agree
        for (int s = 0; s < 2; ++s) ask(s, 's', "DA20_CTL_PRIO", 999); S->refuse = 1; click(1, "crew_take", 1); wait(1.5); check(here(0), "option 'ask the other one': C alone changes nothing");
        S->ownerAt = world(); S->owner = 1; wait(1.2); check(here(1), "... he agrees: DCS hands over the aircraft, the controls follow");
        S->ownerAt = world(); S->owner = 0; wait(1.2); check(here(0), "DCS gives the aircraft back without a key: the controls follow");
        for (int s = 0; s < 2; ++s) ask(s, 's', "DA20_CTL_PRIO", 998); S->refuse = 0;
        for (int k = 0; k < 6; ++k) { click(k & 1, "crew_take", 1); usleep(350000); } wait(1.5); check(here(1), "C again and again: the last one has both");
    }
    // everything on the screens the same? Three looks: what is on its way at one moment differs, but nothing may stay different
    {   std::map<std::string, std::string> lasting; int n = 0, least = 1 << 30;
        for (int look = 0; look < 3; ++look) {
            wait(look ? 0.75 : 1.0); ask(0, 'd', ""); ask(1, 'd', "");
            std::map<std::string, std::string> m[2], now; for (int s = 0; s < 2; ++s) { char* sv; for (char* l = strtok_r(S->dump[s], "\n", &sv); l; l = strtok_r(nullptr, "\n", &sv)) { char* q = std::strchr(l, '\t'); if (q) { *q = 0; m[s][l] = q + 1; } } }
            FILE* f = std::fopen((mod + "/Cockpit/Scripts/Systems/da20_link_params.txt").c_str(), "r"); char ln[256]; n = 0;
            while (std::fgets(ln, sizeof ln, f)) {
                if (ln[0] != '>') continue;
                ln[std::strcspn(ln, "\r\n")] = 0; const std::string k = ln + 3; ++n; const std::string a = m[0][k], b = m[1][k];
                if (a == b || (a == "s" && b == "s ") || ln[1] == 't') continue;                 // (t: map rows, each computer draws them for itself)
                if (ln[1] != 's') { const double x = a.size() > 1 ? std::atof(a.c_str() + 1) : 0, y = b.size() > 1 ? std::atof(b.c_str() + 1) : 0; if (std::fabs(x - y) <= 0.02 * std::max(1.0, std::fabs(x))) continue; }
                now[k] = a + "|" + b;
            }
            std::fclose(f);
            least = std::min(least, int(now.size()));
            if (!look) lasting = now; else for (auto e = lasting.begin(); e != lasting.end();) if (now.count(e->first)) ++e; else e = lasting.erase(e);
        }
        std::string which; for (auto& e : lasting) which += " " + e.first + "(" + e.second + ")";
        std::printf("       of %d shared values: at the quietest of three moments %d differ, in all three %d:%s\n", n, least, int(lasting.size()), which.substr(0, 900).c_str());
        check(least < 25 && lasting.size() < 12, "both cockpits show the same"); }
    const bool dcs = S->dcs; auto N = [](int s) { return ask(s, 'n', "") > 0.5; };
    if (dcs) check(N(0) == !S->udp && N(1) == !S->udp, S->udp ? "the direct link has been found and is used" : "everything goes through DCS's own connection");
    if (dcs && S->udp) {                                                         // the direct one dies: DCS's own goes on, nobody notices
        const double fly = P(0, "DA20_LINK_FLY"); ask(0, 'u', "", 1); ask(1, 'u', "", 1); wait(2.5);
        check(N(0) && N(1) && P(0, "DA20_LINK_MODE") == 1 && P(1, "DA20_LINK_MODE") == 2 && P(0, "DA20_LINK_FLY") == fly, "direct link dead: on through DCS, controls stay where they are");
        click(1, "sw_strobe", 1); wait(1.0); const bool on = both("DA20_SW_STROBE", 1); click(1, "sw_strobe", 0); wait(1.0); check(on && both("DA20_SW_STROBE", 0), "... and the right seat's switches work");
        ask(0, 'u', "", 0); ask(1, 'u', "", 0); wait(32.0); check(!N(0) && !N(1) && P(1, "DA20_LINK_MODE") == 2, "direct link back: it is taken again");
        ask(1, 'u', "", 1); wait(4.0); check(N(0) && N(1), "only one direction of it dead: both go through DCS"); ask(1, 'u', "", 0);
        // they gave it up at different moments. When one of them tries it again the other one has to come along, or they change to and fro for ever
        { double t0 = world(); int split = 0, flips = 0; bool was = true; while (world() - t0 < 62.0) { const bool x = N(0), y = N(1); if (x != y) ++split; if (x != was) { ++flips; was = x; } usleep(100000); }
          std::printf("       changes of way: %d, moments with different ways: %d\n", flips, split); check(!N(0) && !N(1) && flips == 1 && split < 6, "back again: both take it together and stay with it"); }
    }
    // interruption
    click(1, "trim_up", 1); wait(0.3); ask(0, 'l', "", 1.0); ask(1, 'l', "", 1.0); S->dcs = 0; wait(6.5);
    { const double a = P(0, "DA20_TRIM_SW"); check(P(0, "DA20_LINK_MODE") == 0 && a == 0, "connection cut: the left seat goes on alone, nothing stays pressed"); }
    check(P(1, "DA20_LINK_MODE") == 2, "right seat waits with the last picture");
    click(0, "sw_taxi", 1); ask(0, 'l', "", loss); ask(1, 'l', "", loss); S->dcs = dcs; wait(dcs ? 7.0 : 4.0);
    check(P(0, "DA20_LINK_MODE") == 1 && K(1, "sw_taxi") == 1 && both("DA20_SW_TAXI", 1), "connection back: right seat catches up");
    click(1, "sw_taxi", 0); wait(1.5); check(both("DA20_SW_TAXI", 0) && K(0, "sw_taxi") == 0, "... and can work again");
    if (dcs) std::printf("       %.1f kB through DCS in %.0f s\n", S->piped / 1024.0, world());
    ask(1, 'x', ""); wait(1.0); check(P(0, "DA20_LINK_MODE") == 0, "right seat leaves: left seat carries on alone");
    std::printf("messages, left:\n%smessages, right:\n%s", S->side[0].say, S->side[1].say);
    S->quit = 1; while (::wait(nullptr) > 0) {}
    std::printf(bad ? "FAILED: %d\n" : "ALL OK\n", bad);
    return bad ? 1 : 0;
}
