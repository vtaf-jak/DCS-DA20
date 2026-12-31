#include "taxiways.h"
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <thread>

namespace da20 {
namespace {
struct P2 { double x, z; };

double toLine(const P2& p, const P2& a, const P2& b) {
    const double dx = b.x - a.x, dz = b.z - a.z, l2 = dx * dx + dz * dz;
    double t = l2 > 0 ? ((p.x - a.x) * dx + (p.z - a.z) * dz) / l2 : 0.0;
    t = t < 0 ? 0 : (t > 1 ? 1 : t);
    return std::hypot(p.x - a.x - dx * t, p.z - a.z - dz * t);
}
// leaves out points that lie on the line between their neighbours (within 1.2 m)
void thin(const std::vector<P2>& in, size_t a, size_t b, std::vector<P2>& out) {
    double far = 0; size_t k = a;
    for (size_t i = a + 1; i < b; ++i) { const double d = toLine(in[i], in[a], in[b]); if (d > far) { far = d; k = i; } }
    if (far > 1.2) { thin(in, a, k, out); thin(in, k, b, out); } else out.push_back(in[b]);
}
template <class T> T at(const std::vector<unsigned char>& d, size_t o) { T v; std::memcpy(&v, &d[o], sizeof v); return v; }

std::string parse(const std::vector<unsigned char>& d) {
    const size_t n = d.size();
    if (n < 200 || std::memcmp(&d[36], "landscape4::lRoadNetwork", 24) != 0) return {};
    // names of the kinds of way; the runways ("vpp") are known better from DCS's runway list
    size_t o = 64;
    const uint32_t kinds = at<uint32_t>(d, o); o += 4;
    if (kinds == 0 || kinds > 64) return {};
    std::vector<bool> runway;
    for (uint32_t i = 0; i < kinds; ++i) {
        if (o + 4 > n) return {};
        const uint32_t l = at<uint32_t>(d, o); o += 4;
        if (l > 200 || o + l > n) return {};
        const std::string s(reinterpret_cast<const char*>(&d[o]), l); o += l;
        runway.push_back(s.find("vpp") != std::string::npos || s.find("runway") != std::string::npos || s.find("Runway") != std::string::npos);
    }
    // a way: 6, 0, kind (byte), from, to, 0, number of points, points (x, height, z)
    std::string out;
    double x0 = 0, z0 = 0; bool first = true;
    for (size_t p = o; p + 22 + 48 <= n;) {
        if (d[p] != 6 || at<uint32_t>(d, p) != 6 || d[p + 4] != 0 || d[p + 5] >= kinds || at<uint32_t>(d, p + 14) != 0) { ++p; continue; }
        const uint32_t a = at<uint32_t>(d, p + 6), b = at<uint32_t>(d, p + 10), k = at<uint32_t>(d, p + 18);
        if (a > 100000 || b > 100000 || k < 2 || k > 20000 || p + 22 + size_t(k) * 24 > n) { ++p; continue; }
        std::vector<P2> pts; pts.reserve(k);
        bool ok = true;
        for (uint32_t i = 0; i < k && ok; ++i) {
            const size_t q = p + 22 + size_t(i) * 24;
            const double x = at<double>(d, q), y = at<double>(d, q + 8), z = at<double>(d, q + 16);
            ok = std::isfinite(x) && std::isfinite(y) && std::isfinite(z) && std::fabs(x) < 3e6 && std::fabs(z) < 3e6 && std::fabs(y) < 9000 && (std::fabs(x) > 1 || std::fabs(z) > 1);
            if (ok && !pts.empty()) ok = std::hypot(x - pts.back().x, z - pts.back().z) < 8000;
            if (ok) pts.push_back({x, z});
        }
        if (!ok) { ++p; continue; }
        const unsigned kind = d[p + 5];
        p += 22 + size_t(k) * 24;
        if (runway[kind]) continue;
        if (first) { first = false; x0 = std::floor(pts[0].x); z0 = std::floor(pts[0].z); char t[64]; std::snprintf(t, sizeof t, "%.0f,%.0f|", x0, z0); out = t; }
        std::vector<P2> q{pts[0]};
        thin(pts, 0, pts.size() - 1, q);
        out += "20:";
        for (size_t i = 0; i < q.size(); ++i) { char t[48]; std::snprintf(t, sizeof t, "%s%.0f,%.0f", i ? "," : "", q[i].x - x0, q[i].z - z0); out += t; }
        out += ';';
        if (out.size() > 63000) break;
    }
    return out;
}
}

std::string readTaxiways(const std::vector<std::string>& candidates) {
    for (const std::string& name : candidates) {
        FILE* f = name.empty() ? nullptr : std::fopen(name.c_str(), "rb");
        if (!f) continue;
        std::vector<unsigned char> d;
        std::fseek(f, 0, SEEK_END);
        const long size = std::ftell(f);
        std::fseek(f, 0, SEEK_SET);
        if (size > 0 && size < 40000000) { d.resize(size_t(size)); if (std::fread(d.data(), 1, d.size(), f) != d.size()) d.clear(); }
        std::fclose(f);
        std::string s = parse(d);
        if (!s.empty()) return s;
    }
    return {};
}

struct TaxiReader::Job { std::thread t; std::atomic<bool> ready{false}; std::string text; };
void TaxiReader::request(const std::vector<std::string>& candidates) {
    if (job_) return;
    Job* j = job_ = new Job;
    j->t = std::thread([j, candidates] { try { j->text = readTaxiways(candidates); } catch (...) { j->text.clear(); } j->ready = true; });
}
bool TaxiReader::busy() const { return job_ != nullptr; }
bool TaxiReader::done(std::string& text) {
    if (!job_ || !job_->ready) return false;
    job_->t.join();
    text.swap(job_->text);
    delete job_; job_ = nullptr;
    return true;
}
TaxiReader::~TaxiReader() { if (job_) { job_->t.join(); delete job_; } }
}
