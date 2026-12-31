-- Automatic start and shutdown (LWin+Home / LWin+End): goes through the real checklist and moves the switches one after the other.
-- The switches are worked through each device's own click list (da20_link.lua, LNK_A_<device>), so they move and count as if clicked.
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")

local dev = da20_link_dev(GetSelf())
local DT = 0.1
make_default_activity(DT)
dev:listen_command(device_commands.auto_start)
dev:listen_command(device_commands.auto_stop)

local dc = device_commands
local function say(s) if print_message_to_user then pcall(print_message_to_user, "DA20: " .. s) end end

-- ------------------------------------------------------------------ working the controls
local lists, sid = {}, nil
local function click(name, c, v)
    if not sid then sid = math.floor(((get_absolute_model_time and get_absolute_model_time() or 0) * 1000) % 900000) + 1 end
    local l = lists[name]
    if not l then l = { n = 0, q = {} }; lists[name] = l end
    l.n = l.n + 1
    l.q[#l.q + 1] = string.format("%d=%.5g", c, v)
    while #l.q > 12 do table.remove(l.q, 1) end
    P("LNK_A_" .. name):set(string.format("C%d,%d:%s", sid, l.n - #l.q + 1, table.concat(l.q, ";")))
end
local thr = nil                                 -- throttle held by the procedure
local function throttle(v) thr = v; if v then dispatch_action(nil, Keys.ThrottleSet, v) end end

-- ------------------------------------------------------------------ the procedures: { text or nil, action, done, longest time (s), what then }
local run, step, t, tries, cold_prime = nil, 0, 0, 0, 5
local function running() return pget("DA20_ENGINE_RUNNING") > 0.5 and pget("DA20_RPM") > 550 end
local function wait(s) return function() return t >= s end end
local START, STOP
local function stop_it(msg)
    if run == START then click("ENGINE_CTRL", dc.ignition_start, 0); click("ENGINE_CTRL", dc.sw_prime, 0) end
    click("FLIGHT_CTRL", dc.trim_stop, 1)
    run, thr = nil, nil
    if msg then say(msg) end
end
local function jump(name) for i, s in ipairs(run) do if s.name == name then step, t = i - 1, 1e9 return end end end

START = {
    { "automatic start: parking brake set, fuel valve open, canopy closed. Leave your throttle alone.", function()
        click("FLIGHT_CTRL", dc.park_brake, 1); click("ENGINE_CTRL", dc.fuel_valve, 0); click("FLIGHT_CTRL", dc.canopy, 0); click("FLIGHT_CTRL", dc.flap_switch, 0) end, wait(2) },
    { "BAT and GEN on, strobe and position lights on", function() click("ELEC", dc.sw_bat, 1) end, wait(0.8) },
    { nil, function() click("ELEC", dc.sw_gen, 1) end, wait(0.8) },
    { nil, function() click("ELEC", dc.sw_strobe, 1) end, wait(0.6) },
    { nil, function() click("ELEC", dc.sw_nav, 1); if running() then jump("runs") end end, wait(1) },
    { "mixture rich, fuel pump on", function() click("ENGINE_CTRL", dc.mixture_rich, 1) end, wait(0.8) },
    { nil, function() click("ENGINE_CTRL", dc.sw_fuelpump, 1) end, wait(2) },
    { "priming: throttle open, FUEL PRIME on", function()
        throttle(1); click("ENGINE_CTRL", dc.sw_prime, 1)
        cold_prime = pget("DA20_CHT_F") > 140 and 1 or 5 end, function() return t >= cold_prime end, name = "prime" },
    { "throttle back to 1/4 inch, key to START", function() throttle(0.12) end, wait(1) },
    { nil, function() click("ENGINE_CTRL", dc.ignition_start, 1) end, running, 10, function()
        click("ENGINE_CTRL", dc.ignition_start, 0); tries = tries + 1
        if tries >= 3 then return "the engine does not start. Look at the battery, the fuel and the breakers" end
        say("it did not catch, once more"); jump("prime") end },
    { "it runs: key to BOTH, FUEL PRIME off, 1000 rpm", function() click("ENGINE_CTRL", dc.ignition_start, 0); click("ENGINE_CTRL", dc.sw_prime, 0); throttle(0.10) end, wait(2), name = "runs" },
    { "checking the oil pressure", nil, function() return pget("DA20_OIL_P_PSI") > 10 and t > 1 end, 30, function() return "no oil pressure: stop the engine" end },
    { "avionics master on, radios on, transponder ALT", function() click("ELEC", dc.sw_avionics, 1) end, wait(1.5) },
    { nil, function() click("GNS430", dc.gns_compwr, 0.8) end, wait(0.8) },
    { nil, function() click("SL40", dc.sl40_vol, 0.7) end, wait(0.8) },
    { nil, function() click("XPDR", dc.xpdr_alt, 1) end, wait(0.5) },
    { "trim to the take-off mark", function() click("XPDR", dc.xpdr_alt, 0); click("FLIGHT_CTRL", pget("DA20_TRIM_POS") < 0.28 and dc.trim_up or dc.trim_down, 1) end,
      function() return math.abs(pget("DA20_TRIM_POS") - 0.30) < 0.04 end, 9 },
    { nil, function() click("FLIGHT_CTRL", dc.trim_stop, 1) end, wait(0.5) },
    { "the G500 aligns: do not move for 45 seconds", nil, wait(20) },
    { nil, function() click("GNS430", dc.gns_ent, 1); click("GNS430", dc.gns_ent, 0) end, wait(4) },         -- GNS 430W: databases, then the self-test page
    { nil, function() click("GNS430", dc.gns_ent, 1); click("GNS430", dc.gns_ent, 0) end, wait(21) },
    { "ready. Release the parking brake to taxi, and set the flaps to T/O before take-off", nil, wait(0) },
}
STOP = {
    { "automatic shutdown: parking brake set, throttle idle", function() click("FLIGHT_CTRL", dc.park_brake, 1); throttle(0) end, wait(2) },
    { "avionics master off, lights off", function() click("ELEC", dc.sw_avionics, 0) end, wait(0.8) },
    { nil, function() click("ELEC", dc.sw_land, 0); click("ELEC", dc.sw_taxi, 0); click("ELEC", dc.sw_nav, 0) end, wait(0.8) },
    { "flaps up, fuel pump off", function() click("FLIGHT_CTRL", dc.flap_switch, 0); click("ENGINE_CTRL", dc.sw_fuelpump, 0) end,
      function() return pget("DA20_FLAP_POS") < 0.02 and t > 0.8 end, 14 },
    { "mixture to idle cut-off", function() click("ENGINE_CTRL", dc.mixture_cutoff, 1) end, function() return pget("DA20_RPM") < 40 end, 20 },
    { "key OFF, strobe, GEN and BAT off", function() click("ENGINE_CTRL", dc.ign_off, 1) end, wait(0.8) },
    { nil, function() click("ELEC", dc.sw_strobe, 0) end, wait(0.6) },
    { nil, function() click("ELEC", dc.sw_gen, 0) end, wait(0.6) },
    { nil, function() click("ELEC", dc.sw_bat, 0) end, wait(1) },
    { "shutdown complete", nil, wait(0) },
}

local function enter()
    local s = run[step]
    if not s then stop_it() return end
    t = 0
    if s[1] then say(s[1]) end
    if s[2] then s[2]() end
end
function SetCommand(c, v)
    if v < 0.5 then return end
    local want = c == dc.auto_start and START or c == dc.auto_stop and STOP
    if not want then return end
    if run then local same = run == want; stop_it("automatic procedure stopped"); if same then return end end
    if pget("DA20_WOW") < 0.5 or pget("DA20_IAS_KT") > 30 then say("automatic start and shutdown work on the ground only, standing still") return end
    run, step, tries = want, 1, 0
    enter()
end
function update()
    if not run then return end
    t = t + DT
    if thr and math.abs(pget("DA20_THROTTLE_POS") - thr) > 0.02 then throttle(thr) end       -- (a noisy throttle axis)
    local s = run[step]
    if t < 1e8 and not s[3]() then
        if not s[4] or t < s[4] then return end
        local why = s[5] and s[5]()
        if why then stop_it(why) return end
    end
    if not run then return end
    step = step + 1
    enter()
end

da20_link_install("AUTOSTART", DT)
need_to_be_closed = false
