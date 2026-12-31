#include "radio_link.h"
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cstring>

namespace da20 {

namespace {
// a device's Lua "link" points at its Lua part, this far behind the start of the object
constexpr uintptr_t kLuaPart = 0x20;
constexpr double kMinMhz = 118.0, kMaxMhz = 136.992;
// after linking, DCS still applies the radio's start-up frequency: until then ours is simply set again
constexpr double kSettle = 12.0;
}

void RadioLink::log(const char* fmt, ...) {
    if (logPath_.empty() || logLines_ > 200) return;
    FILE* f = std::fopen(logPath_.c_str(), logLines_ == 0 ? "w" : "a");
    if (!f) return;
    ++logLines_;
    va_list ap;
    va_start(ap, fmt);
    std::vfprintf(f, fmt, ap);
    va_end(ap);
    std::fputc('\n', f);
    std::fclose(f);
}

void RadioLink::fail(const char* why) {
    failed_ = true;
    log("radio link OFF: %s", why);
}

void RadioLink::reset() {
    off_[0] = off_[1] = off_[2] = 0;
    com_[0] = Dev(); com_[1] = Dev();
    icom_ = 0; current_ = -1;
    linked_ = failed_ = false;
    tuned_ = 0;
    logLines_ = 0;
}

void RadioLink::offerObjects(uintptr_t com1, uintptr_t com2, uintptr_t intercom) {
    off_[0] = com1; off_[1] = com2; off_[2] = intercom;
}

bool RadioLink::resolve() {
    if (resolved_) return true;
    if (!plat_.symbol || !plat_.readable) return false;
    const char* missing = nullptr;
    auto get = [&](auto& fn, const char* name) {
        void* p = plat_.symbol(name);
        if (!p && !missing) missing = name;
        fn = reinterpret_cast<std::remove_reference_t<decltype(fn)>>(p);
    };
    get(elecGet_, "?get@avSimpleElectricSystem@cockpit@@SAPEAV12@XZ");
    get(dcBus_, "?getDCbus@avSimpleElectricSystem@cockpit@@QEAAAEAVWire@Elec@EagleFM@@H@Z");
    get(connect_, "?connect_electric@avUHF_ARC_164@cockpit@@IEAAXAEAVItemBase@Elec@EagleFM@@@Z");
    get(setPower_, "?setElecPower@avBaseRadio@cockpit@@UEAAX_N@Z");
    get(getComm_, "?getCommunicator@avBaseRadio@cockpit@@QEAAAEAVavCommunicator@2@XZ");
    get(setRx_, "?setReceiverOnOff@avCommunicator@cockpit@@QEAAX_N@Z");
    get(setTx_, "?setTransmitterOnOff@avCommunicator@cockpit@@QEAAX_N@Z");
    get(isRx_, "?isReceiverOn@avCommunicator@cockpit@@QEBA_NXZ");
    get(isTx_, "?isTransmitterOn@avCommunicator@cockpit@@QEBA_NXZ");
    get(setFreq_, "?setFrequency@avCommunicator@cockpit@@QEAAXN@Z");
    get(getFreq_, "?getFrequency@avReceiver@cockpit@@QEBANXZ");
    get(setVol_, "?set_volume@avBaseRadio@cockpit@@MEAAXM@Z");
    get(setCurrent_, "?setAsCurrent@avCommunicator@cockpit@@QEAAXXZ");
    get(resetCurrent_, "?resetCurrent@avCommunicator@cockpit@@SAXXZ");
    get(ptt_, "?pushToTalk@avIntercom@cockpit@@IEAAX_N@Z");
    get(vtRadioLua_, "??_7avUHF_ARC_164@cockpit@@6BavLuaRegistrable@1@@");
    get(vtRadioMain_, "??_7avUHF_ARC_164@cockpit@@6BccContextRelatedObject@1@@");
    get(vtRadioElec_, "??_7avUHF_ARC_164@cockpit@@6BavBasicElectric@1@@");
    get(vtIcomLua_, "??_7avIntercom@cockpit@@6BavLuaRegistrable@1@@");
    if (missing) { log("missing in CockpitBase.dll: %s", missing); fail("this DCS version lacks a needed function"); return false; }
    resolved_ = true;
    return true;
}

// is this really an avUHF_ARC_164? (its class tables must be the exported ones)
bool RadioLink::checkRadio(uintptr_t link, Dev& d, const char* name) {
    d = Dev();
    if (link < 0x10000 || (link & 7)) { log("%s: bad address", name); return false; }
    const uintptr_t base = link - kLuaPart;
    if (!plat_.readable(reinterpret_cast<void*>(base), 0x600)) { log("%s: memory not readable", name); return false; }
    auto word = [](uintptr_t a) { return *reinterpret_cast<void* const*>(a); };
    if (word(link) != vtRadioLua_ || word(base) != vtRadioMain_) { log("%s: not the expected radio class", name); return false; }
    for (uintptr_t o = 0x28; o < 0x400; o += 8)
        if (word(base + o) == vtRadioElec_) { d.elec = base + o; break; }
    if (!d.elec) { log("%s: electrical part not found", name); return false; }
    d.base = base;
    d.comm = getComm_(reinterpret_cast<void*>(base));
    if (!d.comm || !plat_.readable(d.comm, 0x240)) { log("%s: no communicator", name); return false; }
    return true;
}

int RadioLink::update(double now, const ComState& c1, const ComState& c2) {
    if (failed_ || !off_[0] || !off_[1] || !off_[2]) return 0;
    if (!resolve()) return 0;
    if (!linked_) {
        void* elec = elecGet_();
        if (!elec) return 0;                                  // the electrical device is not up yet: next time
        if (!checkRadio(off_[0], com_[0], "COM1") || !checkRadio(off_[1], com_[1], "COM2")) { fail("radio devices not recognised"); return 0; }
        if (!plat_.readable(reinterpret_cast<void*>(off_[2]), 0x100) || *reinterpret_cast<void**>(off_[2]) != vtIcomLua_) {
            fail("intercom device not recognised"); return 0;
        }
        icom_ = off_[2] - kLuaPart;
        void* wire = dcBus_(elec, 1);
        if (!wire || !plat_.readable(wire, 16)) { fail("no DC bus"); return 0; }
        for (Dev& d : com_) {
            connect_(reinterpret_cast<void*>(d.base), wire);
            setPower_(reinterpret_cast<void*>(d.elec), true);
        }
        linked_ = true; linkT_ = now; current_ = -1;
        log("radio link ON: COM1 %.3f MHz, COM2 %.3f MHz", c1.mhz, c2.mhz);
    }
    const ComState* want[2] = {&c1, &c2};
    int retuned = 0;
    for (int i = 0; i < 2; ++i) {
        Dev& d = com_[i];
        const ComState& w = *want[i];
        const bool rx = w.power && w.receive, tx = w.power && w.transmit;
        if (int(rx) != d.rx || isRx_(d.comm) != rx) { setRx_(d.comm, rx); if (int(rx) != d.rx) log("COM%d receive %s", i + 1, rx ? "on" : "off"); d.rx = rx; }
        if (int(tx) != d.tx || isTx_(d.comm) != tx) { setTx_(d.comm, tx); if (int(tx) != d.tx) log("COM%d transmit %s", i + 1, tx ? "on" : "off"); d.tx = tx; }
        if (std::fabs(w.volume - d.vol) > 0.005) { setVol_(reinterpret_cast<void*>(d.base), float(w.volume)); d.vol = w.volume; }
        if (w.mhz < kMinMhz || w.mhz > kMaxMhz) continue;
        const double cur = getFreq_(d.comm) * 1e-6;
        if (std::fabs(w.mhz - d.mhz) > 0.0005) {              // the pilot tuned the radio
            setFreq_(d.comm, w.mhz * 1e6); d.mhz = w.mhz; d.setAt = now;
            log("COM%d tuned %.3f", i + 1, w.mhz);
        } else if (std::fabs(cur - w.mhz) > 0.004) {
            // DCS changed it: easy communication picked a station (then the cockpit follows), or its own start-up value
            const bool valid = cur >= kMinMhz && cur <= kMaxMhz;
            if (valid && now - linkT_ > kSettle && now - d.setAt > 3.0 && !retuned) {
                retuned = i + 1; tuned_ = std::floor(cur * 1000.0 + 0.5) / 1000.0; d.mhz = tuned_;
                log("DCS tuned COM%d to %.3f", i + 1, tuned_);
            } else {
                setFreq_(d.comm, w.mhz * 1e6);
            }
        }
    }
    // the microphone selects the radio that AI calls and the radio menu go out on
    const int sel = (c1.power && c1.transmit) ? 0 : ((c2.power && c2.transmit) ? 1 : 2);
    if (sel != current_) {
        current_ = sel;
        if (sel < 2) { setCurrent_(com_[sel].comm); log("transmitting on COM%d", sel + 1); }
        else { resetCurrent_(); log("no transmitter selected"); }
    }
    return retuned;
}

void RadioLink::openMenu() {
    if (linked_ && !failed_ && icom_ && current_ >= 0 && current_ < 2) ptt_(reinterpret_cast<void*>(icom_), true);
}

} // namespace da20
