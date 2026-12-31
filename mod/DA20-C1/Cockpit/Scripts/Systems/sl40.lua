-- SL40 VHF COM (COM 2), after the SL40 User's Guide 560-0954-02 Rev. G:
--   one line of 16 characters (5 x 7 dots): active frequency left, standby right behind an "s". Two decimals are shown, tuning is in 25 kHz steps
--   knob left: off / volume; pulled (a click): squelch off.   Knob right: large = MHz / list / page, small = kHz / entry / value
--   <->  active and standby change places (not while transmitting)
--   EC   121.50 into the standby, monitor on
--   MON  listen to the standby ("m") while the active is watched; the arrow points at the one that is heard. Held 3 s: system functions
--   RCL  recall: LST last eight active ones, MEM eight of your own, WTH weather channels (receive only, "x"). Large knob = list, small = entry;
--        <-> makes it active, RCL puts it in the standby, MEM = "Abort RCL" leaves everything as it was. (REM, a list from a GPS, is not connected)
--   MEM  stores the standby. In the MEM list: Remove, Replace or Abort RCL (large knob, MEM does it); held 2 s: give it a name of six letters
-- The active frequency tunes a real DCS radio (Systems/dcs_radio, efm/src/radio_link.cpp): ATC answers on it when COM2 MIC is selected on the GMA 340.
-- With MON the DCS radio listens to the standby, but only while the microphone is on COM1: DCS would call out on it otherwise.
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")
local dev = da20_link_dev(GetSelf())
local DT = 0.05
make_default_activity(DT)

local EPS = 0.004
local act, sby = 124.000, 121.500
local vol, open = 0.0, false             -- volume knob; squelch off
local mon = false
local lst = {}                           -- used before, the latest first
local mem = { { f = 118.100 }, { f = 119.700 }, { f = 121.500 }, { f = 122.800 }, { f = 123.450 } }      -- f = MHz, id = name
local WTH = { { f = 162.400 }, { f = 162.425 }, { f = 162.450 }, { f = 162.475 }, { f = 162.500 }, { f = 162.525 }, { f = 162.550 } }
local LISTS = { "LST", "MEM", "WTH" }
local mode = nil                         -- nil frequencies, "rcl" recall, "edit" remove / replace / abort, "id" name, "sys" system functions
local list, idx, opt = 1, 1, 1
local full = false                       -- (edit) came here because the memory is full
local ids, idc, idp = 1, nil, 1          -- naming: step 1 which, 2 letters, 3 done?; the six letters; the place
local page = 1
local SYS = { hp = 0, sq1 = 64, sq2 = 64, tx = 3, ic = 100, st = 0, lo = 0, hi = 50 }
local msg, msg_t = nil, 0
local boot_t = -1
local tune_seq = nil
local t = 0
local down = {}                          -- keys held: when pressed
local tx, tx0, stuck = false, nil, false -- transmitting, since when, given up after 35 s
local busy = 0                           -- the active frequency is the one listened to until then (an answer to our call is expected)
local hear_sby = false
local loaded, dirty = false, 0

local CMDS = { "sl40_vol", "sl40_flip", "sl40_ec", "sl40_mon", "sl40_rcl", "sl40_mem", "sl40_knob_out", "sl40_knob_in", "sl40_squelch" }
for _, c in ipairs(CMDS) do dev:listen_command(device_commands[c]) end

local function weather(f) return f > 137 end
local function fmt(f) return string.format("%6.2f", math.floor(f * 100 + 0.02) / 100) end       -- (121.725 is shown as 121.72)
local function same(a, b) return math.abs(a - b) < EPS end
local function step_mhz(f, s)
    local mhz = math.floor(f + 1e-6)
    local khz = f - mhz
    mhz = mhz + s
    if mhz > 136 then mhz = 118 elseif mhz < 118 then mhz = 136 end
    return mhz + khz
end
local function step_khz(f, s)
    local mhz = math.floor(f + 1e-6)
    return mhz + (math.floor((f - mhz) / 0.025 + 0.5) + s) % 40 * 0.025
end
local function changed() dirty = 3 end                      -- written to the memory a moment later

local function entries() local n = LISTS[list]; return n == "LST" and lst or (n == "MEM" and mem or WTH) end
local function entry() return entries()[idx] end
local function set_active(f)
    if same(f, act) then return end
    for i = #lst, 1, -1 do if same(lst[i].f, act) or same(lst[i].f, f) then table.remove(lst, i) end end
    table.insert(lst, 1, { f = act })
    while #lst > 8 do table.remove(lst) end
    act = f
    changed()
end
local function store(f)                                      -- false: no room
    for _, m in ipairs(mem) do if same(m.f, f) then return true end end
    if #mem >= 8 then return false end
    mem[#mem + 1] = { f = f }
    table.sort(mem, function(a, b) return a.f < b.f end)
    changed()
    return true
end
local function leave() mode, full = nil, false end
local function recall() mode, list, idx, full = "rcl", 1, 1, false; if #lst == 0 then list = 2 end end

-- ------------------------------------------------------------------ what the MEM key does in the different places
local function options()
    if LISTS[list] ~= "MEM" or #mem == 0 then return { "Abort RCL" } end
    return { "Remove", "Replace", "Abort RCL" }
end
local function mem_key()
    if mode == nil then
        if store(sby) then msg, msg_t = "Stored    " .. fmt(sby), 1.5
        else mode, list, idx, opt, full = "edit", 2, 1, 2, true; msg, msg_t = fmt(act) .. " MEM Full ", 2.0 end
    elseif mode == "rcl" then mode, opt = "edit", 1
    elseif mode == "edit" then
        local what = options()[opt]
        if what == "Remove" then
            table.remove(mem, idx); idx = math.max(1, math.min(idx, #mem)); changed()
            mode, full = "rcl", false
        elseif what == "Replace" then
            local f = sby
            table.remove(mem, idx)
            store(f)
            for i, m in ipairs(mem) do if same(m.f, f) then idx = i end end
            mode, full = "rcl", false
        else leave() end
    elseif mode == "id" then
        if ids == 1 and mem[idx] then
            idc, idp, ids = {}, 1, 2
            local s = mem[idx].id or ""
            for i = 1, 6 do local c = string.sub(s, i, i); idc[i] = (c == "" or c == " ") and "_" or c end
        elseif ids == 2 then
            local s = string.gsub(table.concat(idc), "_+$", "")
            mem[idx].id = s ~= "" and (string.gsub(s, "_", " ")) or nil
            ids, opt = 3, 1
            changed()
        else if opt == 2 then mode = "rcl" else ids = 2 end end
    elseif mode == "sys" then leave() end
end

local ABC = "_ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-/"
local PAGES = {
    { "SW VER      1.05" },
    { "RFLvl      ", nil, function() return string.format("  %03d", sl_rf()) end },
    { "NOISE      ", nil, function() return string.format("  %03d", sl_noise()) end },
    { "Hdphone Lvl", "hp", nil, 255 }, { "Mic1 Sqlch ", "sq1", nil, 127 }, { "Mic2 Sqlch ", "sq2", nil, 127 },
    { "Transmit ", "tx", function() return ({ "Mic 1  ", "Mic 2  ", "Mic1+2 " })[SYS.tx] end, 3, 1 },
    { "Intcom Lvl ", "ic", nil, 255 }, { "Sidton Lvl ", "st", nil, 255 }, { "Lo Dsp Lvl ", "lo", nil, 50 }, { "Hi Dsp Lvl ", "hi", nil, 50 },
}
-- signal and noise of the frequency listened to (made up: DCS tells neither)
local jitter = 0
function sl_signal() return (tx or (pget("DA20_ELT_TX") > 0.5 and same(hear_sby and sby or act, 121.5))) end
function sl_rf() return math.floor((sl_signal() and 226 or 24) + 6 * jitter) end
function sl_noise() return math.floor((sl_signal() and 14 or 172) + 5 * jitter) end

local function knob(outer, s)
    if mode == nil then
        if weather(sby) then sby = outer and (s > 0 and 118 or 136) or 118.0
        else sby = outer and step_mhz(sby, s) or step_khz(sby, s) end
        changed()
    elseif mode == "rcl" then
        if outer then list, idx = (list - 1 + s) % #LISTS + 1, 1
        else local n = #entries(); if n > 0 then idx = (idx - 1 + s) % n + 1 end end
    elseif mode == "edit" then
        if outer then opt = (opt - 1 + s) % #options() + 1 elseif #entries() > 0 then idx = (idx - 1 + s) % #entries() + 1 end
    elseif mode == "id" then
        if ids == 1 then if #mem > 0 then idx = (idx - 1 + s) % #mem + 1 end
        elseif ids == 2 then
            if outer then idp = (idp - 1 + s) % 6 + 1
            else local k = string.find(ABC, idc[idp], 1, true) or 1; k = (k - 1 + s) % #ABC + 1; idc[idp] = string.sub(ABC, k, k) end
        elseif outer then opt = 3 - opt end
    elseif mode == "sys" then
        if outer then page = (page - 1 + s) % #PAGES + 1
        else
            local p = PAGES[page]
            if p[2] then
                local lo, hi = p[5] or 0, p[4]
                SYS[p[2]] = hi == 3 and (SYS[p[2]] - 1 + s) % 3 + 1 or math.max(lo, math.min(hi, SYS[p[2]] + s * (hi > 60 and 5 or 1)))
                changed()
            end
        end
    end
end

function post_initialize()
    vol = da20_is_hot() and 0.7 or 0.0
    dev:performClickableAction(device_commands.sl40_vol, vol, false)
end

-- short press of the two keys that can be held
local function mon_key() if mode == "sys" then leave() else mon = not mon; changed() end end
local HOLD = { [device_commands.sl40_mon] = { 3.0, mon_key, function() mode, page = "sys", 1 end },
               [device_commands.sl40_mem] = { 2.0, mem_key, function() if mode == "rcl" and LISTS[list] == "MEM" and #mem > 0 then mode, ids = "id", 1 else mem_key() end end } }

function SetCommand(command, value)
    local dc = device_commands
    if command == dc.sl40_vol then vol = value; return end
    if command == dc.sl40_squelch then if value > 0.5 then open = not open; da20_click() end return end
    if HOLD[command] and value < 0.5 then
        local d = down[command]; down[command] = nil
        if d and d >= 0 and pget("SL40_PWR") > 0.5 then HOLD[command][2]() end
        return
    end
    if pget("SL40_PWR") < 0.5 then return end
    if command == dc.sl40_knob_out then knob(true, value > 0 and 1 or -1); return
    elseif command == dc.sl40_knob_in then knob(false, value > 0 and 1 or -1); return end
    if value < 0.5 then return end
    da20_click()
    if HOLD[command] then down[command] = t; return end
    if mode == "sys" then leave(); return end
    if command == dc.sl40_flip then
        if tx or stuck then return end                       -- not while transmitting
        local e = (mode == "rcl" or mode == "edit") and entry()
        if e then local old = act; set_active(e.f); if not same(old, act) then sby = old end
        elseif mode == nil then local old = act; set_active(sby); sby = old end
        changed(); leave()
    elseif command == dc.sl40_ec then sby = 121.500; mon = true; changed(); leave()
    elseif command == dc.sl40_rcl then
        if mode == nil then recall()
        elseif mode == "rcl" then local e = entry(); if e then sby = e.f; changed() end leave()
        else mode = "rcl" end
    end
end

-- ------------------------------------------------------------------ kept between flights with the memory of the GNS 430W (GNS/db.lua, number 60)
local function save()
    local m, l = {}, {}
    for i, e in ipairs(mem) do m[i] = string.format("%.3f%s", e.f, e.id and "=" .. e.id or "") end
    for i, e in ipairs(lst) do l[i] = string.format("%.3f", e.f) end
    local s = {}
    for _, k in ipairs({ "hp", "sq1", "sq2", "tx", "ic", "st", "lo", "hi" }) do s[#s + 1] = k .. "=" .. SYS[k] end
    P("DA20_SL40_MEM"):set(string.format("A%.3f;S%.3f;M%s;L%s;Y%s", act, sby, table.concat(m, ","), table.concat(l, ","), table.concat(s, ",")))
end
local function load()
    local s = P("DA20_FPL_60"):get()
    if type(s) ~= "string" or #s < 8 then return end
    s = string.gsub(s, "`$", "")
    local function freq(v) v = tonumber(v); return v and ((v >= 118 and v < 137) or (v > 162.3 and v < 162.6)) and math.floor(v / 0.025 + 0.5) * 0.025 or nil end
    for k, v in string.gmatch(s, "(%u)([^;]*)") do
        if k == "A" then act = freq(v) or act elseif k == "S" then sby = freq(v) or sby
        elseif k == "M" or k == "L" then
            local q = {}
            for e in string.gmatch(v, "[^,]+") do
                local f, id = string.match(e, "^([%d%.]+)=?(.*)$")
                f = freq(f)
                if f and #q < 8 then q[#q + 1] = { f = f, id = id ~= "" and string.sub(id, 1, 6) or nil } end
            end
            if k == "M" then mem = q else lst = q end
        elseif k == "Y" then
            for n, x in string.gmatch(v, "(%w+)=(%d+)") do if SYS[n] then SYS[n] = tonumber(x) end end
            SYS.tx = math.max(1, math.min(3, SYS.tx)); SYS.lo = math.min(50, SYS.lo); SYS.hi = math.min(50, SYS.hi)
        end
    end
end

local function line()
    local blink = t % 1.0 < 0.5
    if boot_t < 2.0 then return "      SL40      " end
    if stuck then return blink and fmt(act) .. " Stuck Mic" or fmt(act) end
    if msg_t > 0 and msg then return msg end
    local a = fmt(act) .. (weather(act) and "x" or " ")
    if mode == "rcl" then
        local e, n = entry(), LISTS[list]
        if not e then return a .. n .. "------" end
        return a .. n .. (e.id and string.format("%-6s", e.id) or fmt(e.f))
    elseif mode == "edit" then
        local what = options()[opt]
        if what == "Abort RCL" then return full and "Abort" or what end
        return string.format("%-10s", what) .. (entry() and fmt(entry().f) or "")
    elseif mode == "id" then
        if ids == 1 then return "Assign ID " .. (mem[idx] and fmt(mem[idx].f) or "") end
        local s = table.concat(idc)
        if ids == 2 and t % 0.6 < 0.25 then s = string.sub(s, 1, idp - 1) .. " " .. string.sub(s, idp + 1) end
        return ((ids == 3 and opt == 2) and "Done      " or "Assign ID ") .. s
    elseif mode == "sys" then
        local p = PAGES[page]
        if p[3] then return p[1] .. p[3]() end
        return p[2] and string.format("%s%5d", p[1], SYS[p[2]]) or p[1]
    end
    if mon then return a .. (hear_sby and ">" or "<") .. " m" .. fmt(sby) end
    return a .. "  s" .. fmt(sby)
end

function update()
    t = t + DT
    if not loaded and pget("DA20_FPL_READY") > 0.5 then loaded = true; load() end
    if loaded and dirty > 0 then dirty = dirty - DT; if dirty <= 0 then save() end end
    if math.floor(t / 0.3) ~= math.floor((t - DT) / 0.3) then jitter = math.random() * 2 - 1 end
    local pwr = av_ok() and cb_in("COM2") and vol > 0.04
    local ready = pwr and boot_t >= 2.0
    pset("SL40_PWR", pwr and 1 or 0)
    for c, h in pairs(HOLD) do if down[c] and down[c] >= 0 and t - down[c] >= h[1] then down[c] = -1; if pwr then da20_click(); h[3]() end end end
    -- the microphone key: transmits while held, gives up after 35 seconds
    local key = ready and pget("DA20_PTT_KEY") > 0.5 and pget("DA20_COM2_TX") > 0.5
    if key then tx0 = tx0 or t else tx0 = nil end
    stuck = key and t - tx0 > 35
    tx = key and not stuck and not weather(act)
    if tx then busy = t + 20 end
    pset("DA20_COM2_TXON", tx and 1 or 0)
    hear_sby = mon and ready and not tx and t >= busy
    local heard = (hear_sby and pget("DA20_COM2_TX") < 0.5) and sby or act
    pset("DA20_COM2_MHZ", heard)
    pset("DA20_COM2_HEARD", hear_sby and sby or act)
    pset("DA20_COM2_VOL", SYS.hp > 0 and (SYS.hp / 255) ^ 1.5 or clamp(vol, 0, 1) ^ 1.5)
    pset("DA20_COM2_PWR", (ready and not weather(heard)) and 1 or 0)
    pset("DA20_COM2_NOISE", (ready and open and not tx) and clamp(vol, 0, 1) or 0)
    -- easy communication: DCS picked the station itself, so show its frequency
    local ts = pget("DA20_COM_TUNE_SEQ")
    if tune_seq and ts ~= tune_seq and (pget("DA20_COM_TUNE_COM") == 2 or pget("DA20_GMA_MIC") == 2) then set_active(pget("DA20_COM_TUNE_MHZ")) end
    tune_seq = ts
    if not pwr then
        boot_t = -1; leave(); down = {}; P("SL40_TXT"):set("")
        pset("DA20_LED_SL40_MON", 0); pset("DA20_LED_SL40_RCL", 0); pset("DA20_LED_SL40_TX", 0)
        return
    end
    if boot_t < 0 then boot_t = 0 end
    boot_t = boot_t + DT
    if msg_t > 0 then msg_t = msg_t - DT end
    P("SL40_TXT"):set(line())
    pset("DA20_LED_SL40_MON", mon and 1 or 0)
    pset("DA20_LED_SL40_RCL", (mode == "rcl" or mode == "edit" or mode == "id") and 1 or 0)
    pset("DA20_LED_SL40_TX", tx and 1 or 0)
    -- brightness: photocell between the lower and the upper display level (0 .. 50); upper level 0 = always the lower one
    local day = 1 - clamp(pget("DA20_DISP_DIM") / 6, 0, 1)
    local b = SYS.hi > 0 and SYS.lo + (SYS.hi - SYS.lo) * day or SYS.lo
    pset("SL40_DIM", math.floor(6 * (1 - clamp(b / 50, 0, 1)) + 0.5))
end

da20_link_install("SL40", DT)
need_to_be_closed = false
