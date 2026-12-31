#include "rain.h"
#include <algorithm>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#ifdef _WIN32
#include <windows.h>
#endif

namespace da20 {
namespace {

// ---- raw DEFLATE (RFC 1951), just enough to read a mission
struct Inflate {
    const uint8_t* p; size_t n, i = 0; uint32_t bits = 0; int have = 0; bool bad = false;
    std::string out; size_t cap;
    Inflate(const uint8_t* d, size_t len, size_t c) : p(d), n(len), cap(c) {}
    uint32_t take(int k) {
        while (have < k) { if (i >= n) { bad = true; return 0; } bits |= uint32_t(p[i++]) << have; have += 8; }
        const uint32_t v = bits & ((k == 32 ? 0u : (1u << k)) - 1u);
        bits >>= k; have -= k;
        return v;
    }
    struct Code { uint16_t count[16] = {0}; std::vector<uint16_t> sym; };
    static void build(Code& c, const uint8_t* len, int m) {
        std::memset(c.count, 0, sizeof c.count); c.sym.assign(size_t(m), 0);
        for (int k = 0; k < m; ++k) ++c.count[len[k]];
        uint16_t at[16] = {0};
        for (int l = 1; l < 15; ++l) at[l + 1] = uint16_t(at[l] + c.count[l]);
        for (int k = 0; k < m; ++k) if (len[k]) c.sym[at[len[k]]++] = uint16_t(k);
        c.count[0] = 0;
    }
    int decode(const Code& c) {
        int code = 0, first = 0, index = 0;
        for (int l = 1; l <= 15; ++l) {
            code |= int(take(1));
            if (bad) return -1;
            const int cnt = c.count[l];
            if (code - cnt < first) return c.sym[size_t(index + (code - first))];
            index += cnt; first = (first + cnt) << 1; code <<= 1;
        }
        bad = true;
        return -1;
    }
    void codes(const Code& lit, const Code& dist) {
        static const uint16_t LB[29] = {3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258};
        static const uint8_t LX[29] = {0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0};
        static const uint16_t DB[30] = {1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577};
        static const uint8_t DX[30] = {0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13};
        while (!bad) {
            const int s = decode(lit);
            if (s < 0 || s == 256) return;
            if (out.size() > cap) { bad = true; return; }
            if (s < 256) { out.push_back(char(s)); continue; }
            if (s > 285) { bad = true; return; }
            size_t len = LB[s - 257] + take(LX[s - 257]);
            const int d = decode(dist);
            if (d < 0 || d > 29) { bad = true; return; }
            const size_t back = DB[d] + take(DX[d]);
            if (back > out.size()) { bad = true; return; }
            while (len--) out.push_back(out[out.size() - back]);
        }
    }
    bool run() {
        bool last = false;
        while (!last && !bad) {
            last = take(1);
            const uint32_t type = take(2);
            if (type == 0) {
                bits = 0; have = 0;
                if (i + 4 > n) return false;
                size_t len = size_t(p[i] | (p[i + 1] << 8)); i += 4;
                if (i + len > n) return false;
                out.append(reinterpret_cast<const char*>(p + i), len); i += len;
            } else if (type == 1) {
                uint8_t l[320]; int k = 0;
                for (; k < 144; ++k) l[k] = 8;
                for (; k < 256; ++k) l[k] = 9;
                for (; k < 280; ++k) l[k] = 7;
                for (; k < 288; ++k) l[k] = 8;
                Code a, b; build(a, l, 288);
                for (k = 0; k < 30; ++k) l[k] = 5;
                build(b, l, 30); codes(a, b);
            } else if (type == 2) {
                static const uint8_t ORD[19] = {16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15};
                const int nl = int(take(5)) + 257, nd = int(take(5)) + 1, nc = int(take(4)) + 4;
                if (bad || nl > 286 || nd > 30) return false;
                uint8_t l[320] = {0};
                for (int k = 0; k < nc; ++k) l[ORD[k]] = uint8_t(take(3));
                Code c; build(c, l, 19);
                std::memset(l, 0, sizeof l);
                for (int k = 0; k < nl + nd;) {
                    const int s = decode(c);
                    if (s < 0) return false;
                    if (s < 16) { l[k++] = uint8_t(s); continue; }
                    int rep; uint8_t v = 0;
                    if (s == 16) { if (k == 0) return false; v = l[k - 1]; rep = 3 + int(take(2)); }
                    else if (s == 17) rep = 3 + int(take(3));
                    else rep = 11 + int(take(7));
                    if (k + rep > nl + nd) return false;
                    while (rep--) l[k++] = v;
                }
                Code a, b; build(a, l, nl); build(b, l + nl, nd); codes(a, b);
            } else return false;
        }
        return !bad;
    }
};

uint32_t le(const std::string& z, size_t at, int k) {
    uint32_t v = 0;
    for (int q = 0; q < k; ++q) v |= uint32_t(uint8_t(z[at + size_t(q)])) << (8 * q);
    return v;
}

std::FILE* openRead(const std::string& path) {
#ifdef _WIN32
    wchar_t w[1200];
    if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path.c_str(), -1, w, 1200) <= 0 && MultiByteToWideChar(CP_ACP, 0, path.c_str(), -1, w, 1200) <= 0) return nullptr;
    return _wfopen(w, L"rb");
#else
    return std::fopen(path.c_str(), "rb");
#endif
}
std::string slurp(const std::string& path, size_t tail) {
    std::string s;
    if (std::FILE* f = openRead(path)) {
        std::fseek(f, 0, SEEK_END);
        const long n = std::ftell(f);
        const long from = n > long(tail) ? n - long(tail) : 0;
        if (n > 0 && std::fseek(f, from, SEEK_SET) == 0) { s.resize(size_t(n - from)); s.resize(std::fread(&s[0], 1, s.size(), f)); }
        std::fclose(f);
    }
    return s;
}

// the number or text after ["key"] = ... inside s; "" if it is not there
std::string field(const std::string& s, const char* key) {
    size_t i = s.find(std::string("[\"") + key + "\"]");
    if (i == std::string::npos) return "";
    i = s.find('=', i);
    if (i == std::string::npos) return "";
    ++i;
    while (i < s.size() && std::isspace(uint8_t(s[i]))) ++i;
    if (i < s.size() && s[i] == '"') { const size_t e = s.find('"', i + 1); return e == std::string::npos ? "" : s.substr(i + 1, e - i - 1); }
    size_t e = i;
    while (e < s.size() && s[e] != ',' && s[e] != '\n' && s[e] != '}') ++e;
    return s.substr(i, e - i);
}
// the table after ["key"] =
std::string table(const std::string& s, const char* key) {
    size_t i = s.find(std::string("[\"") + key + "\"]");
    if (i == std::string::npos || (i = s.find('{', i)) == std::string::npos) return "";
    int d = 0;
    for (size_t e = i; e < s.size(); ++e) { if (s[e] == '{') ++d; else if (s[e] == '}' && --d == 0) return s.substr(i, e - i + 1); }
    return "";
}

} // namespace

std::string unzipOne(const std::string& z, const std::string& name) {
    if (z.size() < 30) return "";
    auto body = [&](size_t local, uint32_t method, size_t len) -> std::string {
        if (local + 30 > z.size() || le(z, local, 4) != 0x04034b50) return "";
        const size_t at = local + 30 + le(z, local + 26, 2) + le(z, local + 28, 2);
        if (at >= z.size()) return "";
        len = std::min(len ? len : z.size() - at, z.size() - at);
        if (method == 0) return z.substr(at, len);
        if (method != 8) return "";
        Inflate f(reinterpret_cast<const uint8_t*>(z.data()) + at, len, 200u << 20);
        return f.run() ? std::move(f.out) : "";
    };
    // by the directory at the end; a recording that is still being written has none yet: then by the headers from the start
    for (size_t k = z.size() - 22, stop = z.size() > 70000 ? z.size() - 70000 : 0; z.size() >= 22; --k) {
        if (le(z, k, 4) == 0x06054b50) {
            size_t c = le(z, k + 16, 4);
            for (uint32_t q = le(z, k + 10, 2); q-- && c + 46 <= z.size() && le(z, c, 4) == 0x02014b50;) {
                const size_t nl = le(z, c + 28, 2);
                if (nl == name.size() && z.compare(c + 46, nl, name) == 0) return body(le(z, c + 42, 4), le(z, c + 10, 2), le(z, c + 20, 4));
                c += 46 + nl + le(z, c + 30, 2) + le(z, c + 32, 2);
            }
            return "";
        }
        if (k <= stop) break;
    }
    size_t a = 0;
    while ((a = z.find("PK\x03\x04", a)) != std::string::npos) {
        if (a + 30 + name.size() <= z.size() && le(z, a + 26, 2) == name.size() && z.compare(a + 30, name.size(), name) == 0)
            return body(a, le(z, a + 8, 2), (le(z, a + 6, 2) & 8) ? 0 : le(z, a + 18, 4));
        a += 4;
    }
    return "";
}

MissionRain rainFromMission(const std::string& text) {
    MissionRain r;
    const std::string clouds = table(table(text, "weather"), "clouds");
    if (clouds.empty()) return r;
    r.preset = field(clouds, "preset");
    std::string low = r.preset;
    for (char& ch : low) ch = char(std::tolower(uint8_t(ch)));
    const int kind = std::atoi(field(clouds, "iprecptns").c_str());             // 1 rain, 2 thunderstorm, 3 and 4 snow
    if (low.find("rain") != std::string::npos) r.strength = 0.85;
    else if (r.preset.empty() && kind == 1) r.strength = 0.8;
    else if (r.preset.empty() && kind == 2) r.strength = 1.0;
    const double b = std::atof(field(clouds, "base").c_str());
    if (b > 0) r.base = b;
    return r;
}

MissionRain findRain(const std::string& modPath) {
    MissionRain r;
    const std::string log = slurp(modPath + "/../../../Logs/dcs.log", 24u << 20);
    const char* mark = "loading mission from: \"";
    const size_t i = log.rfind(mark);
    if (i == std::string::npos) return r;
    const size_t a = i + std::strlen(mark), e = log.find('"', a);
    if (e == std::string::npos || e - a > 1000) return r;
    const std::string file = log.substr(a, e - a);
    r = rainFromMission(unzipOne(slurp(file, 400u << 20), "mission"));
    const size_t cut = file.find_last_of("/\\");
    r.file = cut == std::string::npos ? file : file.substr(cut + 1);
    return r;
}

double rainAt(const MissionRain& m, double alt, double T) {
    if (m.strength <= 0 || T < 273.15) return 0.0;
    const double k = std::min(1.0, std::max(0.0, (m.base + 600.0 - alt) / 400.0));      // it stops inside the cloud
    return m.strength * k;
}

} // namespace da20
