#!/usr/bin/env python3
"""DA20-C1 kneeboard checklist pages (1536 x 2315 PNG, the shape of DCS's kneeboard: 0.142 x 0.214 m). Procedures condensed from the DA20-C1 flight manual (Rev. 29) and fitted to
this aircraft's panel and to what the mod simulates. Usage: gen_kneeboard.py [output folder]   (needs playwright + Chrome)
DCS shows every picture in Cockpit/Scripts/KNEEBOARD/pages, in the order of the file names."""
import html, os, sys

W, H = 1536, 2315
PAGES_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "mod", "DA20-C1", "Cockpit", "Scripts", "KNEEBOARD", "pages")

# item = (challenge, response) | ("!", text) note | ("#", text) sub-heading
PAGES = [
 dict(kind="n", title="BEFORE START · START", sections=[
  ("Before start", [
    ("Preflight, briefing", "Done"), ("Belts, pedals", "Adjusted, fastened"), ("Parking brake", "Set"), ("Flight controls", "Free"),
    ("Fuel shut-off", "Open (pushed in)"), ("Mixture", "Full rich"), ("Throttle", "Idle"), ("Avionics master", "Off"),
    ("Circuit breakers", "All in"), ("GEN / BAT", "On – GEN light on"), ("Canopy", "Closed, locked – light out"),
    ("Position, strobe lights", "On")]),
  ("Engine start", [
    ("Fuel pump, fuel prime", "On"), ("Throttle, to prime", "Full, 5–10 s"), ("  engine warm", "Full, 1–3 s"),
    ("Throttle", "Back to ¼ in open"), ("  engine warm", "½–1 in open"), ("Propeller area", "Clear"),
    ("Ignition", "START, 10 s at most"), ("Throttle", "1000 rpm"), ("Oil pressure", "Over 10 psi, or stop"),
    ("GEN, START lights", "Out"), ("Fuel prime", "Off")]),
  (None, [("!", "Flooded: pump and prime off, throttle ½–1 in, crank."), ("!", "Starter: 30 s, then let it cool for 3–5 min.")]),
 ]),
 dict(kind="n", title="TAXI · RUN-UP · BEFORE TAKE-OFF", sections=[
  ("After start, taxi", [
    ("Avionics master", "On"), ("Voltmeter", "Green"), ("G500", "Hold still 45 s to align"), ("Altimeters (2)", "Set, compared"),
    ("Radios, GPS, transponder", "Set"), ("Warm-up", "1000–1200 rpm"), ("Parking brake", "Released"), ("Brakes", "Checked")]),
  ("Run-up", [
    ("Parking brake", "Set"), ("Oil temperature", "Over 75 °F"), ("Fuel pump", "On"), ("Mixture", "Full rich"), ("Throttle", "1700 rpm"),
    ("Magnetos L, BOTH, R, BOTH", "Drop 25–150 rpm"), ("  difference L / R", "50 rpm at most"), ("Oil pressure", "30–60 psi"),
    ("Ammeter, voltmeter", "Charging, green"), ("Throttle", "Idle – 975 rpm or more")]),
  ("Before take-off", [
    ("Flaps", "T/O"), ("Trim", "Neutral"), ("Breakers", "In"), ("Fuel quantity", "Checked"), ("Transponder", "ALT"),
    ("Landing light", "On"), ("Canopy", "Locked – light out")]),
 ]),
 dict(kind="n", title="TAKE-OFF · CLIMB · CRUISE", sections=[
  ("Take-off", [
    ("Fuel pump", "On"), ("Mixture", "Full rich"), ("Throttle", "Full – 2000 rpm or more"), ("Rotate", "44 KIAS"),
    ("  shortest run, lift off", "52 KIAS"), ("Climb to 50 ft", "58 KIAS")]),
  ("Climb", [
    ("Speed, flaps T/O", "68 KIAS"), ("400 ft above ground: flaps", "CRUISE"), ("Speed, flaps CRUISE", "75 KIAS"),
    ("Engine gauges", "Green"), ("Mixture above 5000 ft", "Lean if rough")]),
  ("Cruise", [
    ("Fuel pump", "Off"), ("Throttle", "As required"), ("Mixture (75 % power or less)", "25 °F rich of peak"), ("Trim", "Set"),
    ("Fuel, engine, volts", "Checked")]),
  ("Descent", [
    ("ATIS, altimeters", "Set"), ("Approach", "Loaded, briefed"), ("Mixture", "Full rich"), ("Fuel pump", "On"),
    ("Throttle", "Slowly back")]),
  (None, [("!", "Fast descent: throttle idle, flaps CRUISE, 118 KIAS.")]),
 ]),
 dict(kind="n", title="LANDING · SHUTDOWN", sections=[
  ("Approach", [
    ("Belts", "Fastened"), ("Fuel pump", "On"), ("Mixture", "Full rich"), ("Landing light", "On"), ("Flaps, below 100 KIAS", "T/O"),
    ("Flaps, below 78 KIAS", "LDG"), ("Final", "55 KIAS")]),
  ("Go-around", [
    ("Throttle", "Full"), ("Mixture", "Full rich"), ("Flaps", "T/O"), ("Climb", "58 KIAS")]),
  ("After landing", [
    ("Flaps", "CRUISE"), ("Transponder", "STBY"), ("Landing, strobe lights", "As required")]),
  ("Shutdown", [
    ("Parking brake", "Set"), ("Throttle", "Idle"), ("Fuel pump", "Off"), ("ELT", "Silent"), ("Avionics master", "Off"),
    ("Mixture", "Idle cut-off"), ("Ignition", "Off"), ("Lights", "Off"), ("GEN / BAT", "Off")]),
  (None, [("!", "Gusts, crosswind or windshear: come in faster than 55 KIAS.")]),
 ]),
 dict(kind="e", title="ENGINE FAILURE · FIRE", sections=[
  ("Engine failure after take-off", [
    ("Airspeed", "60 KIAS"), ("Land straight ahead if low.", ""), ("If there is time:", ""), ("Mixture  /  throttle", "Full rich  /  full"), ("Alternate air", "Open"),
    ("Fuel shut-off", "Open"), ("Ignition", "BOTH"), ("Fuel pump", "On")]),
  ("Restart in flight", [
    ("Airspeed", "73 KIAS"), ("Mixture", "Full rich"), ("Fuel shut-off", "Open"), ("Ignition", "BOTH"), ("Fuel pump, prime", "On"),
    ("Throttle", "¾ in open"), ("When it runs: prime", "Off"), ("Propeller stopped", "Dive to 137 KIAS")]),
  (None, [("!", "No starter while the propeller turns. The dive costs about 1000 ft.")]),
  ("Landing without engine", [
    ("Glide, flaps CRUISE", "73 KIAS"), ("Final  T/O  /  LDG", "60  /  55 KIAS"), ("Fuel shut-off, ignition", "Closed, off"),
    ("Before touchdown: GEN / BAT", "Off")]),
  ("Engine fire in flight", [
    ("Fuel shut-off", "Closed"), ("Cabin heat", "Closed"), ("Fuel pump", "Off"), ("Airspeed", "73 KIAS, land")]),
 ]),
 dict(kind="e", title="ELECTRICAL · SPIN · ELT", sections=[
  ("GEN light on", [
    ("GEN / BAT", "Off, then on"), ("GEN, GEN CONTROL breakers", "In"), ("Still on: loads not needed", "Off"),
    ("Battery lasts", "About 30 min at 20 A")]),
  ("All power lost", [
    ("BATTERY breaker", "In"), ("GEN / BAT", "On"), ("No power: GEN / BAT", "Off"), ("Fly on standby instruments", "Land soon")]),
  ("Electrical fire, smoke", [
    ("GEN / BAT", "Off"), ("Cabin air", "Open"), ("Only if power is needed:", ""), ("Avionics master, all loads", "Off"),
    ("BATTERY, GEN, GEN CONTROL", "In"), ("BAT, then GEN", "On"), ("Loads", "One at a time")]),
  ("Voltmeter yellow", [
    ("On the ground", "More rpm"), ("In flight: loads not needed", "Off"), ("Red", "Land soon")]),
  ("Spin", [
    ("Throttle", "Idle"), ("Rudder", "Full, against the spin"), ("Stick", "Ease forward"), ("Rotation stops: rudder", "Neutral"),
    ("Flaps", "CRUISE"), ("Pull out gently", "Below 164 KIAS")]),
  ("ELT", [("Behind the right seat", "ON = start  ·  OFF = reset")]),
 ]),
 dict(kind="r", title="SPEEDS · LIMITS", sections=[
  ("Speeds, KIAS", [
    ("Rotate", "44"), ("Best angle  T/O  /  CRUISE", "57  /  60"), ("Best rate  T/O  /  CRUISE", "68  /  75"), ("Best glide", "73"),
    ("Final, flaps LDG", "55"), ("Go-around", "58"), ("Stall  CRUISE  /  T/O  /  LDG", "42  /  40  /  34"),
    ("Flaps  T/O  /  LDG,  VFE", "100  /  78"), ("Manoeuvring, VA", "106"), ("Rough air, VNO", "118"), ("Never exceed, VNE", "164"),
    ("Crosswind, demonstrated", "20 kt")]),
  ("Engine", [
    ("Rpm", "2800 max"), ("Oil pressure", "10 min · 30–60 · 100 max psi"), ("Oil temperature", "75 – 240 °F"),
    ("Cylinder head", "240 – 460 °F"), ("Fuel pressure", "3.5 – 16.5 psi")]),
  ("Electrical", [("Voltmeter green", "12.5 – 16.1 V"), ("Yellow  /  red", "11 – 12.5  /  8 – 11 V")]),
  ("Aircraft", [
    ("Take-off mass", "800 kg max"), ("Usable fuel", "24 US gal (91 l)"), ("Load, flaps up", "+4.4 / –2.2 g"), ("Load, flaps down", "+2.0 / 0 g")]),
 ]),
]

CSS = """
*{box-sizing:border-box;margin:0;padding:0}
body{width:1536px;height:2315px;background:#ece9df;color:#15181c;font-family:'Roboto';font-stretch:75%;font-variation-settings:'wdth' 78;display:flex;flex-direction:column}
header{height:128px;display:flex;align-items:center;padding:0 48px;color:#f6f4ec;background:#1d3a52;flex:none}
.e header{background:#a3161a}.r header{background:#3b4048}
header h1{font-size:63px;font-weight:700;letter-spacing:.5px;flex:1;white-space:nowrap}
header div{font-size:37px;text-align:right;line-height:1.15;white-space:nowrap}
main{flex:1;padding:18px 48px 0;display:flex;flex-direction:column;justify-content:space-between}
section h2{font-size:43px;font-weight:700;color:#1d3a52;border-bottom:4px solid #1d3a52;line-height:1.2;margin-bottom:6px}
.e section h2{color:#a3161a;border-color:#a3161a}.r section h2{color:#3b4048;border-color:#3b4048}
.i{display:flex;align-items:baseline;font-size:FSpx;line-height:LHpx;white-space:nowrap}
.i b{font-weight:700}
.i i{flex:1;margin:0 14px;border-bottom:4px dotted #a3a197;transform:translateY(-9px)}
.sub span{padding-left:52px}
.solo{font-style:italic}
.note{font-size:NSpx;line-height:1.24;background:#f8d977;padding:5px 20px;margin-bottom:6px}
.e .note{background:#f2c1b3}
footer{flex:none;height:64px;padding:0 48px;display:flex;align-items:center;justify-content:space-between;font-size:30px;color:#5b5c58}
"""


def page_html(p, k, n):
    rows = sum(len([i for i in it if i[0] != "!"]) for _, it in p["sections"])
    heads = sum(1 for h, _ in p["sections"] if h)
    notes = sum(len([i for i in it if i[0] == "!"]) for _, it in p["sections"])
    lh = (H - 128 - 64 - 26 - heads * 82 - notes * 68) / rows
    lh = min(lh, 70)
    fs = min(52, lh * 0.80)
    out = []
    for h, items in p["sections"]:
        s = "<section>" + ("<h2>%s</h2>" % html.escape(h) if h else "")
        for a, b in items:
            if a == "!":
                s += '<div class="note">%s</div>' % html.escape(b)
            elif not b:
                s += '<div class="i solo"><span>%s</span></div>' % html.escape(a)
            else:
                s += '<div class="i%s"><span>%s</span><i></i><b>%s</b></div>' % (" sub" if a.startswith("  ") else "", html.escape(a.strip()), html.escape(b))
        out.append(s + "</section>")
    css = CSS.replace("FS", "%.1f" % fs).replace("LH", "%.1f" % lh).replace("NS", "%.1f" % min(45, fs))
    return ('<!doctype html><meta charset="utf-8"><style>%s</style><body class="%s"><header><h1>%s</h1><div>DA20-C1<br>%d / %d</div></header><main>%s</main>'
            '<footer><span>For simulation use only</span><span>%s</span></footer></body>'
            % (css, p["kind"], html.escape(p["title"]), k, n, "".join(out), {"n": "Normal procedures", "e": "Emergency", "r": "Reference"}[p["kind"]]))


def main():
    from playwright.sync_api import sync_playwright
    dst = sys.argv[1] if len(sys.argv) > 1 else PAGES_DIR
    os.makedirs(dst, exist_ok=True)
    with sync_playwright() as pw:
        b = pw.chromium.launch(executable_path="/usr/bin/google-chrome", args=["--no-sandbox"])
        pg = b.new_page(viewport=dict(width=W, height=H))
        for k, p in enumerate(PAGES, 1):
            pg.set_content(page_html(p, k, len(PAGES)))
            over = pg.evaluate("""() => { const m=document.querySelector('main'), r=[...document.querySelectorAll('.i,h1,.note')].filter(e=>e.scrollWidth>e.clientWidth+1).map(e=>e.innerText);
                const last=m.lastElementChild.getBoundingClientRect().bottom, foot=document.querySelector('footer').getBoundingClientRect().top; return {r, gap: foot-last, fs: getComputedStyle(document.querySelector('.i')).fontSize} }""")
            print(k, p["title"], over)
            pg.screenshot(path=os.path.join(dst, "%02d_%s.png" % (k, p["title"].split(" ·")[0].lower().replace(" ", "_").replace("-", ""))))
        b.close()


if __name__ == "__main__":
    main()
