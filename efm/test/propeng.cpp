#include "../src/fm_core.h"
#include <cstdio>
using namespace da20;
static void isa(double h, double& rho,double& p,double& T,double& a){T=288.15-0.0065*h;p=101325*pow(1-0.0065*h/288.15,5.2559);rho=p/(R_AIR*T);a=sqrt(1.4*R_AIR*T);}
double rpmAt(Propeller& pr, double alt_ft, double V, double thr){
  Engine e; e.hotStart(288,2200); Environment env; isa(alt_ft*FT, env.rho, env.p, env.T, env.a);
  Switches sw; sw.bat=true; sw.ignition=IGN_BOTH; sw.mixture=1.0;
  double om=e.s.omega, fu; pr.vi=5;
  for(int i=0;i<3000;i++){ PropResult r=pr.evaluate(pr.axis*V, om, env.rho, env.a, 0.005);
    e.step(0.005, env, thr, sw, 14, false, false,false, 50, r.torque, pr.inertia, V, V+2*r.vInduced, om, fu);}
  return e.s.rpm;
}
int main(int argc,char**argv){
  Propeller p; p.pitchIn=atof(argv[1]); p.chordScale=atof(argv[2]); if(argc>3) p.staticTorqueGain=atof(argv[3]); if(argc>4) p.midJRelief=atof(argv[4]); p.init();
  double s=rpmAt(p,0,0.01,1), c=rpmAt(p,2000,75*KT*1.03,1), cr=rpmAt(p,2000,128*KT,1);
  printf("pitch %.1f chord %.2f kq %.2f : static %.0f  climb75 %.0f  128KTAS(full thr) %.0f\n",p.pitchIn,p.chordScale,p.staticTorqueGain,s,c,cr);
}
