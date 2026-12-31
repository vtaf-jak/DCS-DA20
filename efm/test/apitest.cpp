// smoke test of the exported API in the order DCS calls it (native build, no cockpit bridge)
#include <cstdio>
#include <cstddef>
#include <cmath>
extern "C" {
void ed_fm_set_plugin_data_install_path(const char*); void ed_fm_configure(const char*); void ed_fm_hot_start();
void ed_fm_set_internal_fuel(double); void ed_fm_set_atmosphere(double,double,double,double,double,double,double,double);
void ed_fm_set_surface(double,double,unsigned,double,double,double); void ed_fm_set_current_mass_state(double,double,double,double,double,double,double);
void ed_fm_set_current_state(double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double);
void ed_fm_set_current_state_body_axis(double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double,double);
void ed_fm_simulate(double); void ed_fm_add_local_force(double&,double&,double&,double&,double&,double&); void ed_fm_add_local_moment(double&,double&,double&);
bool ed_fm_change_mass(double&,double&,double&,double&,double&,double&,double&); double ed_fm_get_param(unsigned); void ed_fm_set_command(int,float);
void ed_fm_set_draw_args_v2(float*, size_t); size_t ed_fm_debug_watch(int,char*,size_t); void ed_fm_release();
}
int main(){
  ed_fm_set_plugin_data_install_path("x"); ed_fm_configure("x"); ed_fm_hot_start(); ed_fm_set_internal_fuel(50);
  double v=0; float args[600]={0}; char buf[512];
  ed_fm_set_command(2004, -1.0f); // full throttle
  for(int i=0;i<3000;i++){
    ed_fm_set_atmosphere(100,288,340,1.2,100000,0,0,0); ed_fm_set_surface(99.1,99.1,0,0,1,0);
    ed_fm_set_current_mass_state(780,0,0,0,900,1850,1150);
    ed_fm_set_current_state(0,0,0,v,0,0,0,100,0,0,0,0,0,0,0,0,0,0,1);
    ed_fm_set_current_state_body_axis(0,0,0,v,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0);
    ed_fm_simulate(0.005);
    double fx,fy,fz,px,py,pz,mx,my,mz; ed_fm_add_local_force(fx,fy,fz,px,py,pz); ed_fm_add_local_moment(mx,my,mz);
    double dm,a,b,c,d,e,f; while(ed_fm_change_mass(dm,a,b,c,d,e,f)){}
    if(i%1000==999){ ed_fm_set_draw_args_v2(args,600); ed_fm_debug_watch(0,buf,512);
      printf("t=%.1f F=(%.0f,%.0f,%.0f) M=(%.0f,%.0f,%.0f) rpm=%.0f brakeR=%.2f caster=%.0f arg407=%.2f\n  %s\n", (i+1)*0.005, fx,fy,fz,mx,my,mz,
        ed_fm_get_param(100), ed_fm_get_param(2021), ed_fm_get_param(2006), args[407], buf);}
  }
  ed_fm_release(); printf("released OK\n");
}
