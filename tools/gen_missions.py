#!/usr/bin/env python3
"""Makes the DA20-C1 training missions (.miz) from tools/missions/*.lua.   Usage: gen_missions.py [output folder]
Needs: lua5.1, pip install pydcs. The lessons are text on the screen only."""
import datetime, glob, json, math, os, re, subprocess, sys, tempfile, warnings, zipfile
warnings.filterwarnings("ignore")
import dcs
import dcs.cloud_presets
from dcs import action, condition, goals, mapping, task, triggers, unitgroup, unittype
from dcs.weather import Wind

HERE = os.path.dirname(os.path.abspath(__file__)); SRC = os.path.join(HERE, "missions"); MOD = os.path.join(os.path.dirname(HERE), "mod", "DA20-C1")
FT = 0.3048


class DA20(dcs.planes.PlaneType):
    id = "DA20-C1"; flyable = True; height = 2.18; width = 10.87; length = 7.16; fuel_max = 66.8; max_speed = 300; category = "Interceptor"; radio_frequency = 131
    tasks = [task.Nothing]; task_default = task.Nothing; pylons = set(); livery_name = "DA20-C1"


dcs.planes.plane_map["DA20-C1"] = DA20


# ---------------------------------------------------------------- one mission
def commands():
    out, n = {}, 3000
    for l in open(os.path.join(MOD, "Cockpit/Scripts/command_defs.lua"), encoding="utf-8"):
        m = re.match(r"\s+(\w+) = __counter\(\)", l)
        if m: n += 1; out[m[1]] = n
    return out


def devices():
    return {m: i + 1 for i, m in enumerate(re.findall(r'devices\["(\w+)"\] = counter', open(os.path.join(MOD, "Cockpit/Scripts/devices.lua"), encoding="utf-8").read()))}


def rule(kind, comment, conds, acts):
    r = kind(comment=comment)
    for c in conds: r.add_condition(c)
    for a in acts: r.add_action(a)
    return r


def build(lesson, out):
    j = json.loads(subprocess.run(["lua5.1", os.path.join(SRC, "dump.lua"), lesson], capture_output=True, text=True, check=True).stdout)
    M = j["mission"]
    lib = open(os.path.join(SRC, "lib.lua"), encoding="utf-8").read(); src = open(lesson, encoding="utf-8").read()
    if M.get("use"): src = open(os.path.join(SRC, "part_%s.lua" % M["use"]), encoding="utf-8").read() + "\n" + src          # steps shared by several lessons
    wx = M.get("wx") or {}
    used = sorted(set(re.findall(r'\bC\("(\w+)"\)', lib + src)))
    click = open(os.path.join(MOD, "Cockpit/Scripts/clickabledata.lua"), encoding="utf-8").read()
    els = sorted({h for s in j["steps"] for h in s.get("hl") or []})
    for e in els: assert 'elements["%s"]' % e in click, "no such control: " + e
    cflag = {c: 10 + i for i, c in enumerate(used)}; hl = {e: 1 + i for i, e in enumerate(els)}

    m = dcs.Mission(dcs.terrain.Caucasus())
    m.start_time = datetime.datetime(*(int(v) for v in wx.get("date") or (2026, 5, 16)), M["hour"], 0, 0)
    w = m.weather
    w.season_temperature = wx.get("temp", 15); w.qnh = wx.get("qnh", 760); w.turbulence_at_ground = 0
    w.clouds_preset = dcs.cloud_presets.Clouds[wx.get("clouds", "LightScattered1")].value; w.clouds_base = wx.get("base", 3000)
    assert w.clouds_preset.min_base <= w.clouds_base <= w.clouds_preset.max_base, "cloud base"
    rw = j["runways"][M["base"]]
    into = {"batumi": rw["crs"] + 180 if M["file"].startswith("1_") else rw["crs"]}.get(M["base"], rw["crs"])     # wind on the nose of the runway in use
    wind = wx.get("wind") or {"from": 0, "ms": 2}                                                          # from: degrees right of the runway heading
    to = (into + wind["from"] + 180) % 360                                                              # (a mission file says where the wind blows to)
    w.wind_at_ground = Wind(round(to), wind["ms"]); w.wind_at_2000 = Wind(round(to), wind["ms"] * 2); w.wind_at_8000 = Wind(round(to), max(8, wind["ms"] * 2))

    ap = {a.id: a for a in m.terrain.airport_list()}[{"batumi": 22, "senaki": 23, "kutaisi": 25}[M["base"]]]
    ap.set_blue()
    usa = m.country("USA")
    P = lambda x, y: mapping.Point(x, y, m.terrain)
    if M["start"] == "air":
        a = M["air"]
        g = m.flight_group_inflight(usa, "Student", DA20, P(a["x"], a["z"]), a["alt"] * FT, speed=a["kt"] * 1.852 * (1 + a["alt"] * 1.55e-5), maintask=task.Nothing)
        g.units[0].heading = a["hdg"]
        k = math.radians(a["hdg"]); g.add_waypoint(P(a["x"] + a.get("leg", 9000) * math.cos(k), a["z"] + a.get("leg", 9000) * math.sin(k)), a["alt"] * FT, 170)
    else:
        kind = dcs.mission.StartType.Runway if M["start"] == "runway" else dcs.mission.StartType.Cold
        slots = [p for p in ap.parking_slots if p.slot_name == "05"] if kind == dcs.mission.StartType.Cold else None        # (Batumi: a light aircraft stand near the end of runway 31)
        g = m.flight_group_from_airport(usa, "Student", DA20, ap, maintask=task.Nothing, start_type=kind, parking_slots=slots)
    if M.get("route") == "pattern":                       # corners of the traffic pattern, so that the G500 map shows it too
        c = math.radians(rw["crs"])
        q = lambda al, ri: P(rw["x"] + (al - rw["len"] / 2) * math.cos(c) - ri * math.sin(c), rw["z"] + (al - rw["len"] / 2) * math.sin(c) + ri * math.cos(c))
        for al, ri, alt in ((rw["len"] + 600, 0, 800), (rw["len"] + 600, -1500, 1000), (-1700, -1500, 700), (-1700, 0, 400)): g.add_waypoint(q(al, ri), alt * FT + 13, 140)
    u = g.units[0]; u.name = "DA20"; u.set_player(); u.fuel = 45; u.livery_id = ""
    g.frequency = {"batumi": 131, "senaki": 132, "kutaisi": 134}[M["base"]]
    u.callsign_dict = {1: 1, 2: 1, 3: 1, "name": "Enfield11"} if hasattr(u, "callsign_dict") else None

    s = m.string
    m.set_sortie_text(M["title"]); m.set_description_text(M["text"]); m.set_description_bluetask_text("")
    T, F, on, off = m.triggerrules.triggers, condition, (lambda n: condition.FlagIsTrue(n)), (lambda n: condition.FlagIsFalse(n))
    # cockpit values -> flags
    for c in used:
        p, lo, hi = j["cond"][c]; n = cflag[c]
        T.append(rule(triggers.TriggerContinious, "%s yes" % c, [condition.CockpitParamInRange(p, lo, hi), off(n)], [action.SetFlag(n)]))
        r = triggers.TriggerContinious(comment="%s no" % c)
        r.add_condition(condition.CockpitParamInRange(p, -1000000, lo - 0.0001)); r.add_condition(on(n)); r.add_condition(condition.Or())
        r.add_condition(condition.CockpitParamInRange(p, hi + 0.0001, 1000000)); r.add_condition(on(n)); r.add_action(action.ClearFlag(n)); T.append(r)
    # flags -> highlighted controls
    for e, n in hl.items():
        T.append(rule(triggers.TriggerContinious, "show " + e, [on(200 + n), off(300 + n)], [action.CockpitHighlightElement(n, e, 0), action.SetFlag(300 + n)]))
        T.append(rule(triggers.TriggerContinious, "hide " + e, [off(200 + n), on(300 + n)], [action.CockpitRemoveHighlight(n), action.ClearFlag(300 + n)]))
    if M.get("failure"):
        T.append(rule(triggers.TriggerOnce, "engine stops", [on(800)], [action.CockpitPerformClickableAction(devices()["ENGINE_CTRL"], commands()["training_fail"], 1)]))
        T.append(rule(triggers.TriggerOnce, "engine stops (if it still runs)", [on(801)], [action.SetFailure("ENGINE_FAILURE", 100, 0)]))
    if "setflag_fail(802)" in src:                          # the G500 loses attitude, heading and air data: the instructor pulls two breakers
        T.append(rule(triggers.TriggerOnce, "G500 fails", [on(802)], [action.CockpitPerformClickableAction(devices()["ELEC"], commands()[c], 1) for c in ("cb_ahrs", "cb_adc")]))
    if M.get("altsel"):                                     # selected altitude on the G500
        T.append(rule(triggers.TriggerOnce, "altitude selector", [condition.TimeAfter(3)], [action.CockpitPerformClickableAction(devices()["G500"], commands()["g500_alt_set"], M["altsel"] / 10000)]))
    if M.get("route") == "pattern":                         # DCS started the aircraft at the other end of the runway
        T.append(rule(triggers.TriggerOnce, "pattern for the other runway", [on(803)], [action.CockpitPerformClickableAction(devices()["GNS430"], commands()["gns_fpl_mirror"], 1)]))
    # the lesson itself
    head = "-- %s   (made by tools/gen_missions.py)\nCFLAG = { %s }\nHL = { %s }\n" % (
        M["title"], ", ".join("%s = %d" % x for x in cflag.items()), ", ".join("%s = %d" % x for x in hl.items()))
    body = head + lib + "\n" + src + "\nif not begin() then timer.scheduleFunction(function(_, t) if begin() then return nil end return t + 1 end, nil, timer.getTime() + 1) end\n"
    tmp = tempfile.mkdtemp()
    lf = os.path.join(tmp, "lesson.lua"); open(lf, "w", encoding="utf-8", newline="\n").write(body)
    T.append(rule(triggers.TriggerOnce, "lesson", [condition.TimeAfter(2)], [action.DoScriptFile(m.map_resource.add_resource_file(lf))]))
    for n, p, t in ((900, 50, "Lesson flown"), (901, 25, "60 points or more"), (902, 25, "80 points or more")):
        r = goals.Goal(t, p) if hasattr(goals, "Goal") else None
        if r: r.rules.append(condition.FlagIsTrue(n)); m.goals.goals["offline"].append(r)
    os.makedirs(out, exist_ok=True)
    f = os.path.join(out, M["file"] + ".miz")
    m.save(f)
    with zipfile.ZipFile(f, 'a') as z:
        if 'theatre' not in z.namelist(): z.writestr('theatre', 'Caucasus')
    print("%-36s %4d KB  %2d steps, %2d cockpit conditions, %2d controls" % (os.path.basename(f), os.path.getsize(f) // 1024, len(j["steps"]), len(used), len(els)))


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(MOD, "Missions", "QuickStart")          # DCS: INSTANT ACTION
    files = sorted(glob.glob(os.path.join(SRC, "l[0-9]*_*.lua")), key=lambda f: int(re.search(r"l(\d+)_", os.path.basename(f))[1]))
    for f in files: build(f, out)
    with open(os.path.join(out, "quickstart.lua"), "w", encoding="utf-8", newline="\n") as q:
        q.write("-- missions of the DA20-C1 in DCS's INSTANT ACTION (made by tools/gen_missions.py)\nplanes = {\n")
        for f in files: q.write('    { file = "%s.miz" },\n' % re.search(r'file = "([^"]+)"', open(f, encoding="utf-8").read())[1])
        q.write("}\n")
