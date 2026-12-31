#include "../src/fm_core.h"
#include <cstdio>
using namespace da20;
static void isa(double h,double dT,Environment& e){e.T=288.15-0.0065*h+dT;e.p=101325*pow(1-0.0065*h/288.15,5.2559);e.rho=e.p/(R_AIR*e.T);e.a=sqrt(1.4*R_AIR*e.T);}
struct Step { double t; const char* what; };
void scenario(const char* name, double dT, double initialCHT_K, double primeSec, double crankThr, bool clearFlood=false){
  Aircraft ac; ac.unlimitedFuel=true; isa(0,dT,ac.env); ac.env.h_agl=0.9; ac.env.v_air=Vec3(0,0,0);
  ac.coldStart(); ac.engine.s.cht=initialCHT_K; ac.engine.s.oilT=std::min(initialCHT_K, 273.15+80); ac.mass=750;
  ac.sw.bat=true; ac.sw.gen=true; ac.sw.fuelPump=true; ac.sw.mixture=1.0; ac.sw.ignition=IGN_OFF;
  double t=0, dt=0.005; printf("== %s (OAT %+.0f C, CHT %.0f C, prime %.0f s)\n", name, ac.env.T-273.15, initialCHT_K-273.15, primeSec);
  // prime
  ac.sw.prime = primeSec>0; ac.in.throttle=1.0;
  for(; t<primeSec; t+=dt) ac.step(dt);
  ac.sw.prime=false; ac.in.throttle=crankThr;
  if(clearFlood){ ac.sw.mixture=0.0; ac.in.throttle=1.0; }
  ac.sw.ignition=IGN_START; double startT=t; bool started=false; double vmin=99;
  for(; t<startT+10; t+=dt){ ac.step(dt); vmin=std::min(vmin, ac.elec.busVolts);
     if(clearFlood && ac.engine.s.combustion>0.3){ ac.sw.mixture=1.0; ac.in.throttle=0.10; }
     if(ac.engine.s.running && ac.engine.s.rpm>600){ started=true; break;} }
  printf("   cranking %.1f s -> %s  (rpm %.0f, phi %.2f, wet fuel %.1f g, bus min %.1f V)\n", t-startT, started?"STARTED":"no start", ac.engine.s.rpm, ac.engine.s.phi, ac.engine.s.wetFuel*1000, vmin);
  ac.sw.ignition=IGN_BOTH; ac.sw.mixture=1.0; ac.in.throttle=0.10;
  for(double tt=0; tt<=300; tt+=dt){ ac.step(dt); if(started && (fabs(tt-5)<dt/2||fabs(tt-60)<dt/2||fabs(tt-180)<dt/2||fabs(tt-300)<dt/2))
     printf("   +%3.0fs: %4.0f rpm  MAP %4.1f  oilT %3.0fF oilP %3.0fpsi CHT %3.0fF EGT %4.0fF FP %4.1fpsi  bus %.1fV amps %+.1f GEN %s\n", tt, ac.engine.s.rpm, ac.engine.s.map/INHG,
       CtoF(ac.engine.s.oilT-273.15), ac.engine.s.oilP/PSI, CtoF(ac.engine.s.cht-273.15), CtoF(ac.engine.s.egtProbe-273.15), ac.engine.s.fuelP/PSI, ac.elec.busVolts, ac.elec.batteryAmps, ac.elec.genOnline?"on":"OFF"); }
}
int main(){
  scenario("cold start per AFM", 0, 288.15, 3.0, 0.06);
  scenario("cold start, no prime, 0C", -15, 273.15, 0.0, 0.06);
  scenario("cold start, no prime, 15C", 0, 288.15, 0.0, 0.06);
  scenario("hot engine, over-primed 8 s", 10, 273.15+150, 8.0, 0.06);
  scenario("hot engine, over-primed 8 s, flooded-engine procedure", 10, 273.15+150, 8.0, 0.06, true);
  scenario("hot engine, AFM warm start (prime 1.5 s)", 10, 273.15+150, 1.5, 0.08);
}
