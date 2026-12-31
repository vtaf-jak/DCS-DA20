// Taxiways for the airport picture of the G500 (SafeTaxi), read from the airfield's own file of the installed DCS map
// (<map>/AirfieldsTaxiways/<name>.rn4, "roadnet" in DCS's airfield list). Nothing of the map is kept in the mod.
#pragma once
#include <string>
#include <vector>

namespace da20 {
// The ways of an airfield as text: "x,z|width:dx,dz,dx,dz ...;width:..." - the first pair is the origin in DCS metres, then every way with its
// width and its points (metres from the origin, x north, z east). Empty when the file cannot be read.
std::string readTaxiways(const std::vector<std::string>& candidates);

// Asks for a file in the background: request() at any time, done() once with the answer.
class TaxiReader {
public:
    ~TaxiReader();
    void request(const std::vector<std::string>& candidates);
    bool done(std::string& text);
    bool busy() const;
private:
    struct Job;
    Job* job_ = nullptr;
};
}
