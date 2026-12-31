#include "follow.h"
#include <algorithm>
#include <cmath>
#include <cstring>

namespace da20 {
namespace {
constexpr double RAD = 57.29577951308232;
constexpr double kPeak = 5.0;               // how hard a sudden movement of the stick may be pushed, whatever DCS's filter looks like
constexpr double kAhead = 0.06;             // s: looks ahead by this much, against a part of the time the stick and the picture travel
}

// (s2/k + d/k s + 1) / (v/k s + 1), behind two short lags that keep the noise of the stick out and a little lead
double FollowInverse::run(double x, double dt, const FollowModel& m) {
    if (!on_) reset(x);
    const double T1 = std::max(0.03, m.v / m.k), T2 = m.d / m.k, T3 = 1.0 / m.k;
    const double tau = std::max(0.04, T3 / (T1 * kPeak));
    dt = std::min(std::max(dt, 0.0), 0.25);
    const int n = std::max(1, int(std::ceil(dt / 0.002)));
    const double h = dt / n;
    double out = q_;
    for (int i = 0; i < n; ++i) {
        const double da = (x - a_) / tau, db = (a_ + kAhead * da - b_) / tau, dq = (b_ - q_) / T1, ddq = (db - dq) / T1;
        out = T3 * ddq + T2 * dq + q_;
        a_ += da * h; b_ += db * h; q_ += dq * h;
    }
    return out;
}

void FollowMeter::reset() { nT_ = nS_ = 0; haveOff_ = false; stage_ = 0; next_ = 0; }

void FollowMeter::shift(double gap) {
    (void)gap;                              // the two clocks run on, but the record has a hole: start again
    nT_ = nS_ = 0; stage_ = 0;
}

void FollowMeter::truth(double tOther, double now, double roll, double pitch) {
    if (!std::isfinite(tOther + now + roll + pitch)) return;
    const double o = now - tOther;
    // the quickest packet tells the difference between the two clocks best; they may drift apart a little
    if (!haveOff_ || std::fabs(o - off_) > 5.0) { off_ = o; haveOff_ = true; nT_ = 0; stage_ = 0; }
    else off_ = std::min(off_ + 0.000005, o);
    const double t = tOther + off_;
    if (nT_ && t <= tr_[(nT_ - 1) % kT].t) return;
    tr_[nT_ % kT] = {t, float(roll), float(pitch)}; ++nT_;
    if (nT_ > 1000000000) nT_ = kT + nT_ % kT;
}

void FollowMeter::shown(double now, double roll, double pitch, double speed) {
    if (!std::isfinite(now + roll + pitch + speed)) return;
    const S s{now, float(roll), float(pitch), float(speed)};
    // several steps belong to one picture: the last one counts
    if (nS_ && now - sh_[(nS_ - 1) % kS].t < 0.004) { const double t = sh_[(nS_ - 1) % kS].t; sh_[(nS_ - 1) % kS] = s; sh_[(nS_ - 1) % kS].t = t; return; }
    if (nS_ && now - sh_[(nS_ - 1) % kS].t < 0.009) return;
    sh_[nS_ % kS] = s; ++nS_;
    if (nS_ > 1000000000) nS_ = kS + nS_ % kS;
}

bool FollowMeter::at(double t, double& r, double& p) const {
    const int lo = std::max(0, nT_ - kT);
    if (nT_ - lo < 2 || t > tr_[(nT_ - 1) % kT].t || t < tr_[lo % kT].t) return false;
    int a = lo, b = nT_ - 1;
    while (b - a > 1) { const int c = (a + b) / 2; if (tr_[c % kT].t <= t) a = c; else b = c; }
    const T &A = tr_[a % kT], &B = tr_[b % kT];
    const double f = B.t > A.t ? (t - A.t) / (B.t - A.t) : 0.0;
    r = A.r + (B.r - A.r) * f; p = A.p + (B.p - A.p) * f;
    return B.t - A.t < 0.30;
}
double FollowMeter::truthRoll(double t) const { double r = 0, p = 0; if (nT_) { t = std::min(t, tr_[(nT_ - 1) % kT].t); at(t, r, p); } return r; }
double FollowMeter::truthPitch(double t) const { double r = 0, p = 0; if (nT_) { t = std::min(t, tr_[(nT_ - 1) % kT].t); at(t, r, p); } return p; }

// takes the last kSec seconds out of the two records, if they are complete, at one speed setting and with enough movement in them
bool FollowMeter::prepare(double now) {
    if (nT_ < 60 || nS_ < 200) return false;
    const double t1 = std::min(tr_[(nT_ - 1) % kT].t, sh_[(nS_ - 1) % kS].t), t0 = t1 - kSec;
    if (now - t1 > 0.5) return false;
    const int lo = std::max(0, nS_ - kS);
    if (sh_[lo % kS].t > t0 - 0.05) return false;
    double r, p, rr = 0, pp = 0, sr = 0, sp = 0, dr = 0, dp = 0;
    for (int i = 0; i <= kPre + kN; ++i) {
        if (!at(t0 - kLead + i * kH, r, p) || std::fabs(r) > 2.4 || std::fabs(p) > 1.2) return false;
        in_[0][i] = float(r); in_[1][i] = float(p);
        if (i) { dr += (r - in_[0][i - 1]) * (r - in_[0][i - 1]); dp += (p - in_[1][i - 1]) * (p - in_[1][i - 1]); }
        sr += r; sp += p; rr += r * r; pp += p * p;
    }
    const double n = kPre + kN + 1;
    const double roll = RAD * std::sqrt(std::max(0.0, rr / n - sr * sr / n / n)), pitch = RAD * std::sqrt(std::max(0.0, pp / n - sp * sp / n / n));
    const double rollRate = RAD * std::sqrt(dr / n) / kH, pitchRate = RAD * std::sqrt(dp / n) / kH;
    if (!((roll > 4.0 && rollRate > 4.0) || (pitch > 2.0 && pitchRate > 2.0))) return false;
    int j = nS_ - 1;
    while (j > lo && sh_[j % kS].t > t0) --j;
    float vMin = 1e9f, vMax = -1e9f;
    for (int i = 0; i <= kM; ++i) {
        const double t = std::min(t0 + i * kEvery * kH, t1);
        while (j < nS_ - 2 && sh_[(j + 1) % kS].t < t) ++j;
        const S &A = sh_[j % kS], &B = sh_[(j + 1) % kS];
        if (B.t - A.t > 0.20 || A.t > t + 1e-6) return false;
        const double f = B.t > A.t ? std::min(1.0, (t - A.t) / (B.t - A.t)) : 0.0;
        out_[0][i] = float(A.r + (B.r - A.r) * f); out_[1][i] = float(A.p + (B.p - A.p) * f);
        if (std::fabs(out_[0][i]) > 2.4f) return false;
        vMin = std::min(vMin, B.v); vMax = std::max(vMax, B.v);
    }
    if (vMin > kLimit + 1.0) regime_ = 1; else if (vMax < kLimit - 1.0) regime_ = 0; else return false;
    return true;
}

// difference between what DCS showed and what the formula makes of the true movement; how the window begins (position and speed) is left free
double FollowMeter::cost(const double* q, float* res) const {
    const double k = q[0], d = q[1], v = q[2], late = q[3];
    double h1[2] = {1, 0}, h2[2] = {0, 1};
    double y[2][2] = {{0, 0}, {0, 0}};
    const double shift = kPre - late / kH; const int s0 = int(std::floor(shift)); const float sf = float(shift - s0);
    const double u0[2] = {in_[0][kPre], in_[1][kPre]};
    double a11 = 0, a12 = 0, a22 = 0, b1[2] = {0, 0}, b2[2] = {0, 0};
    static thread_local float g1[kM + 1], g2[kM + 1];
    int o = 0;
    auto step = [&](double* w, double ua, double ub) {              // w'' = u - d w' - k w, Heun
        const double p1 = w[1], q1 = ua - d * w[1] - k * w[0], w0 = w[0] + kH * p1, w1 = w[1] + kH * q1;
        const double q2 = ub - d * w1 - k * w0;
        w[0] += 0.5 * kH * (p1 + w1); w[1] += 0.5 * kH * (q1 + q2);
    };
    auto input = [&](int ax, int i) { const int j = std::min(std::max(s0 + i, 0), kPre + kN - 1); return in_[ax][j] + (in_[ax][j + 1] - in_[ax][j]) * sf - u0[ax]; };
    for (int i = 0; i <= kN; ++i) {
        if (i % kEvery == 0) {
            g1[o] = float(v * h1[1] + k * h1[0]); g2[o] = float(v * h2[1] + k * h2[0]);
            a11 += g1[o] * g1[o]; a12 += g1[o] * g2[o]; a22 += g2[o] * g2[o];
            for (int ax = 0; ax < 2; ++ax) {
                const float e = float(out_[ax][o] - u0[ax] - (v * y[ax][1] + k * y[ax][0]));
                res[ax * (kM + 1) + o] = e; b1[ax] += e * g1[o]; b2[ax] += e * g2[o];
            }
            ++o;
        }
        if (i == kN) break;
        for (int ax = 0; ax < 2; ++ax) step(y[ax], input(ax, i), input(ax, i + 1));
        step(h1, 0, 0); step(h2, 0, 0);
    }
    const double det = a11 * a22 - a12 * a12;
    double sum = 0;
    for (int ax = 0; ax < 2; ++ax) {
        const double a = det > 1e-12 ? (b1[ax] * a22 - b2[ax] * a12) / det : 0.0, b = det > 1e-12 ? (b2[ax] * a11 - b1[ax] * a12) / det : 0.0;
        for (int i = 0; i <= kM; ++i) { float& e = res[ax * (kM + 1) + i]; e -= float(a * g1[i] + b * g2[i]); sum += double(e) * e; }
    }
    return std::isfinite(sum) ? sum : 1e30;
}

// next step of the fit (Levenberg-Marquardt; k, d and v in proportion, the delay in seconds)
bool FollowMeter::solve() {
    const int n = 2 * (kM + 1);
    double A[4][5] = {};
    for (int a = 0; a < 4; ++a) {
        for (int b = a; b < 4; ++b) { double s = 0; for (int i = 0; i < n; ++i) s += double(jac_[a][i]) * jac_[b][i]; A[a][b] = A[b][a] = s; }
        double s = 0; for (int i = 0; i < n; ++i) s -= double(jac_[a][i]) * res_[i];
        A[a][4] = s;
    }
    for (int a = 0; a < 4; ++a) A[a][a] = A[a][a] * (1.0 + lam_) + 1e-9;
    for (int c = 0; c < 4; ++c) {
        int p = c; for (int r = c + 1; r < 4; ++r) if (std::fabs(A[r][c]) > std::fabs(A[p][c])) p = r;
        if (std::fabs(A[p][c]) < 1e-14) return false;
        if (p != c) for (int j = 0; j < 5; ++j) std::swap(A[p][j], A[c][j]);
        for (int r = 0; r < 4; ++r) if (r != c) { const double f = A[r][c] / A[c][c]; for (int j = c; j < 5; ++j) A[r][j] -= f * A[c][j]; }
    }
    for (int a = 0; a < 3; ++a) try_[a] = q_[a] * std::exp(std::min(0.7, std::max(-0.7, A[a][4] / A[a][a])));
    try_[3] = q_[3] + std::min(0.08, std::max(-0.08, A[3][4] / A[3][3]));
    try_[0] = std::min(150.0, std::max(0.5, try_[0])); try_[1] = std::min(40.0, std::max(0.4, try_[1])); try_[2] = std::min(50.0, std::max(0.2, try_[2]));
    try_[3] = std::min(0.28, std::max(-0.05, try_[3]));
    return true;
}

int FollowMeter::finish() {
    stage_ = 0;
    const int n = kM + 1;
    double z = 0; for (int ax = 0; ax < 2; ++ax) { double s = 0, ss = 0; for (int i = 0; i < n; ++i) { s += out_[ax][i]; ss += double(out_[ax][i]) * out_[ax][i]; } z += ss - s * s / n; }
    const double err = RAD * std::sqrt(base_ / n), big = RAD * std::sqrt(std::max(0.0, z) / n);
    FollowModel r; r.k = q_[0]; r.d = q_[1]; r.v = q_[2];
    if (!r.sane() || err > 1.0 || err > 0.10 * big || q_[3] > 0.25) return 0;
    const int g = regime_;
    error[g] = err; size[g] = big; late[g] = q_[3];
    const double w = found[g] == 0 ? 1.0 : 0.25;
    m[g].k += (r.k - m[g].k) * w; m[g].d += (r.d - m[g].d) * w; m[g].v += (r.v - m[g].v) * w;
    ++found[g];
    return g + 1;
}

int FollowMeter::work(double now) {
    if (stage_ == 0) {
        if (now < next_) return 0;
        next_ = now + 3.0;
        if (!prepare(now)) return 0;
        q_[0] = m[regime_].k; q_[1] = m[regime_].d; q_[2] = m[regime_].v; q_[3] = 0.05;
        lam_ = 0.02; iter_ = 0; stage_ = 1;
        return 0;
    }
    const int n = 2 * (kM + 1);
    if (stage_ == 1) { base_ = cost(q_, res_); stage_ = 2; return 0; }
    if (stage_ <= 5) {
        const int a = stage_ - 2; double q[4]; std::memcpy(q, q_, sizeof q);
        const double step = a < 3 ? 0.02 : 0.004;
        if (a < 3) q[a] *= 1.0 + step; else q[a] += step;
        cost(q, tmp_);
        for (int i = 0; i < n; ++i) jac_[a][i] = float((tmp_[i] - res_[i]) / step);
        if (++stage_ == 6 && !solve()) stage_ = 0;
        return 0;
    }
    const double c = cost(try_, tmp_);
    const bool better = c < base_;
    const double gain = better ? (base_ - c) / std::max(base_, 1e-30) : 0.0;
    if (better) { base_ = c; std::memcpy(q_, try_, sizeof q_); std::memcpy(res_, tmp_, sizeof(float) * size_t(n)); lam_ = std::max(1e-4, lam_ * 0.3); }
    else lam_ *= 6.0;
    if (++iter_ >= 14 || (better && gain < 0.002) || lam_ > 1e4) return finish();
    if (better) stage_ = 2; else if (!solve()) stage_ = 0;
    return 0;
}

} // namespace da20
