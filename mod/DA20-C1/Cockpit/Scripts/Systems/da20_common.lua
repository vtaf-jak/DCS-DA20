-- shared helpers for the DA20-C1 cockpit devices
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

DA20_BIRTH = LockOn_Options.init_conditions.birth_place   -- "GROUND_COLD", "GROUND_HOT", "AIR_HOT"

function da20_is_hot()
    return DA20_BIRTH == "GROUND_HOT" or DA20_BIRTH == "AIR_HOT"
end

function da20_in_air()
    return DA20_BIRTH == "AIR_HOT"
end

function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function wrap360(a)
    a = a % 360
    if a < 0 then a = a + 360 end
    return a
end

function wrap180(a)
    a = wrap360(a)
    if a > 180 then a = a - 360 end
    return a
end

-- DCS turns a parameter string that Lua could read as a number ("1200", " 85", "118.000") back into a NUMBER,
-- and a display that prints a number with "%s" crashes the game. Such strings get a trailing "`", a blank
-- zero-width glyph in da20_font, so they stay strings and look unchanged.
DA20_STR_GUARD = "`"
function da20_keep_string(v)
    if type(v) == "string" then
        if v == "" then return " " end
        if tonumber(v) ~= nil then return v .. DA20_STR_GUARD end
    end
    return v
end

local handles = {}
function P(name)
    local h = handles[name]
    if not h then
        local raw = get_param_handle(name)
        h = {
            set = function(self, v) raw:set(da20_keep_string(v)) end,
            get = function(self) return raw:get() end,
        }
        handles[name] = h
    end
    return h
end

function pget(name, default)
    local v = P(name):get()
    if v == nil then return default or 0 end
    return v
end

function pset(name, value)
    P(name):set(value)
end

-- click sound request (played by the SOUNDS device)
function da20_click()
    pset("DA20_CLICK_SEQ", pget("DA20_CLICK_SEQ") + 1)
end

function bus_volts() return pget("DA20_BUS_V") end
function bus_ok() return pget("DA20_BUS_V") > 9.0 end
function av_ok() return pget("DA20_AV_BUS_V") > 9.0 end
function cb_in(name) return pget("DA20_CB_" .. name .. "_PULLED") < 0.5 end

-- two position toggles: clickable delivers new arg value (0/1)
function as_bool(value) return value > 0.5 end

-- Text shown on the glass displays comes from STRING parameters, printed with "%s". DCS creates every
-- parameter as the number 0, and printing a number with "%s" crashes the game, so before any display is
-- drawn every text parameter is turned into a (non-numeric) string here (each device loads this file).
-- The displays also hide their text until DA20_TXT_READY = 1 (see Indicators/da20_ind_defs.lua).
dofile(LockOn_Options.script_path .. "Systems/da20_text_params.lua")
for _, name in ipairs(DA20_TEXT_PARAMS) do
    P(name):set(" ")        -- unconditionally: a single space, never "" and never numeric
end
P("DA20_TXT_READY"):set(1)

-- use this for every text parameter: always stores a string
function tset(name, value)
    if value == nil or value == "" then value = " " end
    P(name):set(tostring(value))
end

-- a solid line on a display from (x1, y1) to (x2, y2) in screen units, cut off at the window x0..x1w, y0..y1w. The page draws it with
-- routeline() (Indicators/da20_ind_defs.lua): bars of fixed lengths, the longest that fits laid once from each end
function pline(name, on, x1, y1, x2, y2, wx0, wx1, wy0, wy1)
    local size = 0
    if on then
        local dx, dy = x2 - x1, y2 - y1
        local t0, t1 = 0, 1
        local function cut(d, q)                -- keeps d * t <= q
            if math.abs(d) < 1e-9 then if q < 0 then t1 = -1 end
            elseif d > 0 then t1 = math.min(t1, q / d)
            else t0 = math.max(t0, q / d) end
        end
        cut(dx, wx1 - x1); cut(-dx, x1 - wx0); cut(dy, wy1 - y1); cut(-dy, y1 - wy0)
        local len = (t1 - t0) * math.sqrt(dx * dx + dy * dy)
        if t1 > t0 and len > 0.0125 then
            size = clamp(math.ceil(math.log(len / 0.0125) / math.log(2)), 1, 8)     -- bar length 0.0125 * 2^(size-1) .. twice that
            pset(name .. "_X", x1 + dx * t0); pset(name .. "_Y", y1 + dy * t0)
            pset(name .. "_EX", x1 + dx * t1); pset(name .. "_EY", y1 + dy * t1)
            pset(name .. "_R", math.atan2(dx, dy))                                  -- clockwise from straight up
        end
    end
    pset(name .. "_K", size)
end

-- shared cockpit (two players)
dofile(LockOn_Options.script_path .. "Systems/da20_link.lua")
