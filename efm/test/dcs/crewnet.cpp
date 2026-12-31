// The real DA20_EFM.dll in a stand-in for DCS (fake.cpp): the crew device is made, connected and used the way DCS does it, by two processes that can
// only reach each other through "DCS". usage: crewnet.exe <seat> <mod folder of this seat> <name of the shared memory>   (Makefile: make dcstest)
#include <windows.h>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
static HMODULE core, cb, dll; static int bad = 0;
template <class F> static F fn(HMODULE m, const char* n) { FARPROC p = GetProcAddress(m, n); if (!p) { std::printf("FAIL no %s\n", n); std::fflush(stdout); ExitProcess(2); } return reinterpret_cast<F>(reinterpret_cast<void*>(p)); }
static void check(bool ok, const char* t) { std::printf("  %s %s\n", ok ? "ok  " : "FAIL", t); std::fflush(stdout); if (!ok) ++bad; }
int main(int c, char** v) {
    if (c < 4) return 2;
    const int seat = atoi(v[1]); SetEnvironmentVariableA("FAKE_SEAT", v[1]); SetEnvironmentVariableA("FAKE_PIPE", v[3]); _putenv_s("FAKE_SEAT", v[1]); _putenv_s("FAKE_PIPE", v[3]);
    const bool linked = !getenv("FAKE_NEWER") && !getenv("FAKE_SINGLE") && !getenv("FAKE_NODEVICE");
    core = LoadLibraryA("edCore.dll"); cb = LoadLibraryA("CockpitBase.dll"); dll = LoadLibraryA("DA20_EFM.dll");
    if (!core || !cb || !dll) { std::printf("FAIL load %lu\n", GetLastError()); return 1; }
    auto H = fn<void* (*)(const char*)>(cb, "ed_cockpit_get_parameter_handle"); auto SN = fn<void (*)(void*, double)>(cb, "ed_cockpit_update_parameter_with_number");
    auto GN = fn<bool (*)(const void*, double&, bool)>(cb, "ed_cockpit_parameter_value_to_number");
    auto get = [&](const char* n) { double x = -99; GN(H(n), x, false); return x; }; auto set = [&](const char* n, double x) { SN(H(n), x); };
    fn<void (*)()>(dll, "ed_module_initialize")();
    auto create = fn<void* (*)(const char*)>(core, "fake_create"); auto destroy = fn<void (*)(void*)>(core, "fake_destroy");
    auto sim = fn<void (*)(double)>(dll, "ed_fm_simulate"); auto atm = fn<void (*)(double, double, double, double, double, double, double, double)>(dll, "ed_fm_set_atmosphere"); auto draw = fn<void (*)(float*, size_t)>(dll, "ed_fm_set_draw_args_v2");
    for (int mission = 0; mission < 2; ++mission) {                              // a second mission: DCS makes a new cockpit, the DLL stays
        fn<void (*)(const char*)>(dll, "ed_fm_set_plugin_data_install_path")(v[2]);
        fn<void (*)()>(dll, "ed_fm_hot_start_in_air")();
        void* dev = getenv("FAKE_NODEVICE") ? nullptr : create("DA20::avCrewNet");
        if (!getenv("FAKE_NODEVICE")) check(dev != nullptr, "DCS can make the device");
        void** t = dev ? *(void***)dev : nullptr;
        if (dev) { reinterpret_cast<void (*)(void*)>(t[7])(dev); reinterpret_cast<void (*)(void*, const void*, const void*)>(t[5])(dev, (void*)0x55, (void*)0x66); reinterpret_cast<void (*)(void*, int, float)>(t[4])(dev, 3001, 1); }
        set("DA20_LUA_ALIVE", 1); set("DA20_SEAT", seat + 1); set("DA20_IGNITION", 3); set("DA20_MIXTURE", 1); set("DA20_SW_BAT", seat == 0); set("DA20_FLAP_SW", seat == 0 ? 1 + mission : 0);
        float data[500] = {0}; int up = 0; double here = -1;
        if (seat == 0) fn<void (*)(int)>(cb, "fake_owner")(0);
        for (int i = 0; i < 700; ++i) {
            if (i == 400) here = get("DA20_LINK_HERE");
            if (i == 420 && seat == 1 && linked) { fn<void (*)(int, float)>(dll, "ed_fm_set_command")(1672, 1.0f); fn<void (*)(int)>(cb, "fake_owner")(1); fn<void (*)(int, float)>(dll, "ed_fm_set_command")(10111, 0.0f); }
            atm(300, 286, 339, 1.19, 97770, 0, 0, 0); sim(0.01); draw(data, 500);
            if (dev && i % 2 == 0) { reinterpret_cast<void (*)(void*)>(t[6])(dev); ++up; }
            if (dev && linked && i % 5 == 0) reinterpret_cast<bool (*)(void*, uint8_t, uint8_t, void*)>(t[12])(dev, uint8_t(1 - seat), 1, (void*)0x77);
            Sleep(10);
        }
        if (dev && !getenv("FAKE_NEWER")) check(fn<int (*)(int)>(cb, "fake_calls")(6) >= up, "the Lua device still gets its own updates");
        std::printf("  seat %d mission %d: link mode %g, state %g, flap switch %g, rpm %.0f\n", seat, mission, get("DA20_LINK_MODE"), get("DA20_LINK_STATE"), get("DA20_FLAP_SW"), get("DA20_RPM"));
        if (linked) check(get("DA20_LINK_MODE") == (seat ? 2 : 1) && get("DA20_FLAP_SW") == 1 + mission, "linked through DCS, the right seat sees the left one's switch");
        else check(get("DA20_LINK_MODE") == 0, "no link, and nothing breaks");
        if (linked) check(here == (seat ? 0 : 1) && get("DA20_LINK_HERE") == seat && get("DA20_LINK_FLY") == seat, "the right seat takes the controls: DCS's answer is followed on both sides");
        Sleep(seat ? 0 : 400);
        if (seat || !dev) { fn<void (*)()>(dll, "ed_fm_release")(); if (dev) destroy(dev); } else { destroy(dev); fn<void (*)()>(dll, "ed_fm_release")(); }   // (either order)
        if (dev && !getenv("FAKE_NEWER") && !getenv("FAKE_LESS")) check(fn<int (*)()>(cb, "fake_ended")() == mission + 1, "the cockpit closes cleanly, the connection with it");
        Sleep(seat ? 1400 : 1000);
    }
    fn<void (*)()>(dll, "ed_module_release")();
    check(create("DA20::avCrewNet") == nullptr, "taken out of DCS's list at the end");
    std::printf(bad ? "seat %d FAILED\n" : "seat %d ALL OK\n", seat); std::fflush(stdout);
    return bad ? 1 : 0;
}
