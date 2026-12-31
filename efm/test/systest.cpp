// checks on systems and on the mass reported to DCS (what a player sees rather than what the aeroplane flies like)
#include "../src/fm_core.h"
#include <cstdio>
#include <cmath>
#include <cstring>
using namespace da20;
extern "C" {
void ed_fm_set_plugin_data_install_path(const char*); void ed_fm_configure(const char*); void ed_fm_hot_start_in_air();
void ed_fm_set_internal_fuel(double); void ed_fm_set_atmosphere(double,double,double,double,double,double,double,double);
void ed_fm_set_surface(double,double,unsigned,double,double,double); void ed_fm_set_current_mass_state(double,double,double,double,double,double,double);
void ed_fm_set_current_state(double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double);
void ed_fm_set_current_state_body_axis(double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double);
void ed_fm_simulate(double); bool ed_fm_change_mass(double&,double&,double&,double&,double&,double&,double&); double ed_fm_get_internal_fuel(); void ed_fm_release();
void ed_fm_refueling_add_fuel(double);
}
static int bad = 0;
static void check(const char* what, bool ok, const char* fmt = "", double a = 0, double b = 0) { std::printf("%-66s %s   ", what, ok ? "ok " : "BAD"); std::printf(fmt, a, b); std::printf("\n"); if (!ok) ++bad; }
struct Rig {
    Aircraft ac;
    Rig(bool air = true) {
        ac.init(); ac.env.T = 281; ac.env.a = 336; ac.env.p = 84300; ac.env.rho = 84300 / 287.05 / 281; ac.env.h_msl = 1500; ac.env.h_agl = 1500;
        ac.env.v_air = Vec3(55, -1.0, 0);
        ac.sw.bat = ac.sw.gen = ac.sw.avionics = true; ac.sw.ignition = IGN_BOTH; ac.sw.mixture = 1; ac.sw.fuelValveOpen = true; ac.sw.baroInHg = 29.92; ac.sw.stbyBaroInHg = 29.92;
        ac.hotStart(air); ac.in.throttle = 0.6;
    }
    void run(double s) { for (double t = 0; t < s; t += 0.005) ac.step(0.005); }
};
int main() {
    { Rig r; r.run(20); const double before = r.ac.air.vsFpm; double worst = 0;
      for (int i = 0; i < 100; ++i) { r.ac.sw.baroInHg += 0.01; r.run(0.05); worst = std::fmax(worst, std::fabs(r.ac.air.vsFpm - before)); }
      check("turning the baro knob does not move the climb indicator", worst < 5, "largest %.1f fpm", worst); }
    { Rig r; r.ac.elec.soc = 0.90; r.run(30); const double a0 = r.ac.elec.batteryAmps; r.run(3600); const double a1 = r.ac.elec.batteryAmps;
      check("battery charge current falls as it fills", a0 > 10 && a1 < 2.5 && a1 > 0, "%.1f A, an hour later %.1f A", a0, a1); }
    { Rig r; r.run(10); r.ac.setFailure("ENGINE_FAILURE", true); r.run(5);
      check("planned engine failure stops the engine", r.ac.engine.s.combustion < 0.01 && !r.ac.engine.s.running, "combustion %.2f, windmilling %.0f rpm", r.ac.engine.s.combustion, r.ac.engine.s.rpm);
      r.ac.repair(); r.ac.sw.ignition = IGN_START; r.run(3); r.ac.sw.ignition = IGN_BOTH; r.run(3); check("... and runs again after a repair", r.ac.engine.s.running, "%.0f rpm", r.ac.engine.s.rpm); }
    { Rig r; r.ac.immortal = true; r.ac.engine.s.cht = 620; r.ac.engine.s.chtHotTime = 200; r.ac.engine.s.overspeedTime = 50; r.run(20);
      check("immortal: no wear from heat and overspeed", r.ac.engine.s.damage == 0, "damage %.3f", r.ac.engine.s.damage); }
    { Rig r; r.ac.wingFlex = 0; r.run(6); double w1 = r.ac.wingFlex, peak = 0; r.ac.env.v_air = Vec3(55, -7.0, 0); for (int i = 0; i < 100; ++i) { r.ac.step(0.005); peak = std::fmax(peak, r.ac.wingFlex); }
      check("wings bend up in flight, more with g, and settle", w1 > 0.05 && w1 < 0.45 && peak > w1 * 1.5, "steady %.2f, pulling up %.2f of 0.40 m", w1, peak);
      Rig g(false); g.ac.env.v_air = Vec3(0, 0, 0); g.ac.env.h_agl = 0.9; g.ac.in.throttle = 0; g.run(8); check("wings at rest on the ground", std::fabs(g.ac.wingFlex) < 0.04, "%.3f", g.ac.wingFlex);
      Rig c; bool fin = true; for (int i = 0; i < 400; ++i) { c.ac.env.accel.y = i % 2 ? 300 : -300; c.ac.step(0.03); fin = fin && std::isfinite(c.ac.wingFlex) && std::fabs(c.ac.wingFlex) < 1.6; } check("wing bending stays bounded at slow frame rates", fin); }
    // hour meter: kept between two flights
    std::remove("/tmp/DA20_hours.txt");
    for (int flight = 0; flight < 2; ++flight) {
        ed_fm_set_plugin_data_install_path("/tmp"); ed_fm_configure(""); ed_fm_hot_start_in_air(); ed_fm_set_internal_fuel(60);
        for (int i = 0; i < 200 * 360; ++i) { ed_fm_set_atmosphere(1000, 281, 336, 1.1, 90000, 0, 0, 0); ed_fm_set_surface(0, 0, 0, 0, 1, 0); ed_fm_set_current_mass_state(600, 0, 0, 0, 900, 1850, 1150);
            ed_fm_set_current_state(0, 0, 0, 55, 0, 0, 0, 1000, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1); ed_fm_set_current_state_body_axis(0, 0, 0, 55, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0); ed_fm_simulate(0.005); }
        ed_fm_release();
        double h = -1, k = -1; if (FILE* f = std::fopen("/tmp/DA20_hours.txt", "r")) { if (std::fscanf(f, "%lf %*[^\n] %lf", &h, &k) != 2) h = -1; std::fclose(f); }
        check(flight ? "hour meter goes on where it stopped" : "hour meter after a flight of six minutes", std::fabs(h - 0.1 * (flight + 1)) < 0.002, "%.4f h", h);
        static double k0 = 0; check("... and so does the counter in the rpm gauge", k > 0.02 && (flight == 0 || std::fabs(k - 2 * k0) < 0.002), "%.4f h", k); k0 = k;
    }
    // a file from before that counter worked
    if (FILE* f = std::fopen("/tmp/DA20_hours.txt", "w")) { std::fputs("12.5000\nengine hours of the DA20 (Hobbs meter); change the number above to set the meter\n", f); std::fclose(f); }
    ed_fm_set_plugin_data_install_path("/tmp"); ed_fm_configure(""); ed_fm_hot_start_in_air(); ed_fm_set_internal_fuel(60);
    for (int i = 0; i < 200 * 60; ++i) { ed_fm_set_atmosphere(1000, 281, 336, 1.1, 90000, 0, 0, 0); ed_fm_set_current_mass_state(600, 0, 0, 0, 900, 1850, 1150);
        ed_fm_set_current_state(0, 0, 0, 55, 0, 0, 0, 1000, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1); ed_fm_set_current_state_body_axis(0, 0, 0, 55, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0); ed_fm_simulate(0.005); }
    ed_fm_release();
    { double h = -1, k = -1; if (FILE* f = std::fopen("/tmp/DA20_hours.txt", "r")) { if (std::fscanf(f, "%lf %*[^\n] %lf", &h, &k) != 2) h = -1; std::fclose(f); }
      check("older file with one number", std::fabs(h - 12.517) < 0.002 && k > 10.62 && k < 10.66, "%.4f h, %.4f h", h, k); }
    std::remove("/tmp/DA20_hours.txt");
    // the mass DCS ends up with
    for (int own = 0; own < 2; ++own) {
        ed_fm_set_plugin_data_install_path(""); ed_fm_configure(""); ed_fm_hot_start_in_air(); ed_fm_set_internal_fuel(60);
        double M = own ? 595 : 535, mx = 0;
        auto frame = [&] {
            ed_fm_set_atmosphere(1000, 281, 336, 1.1, 90000, 0, 0, 0); ed_fm_set_surface(0, 0, 0, 0, 1, 0); ed_fm_set_current_mass_state(M, M > 0 ? mx / M : 0, 0, 0, 900, 1850, 1150);
            ed_fm_set_current_state(0, 0, 0, 55, 0, 0, 0, 1000, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1); ed_fm_set_current_state_body_axis(0, 0, 0, 55, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
            ed_fm_simulate(0.005); double d, x, y, z, i, j, k; int n = 0; while (ed_fm_change_mass(d, x, y, z, i, j, k) && ++n < 50) { M += d; mx += d * x; } if (n >= 50) { check("mass reports end", false); std::exit(1); }
        };
        frame(); check(own ? "DCS counts the fuel itself: only the pilot is added" : "DCS starts from the empty weight: fuel and pilot are added", std::fabs(M - 675) < 0.1, "%.1f kg", M);
        for (int i = 0; i < 200 * 600; ++i) frame();
        check("ten minutes later", std::fabs(M - (615 + ed_fm_get_internal_fuel())) < 0.1, "%.1f kg, %.1f kg of fuel", M, ed_fm_get_internal_fuel());
        ed_fm_refueling_add_fuel(500); frame(); check("refuelled to full", std::fabs(M - (615 + 66.7)) < 0.2, "%.1f kg, centre of gravity %.3f m", M, mx / M);
        ed_fm_release();
    }
    std::printf("systems: %s\n", bad ? "PROBLEMS" : "ALL OK"); return bad;
}
