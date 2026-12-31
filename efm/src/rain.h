// Is it raining on the aircraft? DCS gives an aircraft no such value, so the weather of the running mission is read: DCS notes in its log
// which mission file it has loaded (alone the .miz, as a client the copy received from the server), and that file holds the weather.
#pragma once
#include <string>

namespace da20 {

struct MissionRain {
    double strength = 0;          // 0 none .. 1 heavy
    double base = 3000;           // cloud base, metres above sea level
    std::string file, preset;     // for the log
};
// from a mission text (the "mission" file inside a .miz)
MissionRain rainFromMission(const std::string& text);
// one file out of a zip archive ("" if it cannot be had)
std::string unzipOne(const std::string& zip, const std::string& name);
// the mission DCS runs now, found through its log; modPath: folder of this mod inside Saved Games
MissionRain findRain(const std::string& modPath);
// 0..1 where the aircraft is: under the cloud base and in the lower part of the cloud, not below freezing
double rainAt(const MissionRain& m, double altitudeM, double temperatureK);

} // namespace da20
