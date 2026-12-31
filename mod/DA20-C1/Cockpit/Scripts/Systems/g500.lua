-- G500 (GDU 620 + GRS 77 AHRS + GDC 74A ADC + GMU 44): logic of the PFD, after the G500/G600 Pilot's Guide 190-00601-02 Rev. N
-- (software 7) and the G500 Pilot's Guide 190-01102-02 Rev. E. This installation: one GDU 620, one navigator (GNS 430W, so its sources are
-- called GPS, VOR and LOC without a number, as on the G500 of the reference aircraft), GTX 330, traffic advisory system; no autopilot, ADF, second navigator,
-- radar altimeter, datalink weather, synthetic vision or charts. What needs equipment this aircraft does not have is left out, as on a real
-- unit that is configured for it.
-- Powered through the PFD breaker; the AHRS needs about 45 s to align.
-- The MFD pages are in Systems/g500_mfd.lua (loaded below, same device).
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")

local dev = da20_link_dev(GetSelf())
local DT = 0.02
make_default_activity(DT)
local sensor = get_base_data()
NM = 1852.0
FT = 0.3048

-- ------------------------------------------------------------------ pilot settings (AUX > SYSTEM SETUP)
-- Display / unit settings stay until changed; the airspeed references go back to the installer's values whenever
-- the unit is switched on (Pilot's Guide 3.4.1.2).
VREF_DEFAULT = { { "GLIDE", 73, true }, { "VR", 52, true }, { "VX", 57, true }, { "VY", 68, true } }
SET = {
    bright_mode = "AUTO", bright_lvl = 100,
    wind_style = 4,                 -- 0 off, 1..4 (Pilot's Guide 2.8.3)
    nav_style = 1,                  -- 1 top of the display, 2 left of the HSI
    time_fmt = "UTC",               -- "UTC", "LOCAL 12HR", "LOCAL 24HR"
    time_off = 0,                   -- minutes
    dis_units = "NAUTICAL",         -- "NAUTICAL", "METRIC", "IMPERIAL"
    alt_units = "FEET",             -- MFD only: "FEET", "METERS"
    nav_angle = "MAGNETIC",         -- "MAGNETIC", "TRUE"
    baro_units = "HECTOPASCALS",    -- "INCHES", "HECTOPASCALS" (hPa / mbar by default)
    temp_units = "CELSIUS",         -- "CELSIUS", "FAHRENHEIT"
    temp_ref = "SAT",               -- "SAT", "TAT", "ISA" (difference from the standard atmosphere)
    cdi_preview = true,             -- while flying by GPS: the localizer of the approach in grey on the HSI
}
UNIT_DEFAULTS = { dis_units = "NAUTICAL", alt_units = "FEET", nav_angle = "MAGNETIC", baro_units = "HECTOPASCALS", temp_units = "CELSIUS" }
VREF = {}
function reset_vref()
    VREF = {}
    for i, v in ipairs(VREF_DEFAULT) do VREF[i] = { name = v[1], spd = v[2], on = v[3] } end
end
reset_vref()

-- ------------------------------------------------------------------ unit helpers (shared with the MFD)
DEG = "°"
dofile(LockOn_Options.script_path .. "Systems/MFD/draw.lua")            -- (sc: units in small capitals)
function fmt_dis(nm, dec)
    local v, u = nm, "NM"
    if SET.dis_units == "METRIC" then v, u = nm * 1.852, "KM" elseif SET.dis_units == "IMPERIAL" then v, u = nm * 1.150779, "SM" end
    return string.format(dec and "%.1f" or "%.0f", v) .. sc(u)
end
function dis_unit() return SET.dis_units == "METRIC" and "KM" or (SET.dis_units == "IMPERIAL" and "SM" or "NM") end
function dis_val(nm) return SET.dis_units == "METRIC" and nm * 1.852 or (SET.dis_units == "IMPERIAL" and nm * 1.150779 or nm) end
function fmt_spd(kt)
    if SET.dis_units == "METRIC" then return string.format("%d", math.floor(kt * 1.852 + 0.5)) .. sc("KPH")
    elseif SET.dis_units == "IMPERIAL" then return string.format("%d", math.floor(kt * 1.150779 + 0.5)) .. sc("MPH") end
    return string.format("%d", math.floor(kt + 0.5)) .. sc("KT")
end
function fmt_alt(ft)
    if SET.alt_units == "METERS" then return string.format("%d", math.floor(ft * FT + 0.5)) .. sc("M") end
    return string.format("%d", math.floor(ft + 0.5)) .. sc("FT")
end
-- bearings / tracks in the selected navigation angle (from true)
function nav_ang(true_deg) return SET.nav_angle == "TRUE" and wrap360(true_deg) or wrap360(true_deg - pget("DA20_MAGVAR")) end
function fmt_ang(deg)
    local d = math.floor(wrap360(deg) + 0.5) % 360
    return string.format("%03d%s%s", d == 0 and 360 or d, DEG, SET.nav_angle == "TRUE" and sc("T") or "")
end
function fmt_temp(c, diff)              -- diff: a difference, not a temperature
    if SET.temp_units == "FAHRENHEIT" then return string.format(diff and "%+d%s" or "%d%s", math.floor(c * 1.8 + (diff and 0 or 32) + 0.5), DEG) .. sc("F") end
    return string.format(diff and "%+d%s" or "%d%s", math.floor(c + 0.5), DEG) .. sc("C")
end
-- clock text: UTC or local with the pilot's offset
function clock_secs()
    local t = (get_absolute_model_time and get_absolute_model_time() or 0) - UTC_OFFSET_H * 3600
    if SET.time_fmt ~= "UTC" then t = t + SET.time_off * 60 end
    return t % 86400
end
function clock_day()                     -- days since the day of the mission, on that clock
    local t = (get_absolute_model_time and get_absolute_model_time() or 0) - UTC_OFFSET_H * 3600
    if SET.time_fmt ~= "UTC" then t = t + SET.time_off * 60 end
    return math.floor(t / 86400)
end
function fmt_clock(with_sec, big)          -- big: UTC, LCL, AM, PM as high as the digits (PFD)
    local sc = big and function(s) return s end or sc
    local t = clock_secs()
    local h, m, s = math.floor(t / 3600), math.floor(t / 60) % 60, math.floor(t) % 60
    if SET.time_fmt == "LOCAL 12HR" then
        local suf = h < 12 and "AM" or "PM"
        h = h % 12; if h == 0 then h = 12 end
        return (with_sec and string.format("%d:%02d:%02d", h, m, s) or string.format("%d:%02d", h, m)) .. sc(suf)
    end
    return (with_sec and string.format("%02d:%02d:%02d", h, m, s) or string.format("%02d:%02d", h, m)) .. sc(SET.time_fmt == "UTC" and "UTC" or "LCL")
end

-- ------------------------------------------------------------------ PFD state
local pwr_t = -1
local ahrs_at, adc_at = 45, 11       -- power-on time (pwr_t) at which the AHRS is aligned / the air data computer is up
local hot_grace = 0
local hdg_bug, crs, alt_bug, vs_bug = 0, 0, 3000, 0
WIND = { sn = 0, se = 0, n = 0, t = 0, wn = 0, we = 0, valid = false }
local baro, baro_prev = 29.92, 29.92            -- inHg (hPa shown when selected)
local knob_mode, mode_timer = 1, 0     -- 1 HDG, 2 CRS, 3 ALT, 4 V/S, 5 BARO
local obs = false
-- soft keys and the windows they switch. menu: level of the keys, t: the keys go back a level after 45 s
SK = { menu = "TOP", t = 0, brg = 1,          -- brg: bearing pointer 1: 0 none, 1 NAV, 2 GPS (no ADF installed)
       clk = 1, hide = false, run = false, acc = 0, t0 = 0 }                           -- clk: 1 clock, 2 timer
local sk_down = {}                      -- times at which the keys were pressed (held longer than 1 s: nothing)
local hdg_prev, turn_rate = nil, 0
local ias_prev, ias_trend = 0, 0
local last_vloc = false
-- altitude alerter (Pilot's Guide 2.4.2)
local al = { reached = false, mode = 0, flash = 0, prev_d = nil }
-- baro minimums (2.4.5); nil = off. Set on the Active Flight Plan page of the MFD.
MINS = nil
local mins = { armed = false, hit = false, seq = 0 }
local tone_seq = 0
local function tone() tone_seq = tone_seq + 1; pset("DA20_G500_TONE_SEQ", tone_seq) end

-- the mission clock runs in the theatre's local (standard) time; the G500 shows UTC
local THEATRE_UTC = { Caucasus = 4, PersianGulf = 4, ["Persian Gulf"] = 4, Syria = 3, Nevada = -7, Normandy = 1, TheChannel = 1,
                      ["The Channel"] = 1, MarianaIslands = 10, ["Mariana Islands"] = 10, Falklands = -3, SouthAtlantic = -3,
                      ["South Atlantic"] = -3, Sinai = 2, SinaiMap = 2, Kola = 3, Afghanistan = 4.5, Iraq = 3, GermanyCW = 1 }
UTC_OFFSET_H = 0
do
    local ok, name = pcall(get_terrain_related_data, "name")
    if ok and name and THEATRE_UTC[name] then UTC_OFFSET_H = THEATRE_UTC[name] end
end

local cmds = { "pfd_hdg", "pfd_crs", "pfd_alt", "pfd_vs", "pfd_baro", "pfd_knob", "pfd_knob_push",
               "pfd_sk1", "pfd_sk2", "pfd_sk3", "pfd_sk4", "pfd_sk5",
               "mfd_rng_up", "mfd_rng_dn", "mfd_menu", "mfd_clr", "mfd_ent", "mfd_knob", "mfd_knob_in", "mfd_knob_push",
               "mfd_sk1", "mfd_sk2", "mfd_sk3", "mfd_sk4", "mfd_sk5",
               "baro_inc", "baro_dec", "hdg_inc", "hdg_dec", "hdg_sync", "alt_inc", "alt_dec", "mfd_rng_in", "mfd_rng_out",
               "g500_brt_up", "g500_brt_dn", "g500_brt_auto" }
dev:listen_command(device_commands.g500_alt_set)
for _, c in ipairs(cmds) do dev:listen_command(device_commands[c]) end
-- traffic picture from the export interface, if there is any (see Systems/g500_traffic.lua)
for _, c in ipairs({ "tfc_slot", "tfc_dx", "tfc_dz", "tfc_dy", "tfc_vx", "tfc_vz", "tfc_vy", "tfc_count" }) do
    dev:listen_command(device_commands[c])
end

-- display brightness: leaves AUTO at the brightness it had
function bright_manual()
    if SET.bright_mode == "AUTO" then SET.bright_mode = "MANUAL"; SET.bright_lvl = clamp(math.floor((SET.bright_auto or 100) / 10 + 0.5) * 10, 5, 100) end
end
dofile(LockOn_Options.script_path .. "Systems/g500_mfd.lua")

function post_initialize()
    mfd_init()
    hdg_bug = math.floor(math.deg(sensor.getMagneticHeading()) % 360 + 0.5)
    crs = hdg_bug
    if da20_is_hot() then pwr_t = 120; hot_grace = 3.0; mfd_skip_splash() end
    local alt = pget("DA20_ALT_FT")
    alt_bug = math.floor(alt / 100 + 0.5) * 100 + (da20_in_air() and 0 or 3000)
    pset("DA20_BARO_INHG", baro)
end

-- ------------------------------------------------------------------ PFD knob
-- altitude alerter: any change of the selected altitude resets it
local function alt_bug_changed()
    al.reached, al.mode, al.flash, al.prev_d = false, 0, 0, nil
end
local function knob(delta)
    local s = delta > 0 and 1 or -1
    mode_timer = 10
    if knob_mode == 1 then hdg_bug = wrap360(hdg_bug + s)
    elseif knob_mode == 2 then crs = wrap360(crs + s)
    elseif knob_mode == 3 then
        -- 100 ft steps; a baro minimums value that is not a multiple of 100 ft is a selectable stop as well
        local nxt = (s > 0) and (math.floor(alt_bug / 100) + 1) * 100 or (math.ceil(alt_bug / 100) - 1) * 100
        if MINS and MINS % 100 ~= 0 and ((s > 0 and alt_bug < MINS and nxt > MINS) or (s < 0 and alt_bug > MINS and nxt < MINS)) then
            nxt = MINS
        end
        alt_bug = clamp(nxt, -1000, 20000)
        alt_bug_changed()
    elseif knob_mode == 4 then vs_bug = clamp(vs_bug + s * 100, -2000, 2000)
    elseif knob_mode == 5 then
        if SET.baro_units == "HECTOPASCALS" then baro = clamp(baro + s * (1 / 33.8639), 27.5, 31.5)
        else baro = clamp(baro + s * 0.01, 27.5, 31.5) end
    end
end
local function knob_push()
    mode_timer = 10
    if knob_mode == 1 then hdg_bug = math.floor(math.deg(sensor.getMagneticHeading()) % 360 + 0.5) % 360
    elseif knob_mode == 2 then
        -- centre the CDI: GPS OBS course to the active waypoint, or the course TO the tuned VOR
        if pget("DA20_CDI_SRC") > 0.5 then
            if pget("DA20_VLOC_VALID") > 0.5 and pget("DA20_VLOC_IS_LOC") < 0.5 then
                crs = math.floor(wrap360(pget("DA20_VLOC_RADIAL") + 180) + 0.5) % 360
            end
        else
            crs = math.floor(pget("DA20_GPS_BRG") + 0.5) % 360
        end
    elseif knob_mode == 3 then alt_bug = math.floor(pget("DA20_ALT_FT") / 10 + 0.5) * 10; alt_bug_changed()
    elseif knob_mode == 4 then vs_bug = clamp(math.floor(pget("DA20_VS_FPM") / 100 + 0.5) * 100, -2000, 2000)
    elseif knob_mode == 5 then
        -- toggles between standard pressure and the previously selected value
        if math.abs(baro - 29.92) < 0.005 then baro = baro_prev else baro_prev = baro; baro = 29.92 end
    end
end

-- ------------------------------------------------------------------ PFD soft keys (2.1; one navigator: 1-2 and BRG2 are not there)
local function now() return get_model_time and get_model_time() or 0 end
local function timer() return SK.acc + (SK.run and now() - SK.t0 or 0) end
local function pfd_softkey(i)
    SK.t = 45
    local m = SK.menu
    if m == "TOP" then
        if i == 3 then pset("DA20_CDI_TOGGLE_SEQ", pget("DA20_CDI_TOGGLE_SEQ") + 1)      -- CDI: GPS <-> VLOC of the GNS 430W
        elseif i == 5 then SK.menu = "PFD" end
    elseif i == 5 then SK.menu = m == "PFD" and "TOP" or "PFD"
    elseif m == "PFD" then SK.menu = ({ m, m, "BRG", "CLK" })[i]                     -- (no DME key: the aircraft has no DME receiver)
    elseif m == "BRG" then
        if i == 1 then SK.brg = (SK.brg + 1) % 3 end                                       -- NAV > GPS > none
    elseif m == "CLK" then
        if i == 1 then SK.hide = not SK.hide
        elseif i == 2 then if SK.hide then SK.hide = false else SK.clk = 3 - SK.clk end
        elseif i == 3 and SK.clk == 2 then
            if SK.run then SK.acc, SK.run = timer(), false else SK.t0, SK.run = now(), true end
        elseif i == 4 and SK.clk == 2 then SK.acc, SK.t0 = 0, now() end
    end
end
-- { text, chosen, not available }
local function pfd_keys()
    local m = SK.menu
    if m == "TOP" then return { {}, {}, { "CDI" }, {}, { "PFD" } }
    elseif m == "PFD" then return { {}, {}, { "BRG" }, { "CLK/TMR" }, { "BACK" } }
    elseif m == "BRG" then return { { "BRG1", SK.brg > 0 }, {}, {}, {}, { "BACK" } } end
    local off = SK.clk == 1
    return { { "HIDE", SK.hide }, { off and not SK.hide and "TIMER" or (SK.hide and (off and "CLOCK" or "TIMER") or "CLOCK") }, { SK.run and "STOP" or "START", nil, off }, { "RESET", nil, off }, { "BACK" } }
end

function SetCommand(command, value)
    local dc = device_commands
    if pwr_t < 7 then trf_command(command, value); return end        -- off or starting up: knobs and keys do nothing
    -- encoders send increments, buttons 1 on press / 0 on release
    if command == dc.pfd_knob then knob(value); return end
    if command == dc.baro_inc then knob_mode = 5; knob(1); return end
    if command == dc.baro_dec then knob_mode = 5; knob(-1); return end
    if command == dc.hdg_inc then knob_mode = 1; knob(1); return end
    if command == dc.hdg_dec then knob_mode = 1; knob(-1); return end
    if command == dc.g500_alt_set then alt_bug = clamp(math.floor(value * 1000 + 0.5) * 10, -1000, 20000); alt_bug_changed(); return end      -- (training missions: ft / 10000)
    if command == dc.alt_inc then knob_mode = 3; knob(1); return end
    if command == dc.alt_dec then knob_mode = 3; knob(-1); return end
    if command == dc.hdg_sync then knob_mode = 1; knob_push(); return end
    if command == dc.g500_brt_up or command == dc.g500_brt_dn then
        -- (keys for the DISPLAY BRIGHTNESS lines of the first AUX page: the first press leaves AUTO at the brightness it had)
        bright_manual()
        SET.bright_lvl = clamp(SET.bright_lvl + (command == dc.g500_brt_up and 10 or -10), 5, 100)
        return
    end
    if command == dc.g500_brt_auto then SET.bright_mode = "AUTO"; return end
    if mfd_command(command, value) then return end
    for i = 1, 5 do                                                   -- soft keys act when they are let go
        if command == dc["pfd_sk" .. i] then
            if value > 0.5 then sk_down[i] = now(); da20_click()
            elseif sk_down[i] then
                if now() - sk_down[i] <= 1.0 then pfd_softkey(i) end
                sk_down[i] = nil
            end
            return
        end
    end
    if value < 0.5 then return end
    da20_click()
    if command == dc.pfd_knob_push then knob_push() return end
    for i, k in ipairs({ "pfd_hdg", "pfd_crs", "pfd_alt", "pfd_vs", "pfd_baro" }) do if command == dc[k] then knob_mode, mode_timer = i, 10 end end
end

-- ------------------------------------------------------------------ helpers
function true_brg(x1, z1, x2, z2) return wrap360(math.deg(math.atan2(z2 - z1, x2 - x1))) end
function set_vis(name, v) pset(name, v and 1 or 0) end
local function round(v) return math.floor(v + 0.5) end
local function baro_text()
    if SET.baro_units == "HECTOPASCALS" then return string.format("%d", round(baro * 33.8639)) .. sc("HPA") end
    return string.format("%.2f", baro) .. sc("IN")
end
-- an altitude in two pieces: thousands (drawn larger) and the rest
local split_ = {}
local function split(name, ft)
    if split_[name] == ft then return end
    split_[name] = ft
    local a = math.abs(ft)
    tset(name .. "_K", (ft < 0 and "-" or "") .. (a >= 1000 and math.floor(a / 1000) or ""))
    tset(name .. "_H", a >= 1000 and string.format("%03d", a % 1000) or string.format("%d", a))
end
-- vertical speed in thousands of ft/min: "1.2", ".5", "-.7"
local function vs_text(v)
    local t = string.format("%.1f", v / 1000)
    return t == "-0.0" and "0.0" or (t == "0.0" and t or (string.gsub(t, "^(%-?)0", "%1")))
end

-- marker beacons: the theatre's outer / middle homers stand at the outer / middle marker positions
local markers = {}
local function load_markers()
    pcall(dofile, "Scripts/World/Radio/BeaconTypes.lua")
    local fileName = get_terrain_related_data("beacons") or get_terrain_related_data("beaconsFile")
    if not fileName then return end
    local f = loadfile(fileName)
    if not f then return end
    f()
    if type(beacons) ~= "table" then return end
    local OM, MM = getfenv(1).BEACON_TYPE_ILS_FAR_HOMER, getfenv(1).BEACON_TYPE_ILS_NEAR_HOMER
    for _, b in pairs(beacons) do
        if b.position and b.type and (b.type == OM or b.type == MM) then
            markers[#markers + 1] = { x = b.position[1], y = b.position[2] or 0, z = b.position[3], kind = b.type == OM and 1 or 2 }
        end
    end
end
pcall(load_markers)

-- ------------------------------------------------------------------ airspeed and altitude: tapes and rolling digits
-- Every digit sits on a drum of its own. The last drum turns all the time; the ones to its left stand still and turn on by one
-- digit while the drum before them passes from its last figure to 0 (hundreds of feet: from 80 to 00), as on a mechanical altimeter.
-- The right seat of a shared cockpit works these out itself from its own copy of the flight model: smoother than over the network.
-- So it does with the horizon: DCS shows the aircraft a little later there than on the computer that moves it, and the horizon on the
-- screen has to agree with the one outside (horizon() below).
local function drum(v, unit, last)      -- position 0 .. 10 of the drum for "unit"; it moves during the last "last" below a full unit
    local n = math.floor(v / unit)
    return n % 10 + clamp((v - n * unit - (unit - last)) / last, 0, 1)
end
local function tapes()
    local ias = pget("DA20_IAS_KT")
    ias_trend = ias_trend + ((ias - ias_prev) / DT * 6 - ias_trend) * DT * 0.8
    ias_prev = ias
    pset("PFD_IAS", ias)
    pset("PFD_IAS_TREND", clamp(ias_trend, -40, 40))
    local v = math.max(ias, 0)
    pset("PFD_IAS_ONES", v % 10)
    pset("PFD_IAS_T", drum(v, 10, 1))
    pset("PFD_IAS_H", drum(v, 100, 1))
    set_vis("PFD_IAS_DRUM", ias >= 20)
    -- readout yellow when the trend runs into the barber pole, red above VNE
    pset("PFD_IAS_COL", ias >= 164 and 2 or ((ias + math.max(ias_trend, 0) >= 164) and 1 or 0))
    local alt = pget("DA20_ALT_FT")
    local m = math.abs(alt)
    pset("PFD_ALT", alt)
    pset("PFD_ALT_ABS", m)
    set_vis("PFD_ALT_NEG", alt < 0)
    pset("PFD_ALT_TENS", m / 20 % 5)
    pset("PFD_ALT_H", drum(m, 100, 20))
    pset("PFD_ALT_K", drum(m, 1000, 20))
    pset("PFD_ALT_TK", drum(m, 10000, 20))
    pset("PFD_ALTBUG_REL", clamp(pget("PFD_ALTBUG") - alt, -250, 250))              -- (off the tape: half of the bug stays at its end)
    local vs = pget("DA20_VS_FPM")
    pset("PFD_VS", clamp(vs, -2000, 2000))
    pset("PFD_ALT_TREND", clamp(vs * 0.1, -400, 400))          -- altitude in 6 s
    pset("PFD_SLIP", clamp(pget("DA20_SLIP"), -1.6, 1.6))
end

-- ------------------------------------------------------------------ power, AHRS, air data computer. c: what the parts of the display share
local c = { dt = DT }
local function power()
    local was_on = pwr_t >= 0
    if bus_ok() and cb_in("PFD") then
        if pwr_t < 0 then pwr_t = 0 end
        pwr_t = pwr_t + DT
    elseif hot_grace <= 0 then
        pwr_t = -1      -- (on a hot / air start the bus can come up a frame later: don't restart the AHRS alignment)
    end
    hot_grace = hot_grace - DT
    local on = pwr_t >= 0
    if on and not was_on then
        reset_vref(); MINS = nil; mfd_power_on()      -- references and minimums are reset when power is cycled
        SK.menu, SK.hold, SK.run, SK.acc = "TOP", false, false, 0
    end
    local splash = on and pwr_t < 7
    -- the AHRS and the air data computer have their own breakers; after a power interruption the AHRS aligns again
    local fail_ahrs = pget("DA20_FAIL_AHRS") > 0.5 or not cb_in("AHRS")
    local fail_adc = pget("DA20_FAIL_ADC") > 0.5 or not cb_in("ADC")
    if pwr_t < 0 then ahrs_at, adc_at = 45, 11 end
    if not cb_in("AHRS") then ahrs_at = math.max(pwr_t, 0) + 45 end
    if not cb_in("ADC") then adc_at = math.max(pwr_t, 0) + 6 end
    c.on = on and not splash
    c.pwr_t, c.fail_ahrs, c.fail_adc = pwr_t, fail_ahrs, fail_adc
    c.ahrs_ok = c.on and pwr_t > ahrs_at and not fail_ahrs
    c.adc_ok = c.on and pwr_t > adc_at and not fail_adc
    set_vis("G500_PWR", on)
    set_vis("G500_SPLASH", splash)
    set_vis("G500_RUN", c.on)
    set_vis("G500_AHRS_OK", c.ahrs_ok)
    set_vis("G500_AHRS_FAIL", c.on and not c.ahrs_ok)
    set_vis("PFD_ATT_X", fail_ahrs)
    tset("PFD_MSG_TXT", c.on and not c.ahrs_ok and (fail_ahrs and "ATTITUDE FAIL" or "AHRS ALIGN: Keep Wings Level") or " ")
    set_vis("G500_ADC_OK", c.adc_ok)
    set_vis("G500_ADC_FAIL", c.on and not c.adc_ok)
    pset("DA20_BARO_INHG", baro)
    -- display brightness: an overlay that darkens both screens (0 = none .. 12 = darkest)
    local lvl = SET.bright_lvl
    if SET.bright_mode == "AUTO" then
        lvl = 52 + 48 * (1 - pget("DA20_NIGHT"))                -- photocell: full brightness in daylight, dimmed at dusk and at night
        SET.bright_auto = lvl
    end
    pset("G500_DIM", clamp(math.floor((100 - lvl) / 8 + 0.5), 0, 12))
end

-- ------------------------------------------------------------------ attitude, heading, turn
local function horizon()
    local pitch, roll = sensor.getPitch(), sensor.getRoll()
    pset("PFD_PITCH", pitch)
    pset("PFD_ROLL", roll)
    return pitch, roll
end
local function attitude()
    local pitch, roll = horizon()
    local mh = math.deg(sensor.getMagneticHeading()) % 360
    local th = (360 - math.deg(sensor.getHeading())) % 360
    local true_ = SET.nav_angle == "TRUE"
    if hdg_prev then turn_rate = turn_rate + (clamp(wrap180(mh - hdg_prev) / DT, -30, 30) - turn_rate) * DT * 2.0 end
    hdg_prev = mh
    c.gps_pos = pget("DA20_GPS_POS") > 0.5
    c.gs = c.gps_pos and pget("DA20_GPS_GS_KT") or 0
    c.trk = pget("DA20_GPS_TRK")
    c.trk_r = true_ and wrap360(c.trk + pget("DA20_MAGVAR")) or c.trk        -- in the chosen reference
    -- without the AHRS the HSI is turned by the GPS track (HDG crossed out, TRK); without that too there is no card
    c.hmode = c.ahrs_ok and 1 or ((c.gps_pos and c.gs > 5) and 2 or 3)
    c.mh, c.th = mh, th
    c.off = true_ and (th - mh) or 0                                              -- bugs and pointers are kept magnetic
    if c.hmode == 2 then c.hd = c.trk_r; c.off = true_ and pget("DA20_MAGVAR") or 0 else c.hd = true_ and th or mh end
    pset("PFD_HMODE", c.hmode)
    set_vis("PFD_HTRUE", true_)
    local tr = c.hmode == 1 and turn_rate or 0
    pset("PFD_TURN", tr)
    pset("PFD_TURN_ARROW_R", tr > 4 and 1 or 0)
    pset("PFD_TURN_ARROW_L", tr < -4 and 1 or 0)
    pset("PFD_HDG", c.hd)
    pset("PFD_HDG_RAD", math.rad(c.hd))
    tset("PFD_HDG_TXT", fmt_ang(c.hd))
    pset("PFD_HDGBUG_REL", math.rad(wrap180(hdg_bug + c.off - c.hd)))
    pset("PFD_TRK_REL", c.hmode == 2 and 0 or math.rad(wrap180(c.trk_r - c.hd)))
    -- extreme attitude (2.3.1): roll > 65, pitch > 30 up or 20 down: only the primary instruments stay
    local pd, rd = math.deg(pitch), math.deg(roll)
    set_vis("PFD_NODCL", not (c.ahrs_ok and (math.abs(rd) > 65 or pd > 30 or pd < -20)))
end

-- ------------------------------------------------------------------ air data: reference speeds, selected altitude, vertical speed, minimums, temperature
local vl_t = 0
local function reference_speeds()
    local rest = pget("PFD_IAS_DRUM") < 0.5                    -- standing: listed at the foot of the tape, highest first
    pset("PFD_VL", rest and 1 or 0)
    for i, v in ipairs(VREF) do
        pset("PFD_VREF" .. i, v.spd)
        set_vis("PFD_VREF" .. i .. "_ON", v.on and not rest)
    end
    if not rest then return end
    local t = {}
    for i, v in ipairs(VREF) do if v.on then t[#t + 1] = { v.spd, ({ "G", "R", "X", "Y" })[i] } end end
    table.sort(t, function(p, q) return p[1] > q[1] end)
    for i = 1, 4 do
        local q = t[i - (4 - #t)]                               -- (the list stands on the bottom)
        set_vis("PFD_VL" .. i, q)
        if q then tset("PFD_VL" .. i .. "_V", string.format("%d", q[1])); tset("PFD_VL" .. i .. "_F", q[2]) end
    end
end
-- altitude alerting (2.4.2): from 1000 ft before the selected altitude on black on cyan, from 200 ft on cyan on black and a tone; once it was reached,
-- leaving it by more than 200 ft: yellow and a tone. Every change flashes for 5 s
local function alerter()
    local d = c.alt - alt_bug
    local ad, was = math.abs(d), al.prev_d
    if not al.reached and (ad < 50 or (was and was * d <= 0)) then al.reached = true end
    local st = al.reached and (ad > 200 and 3 or 0) or (ad <= 200 and 2 or (ad <= 1000 and 1 or 0))
    if st ~= al.mode then
        al.flash = (was and st > 0 and st ~= al.mode and not (st == 1 and al.mode == 2)) and 5 or 0
        if was and (st == 3 or (st == 2 and al.mode < 2)) then tone() end
        al.mode = st
    end
    al.prev_d = d
    if al.flash > 0 then al.flash = al.flash - DT end
    pset("PFD_ALTSEL_MODE", al.mode)
    set_vis("PFD_ALTSEL_SHOW", al.flash <= 0 or (math.floor(pwr_t * 2.5) % 2 == 0))
end
-- baro minimums (2.4.5): cyan, white within 100 ft, yellow once reached until 50 ft above, with "Minimums, minimums"; armed 150 ft above
local function minimums()
    set_vis("PFD_MIN_BUG", MINS ~= nil)
    if not MINS then mins.armed, mins.hit = false, false; pset("PFD_MIN_STATE", 0) return end
    local above = c.alt - MINS
    if not c.in_air then mins.armed, mins.hit = false, false
    elseif above > 150 then mins.armed, mins.hit = true, false end
    if mins.hit and above > 50 then mins.hit = false end
    if above <= 0 and mins.armed then
        mins.armed, mins.hit = false, true
        mins.seq = mins.seq + 1
        pset("DA20_G500_MIN_SEQ", mins.seq)
    end
    pset("PFD_MIN_STATE", mins.hit and 3 or (math.abs(above) <= 100 and 2 or 1))
    pset("PFD_MIN_REL", clamp(MINS - c.alt, -250, 250))                             -- (parked at the foot of the tape)
    split("PFD_MIN", MINS)
end
local function air_data()
    pset("PFD_ALTBUG", alt_bug)
    tapes()
    c.ias, c.alt, c.tas, c.in_air = pget("DA20_IAS_KT"), pget("DA20_ALT_FT"), pget("DA20_TAS_KT"), pget("DA20_WOW") < 0.5
    vl_t = vl_t - DT
    if vl_t <= 0 then vl_t = 0.2; reference_speeds() end
    split("PFD_ALTSEL", alt_bug)
    local vs = pget("DA20_VS_FPM")
    pset("PFD_VSBUG", vs_bug)
    tset("PFD_VSBUG_TXT", vs_text(vs_bug))
    tset("PFD_VS_TXT", math.abs(vs) >= 100 and vs_text(vs) or " ")
    tset("PFD_BARO_TXT", baro_text())
    -- dashes where the source is lost: air data computer (temperature, TAS), GPS receiver (ground speed, track)
    local oat, ref = pget("DA20_OAT_C"), SET.temp_ref
    if ref == "TAT" then
        local k = oat + 273.15
        oat = oat + 0.2 * k * (c.tas / (38.967854 * math.sqrt(k))) ^ 2
    elseif ref == "ISA" then oat = oat - (15 - 1.98 * c.alt / 1000) end
    tset("PFD_OAT_L", ref)
    tset("PFD_SAT_V", c.adc_ok and fmt_temp(oat, ref == "ISA") or "--" .. DEG)
    tset("PFD_TAS_V", c.adc_ok and string.format("%d", round(c.tas)) or "---")
    tset("PFD_GS_V", c.gps_pos and string.format("%d", round(c.gs)) or "---")
    alerter()
    minimums()
end

-- ------------------------------------------------------------------ wind (GPS ground vector against air vector): averaged and shown anew every 10 s
local function wind()
    local vx, _, vz = sensor.getSelfVelocity()
    local tas_ms, W = c.tas * 0.514444, WIND
    W.sn = W.sn + vx - tas_ms * math.cos(math.rad(c.th))
    W.se = W.se + vz - tas_ms * math.sin(math.rad(c.th))
    W.n = W.n + 1
    W.t = W.t - DT
    if W.t <= 0 or not W.valid then
        W.wn, W.we = W.sn / W.n, W.se / W.n
        W.sn, W.se, W.n, W.t, W.valid = 0, 0, 0, 10.0, true
    end
    local wspd = math.sqrt(W.wn * W.wn + W.we * W.we) / 0.514444
    local wfrom = wrap360(math.deg(math.atan2(-W.we, -W.wn)))
    local ok = c.tas > 20 and c.ahrs_ok and c.adc_ok and pget("DA20_GPS_POS") > 0.5 and c.in_air
    if not ok then W.valid = false end                           -- shown afresh as soon as a wind can be worked out again
    c.wspd, c.wfrom, c.wind_ok = wspd, wfrom, ok
    local st, rel = SET.wind_style, math.rad(wrap180(wfrom - c.th))
    pset("PFD_WIND_REL", rel)
    pset("PFD_WIND_STYLE", st)
    set_vis("PFD_WIND_BOX", st > 0)
    set_vis("PFD_WIND_VIS", ok and st > 0)
    set_vis("PFD_WIND_NONE", not ok and st > 0)
    if not ok then return end
    local n = string.format("%d", round(wspd))
    tset("PFD_WIND_SPD", n)
    tset("PFD_WIND_SPDKT", n .. sc("KT"))
    tset("PFD_WIND_DIR", fmt_ang(nav_ang(wfrom)))
    -- components (styles 1 and 3): + headwind, + from the right
    local head, cross = wspd * math.cos(rel), wspd * math.sin(rel)
    local h, x = round(math.abs(head)), round(math.abs(cross))
    tset("PFD_WIND_H", string.format("%d", h)); tset("PFD_WIND_X", string.format("%d", x))
    tset("PFD_WIND_HX", (head >= 0 and "H" or "T") .. h); tset("PFD_WIND_XX", "X" .. x)
    set_vis("PFD_WIND_HEAD", head >= 0)
    set_vis("PFD_WIND_XRIGHT", cross >= 0)
end

-- ------------------------------------------------------------------ course deviation
local PHASES = { "ENR", "TERM", "LPV", "LNAV", "0.30" .. sc("NM"), "LNAV+V", "L/VNAV", "0.30" .. sc("NM"), "OCN" }
local function cdi()
    local vloc, is_loc = pget("DA20_CDI_SRC") > 0.5, pget("DA20_VLOC_IS_LOC") > 0.5
    local gps_ok, sig = pget("DA20_GPS_VALID") > 0.5, pget("DA20_VLOC_VALID") > 0.5
    c.vloc, c.is_loc, c.gps_ok, c.sig = vloc, is_loc, gps_ok, sig
    -- auto-slew (2.7.5): switching the CDI to NAV with a localizer tuned turns the course pointer to the course of the localizer
    if vloc and not last_vloc and is_loc and sig then crs = round(pget("DA20_LOC_COURSE")) % 360 end
    last_vloc = vloc
    local course, dev_n, valid, tofrom, xtk_nm = crs, 0, false, 0, nil
    local loc_dev = sig and is_loc and clamp(wrap180(pget("DA20_VLOC_RADIAL") + 180 - pget("DA20_LOC_COURSE")) / 2.5, -1.2, 1.2) or 0
    obs = false
    if not vloc then
        valid = gps_ok
        -- OBS mode is the GNS 430W's (its OBS key): the GPS course is then the one set with the CRS knob
        obs = pget("DA20_GPS_OBS") > 0.5
        if gps_ok then
            if not obs then course = pget("DA20_GPS_DTK") end
            local xtk = pget("DA20_GPS_XTK_NM")
            -- full scale from the GNS 430W: 2 NM en route, 1 NM terminal, 0.3 NM departure and missed approach, angular on an approach
            local fs = math.max(0.02, pget("DA20_GPS_SCALE_NM"))
            if obs then xtk = -math.sin(math.rad(wrap180(pget("DA20_GPS_BRG") - course))) * pget("DA20_GPS_DIS_NM") end
            dev_n = clamp(-xtk / fs, -1.2, 1.2)
            if math.abs(xtk) > fs then xtk_nm = math.abs(xtk) end
            tofrom = pget("DA20_GPS_TOFR") < 0 and -1 or 1
        end
    elseif sig then
        valid = true
        local radial = pget("DA20_VLOC_RADIAL")
        if is_loc then dev_n = loc_dev
        else
            local to = wrap360(radial + 180)
            tofrom = math.abs(wrap180(to - course)) < 90 and 1 or -1
            dev_n = clamp((tofrom > 0 and wrap180(to - course) or wrap180(course - radial)) / 10, -1.2, 1.2)
        end
    end
    crs = course
    c.course = course
    pset("PFD_CRS_REL", math.rad(wrap180(course + c.off - c.hd)))
    pset("PFD_CDI_DEV", dev_n)
    set_vis("PFD_CDI_VALID", valid)
    set_vis("PFD_CDI_GPS", not vloc)
    set_vis("PFD_CDI_VLOC", vloc)
    set_vis("PFD_TO", valid and tofrom > 0)
    set_vis("PFD_FROM", valid and tofrom < 0)
    set_vis("PFD_XTK_VIS", xtk_nm ~= nil)
    if xtk_nm then tset("PFD_XTK_TXT", "XTK " .. fmt_dis(xtk_nm, true)) end
    c.src = vloc and (is_loc and "LOC" or "VOR") or "GPS"
    tset("PFD_NAVSRC", c.src)
    local phase = pget("DA20_GPS_PHASE")
    tset("PFD_GPS_MODE", not vloc and gps_ok and PHASES[phase] or " ")
    tset("PFD_OBS_TXT", not vloc and (obs and "OBS" or (pget("DA20_GPS_SUSP") > 0.5 and "SUSP")) or " ")
    pset("PFD_NMSG", pget("DA20_GPS_MSG"))
    pset("DA20_SEL_CRS", crs)
    set_vis("PFD_TRK_VIS", c.gps_pos and c.gs > 5)
    -- the approach to come (2.7.1): while flying by GPS with a localizer approach in the flight plan and its frequency tuned, the localizer in grey
    local prv = SET.cdi_preview and not vloc and sig and is_loc and pget("DA20_GPS_APL") > 0.5
    set_vis("PFD_PRV", prv)
    if prv then
        local lc = pget("DA20_LOC_COURSE") + c.off
        pset("PFD_PRV_REL", math.rad(wrap180(lc - c.hd))); pset("PFD_PRV_DEV", loc_dev)
        tset("PFD_PRV_TXT", "LOC " .. fmt_ang(lc))
    end
    -- vertical deviation (2.7.4): glideslope while the track is within 90 deg of the course; NO GS without its signal, NO GP when the GPS approach has
    -- no vertical guidance
    local gs_on, no, d = false, 0, 0
    local front = sig and is_loc and math.abs(wrap180((c.gs > 5 and c.trk or c.mh) - pget("DA20_LOC_COURSE"))) < 90
    local gsv, gsd = pget("DA20_GS_VALID") > 0.5, clamp(pget("DA20_GS_DEV"), -1.2, 1.2)
    if vloc then if front then if gsv then gs_on, d = true, gsd else no = 1 end end
    elseif pget("DA20_GP_VALID") > 0.5 then gs_on, d = true, clamp(pget("DA20_GP_DEV"), -1.2, 1.2)
    elseif gps_ok and phase == 4 then no = 2 end
    local pv = prv and front and gsv
    set_vis("PFD_VDI_ON", gs_on or no > 0 or pv)
    set_vis("PFD_VDI_VIS", gs_on)
    pset("PFD_VDI_NO", no)
    pset("PFD_VDI_DEV", d)
    set_vis("PFD_VDI_PRV", pv)
    pset("PFD_VDI_PRVD", gsd)
end

-- ------------------------------------------------------------------ bearing pointer, navigation status, marker beacons, clock
local slow_t = 0
local function supplements()
    local ok, brg = false, 0
    if SK.brg == 2 and c.gps_ok then ok, brg = true, pget("DA20_GPS_BRG")
    elseif SK.brg == 1 and c.sig and not c.is_loc then ok, brg = true, wrap360(pget("DA20_VLOC_RADIAL") + 180) end
    pset("PFD_BRG1_REL", math.rad(wrap180(brg + c.off - c.hd)))
    set_vis("PFD_BRG1_VIS", ok)
    -- marker beacons (2.8.5): blinking as on the unit, letter on colour and the reverse
    local mk = 0
    if av_ok() and #markers > 0 then
        local ox, oy, oz = sensor.getSelfCoordinates()
        -- cone of the marker receiver: wider with the GMA 340 at HI sensitivity
        local k = pget("DA20_MKR_SENS_HI") > 0.5 and 1.15 or 0.84
        for _, m in ipairs(markers) do
            if math.abs(m.x - ox) < 6000 and math.sqrt((m.x - ox) ^ 2 + (m.z - oz) ^ 2) < math.max(oy - m.y, 60) * k + 150 then mk = m.kind end
        end
    end
    pset("DA20_MKR_KIND", mk)
    local blink = mk == 1 and 0.75 or 0.333
    local side = (pwr_t % (2 * blink)) < blink and 1 or 2
    pset("PFD_MKR_O", mk == 1 and side or 0)
    pset("PFD_MKR_M", mk == 2 and side or 0)
    slow_t = slow_t - DT
    if slow_t > 0 then return end
    slow_t = 0.1
    set_vis("PFD_BRG1_WIN", SK.brg > 0)
    tset("PFD_BRG1_SRC", ({ "NAV", "GPS" })[SK.brg])
    tset("PFD_NB_SRC", c.src)
    local wp = P("DA20_GPS_WPT"):get()
    tset("PFD_NB_WPT", c.gps_ok and type(wp) == "string" and wp or "_____")
    tset("PFD_NB_DIS", c.gps_ok and fmt_dis(pget("DA20_GPS_DIS_NM"), pget("DA20_GPS_DIS_NM") < 100) or "__._" .. sc(dis_unit()))
    local t = SET.nav_angle == "TRUE" and pget("DA20_MAGVAR") or 0
    tset("PFD_NB_DTK", c.gps_ok and fmt_ang(pget("DA20_GPS_DTK") + t) or "___" .. DEG)
    tset("PFD_NB_TRK", c.gps_pos and fmt_ang(c.trk_r) or "___" .. DEG)
    set_vis("PFD_NB1", SET.nav_style == 1)
    set_vis("PFD_NB2", SET.nav_style == 2)
    -- clock or timer
    pset("PFD_CLK", SK.hide and 0 or SK.clk)
    tset("PFD_UTC_V", fmt_clock(false, true))
    local s = math.floor(timer())
    local h = math.floor(s / 3600)
    tset("PFD_TMR_L", h == 0 and "TMR" or " ")
    tset("PFD_TMR_V", h > 0 and string.format("%d:%02d:%02d", h, math.floor(s / 60) % 60, s % 60) or string.format("%02d:%02d", math.floor(s / 60), s % 60))
end

-- ------------------------------------------------------------------ window of the PFD knob, soft keys
local function windows()
    if mode_timer > 0 then mode_timer = mode_timer - DT; if mode_timer <= 0 then knob_mode = 1 end end      -- (after 10 s the knob sets the heading again)
    set_vis("PFD_SEL_VIS", mode_timer > 0)
    if mode_timer > 0 then
        local m = knob_mode
        tset("PFD_SEL_LBL", ({ "HDG", "CRS", "ALT", "V/S", "BARO" })[m])
        pset("PFD_SEL_BIG", (m == 3 or m == 4) and 1 or 0)
        if m == 3 then split("PFD_SEL", alt_bug) elseif m == 4 then split("PFD_SEL", vs_bug)
        else tset("PFD_SEL_TXT", m == 5 and baro_text() or fmt_ang((m == 2 and crs or hdg_bug) + c.off)) end
    end
    if SK.t > 0 then
        SK.t = SK.t - DT
        if SK.t <= 0 and SK.menu ~= "TOP" then SK.menu = SK.menu == "PFD" and "TOP" or "PFD"; if SK.menu ~= "TOP" then SK.t = 45 end end
    end
    local k = pfd_keys()
    for i = 1, 5 do
        local q = "PFD_SK" .. i
        tset(q .. "_TXT", k[i][1])
        pset(q .. "_ST", k[i][3] and 3 or (k[i][2] and 2 or 1))
    end
end

function update()
    power()
    attitude()
    air_data()
    wind()
    cdi()
    supplements()
    windows()
    c.alt_sel, c.volts = alt_bug, bus_volts()
    mfd_update(c)
end

da20_link_install("G500", DT, { right = function() horizon(); tapes(); mfd_right(DT) end })
need_to_be_closed = false
