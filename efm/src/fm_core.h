// DA20-C1 Eclipse external flight model for DCS World - core simulation (platform independent)
//
// Everything in here is plain C++17 with no Windows/DCS dependency, so the very same code
// runs inside DCS (via dcs_api.cpp) and in the offline test harness (test/harness.cpp).
//
// Sources for the numbers: DA20-C1 AFM (Doc DA202-C1) sections 1, 2, 4, 5, 7; EASA TCDS A.067;
// Continental IO-240-B data; Sensenich W69EK7-63 fixed pitch propeller.
#pragma once
#include "fm_math.h"
#include <cstdint>
#include <string>

namespace da20 {

// ------------------------------------------------------------------------------------------
// Environment and pilot input supplied every frame
// ------------------------------------------------------------------------------------------
struct Environment {
    double rho = 1.225;      // kg/m3
    double p = 101325.0;     // Pa static
    double T = 288.15;       // K
    double a = 340.3;        // speed of sound m/s
    double h_msl = 0.0;      // m
    double h_agl = 10.0;     // m, CG height above the surface below
    Vec3 v_air;              // velocity of the CG relative to the air, body axes (m/s)
    Vec3 omega;              // body rates (rad/s)
    Vec3 accel;              // body linear acceleration (m/s2) - coordinate accel, without gravity
    double pitch = 0, roll = 0, yaw = 0;  // Euler angles (rad)
};

struct PilotInput {
    double pitch = 0;     // -1..1, +1 = stick fully aft (nose up)
    double roll = 0;      // -1..1, +1 = right
    double yaw = 0;       // -1..1, +1 = right pedal
    double throttle = 0;  // 0..1
    double brakeL = 0, brakeR = 0;  // 0..1 toe brakes
};

// Cockpit switch states (written by the Lua cockpit devices as cockpit parameters)
enum Ignition { IGN_OFF = 0, IGN_R = 1, IGN_L = 2, IGN_BOTH = 3, IGN_START = 4 };

enum Breaker {
    CB_GEN = 0, CB_PFD, CB_ENG_INST, CB_FUEL_PUMP, CB_FLAPS, CB_TRIM, CB_STARTER, CB_AVIONICS,
    CB_COM_NAV, CB_XPDR, CB_AUDIO, CB_NAV_LT, CB_STROBE, CB_LAND_LT, CB_TAXI_LT, CB_INST_LT,
    CB_BATTERY, CB_GEN_CONTROL, CB_MASTER_CTRL, CB_COM1, CB_COM2, CB_AH, CB_TAS, CB_COOLING, CB_FUEL_PRESS,
    CB_EGT, CB_FUEL_QTY, CB_ADC, CB_AHRS,
    CB_COUNT
};
extern const char* const kBreakerNames[CB_COUNT];

struct Switches {
    bool bat = false, gen = false, avionics = false;
    bool fuelPump = false, prime = false;
    int ignition = IGN_OFF;
    double mixture = 1.0;      // 0 = idle cut-off, 1 = full rich
    bool fuelValveOpen = true;
    bool altAir = false;
    int flapSwitch = 0;        // 0 CRUISE, 1 T/O, 2 LDG
    int trimSwitch = 0;        // -1 nose down, 0, +1 nose up
    bool parkingBrake = false;
    bool nav = false, strobe = false, landing = false, taxi = false, map = false;
    double instLights = 0.0;   // dimmer 0..1
    double canopy = 0.0;       // 0 closed & locked .. 1 open
    bool canopyLocked = true;
    double baroInHg = 29.92;   // G500 altimeter setting
    double stbyBaroInHg = 29.92;
    bool cb[CB_COUNT];
    Switches() { for (bool& b : cb) b = true; }
};

// Failures that can be triggered from the mission editor (ids match DA20-C1.lua Failures table)
struct Failures {
    bool engine = false, magL = false, magR = false, mechPump = false, elecPump = false;
    bool generator = false, flapMotor = false, trimRunaway = false;
    bool pitotBlocked = false, staticBlocked = false, ahrs = false, adc = false, roughEngine = false;
};

// ------------------------------------------------------------------------------------------
// Lifting surface strip (blade element along the span of wing / tail / fin)
// ------------------------------------------------------------------------------------------
enum SurfaceKind { SURF_WING, SURF_HTAIL, SURF_VTAIL };
enum ControlKind { CTRL_NONE, CTRL_FLAP, CTRL_AILERON_L, CTRL_AILERON_R, CTRL_ELEVATOR, CTRL_RUDDER };

struct AirfoilData {
    double a0;          // 2D lift slope (1/rad)
    double alpha0;      // zero lift angle (rad)
    double clmax, clmin;
    double cd0, cdk, clOpt; // cd = cd0 + cdk*(cl-clOpt)^2
    double cm0;
};

struct Strip {
    SurfaceKind kind;
    ControlKind ctrl;
    int side;             // -1 left, +1 right, 0 centre (fin)
    Vec3 pos;             // quarter-chord point, body axes rel. to reference point
    Vec3 span;            // unit span axis pointing outboard (or up for the fin)
    Vec3 normal0;         // "lift positive" normal before incidence
    double area, chord;
    double incidence;     // rad
    double ctrlChordFrac; // control surface chord fraction (0 if none)
    double clmaxFactor;   // local CLmax multiplier (tip stall, asymmetry)
    double slipFactor;    // fraction of propeller slipstream reaching this strip
    double integrity = 1.0;
    int damageCell = -1;
    // run-time results
    double alpha = 0, cl = 0, clLinRatio = 0, q = 0;
    bool stalled = false;
};

// ------------------------------------------------------------------------------------------
// Propeller (live blade-element / momentum model with crossflow -> P-factor, normal force)
// ------------------------------------------------------------------------------------------
struct PropResult {
    double thrust = 0;   // N along prop axis
    double torque = 0;   // N.m absorbed (positive opposes engine)
    Vec3 force;          // total aerodynamic force on the prop, body axes
    Vec3 moment;         // moment of prop forces about the hub (asymmetric thrust)
    double vInduced = 0; // m/s at the disc
    double J = 0;
    double efficiency = 0;
};

class Propeller {
public:
    static constexpr int NR = 12;   // radial stations
    static constexpr int NAZ = 6;   // azimuth samples
    double D = 1.7526;              // 69 in
    double pitchIn = 62.5;          // effective pitch at 75%R (nominal W69EK7-63), inches
    int blades = 2;
    double chordScale = 0.95;
    double inertia = 1.35;          // kg m2, wooden prop + crank/flywheel
    Vec3 hub{1.95, 0.08, 0.0};
    Vec3 axis;                      // unit thrust axis
    double vi = 0.0;                // induced velocity state
    double integrity = 1.0;
    double strike = 0.0;            // 0 = straight blades .. 1 = badly bent (prop strike)
    double staticTorqueGain = 0.18;
    double midJRelief = 0.13;

    void init();
    PropResult evaluate(const Vec3& vHub, double omegaShaft, double rho, double aSound, double dt);
private:
    double r_[NR], c_[NR], beta_[NR], dr_[NR];
    double va_[NR] = {0}, vt_[NR] = {0};   // annular axial / tangential induced velocity (warm start)
};

// ------------------------------------------------------------------------------------------
// Continental IO-240-B piston engine with fuel injection
// ------------------------------------------------------------------------------------------
struct EngineState {
    double omega = 0;          // crank rad/s
    double rpm = 0;
    double map = 101325;       // Pa
    double airFlow = 0;        // kg/s
    double fuelFlow = 0;       // kg/s actually burned/consumed
    double phi = 0;            // equivalence ratio in the cylinders (1 = stoich)
    double torqueBrake = 0;    // N.m delivered to the prop shaft (incl. friction)
    double powerBrake = 0;     // W
    double combustion = 0;     // 0..1 smoothed firing quality
    bool running = false;
    double cht = 288, oilT = 288, egt = 288;  // K
    double egtProbe = 288;     // K, lagged thermocouple
    double oilP = 0;           // Pa
    double fuelP = 0;          // Pa
    double wetFuel = 0;        // kg of liquid fuel in ports/cylinders (priming)
    double lineFuel = 0.12;    // kg of fuel in lines downstream of the valve
    double starterTorque = 0;
    bool starterEngaged = false;
    double damage = 0;         // 0..1 accumulated
    double chtHotTime = 0, oilHotTime = 0, overspeedTime = 0;
    bool seized = false;
    double roughness = 0;
};

class Engine {
public:
    EngineState s;
    bool dead = false;            // planned engine failure
    bool magLFail = false, magRFail = false, mechPumpFail = false, rough = false;
    // returns brake torque (N.m) to apply to the shaft this step
    void step(double dt, const Environment& env, double throttle, const Switches& sw,
              double busVolts, bool starterPowered, bool fuelPumpLowOn, bool fuelPumpHighOn,
              double tankFuelKg, double propTorque, double propInertia, double vCooling, double vSlip,
              double& omegaShaft, double& fuelUsedKg);
    void coldStart(double ambientK);
    void hotStart(double ambientK, double rpm);
};

// ------------------------------------------------------------------------------------------
// Electrical system: 12 V battery, 40 A generator, main bus + avionics bus
// ------------------------------------------------------------------------------------------
struct Electrical {
    double soc = 0.95;         // battery state of charge
    double capacityAh = 20.0;
    double busVolts = 0.0;     // main bus
    double avVolts = 0.0;      // avionics bus
    double batteryAmps = 0.0;  // + charging / - discharging (ammeter)
    double genAmps = 0.0;
    double loadAmps = 0.0;
    bool genOnline = false;
    bool starterPowered = false;
    bool genFail = false;
    void step(double dt, const Switches& sw, double engineRpm, double loads, double avLoads, bool starterDemand);
    bool mainPowered() const { return busVolts > 8.0; }
    bool avPowered() const { return avVolts > 8.0; }
};

// ------------------------------------------------------------------------------------------
// Air data (pitot-static under the left wing, with AFM position error)
// ------------------------------------------------------------------------------------------
struct AirData {
    double ias = 0, cas = 0, tas = 0, mach = 0; // m/s
    double pressureAltFt = 0, baroAltFt = 0, stbyAltFt = 0, vsFpm = 0, oatC = 15, tatC = 15;
    double vsFilt = 0, lastAlt = 0;
    bool init = false;
    double frozenP = 101325.0, frozenQc = 0.0;
};

// ------------------------------------------------------------------------------------------
// The whole aircraft
// ------------------------------------------------------------------------------------------
struct Outputs {
    Vec3 force;   // body axes, applied at CG
    Vec3 moment;  // body axes about CG
};

class Aircraft {
public:
    Aircraft();
    void init();
    void coldStart();
    void hotStart(bool inAir);

    void step(double dt);

    // inputs set from outside each frame
    Environment env;
    PilotInput in;
    Switches sw;
    Vec3 cg;               // current centre of mass (body axes) as reported by DCS
    double mass = 760.0;
    double groundHeight = 0.0;  // surface height under aircraft (m MSL)
    bool keyBrakes = false;     // keyboard "W" wheel brake
    bool unlimitedFuel = false;
    bool immortal = false;
    Failures fail;
    void setFailure(const std::string& id, bool on);

    // results
    Outputs out;
    double fuelKg = 60.0;       // tank contents (usable + unusable)
    Vec3 tankPos{-0.58, -0.05, 0.0};

    // state visible to cockpit / DCS
    Propeller prop;
    Engine engine;
    Electrical elec;
    AirData air;
    double flapPos = 0.0;       // 0..1 (0..45 deg)
    bool trimToSpeed = false;   // set the trim for the speed at the first step (air start)
    double trimPos = 0.0;       // -1 (full nose down) .. +1 (full nose up)
    double elevatorDeg = 0, aileronLDeg = 0, aileronRDeg = 0, rudderDeg = 0, flapDeg = 0;
    double propPhase = 0.0;     // 0..1
    double alphaDeg = 0, betaDeg = 0;
    double slipBall = 0.0;      // -1..1 (+ = ball right)
    double stallHorn = 0.0;
    double buffet = 0.0;
    double tachError = 0.0;     // rpm the tachometer reads wrong by (bent propeller: the needle jumps about)
    double needleShake = 0.0;   // -1..1 flutter of the other engine gauges with a bent propeller
    int impactCount = 0;        // goes up when the ELT's g-switch would close (crash)
    bool canopyGone = false;    // torn off by the airflow (opened too far at too high a speed); back on after a repair
    // structure (limits of the flight manual: +4.4 / -2.2 g, +2.0 / 0 g with flaps, VNE 164 KIAS, VFE 100 / 78 KIAS)
    bool wingGone[2] = {false, false};   // outer wing broken off: left, right
    bool flapJam = false;                // flap drive bent: the flaps stay where they are
    bool flapGone[2] = {false, false};   // flap torn off: left, right
    double strain = 0.0;                 // 0..1 cracks from flying over the limit load: the wing then breaks earlier
    double flutter = 0.0;                // 0..1 shaking beyond VNE
    double breakAge[2] = {0, 0};         // seconds since the wing broke (the piece is seen falling away)
    int crackCount = 0;                  // goes up with every loud bang: a wing or a flap, the flap drive
    double wingLoad[2] = {1, 1};         // bending load of each wing, in g of a level flight at 800 kg
    double brakeL = 0, brakeR = 0;
    double wingCL = 0;
    double strobePhase = 0;
    double wingFlex = 0;        // upward bend of the wings: 0 = as on the ground, 1 = 0.40 m at the tips
    double wingFlexRate = 0;
    double hobbsHours = 0;      // hour meter on the panel
    double tachHours = 0;       // counter in the rpm gauge: runs with the engine speed
    double simTime = 0;
    bool lowFuel = false;
    double gForce = 1.0;
    Vec3 nBody{0.0, 1.0, 0.0};      // what a plumb bob in the cockpit feels, in g: forward, up, right (standby horizon, magnetic compass)
    double groundSpeedKt = 0;

    Strip strips[40];
    int nStrips = 0;
    int nWingStrips = 0;
    AirfoilData foilWing, foilTail;

    void onDamage(int element, double integrity);
    void strikeProp(double extra = 0.0);     // the propeller has hit something
    void breakWing(int side);                // 0 left, 1 right: the wing breaks off outboard of the flap
    void structure(double dt);               // loads, flutter and flap speed against the limits
    void matchDamage();                      // lift of the wing strips as wingGone says (shared cockpit: it came from the other computer)
    bool structHold = false;                 // the other computer decides what breaks
    double propClearance() const;            // lowest point of the propeller disc above the surface (m)
    void repair();
    void setInternalFuel(double kg) { fuelKg = clamp(kg, 0.0, kFuelTotalKg); }

    // constants
    static constexpr double kWingArea = 11.6;
    static constexpr double kSpan = 10.87;
    static constexpr double kMAC = 1.09;
    static constexpr double kFuelTotalKg = 24.5 * USG * AVGAS_KG_PER_L;   // 66.6 kg
    static constexpr double kFuelUnusableKg = 0.5 * USG * AVGAS_KG_PER_L; // 1.36 kg
    static constexpr double kPropX = 1.776, kPropY = 0.479, kPropR = 0.715;   // hub and tip radius of the 3D model
    static constexpr double kLiftArm = 2.26;      // (m) where half the lift of one wing acts
    static constexpr double kFlapMaxDeg = 45.0;
    static constexpr double kFlapTODeg = 15.0;

    // tuning (public so the harness can calibrate)
    double cd0Parasite = 0.0210;
    double wingE = 0.82;
    double downwashK = 1.0;
    double cmAlphaFus = 0.40;
    double cnBetaFus = 0.025;
    double stallAsym = 0.0;     // -1..1 random per flight
    double rudderMaxDeg = 25.0;
    double elevUpDeg = 24.0, elevDownDeg = 16.0;
    double ailUpDeg = 21.0, ailDownDeg = 15.0;
    double trimEquivUpDeg = 9.0, trimEquivDownDeg = 6.0;  // trim tab effect expressed as elevator equivalent
    double rudderTabDeg = -1.46, aileronTabDeg = 0.12;       // ground-adjustable rigging tabs (fixed)

    void buildGeometry();
private:
    double bend_[2] = {0, 0}, overT = 0.0, flutterT = 0.0, flapT = 0.0;
    double needleHold = 0.0, needleNext = 0.0, gSwitchDv = 0.0;
    unsigned noiseSeed = 20231u;
    bool gSwitchClosed = false;
    void computeAero(Vec3& F, Vec3& M, double slipDV, double swirl);
    double airfoilCl(const AirfoilData& f, double alpha, double dAlpha0, double dClmax, double clmaxFactor,
                     double& cd, double& cm, double& linRatio, bool& stalled, double ctrlCdIncr) const;
    void updateAirData(double dt);
    double tailDownwash = 0.0;
    double CLw_prev = 0.3, CLh_prev = 0.0, CLv_prev = 0.0;
    double flapTarget() const;
};

} // namespace da20
