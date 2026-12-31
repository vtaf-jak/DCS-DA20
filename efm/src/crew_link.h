// Shared cockpit: the link between the two players of one DA20 (left seat = 0, right seat = 1).
//
// DCS runs a full copy of the flight model and of the cockpit scripts on each player's computer and shares only the outside of
// the aircraft. This link carries the rest over UDP, directly between the two computers:
//   * cockpit parameters. A list (Cockpit/Scripts/Systems/da20_link_params.txt, the same file on both sides) says which ones and
//     which way: ">" left seat to right seat (everything the systems show and every switch position), "<" right to left (the right
//     seat's clicks and keys, carried out by the left seat's systems). Each side sends what changed until the other confirms it, so
//     lost packets heal and somebody who joins late gets the whole cockpit through the same path.
//   * the state of the flight model, from the player whose computer moves the aircraft (DCS picks him) to the other one, 30 times a second.
//   * stick, pedals, throttle and brakes of the player who has the controls. The C key asks DCS to let his computer move the aircraft (DCS's own
//     "request aircraft control"), and hands over the controls here at the same moment. Until DCS has followed, or if it does not, his stick goes
//     out with every picture, once as he holds it and once as the aircraft is to get it (follow.h).
//   * the attitude of the aircraft as the first computer moves it, with its clock: the other one measures with it how late DCS shows it.
// Two ways lead to the other player. The first is DCS's own connection between the crew of one aircraft (crew_net.h): it needs no address and works on every
// server, but everything goes through the server. The second is a direct one over UDP: the address in crew_link.txt, the addresses the game itself is
// connected to (one of the two is often hosting), and a broadcast on the local network. It is quicker and is taken over from the first as soon as packets
// get through it both ways; when it falls silent the first one goes on. Over UDP two copies pair up only if they are in opposite seats at the same
// spot of the map; the parameter list must be the same either way.
#pragma once
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>
#include "crew_net.h"

namespace da20 {

struct ParamApi {                                   // CockpitBase.dll (or the offline test)
    void* (*handle)(const char*) = nullptr;
    void (*setNum)(void*, double) = nullptr;
    void (*setText)(void*, const char*) = nullptr;
    bool (*getNum)(const void*, double&, bool) = nullptr;
    bool (*getText)(const void*, char*, unsigned) = nullptr;
    bool ok() const { return handle && setNum && setText && getNum && getText; }
};

struct LinkSelf {                                   // what this side knows, every step
    int seat = -1;                                  // 0 left, 1 right, -1 not known yet
    double x = 0, y = 0, z = 0, speed = 0;          // place in the DCS world (m), m/s
    bool flying = false;                            // DCS lets this computer move the aircraft
    bool sure = false;                              // ... and has said so itself (otherwise worked out from the outside parts it shows)
    // who has the controls (stick, pedals, throttle, brakes), decided by the two players with the C key and not by DCS: the seat and a
    // counter, the higher counter wins. 0 = nobody has asked yet, the one whose computer moves the aircraft has them.
    int ctlSeat = 0; uint16_t ctlVer = 0;
    bool hold = false;                                       // this player has the controls, and what he does with them:
    float in[9] = {0, 0, 0, 0, 0, 0, 0, 0, 0};               // pitch, roll, yaw, throttle, brakes; pitch, roll, yaw for the aircraft
    float roll = 0, pitch = 0;                               // attitude (rad)
};

class CrewLink {
public:
    static constexpr int kFmMax = 128;
    static constexpr uint16_t kPort = 10309;

    bool start(const std::string& modPath, const ParamApi& api);   // reads the list and crew_link.txt; false: link not possible
    void stop();                                                   // says goodbye, closes the port
    bool started() const { return started_; }
    void setChannel(const CrewChannel* c) { chan_ = c; }           // DCS's own connection, if there is one
    bool throughDcs() const { return connected_ && viaNet(); }

    // once per simulation step. fm: this side's flight model state (sent while self.flying)
    void tick(double now, const LinkSelf& self, const float* fm, int nFm);

    bool connected() const { return connected_; }
    bool everConnected() const { return ever_; }
    double sinceLast(double now) const { return ever_ ? now - lastRx_ : 1e9; }
    bool peerFlying() const { return connected_ && peerFlying_; }
    bool peerSure() const { return connected_ && peerFlying_ && peerSure_; }
    int dcsMaster() const { return chan_ && chan_->ready() ? chan_->master() : -1; }      // DCS says: this computer moves the aircraft (1), another one (0), not known (-1)
    // newest state from the other side; true once per packet
    bool takeFm(float* out, int n);
    // a throttle position set with the mouse by the player who is not flying
    void sendThrottle(double v) { ++thrSeq_; thrVal_ = float(v); }
    bool takeThrottle(double& v);
    // who has the controls as the other side knows it, and his stick while he has them
    int peerCtlSeat() const { return pCtlSeat_; }
    uint16_t peerCtlVer() const { return pCtlVer_; }
    bool takeInputs(float* out);                                   // 9 numbers as in LinkSelf::in
    // attitude of the aircraft as the other computer moves it: his clock (s), rad. One entry per packet, false: no more
    bool takeMotion(double& t, double& roll, double& pitch);
    // the game stood still (paused, or this computer was busy): nothing was heard because nobody was listening
    void stoodStill(double gap);
    bool lagHelp() const { return lagHelp_; }                      // crew_link.txt: lag_help
    const char* problem() const { return problem_; }               // "" or a short reason, for the message on screen
    bool multiplayer() const { return mp_; }
    void noteMultiplayer() { mp_ = true; }                         // (somebody else is seen in the other seat)

    void log(const char* fmt, ...);
    // offline test: lose this share of the packets sent
    double testLoss = 0.0;
    bool testDeaf = false;                                         // nothing gets through directly
    void testPeer(uint32_t ip, uint16_t port);                     // host byte order
    uint16_t port() const { return port_; }
    struct Stats { unsigned tx = 0, rx = 0, txBytes = 0, resent = 0; double rtt = 0; int pending = 0; } stats;

private:
    struct Item {
        std::string name; char type = 'n'; bool up = false;        // n number, s text, t terrain row (text, polled slowly); up = right to left
        void* h = nullptr;
        float num = 0; std::string text; bool have = false;        // newest value (own or received)
        uint32_t ver = 0, acked = 0; double sentAt = -1; uint32_t sentVer = 0;
        uint32_t rxSeq = 0; bool rxAny = false;
    };
    struct Sent { uint32_t seq = 0; double at = 0; bool acked = true; unsigned bytes = 0; std::vector<std::pair<uint16_t, uint32_t>> items; };
    struct Addr { uint32_t ip = 0; uint16_t port = 0; bool operator==(const Addr& o) const { return ip == o.ip && port == o.port; } };

    static constexpr uint32_t kNetIp = 0xffffffffu;                // Addr of the way through DCS
    bool viaNet() const { return peer_.ip == kNetIp; }
    bool netReady() const { return chan_ && chan_->ready(); }
    void onPacket(double now, const LinkSelf& self, const Addr& from, const uint8_t* p, size_t n);
    void choosePath(double now);
    unsigned inFlight() const;

    bool loadList(const std::string& path);
    void loadConfig(const std::string& path);
    bool openSocket();
    void closeSocket();
    void sendTo(const Addr& a, const uint8_t* p, size_t n);
    void receive(double now, const LinkSelf& self);
    void hello(double now, const LinkSelf& self, const Addr& a);
    void onHello(double now, const LinkSelf& self, const Addr& from, const uint8_t* p, size_t n);
    void onData(double now, const LinkSelf& self, const uint8_t* p, size_t n);
    void sendData(double now, const LinkSelf& self, const float* fm, int nFm);
    void poll(double now, const LinkSelf& self);
    void apply(Item& it);
    void refresh();
    void findPeers(double now);
    void setConnected(double now, bool on, const char* why);
    void resetSync();

    ParamApi api_;
    std::string dir_, logPath_, configFriend_;
    std::vector<Item> items_;
    std::vector<uint16_t> fast_, text_, slow_, ups_;               // polling groups
    size_t iFast_ = 0, iText_ = 0, iSlow_ = 0, iRefresh_ = 0, iSend_ = 0;
    uint32_t listHash_ = 0, token_ = 0, peerToken_ = 0;
    std::vector<Addr> candidates_;
    Addr peer_;
    intptr_t sock_ = -1;
    uint16_t port_ = 0, wantPort_ = kPort;
    bool started_ = false, connected_ = false, ever_ = false, peerFlying_ = false, peerSure_ = false, enabled_ = true, direct_ = true, upnp_ = false, always_ = false, mp_ = false;
    bool lagHelp_ = true;
    double nextHello_ = 0, nextSend_ = 0, nextFind_ = 0, lastRx_ = 0, lastTick_ = -1, lastPollT_ = 0, budget_ = 0;
    double nextLog_ = 0;
    const CrewChannel* chan_ = nullptr;
    Addr udp_;                                                     // where the direct way leads, if anything has come from there
    double udpRx_ = -1e9, udpBoth_ = -1e9, udpLost_ = -1e9;        // last packet from there; last proof that ours arrive there too; last time it failed
    double udpTook_ = -1e9, udpPause_ = 20.0; bool peerDirect_ = false;   // since when it is used; how long to wait before the next try; the other side uses it
    bool netHeard_ = false;                                        // the other player can be reached through DCS (he may have a version without it)
    double replied_[2] = {-1e9, -1e9};
    double connectedAt_ = 0, lastSend_ = -1e9, nextSock_ = 0; bool netSeen_ = false;
    double window_ = 4000; bool slim_ = false;                     // through DCS: bytes on the way at most; the flight model's state goes with every other packet
    uint32_t seq_ = 0, rxTop_ = 0; uint64_t rxBits_ = 0; bool rxAny_ = false;
    Sent ring_[256];
    float fmIn_[kFmMax]; int fmN_ = 0; bool fmNew_ = false; uint32_t fmSeq_ = 0; bool fmAny_ = false;
    uint8_t thrSeq_ = 0, thrRx_ = 0; float thrVal_ = 0, thrIn_ = 0; bool thrAny_ = false, thrNew_ = false;
    int pCtlSeat_ = 0; uint16_t pCtlVer_ = 0; float inBuf_[9] = {0, 0, 0, 0, 0, 0, 0, 0, 0}; bool inNew_ = false;
    struct Motion { double t; float roll, pitch; } motion_[32]; int moIn_ = 0, moOut_ = 0;
    const char* problem_ = "";
    int logLines_ = 0;
    unsigned rng_ = 1;
};

} // namespace da20
