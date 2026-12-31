#include "../src/fm_core.h"
#include <cstdio>
using namespace da20;
int main(int argc, char** argv){
  Propeller p; if(argc>1) p.pitchIn=atof(argv[1]); if(argc>2) p.chordScale=atof(argv[2]); p.init();
  double rho=1.225, n=40.0, D=p.D;
  printf("pitch %.1f chordScale %.2f\n", p.pitchIn, p.chordScale);
  for(double J=0; J<=1.31; J+=0.1){
    double V=J*n*D; PropResult r;
    p.vi = 10;
    for(int i=0;i<60;i++) r=p.evaluate(p.axis*V, n*2*PI, rho, 340, 0.01);
    double CT=r.thrust/(rho*n*n*pow(D,4)), CP=r.torque*2*PI/(rho*n*n*pow(D,5));
    printf("J %.2f CT %.4f CP %.4f eta %.2f vi %.1f\n", J, CT, CP, CP>0?CT*J/CP:0, r.vInduced);
  }
}
