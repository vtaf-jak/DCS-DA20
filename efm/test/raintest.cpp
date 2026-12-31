// The weather reader: raintest <folder that stands for the mod inside a Saved Games tree>   prints what it found
#include "../src/rain.h"
#include <cstdio>
int main(int, char** v) {
    const da20::MissionRain r = da20::findRain(v[1]);
    std::printf("%s|%s|%.2f|%.0f|%.2f|%.2f|%.2f\n", r.file.c_str(), r.preset.c_str(), r.strength, r.base, da20::rainAt(r, 300, 288), da20::rainAt(r, r.base + 1000, 288), da20::rainAt(r, 300, 268));
}
