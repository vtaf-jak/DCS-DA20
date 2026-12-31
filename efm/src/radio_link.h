// Link between the cockpit's COM radios (GNS 430W COM = COM1, SL40 = COM2, through the GMA 340) and DCS's own radios.
//
// DCS only lets AI (ATC, ground crew) and the radio menu talk to its built-in radio devices. The cockpit scripts create two
// of them (avUHF_ARC_164, given the civil 118-137 MHz AM band) and an intercom; those devices can be created from Lua but
// not powered or switched from it. That is done here, through functions CockpitBase.dll exports.
// Safety: every address comes from GetProcAddress, and every object handed over by Lua is checked against the exported
// class tables before it is used. If anything does not match (for example after a DCS update) the link stays off, the reason
// goes to DA20_radio.log in the mod folder, and the rest of the aircraft works as before.
#pragma once
#include <cstdint>
#include <cstddef>
#include <string>

namespace da20 {

// where symbols and memory checks come from (Windows: CockpitBase.dll; the offline test supplies its own)
struct RadioPlatform {
    void* (*symbol)(const char* mangled) = nullptr;
    bool (*readable)(const void* p, size_t bytes) = nullptr;
};

struct ComState {
    bool power = false;       // radio switched on and supplied
    bool receive = false;     // audio selected on the GMA 340
    bool transmit = false;    // microphone selected on the GMA 340 (one COM only)
    double mhz = 0.0;         // active frequency
    double volume = 1.0;      // 0..1
};

class RadioLink {
public:
    void setPlatform(const RadioPlatform& p) { plat_ = p; }
    void setLogPath(const std::string& path) { logPath_ = path; }
    void reset();             // new aircraft / mission: forget every object

    // pointers written by the Lua devices ("link" of each device)
    void offerObjects(uintptr_t com1, uintptr_t com2, uintptr_t intercom);
    // called about 10 times a second. Returns the COM (1 / 2) that DCS itself retuned (easy communication), else 0;
    // the new frequency is then in tunedMhz()
    int update(double now, const ComState& c1, const ComState& c2);
    double tunedMhz() const { return tuned_; }
    void openMenu();          // push-to-talk: DCS's radio menu for the current radio
    bool linked() const { return linked_; }
    bool failed() const { return failed_; }

private:
    struct Dev { uintptr_t base = 0; uintptr_t elec = 0; void* comm = nullptr; int rx = -1, tx = -1; double mhz = 0, vol = -1; double setAt = -1; };
    bool resolve();
    bool checkRadio(uintptr_t link, Dev& d, const char* name);
    void fail(const char* why);
    void log(const char* fmt, ...);
    RadioPlatform plat_;
    std::string logPath_;
    uintptr_t off_[3] = {0, 0, 0};
    Dev com_[2];
    uintptr_t icom_ = 0;
    int current_ = -1;
    bool resolved_ = false, linked_ = false, failed_ = false;
    double linkT_ = 0, tuned_ = 0;
    int logLines_ = 0;
    // exported functions (member functions: the object is the first argument)
    void* (*elecGet_)() = nullptr;
    void* (*dcBus_)(void*, int) = nullptr;
    void (*connect_)(void*, void*) = nullptr;
    void (*setPower_)(void*, bool) = nullptr;
    void* (*getComm_)(void*) = nullptr;
    void (*setRx_)(void*, bool) = nullptr;
    void (*setTx_)(void*, bool) = nullptr;
    bool (*isRx_)(const void*) = nullptr;
    bool (*isTx_)(const void*) = nullptr;
    void (*setFreq_)(void*, double) = nullptr;
    double (*getFreq_)(const void*) = nullptr;
    void (*setVol_)(void*, float) = nullptr;
    void (*setCurrent_)(void*) = nullptr;
    void (*resetCurrent_)() = nullptr;
    void (*ptt_)(void*, bool) = nullptr;
    void* vtRadioLua_ = nullptr;
    void* vtRadioMain_ = nullptr;
    void* vtRadioElec_ = nullptr;
    void* vtIcomLua_ = nullptr;
};

} // namespace da20
