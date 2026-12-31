#include "crew_link.h"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
#include <iphlpapi.h>
#include <windows.h>
#ifndef DA20_NO_UPNP
#define MINIUPNP_STATICLIB
#include "../third_party/miniupnpc/include/miniupnpc.h"
#include "../third_party/miniupnpc/include/upnpcommands.h"
#include "../third_party/miniupnpc/include/upnperrors.h"
#endif
typedef int socklen_type;
#else
#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>
typedef socklen_t socklen_type;
#endif

namespace da20 {
namespace {
constexpr uint32_t kMagic = 0x30324144;     // "DA20"
constexpr uint8_t kVersion = 7;
enum : uint8_t { T_HELLO = 1, T_DATA = 2, T_BYE = 3 };
constexpr size_t kMaxPacket = 1200;         // below any usual MTU: no fragments
constexpr double kSlot = 1.0 / 30.0;        // state and changes 30 times a second
constexpr double kStick = 0.008;            // a stick that works through the link: with every picture, at most every 8 ms
constexpr double kResend = 0.30;            // not confirmed after this long: send again
constexpr double kTimeout = 5.0;            // silence: link lost
constexpr double kRate = 70000.0;           // bytes a second at most
// through DCS: fewer and smaller, and never more on the way than the server passes on without delay
constexpr double kNetSlot = 1.0 / 20.0, kNetStick = 1.0 / 30.0, kNetRate = 16000.0, kNetResend = 3.0, kNetTimeout = 12.0;

struct Writer {
    uint8_t b[kMaxPacket]; size_t n = 0;
    template <class T> void put(T v) { if (n + sizeof v <= sizeof b) { std::memcpy(b + n, &v, sizeof v); n += sizeof v; } }
    void bytes(const void* p, size_t k) { if (n + k <= sizeof b) { std::memcpy(b + n, p, k); n += k; } }
    size_t room() const { return sizeof b - n; }
};
struct Reader {
    const uint8_t* p; size_t left; bool bad = false;
    template <class T> T get() { T v{}; if (left < sizeof v) { bad = true; left = 0; return v; } std::memcpy(&v, p, sizeof v); p += sizeof v; left -= sizeof v; return v; }
    const uint8_t* bytes(size_t k) { if (left < k) { bad = true; left = 0; return nullptr; } const uint8_t* q = p; p += k; left -= k; return q; }
};

// text on the wire: u16 length; bit 15: runs of (character, count), which shrinks the rows of the terrain map a lot
size_t packText(const std::string& s, std::string& out) {
    out.clear();
    std::string r;
    for (size_t i = 0; i < s.size();) {
        size_t j = i; while (j < s.size() && s[j] == s[i] && j - i < 255) ++j;
        r += s[i]; r += char(uint8_t(j - i)); i = j;
        if (r.size() >= s.size()) break;
    }
    const bool runs = r.size() < s.size();
    const std::string& body = runs ? r : s;
    const uint16_t len = uint16_t(body.size() | (runs ? 0x8000u : 0u));
    out.append(reinterpret_cast<const char*>(&len), 2); out += body;
    return out.size();
}
constexpr size_t kTextMax = 600;
bool readText(Reader& r, std::string& out) {
    const uint16_t h = r.get<uint16_t>();
    const size_t len = h & 0x7fffu;
    if (r.bad || len > kTextMax) { r.bad = true; return false; }
    const uint8_t* q = r.bytes(len);
    if (r.bad) return false;
    out.clear();
    if (h & 0x8000u) {
        if (len & 1u) { r.bad = true; return false; }
        for (size_t i = 0; i + 1 < len; i += 2) { if (out.size() + q[i + 1] > kTextMax) { r.bad = true; return false; } out.append(q[i + 1], char(q[i])); }
    } else out.assign(reinterpret_cast<const char*>(q), len);
    return true;
}
// DCS must never see a text parameter that is empty or reads as a number (its displays crash the game on those)
std::string safeText(const std::string& s) {
    std::string t;
    for (char c : s) if (c != '\0') t += c;
    if (t.empty()) return " ";
    char* end = nullptr;
    std::strtod(t.c_str(), &end);
    if (end && end != t.c_str()) {
        while (*end && std::strchr(" \t\r\n\v\f", *end)) ++end;
        if (*end == '\0') t += '`';
    }
    return t;
}
uint32_t fnv(uint32_t h, const std::string& s) { for (unsigned char c : s) { h ^= c; h *= 16777619u; } return h; }
std::string trim(const std::string& s) {
    const size_t a = s.find_first_not_of(" \t\r\n"), b = s.find_last_not_of(" \t\r\n");
    return a == std::string::npos ? std::string() : s.substr(a, b - a + 1);
}
std::string masked(uint32_t ip) {           // never a whole address in the log
    char t[32]; std::snprintf(t, sizeof t, "%u.%u.x.x", ip >> 24, (ip >> 16) & 255u); return t;
}
} // namespace

// ------------------------------------------------------------------------------------------
// Router (UPnP) and name lookup: slow network calls, on a thread of their own
// ------------------------------------------------------------------------------------------
#ifdef _WIN32
namespace {
struct Router {
    CRITICAL_SECTION cs; bool init = false, running = false, want = false; uint16_t port = 0;
    std::string lookup; uint32_t lookupIp = 0; bool lookupDone = false;
    char note[160] = ""; bool noteNew = false;
};
Router g_router;
void routerNote(const char* fmt, ...) {
    char t[160]; va_list ap; va_start(ap, fmt); std::vsnprintf(t, sizeof t, fmt, ap); va_end(ap);
    EnterCriticalSection(&g_router.cs); std::strcpy(g_router.note, t); g_router.noteNew = true; LeaveCriticalSection(&g_router.cs);
}
#ifndef DA20_NO_UPNP
// opens (on) or closes the UDP port on the router; returns true if done
bool mapPort(uint16_t port, bool on) {
    int err = 0;
    UPNPDev* devs = upnpDiscover(2000, nullptr, nullptr, 0, 0, 2, &err);
    if (!devs) { if (on) routerNote("router: no UPnP answer (port not opened)"); return false; }
    UPNPUrls urls; IGDdatas data; char lan[64] = "", wan[64] = "";
    std::memset(&urls, 0, sizeof urls); std::memset(&data, 0, sizeof data);
    const int igd = UPNP_GetValidIGD(devs, &urls, &data, lan, sizeof lan, wan, sizeof wan);
    bool ok = false;
    if (igd > 0) {
        char p[8]; std::snprintf(p, sizeof p, "%u", port);
        if (on) {
            int r = UPNP_AddPortMapping(urls.controlURL, data.first.servicetype, p, p, lan, "DA20 shared cockpit", "UDP", nullptr, "3600");
            if (r == 725) r = UPNP_AddPortMapping(urls.controlURL, data.first.servicetype, p, p, lan, "DA20 shared cockpit", "UDP", nullptr, "0");
            ok = r == UPNPCOMMAND_SUCCESS;
            if (ok) routerNote("router: UDP port %u opened with UPnP%s", port, igd == 1 ? "" : " (but the router has no public address of its own)");
            else routerNote("router: UPnP refused to open UDP port %u (%d)", port, r);
        } else ok = UPNP_DeletePortMapping(urls.controlURL, data.first.servicetype, p, "UDP", nullptr) == UPNPCOMMAND_SUCCESS;
        FreeUPNPUrls(&urls);
    } else if (on) routerNote("router: no internet gateway found by UPnP");
    freeUPNPDevlist(devs);
    return ok;
}
#endif
DWORD WINAPI routerThread(LPVOID) {
    WSADATA w; WSAStartup(MAKEWORD(2, 2), &w);
    uint16_t open = 0; ULONGLONG renew = 0;
    for (;;) {
        EnterCriticalSection(&g_router.cs);
        const bool want = g_router.want; const uint16_t port = g_router.port; const std::string name = g_router.lookup;
        const bool look = !name.empty() && !g_router.lookupDone;
        if (!want && !open && !look) { g_router.running = false; LeaveCriticalSection(&g_router.cs); break; }
        LeaveCriticalSection(&g_router.cs);
        if (look) {
            addrinfo hint{}, *res = nullptr; hint.ai_family = AF_INET;
            uint32_t ip = 0;
            if (getaddrinfo(name.c_str(), nullptr, &hint, &res) == 0 && res) { ip = ntohl(reinterpret_cast<sockaddr_in*>(res->ai_addr)->sin_addr.s_addr); freeaddrinfo(res); }
            EnterCriticalSection(&g_router.cs); g_router.lookupIp = ip; g_router.lookupDone = true; LeaveCriticalSection(&g_router.cs);
        }
#ifndef DA20_NO_UPNP
        if (open && (!want || port != open)) { mapPort(open, false); open = 0; }
        if (want && port && GetTickCount64() >= renew) {
            if (mapPort(port, true)) { open = port; renew = GetTickCount64() + 40ull * 60000ull; }
            else renew = GetTickCount64() + 5ull * 60000ull;
        }
#endif
        Sleep(500);
    }
    WSACleanup();
    return 0;
}
void routerInit() { if (!g_router.init) { InitializeCriticalSection(&g_router.cs); g_router.init = true; } }
void routerWant(bool want, uint16_t port, const std::string* lookup) {
    routerInit();
    EnterCriticalSection(&g_router.cs);
    g_router.want = want; g_router.port = port;
    if (lookup) { g_router.lookup = *lookup; g_router.lookupDone = false; }
    const bool need = (want || !g_router.lookup.empty()) && !g_router.running;
    if (need) g_router.running = true;
    LeaveCriticalSection(&g_router.cs);
    if (need) {
        HMODULE self = nullptr;                 // the thread may outlive the aircraft by a few seconds: keep the DLL loaded
        GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_PIN, reinterpret_cast<LPCSTR>(&routerThread), &self);
        HANDLE t = CreateThread(nullptr, 0, routerThread, nullptr, 0, nullptr);
        if (t) CloseHandle(t);
        else { EnterCriticalSection(&g_router.cs); g_router.running = false; LeaveCriticalSection(&g_router.cs); }
    }
}
// this game's own TCP connections: the multiplayer host when we joined somebody, the players who joined us when we host. Both sides
// send first from the same port they listen on, so most home routers let the answers in without any setting
bool ownConnections(std::vector<uint32_t>& hosts) {
    DWORD size = 0;
    GetExtendedTcpTable(nullptr, &size, FALSE, AF_INET, TCP_TABLE_OWNER_PID_ALL, 0);
    if (!size) return false;
    std::vector<uint8_t> buf(size + 4096); size = DWORD(buf.size());
    if (GetExtendedTcpTable(buf.data(), &size, FALSE, AF_INET, TCP_TABLE_OWNER_PID_ALL, 0) != NO_ERROR) return false;
    const auto* t = reinterpret_cast<const MIB_TCPTABLE_OWNER_PID*>(buf.data());
    const DWORD me = GetCurrentProcessId();
    bool mp = false;
    for (DWORD i = 0; i < t->dwNumEntries; ++i) {
        const auto& r = t->table[i];
        if (r.dwOwningPid != me) continue;
        const unsigned lp = ntohs(uint16_t(r.dwLocalPort)), rp = ntohs(uint16_t(r.dwRemotePort));
        if (r.dwState == MIB_TCP_STATE_LISTEN) { if (lp >= 10300 && lp <= 10399) mp = true; continue; }
        if (r.dwState != MIB_TCP_STATE_ESTAB) continue;
        if (rp >= 10300 && rp <= 10399) { mp = true; hosts.push_back(ntohl(r.dwRemoteAddr)); }     // we joined this host
        else if (lp >= 10300 && lp <= 10399) { mp = true; if (hosts.size() < 16) hosts.push_back(ntohl(r.dwRemoteAddr)); }   // somebody joined us
    }
    if (!mp) {
        size = 0;
        GetExtendedUdpTable(nullptr, &size, FALSE, AF_INET, UDP_TABLE_OWNER_PID, 0);
        buf.assign(size + 4096, 0); size = DWORD(buf.size());
        if (GetExtendedUdpTable(buf.data(), &size, FALSE, AF_INET, UDP_TABLE_OWNER_PID, 0) == NO_ERROR) {
            const auto* u = reinterpret_cast<const MIB_UDPTABLE_OWNER_PID*>(buf.data());
            for (DWORD i = 0; i < u->dwNumEntries; ++i) {
                const unsigned lp = ntohs(uint16_t(u->table[i].dwLocalPort));
                if (u->table[i].dwOwningPid == me && lp >= 10300 && lp <= 10308) mp = true;
            }
        }
    }
    return mp;
}
void broadcastAddresses(std::vector<uint32_t>& out) {
    ULONG size = 32768; std::vector<uint8_t> buf(size);
    auto* a = reinterpret_cast<IP_ADAPTER_ADDRESSES*>(buf.data());
    if (GetAdaptersAddresses(AF_INET, GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER, nullptr, a, &size) != NO_ERROR) return;
    for (; a; a = a->Next) {
        if (a->OperStatus != IfOperStatusUp || a->IfType == IF_TYPE_SOFTWARE_LOOPBACK) continue;
        for (auto* u = a->FirstUnicastAddress; u; u = u->Next) {
            const uint32_t ip = ntohl(reinterpret_cast<sockaddr_in*>(u->Address.lpSockaddr)->sin_addr.s_addr);
            const unsigned len = u->OnLinkPrefixLength;
            if (len == 0 || len > 30) continue;
            out.push_back(ip | (0xffffffffu >> len));
        }
    }
}
} // namespace
#endif

// ------------------------------------------------------------------------------------------
void CrewLink::log(const char* fmt, ...) {
    if (logPath_.empty() || logLines_ > 600) return;
    FILE* f = std::fopen(logPath_.c_str(), logLines_ == 0 ? "w" : "a");
    if (!f) return;
    if (logLines_++ == 0) std::fprintf(f, "DA20 shared cockpit, protocol %d\n", kVersion);
    std::fprintf(f, "t %7.1f  ", lastTick_ < 0 ? 0.0 : lastTick_);
    va_list ap; va_start(ap, fmt); std::vfprintf(f, fmt, ap); va_end(ap);
    std::fputc('\n', f);
    std::fclose(f);
}

bool CrewLink::loadList(const std::string& path) {
    FILE* f = std::fopen(path.c_str(), "r");
    if (!f) return false;
    items_.clear(); listHash_ = 2166136261u;
    char line[256];
    while (std::fgets(line, sizeof line, f)) {
        const std::string s = trim(line);
        if (s.size() < 4 || (s[0] != '>' && s[0] != '<') || !std::strchr("nst", s[1]) || s[2] != ' ') continue;
        Item it; it.up = s[0] == '<'; it.type = s[1]; it.name = trim(s.substr(3));
        listHash_ = fnv(listHash_, s);
        items_.push_back(it);
        if (items_.size() > 20000) break;
    }
    std::fclose(f);
    fast_.clear(); text_.clear(); slow_.clear(); ups_.clear();
    for (size_t i = 0; i < items_.size(); ++i) {
        const uint16_t k = uint16_t(i);
        if (items_[i].up) ups_.push_back(k);
        else if (items_[i].type == 'n') fast_.push_back(k);
        else if (items_[i].type == 's') text_.push_back(k);
        else slow_.push_back(k);
    }
    return !items_.empty();
}

void CrewLink::loadConfig(const std::string& path) {
    configFriend_.clear(); wantPort_ = kPort; enabled_ = true; direct_ = true; upnp_ = false; always_ = false; lagHelp_ = true;
    FILE* f = std::fopen(path.c_str(), "r");
    if (!f) return;
    char line[256];
    while (std::fgets(line, sizeof line, f)) {
        std::string s = line;
        const size_t c = s.find('#'); if (c != std::string::npos) s.resize(c);
        const size_t e = s.find('='); if (e == std::string::npos) continue;
        const std::string k = trim(s.substr(0, e)), v = trim(s.substr(e + 1));
        const bool yes = v == "yes" || v == "on" || v == "1" || v == "true";
        if (v.empty()) continue;
        if (k == "friend") configFriend_ = v;
        else if (k == "port") { const int p = std::atoi(v.c_str()); if (p > 1023 && p < 65536) wantPort_ = uint16_t(p); }
        else if (k == "router") upnp_ = yes;
        else if (k == "shared_cockpit") enabled_ = yes;
        else if (k == "direct") direct_ = yes;
        else if (k == "always") always_ = yes;
        else if (k == "lag_help") lagHelp_ = yes;
    }
    std::fclose(f);
}

bool CrewLink::start(const std::string& modPath, const ParamApi& api) {
    stop();
    dir_ = modPath; logPath_ = modPath.empty() ? std::string() : modPath + "/DA20_link.log"; logLines_ = 0;
    api_ = api; problem_ = "";
    const auto t = std::chrono::high_resolution_clock::now().time_since_epoch().count();
    rng_ = unsigned(t ^ (t >> 32) ^ (long long)(uintptr_t)this) | 1u;
#ifdef _WIN32
    rng_ ^= GetCurrentProcessId() * 2654435761u; rng_ |= 1u;
#else
    rng_ ^= unsigned(getpid()) * 2654435761u; rng_ |= 1u;
#endif
    auto rnd = [&]() { rng_ ^= rng_ << 13; rng_ ^= rng_ >> 17; rng_ ^= rng_ << 5; return rng_; };
    for (int i = 0; i < 8; ++i) rnd();
    token_ = rnd() | 1u;
    loadConfig(modPath + "/crew_link.txt");
    if (!enabled_) { log("switched off in crew_link.txt"); return false; }
    if (!api_.ok()) { log("CockpitBase.dll functions missing: no shared cockpit"); return false; }
    if (!loadList(modPath + "/Cockpit/Scripts/Systems/da20_link_params.txt")) { log("da20_link_params.txt missing: no shared cockpit"); return false; }
    connected_ = ever_ = false; peerToken_ = 0; netSeen_ = false; nextSock_ = 0; lastSend_ = -1e9; peer_ = udp_ = Addr{}; udpRx_ = udpBoth_ = udpLost_ = udpTook_ = -1e9; udpPause_ = 20.0; peerDirect_ = false; window_ = 4000; candidates_.clear(); if (!upnp_) log("router: left alone (router = no in crew_link.txt)");
    nextHello_ = nextFind_ = nextSend_ = nextLog_ = 0; lastTick_ = -1; seq_ = 0; thrSeq_ = 0; thrAny_ = thrNew_ = false; mp_ = always_;
    resetSync();
    started_ = true;
    log("ready: %d parameters, list %08x%s", int(items_.size()), listHash_, configFriend_.empty() ? "" : ", friend's address given in crew_link.txt");
    if (chan_) log("crew connection through DCS: %s", chan_->state());
    return true;
}

void CrewLink::resetSync() {
    for (Item& it : items_) { it.have = false; it.ver = it.acked = it.sentVer = 0; it.sentAt = -1; it.rxAny = false; }
    for (Sent& s : ring_) { s.acked = true; s.items.clear(); }
    pCtlSeat_ = 0; pCtlVer_ = 0; inNew_ = false; moIn_ = moOut_ = 0;
    rxAny_ = false; rxBits_ = 0; fmN_ = 0; fmNew_ = fmAny_ = false; thrAny_ = thrNew_ = false; budget_ = 0; peerFlying_ = peerSure_ = false;
}

bool CrewLink::openSocket() {
    if (sock_ != -1) return true;
#ifdef _WIN32
    static bool wsa = false;
    if (!wsa) { WSADATA w; if (WSAStartup(MAKEWORD(2, 2), &w) != 0) return false; wsa = true; }
    SOCKET s = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (s == INVALID_SOCKET) return false;
#else
    int s = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (s < 0) return false;
#endif
    bool ok = false;
    for (int k = 0; k < 8 && !ok; ++k) {
        sockaddr_in a{}; a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_ANY); a.sin_port = htons(uint16_t(wantPort_ + k));
        if (bind(s, reinterpret_cast<sockaddr*>(&a), sizeof a) == 0) { ok = true; port_ = uint16_t(wantPort_ + k); }
    }
    const int yes = 1;
    setsockopt(s, SOL_SOCKET, SO_BROADCAST, reinterpret_cast<const char*>(&yes), sizeof yes);
    int big = 262144;
    setsockopt(s, SOL_SOCKET, SO_RCVBUF, reinterpret_cast<const char*>(&big), sizeof big);
#ifdef _WIN32
    u_long nb = 1; ioctlsocket(s, FIONBIO, &nb);
    BOOL off = FALSE; DWORD got = 0;            // a "port unreachable" answer must not make the next receive fail
    WSAIoctl(s, _WSAIOW(IOC_VENDOR, 12), &off, sizeof off, nullptr, 0, &got, nullptr, nullptr);
    if (!ok) { closesocket(s); return false; }
#else
    fcntl(s, F_SETFL, fcntl(s, F_GETFL, 0) | O_NONBLOCK);
    if (!ok) { ::close(s); return false; }
#endif
    sock_ = intptr_t(s);
    log("listening on UDP port %u", port_);
    return true;
}

void CrewLink::closeSocket() {
    if (sock_ == -1) return;
#ifdef _WIN32
    closesocket(SOCKET(sock_));
#else
    ::close(int(sock_));
#endif
    sock_ = -1;
}

void CrewLink::stop() {
    if (!started_) return;
    if (connected_) {
        Writer w; w.put(kMagic); w.put(kVersion); w.put(uint8_t(T_BYE)); w.put(peerToken_);
        for (int i = 0; i < (viaNet() ? 1 : 3); ++i) sendTo(peer_, w.b, w.n);
    }
    log("closed");
#ifdef _WIN32
    if (sock_ != -1) { const std::string none; routerWant(false, 0, &none); }
#endif
    closeSocket();
    started_ = connected_ = ever_ = false;
}

void CrewLink::testPeer(uint32_t ip, uint16_t port) { candidates_.push_back({ip, port}); mp_ = always_ = true; }

void CrewLink::sendTo(const Addr& a, const uint8_t* p, size_t n) {
    if (a.ip == kNetIp) { if (netReady() && chan_->send(p, n)) { ++stats.tx; stats.txBytes += unsigned(n); } return; }
    if (sock_ == -1 || !a.ip || testDeaf) return;
    if (testLoss > 0) { rng_ ^= rng_ << 13; rng_ ^= rng_ >> 17; rng_ ^= rng_ << 5; if ((rng_ % 10000) < testLoss * 10000) return; }
    sockaddr_in s{}; s.sin_family = AF_INET; s.sin_addr.s_addr = htonl(a.ip); s.sin_port = htons(a.port);
    sendto(
#ifdef _WIN32
        SOCKET(sock_),
#else
        int(sock_),
#endif
        reinterpret_cast<const char*>(p), int(n), 0, reinterpret_cast<sockaddr*>(&s), sizeof s);
    ++stats.tx; stats.txBytes += unsigned(n);
}

// who could be the other player: called every 5 s while not connected
void CrewLink::findPeers(double now) {
    (void)now;
#ifdef _WIN32
    std::vector<uint32_t> hosts;
    if (ownConnections(hosts)) mp_ = true;
    if (!mp_) return;
    std::vector<Addr> c;
    auto add = [&](uint32_t ip, uint16_t p) { const Addr a{ip, p}; if (ip && std::find(c.begin(), c.end(), a) == c.end()) c.push_back(a); };
    if (udp_.ip) add(udp_.ip, udp_.port);
    if (!configFriend_.empty()) {
        static std::string asked;
        const size_t k = configFriend_.rfind(':');
        const std::string name = k == std::string::npos ? configFriend_ : configFriend_.substr(0, k);
        const uint16_t p = k == std::string::npos ? kPort : uint16_t(std::atoi(configFriend_.c_str() + k + 1));
        if (asked != name) { asked = name; routerWant(upnp_ && port_, port_, &name); }
        routerInit();
        EnterCriticalSection(&g_router.cs);
        const uint32_t ip = g_router.lookupDone ? g_router.lookupIp : 0;
        LeaveCriticalSection(&g_router.cs);
        add(ip, p);
    }
    for (uint32_t h : hosts) add(h, wantPort_);
    std::vector<uint32_t> bc; broadcastAddresses(bc);
    for (uint32_t b : bc) add(b, wantPort_);
    if (candidates_.empty()) log("looking for the other seat: %d address(es) from the game, %d local network(s)", int(hosts.size()), int(bc.size()));
    candidates_ = c;
#else
    if (always_) mp_ = true;
#endif
}

void CrewLink::hello(double now, const LinkSelf& self, const Addr& a) {
    Writer w;
    w.put(kMagic); w.put(kVersion); w.put(uint8_t(T_HELLO));
    w.put(listHash_); w.put(token_); w.put(peerToken_); w.put(uint8_t(self.seat));
    w.put(self.x); w.put(self.y); w.put(self.z); w.put(float(self.speed));
    w.put(uint8_t((a.ip == kNetIp ? netHeard_ : now - udpRx_ < 4.0) ? 1 : 0));   // "your packets reach me on this way"
    sendTo(a, w.b, w.n);
}

void CrewLink::onHello(double now, const LinkSelf& self, const Addr& from, const uint8_t* p, size_t n) {
    Reader r{p, n};
    const uint32_t hash = r.get<uint32_t>(), theirs = r.get<uint32_t>(), mine = r.get<uint32_t>();
    const int seat = r.get<uint8_t>();
    const double x = r.get<double>(), y = r.get<double>(), z = r.get<double>();
    const float speed = r.get<float>();
    const bool direct = !r.bad && r.left >= 1 && r.get<uint8_t>() == 1, net = from.ip == kNetIp;
    if (r.bad || theirs == token_ || theirs == 0) return;                      // (our own broadcast)
    if (!std::isfinite(x + y + z + speed)) return;
    if (self.seat < 0 || seat == self.seat || seat > 1) return;
    const double d = std::sqrt((x - self.x) * (x - self.x) + (y - self.y) * (y - self.y) + (z - self.z) * (z - self.z));
    if (!net && d > 5.0 + 0.6 * std::max(std::fabs(double(speed)), std::fabs(self.speed))) return;    // another aircraft
    if (hash != listHash_) {
        if (!*problem_) log("the other seat has a different version of the mod: both need the same files");
        problem_ = "different mod version";
        return;
    }
    problem_ = "";
    if (connected_ && theirs == peerToken_) {
        if (net) netHeard_ = true; else { udp_ = from; udpRx_ = now; if (direct) udpBoth_ = now; }
        // our confirmation got lost, or he does not know yet that this way works (older versions answer everything: not too often)
        if ((mine != token_ || !direct) && now - replied_[net] > 0.4) { replied_[net] = now; hello(now, self, from); }
        return;
    }
    if (connected_ && now - lastRx_ < 2.0 && !(from.ip == peer_.ip)) return;        // the seat is taken by a working link
    if (!net) { udp_ = from; udpRx_ = now; }
    if (theirs != peerToken_) {
        if (connected_) setConnected(now, false, "the other player started again");
        peerToken_ = theirs; peer_ = from; resetSync();
    }
    if (net) netHeard_ = true;
    peer_ = from;
    if (mine == token_) { setConnected(now, true, "found"); hello(now, self, from); }
    else hello(now, self, from);
}

void CrewLink::setConnected(double now, bool on, const char* why) {
    if (on == connected_) return;
    connected_ = on;
    if (on) {
        ever_ = true; lastRx_ = now; nextSend_ = now; connectedAt_ = now; stats.rtt = 0.1; window_ = 4000;
        resetSync();
        if (viaNet()) log("connected to the other seat through DCS"); else log("connected to the other seat at %s port %u", masked(peer_.ip).c_str(), peer_.port);
    } else {
        log("link ended: %s", why);
        peerFlying_ = peerSure_ = false; nextHello_ = now; nextFind_ = now;
        peerToken_ = 0; udpRx_ = udpBoth_ = -1e9; netHeard_ = false;
    }
}

// received packets --------------------------------------------------------------------------
void CrewLink::receive(double now, const LinkSelf& self) {
    uint8_t buf[2048];
    if (chan_) for (int k = 0; k < 200; ++k) {
        const size_t n = chan_->receive(buf, sizeof buf);
        if (!n) break;
        ++stats.rx;
        onPacket(now, self, Addr{kNetIp, 1}, buf, n);
    }
    if (sock_ == -1) return;
    for (int k = 0; k < 200; ++k) {
        sockaddr_in s{}; socklen_type sl = sizeof s;
        const int n = int(recvfrom(
#ifdef _WIN32
            SOCKET(sock_),
#else
            int(sock_),
#endif
            reinterpret_cast<char*>(buf), sizeof buf, 0, reinterpret_cast<sockaddr*>(&s), &sl));
        if (n <= 0) break;
        ++stats.rx;
        onPacket(now, self, Addr{ntohl(s.sin_addr.s_addr), ntohs(s.sin_port)}, buf, size_t(n));
    }
}

void CrewLink::onPacket(double now, const LinkSelf& self, const Addr& from, const uint8_t* p, size_t n) {
    Reader r{p, n};
    if (r.get<uint32_t>() != kMagic || r.bad) return;
    const uint8_t ver = r.get<uint8_t>(), type = r.get<uint8_t>();
    if (r.bad) return;
    if (ver != kVersion) { problem_ = "different mod version"; return; }
    if (type == T_HELLO) { onHello(now, self, from, r.p, r.left); return; }
    if (r.get<uint32_t>() != token_ || r.bad) return;                          // not meant for this session
    if (!connected_) {
        if (type == T_DATA && peerToken_ && from == peer_) setConnected(now, true, "found");       // (their half of the handshake arrived first)
        else return;
    }
    if (type == T_BYE) { setConnected(now, false, "the other player left"); return; }
    if (type != T_DATA) return;
    if (from.ip == kNetIp) netHeard_ = true;
    else {
        udp_ = from; udpRx_ = now;
        if (!viaNet()) peer_ = from;                                           // (a router may change the port)
    }
    onData(now, self, r.p, r.left);
}

// the direct way as soon as it is proven in both directions, DCS's own when it falls silent
void CrewLink::choosePath(double now) {
    if (viaNet()) {
        // both have to use the same way: if the other one has changed to it and his packets come in, no waiting
        const bool proven = udp_.ip && now - udpBoth_ < 1.2 && now - udpRx_ < 1.2;
        if (proven && (now - udpLost_ > udpPause_ || (peerDirect_ && now - udpRx_ < 0.5))) {
            peer_ = udp_; udpTook_ = now;
            log("the direct way works too (%s port %u): taking it", masked(peer_.ip).c_str(), peer_.port);
        }
    } else if (netReady() && netHeard_ && (now - udpRx_ > 1.5 || now - udpBoth_ > 3.5)) {
        udpPause_ = now - udpTook_ < 30.0 ? std::min(160.0, 2.0 * udpPause_) : 20.0;             // (it did not last: try less often)
        peer_ = Addr{kNetIp, 1}; udpLost_ = now; window_ = 4000; peerDirect_ = false;
        // what was sent directly and never confirmed is lost: it goes again at once and does not count as being on its way
        for (Sent& s : ring_) if (!s.acked) s.bytes = 0;
        for (Item& it : items_) if (it.acked != it.ver) it.sentAt = -1e9;
        log("nothing arrives directly any more: going on through DCS");
    }
}
unsigned CrewLink::inFlight() const {
    unsigned n = 0;
    for (const Sent& s : ring_) if (!s.acked && lastTick_ - s.at < 6.0) n += s.bytes;
    return n;
}

void CrewLink::onData(double now, const LinkSelf& self, const uint8_t* p, size_t n) {
    Reader r{p, n};
    const uint32_t seq = r.get<uint32_t>(), ack = r.get<uint32_t>(); const uint64_t bits = r.get<uint64_t>();
    const uint8_t flags = r.get<uint8_t>(), thrSeq = r.get<uint8_t>(); const float thrVal = r.get<float>();
    const uint8_t ctlSeat = r.get<uint8_t>(); const uint16_t ctlVer = r.get<uint16_t>();
    if (r.bad || ctlSeat > 1) return;
    lastRx_ = now;
    if (flags & 4) udpBoth_ = now;
    // what they have seen of ours
    if (flags & 2) for (int k = 0; k <= 64; ++k) {
        if (k > 0 && !((bits >> (k - 1)) & 1u)) continue;
        const uint32_t q = ack - uint32_t(k);
        Sent& s = ring_[q & 255u];
        if (s.acked || s.seq != q) continue;
        s.acked = true;
        if (k == 0 && now - s.at < (viaNet() ? 6.0 : 1.5)) {
            const double t = now - s.at;
            stats.rtt += 0.1 * (t - stats.rtt);
            if (viaNet()) window_ = std::min(12000.0, std::max(900.0, t > 0.7 ? window_ * 0.93 : t < 0.4 ? window_ + 60.0 : window_));   // (longer on the way than the way itself takes: too much at once)
        }
        for (auto& e : s.items) if (e.first < items_.size()) { Item& it = items_[e.first]; if (int32_t(e.second - it.acked) > 0) it.acked = e.second; }
        s.items.clear();
    }
    // is it new?
    const int32_t d = rxAny_ ? int32_t(seq - rxTop_) : 1;
    if (d == 0 || (rxAny_ && d < -64)) return;
    if (d < 0) { if ((rxBits_ >> (-d - 1)) & 1u) return; }
    std::vector<std::pair<uint16_t, std::string>> texts;
    std::vector<std::pair<uint16_t, float>> nums;
    const float* fm = nullptr; int nFm = 0; float fmBuf[kFmMax];
    float inp[9]; bool haveIn = false;
    Motion mo{0, 0, 0}; bool haveMo = false;
    while (r.left > 0) {
        const uint8_t sec = r.get<uint8_t>();
        if (sec == 1) {
            nFm = r.get<uint8_t>();
            if (nFm > kFmMax) return;
            const uint8_t* q = r.bytes(size_t(nFm) * 4);
            if (r.bad) return;
            std::memcpy(fmBuf, q, size_t(nFm) * 4);
            for (int i = 0; i < nFm; ++i) if (!std::isfinite(fmBuf[i])) return;
            fm = fmBuf;
        } else if (sec == 2) {
            const uint16_t c = r.get<uint16_t>();
            for (int i = 0; i < c; ++i) {
                const uint16_t id = r.get<uint16_t>();
                if (r.bad || id >= items_.size()) return;
                const Item& it = items_[id];
                if (it.up != (self.seat == 0)) return;                         // wrong direction
                if (it.type == 'n') { const float v = r.get<float>(); if (r.bad || !std::isfinite(v)) return; nums.push_back({id, v}); }
                else { std::string t; if (!readText(r, t)) return; texts.push_back({id, t}); }
            }
        } else if (sec == 3) {
            const uint8_t* q = r.bytes(sizeof inp);
            if (r.bad) return;
            std::memcpy(inp, q, sizeof inp);
            for (float v : inp) if (!std::isfinite(v)) return;
            haveIn = true;
        } else if (sec == 4) {
            mo.t = 0.001 * r.get<uint32_t>(); mo.roll = r.get<float>(); mo.pitch = r.get<float>();
            if (r.bad || !std::isfinite(mo.roll) || !std::isfinite(mo.pitch)) return;
            haveMo = true;
        } else return;
    }
    if (r.bad) return;
    // whole packet is good: confirm it and use it
    if (d > 0) { rxBits_ = d >= 64 ? 0 : (rxBits_ << d); if (rxAny_ && d <= 64) rxBits_ |= 1ull << (d - 1); rxTop_ = seq; rxAny_ = true; }
    else rxBits_ |= 1ull << (-d - 1);
    if (!fmAny_ || int32_t(seq - fmSeq_) > 0) {
        fmSeq_ = seq; fmAny_ = true;
        peerFlying_ = flags & 1; peerSure_ = flags & 8; peerDirect_ = flags & 16; pCtlSeat_ = ctlSeat; pCtlVer_ = ctlVer;
        if (haveIn) { std::memcpy(inBuf_, inp, sizeof inp); inNew_ = true; }
        if (fm) { std::memcpy(fmIn_, fm, size_t(nFm) * 4); fmN_ = nFm; fmNew_ = true; }
        if (haveMo && moIn_ - moOut_ < 32) motion_[moIn_++ & 31] = mo;
        if (!thrAny_) { thrAny_ = true; thrRx_ = thrSeq; }
        else if (thrSeq != thrRx_) { thrRx_ = thrSeq; if (std::isfinite(thrVal)) { thrIn_ = thrVal; thrNew_ = true; } }
    }
    auto fresh = [&](Item& it) { if (it.rxAny && int32_t(seq - it.rxSeq) < 0) return false; it.rxAny = true; it.rxSeq = seq; it.have = true; return true; };
    for (auto& e : nums) { Item& it = items_[e.first]; if (fresh(it)) { it.num = e.second; apply(it); } }
    for (auto& e : texts) { Item& it = items_[e.first]; if (fresh(it)) { it.text = safeText(e.second); apply(it); } }
}

void CrewLink::apply(Item& it) {
    if (!it.h) it.h = api_.handle(it.name.c_str());
    if (!it.h) return;
    if (it.type == 'n') api_.setNum(it.h, it.num); else api_.setText(it.h, it.text.c_str());
}

// everything received is written again every few seconds: a script that starts late cannot leave an old value behind
void CrewLink::refresh() {
    const size_t n = items_.size();
    for (size_t k = 0; k < 6 && n; ++k) { Item& it = items_[iRefresh_++ % n]; if (it.rxAny && it.have) apply(it); }
}

bool CrewLink::takeFm(float* out, int n) {
    if (!fmNew_ || fmN_ != n) return false;
    std::memcpy(out, fmIn_, size_t(n) * 4); fmNew_ = false;
    return true;
}
bool CrewLink::takeThrottle(double& v) { if (!thrNew_) return false; thrNew_ = false; v = thrIn_; return true; }

// what changed on this side ------------------------------------------------------------------
void CrewLink::poll(double now, const LinkSelf& self) {
    const double dt = std::min(0.1, std::max(0.0, now - lastPollT_));
    lastPollT_ = now;
    auto look = [&](Item& it) {
        if (!it.h) it.h = api_.handle(it.name.c_str());
        if (!it.h) return;
        if (it.type == 'n') {
            double v = 0;
            if (!api_.getNum(it.h, v, false) || !std::isfinite(v)) return;
            if (it.have && float(v) == it.num) return;
            it.num = float(v);
        } else {
            char buf[kTextMax + 8]; buf[0] = 0;
            if (!api_.getText(it.h, buf, kTextMax)) return;
            buf[kTextMax] = 0;
            if (it.have && it.text == buf) return;
            it.text = buf;
        }
        it.have = true; ++it.ver;
    };
    auto share = [&](std::vector<uint16_t>& g, size_t& i, double hz) {        // the whole group hz times a second, spread evenly
        const size_t n = g.size(); if (!n) return;
        size_t k = std::min(n, size_t(std::ceil(double(n) * hz * dt)));
        while (k--) look(items_[g[i++ % n]]);
    };
    if (self.seat == 0) { share(fast_, iFast_, 30.0); share(text_, iText_, 15.0); share(slow_, iSlow_, 3.0); }
    else for (uint16_t i : ups_) look(items_[i]);
}

bool CrewLink::takeInputs(float* out) {
    if (!inNew_) return false;
    inNew_ = false; std::memcpy(out, inBuf_, sizeof inBuf_);
    return true;
}
bool CrewLink::takeMotion(double& t, double& roll, double& pitch) {
    if (moOut_ == moIn_) { moIn_ = moOut_ = 0; return false; }
    const Motion& m = motion_[moOut_++ & 31];
    t = m.t; roll = m.roll; pitch = m.pitch;
    return true;
}
void CrewLink::stoodStill(double gap) {
    lastRx_ += gap; udpRx_ += gap; udpBoth_ += gap; lastSend_ += gap; connectedAt_ += gap;
    if (lastTick_ >= 0) lastTick_ += gap;
    for (Sent& s : ring_) s.at += gap;
    for (Item& it : items_) if (it.sentAt >= 0) it.sentAt += gap;
}

void CrewLink::sendData(double now, const LinkSelf& self, const float* fm, int nFm) {
    stats.pending = 0;
    const bool net = viaNet();
    slim_ = net && !slim_;
    for (int part = 0; part < 4; ++part) {
        Writer w;
        w.put(kMagic); w.put(kVersion); w.put(uint8_t(T_DATA)); w.put(peerToken_);
        const uint32_t seq = ++seq_;
        w.put(seq); w.put(rxTop_); w.put(rxBits_);
        w.put(uint8_t((self.flying ? 1 : 0) | (rxAny_ ? 2 : 0) | (now - udpRx_ < 1.5 ? 4 : 0) | (self.sure ? 8 : 0) | (net ? 0 : 16))); w.put(thrSeq_); w.put(thrVal_);
        w.put(uint8_t(self.ctlSeat)); w.put(self.ctlVer);
        if (part == 0 && self.hold) { w.put(uint8_t(3)); w.bytes(self.in, sizeof self.in); }
        if (part == 0 && self.flying && nFm > 0 && nFm <= kFmMax && !slim_) { w.put(uint8_t(1)); w.put(uint8_t(nFm)); w.bytes(fm, size_t(nFm) * 4); }
        if (part == 0 && self.flying) { w.put(uint8_t(4)); w.put(uint32_t(now * 1000.0)); w.put(self.roll); w.put(self.pitch); }
        Sent& s = ring_[seq & 255u];
        s.seq = seq; s.at = now; s.acked = false; s.items.clear();
        size_t countAt = 0; uint16_t count = 0;
        const size_t n = items_.size();
        size_t looked = 0;
        bool full = false;
        std::string t;
        for (; looked < n; ++looked) {
            const size_t i = (iSend_ + looked) % n;
            Item& it = items_[i];
            if (it.up == (self.seat == 0) || !it.have || it.acked == it.ver) continue;
            if (it.sentVer == it.ver && now - it.sentAt < std::max(net ? kNetResend : kResend, 2.0 * stats.rtt)) continue;    // on its way
            size_t need = 2 + 4;
            if (it.type != 'n') need = 2 + packText(it.text, t);
            if (w.room() < need + (countAt ? 0 : 3)) { full = true; break; }
            if (!countAt) { w.put(uint8_t(2)); countAt = w.n; w.put(uint16_t(0)); }
            w.put(uint16_t(i));
            if (it.type == 'n') w.put(it.num); else w.bytes(t.data(), t.size());
            if (it.sentVer == it.ver) ++stats.resent;
            it.sentVer = it.ver; it.sentAt = now;
            s.items.push_back({uint16_t(i), it.ver});
            ++count;
        }
        iSend_ = n ? (iSend_ + looked) % n : 0;
        if (countAt) std::memcpy(w.b + countAt, &count, 2);
        if (part > 0 && !count) { --seq_; s.acked = true; break; }
        s.bytes = unsigned(w.n);
        sendTo(peer_, w.b, w.n);
        budget_ -= double(w.n);
        if (!full || budget_ < 0) break;
    }
}

void CrewLink::tick(double now, const LinkSelf& self, const float* fm, int nFm) {
    if (!started_) return;
    const double dt = lastTick_ < 0 ? 0.0 : std::min(0.5, now - lastTick_);
    lastTick_ = now;
    if (self.seat < 0) return;
    if (!connected_ && now >= nextFind_) { nextFind_ = now + 5.0; findPeers(now); }
    const bool dcs = netReady();
    if (dcs != netSeen_) { netSeen_ = dcs; if (dcs) { mp_ = true; nextHello_ = now; } log("crew connection through DCS: %s", dcs ? "ready" : chan_ ? chan_->state() : "none"); }
    if (!mp_) return;
    if (sock_ == -1 && direct_ && now >= nextSock_) {
        nextSock_ = now + 5.0;
        if (openSocket()) {
#ifdef _WIN32
            if (upnp_) routerWant(true, port_, nullptr);
#endif
            nextHello_ = now;
        } else { log("no UDP port could be opened"); if (!dcs) problem_ = "no network port"; }
    }
    if (sock_ == -1 && !dcs) return;
#ifdef _WIN32
    if (g_router.init) {
        char t[160]; bool have = false;
        EnterCriticalSection(&g_router.cs);
        if (g_router.noteNew) { std::strcpy(t, g_router.note); g_router.noteNew = false; have = true; }
        LeaveCriticalSection(&g_router.cs);
        if (have) log("%s", t);
    }
#endif
    receive(now, self);
    if (connected_ && now - lastRx_ > (dcs ? kNetTimeout : kTimeout)) setConnected(now, false, dcs ? "no answer for 12 s" : "no answer for 5 s");
    if (now >= nextHello_) {
        if (!connected_) {
            nextHello_ = now + 1.0;
            if (dcs) hello(now, self, Addr{kNetIp, 1});
            for (const Addr& a : candidates_) hello(now, self, a);
        } else if (viaNet()) {                                                 // connected through DCS: is there a direct way as well?
            nextHello_ = now + (now - connectedAt_ < 30.0 ? 1.0 : 10.0);
            if (udp_.ip) hello(now, self, udp_);
            else for (const Addr& a : candidates_) hello(now, self, a);
        } else {                                                               // directly: does DCS's way lead to him too, should this one fail?
            nextHello_ = now + 1.0;
            if (dcs && !netHeard_ && now - connectedAt_ < 60.0) hello(now, self, Addr{kNetIp, 1});
        }
    }
    if (!connected_) return;
    choosePath(now);
    const bool net = viaNet();
    budget_ = std::min(budget_ + (net ? kNetRate : kRate) * dt, net ? 5000.0 : 12000.0);
    poll(now, self);
    refresh();
    bool urgent = false;                                                       // a click of the right seat does not wait for its turn
    if (self.seat == 1) for (uint16_t i : ups_) if (items_[i].ver != items_[i].sentVer) { urgent = true; break; }
    if (now >= nextSend_ || urgent) {
        const double slot = net ? kNetSlot : kSlot;
        nextSend_ = self.hold && !self.flying ? now + (net ? kNetStick : kStick) : std::max(nextSend_ + slot, now);
        // through DCS nothing gets lost, but what is too much waits in a queue: no more on the way than comes back confirmed in good time
        if (!net || (inFlight() < window_ && chan_->waiting() < 3000) || now - lastSend_ > 0.5) { lastSend_ = now; sendData(now, self, fm, nFm); }
    }
    if (now >= nextLog_) {
        nextLog_ = now + 15.0;
        int pend = 0; for (const Item& it : items_) if (it.have && it.up == (self.seat != 0) && it.ver != it.acked) ++pend;
        stats.pending = pend;
        log("seat %d%s%s  round trip %.0f ms  sent %u packets %.0f kB  received %u  repeated %u  waiting %d", self.seat, self.flying ? " flying" : "", net ? "  through DCS" : "",
            1000.0 * stats.rtt, stats.tx, stats.txBytes / 1024.0, stats.rx, stats.resent, pend);
    }
}

} // namespace da20
