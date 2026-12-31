# DA20-C1 Eclipse for DCS World: manual

Installation, two players and credits: `README.txt`. Everything here is for the simulator only, **not for real flying**.

## 1. Flying it

### Normal start (cold & dark)
1. Fuel shutoff valve OPEN (red handle on the centre console)
2. Mixture FULL RICH, throttle about ¼ inch open (about 10 %)
3. MASTER: BAT on, check the ANN lights, then GEN on
4. FUEL PUMP on, FUEL PRIME on for 3–5 s with the throttle full open, then throttle back to about ¼ inch (warm engine: 1–3 s of prime, throttle ½–1 inch)
5. Canopy closed, beacon/strobe on
6. Ignition key → START (`Home`, hold). The key returns to BOTH when you release it, or by itself once the engine runs.
7. FUEL PRIME off. Check oil pressure (10 psi or more). Warm up at 1000–1200 rpm.
8. AVIONICS master on. The G500 boots in about 7 s. Leave the aircraft still while the AHRS aligns (about 45 s). The ADC is ready after about 11 s.

### Numbers (AFM, 730 kg)
| | KIAS |
|---|---|
| Rotate (shortest run: lift off at 52) | 44 |
| Best climb Vy (flaps T/O) | 68 |
| Best glide | 73 |
| Approach (flaps LDG) | 55–60 |
| Va | 106 |
| Vfe T/O / LDG | 100 / 78 |
| Vne | 164 |
| Stall clean / T/O / LDG | 42 / 40 / 34 |

Cruise at 2000 ft with full throttle (about 2800 rpm) gives about 128 KTAS. Fuel is 24 US gal usable at about 6 gal/h at cruise. Lean by EGT above 3000 ft.

### Training missions
Eleven lessons on the free Caucasus map, in DCS's main menu under **INSTANT ACTION → DA20-C1** (map: Caucasus). 

| Lesson | Start | Minutes |
|---|---|---|
| Cold start and taxi, run-up | Batumi, cold and dark | 10 |
| Take-off, traffic pattern, landing | Senaki, runway | 8 |
| Steep turn, slow flight, stalls, spin | 5500 ft near Senaki | 12 |
| Engine failure after take-off (at a different height every time) | Senaki, runway | 4 |
| Landing without engine | 3500 ft near Senaki | 7 |
| Flying to a VOR (Kutaisi 113.60 KT) | 2500 ft, 13 NM out | 12 |
| ILS 13 into Batumi (110.30 ILU) | 2500 ft over the sea, 12 NM out | 10 |
| Landing with a crosswind (10 kt from the side) | Senaki, runway | 8 |
| Traffic pattern at night, full moon | Kutaisi, runway | 9 |
| ILS 13 into Batumi in cloud and rain | 2500 ft, 12 NM out | 10 |
| The G500 fails: standby instruments, turns, descent, landing | 2500 ft, 12 miles west of Senaki | 10 |

Every step is written on the screen (there is no voice), the control to use is highlighted, and speed, height, bank and approach path are corrected while you fly. All but the first end with points; the landing counts sink rate, centre line, touchdown point, heading and speed. Radio menu (`RAlt+\`) → *F10 Other*: show the instruction again, skip a step.

### Automatic start and shutdown
`LWin+Home` starts the aircraft from cold: the switches, levers and the key move one after another, as in the checklist, in about 75 seconds. `LWin+End` shuts it down. Pressing either key again stops it where it is. The parking brake is set and the canopy closed first; on the way it waits for the engine and the oil pressure, and tells you if something is in the way.

### Quick views
Hold a key: `3` G500, `4` GNS 430W, `5` engine gauges, `6` radio stack. More with `LWin+Num`: 1 switches, 4 and 6 left and right, 5 whole panel, 8 up, 9 breakers.

### Weights
In the Mission Editor, on the aircraft's *additional properties* tab: pilot (80 kg), passenger (0) and baggage (0 to 20 kg, behind the seats). They change the mass and the balance. When a second player gets in, the right seat weighs at least 80 kg. Above 800 kg a message says how much too heavy the aircraft is: it still flies, but climbs worse and breaks sooner.

### Default keys (all can be rebound under *Options → Controls → DA20-C1*)
| Key | Action |
|---|---|
| `Home` (hold) / `RShift+Home` / `End` | Ignition START / BOTH / OFF |
| `PgUp` / `PgDn` | Throttle |
| `LAlt+PgUp` / `LAlt+PgDn` | Mixture richer / leaner (`+LShift` = full rich / cut-off) |
| `RShift+L` | Master (BAT+GEN) |
| `RShift+A` | Avionics master |
| `F` / `LShift+F` | Flaps one step down / up (CRUISE → T/O → LDG) |
| `RCtrl+;` / `RCtrl+.` | Electric trim nose down / up |
| `W` / `LCtrl+W` / `LAlt+W` | Brakes both / left / right (differential braking steers on the ground: the nosewheel castors freely) |
| `LCtrl+P` | Parking brake |
| `LCtrl+C` | Canopy |
| `RShift+=` / `RShift+-` | Baro setting |
| `RCtrl+L`, `RAlt+L`, `LCtrl+L`, `RCtrl+RShift+L` | Nav, strobe, landing, taxi lights |
| (no default key) | Map light, instrument lights brighter / dimmer |
| `RAlt+\` | Push to talk: opens the radio menu on the selected COM radio |

Axes: pitch, roll, rudder, throttle, **mixture**, **left/right toe brakes** (or one combined brake axis). If braking is stuck on with toe-brake pedals, tick *Invert* for the brake axes.

**Steering:** like the real DA20, the nosewheel is a free castor. Use differential brakes plus rudder at low speed, and rudder alone above about 20 kt.

### Talking to ATC
1. Avionics master on. Tune the tower on the GNS 430W COM window (COM1) or the SL40 (COM2) and make it the active frequency. The GNS lists each airfield's frequencies on its *WPT 3* page: cursor on one, ENT, and it is in standby.
2. On the GMA 340 press **COM1 MIC** or **COM2 MIC**: that radio transmits. **COM1** / **COM2** choose what you hear, and both can be on together.
3. `RAlt+\` opens the radio menu, F5 = ATC.

With *Easy Communication* on, DCS tunes the radio for you and the box shows the frequency it picked. Beslan, Lochini, Mozdok, Tbilisi Military and Vaziani use 137–141 MHz in DCS, above the band of these radios (118–136.975 MHz).

### GNS 430W
Rebuilt after the Pilot's Guide of the real unit (190-00356-00). Its pages, menus and knobs work as described there, so the guide can be used as the manual. The essentials:
- **Knobs:** large right knob = page group (NAV, WPT, AUX, NRST), small right knob = page. Click the small one for the cursor: then the large knob picks a field and the small one changes it. ENT accepts, CLR goes back (held 2 s: Default NAV page), MENU shows what the page can do.
- **After power-on** press ENT twice (data bases, self-test). A position takes about 40 seconds.
- **Typing a waypoint:** turn the small knob, large knob for the next letter. Only letters that lead to a known waypoint come up and the rest fills itself in. Airports, VORs, NDBs, about 300 to 500 real intersections on each map, your own waypoints and those of the mission are known.
- **FPL:** plan, with the small knob the catalog (19 plans). A typed waypoint goes in before the line with the cursor, CLR removes one, Direct-To twice on a line flies that leg.
- **PROC:** approach, arrival, departure. *Load* puts it into the plan, *Activate* flies it. ILS frequencies go to VLOC standby: press the VLOC flip-flop. The CDI goes to VLOC by itself once established. At the missed approach point the unit shows SUSP: OBS goes on to the missed approach and its holding pattern.
- **Prompts** at the lower right say what comes next: `RT TO 213 10 S`, `NEXT DTK 303`, `HOLD DIRECT`, `ARRIVING WPT`.
- **Map:** click the small knob for the pointer (ENT: look at what lies under it, or make a user waypoint), CLR takes things off step by step, MENU has the map setup and a distance measure.
- **Radios:** COM flip-flop held 2 s = 121.500. Push the COM volume knob = squelch off, the VLOC volume knob = Morse identification on/off (ID). Small left knob held 2 s = COM presets.
- **Kept between flights** in `DA20_flightplans.txt` in the mod folder: flight plans and user waypoints (for each map), settings, checklists, reminders.

DCS has no published procedures and no airspace. Approaches, departures and arrivals are worked out from DCS's runways, beacons, the real intersections and the ground. Class C and D zones are drawn around the larger airfields, and centres have real names but only the emergency frequency. **Not for real navigation.** On maps other than Caucasus, Persian Gulf and Syria the map page shows no coast, roads or intersections. Left out: crossfill to a second unit, satellite weather and the lightning detector, which this aircraft does not have.

### G500
Rebuilt after the Pilot's Guide of the real unit (190-00601-02 Rev. N, software 7) and a photo of a real DA20-C1. The guide can be used as the manual. The essentials:
- **Left display (PFD):** HDG, CRS, ALT, V/S and BARO choose what the knob turns (a window beside the compass shows it); pressing the knob sets the bug to the present heading, course or altitude. Soft key *CDI* changes between GPS and VOR/LOC, *PFD* opens bearing pointer and clock/timer.
- **Altitude alerter:** from 1000 ft before the chosen altitude its box shows black on cyan, from 200 ft cyan on black, and leaving it again it turns yellow with a tone.
- **Minimums:** right display, FLIGHT PLAN page, cursor on MINIMUMS. The PFD shows BARO MIN near it and says "Minimums, minimums".
- **Right display (MFD):** large right knob = page group (MAP, AUX, FPL), small right knob = page, click = cursor, ENT, CLR, MENU as on the GNS. RNG keys change the map range.
- **Map:** *DCLTR* takes details off in three steps, *MAP* has topography and terrain colours, MENU has the map setup (orientation, airspace, airways, towns ...) and a distance measure; click the small knob for the pointer. At ranges of 1.5 NM and less the taxiways and aprons of the airfield appear.
- **Alerts:** the key ALERTS flashes as ADVISORY when something new is there (GPS lost, heading lost ...).
- **Failures:** without the ADC the tapes get a red X, without the AHRS the attitude does, and the compass follows the GPS track.

Left out, because DCS gives the cockpit no data for it: other aircraft (the button and light TRAFFIC on the panel have no function), obstacles, charts, satellite weather, synthetic vision.

### Radios, transponder, audio panel
- **GTX 330:** GND on the ground and ALT in the air come by themselves (a mode key overrides that). FUNC goes through pressure altitude, flight time, altitude monitor, OAT/density altitude, count up, count down, contrast, display and ADS-B; START/STOP, CRSR and CLR work on the page shown. VFR sets 7000, pressed again the old code. A wrong digit: CLR.
- **SL40:** `119.80   s121.50` = active and standby. *MON* also listens to the standby; since DCS gives this radio one receiver only, it hears the standby while the microphone is on COM1. *RCL*: large knob = list (last used, memory, weather), small knob = entry, flip-flop puts it into the standby, RCL again leaves. *MEM* stores the standby. *EC* = 121.50. MON held for 3 s: system functions. Click the volume knob: squelch off.
- **GMA 340:** the light of a MIC key blinks while transmitting. *COM 1/2* splits the radios: left seat COM1, right seat COM2. *PILOT* cuts the right seat off from the radios, *CREW* lets both hear them. The left knob turned fully left switches the panel off: the left headset is then on COM1 directly, without alerts and markers. A key binding swaps COM1 and COM2.
- A microphone key held for 35 seconds counts as stuck: the radio stops transmitting and says so.

### Breaking it
- **Too many g:** cracks can be heard from the limit of the manual on (+4.4 / -2.2 g), and every overload weakens the wings. Past about 6.6 g (less when weakened or heavy) an outer wing breaks off.
- **Too fast:** above the red line (164 kt) the airframe starts to flutter, and well above it something breaks within seconds.
- **Flaps out too fast:** a good deal above 100 / 78 kt the drive jams and its breaker pops; much faster, a flap tears off.
- A broken wing does not leak fuel: the only tank is in the fuselage, behind the seats.
- A repair (radio menu, ground crew) makes it whole again. After a crash the wreck is a DA20, not DCS's usual one.

### Stutters
When the game falls behind, `DA20_perf.log` in the mod folder gets a line for each half second: how long the game stood still, and how many milliseconds the flight model and each cockpit script took in it. If their numbers are small, the time went into DCS itself. The G500's map asks DCS for every piece of ground only once and holds back while the game catches up.

### ELT
The yellow box on the baggage floor behind the right seat, armed at the start. Lean back and look over the right shoulder to see it. ARM: a crash sets it off. ON: starts it at once. While it is active its red light flashes, it gives nine beeps about every 50 seconds, and its swept tone can be heard on 121.500. OFF: silences and resets it. From OFF to ARM it tests itself: one second of tone, then one flash with one beep.

### Flying at night
- **INST LT** knob: gauge faces, needles, compass, radio and G500 key lettering, and the two panel lamps of the overhead light module behind your head. It is off by day; a mission that starts after dark begins with it turned up.
- **MAP** switch: the map light in the same module, on the pilot's lap.
- DME: none, as the aircraft has no DME receiver. Use the GPS distance (GNS 430W, or the top line of the PFD). The DME key of the GMA 340 only lights up. DME arcs of the approaches are flown by GPS.
- G500 brightness: `RCtrl+RShift+=` brighter, `RCtrl+RShift+-` darker, `RCtrl+RShift+0` back to AUTO. On the unit itself: right display, AUX group, SYSTEM SETUP page, DISPLAY BRIGHTNESS (press the small right knob for the cursor and turn the small knob on LEVEL; MODE goes back to AUTO).
- Rain: drops run over the canopy when *Options > System > Rain droplets* is on, and drum on it below the cloud base. The sound follows the weather of the mission file (rain cloud presets or precipitation); what was found is written to `DA20_rain.log`.
- The G500 (brightness AUTO), the radio displays and the indicator lights dim by themselves after dark, following the sun at your position.
- Too bright or too dark? Change the numbers in `Cockpit\Scripts\lighting_config.lua` and restart the mission.

### Checklist on the kneeboard
Seven pages (`Cockpit\Scripts\KNEEBOARD\pages`): four normal, two emergency, one with speeds and limits. `K` (hold) glances at the kneeboard, `RShift+K` keeps it open, `[` and `]` turn the pages; these are DCS's own default keys. The checklist pages come after DCS's map page. Your own pages can still go into `Saved Games\DCS\Kneeboard\DA20-C1`.

### Circuit breakers
Left click pulls, right click pushes in; a white band shows on a pulled one. All 27 work:

| Breaker | Pulled |
|---|---|
| BATTERY | Battery off the bus. A running generator carries on alone, but cannot be restarted without the battery |
| GEN, GEN CONTROL | Generator off line, GEN light on |
| MASTER, MASTER CONTROL (avionics) | All avionics off |
| PFD, ADC, AHRS | Both G500 screens / air data flagged (and no altitude on the transponder) / attitude and heading flagged, 45 s to align again |
| AH | Standby horizon runs down, flag |
| COM 1, GPS/NAV 1, COM 2, ATC, ICS | GNS 430W radio / GNS 430W / SL40 / GTX 330 / GMA 340 |
| TAS, EQUIP COOLING | Traffic system off (nothing to see, it has no function) / avionics fan stops |
| CHT AMP, FUEL PRESS OIL PRESS, EGT OIL TEMP, FUEL QTY | Those gauges drop to zero |
| START, FLAPS, TRIM, FUEL PUMP | Starter / flaps and their lights / trim / both pump speeds |
| LANDING, TAXI/MAP ACL, INST LT NAV LT | Landing light / taxi, map and strobe lights / instrument and position lights |

AUTOPILOT, PITOT and TURN & SLIP are blanking plugs, as in the real aircraft.

## 2. What is simulated

**Flight model**
- Strip-theory aerodynamics: 16 wing strips, tail and fin strips, each with its own angle of attack. This covers induced drag, ground effect, tail downwash lag, stall with random wing drop, and flap and aileron effects per strip.
- Propeller modelled blade by blade, including tip loss and the swirl that hits the tail. This gives P-factor and slipstream yaw, so you need right rudder in the climb.
- Engine: intake-manifold pressure from throttle and rpm, fuel–air ratio and mixture, priming and a wet manifold (flooding), magnetos with impulse coupling, starter torque, and CHT, oil temperature, EGT and oil pressure from a heat model.
- 12 V system with a 40 A alternator: battery charge, bus voltage sag while cranking, and circuit breakers.
- Failures (Mission Editor failures tab): engine failure, rough running, left/right magneto, engine and electric fuel pumps, alternator, flap motor, trim runaway, blocked pitot or static port, AHRS and ADC.
- Propeller strike: if the blades touch anything they bend. Thrust drops by up to about 60 %, the airframe shakes and the tachometer and engine gauges flutter until the aircraft is repaired.
- Structure: strain, flutter, jammed or torn flaps, wings that break (see *Breaking it*).
- IAS includes the AFM position error. Altimeter and standby use the barometric setting.

**Checked against the AFM**
| | Model | AFM |
|---|---|---|
| Static rpm | 2415 | 2350–2450 |
| Cruise TAS, 2000 ft at 2794 rpm | 128 kt at 84 % | 128–130 kt, 80–87 % |
| Climb, 750 kg | 819 fpm | 830 fpm |
| Glide ratio | 11.6 | 11 |
| Stall KIAS clean / T/O / LDG | 42 / 40 / 34 | 42 / 40 / 34 |
| Roll rate at 100 KCAS | 86 °/s | – |
| Dutch roll / short period | well damped | – |

The take-off roll comes out short in the test program (about 610 ft against 1000 ft in the AFM); the wheel friction of DCS adds some of that back.

**Cockpit**
- 148 clickable controls, laid out as on a real DA20-C1 G500 panel: rocker switches on the bottom strip (EPU, pitot, landing, taxi, position, strobe, map, fuel prime, GEN/BAT, avionics master, fuel pump), instrument-light dimmer, ignition key, flap selector, trim rocker on the left stick, red fuel shut-off handle, console sliders (cabin heat, air distribution, alternate air), throttle and mixture, parking brake, canopy, 27 working circuit breakers, every G500 key and knob, GNS 430W controls, GMA 340, SL40, GTX 330.
- **G500 PFD:** attitude, speed tape with trend, V-speeds and V-speed colours, altitude tape with alerter and minimums, vertical speed, HSI with course needle, bearing pointer and heading bug, glide slope or glide path, slip, temperature, wind, clock and timer, failure flags.
- **G500 MFD:** two navigation maps with ground colours, airspace, airways, towns, roads, rivers and taxiways, terrain proximity, setup, system status, flight plan and waypoint pages. Position, ground speed and track come from the GNS 430W: with it switched off the map says "NO GPS POSITION".
- **GNS 430W:** all page groups of the real unit: navigation, map with coast, roads and towns, terrain with alerts, satellite status, vertical navigation, waypoints, flight plans, ILS / RNAV / VOR / NDB approaches with DME arcs, procedure turns and holding patterns, departures, arrivals, nearest pages, calculators, checklists, timers and setup (see *GNS 430W* above).
- **GMA 340, GNS 430W COM, SL40:** real DCS radios. Two receivers, one transmitter.
- Standby attitude indicator: pitch marks to 20 degrees, bank marks at 10, 20, 30, 45, 60 and 90 degrees, slip ball. The tip of the yellow triangle is the reference, as on the G500. The mouse wheel over the black tab at the bottom centre moves the triangle up and down by 4 degrees. The red flag is there whenever its motor has no power. It has the small errors of the real one in turns and on take-off, and after a power loss it stays usable for four to five minutes.
- Magnetic compass with the errors of a real one: it turns ahead or lags near south and north, and swings when the aircraft speeds up or slows down on east and west.
- Engine instruments: without power the needles rest below the scale.
- Steering on the ground is by differential braking, as on the real aircraft: the nose wheel castors freely (60 degrees each way). Bind *Toe brake LEFT / RIGHT* if you have toe brakes. Until you use them, the last part of the rudder travel brakes the wheel on that side below 25 kt.
- Ignition key in the lock: it turns to OFF, R, L, BOTH and START (and is pushed in for START). Strip rockers are on when their upper half is pressed. The leather boots move with the sticks.
- Cabin sides with a grey-brown fabric lining and a black net map pouch on each side.
- Canopy levers: locked, the red lever inside lies forward on the sill and the handle outside lies flat, pointing aft; unlocked, the lever stands up and the handle hangs down. They move before the canopy opens and after it has closed.
- Standby airspeed and altimeter, panel compass with deviation card; tachometer; eight 2-inch engine gauges (EGT, CHT, fuel pressure, fuel quantity, oil temperature, oil pressure, volts, amps); GEN / CANOPY / START / LOW FUEL lamps; trim position LEDs; flap position lights; hour meter, counter in the rpm gauge and clock.
- Night lighting: backlit gauges and keys, overhead panel lamps, map light (see *Flying at night*).
- Engine sounds inside and outside, from recordings of a light single (public domain) pitched to the DA20's rpm. Other cockpit sounds: propeller and airflow, starter, pneumatic stall horn, flap and trim motors, fuel pump, avionics fan, gyro, ground roll and switch clicks.

## 3. If something is wrong
| Symptom | Fix |
|---|---|
| Aircraft missing in the Mission Editor | The folder must be `Saved Games\DCS\Mods\aircraft\DA20-C1\entry.lua`, not one folder deeper. |
| Aircraft floats above or sinks into the runway | Report it with `DA20_ground.log` from the mod folder (written after every stop). |
| Brakes always on | Invert the toe-brake axes. |
| Engine won't start | Check fuel valve open, mixture rich, a few seconds of prime when cold, throttle about 10 %. If flooded: mixture cut-off, full throttle, crank 10 s, then retry. |
| ATC doesn't answer | Report it with `DA20_radio.log` from the mod folder: it says what the radio link did. To switch the link off, set `DA20_DCS_RADIO = false` in `Cockpit\Scripts\radio_config.lua`. |
| MFD shows "NO GPS POSITION" | Turn on the GNS 430W (its small volume knob). It needs about 40 seconds to find its satellites. |
| Anything else | Report it with `Saved Games\DCS\Logs\dcs.log` (look for lines mentioning DA20 or the file names in `Cockpit\Scripts`). |
