# Diamond DA20-C1 for DCS World

Flyable aircraft mod for DCS World. The Diamond DA20 is a light two-seat trainer flown all over the world, with more than 1,000 units built. It has 125 hp, no weapons and no autopilot, just you and the aircraft. No other module is needed.

**[Download the mod](https://github.com/vtaf-jak/DCS-DA20/releases/latest)** (`DA20-C1_release.zip`) · **[ED Forums thread](https://forum.dcs.world/topic/395621-diamond-da20-c1-two-seat-trainer-with-g500-glass-cockpit-and-multicrew/)** for questions and bug reports

3D model by **[dream-prints on CGTrader](https://www.cgtrader.com/designers/dream-prints)**, used with permission.

- Fully clickable cockpit with working G500, GNS 430, SL40, GMA 340 and GTX 330
- 2-seat multicrew, press C to take the controls
- Flight plans, plus ILS, VOR and RNAV approaches
- Radios that work with DCS ATC
- Functional circuit breakers
- Its own flight model, checked against the real flight manual. It stalls, drops a wing and spins, and it needs right rudder in the climb
- Too many Gs can break a wing, flying too fast causes flutter, flaps can jam or tear off, and prop strike bends the blades
- Eleven training missions on the free Caucasus map, from cold start to ILS in the rain
- In-game kneeboard checklists, plus auto-start and auto-shutdown

<img width="3840" height="2160" alt="223750_66" src="https://github.com/user-attachments/assets/ca499803-10e8-4894-95bb-f5a9837a53df" />
<img width="3840" height="2160" alt="223750_47" src="https://github.com/user-attachments/assets/e440a556-58d5-4481-bd69-db495c21d771" />

> The files on this page are the **source code**. They do not contain the 3D model and do not work as a mod by themselves. To fly it, use the download above.

## Install
1. Download the zip from [Releases](https://github.com/vtaf-jak/DCS-DA20/releases/latest) and close DCS.
2. Copy the `DA20-C1` folder into `Saved Games\DCS\Mods\aircraft`.
3. The training missions are under *Instant Action → DA20-C1*.

How to fly it: [MANUAL.md](mod/DA20-C1/MANUAL.md)

## What is in this repository
| Folder | Contents |
|---|---|
| `efm/` | Flight model, engine, electrics and the multicrew link (C++, builds `DA20_EFM.dll`), with its tests |
| `mod/DA20-C1/` | The mod folder: cockpit scripts, displays, sounds, missions, textures drawn for the mod. Without the DLL and the 3D model |
| `blender/` | Scripts that build the DCS models from the purchased 3D model (not included) |
| `tools/` | Generators for textures, sounds, missions and map data, and offline tests |
| `docs/` | [How it works and how to build it](docs/DEVELOPMENT.md) |

## 3D model
Based on ["Aircraft Diamond DA20 N227"](https://www.cgtrader.com/3d-models/aircraft/private-aircraft/aircraft-diamond-da20-n227) by **[dream-prints on CGTrader](https://www.cgtrader.com/designers/dream-prints)**, changed and used with permission. The model is not part of this repository. The copy inside the finished mod may not be taken out or used elsewhere, and the mod has to stay free: please do not sell it.

## Licence
| What | Licence |
|---|---|
| Our code, scripts, textures and missions | [MIT](LICENSE) |
| Map data in `mod/DA20-C1/Cockpit/Scripts/Systems/navdata/` and `tools/gen_navdata.py` | GPL-3.0 (`mod/DA20-C1/Licences/`), sources in the notices |
| miniupnpc in `efm/third_party/` | BSD 3-Clause |
| Barlow font in `tools/fonts/` | SIL Open Font License |
| 3D model and its textures | not included, © dream-prints |

The multicrew link through DCS follows [opsdcs](https://github.com/pschiel/opsdcs) by pschiel (MIT). Everything else that was used is listed in [THIRD_PARTY_NOTICES.txt](mod/DA20-C1/THIRD_PARTY_NOTICES.txt).

## Good to know
- Made with a lot of help from AI (Claude), including the flight model, cockpit scripts, multicrew and most of the textures.
- For the simulator only, not for real navigation or training.
- Unofficial fan project, not connected to Diamond, Garmin or Eagle Dynamics.
