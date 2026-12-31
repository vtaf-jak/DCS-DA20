// Offline check of the radio link with stand-ins for DCS's radio objects (same layout and class tables)
#include "../src/radio_link.h"
#include <cstdio>
#include <cstring>
#include <map>
#include <string>
#include <type_traits>
#include <cassert>
using namespace da20;

static char vtLua, vtMain, vtElec, vtIcom;
struct Comm { bool rx = false, tx = false; double hz = 251e6; char pad[0x300]; };
struct FakeRadio { void* w[0x700 / 8]; Comm comm; bool power = false; bool wired = false; float vol = -1; };
static FakeRadio A, B, Bad;
static void* icom[0x200 / 8];
static char elecObj[0x2000];
static Comm* current = nullptr;
static int menus = 0, resets = 0;
static FakeRadio* byBase(void* p) { return p == A.w ? &A : (p == B.w ? &B : nullptr); }
static void build(FakeRadio& r, bool good = true) {
    std::memset(r.w, 0, sizeof r.w); r.comm = Comm(); r.power = r.wired = false;
    r.w[0] = good ? (void*)&vtMain : (void*)&vtIcom; r.w[4] = &vtLua; r.w[0xb8 / 8] = &vtElec;
}
static void* f_elec() { return elecObj; }
static void* f_bus(void* e, int n) { assert(e == elecObj && n == 1); return elecObj + 0x9a0; }
static void f_conn(void* r, void* w) { assert(w == elecObj + 0x9a0); byBase(r)->wired = true; }
static void f_pow(void* e, bool on) { byBase((char*)e - 0xb8)->power = on; }
static void* f_comm(void* r) { return &((FakeRadio*)r)->comm; }
static void f_rx(void* c, bool on) { ((Comm*)c)->rx = on; }
static void f_tx(void* c, bool on) { ((Comm*)c)->tx = on; }
static bool f_isrx(const void* c) { return ((const Comm*)c)->rx; }
static bool f_istx(const void* c) { return ((const Comm*)c)->tx; }
static void f_sf(void* c, double hz) { ((Comm*)c)->hz = hz; }
static double f_gf(const void* c) { return ((const Comm*)c)->hz; }
static void f_vol(void* r, float v) { byBase(r)->vol = v; }
static void f_cur(void* c) { current = (Comm*)c; }
static void f_res() { current = nullptr; ++resets; }
static void f_ptt(void* i, bool on) { assert(i == (void*)icom && on); ++menus; }
static bool dropOne = false;
static void* sym(const char* n) {
    std::string s(n);
    auto has = [&](const char* k) { return s.find(k) == 0; };
    if (has("?get@av")) return (void*)f_elec;
    if (has("?getDCbus")) return (void*)f_bus;
    if (has("?connect_electric")) return (void*)f_conn;
    if (has("?setElecPower")) return dropOne ? nullptr : (void*)f_pow;
    if (has("?getCommunicator")) return (void*)f_comm;
    if (has("?setReceiverOnOff")) return (void*)f_rx;
    if (has("?setTransmitterOnOff")) return (void*)f_tx;
    if (has("?isReceiverOn")) return (void*)f_isrx;
    if (has("?isTransmitterOn")) return (void*)f_istx;
    if (has("?setFrequency")) return (void*)f_sf;
    if (has("?getFrequency")) return (void*)f_gf;
    if (has("?set_volume")) return (void*)f_vol;
    if (has("?setAsCurrent")) return (void*)f_cur;
    if (has("?resetCurrent")) return (void*)f_res;
    if (has("?pushToTalk")) return (void*)f_ptt;
    if (has("??_7avUHF_ARC_164@cockpit@@6BavLua")) return &vtLua;
    if (has("??_7avUHF_ARC_164@cockpit@@6Bcc")) return &vtMain;
    if (has("??_7avUHF_ARC_164@cockpit@@6BavBasic")) return &vtElec;
    if (has("??_7avIntercom")) return &vtIcom;
    return nullptr;
}
static bool rd(const void* p, size_t) { return p != nullptr; }
#define CHECK(c) do { if (!(c)) { std::printf("FAIL line %d: %s\n", __LINE__, #c); return 1; } } while (0)

int main() {
    RadioPlatform p; p.symbol = sym; p.readable = rd;
    build(A); build(B); build(Bad, false); icom[4] = &vtIcom;
    auto L = [](FakeRadio& r) { return (uintptr_t)&r.w[4]; };
    RadioLink k; k.setPlatform(p);
    ComState c1, c2; c1.power = c2.power = true; c1.receive = true; c1.transmit = true; c1.mhz = 124.0; c2.mhz = 121.5; c1.volume = 0.8; c2.volume = 0.7;
    CHECK(k.update(0, c1, c2) == 0 && !k.linked());                       // nothing offered yet
    k.offerObjects(L(A), L(B), (uintptr_t)&icom[4]);
    CHECK(k.update(1, c1, c2) == 0 && k.linked());
    CHECK(A.power && B.power && A.wired && B.wired);
    CHECK(A.comm.rx && A.comm.tx && !B.comm.rx && !B.comm.tx && current == &A.comm);
    CHECK(A.comm.hz == 124.0e6 && B.comm.hz == 121.5e6);
    A.comm.hz = 251e6; k.update(2, c1, c2); CHECK(A.comm.hz == 124.0e6);  // DCS's start-up value is overwritten
    c2.receive = true; k.update(3, c1, c2); CHECK(A.comm.rx && B.comm.rx); // hear both
    CHECK(A.comm.tx && !B.comm.tx);
    c1.transmit = false; c2.transmit = true; k.update(4, c1, c2);         // COM2 MIC
    CHECK(!A.comm.tx && B.comm.tx && current == &B.comm);
    c1.receive = false; k.update(5, c1, c2); CHECK(!A.comm.rx);
    A.comm.rx = true; k.update(6, c1, c2); CHECK(!A.comm.rx);             // DCS switched it back on: corrected
    c2.mhz = 131.0; k.update(7, c1, c2); CHECK(B.comm.hz == 131.0e6);
    B.comm.hz = 133.0e6; CHECK(k.update(30, c1, c2) == 2 && k.tunedMhz() == 133.0);   // easy communication retuned COM2
    c2.mhz = 133.0; CHECK(k.update(31, c1, c2) == 0 && B.comm.hz == 133.0e6);
    k.openMenu(); CHECK(menus == 1);
    c2.power = false; k.update(32, c1, c2); CHECK(!B.comm.rx && !B.comm.tx && current == nullptr);
    k.openMenu(); CHECK(menus == 1);                                      // no transmitter: nothing
    RadioLink bad; bad.setPlatform(p); bad.offerObjects(L(Bad), L(B), (uintptr_t)&icom[4]);
    bad.update(0, c1, c2); CHECK(bad.failed() && !bad.linked());          // unknown object is never touched
    dropOne = true; RadioLink old; old.setPlatform(p); old.offerObjects(L(A), L(B), (uintptr_t)&icom[4]);
    old.update(0, c1, c2); CHECK(old.failed());                           // missing export: link off
    std::printf("radio link: ALL OK\n");
    return 0;
}
