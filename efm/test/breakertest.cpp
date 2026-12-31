// circuit breakers: what each one takes away
#include "../src/fm_core.h"
#include <cstdio>
using namespace da20;
static int bad = 0;
static void check(const char* what, bool ok, const Electrical& e) {
    std::printf("%-62s %s  bus %.1f V  avionics %.1f V  battery %+.1f A  gen %s\n", what, ok ? "ok  " : "BAD ", e.busVolts, e.avVolts, e.batteryAmps,
                e.genOnline ? "on" : "off");
    if (!ok) ++bad;
}
int main() {
    Electrical e; Switches s; s.bat = s.gen = s.avionics = true; e.soc = 0.9;
    auto run = [&](double rpm, bool start, double sec = 2.0, double loads = 9.0) { for (double t = 0; t < sec; t += 0.01) e.step(0.01, s, rpm, loads, 5.0, start); };
    run(2000, false); check("cruise, everything in", e.genOnline && e.busVolts > 14 && e.avVolts > 14, e);
    s.cb[CB_MASTER_CTRL] = false; run(2000, false); check("MASTER CONTROL out: avionics relay drops", e.avVolts < 1 && e.busVolts > 14, e);
    s.cb[CB_MASTER_CTRL] = true; s.cb[CB_GEN_CONTROL] = false; run(2000, false);
    check("GEN CONTROL out: no field, battery carries the load", !e.genOnline && e.busVolts < 13 && e.batteryAmps < -5, e);
    s.cb[CB_GEN_CONTROL] = true; run(2000, false); check("GEN CONTROL back in: generator returns", e.genOnline, e);
    s.cb[CB_BATTERY] = false; run(2000, false); check("BATTERY out in flight: generator alone keeps the bus", e.genOnline && e.busVolts > 14 && e.batteryAmps == 0, e);
    run(2000, false, 2, 46); check("  more than 40 A: the bus sags", e.busVolts < 14 && e.busVolts > 9, e);
    s.gen = false; run(2000, false); s.gen = true; run(2000, false); check("  generator switched off and on: cannot restart, bus dead", !e.genOnline && e.busVolts == 0, e);
    s.cb[CB_BATTERY] = true; run(2000, false); check("BATTERY back in: all returns", e.genOnline && e.busVolts > 14, e);
    s.cb[CB_GEN] = false; run(2000, false); check("GEN out", !e.genOnline, e); s.cb[CB_GEN] = true;
    s.cb[CB_BATTERY] = false; run(0, true); check("engine stopped, BATTERY out: starter dead", !e.starterPowered && e.busVolts == 0, e);
    s.cb[CB_BATTERY] = true; run(0, true); check("engine stopped, all in: starter turns", e.starterPowered && e.busVolts > 8, e);
    s.cb[CB_STARTER] = false; run(0, true); check("START out: starter dead", !e.starterPowered, e);
    std::printf("%s\n", bad ? "FAILED" : "all ok");
    return bad;
}
