// How DCS shows an aircraft that another computer moves, and how to fly it all the same.
//
// The second player of a shared cockpit sees the aircraft through DCS's network code. That code follows the true movement like a mass on a soft
// spring: it starts late and swings past the end. Measured on 30 December 2026 from a video of the right seat (outside view against the G500, whose
// attitude came over our own link; 95 to 118 kt, error 0.5 to 1 degree of 20):
//      shown'' + d shown' + k shown = v true' + k true          k = 6.4 1/s2, d = 3.4 1/s, v = 5.0 1/s
// Together with the way of the stick to the other computer the roll came 0.35 s after the stick.
//
// FollowInverse turns this round. The aircraft adds up what the stick does, so a filter in front of the stick has the same effect as one behind the
// aircraft: with the inverse of DCS's filter there, the player sees the movement his stick would have made, about 0.15 s later and without the swing.
// (Flight simulators compensate the delay of their pictures in a similar way.) The slow part is untouched: a stick held still is passed on as it is.
//
// FollowMeter measures k, d and v in flight, from the attitude the other computer sends and the one DCS shows here. DCS uses two settings, for
// objects slower and faster than 180 km/h; each has its own values.
#pragma once
#include <cstddef>
#include <cstdint>

namespace da20 {

struct FollowModel {
    double k = 6.4, d = 3.4, v = 5.0;
    bool sane() const { return k > 1.0 && k < 90.0 && d > 0.8 && d < 25.0 && v > 0.4 && v < 30.0; }
};

class FollowInverse {
public:
    void reset(double x) { a_ = b_ = q_ = x; on_ = true; }
    void stop() { on_ = false; }
    double run(double x, double dt, const FollowModel& m);          // stick now, seconds since the last call -> stick for the aircraft
private:
    double a_ = 0, b_ = 0, q_ = 0; bool on_ = false;
};

class FollowMeter {
public:
    static constexpr double kLimit = 50.0;                          // m/s: DCS changes its setting at 180 km/h
    void reset();                                                   // forgets the samples, keeps the values
    void truth(double tOther, double now, double roll, double pitch);              // from the other computer: its clock (s), attitude (rad)
    void shown(double now, double roll, double pitch, double speed);               // what DCS shows here, every step (m/s)
    int work(double now);                                           // one small piece of the calculation; 1 / 2: new values for slow / fast flight
    void shift(double gap);                                         // the game stood still

    FollowModel use(double speed) const { return m[speed > kLimit]; }
    FollowModel m[2];                                               // [0] below 180 km/h, [1] above
    int found[2] = {0, 0};                                          // how often measured
    double error[2] = {0, 0}, size[2] = {0, 0}, late[2] = {0, 0};   // of the last result: deg, deg, s (after the link)
    double truthRoll(double t) const;                               // (for the record)
    double truthPitch(double t) const;

private:
    struct T { double t; float r, p; };
    struct S { double t; float r, p, v; };
    static constexpr int kT = 1024, kS = 1600;
    T tr_[kT]; S sh_[kS]; int nT_ = 0, nS_ = 0;                     // rings: n = written so far
    double off_ = 0; bool haveOff_ = false;
    // the fit: window of kSec seconds, input every kH, comparison every kEvery-th of them
    static constexpr double kH = 0.010, kSec = 12.0, kLead = 0.30;
    static constexpr int kN = int(kSec / kH + 0.5), kPre = int(kLead / kH + 0.5), kEvery = 5, kM = kN / kEvery;
    float in_[2][kPre + kN + 1]; float out_[2][kM + 1];
    int regime_ = 0;
    double next_ = 0;
    int stage_ = 0, iter_ = 0;                                      // 0 idle, 1 start value, 2..5 slopes, 6 trial
    double q_[4], base_ = 0, lam_ = 0;                              // k, d, v, delay
    float res_[2 * (kM + 1)], jac_[4][2 * (kM + 1)], tmp_[2 * (kM + 1)];
    double try_[4];
    bool prepare(double now);
    double cost(const double* q, float* res) const;
    bool solve();
    int finish();
    bool at(double t, double& r, double& p) const;
};

} // namespace da20
