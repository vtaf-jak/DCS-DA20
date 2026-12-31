#include "crew_net.h"
#ifdef _WIN32
#include <windows.h>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <vector>

namespace da20 {
namespace {
// ---------------------------------------------------------------- what DCS's classes look like (checked in fits())
constexpr size_t kObject = 4096;                    // room for cockpit::avLuaDevice (0xC0 bytes in December 2026)
constexpr size_t kSync = 256;                       // room for cockpit::avSyncable (16 bytes)
constexpr size_t kSlots = 16;                       // functions copied from its table
constexpr size_t kTypeKey = 0x10;                   // where the factory leaves the class identifier
enum Slot { S_DELETE = 1, S_COMMAND = 4, S_EVENT = 5, S_UPDATE = 6, S_POST_INIT = 7, S_NET = 12 };
constexpr char kClass[] = "class DA20::avCrewNet";  // in device_init.lua without "class "
constexpr uint16_t kMessage = 20;                   // our message number
constexpr size_t kWords = 30;                       // data words in one message: small, as DCS's own are
constexpr size_t kPacketMax = 2048, kQueueMax = 24000;
constexpr int kPerUpdate = 8;                       // messages handed to DCS in one go

struct Identifier { void* token; };
struct IdNode { IdNode* next; IdNode* prev; void* token; };
struct Factory;
struct FactoryTable {
    void (*finalRelease)(Factory*); void* (*deletingDtor)(Factory*, unsigned); void* (*create)(Factory*, const Identifier*); void (*destroy)(Factory*, void*);
};
struct Factory { const FactoryTable* table; uint32_t refs; uint32_t pad; IdNode* sentinel; uint64_t count; };
struct Span { const uint32_t* data; size_t size; };                                 // ed::span<const unsigned>, handed over by address

// std::function as Microsoft's compiler lays it out (github.com/microsoft/STL, <functional>): eight pointers, the last one leads to an object with
// this table. Ours is one object that is never freed, so copying and moving hand out the same one.
struct FnObject;
struct FnTable {
    FnObject* (*copy)(const FnObject*, void*); FnObject* (*move)(FnObject*, void*); void (*call)(FnObject*, void*, void*);
    const void* (*type)(const FnObject*); void (*drop)(FnObject*, bool); const void* (*get)(const FnObject*);
};
struct FnObject { const FnTable* table; };
struct MsFunction { void* room[7]; FnObject* impl; };
static_assert(sizeof(MsFunction) == 64, "std::function of Microsoft's library");
FnObject* fnSelf(const FnObject* f, void*) { return const_cast<FnObject*>(f); }
FnObject* fnMove(FnObject* f, void*) { return f; }
void fnDrop(FnObject*, bool) {}
const void* fnType(const FnObject*) { static void* const none[4] = {nullptr, nullptr, nullptr, nullptr}; return none; }
const void* fnGet(const FnObject*) { return nullptr; }

struct Api {
    void* (*makeIdentifier)(Identifier*, const char*) = nullptr;
    void (*addIdentifier)(Factory*, const Identifier*) = nullptr;
    void (*removeIdentifier)(Factory*, const Identifier*) = nullptr;
    void (*getRegistry)(void**) = nullptr;
    void (*addFactory)(void*, Factory*) = nullptr;
    void (*removeFactory)(void*, Factory*) = nullptr;
    void* (*makeDevice)(void*) = nullptr;
    void (*endDevice)(void*) = nullptr;
    void* (*makeSync)(void*) = nullptr;
    void (*endSync)(void*) = nullptr;
    void (*addEntity)(void*, uint32_t, float, float, uint32_t, MsFunction*) = nullptr;
    void (*updateEntity)(void*, uint32_t, float, bool) = nullptr;
    void (*sendMessage)(void*, uint16_t, const Span*) = nullptr;
    void (*onMessage)(void*, MsFunction*) = nullptr;
    bool (*netSync)(void*, uint8_t, uint8_t, void*) = nullptr;
    void (*connectEvents)(void*, const void*, const void*) = nullptr;
    void (*listenEvents)(void*) = nullptr;
    void (*readyToSync)(void*) = nullptr;
    bool (*isMultiplayer)() = nullptr;
    bool (*isMaster)() = nullptr;
    void* tableName = nullptr;                                                      // the table of functions of avLuaDevice, and four of them by name
    void *fCommand = nullptr, *fEvent = nullptr, *fUpdate = nullptr, *fPostInit = nullptr, *fNet = nullptr;
    bool factory = false, sync = false;
} g_api;

void dcsLog(const char* fmt, ...) {
    using Log = void (*)(const char*, int, const char*);
    static Log f = nullptr;
    if (!f) if (HMODULE m = GetModuleHandleA("edCore.dll")) f = reinterpret_cast<Log>(reinterpret_cast<void*>(GetProcAddress(m, "ed_log")));
    if (!f) return;
    char t[300]; va_list ap; va_start(ap, fmt); std::vsnprintf(t, sizeof t, fmt, ap); va_end(ap);
    f("DA20.CREW", 1 << 6, t);
}
template <class T> bool find(T& f, HMODULE m, const char* name) {
    f = m ? reinterpret_cast<T>(reinterpret_cast<void*>(GetProcAddress(m, name))) : nullptr;
    if (!f) dcsLog("not in this version of DCS: %s", name);
    return f != nullptr;
}
void resolve() {
    HMODULE core = GetModuleHandleA("edCore.dll"), cb = GetModuleHandleA("CockpitBase.dll");
    Api a;
    a.factory = find(a.makeIdentifier, core, "??0Identifier@Common@@QEAA@PEBD@Z") && find(a.addIdentifier, core, "?addIdentifier@Factory@Common@@QEAAXAEBVIdentifier@2@@Z")
        && find(a.removeIdentifier, core, "?removeIdentifier@Factory@Common@@QEAAXAEBVIdentifier@2@@Z") && find(a.getRegistry, core, "?getRegistry@@YAXPEAPEAVFactoryManager@Common@@@Z")
        && find(a.addFactory, core, "?addFactory@FactoryManager@Common@@IEAAXPEAVFactory@2@@Z") && find(a.removeFactory, core, "?removeFactory@FactoryManager@Common@@QEAAXPEAVFactory@2@@Z")
        && find(a.makeDevice, cb, "??0avLuaDevice@cockpit@@QEAA@XZ") && find(a.endDevice, cb, "??1avLuaDevice@cockpit@@UEAA@XZ");
    a.sync = find(a.makeSync, cb, "??0avSyncable@cockpit@@QEAA@XZ") && find(a.endSync, cb, "??1avSyncable@cockpit@@UEAA@XZ")
        && find(a.addEntity, cb, "?add_entity@avSyncable@cockpit@@QEAAXIMMIV?$function@$$A6AXIM@Z@std@@@Z") && find(a.updateEntity, cb, "?update_entity@avSyncable@cockpit@@QEAAXIM_N@Z")
        && find(a.sendMessage, cb, "?send_message@avSyncable@cockpit@@QEAAXGV?$span@$$CBI$0?0@ed@@@Z")
        && find(a.onMessage, cb, "?set_message_handler@avSyncable@cockpit@@QEAAXV?$function@$$A6AXGV?$span@$$CBI$0?0@ed@@@Z@std@@@Z")
        && find(a.netSync, cb, "?net_sync@avSyncable@cockpit@@QEAA_NEEAEAVStream@Mail@@@Z")
        && find(a.connectEvents, cb, "?handle_connect_events@avSyncable@cockpit@@QEAAXAEBV?$basic_string@D@ed@@AEBV?$HeapVector@UDynamicParam@Graphics@@@@@Z")
        && find(a.listenEvents, cb, "?listen_multicrew_events@avSyncable@cockpit@@SAXPEAVavDevice@2@@Z") && find(a.readyToSync, cb, "?ready_to_sync@avSyncable@cockpit@@QEAAXXZ")
        && find(a.isMultiplayer, cb, "?is_multiplayer@avSyncable@cockpit@@SA_NXZ") && find(a.isMaster, cb, "?is_fm_master@avSyncable@cockpit@@SA_NXZ")
        && find(a.tableName, cb, "??_7avLuaDevice@cockpit@@6BccContextRelatedObject@1@@") && find(a.fCommand, cb, "?SetCommand@avLuaDevice@cockpit@@UEAAXHM@Z")
        && find(a.fEvent, cb, "?OnCockpitEvent@avLuaDevice@cockpit@@UEAAXAEBV?$basic_string@D@ed@@AEBV?$HeapVector@UDynamicParam@Graphics@@@@@Z")
        && find(a.fUpdate, cb, "?update@avLuaDevice@cockpit@@UEAAXXZ") && find(a.fPostInit, cb, "?post_initialize@avDevice@cockpit@@UEAAXXZ")
        && find(a.fNet, cb, "?NetCrewMemberUpdateStream@avDevice@cockpit@@UEAA_NEEAEAVStream@Mail@@@Z");
    g_api = a;
}

// ---------------------------------------------------------------- the device
// DCS does not give a device back to the factory that made it: it deletes it itself, through the table, and its delete belongs to the C library of
// DCS (ucrtbase.dll). This DLL has another one with a heap of its own. Memory from there makes Windows end the program (heap corruption, C0000374, without
// a crash report of DCS) whenever a cockpit is closed. So the memory comes from DCS's library, and the deletion passes through here (devDelete).
void* dcsAlloc(size_t n) {
    using F = void* (*)(size_t, size_t);
    HMODULE m = GetModuleHandleA("ucrtbase.dll"); F f = m ? reinterpret_cast<F>(reinterpret_cast<void*>(GetProcAddress(m, "calloc"))) : nullptr;
    return f ? f(1, n) : HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, n);          // (the same heap: that library uses the one of the process)
}
void dcsFree(void* p) {
    using F = void (*)(void*);
    HMODULE m = GetModuleHandleA("ucrtbase.dll"); F f = m ? reinterpret_cast<F>(reinterpret_cast<void*>(GetProcAddress(m, "free"))) : nullptr;
    if (f) f(p); else HeapFree(GetProcessHeap(), 0, p);
}
struct Tail {                                       // behind DCS's object
    alignas(16) uint8_t sync[kSync]; bool synced; MsFunction onValue, onWords;
};
Tail* tail(void* dev) { return reinterpret_cast<Tail*>(static_cast<uint8_t*>(dev) + kObject); }

CRITICAL_SECTION g_cs; bool g_csInit = false;
struct Lock { Lock() { EnterCriticalSection(&g_cs); } ~Lock() { LeaveCriticalSection(&g_cs); } };
struct Message { uint32_t w[kWords + 1]; uint32_t n; };
std::deque<Message> g_out; size_t g_outBytes = 0;
std::deque<std::vector<uint8_t>> g_in;
std::vector<uint8_t> g_part; unsigned g_partNext = 0;
void* g_dev = nullptr;                              // the device of the present cockpit
bool g_mp = false; int g_master = -1;
const char* g_state = "not started";
void clearQueues() { g_out.clear(); g_outBytes = 0; g_in.clear(); g_part.clear(); g_partNext = 0; }

void** g_table = nullptr;                           // DCS's functions, and the same with ours in between
void* g_ours[kSlots + 1];
template <class F> F theirs(Slot s) { return reinterpret_cast<F>(g_table[s]); }

// words of the other seat. first word: bytes of the whole packet, number of this part
void gotWords(uint16_t id, const uint32_t* w, size_t n) {
    if (id != kMessage || n < 1 || n > kWords + 1 || !w) return;
    const size_t bytes = w[0] >> 16; const unsigned part = w[0] & 0xffffu;
    if (bytes == 0 || bytes > kPacketMax) return;
    Lock l;
    if (part == 0) { g_part.clear(); g_partNext = 0; }
    if (part != g_partNext) { g_partNext = ~0u; return; }                           // (cannot happen: they arrive in order)
    ++g_partNext;
    const uint8_t* b = reinterpret_cast<const uint8_t*>(w + 1);
    g_part.insert(g_part.end(), b, b + (n - 1) * 4);
    if (g_part.size() >= bytes) {
        g_part.resize(bytes);
        if (g_in.size() < 400) g_in.push_back(g_part);
        g_part.clear(); g_partNext = ~0u;
    }
}
void callWords(FnObject*, void* id, void* span) { const Span* s = static_cast<const Span*>(span); if (id && s) gotWords(*static_cast<const uint16_t*>(id), s->data, s->size); }
void callValue(FnObject*, void*, void*) {}
const FnTable kWordsTable = {fnSelf, fnMove, callWords, fnType, fnDrop, fnGet}, kValueTable = {fnSelf, fnMove, callValue, fnType, fnDrop, fnGet};
FnObject g_fnWords{&kWordsTable}, g_fnValue{&kValueTable};

void devEvent(void* self, const void* name, const void* params) {
    g_api.connectEvents(tail(self)->sync, name, params);
    theirs<void (*)(void*, const void*, const void*)>(S_EVENT)(self, name, params);
}
void devUpdate(void* self) {
    theirs<void (*)(void*)>(S_UPDATE)(self);
    if (self != g_dev) return;
    g_mp = g_api.isMultiplayer(); g_master = g_api.isMaster() ? 1 : 0;
    if (!g_mp) { Lock l; g_out.clear(); g_outBytes = 0; return; }
    for (int k = 0; k < kPerUpdate; ++k) {
        Message m;
        { Lock l; if (g_out.empty()) return; m = g_out.front(); g_out.pop_front(); g_outBytes -= m.n * 4; }
        const Span s{m.w, m.n};
        g_api.sendMessage(tail(self)->sync, kMessage, &s);
    }
}
void devPostInit(void* self) {
    theirs<void (*)(void*)>(S_POST_INIT)(self);
    Tail* t = tail(self);
    { Lock l; clearQueues(); g_dev = self; g_mp = false; g_master = -1; }
    // one value goes along with the messages, as in every cockpit of DCS that uses this
    std::memset(&t->onValue, 0, sizeof t->onValue); t->onValue.impl = &g_fnValue;
    g_api.addEntity(t->sync, 1, 0.0f, 1.0f, 16, &t->onValue);
    g_api.updateEntity(t->sync, 1, 0.0f, true);
    std::memset(&t->onWords, 0, sizeof t->onWords); t->onWords.impl = &g_fnWords;
    g_api.onMessage(t->sync, &t->onWords);
    g_api.listenEvents(self);
    g_api.readyToSync(t->sync);
    g_state = "open";
    dcsLog("crew connection through DCS: open");
}
void takeApart(void* o);
void* devDelete(void* self, unsigned flags) { takeApart(self); if (flags & 1u) dcsFree(self); return self; }
bool devNet(void* self, uint8_t peer, uint8_t flag, void* stream) { return g_api.netSync(tail(self)->sync, peer, flag, stream); }

// is DCS's class still the one this was written for?
const char* fits(void* dev) {
    void** t = *static_cast<void***>(dev);
    if (t != g_api.tableName) return "the device class has changed";
    if (t[S_COMMAND] != g_api.fCommand || t[S_EVENT] != g_api.fEvent || t[S_UPDATE] != g_api.fUpdate || t[S_POST_INIT] != g_api.fPostInit || t[S_NET] != g_api.fNet)
        return "the functions of the device class have changed";
    return nullptr;
}
void finalRelease(Factory*) {}
void* deletingDtor(Factory* f, unsigned) { return f; }
void* createDevice(Factory*, const Identifier* id) {
    if (!id || !g_api.factory) return nullptr;
    void* o = dcsAlloc(kObject + sizeof(Tail) + 16);
    if (!o) return nullptr;
    g_api.makeDevice(o);
    std::memcpy(static_cast<uint8_t*>(o) + kTypeKey, id, sizeof *id);
    const char* why = g_api.sync ? fits(o) : "functions are missing";
    if (why) { g_state = why; dcsLog("crew connection through DCS: off (%s)", why); return o; }      // an ordinary device then
    Tail* t = tail(o);
    g_api.makeSync(t->sync); t->synced = true;
    if (!g_table) {
        g_table = *static_cast<void***>(o);
        std::memcpy(g_ours, g_table - 1, sizeof g_ours);                                                  // (one before the first: the type information)
        g_ours[S_DELETE + 1] = reinterpret_cast<void*>(&devDelete);
        g_ours[S_EVENT + 1] = reinterpret_cast<void*>(&devEvent); g_ours[S_UPDATE + 1] = reinterpret_cast<void*>(&devUpdate);
        g_ours[S_POST_INIT + 1] = reinterpret_cast<void*>(&devPostInit); g_ours[S_NET + 1] = reinterpret_cast<void*>(&devNet);
    }
    *static_cast<void***>(o) = &g_ours[1];
    return o;
}
void takeApart(void* o) {
    if (o == g_dev) { Lock l; g_dev = nullptr; g_mp = false; g_master = -1; clearQueues(); g_state = "closed"; dcsLog("crew connection through DCS: closed"); }
    Tail* t = tail(o);
    if (t->synced) { g_api.endSync(t->sync); t->synced = false; }
    if (*static_cast<void***>(o) == &g_ours[1]) *static_cast<void***>(o) = g_table;
    g_api.endDevice(o);
}
void destroyDevice(Factory*, void* o) { if (o) { takeApart(o); dcsFree(o); } }
const FactoryTable kFactory = {finalRelease, deletingDtor, createDevice, destroyDevice};
Factory g_factory{&kFactory, 0, 0, nullptr, 0};
Identifier g_id{nullptr};
IdNode g_sentinel{nullptr, nullptr, nullptr};
bool g_registered = false;

// ---------------------------------------------------------------- for crew_link.cpp
bool chReady() { return g_dev && g_mp; }
bool chSend(const uint8_t* p, size_t n) {
    if (!chReady() || !n || n > kPacketMax) return false;
    Lock l;
    if (g_outBytes + n > kQueueMax) return false;
    size_t at = 0;
    for (uint32_t part = 0; at < n; ++part) {
        Message m; const size_t k = n - at < kWords * 4 ? n - at : kWords * 4;
        m.w[0] = uint32_t(n << 16) | part; m.n = uint32_t(1 + (k + 3) / 4); m.w[m.n - 1] = 0;
        std::memcpy(m.w + 1, p + at, k); at += k;
        g_out.push_back(m); g_outBytes += m.n * 4;
    }
    return true;
}
size_t chReceive(uint8_t* p, size_t max) {
    if (!g_csInit) return 0;
    Lock l;
    while (!g_in.empty()) {
        std::vector<uint8_t> v; v.swap(g_in.front()); g_in.pop_front();
        if (v.size() <= max) { std::memcpy(p, v.data(), v.size()); return v.size(); }
    }
    return 0;
}
size_t chWaiting() { return g_outBytes; }
const char* chState() { return g_state; }
int chMaster() { return g_dev ? g_master : -1; }
const CrewChannel kChannel = {chReady, chSend, chReceive, chWaiting, chState, chMaster};
} // namespace

void crewNetInit() {
    if (g_registered) return;
    if (!g_csInit) { InitializeCriticalSection(&g_cs); g_csInit = true; }
    if (!GetModuleHandleA("CockpitBase.dll") || !GetModuleHandleA("edCore.dll")) { g_state = "DCS's cockpit library is not loaded"; return; }
    resolve();
    if (!g_api.factory) { g_state = "functions are missing"; return; }
    void* reg = nullptr; g_api.getRegistry(&reg);
    if (!reg) { g_state = "no class registry"; return; }
    g_api.makeIdentifier(&g_id, kClass);
    g_sentinel.next = g_sentinel.prev = &g_sentinel; g_factory.sentinel = &g_sentinel;
    g_api.addIdentifier(&g_factory, &g_id);
    g_api.addFactory(reg, &g_factory);
    g_registered = true; g_state = "no device in this cockpit";
}
void crewNetRelease() {
    if (!g_registered) return;
    void* reg = nullptr; g_api.getRegistry(&reg);
    if (reg) g_api.removeFactory(reg, &g_factory);
    g_api.removeIdentifier(&g_factory, &g_id);
    g_registered = false;
}
const CrewChannel* crewNet() { return &kChannel; }
} // namespace da20
#else
namespace da20 { void crewNetInit() {} void crewNetRelease() {} const CrewChannel* crewNet() { return nullptr; } }
#endif
