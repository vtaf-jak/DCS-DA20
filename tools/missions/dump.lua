-- lua5.1 dump.lua <lesson.lua>: prints what the mission generator has to know about a lesson (JSON)
local dir = string.match(arg[0], "^(.*)/") or "."
local z3 = { x = 0, y = 0, z = 0 }
land = { getHeight = function() return 0 end }
timer = { getTime = function() return 0 end, scheduleFunction = function() end }
trigger = { misc = { getUserFlag = function() return 0 end }, action = setmetatable({}, { __index = function() return function() end end }) }
atmosphere, world, missionCommands, Airbase, Unit = {}, {}, {}, {}, {}
dofile(dir .. "/lib.lua"); local f = assert(io.open(arg[1])); local part = string.match(f:read("*a"), 'use = "(%w+)"'); f:close()
if part then dofile(dir .. "/part_" .. part .. ".lua") end
dofile(arg[1])
VARS = {}
CFLAG, HL = setmetatable({}, { __index = function() return 1 end }), {}
local a = MISSION.air
local d = { t = 0, x = a and a.x or 0, y = 0, z = a and a.z or 0, hdg = a and a.hdg or RUNWAYS[MISSION.base].crs, alt = 0 }
lesson(d)
local function js(v)
    if type(v) == "table" then
        if #v > 0 then local t = {}; for _, x in ipairs(v) do t[#t + 1] = js(x) end return "[" .. table.concat(t, ",") .. "]" end
        local t = {}; for k, x in pairs(v) do if type(x) ~= "function" then t[#t + 1] = js(tostring(k)) .. ":" .. js(x) end end
        return "{" .. table.concat(t, ",") .. "}"
    elseif type(v) == "string" then return '"' .. v:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n") .. '"' end
    return tostring(v)
end
print(js({ mission = MISSION, steps = STEPS, lines = LINES, cond = COND, runways = RUNWAYS }))
