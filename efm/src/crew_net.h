// The way of the shared cockpit through DCS itself. DCS connects the crew of one aircraft through the game server for the cockpits of its own two-seaters
// (cockpit::avSyncable in CockpitBase.dll). A device of ours in the cockpit (Systems/crew_net.lua) takes part in that, and crew_link.cpp gives it its packets.
// Nobody has to know an address, and it works on every server.
//
// This part of DCS is not in the official interface for mods: it may change with any update. Everything is therefore looked up by name, and compared with
// what this file expects, every time DCS starts; if something does not fit the channel stays shut and crew_link.cpp uses its own network link as before.
//
// How a mod can take part was worked out by pschiel: https://github.com/pschiel/opsdcs, Mods/aircraft/debug-mod/EFM/src/cockpit/sync_device.cpp and
// src/dcs/cockpit_classes.h (MIT License, Copyright (c) 2024-2026 pschiel; the text is in THIRD_PARTY_NOTICES.txt). This file follows it.
#pragma once
#include <cstddef>
#include <cstdint>

namespace da20 {

struct CrewChannel {
    bool (*ready)() = nullptr;                              // in multiplayer, and the device is there
    bool (*send)(const uint8_t* p, size_t n) = nullptr;     // one packet; arrives once and in order. false: too much waiting already
    size_t (*receive)(uint8_t* p, size_t max) = nullptr;    // the next packet of the other seat, 0: none
    size_t (*waiting)() = nullptr;                          // bytes DCS has not taken yet
    const char* (*state)() = nullptr;                       // for the log
    int (*master)() = nullptr;                              // DCS lets this computer move the aircraft: 1 yes, 0 no, -1 not known
};

void crewNetInit();                      // when DCS loads the DLL: makes the device class known. May be called again
void crewNetRelease();
const CrewChannel* crewNet();            // nullptr: not on this system

} // namespace da20
