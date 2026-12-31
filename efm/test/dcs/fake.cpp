// Stand-ins for DCS's edCore.dll and CockpitBase.dll, for test/dcs/crewnet.cpp (run with Wine): the functions src/crew_net.cpp looks for, under their real names
// (fake.def), behaving as their names say. What is sent goes through shared memory to a second process.
#include <windows.h>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#define X extern "C"
static void die(const char* w) { std::printf("FAIL fake DCS: %s\n", w); std::fflush(stdout); ExitProcess(9); }
// ---------------------------------------------------------------- edCore
struct Identifier { void* token; }; struct Factory; struct Node { Node *next, *prev; void* token; };
struct FTable { void (*rel)(Factory*); void* (*dtor)(Factory*, unsigned); void* (*create)(Factory*, const Identifier*); void (*destroy)(Factory*, void*); };
struct Factory { const FTable* t; uint32_t refs, pad; Node* sentinel; uint64_t count; };
static std::map<std::string, void*> g_names; static Factory* g_f; static void* g_fid;
X void* f_ident(Identifier* i, const char* n) { if (!g_names.count(n)) g_names[n] = _strdup(n); i->token = g_names[n]; return i; }
X void f_addId(Factory* f, const Identifier* i) { if (f->sentinel->next != f->sentinel) die("identifier list"); g_fid = i->token; ++f->count; }
X void f_remId(Factory* f, const Identifier*) { --f->count; }
X void f_registry(void** r) { static int reg; *r = &reg; }
X void f_addF(void*, Factory* f) { g_f = f; ++f->refs; }
X void f_remF(void*, Factory* f) { if (f == g_f) g_f = nullptr; }
X void f_log(const char* c, int, const char* t) { std::printf("  dcs.log %s: %s\n", c, t); std::fflush(stdout); }
X void* fake_create(const char* cls) { const std::string k = std::string("class ") + cls; if (!g_f || !g_names.count(k) || g_names[k] != g_fid) return nullptr; Identifier i{g_fid}; return g_f->t->create(g_f, &i); }
// DCS deletes a device through its table (entry 1), not through the factory (seen in crash dumps, January 2027)
X void fake_destroy(void* o) { (*(void* (***)(void*, unsigned))o)[1](o, 1); }
// ---------------------------------------------------------------- CockpitBase: parameters
struct V { bool t = false; double n = 0; std::string s; }; static std::map<std::string, V> P;
X void* p_handle(const char* n) { return &P[n]; }
X void p_num(void* h, double v) { ((V*)h)->t = false; ((V*)h)->n = v; }
X void p_txt(void* h, const char* s) { ((V*)h)->t = true; ((V*)h)->s = s; }
X bool p_getn(const void* h, double& v, bool) { if (((V*)h)->t) return false; v = ((V*)h)->n; return true; }
X bool p_gett(const void* h, char* b, unsigned n) { std::snprintf(b, n, "%s", ((V*)h)->t ? ((V*)h)->s.c_str() : "0"); return true; }
// ---------------------------------------------------------------- avLuaDevice
static int g_calls[16];
template <int N> static void any(void*) { ++g_calls[N]; }
X void d_command(void*, int, float) { ++g_calls[4]; }
X void d_event(void*, const void*, const void*) { ++g_calls[5]; }
X void d_update(void*) { ++g_calls[6]; }
X void d_postinit(void*) { ++g_calls[7]; }
X bool d_net(void*, uint8_t, uint8_t, void*) { die("the device's own network function was called"); return false; }
X void d_dtor(void* o);
// the heap of DCS's C library (in Windows that of the process; Wine gives the library one of its own)
static HANDLE dcsHeap() { HMODULE m = GetModuleHandleA("ucrtbase.dll"); auto f = m ? (intptr_t (*)())(void*)GetProcAddress(m, "_get_heap_handle") : nullptr; return f ? (HANDLE)f() : GetProcessHeap(); }
static void* d_delete(void* o, unsigned flags) { d_dtor(o); if (!HeapValidate(dcsHeap(), 0, o)) die("memory from another heap: Windows would end DCS here"); if (flags & 1) HeapFree(dcsHeap(), 0, o); return o; }
extern "C" { void* g_full[18] = {(void*)0x1234, (void*)any<0>, (void*)d_delete, (void*)any<2>, (void*)any<3>, (void*)d_command, (void*)d_event, (void*)d_update, (void*)d_postinit,
    (void*)any<8>, (void*)any<9>, (void*)any<10>, (void*)any<11>, (void*)d_net, (void*)any<13>, (void*)any<14>, (void*)any<15>, nullptr}; }
asm(".globl av_table\n.set av_table, g_full+8\n");
extern "C" void* av_table[];
X void* d_ctor(void* o) { std::memset(o, 0, 0xC0); *(void**)o = av_table; if (getenv("FAKE_NEWER")) g_full[7] = (void*)any<2>; *(uint32_t*)((char*)o + 0xB8) = 0xABCD; return o; }
X void d_dtor(void* o) { if (*(uint32_t*)((char*)o + 0xB8) != 0xABCD) die("device object overwritten"); if (*(void**)o != av_table) die("table not put back"); if (!*(void**)((char*)o + 0x10)) die("class identifier missing"); }
X int fake_calls(int k) { return g_calls[k]; }
// ---------------------------------------------------------------- avSyncable, with Microsoft's std::function
struct FT; struct FO { const FT* t; }; struct FT { FO* (*copy)(const FO*, void*); FO* (*move)(FO*, void*); void (*call)(FO*, void*, void*); const void* (*type)(const FO*); void (*drop)(FO*, bool); const void* (*get)(const FO*); };
struct Fn { void* room[7]; FO* impl;
    bool local() const { return (const void*)impl == (const void*)this; }
    void tidy() { if (impl) { impl->t->drop(impl, !local()); impl = nullptr; } }
    void take(Fn* r) { impl = nullptr; if (r->impl) { if (r->local()) { impl = r->impl->t->move(r->impl, this); r->tidy(); } else { impl = r->impl; r->impl = nullptr; } } r->tidy(); } };
struct Span { const uint32_t* d; size_t n; };
struct Impl { Fn value{}, words{}; bool ready = false, listening = false; float v = 0; };
struct Sync { void* t; Impl* i; };
struct Pipe { volatile LONG head, tail; struct { uint32_t n, id, w[256]; } q[4096]; };
static Pipe* pipes() { static Pipe* p = nullptr; if (!p) { HANDLE h = CreateFileMappingA(INVALID_HANDLE_VALUE, nullptr, PAGE_READWRITE, 0, sizeof(Pipe) * 2 + 16, getenv("FAKE_PIPE")); p = (Pipe*)MapViewOfFile(h, FILE_MAP_ALL_ACCESS, 0, 0, 0); } return p; }
static int seat() { return atoi(getenv("FAKE_SEAT")); }
X void* s_ctor(Sync* s) { static void* t[4]; s->t = t; s->i = new Impl; return s; }
static int g_ended = 0;
X int fake_ended() { return g_ended; }
X void s_dtor(Sync* s) { ++g_ended; s->i->value.tidy(); s->i->words.tidy(); delete s->i; s->i = nullptr; }
X void s_entity(Sync* s, uint32_t id, float lo, float hi, uint32_t res, Fn* f) { if (id != 1 || lo != 0 || hi != 1 || res != 16 || !f || !f->impl) die("add_entity"); s->i->value.take(f); if (f->impl) die("std::function not taken"); }
X void s_value(Sync* s, uint32_t id, float v, bool first) { if (id != 1 || !first) die("update_entity"); s->i->v = v; }
X void s_send(Sync* s, uint16_t id, const Span* w) {
    if (!s->i->ready) die("send before ready"); if (!w || !w->d || w->n < 2 || w->n > 31) die("message size");
    Pipe& p = pipes()[1 - seat()]; if (p.head - p.tail >= 4095) die("queue of DCS full"); auto& q = p.q[p.head & 4095]; q.n = (uint32_t)w->n; q.id = id; std::memcpy(q.w, w->d, w->n * 4); InterlockedIncrement(&p.head); }
X void s_handler(Sync* s, Fn* f) { if (!f || !f->impl) die("set_message_handler"); s->i->words.tidy(); s->i->words.take(f); }
X bool s_stream(Sync* s, uint8_t, uint8_t, void* stream) {
    if (stream != (void*)0x77) die("net_sync arguments");
    float one = 0.5f; uint32_t e = 1; s->i->value.impl->t->call(s->i->value.impl, &e, &one);
    Pipe& p = pipes()[seat()]; while (p.tail != p.head) { auto& q = p.q[p.tail & 4095]; uint16_t id = (uint16_t)q.id; Span w{q.w, q.n}; s->i->words.impl->t->call(s->i->words.impl, &id, &w); InterlockedIncrement(&p.tail); }
    return true; }
X void s_connect(Sync* s, const void* a, const void* b) { if (a != (void*)0x55 || b != (void*)0x66 || !s->i) die("handle_connect_events arguments"); }
static void* g_listener; X void s_listen(void* dev) { g_listener = dev; }
X void s_ready(Sync* s) { if (!g_listener) die("ready before listening"); s->i->ready = true; }
X bool s_mp() { return !getenv("FAKE_SINGLE"); }
static volatile LONG* owner() { return (volatile LONG*)(pipes() + 2); }
X void fake_owner(int s) { InterlockedExchange(owner(), s); }
X bool s_master() { return seat() == *owner(); }
