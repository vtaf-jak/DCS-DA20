# How it works and how to build it

The finished mod is under [Releases](https://github.com/vtaf-jak/DCS-DA20/releases/latest). This page is for people who want to read or change the source.

**What you need the 3D model for:** `blender/build_n227.py` builds the three DCS models (`.edm`) from the purchased Blender file of
["Aircraft Diamond DA20 N227"](https://www.cgtrader.com/3d-models/aircraft/private-aircraft/aircraft-diamond-da20-n227), which is not included. To work on
the scripts or the flight model you can instead take a finished mod from the releases and replace its files with yours.
The built models in it stay the property of [dream-prints](https://www.cgtrader.com/designers/dream-prints): use them only inside this mod.

## What's simulated

**Flight model** (C++ EFM, `efm/`)
- Strip-theory aerodynamics: 16 wing strips, tail and fin strips, each with its own angle of attack. This covers induced drag, ground effect, tail downwash lag, stall with random wing drop, and flap and aileron effects per strip.
- Propeller modelled blade by blade, including tip loss and the swirl that hits the tail. This gives P-factor and slipstream yaw, so you need right rudder in the climb.
- Engine: intake-manifold pressure from throttle and rpm, fuel–air ratio and mixture, priming and a wet manifold (flooding), magnetos with impulse coupling, starter torque, and CHT, oil temperature, EGT and oil pressure from a heat model.
- 12 V system with a 40 A alternator: battery charge, bus voltage sag while cranking, and circuit breakers.
- Failures (Mission Editor failures tab): engine failure, rough running, left/right magneto, engine and electric fuel pumps, alternator, flap motor, trim runaway, blocked pitot or static port, AHRS and ADC.
- Propeller strike: if the blades touch anything they bend. Thrust drops by up to about 60 %, the airframe shakes and the tachometer and engine gauges flutter until the aircraft is repaired.
- Structure: strain, flutter, jammed or torn flaps, wings that break (see the manual: *Breaking it*).
- IAS includes the AFM position error. Altimeter and standby use the barometric setting.

**Checked against the AFM** (test harness in `efm/test`)
| | Model | AFM |
|---|---|---|
| Static rpm | 2415 | 2350–2450 |
| Cruise TAS, 2000 ft at 2794 rpm | 128 kt at 84 % | 128–130 kt, 80–87 % |
| Climb, 750 kg | 819 fpm | 830 fpm |
| Glide ratio | 11.6 | 11 |
| Stall KIAS clean / T/O / LDG | 42 / 40 / 34 | 42 / 40 / 34 |
| Roll rate at 100 KCAS | 86 °/s | – |
| Dutch roll / short period | well damped | – |

Takeoff roll comes out a bit short in the harness (about 610 ft against 1000 ft in the AFM). DCS wheel friction adds some of that back. Please report what you see in game.

**Cockpit**
- 148 clickable controls, laid out as on a real DA20-C1 G500 panel: rocker switches on the bottom strip (EPU, pitot, landing, taxi, position, strobe, map, fuel prime, GEN/BAT, avionics master, fuel pump), instrument-light dimmer, ignition key, flap selector, trim rocker on the left stick, red fuel shut-off handle, console sliders (cabin heat, air distribution, alternate air), throttle and mixture, parking brake, canopy, 27 working circuit breakers, every G500 key and knob, GNS 430W controls, GMA 340, SL40, GTX 330.
- **G500 PFD:** attitude, speed tape with trend, V-speeds and V-speed colours, altitude tape with alerter and minimums, vertical speed, HSI with course needle, bearing pointer and heading bug, glide slope or glide path, slip, temperature, wind, clock and timer, failure flags.
- **G500 MFD:** two navigation maps with ground colours, airspace, airways, towns, roads, rivers and taxiways, terrain proximity, setup, system status, flight plan and waypoint pages. Position, ground speed and track come from the GNS 430W: with it switched off the map says "NO GPS POSITION".
- **GNS 430W:** all page groups of the real unit: navigation, map with coast, roads and towns, terrain with alerts, satellite status, vertical navigation, waypoints, flight plans, ILS / RNAV / VOR / NDB approaches with DME arcs, procedure turns and holding patterns, departures, arrivals, nearest pages, calculators, checklists, timers and setup (see the manual: *GNS 430W* above).
- **GMA 340, GNS 430W COM, SL40:** real DCS radios. Two receivers, one transmitter.
- Standby attitude indicator like the one on the reference aircraft (Mid-Continent 4300): pitch marks to 20 degrees, bank marks at 10, 20, 30, 45, 60 and 90 degrees, slip ball. The tip of the yellow triangle is the reference, as on the G500. The mouse wheel over the black tab at the bottom centre moves the triangle up and down by 4 degrees. The red flag is there whenever its motor has no power. It has the small errors of the real one in turns and on take-off, and after a power loss it stays usable for four to five minutes.
- Magnetic compass with the errors of a real one: it turns ahead or lags near south and north, and swings when the aircraft speeds up or slows down on east and west.
- Engine instruments with the reference aircraft's dials. Without power the needles rest below the scale.
- Steering on the ground is by differential braking, as on the real aircraft: the nose wheel castors freely (60 degrees each way). Bind *Toe brake LEFT / RIGHT* if you have toe brakes. Until you use them, the last part of the rudder travel brakes the wheel on that side below 25 kt.
- Ignition key in the lock: it turns to OFF, R, L, BOTH and START (and is pushed in for START). Strip rockers are on when their upper half is pressed. The leather boots move with the sticks.
- Cabin sides with a grey-brown fabric lining and a black net map pouch on each side (`blender/n227_sides.py`, textures: `tools/gen_sides_texture.py`).
- Canopy levers: locked, the red lever inside lies forward on the sill and the handle outside lies flat, pointing aft; unlocked, the lever stands up and the handle hangs down. They move before the canopy opens and after it has closed.
- Standby airspeed and altimeter, panel compass with deviation card; tachometer; eight 2-inch engine gauges (EGT, CHT, fuel pressure, fuel quantity, oil temperature, oil pressure, volts, amps); GEN / CANOPY / START / LOW FUEL lamps; trim position LEDs; flap position lights; hour meter, counter in the rpm gauge and clock.
- Night lighting: backlit gauges and keys, overhead panel lamps, map light (see the manual: *Flying at night*).
- Engine sounds inside and outside, from recordings of a light single (public domain, see `tools/engine_rec/SOURCE.txt`) pitched to the DA20's rpm. Other cockpit sounds: propeller and airflow, starter, pneumatic stall horn, flap and trim motors, fuel pump, avionics fan, gyro, ground roll and switch clicks.

## Known limitations
- The engine recordings are of a small Cessna, not of a DA20: no freely usable DA20 recording was found.
- The radio link uses DCS's own radio devices through functions of `CockpitBase.dll`. If a DCS update changes them, the link switches itself off and the cockpit keeps working (see the manual).
- GNS 430W procedures and airspace are made up (see the manual: *GNS 430W*).
- The AI flies it with DCS's simple built-in model (`SFM_Data` in `DA20-C1.lua`), without this mod's DLL. So a bot has no lights. Its propeller is a separate one in the model, turned by DCS (argument 407).

## Building
- Flight model: `cd efm && make dll` (MinGW-w64) or `build_msvc.bat` (Visual Studio x64). `make test` runs the AFM checks, `make crewtest` the two-player link (needs liblua5.1-0-dev).
- Textures, cockpit layout, clickable data: `python tools/cockpit_spec.py`, then `python tools/gen_textures.py` (needs `pycairo`). Letters and map symbols of the G500: `python tools/gen_g500_fonts.py`.
- Sounds: `python tools/gen_sounds.py`, engine: `python tools/gen_engine_sounds.py` (need `numpy`, `scipy`, `soundfile` and `ffmpeg`).
- Checklist pages: `python tools/gen_kneeboard.py` (needs `playwright` and Chrome).

Not affiliated with or endorsed by Diamond Aircraft, Garmin, Continental or Eagle Dynamics. The panel has no manufacturer logos. For simulation use only, not for real-world flight training.

### Panel artwork (N227 cockpit)
All lettering is vector art, so it can be drawn again at any size:

| Script (`tools/`) | Texture | What it holds |
|---|---|---|
| `gen_n227_panel.py` | `n227_paint`, `n227_paint_nm` | grey panel paint: one smooth colour with soft contact shadows, and the shallow skin of sprayed paint |
| | `n227_plates_a`, `n227_plates_b` | switch strip, breaker panel, placards and CO card (15 to 17 px per mm) |
| `gen_key_labels.py` | `da20_keys` | radio stack, breaker ratings, flap selector and console lettering (40 px per mm; texts in `blender/n227_labels.py`) |
| `gen_flight_dials.py` | `da20_flight`, `da20_hobbs` | airspeed, altimeter, rpm and the magnetic compass card; wheels of the hour meter and of the counter in the rpm gauge |
| `gen_dials.py` | `da20_dials` | the eight engine instruments |
| `gen_textures.py --bezels-only` | `da20_bezels` | G500 faceplate and keys |

Run `blender/BUILD_MODELS.bat` afterwards if positions or `key_cells.json` changed.

### G500 speed and altitude readouts
Each figure is a drum: the last one turns all the time, the ones to its left turn on by one digit while the one before passes from its
last figure to 0 (hundreds of feet between 80 and 00). `tapes()` in `Systems/g500.lua` gives the positions, `digit_strip()` in
`Indicators/PFD/page.lua` draws them. Below sea level the drums run the other way with a minus sign.

### Two seats
Seat keys: `1` left, `2` right, `C` takes the controls (whoever pressed `C` last has them). Both players need the same mod files.

DCS moves the aircraft for both players and shows its outside; the official interface for mods has nothing for sharing the cockpit. The mod has its own
link between the two computers (`efm/src/crew_link.cpp`, `Cockpit/Scripts/Systems/da20_link.lua`), and two ways for its packets:
- **Through DCS** (`efm/src/crew_net.cpp`): DCS's own two-seaters share their cockpits with `cockpit::avSyncable` in `CockpitBase.dll`, over the connection
  to the game server. The device `CREW_NET` (class `DA20::avCrewNet`, made by the DLL) takes part in that as pschiel's opsdcs shows it. No address, any
  server, nothing gets lost; about 3.5 kB a second each way. The functions are looked up by name and the class is compared with what is expected at every
  start; if anything differs, `DA20_link.log` and `dcs.log` (DA20.CREW) say so and only the direct way is left. `Cockpit/Scripts/link_config.lua` leaves
  the device out. `make dcstest` runs the real DLL in a stand-in for DCS (Wine).
- **Directly** (UDP): as described under *Finding each other*. Taken as soon as it works both ways, because it is quicker; when it falls silent the way through DCS goes on.

How it works:
- The systems (electrics, G500, GNS 430W, radios, transponder, ELT ...) run on the left seat's computer. The right seat sees the same
  screens, lights and switch positions; its clicks and keys are carried out by the left seat's systems. A late joiner gets everything.
- `C` is DCS's own `iCommandNetCrewRequestControl`: DCS lets the computer of whoever pressed it move the aircraft (position, speed and attitude go over; the
  rest is there already through the link). `is_fm_master` of `cockpit::avSyncable` tells the DLL whose turn it is. The mod hands over the controls at the
  same moment, so the new pilot flies through the link until DCS has followed, and goes on like that if it does not. Who may take the aircraft:
  `NetCrewControlPriority` in `DA20-C1.lua` (Mission Editor option). `DA20_DCS_HANDOVER = false` in `link_config.lua`: as in version 1.0.
  DCS shows the right seat the outside parts of the left seat's aircraft whoever flies, so they say nothing about who moves it.
- The computer that only watches gets speeds and attitudes from DCS that do not fit together, so it does not work out airspeed, vertical speed, ball, stall horn
  and the forces on compass and horizon itself but takes them from the one that flies (`airOf` in `dcs_api.cpp`). Each seat moves its own needles from them.
- DCS deletes the crew device through its table and with its own C library: see `dcsAlloc` in `crew_net.cpp` (version 1.0 made DCS close when a mission ended).
- Engine, fuel, flaps and trim are calculated on the computer that moves the aircraft (at first the left seat's). Stick, pedals,
  throttle and brakes come from whoever has the controls, over the link if need be. After a handover the throttle stays where it was
  until the new pilot moves his own lever.
- If the link drops, the left seat carries on alone; the right seat keeps the last picture for 30 s and catches up when it is back.
- After a pause of the game the controls stay with whoever had them.
- The player whose computer does not move the aircraft sees it through DCS's network code, which follows the true
  movement like a mass on a soft spring: about 0.35 s behind the stick, and swinging past the end (measured from a video). `FollowInverse` in
  `efm/src/follow.cpp` therefore passes his stick to the aircraft through the inverse of that filter: what he sees then follows his stick after about
  0.15 s in the simulation, and a steady stick is passed on as it is. The other player sees his stick as he holds it, and the aircraft moving a little more
  briskly. DCS's filter is measured in flight (`FollowMeter`, separately below and above 180 km/h, where DCS changes its setting) and kept in
  `DA20_follow.txt`; `DA20_lag.csv` records the first three minutes of every flight through the link. `lag_help = no` in `crew_link.txt` switches it off.
  This is only needed while somebody flies through the link. Both horizons in the right seat follow the picture outside.
- DCS also hands the left pilot's stick to the right seat's flight model, 20 times a second. While the link is up this is taken back
  (`otherStick()` in `dcs_api.cpp`); otherwise the right pilot's stick jumps to the other one's position whenever he holds it still.
- Finding each other (directly): same home network, or one of the two hosts the session. Settings (friend's address, VPN, opening the port on the
  router): `crew_link.txt`. The router is left alone unless `router = yes` is set there.
- `DA20_link.log` in the mod folder says what the link does (addresses are shortened).
- Sharing the engine/flight state and the switches is tested with two simulated players (`make crewtest`), not by every combination in DCS.

### Weight
DCS takes the mass of an external flight model from `M_empty` (535 kg) and expects the rest from the DLL: `ed_fm_change_mass` in
`efm/src/dcs_api.cpp` adds the fuel (up to 24.5 US gal, 0.5 of it unusable) and the pilot, passenger and baggage of the Mission Editor (at least 80 kg on the right
once a second player is on board). After every stop `DA20_ground.log` has the mass DCS uses and the one it should be.

### Offline tests
`make test` (flight model against the manual, systems, breakers, radios, the compensation for the right seat), `make crewtest` (two players), `lua5.1 tools/lua_smoke.lua
mod/DA20-C1` (scripts), `lua5.1 tools/gns_test.lua mod/DA20-C1 <map> <folder with its Beacons.lua>` (GNS 430W: every kind of approach is flown), `lua5.1 tools/g500_test.lua` with the
same arguments (G500: every page, then random keys), `lua5.1 tools/instr_test.lua mod/DA20-C1` (transponder, SL40, audio panel, ELT, standby instruments, hour meter)
and `efm/test/soak.cpp` (random operation of every control for as long as wanted). `python tools/page_render.py` draws what the displays show in a test.

### Hour meter
Engine hours are kept in `DA20_hours.txt` in the mod folder, saved every 36 s of engine time: the first number is the hour meter on the panel,
the second one the counter in the rpm gauge, which runs with the engine speed (one hour at 2400 rpm). Change a number to set its counter, delete
the file to start from zero. In a shared cockpit the left seat's file counts.

### Station identification
NAV1 on the audio panel plays the Morse code of the VOR or ILS on the GNS 430W's active VLOC frequency (volume: VLOC volume knob; pushing it switches the identification on and off). The GNS 430W only writes *ID* beside VLOC while the identification is on; it does not spell out the station, as in the real unit.
`tools/gen_morse.py` makes the letters.

### BAT, GEN and the warning lights
BAT and GEN are two separate rockers. With BAT off, a running generator keeps feeding the aircraft; switched off, it cannot come back without the battery, because its field starts from the bus. Pressing the front of a warning light unit (GEN | CANOPY, START | EPU) tests its lamps, as in the real DA20-C1; the test is fed from the FUEL PRESS / OIL PRESS breaker.

### Standby horizon
The gyro has an error of its own (`Systems/stby.lua`): it hangs over when stopped and erects itself towards the apparent vertical at 5 degrees a
minute, faster in the first two minutes. That gives the errors of the maker's manual: up to 3 degrees after a standard rate half turn. PULL TO CAGE
levels it to the panel at once, so pull it in level flight or on the ground. The knob is only pulled: on the Mid-Continent 4300 the aircraft symbol has
an adjuster of its own at the bottom centre (in the DA20 a black cover stands over it; here the mouse wheel over that tab turns it). The compass errors are worked out in the same file, from the real dip of the place.

### Bending wings
`wing_flex()` in `blender/build_n227.py` cuts the outer wings off the fuselage mesh and bends them with bones (argument 452, set by
`Aircraft::step`): about 9 cm at the tips at 1 g, 40 cm at full bend. `WING_FLEX = False` brings the stiff wings back.

### Breaking parts and the wreck
`wing_break()` in `blender/build_n227.py` splits the outer wings (arguments 453 / 454: 0 whole, up to 1 while the piece falls away) and hides torn
flaps (455 / 456). `build_wreck()` makes the wreck; `WRECK_Z` there moves it up or down if it does not lie on the ground.
`make test` checks the limits (structtest), `soak ... auto` the automatic start.

### Map data of the GNS 430W and the G500
`tools/gen_navdata.py` makes `Cockpit/Scripts/Systems/navdata/<map>.lua` from GSHHG (coast, lakes), Natural Earth (rivers, roads, railways, borders,
cities), X-Plane's navigation data (intersections, airways, runway surfaces) and VAT-Spy (control centres); licences in `THIRD_PARTY_NOTICES.txt`.
