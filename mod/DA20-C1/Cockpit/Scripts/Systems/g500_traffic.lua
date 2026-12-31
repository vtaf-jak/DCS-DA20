-- Traffic Advisory System shown on the G500 (Pilot's Guide 4.6, TAS Traffic). Loaded by Systems/g500_mfd.lua.
-- DCS gives cockpit scripts no list of other aircraft. A script in DCS's export interface can send the nearest ones twice a second through the
-- tfc_* device commands; none is part of this mod. Until something arrives (TRF.have) the displays show no traffic pages, keys or alerts, like an aircraft without the system.
-- Advisories (TCAS symbology):
--   TA  traffic advisory  - within 800 ft vertically and either closer than 0.55 NM or closing to it within 30 s
--   PA  proximity         - within 6 NM and 1200 ft
--   OT  other traffic     - the rest inside the selected altitude band
-- A new TA (more TAs than before) gives the aural alert and the PFD TRAFFIC annunciation (flashing 5 s, then steady
-- while any TA remains), lights the panel TRAFFIC lamp and shows the MFD traffic pop-up in the air.
-- The panel MUTE button silences the aural alert for the TAs shown at that moment.

local sensor_t = get_base_data()
local KT_FPM = 196.850394       -- m/s -> ft/min
TRF = {
    mode = "STANDBY",           -- STANDBY / OPERATING / TEST
    alt_mode = "NORMAL",        -- BELOW / NORMAL / ABOVE / UNREST
    targets = {},               -- current picture: { dx, dz, dy (m), vx, vy, vz (m/s), kind = "TA"/"PA"/"OT", rng_nm }
    rx = {},                    -- slots being received
    slot = 1,
    last_rx = -100,
    have = false,               -- something has sent traffic since the start
    n_ta = 0,
    ta_prev = 0,
    flash = 0,
    muted = false,
    mute_seq = 0,
    test_t = 0,
    was_air = false,
    powered = true,             -- TAS breaker in and avionics bus alive
    popup = false,
    aural_seq = 0,
    voice = 0,                  -- aural alert: 0 "Traffic, traffic" (as in the aircraft), 1 descriptive (page menu)
    shown = {},                 -- picture on the screens: refreshed every 2 s, kept at its world positions meanwhile
    disp_t = 0,
}
local ALT_BAND = { BELOW = { -9700, 2700 }, NORMAL = { -2700, 2700 }, ABOVE = { -2700, 9700 }, UNREST = { -1e9, 1e9 } }

local function now() return get_model_time and get_model_time() or 0 end

-- tfc_* commands from the export script; returns true when the command was one of them
function trf_command(command, value)
    local dc = device_commands
    if command == dc.tfc_slot then
        TRF.slot = math.floor(value * 10 + 0.5)
        TRF.rx[TRF.slot] = TRF.rx[TRF.slot] or {}
    elseif command == dc.tfc_dx then (TRF.rx[TRF.slot] or {}).dx = value * 30000
    elseif command == dc.tfc_dz then (TRF.rx[TRF.slot] or {}).dz = value * 30000
    elseif command == dc.tfc_dy then (TRF.rx[TRF.slot] or {}).dy = value * 3000
    elseif command == dc.tfc_vx then (TRF.rx[TRF.slot] or {}).vx = value * 400
    elseif command == dc.tfc_vz then (TRF.rx[TRF.slot] or {}).vz = value * 400
    elseif command == dc.tfc_vy then (TRF.rx[TRF.slot] or {}).vy = value * 100
    elseif command == dc.tfc_count then
        local n = math.floor(value * 10 + 0.5)
        local list = {}
        for i = 1, n do
            local r = TRF.rx[i]
            if r and r.dx and r.dz and r.dy then
                list[#list + 1] = { dx = r.dx, dz = r.dz, dy = r.dy, vx = r.vx or 0, vy = r.vy or 0, vz = r.vz or 0, t = now() }
            end
        end
        TRF.raw = list
        TRF.rx = {}
        TRF.last_rx = now()
    else
        return false
    end
    return true
end

-- test pattern (self-test): traffic advisories, a proximity advisory and other traffic around the aircraft for 8 s
local function test_targets()
    local function at(brg, nm, dy_ft, vs)
        return { rel_brg = brg, rng_nm = nm, dy = dy_ft * FT, vy = vs / KT_FPM }
    end
    return { at(90, 1.0, -200, 0), at(330, 2.6, 1000, -600), at(30, 2.6, -1000, 600), at(270, 1.0, 200, 0) }
end

-- classify the picture; c = the G500 frame context (own velocities from the sensor)
function trf_eval(c, dt)
    local t = now()
    local in_air = c.in_air
    -- TAS: standby on the ground, operating automatically after take-off
    if in_air and not TRF.was_air and TRF.mode == "STANDBY" then TRF.mode = "OPERATING" end
    if not in_air and TRF.was_air then TRF.mode = "STANDBY" end
    TRF.was_air = in_air
    -- no power (TAS breaker, avionics bus): no traffic at all; when it returns the processor starts afresh
    local powered = av_ok() and cb_in("TAS")
    if powered and not TRF.powered then TRF.mode = in_air and "OPERATING" or "STANDBY"; TRF.ta_prev = 0 end
    TRF.powered = powered
    if not powered then TRF.mode = "STANDBY" end
    if TRF.mode == "TEST" then
        TRF.test_t = TRF.test_t - dt
        if TRF.test_t <= 0 then TRF.mode = in_air and "OPERATING" or "STANDBY" end
    end
    local data_ok = powered and (t - TRF.last_rx) < 3.0
    TRF.data_ok = data_ok
    if data_ok then TRF.have = true end
    local targets = {}
    local th = c.th
    if TRF.mode == "TEST" then
        local kinds = { "TA", "PA", "OT", "TA" }
        for i, s in ipairs(test_targets()) do
            local b = math.rad(th + s.rel_brg)
            targets[#targets + 1] = { dx = math.cos(b) * s.rng_nm * NM, dz = math.sin(b) * s.rng_nm * NM, dy = s.dy, vy = s.vy, vx = 0, vz = 0,
                                      kind = kinds[i], rng_nm = s.rng_nm }
        end
    elseif TRF.mode == "OPERATING" and data_ok and TRF.raw then
        local ovx, ovy, ovz = sensor_t.getSelfVelocity()
        local band = ALT_BAND[TRF.alt_mode]
        for _, r in ipairs(TRF.raw) do
            -- extrapolate to now (data are up to 0.5 s old)
            local age = t - r.t
            local dx, dz, dy = r.dx + (r.vx - ovx) * age, r.dz + (r.vz - ovz) * age, r.dy + (r.vy - ovy) * age
            local rng = math.sqrt(dx * dx + dz * dz)
            local rng_nm = rng / NM
            local dy_ft = dy / FT
            local rvx, rvz = r.vx - ovx, r.vz - ovz
            local rdot = rng > 1 and (dx * rvx + dz * rvz) / rng or 0
            local tau = rdot < -0.5 and rng / -rdot or 1e9
            local kind
            if math.abs(dy_ft) < 800 and (rng_nm < 0.55 or (tau < 30 and rng_nm < 3.0)) then kind = "TA"
            elseif rng_nm < 6 and math.abs(dy_ft) < 1200 then kind = "PA"
            else kind = "OT" end
            if kind == "TA" or (dy_ft >= band[1] and dy_ft <= band[2]) then
                targets[#targets + 1] = { dx = dx, dz = dz, dy = dy, vy = r.vy, vx = r.vx, vz = r.vz, kind = kind, rng_nm = rng_nm }
            end
        end
    end
    TRF.targets = targets
    -- screens: a new picture every 2 s (world positions, so symbols stay put on the map in between)
    TRF.disp_t = TRF.disp_t - dt
    if TRF.disp_t <= 0 or TRF.mode == "TEST" or (#targets == 0) ~= (#TRF.shown == 0) then
        TRF.disp_t = 2.0
        local ox, oy, oz = sensor_t.getSelfCoordinates()
        local sh = {}
        for i, g in ipairs(targets) do
            sh[i] = { ax = ox + g.dx, az = oz + g.dz, ay = oy + g.dy, vy = g.vy, kind = g.kind }
        end
        TRF.shown = sh
        -- the same picture for the GNS 430W's Traffic page: world position, height, climb in m/s, kind 1 other 2 proximity 3 advisory
        for i = 1, 8 do
            local g, n = sh[i], "DA20_TFC_T" .. i
            pset(n .. "_K", g and (g.kind == "TA" and 3 or (g.kind == "PA" and 2 or 1)) or 0)
            if g then pset(n .. "_X", g.ax); pset(n .. "_Z", g.az); pset(n .. "_A", g.ay); pset(n .. "_V", g.vy or 0) end
        end
    end
    pset("DA20_TFC_MODE", TRF.mode == "OPERATING" and 1 or (TRF.mode == "TEST" and 2 or 0))
    pset("DA20_TFC_OK", data_ok and 1 or 0)
    pset("DA20_TFC_BAND", ({ BELOW = 1, NORMAL = 2, ABOVE = 3, UNREST = 4 })[TRF.alt_mode] or 2)
    -- alerts
    local n_ta = 0
    for _, g in ipairs(targets) do if g.kind == "TA" then n_ta = n_ta + 1 end end
    local mseq = pget("DA20_TFC_MUTE_SEQ")
    if mseq ~= TRF.mute_seq then TRF.mute_seq = mseq; if n_ta > 0 then TRF.muted = true end end
    if n_ta == 0 then TRF.muted = false end
    if n_ta > TRF.ta_prev and TRF.mode ~= "TEST" then
        TRF.flash = 5
        if not TRF.muted then
            -- callout for the nearest traffic advisory: clock position, relative altitude, distance
            local best
            for _, g in ipairs(targets) do if g.kind == "TA" and (not best or g.rng_nm < best.rng_nm) then best = g end end
            local rel = wrap360(true_brg(0, 0, best.dx, best.dz) - th)
            local clk = math.floor(rel / 30 + 0.5) % 12
            pset("DA20_TFC_CLK", clk == 0 and 12 or clk)
            local dy_ft = best.dy / FT
            pset("DA20_TFC_HL", dy_ft > 200 and 1 or (dy_ft < -200 and -1 or 0))
            pset("DA20_TFC_DIST", best.rng_nm < 0.95 and 0 or math.min(6, math.floor(best.rng_nm + 0.5)))
            TRF.aural_seq = TRF.aural_seq + 1; pset("DA20_TFC_AURAL_SEQ", TRF.aural_seq)
        end
        if in_air then TRF.popup = true end
    end
    if n_ta == 0 then TRF.popup = false end
    TRF.ta_prev = n_ta
    TRF.n_ta = n_ta
    if TRF.flash > 0 then TRF.flash = TRF.flash - dt end
    -- PFD annunciation and panel lamp
    local ann = n_ta > 0 and (TRF.flash <= 0 or (math.floor(t * 2.5) % 2 == 0))
    pset("PFD_TRAFFIC", ann and 1 or 0)
    pset("DA20_TFC_LAMP", (n_ta > 0 and av_ok()) and 1 or 0)
end
