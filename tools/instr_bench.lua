-- Bench for the small instruments (GTX 330, SL40, GMA 340, ELT, standby instruments): runs their device files with simulated parameters.
-- lua5.1 tools/instr_test.lua mod/DA20-C1 [folder for pictures: parameter files for page_render.py]
local S = MOD .. "/Cockpit/Scripts/"
local function fresh() return { DA20_BUS_V = 13.8, DA20_AV_BUS_V = 13.8, DA20_WOW = 0, DA20_PALT_FT = 4520, DA20_VS_FPM = 0, DA20_OAT_C = 7, DA20_COM1_PWR = 1, DA20_NX = 0, DA20_NY = 1, DA20_NZ = 0, } end
PARAMS = {}
NOW = 0
BIRTH = BIRTH or "AIR_HOT"
ATT = { pitch = 0, roll = 0, hdg = 0 }
local real_dofile = dofile
function world(file, name)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.LockOn_Options = { script_path = S, common_script_path = "_stub/", init_conditions = { birth_place = BIRTH } }
    local clicks = {}
    env.CLICKS = clicks
    local self = { listen_command = function() end, performClickableAction = function(_, c, v) clicks[c] = v; if env.SetCommand then env.SetCommand(c, v) end end }
    env.GetSelf = function() return self end
    env.make_default_activity = function(dt) env.DT_ = dt end
    env.get_param_handle = function(n) return { set = function(_, v) PARAMS[n] = v end, get = function() local v = PARAMS[n]; if v == nil then return 0 end return v end } end
    env.get_base_data = function() return { getPitch = function() return ATT.pitch end, getRoll = function() return ATT.roll end, getMagneticHeading = function() return ATT.hdg end,
        getHeading = function() return ATT.hdg end, getSelfCoordinates = function() return -280000, 700, 640000 end, getSelfVelocity = function() return 50, 0, 0 end } end
    env.get_model_time = function() return NOW end
    env.get_absolute_model_time = function() return 36000 + NOW end
    env.print_message_to_user = function() end
    env.dofile = function(p) if string.find(p, "_stub") then return end local f = assert(loadfile(p)); setfenv(f, env); return f() end
    local f = assert(loadfile(S .. "Systems/" .. file)); setfenv(f, env); f()
    env.NAME, env.ACC = name, 0
    if env.post_initialize then env.post_initialize() end
    return env
end
DEV = {}
function begin(list) PARAMS, DEV, NOW = fresh(), {}, 0; ATT = { pitch = 0, roll = 0, hdg = 0 }; start(list) end
function start(list) for n, f in pairs(list) do DEV[n] = world(f, n) end end
function run(s, hook)
    local n = math.floor(s / 0.01 + 0.5)
    for _ = 1, n do
        NOW = NOW + 0.01
        if hook then hook() end
        for _, e in pairs(DEV) do e.ACC = e.ACC + 0.01; if e.ACC >= e.DT_ - 1e-9 then e.ACC = e.ACC - e.DT_; e.update() end end
    end
end
function cmd(dev, name, v) local e = DEV[dev]; local c = e.device_commands[name]; assert(c, name); e.SetCommand(c, v) end
function key(dev, name, hold) cmd(dev, name, 1); run(hold or 0.1); cmd(dev, name, 0); run(0.12) end
function turn(dev, name, n) for _ = 1, math.abs(n) do cmd(dev, name, n > 0 and 1 or -1); run(0.02) end run(0.1) end
local fails = 0
function check(ok, what) if not ok then fails = fails + 1; print("FAILED: " .. tostring(what)) end end
function txt(n) local s = PARAMS[n]; return type(s) == "string" and (string.gsub(s, "`$", "")) or tostring(s) end
local total = 0
function done(name) print(fails == 0 and "  ok   " .. name or name .. ": " .. fails .. " FAILED"); total = total + fails; fails = 0 end
function finish() print(total == 0 and "ALL OK" or total .. " FAILED"); os.exit(total == 0 and 0 or 1) end
function shot(name)
    if not SHOTS then return end
    local p = {}
    for k, v in pairs(PARAMS) do p[#p + 1] = string.format("%q:%s", k, type(v) == "number" and string.format("%.7g", v) or '"' .. string.gsub(string.gsub(v, "\\", "\\\\"), '"', '\\"') .. '"') end
    local f = io.open(SHOTS .. "/" .. name .. ".json", "w"); f:write("{" .. table.concat(p, ",") .. "}"); f:close()
end
