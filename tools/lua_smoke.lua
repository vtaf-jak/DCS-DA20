-- Offline smoke test for the DA20-C1 cockpit Lua: stubs the DCS cockpit API and runs every device
-- (post_initialize / SetCommand / update) and every indicator page. Usage: lua5.1 lua_smoke.lua <mod_root>
local MOD = arg[1] or "."
WRITE_TEXT_PARAMS = (arg[2] == "--write-text-params")
local SCRIPTS = MOD .. "/Cockpit/Scripts/"

-- ------------------------------------------------------------------ shared parameter store
PARAMS = {}
SET_BY = {}         -- name -> { device = true }, for the shared cockpit list
SET_TYPES = {}      -- name -> { number = true, string = true, ... }
function get_param_handle(name)
    assert(type(name) == "string", "get_param_handle needs a name")
    return {
        set = function(self, v)
            assert(v ~= nil, "param " .. name .. " set to nil")
            -- DCS behaviour: a string that reads as a number is stored as a NUMBER
            if type(v) == "string" and tonumber(v) ~= nil then v = tonumber(v) end
            SET_TYPES[name] = SET_TYPES[name] or {}
            SET_TYPES[name][type(v)] = true
            -- (stby.lua sets the gauges' parameters of all devices again with the value they have: that does not make them its own)
            if CUR_DEV and not (string.find(string.lower(tostring(CUR_DEV)), "stby", 1, true) and (PARAMS[name] or 0) == v) then SET_BY[name] = SET_BY[name] or {}; SET_BY[name][CUR_DEV] = true end
            PARAMS[name] = v
        end,
        get = function(self) if PARAMS[name] == nil then return 0 end return PARAMS[name] end,   -- DCS: new params read as 0
    }
end

local function fresh_env()
    local env = {}
    setmetatable(env, { __index = _G })
    env.LockOn_Options = {
        script_path = SCRIPTS,
        common_script_path = MOD .. "/../_stub_common/",
        init_conditions = { birth_place = BIRTH or "GROUND_COLD" },
    }
    env.dofile = function(path)
        local f = assert(loadfile(path))
        setfenv(f, env)
        return f()
    end
    return env
end

-- ------------------------------------------------------------------ cockpit API stubs
-- NOTE: no global _() here - the real cockpit Lua environment does not have one
class_type = { BTN = 1, TUMB = 2, LEV = 3, MOVABLE_LEV = 4 }
indicator_types = { COMMON = 0 }
render_purpose = { GENERAL = 0, HUD_ONLY_VIEW = 1 }
h_clip_relations = { NULL = 0, COMPARE = 1, REWRITE_LEVEL = 2, INCREASE_LEVEL = 3, INCREASE_IF_LEVEL = 4, DECREASE_LEVEL = 5, DECREASE_IF_LEVEL = 6 }
FOV = 1
function SetScale() end
function GetAspect() return 0.75 end
ELEMENTS = {}
function CreateElement(kind) return { __kind = kind } end
function Add(e)
    assert(e.name, "element without name")
    assert(not ELEMENTS[e.name], "duplicate element name " .. e.name)
    if e.parent_element then assert(ELEMENTS[e.parent_element], "parent not defined before child: " .. e.parent_element .. " <- " .. e.name) end
    if e.controllers then
        assert(type(e.controllers) == "table", "controllers not a table on " .. e.name)
        for _, c in ipairs(e.controllers) do
            local idx = c[2]
            if type(idx) == "number" and c[1] ~= "text_using_parameter" or c[1] == "text_using_parameter" then
                assert(e.element_params and e.element_params[idx + 1], "controller " .. c[1] .. " uses param index " .. tostring(idx) .. " missing on " .. e.name)
            end
        end
    end
    if e.__kind == "ceStringPoly" then assert(fonts and fonts[e.material], "unknown font " .. tostring(e.material) .. " on " .. e.name) end
    if e.__kind == "ceMeshPoly" then
        assert(materials and materials[e.material], "unknown material " .. tostring(e.material) .. " on " .. e.name)
        for _, i in ipairs(e.indices) do assert(e.vertices[i + 1], "bad index on " .. e.name) end
    end
    ELEMENTS[e.name] = e
    LAST_ADDED = e.name
    ELEMENT_COUNT = (ELEMENT_COUNT or 0) + 1
end
function CreateGauge(kind) return {} end
function LoRegisterPanelControls() return {} end

local listened = {}
local function make_dev()
    return {
        listen_command = function(self, c) assert(c, "listen_command(nil)"); listened[c] = true end,
        performClickableAction = function(self, c, v) assert(c, "performClickableAction(nil)") end,
    }
end
local sensor = {
    getPitch = function() return 0.05 end, getRoll = function() return 0.1 end, getHeading = function() return 1.0 end,
    getMagneticHeading = function() return 5.0 end, getSelfCoordinates = function() return -50000, 300, 600000 end,
    getSelfVelocity = function() return 40, 0, 20 end, getTrueHeading = function() return 1.0 end,
}
function get_base_data() return sensor end
function make_default_activity() end
function get_terrain_related_data(n)
    if n == "Airdromes" then return { [1] = { reference_point = { x = -45000, y = 610000 }, code = "UGKO", names = { en = "Kutaisi" } },
                                      [2] = { reference_point = { x = -60000, y = 590000 }, names = { en = "Senaki" } } } end
    return nil
end
function get_mission_route() return { { x = -50000, y = 600000, name = "" }, { x = -40000, y = 620000 }, { x = -30000, y = 640000 } } end
function get_absolute_model_time() return 43210 end
CLOCK = 0; os.clock = function() CLOCK = CLOCK + 1e-7; return CLOCK end      -- the scripts' own time budget (g500_mfd.lua) follows this
function get_model_time() return 123.4 end
function dispatch_action() end
function print_message_to_user() end
function create_sound_host() return { create_sound = function() return { play_continue = function() end, stop = function() end,
    update = function() end, play_once = function() end } end } end

-- ------------------------------------------------------------------ run a script in a fresh environment
local function run(path, setup)
    local env = fresh_env()
    if setup then setup(env) end
    local f = assert(loadfile(path))
    setfenv(f, env)
    f()
    return env
end

local total_errors = 0
local function try(label, fn)
    local ok, err = pcall(fn)
    if ok then print("  ok   " .. label) else total_errors = total_errors + 1; print("  FAIL " .. label .. ": " .. tostring(err)) end
end

TEXT_PARAMS = {}
ALL_ELEMENTS = {}
print("== indicator pages")
-- load materials/fonts once (globals used by pages)
local menv = run(SCRIPTS .. "materials.lua")
materials, fonts = menv.materials, menv.fonts
-- DCS keeps both in one list, and all displays share one stencil buffer
try("no font has the name of a material", function() for n in pairs(fonts) do assert(not materials[n], n) end end)
local CLIP_OWNER = {}
for _, page in ipairs({ "PFD", "MFD", "GNS430", "GTX330", "SL40" }) do
    try(page, function()
        ELEMENTS = {}; ELEMENT_COUNT = 0
        run(SCRIPTS .. "Indicators/" .. page .. "/page.lua", function(e)
            e.dofile = function(p)
                if string.find(p, "_stub_common") then return end
                local f = assert(loadfile(p)); setfenv(f, e); return f()
            end
        end)
        print("     elements: " .. ELEMENT_COUNT)
        for n, e in pairs(ELEMENTS) do
            if (e.h_clip_relation or 0) ~= 0 and e.__kind ~= "ceSimple" then
                local up = (e.h_clip_relation == 3 or e.h_clip_relation == 4) and 1 or 0
                for l = e.level, e.level + up do
                    assert((CLIP_OWNER[l] or page) == page, "clipping level " .. l .. " of " .. n .. " belongs to " .. tostring(CLIP_OWNER[l]))
                    CLIP_OWNER[l] = page
                end
            end
        end
        for n, e in pairs(ELEMENTS) do
            ALL_ELEMENTS[#ALL_ELEMENTS + 1] = e
            if e.formats then
                local prm = e.element_params and e.element_params[1]
                assert(type(prm) == "string", "text element without parameter: " .. n)
                TEXT_PARAMS[prm] = true
                -- the gate must be the first controller so an unset (numeric) parameter is never printed
                assert(e.element_params[2] == "DA20_TXT_READY", "text element without DA20_TXT_READY gate: " .. n)
                assert(e.controllers[1][1] == "parameter_in_range" and e.controllers[1][2] == 1, "gate not first on " .. n)
                for _, f in ipairs(e.formats) do assert(f == "%s", "non-string format on " .. n) end
            end
        end
    end)
    try(page .. "/init", function() run(SCRIPTS .. "Indicators/" .. page .. "/init.lua", function(e)
        e.dofile = function(p) if string.find(p, "_stub_common") then return end end end) end)
end


-- numeric controllers must never read a string (text) parameter
try("no numeric controller on a text parameter", function()
    for _, e in ipairs(ALL_ELEMENTS) do
        for _, c in ipairs(e.controllers or {}) do
            if c[1] ~= "text_using_parameter" and type(c[2]) == "number" and e.element_params then
                local prm = e.element_params[c[2] + 1]
                assert(not TEXT_PARAMS[prm], c[1] .. " on " .. e.name .. " reads text parameter " .. tostring(prm))
            end
        end
    end
end)

-- the list the devices use to pre-set every text parameter must match the pages exactly
do
    local names = {}
    for n in pairs(TEXT_PARAMS) do names[#names + 1] = n end
    table.sort(names)
    local path = SCRIPTS .. "Systems/da20_text_params.lua"
    if WRITE_TEXT_PARAMS then
        local f = assert(io.open(path, "w"))
        f:write("-- GENERATED by tools/lua_smoke.lua --write-text-params: every string parameter printed on a display\n")
        f:write("DA20_TEXT_PARAMS = {\n")
        for _, n in ipairs(names) do f:write('    "' .. n .. '",\n') end
        f:write("}\n")
        f:close()
        print("     wrote " .. path .. " (" .. #names .. " names)")
    end
    try("text parameter list", function()
        local env = {}
        local f = assert(loadfile(path)); setfenv(f, env); f()
        local listed = {}
        for _, n in ipairs(env.DA20_TEXT_PARAMS) do listed[n] = true end
        for _, n in ipairs(names) do assert(listed[n], "missing from da20_text_params.lua: " .. n) end
        for n in pairs(listed) do assert(TEXT_PARAMS[n], "stale name in da20_text_params.lua: " .. n) end
        print("     text parameters: " .. #names)
    end)
end

for _, birth in ipairs({ "GROUND_COLD", "GROUND_HOT", "AIR_HOT" }) do
    BIRTH = birth
    print("== devices, birth " .. birth)
    -- first frame: devices are created (top-level code only), then the displays draw
    try("text params are strings at first draw", function()
        PARAMS = {}
        for _, dev in ipairs({ "elec", "engine_ctrl", "flight_ctrl", "stby", "gns430", "g500", "audio_panel", "xpdr", "sounds", "clock", "sl40", "elt", "autostart" }) do
            run(SCRIPTS .. "Systems/" .. dev .. ".lua", function(e) e.GetSelf = make_dev end)
        end
        assert(PARAMS.DA20_TXT_READY == 1, "DA20_TXT_READY not set")
        for n in pairs(TEXT_PARAMS) do assert(type(PARAMS[n]) == "string", n .. " is not a string at first draw") end
        listened = {}
    end)
    PARAMS = { DA20_BUS_V = 13.8, DA20_AV_BUS_V = 13.8, DA20_RPM = 900, DA20_IAS_KT = 80, DA20_ALT_FT = 2500, DA20_FLAP_POS = 0.5,
               DA20_VS_FPM = 300, DA20_OAT_C = 12, DA20_TAS_KT = 84, DA20_SLIP = 0.1, DA20_PALT_FT = 2600, DA20_STBY_ALT_FT = 2500 }
    for _, dev in ipairs({ "elec", "engine_ctrl", "flight_ctrl", "stby", "gns430", "g500", "audio_panel", "xpdr", "sounds", "clock", "sl40", "elt", "autostart" }) do
        try(dev, function()
            CUR_DEV = nil
            local env = run(SCRIPTS .. "Systems/" .. dev .. ".lua", function(e) e.GetSelf = make_dev end)
            CUR_DEV = dev
            if env.post_initialize then env.post_initialize() end
            for i = 1, 60 do if env.update then env.update() end end
            -- fire every command the device listens to with typical values
            for c, _ in pairs(listened) do
                for _, v in ipairs({ 1, 0, 0.05, -0.05, 0.5, 0.25 }) do env.SetCommand(c, v) end
            end
            for i = 1, 60 do if env.update then env.update() end end
            listened = {}
            CUR_DEV = nil
        end)
    end
end

-- ------------------------------------------------------------------ shared cockpit: which parameters travel between the two seats
do
    local path = SCRIPTS .. "Systems/da20_link_params.txt"
    -- the PFD's speed and altitude figures, ball and vertical speed, both horizons, standby airspeed, altimeter and compass: each seat works them out itself (tapes(), horizon() in g500.lua, right_horizon() in stby.lua)
    PFD_OWN = {}
    for n in ("PFD_IAS PFD_IAS_TREND PFD_IAS_ONES PFD_IAS_T PFD_IAS_H PFD_IAS_DRUM PFD_IAS_COL PFD_ALT PFD_ALT_ABS PFD_ALT_NEG PFD_ALT_TENS PFD_ALT_H PFD_ALT_K PFD_ALT_TK PFD_ALTBUG_REL PFD_PITCH PFD_ROLL DA20_STBY_ATT_PITCH DA20_STBY_ATT_ROLL PFD_VS PFD_ALT_TREND PFD_SLIP DA20_STBY_ASI DA20_STBY_ALT_100 DA20_STBY_ALT_1000 DA20_STBY_ALT_10000 DA20_COMPASS"):gmatch("%S+") do PFD_OWN[n] = true end
    -- the map picture of the G500 and the way it moves: each computer draws it itself (Systems/MFD/cells.lua, view.lua)
    for n in ("MFD_SX MFD_SY MFD_ROT MFD_UNR MFD_MX MFD_MY MFD_OX MFD_OY MFD_OWNR MFD_CARD MFD_CARDU MFD_TROT MFD_TUNR"):gmatch("%S+") do PFD_OWN[n] = true end
    function OWN_PICTURE(n) return PFD_OWN[n] or n:find("^MB%d+_") or n:find("^DA20_TXW_") end
    local LOCAL = { DA20_LUA_ALIVE = true, DA20_TXT_READY = true, DA20_PTT_SEQ = true, DA20_PTT_KEY = true, DA20_SL40_MEM = true, DA20_NIGHT = true, DA20_LINK_MODE = true, DA20_VLOC_ID = true }
    local DEVS = { elec = "ELEC", engine_ctrl = "ENGINE_CTRL", flight_ctrl = "FLIGHT_CTRL", g500 = "G500", stby = "STBY", gns430 = "GNS430",
                   audio_panel = "AUDIO_PANEL", xpdr = "XPDR", sl40 = "SL40", elt = "ELT", autostart = "AUTOSTART" }
    -- parameters named in the scripts of these devices, also in branches this test does not reach
    local function named(file)
        local f = assert(io.open(SCRIPTS .. "Systems/" .. file .. ".lua")); local s = f:read("*a"); f:close()
        local t = {}
        for fn, n in s:gmatch("([%w_]+)%(%s*\"([%u][%u%d_]+)\"%s*[,%)]") do if fn == "pset" or fn == "tset" or fn == "set_vis" then t[n] = fn end end
        for n in s:gmatch("P%(\"([%u][%u%d_]+)\"%):set") do t[n] = "P" end
        return t
    end
    local num, txt = {}, {}
    for n in pairs(TEXT_PARAMS) do if not OWN_PICTURE(n) then txt[n] = true end end
    for n, by in pairs(SET_BY) do
        for d in pairs(by) do
            if DEVS[d] and not LOCAL[n] and not OWN_PICTURE(n) and not n:find("^LNK_[CA]_") and not n:find("^DA20_OBJ_") and not n:find("^DA20_FPL_") and not n:find("^DA20_LUA_") then
                if SET_TYPES[n].string then txt[n] = true else num[n] = true end
            end
        end
    end
    local missed = {}
    for _, f in ipairs({ "elec", "engine_ctrl", "flight_ctrl", "g500", "g500_mfd", "g500_traffic", "MFD/draw", "MFD/map", "MFD/pages", "MFD/setup", "MFD/view", "MFD/taxi", "stby", "gns430", "gns_approach", "GNS/draw", "GNS/geo", "GNS/legs", "GNS/map", "GNS/pages", "audio_panel", "xpdr", "sl40", "elt" }) do
        for n, fn in pairs(named(f)) do
            if not LOCAL[n] and not OWN_PICTURE(n) and not num[n] and not txt[n] and not n:find("^DA20_FPL_") and not n:find("^DA20_LUA_") then
                missed[#missed + 1] = n .. " (" .. fn .. ", " .. f .. ")"
                if fn == "tset" then txt[n] = true else num[n] = true end
            end
        end
    end
    -- everything the displays draw, even if this test never made a device write it (symbols of a map, traffic ...)
    local own = { DA20_TXT_READY = true, DA20_NIGHT = true }
    local cpp = io.open(MOD .. "/../../efm/src/dcs_api.cpp")
    for n in pairs(PFD_OWN) do own[n] = true end
    if cpp then for n in cpp:read("*a"):gmatch('po_%w+{"([%w_]+)"}') do own[n] = true end cpp:close() end
    for _, e in ipairs(ALL_ELEMENTS) do
        for _, n in ipairs(e.element_params or {}) do if not own[n] and not OWN_PICTURE(n) then num[n] = true end end
    end
    for n in pairs(txt) do num[n] = nil end
    local env = fresh_env()
    env.dofile(SCRIPTS .. "command_defs.lua"); env.dofile(SCRIPTS .. "Systems/da20_link_cmds.lua")
    for c in pairs(env.DA20_LINK_POS) do num["LNK_P" .. c] = true end
    local l = {}
    for n in pairs(num) do l[#l + 1] = ">n " .. n end
    for n in pairs(txt) do l[#l + 1] = (n:find("^GNS_R%d+_%d$") and ">t " or ">s ") .. n end
    for _, d in pairs(DEVS) do l[#l + 1] = "<s LNK_C_" .. d end
    table.sort(l)
    if WRITE_TEXT_PARAMS then
        local f = assert(io.open(path, "wb"))
        f:write("# GENERATED by tools/lua_smoke.lua: cockpit parameters shared between the two seats (> left to right, < right to left; n number, s text, t map row)\n")
        f:write(table.concat(l, "\n") .. "\n"); f:close()
        print("     wrote " .. path)
    end
    try("shared cockpit parameter list", function()
        local f = assert(io.open(path)); local have = {}
        for s in f:lines() do if s:sub(1, 1) ~= "#" then have[s] = true end end
        f:close()
        for _, s in ipairs(l) do assert(have[s], "missing from da20_link_params.txt: " .. s); have[s] = nil end
        for s in pairs(have) do error("stale line in da20_link_params.txt: " .. s) end
        print("     shared parameters: " .. #l .. (#missed > 0 and ("; only named, not reached by the test: " .. table.concat(missed, ", ")) or ""))
    end)
    SHARED = {}
    for _, s in ipairs(l) do SHARED[s:sub(4)] = true end
end

-- SHARED COVERAGE: everything a display shows must reach the right seat (or come from its own flight model / clock)
try("displays covered by the shared cockpit list", function()
    local own = { DA20_TXT_READY = true, DA20_NIGHT = true }
    local f = io.open(MOD .. "/../../efm/src/dcs_api.cpp")
    for n in pairs(PFD_OWN) do own[n] = true end
    if f then for n in f:read("*a"):gmatch('po_%w+{"([%w_]+)"}') do own[n] = true end f:close() end
    local miss, seen = {}, {}
    for _, e in ipairs(ALL_ELEMENTS) do
        for _, n in ipairs(e.element_params or {}) do
            if not SHARED[n] and not own[n] and not OWN_PICTURE(n) and not seen[n] then seen[n] = true; miss[#miss + 1] = n end
        end
    end
    table.sort(miss)
    assert(#miss == 0, #miss .. " display parameters are not shared: " .. table.concat(miss, " "))
end)

try("text params only ever set to strings", function()
    for n in pairs(TEXT_PARAMS) do
        local t = SET_TYPES[n] or {}
        for ty in pairs(t) do assert(ty == "string", n .. " was set to a " .. ty) end
    end
end)

print("== cockpit definition files")
try("device_init", function() run(SCRIPTS .. "device_init.lua", function(e)
    e.dofile = function(p)
        if string.find(p, "_stub_common") then return end
        local f = assert(loadfile(p)); setfenv(f, e); return f()
    end end) end)
try("clickabledata", function()
    local env = run(SCRIPTS .. "clickabledata.lua")
    local n = 0
    for k, v in pairs(env.elements) do
        n = n + 1
        assert(v.device and v.action and v.action[1], "bad clickable " .. k)
        for _, a in ipairs(v.action) do assert(type(a) == "number", "action not a number in " .. k) end
    end
    print("     clickables: " .. n)
end)
try("mainpanel_init", function() run(SCRIPTS .. "mainpanel_init.lua") end)

print("== input profiles")
for _, kind in ipairs({ "joystick", "keyboard" }) do
    try(kind, function()
        local env = fresh_env()
        env.folder = MOD .. "/Input/DA20-C1/" .. kind .. "/"
        env._ = function(s) return s end
        env.external_profile = function() return { keyCommands = {}, axisCommands = {} } end
        env.join = function(a, b) for _, v in ipairs(b) do a[#a + 1] = v end end
        env.defaultDeviceAssignmentFor = function() return {} end
        setmetatable(env, { __index = function(t, k)
            local v = rawget(_G, k); if v ~= nil then return v end
            if type(k) == "string" and string.sub(k, 1, 8) == "iCommand" then return 1 end
            return nil end })
        local f = assert(loadfile(MOD .. "/Input/DA20-C1/" .. kind .. "/default.lua"))
        setfenv(f, env)
        local res = f()
        for _, b in ipairs(res.keyCommands) do
            assert(b.down ~= nil, "binding without down: " .. tostring(b.name))
            if b.cockpit_device_id then assert(type(b.cockpit_device_id) == "number", "bad device for " .. b.name) end
        end
        for _, b in ipairs(res.axisCommands) do assert(b.action ~= nil, "axis without action: " .. tostring(b.name)) end
        print("     key bindings " .. #res.keyCommands .. ", axes " .. #res.axisCommands)
    end)
end

-- the map picture of the G500: a made-up terrain; it must be complete within a second, then ask for new ground only as the aircraft moves on
try("g500 map picture", function()
    local calls = 0
    package.loaded.terrain = nil
    package.preload.terrain = function() return { GetHeight = function(x, z) calls = calls + 1; return 300 + (x % 1000) end,
                                                  GetSurfaceType = function() return "land" end } end
    PARAMS = { DA20_BUS_V = 13.8, DA20_AV_BUS_V = 13.8, DA20_ALT_FT = 2500 }
    local birth_was = BIRTH
    BIRTH = "GROUND_HOT"                -- hot start: no start-up pages, Navigation Map 1
    local env = run(SCRIPTS .. "Systems/g500.lua", function(e) e.GetSelf = make_dev end)
    BIRTH = birth_was
    if env.post_initialize then env.post_initialize() end
    env.get_param_handle("DA20_GPS_POS"):set(1)          -- (the map needs the GNS 430's position)
    local function run(k) for i = 1, k do CLOCK = CLOCK + 0.02; env.update() end end
    run(100)
    local seen, drawn, fine = env.CELLS.state()
    assert(not env.CELLS.err, env.CELLS.err)
    assert(seen > 20 and drawn == seen, "picture not complete: " .. drawn .. "/" .. seen)
    local rows = 0
    for s = 1, 40 do for r = 1, 32 do local v = PARAMS["MB" .. s .. "_" .. r]; assert(type(v) == "string", "map row is not a text"); if v ~= " " then rows = rows + 1 end end end
    assert(rows >= drawn * 32, "rows without a colour")
    local first = calls
    run(500)
    print(string.format("     map blocks %d (finely %d), looked up for the first picture %d, for ten more seconds %d", seen, fine, first, calls - first))
    assert(calls - first < 40000, "the same ground is asked for again and again")
    -- the game falls behind and catches up: hardly any real time passes between the frames, so the map must hold back
    first = calls; for i = 1, 500 do CLOCK = CLOCK + 0.0001; env.update() end
    assert(calls - first < 6000, "the map works on although the game is behind")
    package.preload.terrain = nil
    package.loaded.terrain = nil
end)

print(total_errors == 0 and "ALL OK" or ("ERRORS: " .. total_errors))
os.exit(total_errors == 0 and 0 or 1)
