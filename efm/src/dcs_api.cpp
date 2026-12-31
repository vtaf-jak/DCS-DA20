#include <ctime>
#include <chrono>
// DA20-C1 EFM - DCS World external flight model interface (ed_fm_* exports)
//
// Communication with the Lua cockpit is done through named cockpit parameters
// (CockpitBase.dll ed_cockpit_* functions, resolved at run time with GetProcAddress):
//   Lua -> EFM : switch positions  (DA20_SW_*, DA20_IGNITION, DA20_MIXTURE, DA20_CB_*_PULLED, ...)
//   EFM -> Lua : engine / electrical / air data / annunciators (DA20_RPM, DA20_BUS_V, DA20_IAS_KT, ...)
#include "fm_core.h"
#include "radio_link.h"
#include "crew_link.h"
#include "follow.h"
#include "taxiways.h"
#include "rain.h"
#include <atomic>
#include <memory>
#include <thread>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#ifdef _WIN32
#include <windows.h>
#define DA20_EXPORT extern "C" __declspec(dllexport)
#else
#define DA20_EXPORT extern "C" __attribute__((visibility("default")))
#endif

using namespace da20;

// ------------------------------------------------------------------------------------------
// ED FM API constants used here (values from wHumanCustomPhysicsAPI.h, ed_fm_param_enum)
// ------------------------------------------------------------------------------------------
enum : unsigned {
    P_ENGINE_1_RPM = 100, P_ENGINE_1_RELATED_RPM = 101, P_ENGINE_1_CORE_RPM = 102, P_ENGINE_1_CORE_RELATED_RPM = 103,
    P_ENGINE_1_THRUST = 104, P_ENGINE_1_RELATED_THRUST = 105, P_PROPELLER_1_RPM = 108, P_PROPELLER_1_PITCH = 109,
    P_PROPELLER_1_INTEGRITY = 111, P_ENGINE_1_TEMPERATURE = 112, P_ENGINE_1_OIL_PRESSURE = 113, P_ENGINE_1_FUEL_FLOW = 114,
    P_ENGINE_1_COMBUSTION = 115, P_PISTON_1_MAP = 116, P_ENGINE_1_STARTER_RELATED_RPM = 117,
    P_ENGINE_1_STARTER_RELATED_TORQUE = 118, P_ENGINE_1_TORQUE = 123, P_ENGINE_1_RELATIVE_TORQUE = 124,
    P_ENGINE_1_MIXTURE_ALPHA = 125, P_ENGINE_1_OPERABILITY = 126, P_ENGINE_1_FAN_PHASE = 127, P_ENGINE_1_GAIN = 128,
    P_SUSP_0_BRAKE = 2001, P_SUSP_0_POST_STATE = 2002, P_SUSP_0_UP_LOCK = 2003, P_SUSP_0_DOWN_LOCK = 2004,
    P_SUSP_0_WHEEL_YAW = 2005, P_SUSP_0_SELF_ATTITUDE = 2006, P_SUSP_STRIDE = 10,
    P_FUEL_INTERNAL = 2119, P_FUEL_TOTAL = 2120, P_FUEL_LOW_SIGNAL = 2121, P_ANTI_SKID = 2122,
    P_STICK_CENTRAL_PITCH = 2123, P_STICK_FACTOR_PITCH = 2124, P_STICK_SHAKE_AMP_PITCH = 2125, P_STICK_SHAKE_FREQ_PITCH = 2126,
    P_STICK_CENTRAL_ROLL = 2127, P_STICK_FACTOR_ROLL = 2128, P_STICK_SHAKE_AMP_ROLL = 2129, P_STICK_SHAKE_FREQ_ROLL = 2130,
};

// input command ids
enum : int {
    CMD_PITCH_AXIS = 2001, CMD_ROLL_AXIS = 2002, CMD_YAW_AXIS = 2003, CMD_THROTTLE_AXIS = 2004, CMD_THROTTLE_LEFT_AXIS = 2005,
    CMD_PITCH_DOWN_START = 193, CMD_PITCH_DOWN_STOP = 194, CMD_PITCH_UP_START = 195, CMD_PITCH_UP_STOP = 196,
    CMD_ROLL_LEFT_START = 197, CMD_ROLL_LEFT_STOP = 198, CMD_ROLL_RIGHT_START = 199, CMD_ROLL_RIGHT_STOP = 200,
    CMD_RUDDER_LEFT_START = 201, CMD_RUDDER_LEFT_STOP = 202, CMD_RUDDER_RIGHT_START = 203, CMD_RUDDER_RIGHT_STOP = 204,
    CMD_THROTTLE_UP = 1032, CMD_THROTTLE_DOWN = 1033, CMD_THROTTLE_STOP = 1034,
    CMD_WHEELBRAKE_ON = 74, CMD_WHEELBRAKE_OFF = 75,
    // custom DA20 commands (defined in Cockpit/Scripts/command_defs.lua, sent without a cockpit device)
    CMD_DA20_BRAKE_L_AXIS = 10101, CMD_DA20_BRAKE_R_AXIS = 10102, CMD_DA20_BRAKE_BOTH_AXIS = 10103,
    CMD_DA20_BRAKE_L_ON = 10104, CMD_DA20_BRAKE_L_OFF = 10105, CMD_DA20_BRAKE_R_ON = 10106, CMD_DA20_BRAKE_R_OFF = 10107,
    CMD_DA20_THROTTLE_SET = 10110,   // value 0..1 from the clickable throttle in the cockpit
    // C, "take the controls": DCS's own request goes out when the key is pressed (iCommandNetCrewRequestControl), ours when it is let go. Whichever is seen here
    // first counts; it is not certain that a flight model gets to see DCS's.
    CMD_NET_REQUEST = 1672, CMD_DA20_TAKE = 10111,
};

// ------------------------------------------------------------------------------------------
// Cockpit parameter bridge
// ------------------------------------------------------------------------------------------
namespace {
typedef void* (*PFN_GET_HANDLE)(const char*);
typedef void (*PFN_UPDATE_NUMBER)(void*, double);
typedef bool (*PFN_TO_NUMBER)(const void*, double&, bool);
typedef bool (*PFN_TO_STRING)(const void*, char*, unsigned);
typedef void (*PFN_UPDATE_STRING)(void*, const char*);
#ifdef DA20_TEST
}
extern da20::ParamApi g_testApi;           // the offline test supplies the cockpit parameters
namespace {
#endif

struct Param {
    const char* name;
    void* h = nullptr;
};

struct Bridge {
    PFN_GET_HANDLE getHandle = nullptr;
    PFN_UPDATE_NUMBER update = nullptr;
    PFN_TO_NUMBER toNumber = nullptr;
    PFN_TO_STRING toText = nullptr;
    PFN_UPDATE_STRING updateText = nullptr;
    bool tried = false, ok = false;
    void init() {
        if (ok || tried) return;
        tried = true;
#ifdef _WIN32
        HMODULE dll = GetModuleHandleA("CockpitBase.dll");
        if (!dll) { tried = false; return; }   // not loaded yet: retry next frame
        getHandle = reinterpret_cast<PFN_GET_HANDLE>(reinterpret_cast<void*>(GetProcAddress(dll, "ed_cockpit_get_parameter_handle")));
        update = reinterpret_cast<PFN_UPDATE_NUMBER>(reinterpret_cast<void*>(GetProcAddress(dll, "ed_cockpit_update_parameter_with_number")));
        toNumber = reinterpret_cast<PFN_TO_NUMBER>(reinterpret_cast<void*>(GetProcAddress(dll, "ed_cockpit_parameter_value_to_number")));
        toText = reinterpret_cast<PFN_TO_STRING>(reinterpret_cast<void*>(GetProcAddress(dll, "ed_cockpit_parameter_value_to_string")));
        updateText = reinterpret_cast<PFN_UPDATE_STRING>(reinterpret_cast<void*>(GetProcAddress(dll, "ed_cockpit_update_parameter_with_string")));
        ok = getHandle && update && toNumber;
#elif defined(DA20_TEST)
        getHandle = g_testApi.handle; update = g_testApi.setNum; toNumber = g_testApi.getNum; toText = g_testApi.getText; updateText = g_testApi.setText;
        ok = getHandle && update && toNumber;
#endif
    }
    void* handle(Param& p) {
        if (!ok) return nullptr;
        if (!p.h) p.h = getHandle(p.name);
        return p.h;
    }
    double get(Param& p, double def) {
        void* h = handle(p);
        if (!h) return def;
        double v = def;
        if (!toNumber(h, v, false)) return def;
        return v;
    }
    std::string text(Param& p) {
        void* h = handle(p);
        if (!h || !toText) return {};
        static char buf[4096];
        buf[0] = 0;
        if (!toText(h, buf, sizeof buf - 1)) return {};
        buf[sizeof buf - 1] = 0;
        return buf;
    }
    // an address written by a Lua device as "p<hex digits>" (the letter keeps DCS from turning it into a number)
    uintptr_t address(Param& p) {
        void* h = handle(p);
        if (!h || !toText) return 0;
        char buf[64] = {0};
        if (!toText(h, buf, sizeof buf - 1) || buf[0] != 'p') return 0;
        uintptr_t v = 0;
        for (const char* c = buf + 1; *c; ++c) {
            int d = *c >= '0' && *c <= '9' ? *c - '0' : (*c >= 'a' && *c <= 'f' ? *c - 'a' + 10 : (*c >= 'A' && *c <= 'F' ? *c - 'A' + 10 : -1));
            if (d < 0) return 0;
            v = (v << 4) | uintptr_t(d);
        }
        return v;
    }
    void set(Param& p, double v) {
        void* h = handle(p);
        if (h) update(h, v);
    }
};

Bridge g_bridge;

// ---- inputs written by Lua ----
Param pi_bat{"DA20_SW_BAT"}, pi_gen{"DA20_SW_GEN"}, pi_av{"DA20_SW_AVMASTER"}, pi_pump{"DA20_SW_FUELPUMP"},
    pi_prime{"DA20_SW_PRIME"}, pi_ign{"DA20_IGNITION"}, pi_mix{"DA20_MIXTURE"}, pi_valve{"DA20_FUEL_VALVE_CLOSED"},
    pi_altair{"DA20_ALT_AIR"}, pi_flapsw{"DA20_FLAP_SW"}, pi_trimsw{"DA20_TRIM_SW"}, pi_park{"DA20_PARK_BRAKE"},
    pi_nav{"DA20_SW_NAV"}, pi_strobe{"DA20_SW_STROBE"}, pi_land{"DA20_SW_LAND"}, pi_taxi{"DA20_SW_TAXI"}, pi_map{"DA20_SW_MAP"},
    pi_instlt{"DA20_INST_LT"}, pi_canopy{"DA20_CANOPY"}, pi_latch{"DA20_CANOPY_LATCH"}, pi_baro{"DA20_BARO_INHG"}, pi_stbybaro{"DA20_STBY_BARO_INHG"},
    pi_luaAlive{"DA20_LUA_ALIVE"};
// radio link: device objects, what the GNS 430W / SL40 / GMA 340 want, push-to-talk
Param pi_objCom1{"DA20_OBJ_COM1"}, pi_objCom2{"DA20_OBJ_COM2"}, pi_objIcom{"DA20_OBJ_ICOM"},
    pi_com1Mhz{"DA20_COM1_MHZ"}, pi_com2Mhz{"DA20_COM2_MHZ"}, pi_com1Rx{"DA20_COM1_RX"}, pi_com2Rx{"DA20_COM2_RX"},
    pi_com1Tx{"DA20_COM1_TX"}, pi_com2Tx{"DA20_COM2_TX"}, pi_com1Pwr{"DA20_COM1_PWR"}, pi_com2Pwr{"DA20_COM2_PWR"},
    pi_com1Vol{"DA20_COM1_VOL"}, pi_com2Vol{"DA20_COM2_VOL"}, pi_ptt{"DA20_PTT_SEQ"},
    pi_com1RxR{"DA20_R_COM1_RX"}, pi_com2RxR{"DA20_R_COM2_RX"}, pi_com1TxR{"DA20_R_COM1_TX"}, pi_com2TxR{"DA20_R_COM2_TX"},     // the same for the right seat
    po_link{"DA20_RADIO_LINK"}, po_tuneSeq{"DA20_COM_TUNE_SEQ"}, po_tuneCom{"DA20_COM_TUNE_COM"}, po_tuneMhz{"DA20_COM_TUNE_MHZ"};
std::vector<Param> pi_cb;

// ---- outputs ----
Param po_rpm{"DA20_RPM"}, po_map{"DA20_MAP_INHG"}, po_ff{"DA20_FF_GPH"}, po_oilT{"DA20_OIL_T_F"},
    po_oilP{"DA20_OIL_P_PSI"}, po_cht{"DA20_CHT_F"}, po_egt{"DA20_EGT_F"}, po_fuelP{"DA20_FUEL_P_PSI"},
    po_fuelQ{"DA20_FUEL_QTY_GAL"}, po_busV{"DA20_BUS_V"}, po_avV{"DA20_AV_BUS_V"}, po_amps{"DA20_AMPS"},
    po_genFail{"DA20_ANN_GEN"}, po_lowFuel{"DA20_ANN_LOW_FUEL"}, po_starter{"DA20_STARTER_ENGAGED"},
    po_ias{"DA20_IAS_KT"}, po_cas{"DA20_CAS_KT"}, po_tas{"DA20_TAS_KT"}, po_alt{"DA20_ALT_FT"},
    po_palt{"DA20_PALT_FT"}, po_stbyAlt{"DA20_STBY_ALT_FT"}, po_vs{"DA20_VS_FPM"}, po_oat{"DA20_OAT_C"},
    po_aoa{"DA20_AOA_DEG"}, po_slip{"DA20_SLIP"}, po_flap{"DA20_FLAP_POS"}, po_trim{"DA20_TRIM_POS"},
    po_horn{"DA20_STALL_HORN"}, po_thr{"DA20_THROTTLE_POS"}, po_stickP{"DA20_STICK_PITCH"},
    po_stickR{"DA20_STICK_ROLL"}, po_ped{"DA20_PEDALS"}, po_brkL{"DA20_BRAKE_L"}, po_brkR{"DA20_BRAKE_R"},
    po_running{"DA20_ENGINE_RUNNING"}, po_hobbs{"DA20_HOBBS"}, po_tach{"DA20_TACH_HOURS"}, po_gs{"DA20_G"}, po_failAhrs{"DA20_FAIL_AHRS"},
    po_failAdc{"DA20_FAIL_ADC"}, po_combust{"DA20_COMBUSTION"}, po_vib{"DA20_VIBRATION"},
    po_flapMoving{"DA20_FLAP_MOVING"}, po_soc{"DA20_BAT_SOC"}, po_tat{"DA20_TAT_C"}, po_fuelKg{"DA20_FUEL_KG"}, po_wow{"DA20_WOW"}, po_canopyGone{"DA20_CANOPY_GONE"},
    po_rpmInd{"DA20_RPM_IND"}, po_impact{"DA20_IMPACT_SEQ"}, po_strike{"DA20_PROP_STRIKE"}, po_rain{"DA20_RAIN"},
    po_crack{"DA20_CRACK_SEQ"}, po_flapJam{"DA20_FLAP_JAM"}, po_flutter{"DA20_FLUTTER"}, po_strain{"DA20_STRAIN"}, po_wingGone{"DA20_WING_GONE"}, po_mass{"DA20_MASS_KG"}, po_nx{"DA20_NX"}, po_ny{"DA20_NY"}, po_nz{"DA20_NZ"},
    po_behind{"DA20_LUA_BEHIND"}, po_txwN{"DA20_TXW_N"}, po_txwSeq{"DA20_TXW_SEQ"};
Param pi_txwReq{"DA20_TXW_REQ"};
// weights set in the mission editor (AddPropAircraft in DA20-C1.lua), handed on by Systems/clock.lua
Param pi_wPilot{"DA20_W_PILOT"}, pi_wRight{"DA20_W_RIGHT"}, pi_wBag{"DA20_W_BAG"};
// flight plan catalog of the GNS 430W (Systems/gns_fpl.lua): map name, one plan to store with its number, when to store it
Param pi_fplMap{"DA20_FPL_MAP"}, pi_fplW{"DA20_FPL_W"}, pi_fplSeq{"DA20_FPL_WSEQ"}, po_fplReady{"DA20_FPL_READY"}, po_fplAck{"DA20_FPL_ACK"};

// shared cockpit (crew_link.h): seat from the scripts (1 left, 2 right, 0 not known); what the link tells them
Param pi_ctlReq{"DA20_CTL_REQ"};           // counts the presses of "take the controls" (C)
Param pi_ctlPrio{"DA20_CTL_PRIO"};         // NetCrewControlPriority of the mission + 1000 (0: not known)
Param pi_seat{"DA20_SEAT"}, po_linkMode{"DA20_LINK_MODE"}, po_linkFly{"DA20_LINK_FLY"}, po_linkState{"DA20_LINK_STATE"};
Param po_linkHere{"DA20_LINK_HERE"}, po_linkKey{"DA20_LINK_KEY"};      // this computer moves the aircraft; presses of C that came past the scripts

Aircraft* g_ac = nullptr;
RadioLink g_radio;
bool g_radioInit = false;
double g_radioT = 0.0, g_radioNext = 0.0, g_pttSeq = -1.0, g_tuneSeq = 0.0;
std::string g_installPath;
double g_canopyLatch = 0.0;            // canopy levers: 0 forward (locked) .. 1 back
double g_strut[3] = {0, 0, 0};         // strut arguments as DCS set them (nose, left, right)

// pilot input state
double g_pitchAxis = 0, g_rollAxis = 0, g_yawAxis = 0;
int g_pitchKey = 0, g_rollKey = 0, g_yawKey = 0, g_thrKey = 0;
double g_pitchKeyVal = 0, g_rollKeyVal = 0, g_yawKeyVal = 0;
double g_throttle = 0.0;
double g_brakeL = 0, g_brakeR = 0;
bool g_toeBrakes = false;              // the pilot has toe brakes of his own (axis or key): no brake help from the pedals
bool g_brakeKeyL = false, g_brakeKeyR = false;
bool g_hotStartPending = false, g_hotStartAir = false, g_coldStartPending = false;
double g_px = 0, g_py = 0, g_pz = 0, g_surfaceH = 0, g_vxw = 0, g_vyw = 0, g_vzw = 0;

// What the air does to the instruments. The computer that only watches is shown the aircraft through a filter: speed and attitude do not fit together there,
// so its own angle of attack and accelerations are wrong and airspeed, compass, ball and stall horn would jump about. It takes these from the one that flies.
constexpr int kAirN = 11;
struct AirSeen { double v[kAirN] = {0}; };
// ---- shared cockpit ----
CrewLink g_crew;
struct Crew {
    bool begun = false;                    // link started for this aircraft
    int seat = -1;                         // 0 left, 1 right
    bool flying = true;                    // DCS lets this computer move the aircraft (it never changes with the "you have control" message)
    bool hold = true;                      // this player has the controls: his stick counts, here or, through the link, on the other computer
    int ctlSeat = 0; uint16_t ctlVer = 0;  // who has them, as agreed between the two (crew_link.h)
    double reqSeen = -1;                   // presses of the C key already answered
    int key = 0; double keyAt = -1e9;      // presses that came from DCS's input directly
    int dcs = -1; double askedAt = -1, gotAt = -1; bool told = false, mustAsk = false;                      // what DCS says about the aircraft (CrewLink::dcsMaster); C pressed, waiting for DCS
    int priority = -99;                    // the mission's NetCrewControlPriority, for the log
    PilotInput stick; bool haveStick = false; double stickAt = -1;             // the other player's stick, while he has the controls
    double cmd[3] = {0, 0, 0}, fly[3] = {0, 0, 0}; bool flyOn = false;         // pitch, roll, yaw as he wants the aircraft to get them (follow.h), and as it gets them
    PilotInput shown;                      // where the controls stand on this computer
    int mode = 0;                          // 0 alone, 1 connected and the systems run here (left seat), 2 the systems are the left seat's
    double otherSince = -1, otherLast = -1; // exterior marker of the other seat: DCS shows us the other player's aircraft
    double markerIn = 0;
    double takeT = -1e9;                   // when we got the controls
    double fromPitch = 0, fromRoll = 0, fromYaw = 0;
    bool thrSoft = false, thrMoved = false; double thrHold = 0, thrRef = 0;   // throttle carried over from the other player
    AirSeen airTo, airNow;                 // (watching) speed, compass forces ... of the computer that flies: as last heard, and as shown
    PilotInput remote; bool haveRemote = false; double remoteAt = -1;
    unsigned axisCmds = 0; double nextNote = 0;
    double lastNow = -1;                   // the previous step
    // DCS also hands the stick of the pilot in the left seat to the flight model of the right seat, 20 times a second (pitch, roll, yaw, left
    // throttle, always in this row). It would overwrite the stick of this player whenever he holds it still.
    struct Axis { int cmd = 0; double before = 0; unsigned step = 0; } axis[3]; int axisN = 0; unsigned steps = 0, foreign = 0;
    // a stick that works through the link and DCS's slow picture of the aircraft (follow.h)
    FollowInverse inv[3]; bool invOn = false; double invAt = 0; double sent[3] = {0, 0, 0};
    bool followRead = false; double followSaved = -1e9;
    std::FILE* record = nullptr; int recordLines = 0; double recordAt = 0, recordFlush = 0;
};
Crew g_c;
FollowMeter g_follow;
constexpr size_t kSeatArg = 451;           // exterior argument (nothing is animated by it): which seat's player has the controls
double linkNow() {
    static const auto t0 = std::chrono::steady_clock::now();
    return std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
}

// everything the other player's copy needs to carry on from here, as a row of numbers
struct FmPack {
    float* v; int n = 0;
    void operator()(double& x) { v[n++] = float(x); }
    void operator()(int& x) { v[n++] = float(x); }
    void operator()(bool& x) { v[n++] = x ? 1.0f : 0.0f; }
};
struct FmUnpack {
    const float* v; int n = 0;
    void operator()(double& x) { x = v[n++]; }
    void operator()(int& x) { x = int(std::lround(clamp(double(v[n++]), -1e6, 1e6))); }
    void operator()(bool& x) { x = v[n++] > 0.5f; }
};
template <class F> void fmFields(Aircraft& a, PilotInput& in, F& f) {
    f(in.pitch); f(in.roll); f(in.yaw); f(in.throttle); f(in.brakeL); f(in.brakeR);
    EngineState& e = a.engine.s;
    f(e.omega); f(e.rpm); f(e.map); f(e.airFlow); f(e.fuelFlow); f(e.phi); f(e.torqueBrake); f(e.powerBrake); f(e.combustion); f(e.running);
    f(e.cht); f(e.oilT); f(e.egt); f(e.egtProbe); f(e.oilP); f(e.fuelP); f(e.wetFuel); f(e.lineFuel); f(e.starterTorque); f(e.starterEngaged);
    f(e.damage); f(e.chtHotTime); f(e.oilHotTime); f(e.overspeedTime); f(e.seized); f(e.roughness);
    f(a.elec.soc); f(a.elec.busVolts); f(a.elec.avVolts); f(a.elec.batteryAmps); f(a.elec.genAmps); f(a.elec.loadAmps); f(a.elec.genOnline);
    f(a.elec.starterPowered); f(a.elec.genFail);
    f(a.prop.vi); f(a.prop.integrity); f(a.prop.strike);
    f(a.fuelKg); f(a.flapPos); f(a.trimPos); f(a.hobbsHours); f(a.tachHours); f(a.canopyGone); f(a.impactCount); f(a.stallAsym);
    f(a.brakeL); f(a.brakeR); f(a.buffet); f(a.unlimitedFuel);
    for (int k = 0; k < 2; ++k) { f(a.wingGone[k]); f(a.flapGone[k]); f(a.breakAge[k]); }
    f(a.flapJam); f(a.strain); f(a.flutter); f(a.crackCount);
    Failures& x = a.fail;
    f(x.engine); f(x.magL); f(x.magR); f(x.mechPump); f(x.elecPump); f(x.generator); f(x.flapMotor); f(x.trimRunaway); f(x.pitotBlocked);
    f(x.staticBlocked); f(x.ahrs); f(x.adc); f(x.roughEngine);
    f(a.engine.magLFail); f(a.engine.magRFail); f(a.engine.mechPumpFail); f(a.engine.rough);
}

// ... the same of this aircraft
static void airOf(Aircraft& a, double* (&f)[kAirN]) {
    double* q[kAirN] = {&a.air.ias, &a.air.cas, &a.air.tas, &a.air.vsFilt, &a.alphaDeg, &a.slipBall, &a.nBody.x, &a.nBody.y, &a.nBody.z, &a.gForce, &a.stallHorn};
    for (int i = 0; i < kAirN; ++i) f[i] = q[i];
}

Aircraft& ac() {
    if (!g_ac) {
        g_ac = new Aircraft();
        pi_cb.clear();
        static std::vector<std::string> names;
        names.clear();
        for (int i = 0; i < CB_COUNT; ++i) names.push_back(std::string("DA20_CB_") + kBreakerNames[i] + "_PULLED");
        for (int i = 0; i < CB_COUNT; ++i) pi_cb.push_back(Param{names[i].c_str()});
    }
    return *g_ac;
}

double axisToUnit(double v) { return clamp(0.5 * (v + 1.0), 0.0, 1.0); }

void readCockpit(Aircraft& a) {
    Bridge& b = g_bridge;
    b.init();
    Switches& s = a.sw;
    // if the Lua cockpit isn't running (e.g. no cockpit scripts) keep sensible "ready to fly" defaults
    if (!b.ok || b.get(pi_luaAlive, 0.0) < 0.5) {
        s.bat = s.gen = s.avionics = true;
        s.ignition = IGN_BOTH; s.mixture = 1.0; s.fuelValveOpen = true;
        return;
    }
    s.bat = b.get(pi_bat, 0) > 0.5;
    s.gen = b.get(pi_gen, 0) > 0.5;
    s.avionics = b.get(pi_av, 0) > 0.5;
    s.fuelPump = b.get(pi_pump, 0) > 0.5;
    s.prime = b.get(pi_prime, 0) > 0.5;
    s.ignition = (int)std::lround(clamp(b.get(pi_ign, 0), 0.0, 4.0));
    s.mixture = clamp(b.get(pi_mix, 0), 0.0, 1.0);
    s.fuelValveOpen = b.get(pi_valve, 0) < 0.5;
    s.altAir = b.get(pi_altair, 0) > 0.5;
    s.flapSwitch = (int)std::lround(clamp(b.get(pi_flapsw, 0), 0.0, 2.0));
    double t = b.get(pi_trimsw, 0);
    s.trimSwitch = t > 0.5 ? 1 : (t < -0.5 ? -1 : 0);
    s.parkingBrake = b.get(pi_park, 0) > 0.5;
    s.nav = b.get(pi_nav, 0) > 0.5;
    s.strobe = b.get(pi_strobe, 0) > 0.5;
    s.landing = b.get(pi_land, 0) > 0.5;
    s.taxi = b.get(pi_taxi, 0) > 0.5; s.map = b.get(pi_map, 0) > 0.5;
    s.instLights = clamp(b.get(pi_instlt, 0), 0.0, 1.0);
    s.canopy = clamp(b.get(pi_canopy, 0), 0.0, 1.0);
    g_canopyLatch = clamp(b.get(pi_latch, 0), 0.0, 1.0);
    double baro = b.get(pi_baro, 29.92); if (baro < 25.0) baro = 29.92;
    double sbaro = b.get(pi_stbybaro, 29.92); if (sbaro < 25.0) sbaro = 29.92;
    s.baroInHg = baro; s.stbyBaroInHg = sbaro;
    for (int i = 0; i < CB_COUNT; ++i) s.cb[i] = b.get(pi_cb[i], 0) < 0.5;
}

#ifdef _WIN32
void* cockpitSymbol(const char* name) {
    HMODULE dll = GetModuleHandleA("CockpitBase.dll");
    return dll ? reinterpret_cast<void*>(GetProcAddress(dll, name)) : nullptr;
}
bool memoryReadable(const void* p, size_t bytes) {
    const char* a = static_cast<const char*>(p);
    const char* end = a + bytes;
    while (a < end) {
        MEMORY_BASIC_INFORMATION m;
        if (!VirtualQuery(a, &m, sizeof m)) return false;
        if (m.State != MEM_COMMIT || (m.Protect & (PAGE_NOACCESS | PAGE_GUARD)) || m.Protect == 0) return false;
        a = static_cast<const char*>(m.BaseAddress) + m.RegionSize;
    }
    return true;
}
#endif

// COM1 / COM2 of the cockpit <-> DCS's radio devices, 10 times a second
void updateRadios(double dt) {
    Bridge& b = g_bridge;
    if (!b.ok) return;
    g_radioT += dt;
    if (!g_radioInit) {
        g_radioInit = true;
#ifdef _WIN32
        RadioPlatform p;
        p.symbol = cockpitSymbol; p.readable = memoryReadable;
        g_radio.setPlatform(p);
#endif
        if (!g_installPath.empty()) g_radio.setLogPath(g_installPath + "/DA20_radio.log");
    }
    const double ptt = b.get(pi_ptt, 0.0);
    if (g_pttSeq < 0.0) g_pttSeq = ptt;
    if (ptt != g_pttSeq) { g_pttSeq = ptt; g_radio.openMenu(); }
    if (g_radioT < g_radioNext) return;
    g_radioNext = g_radioT + 0.1;
    if (g_radioT < 1.0) return;                                 // let every cockpit device finish starting
    if (!g_radio.linked() && !g_radio.failed())
        g_radio.offerObjects(b.address(pi_objCom1), b.address(pi_objCom2), b.address(pi_objIcom));
    ComState c1, c2;
    c1.power = b.get(pi_com1Pwr, 0) > 0.5; c2.power = b.get(pi_com2Pwr, 0) > 0.5;
    const bool right = b.get(po_linkMode, 0) > 1.5;              // right seat of a shared cockpit: the audio panel may give it other radios
    c1.receive = b.get(right ? pi_com1RxR : pi_com1Rx, 0) > 0.5; c2.receive = b.get(right ? pi_com2RxR : pi_com2Rx, 0) > 0.5;
    c1.transmit = b.get(right ? pi_com1TxR : pi_com1Tx, 0) > 0.5; c2.transmit = b.get(right ? pi_com2TxR : pi_com2Tx, 0) > 0.5;
    c1.mhz = b.get(pi_com1Mhz, 0); c2.mhz = b.get(pi_com2Mhz, 0);
    c1.volume = clamp(b.get(pi_com1Vol, 0), 0.0, 1.0); c2.volume = clamp(b.get(pi_com2Vol, 0), 0.0, 1.0);
    const int tuned = g_radio.update(g_radioT, c1, c2);
    if (tuned) { b.set(po_tuneCom, tuned); b.set(po_tuneMhz, g_radio.tunedMhz()); b.set(po_tuneSeq, ++g_tuneSeq); }
    b.set(po_link, g_radio.linked() ? 1.0 : (g_radio.failed() ? -1.0 : 0.0));
}

void writeCockpit(Aircraft& a) {
    Bridge& b = g_bridge;
    if (!b.ok) return;
    const EngineState& e = a.engine.s;
    // the electric gauges hang on four small breakers; a needle that loses its power falls back to its stop within a second
    const bool bus = a.elec.busVolts > 8.0;
    const bool pChtAmp = bus && a.sw.cb[CB_ENG_INST], pPress = bus && a.sw.cb[CB_FUEL_PRESS];
    const bool pEgtOilT = bus && a.sw.cb[CB_EGT], pQty = bus && a.sw.cb[CB_FUEL_QTY];
    // (rest values: blender/n227_layout.py, DIALS "off")
    static double nT = 0.0, nOilT = 20.0, nOilP = -8.0, nCht = 60.0, nEgt = 500.0, nFuelP = -1.5, nQty = -2.0, nAmps = -75.0;
    const double dtn = clamp(a.simTime - nT, 0.0, 0.5);
    if (a.simTime < nT) nT = 0.0;
    nT = a.simTime;
    auto needle = [&](double& n, double target, double lo) { n = lag(n, std::max(target, lo), 0.30, dtn); return n; };
    b.set(po_rpm, e.rpm);
    b.set(po_rpmInd, std::max(0.0, e.rpm + a.tachError));   // mechanical tach - works without power
    b.set(po_impact, a.impactCount);
    b.set(po_strike, a.prop.strike);
    const double flutter = a.needleShake * a.prop.strike;   // bent propeller: every engine needle trembles
    b.set(po_map, e.map / INHG);
    b.set(po_ff, bus ? e.fuelFlow * 3600.0 / AVGAS_KG_PER_L / USG : 0.0);
    b.set(po_oilT, needle(nOilT, pEgtOilT ? CtoF(e.oilT - 273.15) : 20.0, 20.0));
    b.set(po_oilP, needle(nOilP, pPress ? e.oilP / PSI : -8.0, -8.0) + (pPress ? 9.0 * flutter : 0.0));
    b.set(po_cht, needle(nCht, pChtAmp ? CtoF(e.cht - 273.15) : 60.0, 60.0) + (pChtAmp ? 12.0 * flutter : 0.0));
    b.set(po_egt, needle(nEgt, pEgtOilT ? CtoF(e.egtProbe - 273.15) : 500.0, 500.0) + (pEgtOilT ? 45.0 * flutter : 0.0));
    b.set(po_fuelP, needle(nFuelP, pPress ? e.fuelP / PSI : -1.5, -1.5) + (pPress ? 1.6 * flutter : 0.0));
    double qty = std::max(0.0, (a.fuelKg - Aircraft::kFuelUnusableKg) / AVGAS_KG_PER_L / USG);
    b.set(po_fuelQ, needle(nQty, pQty ? qty : -2.0, -2.0));
    b.set(po_fuelKg, a.fuelKg);
    b.set(po_busV, a.elec.busVolts);
    b.set(po_avV, a.elec.avVolts);
    b.set(po_amps, needle(nAmps, pChtAmp ? a.elec.batteryAmps : -75.0, -75.0));
    b.set(po_soc, a.elec.soc);
    b.set(po_genFail, (a.sw.bat && !a.elec.genOnline) ? 1.0 : 0.0);
    b.set(po_lowFuel, (a.lowFuel && pQty) ? 1.0 : 0.0);
    b.set(po_wow, a.env.h_agl < 1.20 ? 1.0 : 0.0);
    b.set(po_canopyGone, a.canopyGone ? 1.0 : 0.0);
    b.set(po_crack, a.crackCount);
    b.set(po_flapJam, a.flapJam && std::fabs(a.flapPos - (a.sw.flapSwitch == 0 ? 0.0 : (a.sw.flapSwitch == 1 ? 1.0 / 3.0 : 1.0))) > 0.01 ? 1.0 : 0.0);   // the motor pushes against it
    b.set(po_flutter, a.flutter);
    b.set(po_strain, a.strain);
    b.set(po_wingGone, a.wingGone[0] || a.wingGone[1] ? 1.0 : 0.0);
    b.set(po_mass, a.mass);
    b.set(po_starter, e.starterEngaged ? 1.0 : 0.0);
    b.set(po_ias, a.air.ias / KT);
    b.set(po_cas, a.air.cas / KT);
    b.set(po_tas, a.air.tas / KT);
    b.set(po_alt, a.air.baroAltFt);
    b.set(po_palt, a.air.pressureAltFt);
    b.set(po_stbyAlt, a.air.stbyAltFt);
    b.set(po_vs, a.air.vsFpm);
    b.set(po_oat, a.air.oatC);
    b.set(po_tat, a.air.tatC);
    b.set(po_aoa, a.alphaDeg);
    b.set(po_slip, a.slipBall);
    b.set(po_nx, a.nBody.x); b.set(po_ny, a.nBody.y); b.set(po_nz, a.nBody.z);
    b.set(po_flap, a.flapPos);
    b.set(po_flapMoving, std::fabs(a.flapPos - (a.sw.flapSwitch == 0 ? 0.0 : (a.sw.flapSwitch == 1 ? 1.0 / 3.0 : 1.0))) > 0.01 ? 1.0 : 0.0);
    b.set(po_trim, a.trimPos);
    b.set(po_horn, a.stallHorn);
    b.set(po_thr, a.in.throttle);
    // the DA20's pitch trim is a spring on the control stick: hands off, the stick rests where the trim holds the
    // elevator, so the stick shown is the pilot's input plus the trim's elevator-equivalent position
    {
        const double trimStick = a.trimPos >= 0 ? a.trimPos * a.trimEquivUpDeg / a.elevUpDeg : a.trimPos * a.trimEquivDownDeg / a.elevDownDeg;
        b.set(po_stickP, clamp(a.in.pitch + trimStick, -1.0, 1.0));
    }
    b.set(po_stickR, a.in.roll);
    b.set(po_ped, a.in.yaw);
    b.set(po_brkL, a.brakeL);
    b.set(po_brkR, a.brakeR);
    b.set(po_running, e.running ? 1.0 : 0.0);
    b.set(po_hobbs, a.hobbsHours); b.set(po_tach, a.tachHours);
    b.set(po_gs, a.gForce);
    b.set(po_failAhrs, a.fail.ahrs ? 1.0 : 0.0);
    b.set(po_failAdc, a.fail.adc ? 1.0 : 0.0);
    b.set(po_combust, e.combustion);
    b.set(po_vib, clamp(e.roughness + 0.3 * a.buffet + (e.rpm > 60.0 ? 0.8 * a.prop.strike : 0.0), 0.0, 1.0));
}
} // namespace

// ==========================================================================================
// Exports
// ==========================================================================================
DA20_EXPORT void ed_fm_add_local_force(double& x, double& y, double& z, double& pos_x, double& pos_y, double& pos_z) {
    Aircraft& a = ac();
    x = a.out.force.x; y = a.out.force.y; z = a.out.force.z;
    pos_x = a.cg.x; pos_y = a.cg.y; pos_z = a.cg.z;
}
DA20_EXPORT void ed_fm_add_global_force(double& x, double& y, double& z, double& pos_x, double& pos_y, double& pos_z) {
    x = y = z = 0; pos_x = pos_y = pos_z = 0;
}
DA20_EXPORT void ed_fm_add_local_moment(double& x, double& y, double& z) {
    Aircraft& a = ac();
    x = a.out.moment.x; y = a.out.moment.y; z = a.out.moment.z;
}
DA20_EXPORT void ed_fm_add_global_moment(double& x, double& y, double& z) { x = y = z = 0; }

// one line in DA20_ground.log once the aircraft has stood still for 5 s: height of the model origin above the surface and
// the strut arguments DCS uses (to check that the drawn wheels meet the ground)
static double massExpected();
static void logGroundHeight(const Aircraft& a, double dt) {
    static double still = 0.0;
    static bool done = false;                 // once per stop
    if (a.groundSpeedKt > 3.0) done = false;
    if (done || g_installPath.empty()) return;
    still = (a.groundSpeedKt < 0.2 && a.env.h_agl < 1.5) ? still + dt : 0.0;
    if (still < 5.0) return;
    done = true;
    if (FILE* f = std::fopen((g_installPath + "/DA20_ground.log").c_str(), "w")) {
        std::fprintf(f, "origin above ground %.3f m (should be about 0.88)  pitch %.2f  roll %.2f  struts %.3f %.3f %.3f  mass %.0f kg (should be %.0f)\n",
                     a.env.h_agl, a.env.pitch / DEG, a.env.roll / DEG, g_strut[0], g_strut[1], g_strut[2], a.mass, massExpected());
        std::fclose(f);
    }
}

// ---- shared cockpit, once per simulation step ----
#ifdef DA20_TEST
static void crewTestTick();
#endif
static double worldSpeed() { return std::sqrt(g_vxw * g_vxw + g_vyw * g_vyw + g_vzw * g_vzw); }
// how DCS shows this player the aircraft the other computer moves (follow.h): measured whenever it moves enough, kept in DA20_follow.txt
static std::string followFile() { return g_installPath.empty() ? std::string() : g_installPath + "/DA20_follow.txt"; }
static void crewFollow(Aircraft& a, double now) {
    Crew& c = g_c;
    if (!c.followRead) {
        c.followRead = true;
        const std::string f = followFile();
        if (std::FILE* p = f.empty() ? nullptr : std::fopen(f.c_str(), "r")) {
            char line[200];
            while (std::fgets(line, sizeof line, p)) {
                char w[8]; FollowModel r;
                if (std::sscanf(line, "%7s %lf %lf %lf", w, &r.k, &r.d, &r.v) == 4 && r.sane()) {
                    const int g = std::strcmp(w, "fast") == 0 ? 1 : (std::strcmp(w, "slow") == 0 ? 0 : -1);
                    if (g >= 0) { g_follow.m[g] = r; g_follow.found[g] = 1; }
                }
            }
            std::fclose(p);
        }
    }
    double t, r, p;
    while (g_crew.takeMotion(t, r, p)) if (!c.flying) g_follow.truth(t, now, r, p);
    if (c.flying || !g_crew.connected()) return;
    g_follow.shown(now, a.env.roll, a.env.pitch, worldSpeed());
    const int g = g_follow.work(now) - 1;
    if (g < 0) return;
    const FollowModel& m = g_follow.m[g];
    if (now - c.followSaved < 30.0) return;
    c.followSaved = now;
    g_crew.log("DCS shows the aircraft through a filter (%s 180 km/h): k %.2f d %.2f v %.2f, %.0f ms after the link, error %.2f of %.1f deg, measured %d times",
               g ? "above" : "below", m.k, m.d, m.v, 1000.0 * g_follow.late[g], g_follow.error[g], g_follow.size[g], g_follow.found[g]);
    const std::string f = followFile();
    if (std::FILE* o = f.empty() ? nullptr : std::fopen(f.c_str(), "w")) {
        std::fprintf(o, "# how DCS shows the aircraft to the player whose computer does not move it, measured in flight (delete this file to start again)\n");
        for (int i = 0; i < 2; ++i) if (g_follow.found[i]) std::fprintf(o, "%s %.3f %.3f %.3f\n", i ? "fast" : "slow", g_follow.m[i].k, g_follow.m[i].d, g_follow.m[i].v);
        std::fclose(o);
    }
}
// who may take the controls, from the mission: -2 both, -1 the other one has to agree, 0 / 1 this seat may, the other one has to ask; -99 the mission does not say
static int ctlPriority() {
    if (g_c.priority > -99) return g_c.priority;
    const int p = int(std::lround(g_bridge.get(pi_ctlPrio, 0.0)));
    return p > 0 ? p - 1000 : -99;
}
// before the step: who has the controls, and the other player's newest state
static void crewBefore(Aircraft& a) {
    Crew& c = g_c;
    const double now = linkNow();
    Bridge& b = g_bridge;
    if (!b.ok) return;
    c.seat = int(std::lround(b.get(pi_seat, 0.0))) - 1;
    if (!c.begun && c.seat >= 0) {
        c.begun = true;
        ParamApi api; api.handle = b.getHandle; api.setNum = b.update; api.setText = b.updateText; api.getNum = b.toNumber; api.getText = b.toText;
#ifndef DA20_TEST
        g_crew.setChannel(crewNet());
#endif
        g_crew.start(g_installPath, api);
    }
#ifdef DA20_TEST
    if (c.begun) crewTestTick();
#endif
    // paused, or the computer was busy: what happened before the gap is not older for it. (Otherwise the aircraft and the controls seemed to
    // have changed hands after every pause.)
    if (c.lastNow >= 0 && now - c.lastNow > 0.5) {
        const double gap = now - c.lastNow - 0.02;
        for (double* t : {&c.otherSince, &c.otherLast, &c.stickAt, &c.remoteAt, &c.takeT, &c.invAt, &c.askedAt, &c.gotAt}) if (*t > 0) *t = std::min(*t + gap, now);
        g_crew.stoodStill(gap); g_follow.shift(gap);
        if (g_crew.connected()) g_crew.log("the game stood still for %.1f s", gap);
    }
    c.lastNow = now; ++c.steps;
    const bool was = c.flying, had = c.hold;
    // DCS says itself whose computer moves the aircraft, if the crew device is there (crew_net.h). It changes hands with C.
    const int dcs = g_crew.dcsMaster();
    if (dcs != c.dcs) { if (c.dcs >= 0 || dcs == 0) g_crew.log("DCS: the aircraft is moved %s", dcs == 1 ? "here" : dcs == 0 ? "by the other computer" : "by ... (not known any more)"); c.gotAt = c.dcs == 0 && dcs == 1 ? now : -1; c.dcs = dcs; }
    if (dcs == 1) c.flying = true;
    else if (g_crew.peerSure() || (dcs == 0 && g_crew.peerFlying())) c.flying = false;
    // otherwise: DCS shows the right seat the outside parts of the left one, marker included, and the left one nothing
    else if (c.otherLast > 0 && now - c.otherLast < 0.7) { if (now - c.otherSince > 0.2) c.flying = false; }
    else c.flying = !(g_crew.connected() && g_crew.peerFlying() && c.seat == 1 && c.otherLast < 0);   // (marker never seen: the left seat flies)
    if (c.flying != was) g_crew.log(c.flying ? "the aircraft is moved by this computer" : "the aircraft is moved by the other computer");
    // the controls: the C key takes them, whichever computer moves the aircraft. DCS has got the same key and lets the aircraft follow
    const double req = b.get(pi_ctlReq, 0.0) + c.key;
    if (c.reqSeen < 0 || req < c.reqSeen) c.reqSeen = req;
    if (g_crew.connected()) {
        const int d = int16_t(uint16_t(g_crew.peerCtlVer() - c.ctlVer));
        if (d > 0 || (d == 0 && c.ctlVer && g_crew.peerCtlSeat() < c.ctlSeat)) { c.ctlVer = g_crew.peerCtlVer(); c.ctlSeat = g_crew.peerCtlSeat(); }   // (both at once: the left seat)
        auto take = [&] { ++c.ctlVer; if (!c.ctlVer) c.ctlVer = 1; c.ctlSeat = c.seat; };
        if (req > c.reqSeen + 0.5 && !c.hold) {
            // the mission may want the other player to agree: DCS asks him, and the controls follow when it has handed over the aircraft
            const int p = ctlPriority();
            c.mustAsk = c.dcs == 0 && (p == -1 || (p >= 0 && p != c.seat));
            if (!c.mustAsk) take();
            if (!c.flying) { c.askedAt = now; c.told = false; }
        }
        if (c.mustAsk && c.dcs == 1 && !c.hold) take();
        // DCS has given the aircraft to this computer: the controls belong to it, whatever became of the key press
        if (c.gotAt >= 0 && now - c.gotAt > 0.3) { if (c.dcs == 1 && !c.hold) take(); c.gotAt = -1; }
        if (c.hold || (c.mustAsk && now - c.askedAt > 60.0)) { if (!c.hold) c.askedAt = -1; c.mustAsk = false; }
        // his stick has not been heard of for a while: nobody would be flying
        if (c.flying && !c.hold && c.stickAt > 0 && now - c.stickAt > 3.0) { g_crew.log("no stick from the other seat for 3 s"); take(); }
        c.hold = c.ctlVer ? c.ctlSeat == c.seat : c.flying;
    } else {
        if (c.ctlVer && c.flying && c.ctlSeat != c.seat) { ++c.ctlVer; if (!c.ctlVer) c.ctlVer = 1; c.ctlSeat = c.seat; }   // the other player is gone
        c.hold = c.flying;
    }
    c.reqSeen = req;
    if (c.hold && !had) {
        const PilotInput& p = c.shown;                     // what the controls did until now
        c.takeT = now; c.fromPitch = c.flyOn ? c.fly[0] : p.pitch; c.fromRoll = c.flyOn ? c.fly[1] : p.roll; c.fromYaw = c.flyOn ? c.fly[2] : p.yaw;
        c.thrSoft = true; c.thrMoved = false; c.thrHold = p.throttle; c.thrRef = g_throttle;
    }
    if (!c.hold && had) c.stickAt = now;
    if (c.hold != had) g_crew.log(c.hold ? "this seat has the controls" : "the other seat has the controls");
    if (!c.hold && !c.mustAsk) c.askedAt = -1;
    if (c.askedAt > 0 && c.flying) { g_crew.log("DCS has handed over the aircraft %.0f ms after the controls: no delay for this seat any more", 1000.0 * (now - c.askedAt)); c.askedAt = -1; }
    else if (c.askedAt > 0 && !c.told && !c.mustAsk && now - c.askedAt > 3.0) { c.told = true; g_crew.log("DCS keeps the aircraft on the other computer: this seat flies through the link"); }
    if (c.flying) c.haveRemote = false;
    float st[9];
    if (g_crew.takeInputs(st) && !c.hold) {
        for (int i = 0; i < 3; ++i) c.cmd[i] = clamp(double(st[6 + i]), -1.0, 1.0);
        c.stick.pitch = clamp(double(st[0]), -1.0, 1.0); c.stick.roll = clamp(double(st[1]), -1.0, 1.0); c.stick.yaw = clamp(double(st[2]), -1.0, 1.0);
        c.stick.throttle = clamp(double(st[3]), 0.0, 1.0); c.stick.brakeL = clamp(double(st[4]), 0.0, 1.0); c.stick.brakeR = clamp(double(st[5]), 0.0, 1.0);
        c.haveStick = true; c.stickAt = now;
    }
    if (c.hold) c.haveStick = false;
    float v[CrewLink::kFmMax], w[CrewLink::kFmMax];
    FmPack count{v}; fmFields(a, a.in, count);
    if (g_crew.takeFm(w, count.n + kAirN) && !c.flying) {
        FmUnpack u{w}; fmFields(a, c.remote, u);
        for (int i = 0; i < kAirN; ++i) c.airTo.v[i] = w[count.n + i];
        if (!c.haveRemote) c.airNow = c.airTo;
        c.haveRemote = true; c.remoteAt = now;
    }
    double t;
    if (g_crew.takeThrottle(t) && c.hold) { c.thrSoft = true; c.thrMoved = false; c.thrHold = clamp(t, 0.0, 1.0); c.thrRef = g_throttle; c.takeT = now - 1.0; }
    crewFollow(a, now);
}
// the pilot's controls: this player's own, or the other player's while he flies
static void crewControls(Aircraft& a, double dt) {
    Crew& c = g_c;
    const double now = linkNow();
    PilotInput& shown = c.shown;
    if (!c.hold) {
        auto follow = [&](double& x, double to, double tau) { x += (to - x) * clamp(dt / tau, 0.0, 1.0); };
        PilotInput own = c.haveStick ? c.stick : (c.haveRemote ? c.remote : shown);                 // (nothing heard yet: as they were)
        const double quiet = c.haveStick ? now - c.stickAt : 0.0;
        double want[3] = {c.cmd[0], c.cmd[1], c.cmd[2]};
        if (quiet > 0.15) { want[0] = own.pitch; want[1] = own.roll; want[2] = own.yaw; }
        double tau = 0.010;
        // his stick is not heard any more: let go slowly instead of holding on to a turn, until he is back or this player gets the controls
        if (quiet > 0.5) { own.pitch = own.roll = own.yaw = want[0] = want[1] = want[2] = 0.0; tau = 0.4; }
        follow(shown.pitch, own.pitch, std::max(tau, 0.02)); follow(shown.roll, own.roll, std::max(tau, 0.02)); follow(shown.yaw, own.yaw, std::max(tau, 0.02));
        follow(shown.throttle, own.throttle, 0.03);
        shown.brakeL = own.brakeL; shown.brakeR = own.brakeR;
        if (!c.flyOn) { c.fly[0] = shown.pitch; c.fly[1] = shown.roll; c.fly[2] = shown.yaw; }
        c.flyOn = c.haveStick;
        for (int i = 0; i < 3; ++i) follow(c.fly[i], want[i], tau);
        a.in = shown;
        return;
    }
    c.flyOn = false;
    // just taken over: the stick blends in over half a second; the throttle stays where the other player had it until this player
    // moves his own lever, and then goes to it smoothly
    const double k = clamp((now - c.takeT) / 0.5, 0.0, 1.0);
    if (k < 1.0) {
        a.in.pitch = c.fromPitch + (a.in.pitch - c.fromPitch) * k;
        a.in.roll = c.fromRoll + (a.in.roll - c.fromRoll) * k;
        a.in.yaw = c.fromYaw + (a.in.yaw - c.fromYaw) * k;
    }
    if (c.thrSoft) {
        if (now - c.takeT < 1.0) c.thrRef = g_throttle;           // (DCS may report the lever's position right after the change)
        else if (std::fabs(g_throttle - c.thrRef) > 0.03) c.thrMoved = true;
        if (c.thrMoved) {
            const double step = 0.6 * dt, d = g_throttle - c.thrHold;
            c.thrHold += clamp(d, -step, step);
            if (std::fabs(g_throttle - c.thrHold) < 0.005) c.thrSoft = false;
        }
        a.in.throttle = c.thrHold;
    }
    shown = a.in;
}
// DA20_lag.csv: the first three minutes in which this player flies through the link (stick, what is sent, true and shown attitude), 25 times a second
static void crewRecord(const Aircraft& a, double now, const double* raw) {
    Crew& c = g_c;
    if (now - c.recordAt < 0.039 || c.recordLines >= 4500 || g_installPath.empty()) return;
    c.recordAt = now;
    if (!c.record) {
        if (c.recordLines) return;
        c.record = std::fopen((g_installPath + "/DA20_lag.csv").c_str(), "w");
        c.recordLines = 1; c.recordFlush = now;
        if (!c.record) return;
        std::setvbuf(c.record, nullptr, _IOFBF, 1 << 16);
        std::fprintf(c.record, "t,roll stick,roll sent,pitch stick,pitch sent,yaw stick,true roll,shown roll,true pitch,shown pitch,speed m/s\n");
    }
    std::fprintf(c.record, "%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.2f,%.2f,%.2f,%.2f,%.1f\n", now, raw[1], c.sent[1], raw[0], c.sent[0], raw[2],
                 g_follow.truthRoll(now) / DEG, a.env.roll / DEG, g_follow.truthPitch(now) / DEG, a.env.pitch / DEG, worldSpeed());
    ++c.recordLines;
    if (now - c.recordFlush > 5.0) { c.recordFlush = now; std::fflush(c.record); }
}
// after the step: send what this side has, tell the scripts how things stand
static void crewAfter(Aircraft& a) {
    Crew& c = g_c;
    if (!c.begun) return;
    const double now = linkNow();
    LinkSelf self;
    self.seat = c.seat; self.x = g_px; self.y = g_py; self.z = g_pz; self.flying = c.flying; self.sure = c.dcs == 1;
    self.ctlSeat = c.ctlSeat; self.ctlVer = c.ctlVer; self.hold = c.hold;
    self.roll = float(a.env.roll); self.pitch = float(a.env.pitch);
    const PilotInput& p_ = c.shown;
    // this player flies with a stick that works through the link and sees the aircraft through DCS's: once per picture
    const double raw[3] = {p_.pitch, p_.roll, p_.yaw};
    if (c.hold && !c.flying && g_crew.connected()) {
        if (!c.invOn) { for (int i = 0; i < 3; ++i) { c.inv[i].reset(raw[i]); c.sent[i] = raw[i]; } c.invOn = true; c.invAt = now; }
        else if (now - c.invAt >= 0.004) {
            const FollowModel m = g_follow.use(worldSpeed());
            for (int i = 0; i < 3; ++i) { const double y = c.inv[i].run(raw[i], now - c.invAt, m); c.sent[i] = clamp(g_crew.lagHelp() ? y : raw[i], -1.0, 1.0); }
            c.invAt = now;
        }
        crewRecord(a, now, raw);
    } else { c.invOn = false; for (int i = 0; i < 3; ++i) c.sent[i] = raw[i]; }
    const float st[9] = {float(p_.pitch), float(p_.roll), float(p_.yaw), float(p_.throttle), float(p_.brakeL), float(p_.brakeR), float(c.sent[0]), float(c.sent[1]), float(c.sent[2])};
    std::memcpy(self.in, st, sizeof st);
    self.speed = std::sqrt(g_vxw * g_vxw + g_vzw * g_vzw);
    if (c.otherLast > 0) g_crew.noteMultiplayer();
    float v[CrewLink::kFmMax];
    FmPack p{v}; fmFields(a, a.in, p);
    { double* f[kAirN]; airOf(a, f); for (int i = 0; i < kAirN; ++i) p(*f[i]); }
    const int before = c.mode;
    // the right seat keeps waiting for the left seat's systems through a short interruption
    c.mode = g_crew.connected() ? (c.seat == 1 ? 2 : 1) : (before == 2 && c.seat == 1 && g_crew.sinceLast(now) < 30.0 ? 2 : 0);
    if (c.mode != before) g_bridge.set(po_linkMode, c.mode);      // before the first values arrive
    g_crew.tick(now, self, v, p.n);
    if (now >= c.nextNote) {
        c.nextNote = now + 0.25;
        g_bridge.set(po_linkMode, c.mode);
        g_bridge.set(po_linkFly, c.hold ? 1.0 : 0.0);
        g_bridge.set(po_linkHere, c.flying ? 1.0 : 0.0); g_bridge.set(po_linkKey, c.key);
        // for the messages: 0 alone / not in multiplayer, 1 looking, 2 connected, 3 lost, 4 different versions
        const int st = g_crew.connected() ? 2 : (std::strcmp(g_crew.problem(), "different mod version") == 0 ? 4 : (g_crew.everConnected() ? 3 : (g_crew.multiplayer() ? 1 : 0)));
        g_bridge.set(po_linkState, st);
    }
    static double nextMarker = 0;
    if (now >= nextMarker) {
        nextMarker = now + 30.0;
        const int m = c.dcs;
        g_crew.log("marker in %.3f  stick commands %u, of them the other player's from DCS %u  controls here: %s  aircraft moved here: %s%s  option %d", c.markerIn, c.axisCmds, c.foreign,
                   c.hold ? "yes" : "no", c.flying ? "yes" : "no", m < 0 ? "" : m ? " (DCS: yes)" : " (DCS: no)", ctlPriority());
    }
}

// ---- hour meter and the counter in the rpm gauge: kept in DA20_hours.txt in the mod folder. In a shared cockpit it is the left
// seat's aircraft, and its file.
static struct HourMeter { bool loaded = false; double saved = 0.0, next = 0.0, tach = 0.0; } g_hours;
static std::string hoursFile() { return g_installPath.empty() ? std::string() : g_installPath + "/DA20_hours.txt"; }
static void saveHours(const Aircraft& a) {
    HourMeter& h = g_hours;
    if (!h.loaded || g_c.seat == 1 || a.hobbsHours < h.saved + 0.0005) return;
    const std::string f = hoursFile();
    if (f.empty()) return;
    // written beside the old one first, so that a crash in the middle cannot lose the hours
    const std::string tmp = f + ".new";
    if (FILE* p = std::fopen(tmp.c_str(), "w")) {
        const bool ok = std::fprintf(p, "%.4f\nengine hours of the DA20 (Hobbs meter); change the number above to set the meter\n"
                                        "%.4f\nhours of the counter in the rpm gauge, which runs with the engine speed\n", a.hobbsHours, a.tachHours) > 0;
        if (std::fclose(p) == 0 && ok) { std::remove(f.c_str()); if (std::rename(tmp.c_str(), f.c_str()) == 0) h.saved = a.hobbsHours; }
    }
}
// rain on the canopy, for its sound: each computer finds it out for itself. Read once, in the background (the mission file can be large).
struct RainState {
    struct Job { std::atomic<bool> first{false}; MissionRain second; };
    std::shared_ptr<Job> job;
    MissionRain rain; bool known = false; double shown = 0, next = 0;
};
static RainState g_rain;
static void rainSound(Aircraft& a, double dt) {
    auto& job = g_rain.job; auto& rain = g_rain.rain; bool& known = g_rain.known; double& shown = g_rain.shown; double& next = g_rain.next;
    if (!job) {
        if (g_installPath.empty()) return;
        job = std::make_shared<RainState::Job>();
        auto j = job; const std::string path = g_installPath;
#ifdef DA20_TEST
        j->second = findRain(path); j->first = true;
#else
        std::thread([j, path] { j->second = findRain(path); j->first = true; }).detach();
#endif
    }
    if (!known && job->first) {
        known = true; rain = job->second;
        if (std::FILE* f = std::fopen((g_installPath + "/DA20_rain.log").c_str(), "w")) {
            std::fprintf(f, "mission %s\ncloud preset '%s'\nrain %.2f below %.0f m\n", rain.file.c_str(), rain.preset.c_str(), rain.strength, rain.base);
            std::fclose(f);
        }
    }
    const double want = known ? rainAt(rain, a.env.h_msl, a.env.T) : 0.0;
    shown += (want - shown) * clamp(dt / 1.5, 0.0, 1.0);
    if ((next -= dt) <= 0) { next = 0.1; g_bridge.set(po_rain, shown); }
}
// ---- memory of the GNS 430W, kept in DA20_flightplans.txt in the mod folder: "map|number|text" in each line. Numbers 1-19 flight plans
//      (NAME,x,z;NAME,x,z;...), 20-39 user waypoints, 40-59 settings, checklists and reminders, 60-63 memory of the SL40 and the GTX 330: these are the same on every map ("ANY")
static const int kPlans = 64;
static struct PlanStore { int state = 0; double seq = 0; std::string map; std::vector<std::string> other; std::string plan[kPlans]; } g_plans;
static std::string planMap(int n) { return n >= 40 ? std::string("ANY") : g_plans.map; }
static Param* planParam(int n) {
    static std::vector<std::string> names; static std::vector<Param> par;
    if (par.empty()) { names.reserve(kPlans); for (int i = 0; i < kPlans; ++i) names.push_back("DA20_FPL_" + std::to_string(i)); for (auto& s : names) par.push_back(Param{s.c_str()}); }
    return &par[size_t(n)];
}
static void flightPlans() {
    PlanStore& s = g_plans;
    Bridge& b = g_bridge;
    if (!b.ok || !b.updateText || g_installPath.empty()) return;
    const std::string file = g_installPath + "/DA20_flightplans.txt";
    if (s.state == 0) {
        const std::string m = b.text(pi_fplMap);
        if (m.size() < 2 || m[0] != 'M') return;                       // the GNS 430W has not told the map yet
        s.map = m.substr(1); s.state = 1;
        if (FILE* p = std::fopen(file.c_str(), "r")) {
            static char line[4096];
            while (std::fgets(line, sizeof line, p)) {
                std::string l = line;
                while (!l.empty() && (l.back() == '\n' || l.back() == '\r' || l.back() == ' ')) l.pop_back();
                const size_t i = l.find('|'), j = i == std::string::npos ? i : l.find('|', i + 1);
                if (l.empty() || l[0] == '#') continue;
                const int n = j == std::string::npos ? 0 : std::atoi(l.c_str() + i + 1);
                if (n >= 1 && n < kPlans && l.compare(0, i, planMap(n)) == 0) s.plan[n] = l.substr(j + 1); else s.other.push_back(l);
            }
            std::fclose(p);
        }
        for (int n = 1; n < kPlans; ++n) if (void* h = b.handle(*planParam(n))) b.updateText(h, s.plan[n].empty() ? "-" : s.plan[n].c_str());
        s.seq = b.get(pi_fplSeq, 0.0);
        b.set(po_fplAck, s.seq); b.set(po_fplReady, 1.0);
        return;
    }
    const double q = b.get(pi_fplSeq, 0.0);
    if (q == s.seq) return;
    s.seq = q;
    const std::string w = b.text(pi_fplW);
    const size_t i = w.find('|');
    const int n = i == std::string::npos ? 0 : std::atoi(w.c_str());
    if (n >= 1 && n < kPlans) {
        s.plan[n] = w.substr(i + 1);
        if (s.plan[n] == "-") s.plan[n].clear();
        const std::string tmp = file + ".new";
        if (FILE* p = std::fopen(tmp.c_str(), "w")) {
            std::fputs("# memory of the DA20's GNS 430W: map|number|text. 1-19 flight plans NAME,x,z;... 20-39 user waypoints 40-59 settings\n", p);
            for (auto& l : s.other) std::fprintf(p, "%s\n", l.c_str());
            for (int k = 1; k < kPlans; ++k) if (!s.plan[k].empty()) std::fprintf(p, "%s|%d|%s\n", planMap(k).c_str(), k, s.plan[k].c_str());
            const bool ok = !std::ferror(p);
            if (std::fclose(p) == 0 && ok) { std::remove(file.c_str()); std::rename(tmp.c_str(), file.c_str()); }
        }
    }
    b.set(po_fplAck, q);
}
// ---- taxiways of an airfield for the map of the G500 (taxiways.h; Systems/MFD/taxi.lua). Asked for with DA20_TXW_REQ = "R<number>|<file>|<folder
//      of the map>"; the answer comes in pieces in DA20_TXW_1 ..., their number in DA20_TXW_N and last the number of the request in DA20_TXW_SEQ
static const int kTaxi = 64;
static Param* taxiParam(int k) {
    static std::vector<std::string> names; static std::vector<Param> par;
    if (par.empty()) { names.reserve(kTaxi); for (int i = 1; i <= kTaxi; ++i) names.push_back("DA20_TXW_" + std::to_string(i)); for (auto& s : names) par.push_back(Param{s.c_str()}); }
    return &par[size_t(k)];
}
static struct TaxiState { int asked = 0, working = 0, wait = 0; bool stale = false; } g_taxi;      // stale: an answer of the flight before is still to come
static void taxiways() {
    static TaxiReader reader;
    int &asked = g_taxi.asked, &working = g_taxi.working;
    Bridge& b = g_bridge;
    if (!b.ok || !b.updateText || ++g_taxi.wait < 10) return;
    g_taxi.wait = 0;
    std::string t;
    if (g_taxi.stale) { if (!reader.done(t)) return; g_taxi.stale = false; t.clear(); }
    if (working && reader.done(t)) {
        const size_t piece = 1000;
        int n = 0;
        for (size_t i = 0; i < t.size() && n < kTaxi; i += piece, ++n) if (void* h = b.handle(*taxiParam(n))) b.updateText(h, ("T" + t.substr(i, piece)).c_str());
        b.set(po_txwN, n); b.set(po_txwSeq, working);
        working = 0;
    }
    if (working) return;
    const std::string r = b.text(pi_txwReq);
    if (r.size() < 3 || r[0] != 'R') return;
    const int q = std::atoi(r.c_str() + 1);
    if (q == asked) return;
    asked = q;
    const size_t i = r.find('|'), j = i == std::string::npos ? i : r.find('|', i + 1);
    if (j == std::string::npos) return;
    const std::string file = r.substr(i + 1, j - i - 1), folder = r.substr(j + 1);
    const size_t s = file.find_last_of("/\\");
    const std::string base = s == std::string::npos ? file : file.substr(s + 1);
    working = q;
    reader.request({file, folder + file, folder + "AirfieldsTaxiways/" + base});
}
// ---- how smoothly the game runs: DA20_perf.log in the mod folder gets a line for every half second in which it fell behind, with the time
//      this DLL and the cockpit scripts took in it (each script device counts its own milliseconds in DA20_LUA_<device>, da20_link.lua)
static const char* const kScripts[] = {"G500", "GNS430", "ELEC", "ENGINE_CTRL", "FLIGHT_CTRL", "STBY", "XPDR", "SL40", "AUDIO_PANEL", "ELT", "AUTOSTART"};
static const int kScriptN = int(sizeof kScripts / sizeof kScripts[0]);
static struct Perf {
    double start = 0, last = 0, from = 0, sim = 0, own = 0, gap = 0; int lines = 0, calls = 0; bool begun = false, clock = false;
    double lua[kScriptN] = {0};
    FILE* f = nullptr;
    ~Perf() { if (f) std::fclose(f); }
    void window(double t) { from = t; sim = own = gap = 0; calls = 0; }
} g_perf;
static double wallSeconds() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
static Param* scriptParam(int k) {
    static std::vector<std::string> names; static std::vector<Param> par;
    if (par.empty()) { names.reserve(size_t(kScriptN)); for (auto* n : kScripts) names.push_back(std::string("DA20_LUA_") + n); for (auto& s : names) par.push_back(Param{s.c_str()}); }
    return &par[size_t(k)];
}
static void perfLog(double t0, double dt) {
    Perf& p = g_perf;
    const double t1 = wallSeconds();
    if (!p.begun) { p.begun = true; p.start = p.last = t0; p.window(t0); for (double& v : p.lua) v = 0; g_bridge.set(po_behind, 0.0); }
    const double gap = t0 - p.last;
    p.last = t0;
    if (gap > 5.0) { p.window(t0); return; }                                       // paused, or another window in front
    p.gap = std::max(p.gap, gap); p.sim += dt; p.own += t1 - t0; ++p.calls;
    const double w = t0 - p.from;
    if (w < 0.5) return;
    // behind: the game stood still for a moment, or runs these steps faster than real time to catch up
    const bool slow = p.gap > 0.15 || p.sim < 0.7 * w;
    g_bridge.set(po_behind, slow || p.sim > 1.35 * w ? 1.0 : 0.0);
    double lua[kScriptN], sum = 0;
    for (int k = 0; k < kScriptN; ++k) { const double v = g_bridge.get(*scriptParam(k), 0.0); lua[k] = v >= p.lua[k] ? v - p.lua[k] : 0.0; p.lua[k] = v; sum += lua[k]; if (v > 0) p.clock = true; }
    if (slow && p.lines < 3000 && !g_installPath.empty() && t0 - p.start > 5.0) {
        if (!p.f) {
            p.f = std::fopen((g_installPath + "/DA20_perf.log").c_str(), "w");
            if (p.f) std::fprintf(p.f, "DA20: moments in which the game fell behind (milliseconds of real time; what is not listed here is DCS itself)\n");
        }
        if (p.f) {
            char clock[16] = "";
            const std::time_t now = std::time(nullptr);
            if (const std::tm* l = std::localtime(&now)) std::strftime(clock, sizeof clock, "%H:%M:%S", l);
            std::fprintf(p.f, "%s  %4.0f ms, flown %4.0f ms, longest stop %4.0f ms | flight model %.1f ms in %d steps | cockpit scripts ", clock, w * 1000, p.sim * 1000, p.gap * 1000, p.own * 1000, p.calls);
            if (p.clock) {
                std::fprintf(p.f, "%.0f ms", sum);
                for (int k = 0; k < kScriptN; ++k) if (lua[k] >= 2.0) std::fprintf(p.f, " %s %.0f", kScripts[k], lua[k]);
            } else std::fprintf(p.f, "not known");
            std::fprintf(p.f, "\n"); std::fflush(p.f); ++p.lines;
        }
    }
    p.window(t0);
}
static void hourMeter(Aircraft& a) {
    HourMeter& h = g_hours;
    if (!h.loaded) {
        h.loaded = true;
        const std::string f = hoursFile();
        double v = 0.0, w = 0.0;
        const auto good = [](double x) { return std::isfinite(x) && x >= 0.0 && x < 1e5; };
        if (!f.empty())
            for (const std::string& name : {f, f + ".new"})
                if (FILE* p = std::fopen(name.c_str(), "r")) {
                    const bool ok = std::fscanf(p, "%lf", &v) == 1 && good(v);
                    // (a file from before the counter in the rpm gauge worked has one number only)
                    if (!ok || std::fscanf(p, " %*[^\n] %lf", &w) != 1 || !good(w)) w = 0.85 * v;
                    std::fclose(p);
                    if (ok) break;
                    v = w = 0.0;
                }
        h.saved = v; h.next = v + 0.01; h.tach = w;
        a.hobbsHours += v; a.tachHours += w;
    }
    if (g_c.seat != 1) { a.hobbsHours = std::max(a.hobbsHours, h.saved); a.tachHours = std::max(a.tachHours, h.tach); }
    if (a.hobbsHours >= h.next) { h.next = a.hobbsHours + 0.01; saveHours(a); }       // every 36 s of engine time
}

DA20_EXPORT void ed_fm_simulate(double dt) {
    Aircraft& a = ac();
    const double wall0 = wallSeconds();
    readCockpit(a);
    crewBefore(a);
    hourMeter(a);
    flightPlans();
    taxiways();
    if (g_coldStartPending) { a.coldStart(); g_coldStartPending = false; }
    if (g_hotStartPending) { a.hotStart(g_hotStartAir); g_hotStartPending = false; }

    // keyboard driven axes ramp toward full deflection
    auto ramp = [&](double& v, int key) { v = (key != 0) ? clamp(v + key * dt * 1.6, -1.0, 1.0) : 0.0; };
    ramp(g_pitchKeyVal, g_pitchKey); ramp(g_rollKeyVal, g_rollKey); ramp(g_yawKeyVal, g_yawKey);
    if (g_thrKey != 0) g_throttle = clamp(g_throttle + g_thrKey * dt * 0.35, 0.0, 1.0);
    a.in.pitch = clamp(g_pitchAxis + g_pitchKeyVal, -1.0, 1.0);
    a.in.roll = clamp(g_rollAxis + g_rollKeyVal, -1.0, 1.0);
    a.in.yaw = clamp(g_yawAxis + g_yawKeyVal, -1.0, 1.0);
    a.in.throttle = g_throttle;
    a.in.brakeL = std::max(g_brakeL, g_brakeKeyL ? 0.9 : 0.0);
    a.in.brakeR = std::max(g_brakeR, g_brakeKeyR ? 0.9 : 0.0);

    a.env.h_agl = g_py - g_surfaceH;
    a.groundSpeedKt = std::sqrt(g_vxw * g_vxw + g_vzw * g_vzw) / KT;
    // The nose wheel castors freely; the aircraft is steered with the toe brakes. Without toe brakes, the last part of the
    // rudder travel presses the brake on that side, as the pilot's foot would: full help at taxi speed, none above 25 kt.
    if (!g_toeBrakes && a.env.h_agl < 1.2) {
        const double help = 0.55 * clamp((std::fabs(a.in.yaw) - 0.30) / 0.65, 0.0, 1.0) * clamp((25.0 - a.groundSpeedKt) / 10.0, 0.0, 1.0);
        double& side = a.in.yaw > 0.0 ? a.in.brakeR : a.in.brakeL;
        side = std::max(side, help);
    }
    crewControls(a, dt);
    const bool mirror = !g_c.flying && g_c.haveRemote;
    const int impacts = a.impactCount; const double strike = a.prop.strike; const bool canopyGone = a.canopyGone;
    if (mirror) a.structHold = true;                              // only the flying side decides on damage
    // the other player flies: the cockpit shows his stick as he holds it, the aircraft gets it as he sent it for the aircraft
    const PilotInput held = a.in;
    if (g_c.flyOn && g_c.flying) { a.in.pitch = g_c.fly[0]; a.in.roll = g_c.fly[1]; a.in.yaw = g_c.fly[2]; }
    a.step(dt);
    a.in.pitch = held.pitch; a.in.roll = held.roll; a.in.yaw = held.yaw;
    a.structHold = false;
    if (mirror) { a.impactCount = impacts; a.prop.strike = strike; a.canopyGone = canopyGone; a.matchDamage(); }
    if (mirror) {                                                 // (they come 10 to 20 times a second: in between they move on smoothly)
        double* f[kAirN]; airOf(a, f);
        for (int i = 0; i < kAirN; ++i) {
            const double tau = i >= 6 && i <= 8 ? 0.2 : 0.1;      // (forces on compass and horizon as late as the attitude DCS shows)
            g_c.airNow.v[i] += (g_c.airTo.v[i] - g_c.airNow.v[i]) * (1.0 - std::exp(-dt / tau));
            *f[i] = i == kAirN - 1 ? g_c.airTo.v[i] : g_c.airNow.v[i];
        }
        a.air.vsFpm = a.air.vsFilt;
    }
    logGroundHeight(a, dt);
    writeCockpit(a);
    updateRadios(dt);
    rainSound(a, dt);
    crewAfter(a);
    perfLog(wall0, dt);
}

DA20_EXPORT void ed_fm_set_atmosphere(double h, double t, double a_, double ro, double p, double wind_vx, double wind_vy, double wind_vz) {
    Aircraft& a = ac();
    a.env.h_msl = h; a.env.T = t; a.env.a = a_; a.env.rho = ro; a.env.p = p;
    (void)wind_vx; (void)wind_vy; (void)wind_vz;
}

DA20_EXPORT void ed_fm_set_surface(double h, double h_obj, unsigned surface_type, double nx, double ny, double nz) {
    g_surfaceH = std::max(h, h_obj);
    (void)surface_type; (void)nx; (void)ny; (void)nz;
}

static double g_dcsMass = 0.0;
DA20_EXPORT void ed_fm_set_current_mass_state(double mass, double cx, double cy, double cz, double ix, double iy, double iz) {
    Aircraft& a = ac();
    a.mass = mass; g_dcsMass = mass;
    a.cg = Vec3(cx, cy, cz);
    (void)ix; (void)iy; (void)iz;
}

DA20_EXPORT void ed_fm_set_current_state(double ax, double ay, double az, double vx, double vy, double vz, double px, double py, double pz,
                                         double omegadotx, double omegadoty, double omegadotz, double omegax, double omegay, double omegaz,
                                         double qx, double qy, double qz, double qw) {
    g_px = px; g_py = py; g_pz = pz; g_vxw = vx; g_vyw = vy; g_vzw = vz;
    (void)ax; (void)ay; (void)az; (void)omegadotx; (void)omegadoty; (void)omegadotz;
    (void)omegax; (void)omegay; (void)omegaz; (void)qx; (void)qy; (void)qz; (void)qw;
}

DA20_EXPORT void ed_fm_set_current_state_body_axis(double ax, double ay, double az, double vx, double vy, double vz,
                                                   double wind_vx, double wind_vy, double wind_vz, double omegadotx, double omegadoty,
                                                   double omegadotz, double omegax, double omegay, double omegaz, double yaw, double pitch,
                                                   double roll, double common_angle_of_attack, double common_angle_of_slide) {
    Aircraft& a = ac();
    a.env.v_air = Vec3(vx - wind_vx, vy - wind_vy, vz - wind_vz);
    a.env.omega = Vec3(omegax, omegay, omegaz);
    a.env.accel = Vec3(ax, ay, az);
    a.env.yaw = yaw; a.env.pitch = pitch; a.env.roll = roll;
    (void)omegadotx; (void)omegadoty; (void)omegadotz; (void)common_angle_of_attack; (void)common_angle_of_slide;
}

// the left pilot's stick, handed over by DCS (see Crew::axis): the row ends with his left throttle; the three before it are taken back
static double* stickAxis(int command) { return command == CMD_PITCH_AXIS ? &g_pitchAxis : command == CMD_ROLL_AXIS ? &g_rollAxis : command == CMD_YAW_AXIS ? &g_yawAxis : command == CMD_THROTTLE_AXIS ? &g_throttle : nullptr; }
static void otherStick(int command) {
    Crew& c = g_c;
    if (double* x = stickAxis(command)) {
        ++c.axisCmds;
        for (int i = 2; i > 0; --i) c.axis[i] = c.axis[i - 1];
        c.axis[0] = {command, *x, c.steps}; c.axisN = std::min(3, c.axisN + 1);
    } else if (command == CMD_THROTTLE_LEFT_AXIS) {
        // (without the link they stay: then this is the only way to see the other player's stick move)
        for (int i = 0; g_crew.connected() && i < c.axisN && c.steps - c.axis[i].step <= 1; ++i) { *stickAxis(c.axis[i].cmd) = c.axis[i].before; ++c.foreign; }
        c.axisN = 0;
    }
}
DA20_EXPORT void ed_fm_set_command(int command, float value) {
    otherStick(command);
    switch (command) {
        case CMD_PITCH_AXIS: g_pitchAxis = clamp((double)value, -1.0, 1.0); break;
        case CMD_ROLL_AXIS: g_rollAxis = clamp((double)value, -1.0, 1.0); break;
        case CMD_YAW_AXIS: g_yawAxis = clamp((double)value, -1.0, 1.0); break;
        case CMD_THROTTLE_AXIS: g_throttle = axisToUnit(-value); break;
        case CMD_DA20_THROTTLE_SET:                               // the mouse on the throttle lever
            if (!g_c.hold && g_crew.connected()) g_crew.sendThrottle(clamp((double)value, 0.0, 1.0));   // ... of the player who does not have the controls
            else { g_throttle = clamp((double)value, 0.0, 1.0); g_c.thrSoft = false; }
            break;
        case CMD_NET_REQUEST: case CMD_DA20_TAKE:
            if (linkNow() - g_c.keyAt > (command == CMD_DA20_TAKE ? 5.0 : 0.3)) ++g_c.key;             // (one press: both arrive, ours last)
            g_c.keyAt = command == CMD_DA20_TAKE ? -1e9 : linkNow();
            break;
        case CMD_PITCH_UP_START: g_pitchKey = 1; break;
        case CMD_PITCH_DOWN_START: g_pitchKey = -1; break;
        case CMD_PITCH_UP_STOP: case CMD_PITCH_DOWN_STOP: g_pitchKey = 0; break;
        case CMD_ROLL_LEFT_START: g_rollKey = -1; break;
        case CMD_ROLL_RIGHT_START: g_rollKey = 1; break;
        case CMD_ROLL_LEFT_STOP: case CMD_ROLL_RIGHT_STOP: g_rollKey = 0; break;
        case CMD_RUDDER_LEFT_START: g_yawKey = -1; break;
        case CMD_RUDDER_RIGHT_START: g_yawKey = 1; break;
        case CMD_RUDDER_LEFT_STOP: case CMD_RUDDER_RIGHT_STOP: g_yawKey = 0; break;
        case CMD_THROTTLE_UP: case CMD_THROTTLE_DOWN:
            if (g_c.thrSoft) { g_throttle = g_c.thrHold; g_c.thrSoft = false; }
            g_thrKey = command == CMD_THROTTLE_UP ? 1 : -1; break;
        case CMD_THROTTLE_STOP: g_thrKey = 0; break;
        case CMD_WHEELBRAKE_ON: g_brakeKeyL = g_brakeKeyR = true; break;
        case CMD_WHEELBRAKE_OFF: g_brakeKeyL = g_brakeKeyR = false; break;
        case CMD_DA20_BRAKE_L_ON: g_brakeKeyL = true; break;
        case CMD_DA20_BRAKE_L_OFF: g_brakeKeyL = false; break;
        case CMD_DA20_BRAKE_R_ON: g_brakeKeyR = true; break;
        case CMD_DA20_BRAKE_R_OFF: g_brakeKeyR = false; break;
        case CMD_DA20_BRAKE_L_AXIS: g_brakeL = axisToUnit(value); if (g_brakeL > 0.3) g_toeBrakes = true; break;
        case CMD_DA20_BRAKE_R_AXIS: g_brakeR = axisToUnit(value); if (g_brakeR > 0.3) g_toeBrakes = true; break;
        case CMD_DA20_BRAKE_BOTH_AXIS: g_brakeL = g_brakeR = axisToUnit(value); break;
        default: break;
    }
}

// What DCS must add to the empty aeroplane: it takes the mass of an external flight model from M_empty alone, so fuel and crew are
// reported here (and every change afterwards). If a DCS version does count something itself, that part is left out.
static struct MassBook {
    bool started = false;
    double base = 0;                       // DCS's own mass before the first report
    double fuel = 0, crew = 0, bag = 0, own = 0;    // reported so far; own: what DCS had already added by itself
    double total() const { return base + fuel - own + crew + bag; }     // what DCS should have now
} g_mass;
static constexpr double kEmptyKg = 535.0;          // M_empty in DA20-C1.lua
static constexpr double kOccupantKg = 80.0;        // when the mission says nothing; the right seat counts with this as soon as a second player sits in it
static const Vec3 kSeatPos(0.109, 0.0, 0.0);       // seats 0.143 m aft of datum; kept on the centreline: no trim against a solo pilot
static const Vec3 kBagPos(-0.572, 0.0, 0.0);       // baggage 0.824 m aft of datum
static struct Load { double pilot = -1, right = -1, bag = -1; } g_load;      // from the mission editor, straight from DCS (-1: not told)
static double loadKg(double told, Param& p, double def, double hi) {
    double v = told;
    if (v < 0) { v = g_bridge.get(p, 0.0) - 1000.0; if (v < 0) v = def; }    // (the script adds 1000: 0 means it has not been set)
    return clamp(v, 0.0, hi);
}

static double massExpected() { return g_mass.total(); }

DA20_EXPORT bool ed_fm_change_mass(double& delta_mass, double& delta_mass_pos_x, double& delta_mass_pos_y, double& delta_mass_pos_z,
                                   double& delta_mass_moment_of_inertia_x, double& delta_mass_moment_of_inertia_y,
                                   double& delta_mass_moment_of_inertia_z) {
    Aircraft& a = ac();
    MassBook& m = g_mass;
    if (g_dcsMass < 300.0) return false;                        // DCS has not told its mass yet
    if (!m.started) {
        m.started = true; m.base = g_dcsMass;
        m.own = clamp(g_dcsMass - kEmptyKg, 0.0, a.fuelKg);     // fuel DCS counted itself (none so far)
        if (m.own < 5.0) m.own = 0.0;
        m.fuel = m.own;
    }
    const bool two = g_crew.everConnected();
    double right = loadKg(g_load.right, pi_wRight, 0.0, 150.0);
    if (two && right < 1.0) right = kOccupantKg;
    const double wantCrew = loadKg(g_load.pilot, pi_wPilot, kOccupantKg, 150.0) + right;
    auto report = [&](double kg, const Vec3& at) {
        delta_mass = kg;
        delta_mass_pos_x = at.x; delta_mass_pos_y = at.y; delta_mass_pos_z = at.z;
        delta_mass_moment_of_inertia_x = delta_mass_moment_of_inertia_y = delta_mass_moment_of_inertia_z = 0;
        return true;
    };
    double d = a.fuelKg - m.fuel;
    if (std::fabs(d) > 0.02) { m.fuel += d; return report(d, a.tankPos); }
    d = wantCrew - m.crew;
    if (std::fabs(d) > 0.02) { m.crew += d; return report(d, kSeatPos); }
    d = loadKg(g_load.bag, pi_wBag, 0.0, 50.0) - m.bag;
    if (std::fabs(d) > 0.02) { m.bag += d; return report(d, kBagPos); }
    return false;
}

DA20_EXPORT void ed_fm_set_internal_fuel(double fuel) { ac().setInternalFuel(fuel); }
DA20_EXPORT double ed_fm_get_internal_fuel() { return ac().fuelKg; }
DA20_EXPORT void ed_fm_set_external_fuel(int, double, double, double, double) {}
DA20_EXPORT double ed_fm_get_external_fuel() { return 0.0; }
DA20_EXPORT void ed_fm_refueling_add_fuel(double fuel) { Aircraft& a = ac(); a.setInternalFuel(a.fuelKg + fuel); }

DA20_EXPORT void ed_fm_set_draw_args_v2(float* data, size_t size) {
    if (kSeatArg < size && g_c.seat >= 0) {
        // Each seat writes its own mark (left 0.2 / 0.3, right 0.7 / 0.8, changing every second so that DCS keeps sending it). Reading the
        // other seat's mark here means DCS is showing us the other player's aircraft: he has the controls.
        const double m = data[kSeatArg], now = linkNow();
        g_c.markerIn = m;
        if ((g_c.seat == 0 && m > 0.6 && m < 0.9) || (g_c.seat == 1 && m > 0.1 && m < 0.4)) {
            if (now - g_c.otherLast > 0.7 || g_c.otherLast < 0) g_c.otherSince = now;
            g_c.otherLast = now;
        }
        data[kSeatArg] = float((g_c.seat == 0 ? 0.2 : 0.7) + ((long long)(now) % 2 ? 0.1 : 0.0));
    }
    Aircraft& a = ac();
    if (size > 6) { g_strut[0] = data[1]; g_strut[1] = data[6]; g_strut[2] = data[4]; }
    auto set = [&](size_t i, double v) { if (i < size) data[i] = (float)v; };
    set(0, 1.0); set(3, 1.0); set(5, 1.0);                       // fixed gear always down
    set(9, a.flapPos); set(10, a.flapPos);                       // flaps 0..1 = 0..45 deg
    set(11, clamp(-a.aileronRDeg / 21.0, -1.0, 1.0));            // +1 = trailing edge up (right aileron)
    set(12, clamp(-a.aileronLDeg / 21.0, -1.0, 1.0));
    double el = a.elevatorDeg < 0 ? a.elevatorDeg / a.elevUpDeg : a.elevatorDeg / a.elevDownDeg;   // -1 TE up .. +1 TE down
    set(15, el); set(16, el);
    set(17, clamp(a.rudderDeg / a.rudderMaxDeg, -1.0, 1.0));     // +1 = trailing edge left
    set(38, a.canopyGone ? 1.0 : a.sw.canopy);
    set(432, g_canopyLatch);                                     // canopy levers: 0 forward (locked) .. 1 back
    set(430, a.canopyGone ? 1.0 : 0.0);                          // canopy torn off: hidden
    set(431, a.prop.strike > 0.0 ? 1.0 : 0.0);                   // bent blades instead of the straight ones
    set(457, 1.0);                                               // "this flight model is at work": without it (bots) the model shows a propeller that DCS turns
    set(415, a.propPhase);                                       // propeller rotation phase 0..1 (own argument: DCS writes 407 itself)
    set(413, clamp((a.engine.s.rpm - 250.0) / 600.0, 0.0, 1.0)); // propeller blur disc
    // blur disc phase: the real rotation (40+ rev/s) would alias at the frame rate, so the blurred blade sweeps on the
    // disc turn at a slower apparent speed that still rises with rpm - it reads as a spinning propeller on screen
    {
        static auto last = std::chrono::steady_clock::now();
        static double visPhase = 0.0;
        auto now = std::chrono::steady_clock::now();
        double dt = std::chrono::duration<double>(now - last).count();
        last = now;
        dt = clamp(dt, 0.0, 0.1);
        double rps = a.engine.s.rpm / 60.0;
        visPhase = std::fmod(visPhase + dt * (0.6 + 0.045 * rps) * (rps > 1.0 ? 1.0 : 0.0), 1.0);
        set(414, visPhase);
    }
    set(450, -a.trimPos);                                        // elevator trim tab (nose-up trim = tab down)
    set(452, clamp(a.wingFlex, -0.5, 1.0));                      // wing bending (blender/build_n227.py, wing_flex)
    // broken outer wing: 0 whole, above that broken off, up to 1 while the piece falls away behind; torn flaps: hidden
    for (int k = 0; k < 2; ++k) {
        set(size_t(453 + k), a.wingGone[k] ? clamp(0.02 + a.breakAge[k] / 2.5, 0.02, 1.0) : 0.0);
        set(size_t(455 + k), a.flapGone[k] ? 1.0 : 0.0);
    }
    const bool bus = a.elec.busVolts > 9.0;
    set(190, (!a.wingGone[0] && bus && a.sw.nav && a.sw.cb[CB_NAV_LT]) ? 1.0 : 0.0);
    set(191, (!a.wingGone[1] && bus && a.sw.nav && a.sw.cb[CB_NAV_LT]) ? 1.0 : 0.0);
    set(192, (bus && a.sw.nav && a.sw.cb[CB_NAV_LT]) ? 1.0 : 0.0);
    double sp = a.strobePhase;
    bool flash = (sp < 0.04) || (sp > 0.12 && sp < 0.16);
    set(193, (bus && a.sw.strobe && a.sw.cb[CB_STROBE] && flash) ? 1.0 : 0.0);
    set(208, (!a.wingGone[0] && bus && a.sw.landing && a.sw.cb[CB_LAND_LT]) ? 1.0 : 0.0);
    set(209, (!a.wingGone[0] && bus && a.sw.taxi && a.sw.cb[CB_TAXI_LT]) ? 1.0 : 0.0);
}

// legacy interface: array of EdDrawArgument (8-byte union of float / void* / int)
struct EdDrawArgumentCompat { union { float f; void* p; int i; }; };
DA20_EXPORT void ed_fm_set_draw_args(EdDrawArgumentCompat* array, size_t size) {
    static std::vector<float> tmp;
    tmp.assign(size, 0.0f);
    for (size_t i = 0; i < size; ++i) tmp[i] = array[i].f;
    ed_fm_set_draw_args_v2(tmp.data(), size);
    for (size_t i = 0; i < size; ++i) array[i].f = tmp[i];
}

DA20_EXPORT double ed_fm_get_shake_amplitude() {
    Aircraft& a = ac();
    double eng = a.engine.s.rpm > 100 ? 0.02 + 0.25 * a.engine.s.roughness : 0.0;
    const double bent = 0.55 * a.prop.strike * clamp(a.engine.s.rpm / 1500.0, 0.0, 1.0);   // out-of-balance propeller
    return clamp(0.35 * a.buffet + eng + bent, 0.0, 1.0);
}

DA20_EXPORT void ed_fm_configure(const char* cfg_path) { (void)cfg_path; ac(); }

DA20_EXPORT double ed_fm_get_param(unsigned index) {
    Aircraft& a = ac();
    const EngineState& e = a.engine.s;
    if (index >= P_SUSP_0_BRAKE && index < P_SUSP_0_BRAKE + 3 * P_SUSP_STRIDE) {
        unsigned wheel = (index - P_SUSP_0_BRAKE) / P_SUSP_STRIDE;
        unsigned field = index - wheel * P_SUSP_STRIDE;
        switch (field) {
            case P_SUSP_0_BRAKE: return wheel == 1 ? a.brakeL : (wheel == 2 ? a.brakeR : 0.0);
            case P_SUSP_0_POST_STATE: return 1.0;
            case P_SUSP_0_UP_LOCK: return 0.0;
            case P_SUSP_0_DOWN_LOCK: return 1.0;
            case P_SUSP_0_WHEEL_YAW: return 0.0;
            case P_SUSP_0_SELF_ATTITUDE: return wheel == 0 ? 1.0 : 0.0;   // free castering nose wheel
            default: return 0.0;
        }
    }
    switch (index) {
        case P_ENGINE_1_RPM: case P_ENGINE_1_CORE_RPM: case P_PROPELLER_1_RPM: return e.rpm;
        case P_ENGINE_1_RELATED_RPM: case P_ENGINE_1_CORE_RELATED_RPM: return e.rpm / 2800.0;
        case P_ENGINE_1_THRUST: return std::max(0.0, a.out.force.x);
        case P_ENGINE_1_RELATED_THRUST: return clamp(a.out.force.x / 1700.0, 0.0, 1.5);
        case P_PROPELLER_1_PITCH: return 0.0;
        case P_PROPELLER_1_INTEGRITY: return a.prop.integrity * (1.0 - 0.6 * a.prop.strike);
        case P_ENGINE_1_TEMPERATURE: return e.egtProbe - 273.15;
        case P_ENGINE_1_OIL_PRESSURE: return e.oilP;
        case P_ENGINE_1_FUEL_FLOW: return e.fuelFlow;
        case P_ENGINE_1_COMBUSTION: return e.combustion;
        case P_PISTON_1_MAP: return e.map;
        case P_ENGINE_1_STARTER_RELATED_RPM: return e.starterEngaged ? clamp(e.rpm / 300.0, 0.0, 1.0) : 0.0;
        case P_ENGINE_1_STARTER_RELATED_TORQUE: return e.starterEngaged ? clamp(e.starterTorque / 82.0, 0.0, 1.0) : 0.0;
        case P_ENGINE_1_TORQUE: return e.torqueBrake;
        case P_ENGINE_1_RELATIVE_TORQUE: return clamp(e.torqueBrake / 330.0, 0.0, 1.5);
        case P_ENGINE_1_MIXTURE_ALPHA: return e.phi > 0.01 ? 1.0 / e.phi : 0.0;
        case P_ENGINE_1_OPERABILITY: return 1.0 - e.damage;
        case P_ENGINE_1_FAN_PHASE: return a.propPhase * 2.0 * PI;
        case P_ENGINE_1_GAIN: return clamp(0.3 + 0.7 * a.in.throttle, 0.0, 1.0) * e.combustion;
        case P_FUEL_INTERNAL: case P_FUEL_TOTAL: return a.fuelKg;
        case P_FUEL_LOW_SIGNAL: return a.lowFuel ? 1.0 : 0.0;
        case P_ANTI_SKID: return 0.0;
        case P_STICK_CENTRAL_PITCH: return clamp(a.trimPos * 0.6, -1.0, 1.0);
        case P_STICK_FACTOR_PITCH: return clamp(0.25 + a.air.cas / (130.0 * KT), 0.2, 1.3);
        case P_STICK_SHAKE_AMP_PITCH: return 0.4 * a.buffet;
        case P_STICK_SHAKE_FREQ_PITCH: return 9.0;
        case P_STICK_CENTRAL_ROLL: return 0.0;
        case P_STICK_FACTOR_ROLL: return clamp(0.2 + a.air.cas / (150.0 * KT), 0.2, 1.1);
        case P_STICK_SHAKE_AMP_ROLL: return 0.25 * a.buffet;
        case P_STICK_SHAKE_FREQ_ROLL: return 9.0;
        default: return 0.0;
    }
}

DA20_EXPORT void ed_fm_cold_start() { g_coldStartPending = true; g_hotStartPending = false; g_throttle = 0.0; }
DA20_EXPORT void ed_fm_hot_start() { g_hotStartPending = true; g_hotStartAir = false; g_coldStartPending = false; g_throttle = 0.10; }
DA20_EXPORT void ed_fm_hot_start_in_air() { g_hotStartPending = true; g_hotStartAir = true; g_coldStartPending = false; g_throttle = 0.72; }
DA20_EXPORT bool ed_fm_make_balance(double&, double&, double&, double&, double&, double&, double&, double&, double&, double&, double&,
                                    double&, double&, double&, double&) { return false; }

DA20_EXPORT bool ed_fm_enable_debug_info() { return false; }

DA20_EXPORT size_t ed_fm_debug_watch(int level, char* buffer, size_t maxlen) {
    Aircraft& a = ac();
    const EngineState& e = a.engine.s;
    int n = std::snprintf(buffer, maxlen,
        "DA20 | IAS %5.1f kt TAS %5.1f AoA %5.1f beta %4.1f CLw %4.2f | RPM %4.0f MAP %4.1f FF %4.1f gph phi %4.2f CHT %3.0fF OIL %3.0fF/%2.0fpsi "
        "| BUS %4.1fV %+5.1fA | flap %2.0f trim %+4.2f | fuel %4.1f gal | lua %s",
        a.air.ias / KT, a.air.tas / KT, a.alphaDeg, a.betaDeg, a.wingCL, e.rpm, e.map / INHG,
        e.fuelFlow * 3600 / AVGAS_KG_PER_L / USG, e.phi, CtoF(e.cht - 273.15), CtoF(e.oilT - 273.15), e.oilP / PSI,
        a.elec.busVolts, a.elec.batteryAmps, a.flapDeg, a.trimPos, a.fuelKg / AVGAS_KG_PER_L / USG,
        g_bridge.ok ? "ok" : "missing");
    (void)level;
    return n > 0 ? (size_t)n : 0;
}

DA20_EXPORT void ed_fm_set_plugin_data_install_path(const char* path) { if (path) g_installPath = path; crewNetInit(); }
DA20_EXPORT void ed_fm_on_planned_failure(const char* name) { if (name) ac().setFailure(name, true); }
DA20_EXPORT void ed_fm_on_damage(int element, double element_integrity_factor) { ac().onDamage(element, element_integrity_factor); }
DA20_EXPORT void ed_fm_repair() { ac().repair(); }
DA20_EXPORT bool ed_fm_need_to_be_repaired() {
    Aircraft& a = ac();
    if (a.engine.s.damage > 0.05 || a.fail.engine) return true;
    if (a.canopyGone || a.prop.strike > 0.0 || a.flapJam || a.strain > 0.02 || a.wingGone[0] || a.wingGone[1]) return true;
    for (int i = 0; i < a.nStrips; ++i) if (a.strips[i].integrity < 0.999) return true;
    return false;
}
DA20_EXPORT void ed_fm_set_immortal(bool value) { ac().immortal = value; }
DA20_EXPORT void ed_fm_unlimited_fuel(bool value) { ac().unlimitedFuel = value; }
DA20_EXPORT void ed_fm_set_easy_flight(bool value) { (void)value; }
// options of the mission editor (AddPropAircraft)
DA20_EXPORT void ed_fm_set_property_numeric(const char* property_name, float value) {
    if (!property_name || !std::isfinite(value)) return;
    const std::string n = property_name;
    if (n == "NetCrewControlPriority") g_c.priority = int(std::lround(value));
    if (n == "PilotWeight") g_load.pilot = value; else if (n == "PassengerWeight") g_load.right = value; else if (n == "BaggageWeight") g_load.bag = value;
}
DA20_EXPORT void ed_fm_set_property_string(const char* property_name, const char* value) { (void)property_name; (void)value; }

DA20_EXPORT void ed_fm_release() {
    if (g_ac) saveHours(*g_ac);
    g_hours = HourMeter();
    if (g_c.record) std::fclose(g_c.record);
    g_crew.stop(); g_c = Crew(); g_follow = FollowMeter(); g_rain = RainState();
    delete g_ac;
    g_ac = nullptr;
    g_plans = PlanStore(); g_load = Load(); for (int i = 0; i < kPlans; ++i) planParam(i)->h = nullptr;
    const bool reading = g_taxi.working || g_taxi.stale;
    g_taxi = TaxiState(); g_taxi.stale = reading; for (int i = 0; i < kTaxi; ++i) taxiParam(i)->h = nullptr;
    for (int i = 0; i < kScriptN; ++i) scriptParam(i)->h = nullptr;
    g_perf.begun = false;
    g_mass = MassBook(); g_dcsMass = 0.0; g_toeBrakes = false; g_throttle = 0.0;
    g_bridge = Bridge();
    pi_cb.clear();
    // reset cached handles so the next aircraft re-resolves them
    Param* all[] = {&pi_ctlPrio, &po_linkHere, &po_linkKey, &pi_ctlReq, &pi_seat, &po_linkMode, &po_linkFly, &po_linkState, &pi_bat, &pi_gen, &pi_av, &pi_pump, &pi_prime, &pi_ign, &pi_mix, &pi_valve, &pi_altair, &pi_flapsw, &pi_trimsw,
                    &pi_park, &pi_nav, &pi_strobe, &pi_land, &pi_taxi, &pi_map, &pi_instlt, &pi_canopy, &pi_latch, &pi_baro, &pi_stbybaro, &pi_luaAlive,
                    &po_rpm, &po_map, &po_ff, &po_oilT, &po_oilP, &po_cht, &po_egt, &po_fuelP, &po_fuelQ, &po_busV, &po_avV, &po_amps,
                    &po_genFail, &po_lowFuel, &po_starter, &po_ias, &po_cas, &po_tas, &po_alt, &po_palt, &po_stbyAlt, &po_vs, &po_oat,
                    &po_aoa, &po_slip, &po_flap, &po_trim, &po_horn, &po_thr, &po_stickP, &po_stickR, &po_ped, &po_brkL, &po_brkR,
                    &po_running, &po_hobbs, &po_tach, &po_gs, &po_failAhrs, &po_failAdc, &po_combust, &po_vib, &po_flapMoving, &po_soc,
                    &po_tat, &po_fuelKg, &po_wow, &po_canopyGone, &po_rpmInd, &po_impact, &po_strike, &po_rain,
                    &po_crack, &po_flapJam, &po_flutter, &po_strain, &po_wingGone, &po_mass, &po_behind, &po_nx, &po_ny, &po_nz, &pi_com1RxR, &pi_com2RxR, &pi_com1TxR, &pi_com2TxR, &pi_wPilot, &pi_wRight, &pi_wBag, &pi_txwReq, &po_txwN, &po_txwSeq, &pi_fplMap, &pi_fplW, &pi_fplSeq, &po_fplReady, &po_fplAck,
                    &pi_objCom1, &pi_objCom2, &pi_objIcom, &pi_com1Mhz, &pi_com2Mhz, &pi_com1Rx, &pi_com2Rx, &pi_com1Tx, &pi_com2Tx,
                    &pi_com1Pwr, &pi_com2Pwr, &pi_com1Vol, &pi_com2Vol, &pi_ptt, &po_link, &po_tuneSeq, &po_tuneCom, &po_tuneMhz};
    for (Param* p : all) p->h = nullptr;
    g_radio.reset(); g_radioInit = false;
    g_radioT = g_radioNext = 0.0; g_pttSeq = -1.0; g_tuneSeq = 0.0;
    g_pitchAxis = g_rollAxis = g_yawAxis = 0; g_pitchKey = g_rollKey = g_yawKey = g_thrKey = 0;
    g_pitchKeyVal = g_rollKeyVal = g_yawKeyVal = 0; g_brakeL = g_brakeR = 0; g_brakeKeyL = g_brakeKeyR = false;
}

// DCS calls this when it loads the DLL, before there is a cockpit
DA20_EXPORT void ed_module_initialize() { crewNetInit(); }
DA20_EXPORT void ed_module_release() { crewNetRelease(); }

#ifdef DA20_TEST
void crewTestChannel(const CrewChannel* c) { g_crew.setChannel(c); }
void crewTestDeaf(bool on) { g_crew.testDeaf = on; }
bool crewTestThroughDcs() { return g_crew.throughDcs(); }
// offline test: packet loss, and where the other side listens
static double g_testLoss = 0; static unsigned short g_testPort = 0;
void crewTestLink(double loss, unsigned short peerPort) { g_testLoss = loss; if (peerPort) g_testPort = peerPort; g_crew.testLoss = loss; }
static void crewTestTick() { g_crew.testLoss = g_testLoss; g_crew.noteMultiplayer(); static bool once = false; if (!once && g_testPort) { once = true; g_crew.testPeer(0x7f000001u, g_testPort); } }
#endif

#ifdef _WIN32
BOOL APIENTRY DllMain(HMODULE, DWORD, LPVOID) { return TRUE; }
#endif
