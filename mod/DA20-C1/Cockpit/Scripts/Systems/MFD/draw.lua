-- G500 MFD: texts, bars, lines and map marks. The page (Indicators/MFD/page.lua) has a number of each; these functions put them where they are wanted.
--   UI.T(x, y, text, colour, side)   text on a page (side: nil left, "c" middle, "r" right)     UI.B(x0, x1, y, colour)   bar under a text
--   UI.layer(2)                      from here on in the window over the page                    UI.done(layer)            what was not used again disappears
dofile(LockOn_Options.script_path .. "Indicators/MFD/layout.lua")
UI = {}
local UI, L = UI, MFDL
local floor, max, min, sqrt, atan2 = math.floor, math.max, math.min, math.sqrt, math.atan2
local gsub, rep, sub, char = string.gsub, string.rep, string.sub, string.char

-- ------------------------------------------------------------------ small capitals (units) and signs, code points from 192 (tools/gen_g500_fonts.py)
local SC = {}
for i, c in ipairs({ "A", "B", "C", "D", "E", "F", "G", "H", "I", "K", "L", "M", "N", "P", "S", "T", "U" }) do SC[c] = "\195" .. char(127 + i) end
SIGN = {}
for i, n in ipairs({ "zero", "left", "right", "up", "down", "ok", "no", "climb", "sink", "hleft", "hright" }) do SIGN[n] = "\195" .. char(144 + i) end
function sc(s) return (gsub(s, "%u", SC)) end
local BAR = "\195\157"                                    -- solid block as wide as a letter
local function ulen(s) local _, n = gsub(s, "[\128-\191]", ""); return #s - n end
UI.len = ulen

-- ------------------------------------------------------------------ texts and bars
local pools = {}
local function pool(id, n)
    local q = { max = n, n = 0, was = 0, h = {} }
    for i = 1, n do local p = "MT_" .. id .. i .. "_"; q.h[i] = { S = P(p .. "S"), X = P(p .. "X"), Y = P(p .. "Y"), s = " " } end
    pools[id] = q
end
for lay, t in pairs(L.TEXT) do for c, n in pairs(t) do pool("T" .. lay .. c, n) end end
for lay, t in pairs(L.BARS) do for c, n in pairs(t) do pool("B" .. lay .. c, n) end end
UI.over = {}
local function put(id, x, y, s)
    local q = pools[id]
    if not q or s == "" then return end
    local i = q.n + 1
    if i > q.max then UI.over[id] = (UI.over[id] or 0) + 1 return end
    q.n = i
    local h = q.h[i]
    if h.x ~= x then h.x = x; h.X:set(x) end
    if h.y ~= y then h.y = y; h.Y:set(y) end
    if h.s ~= s then h.s = s; h.S:set(s) end
end
local lay = 1
function UI.layer(n) lay = n end
local ADV = L.ADV
function UI.T(x, y, s, c, side)
    s = tostring(s)
    local w = ulen(s) * ADV
    if side == "r" then x = x - w elseif side == "c" then x = x - w / 2 end
    put("T" .. lay .. (c or "C"), x, y, s)
    return x, w
end
function UI.B(x0, x1, y, c) put("B" .. lay .. (c or "C"), x0, y, rep(BAR, max(1, floor((x1 - x0) / ADV + 0.5)))) end
-- a value: with the cursor on it black on cyan
function UI.F(x, y, s, on, side, c)
    if not on then return UI.T(x, y, s, c or "C", side) end
    local w = ulen(s) * ADV
    if side == "r" then x = x - w elseif side == "c" then x = x - w / 2 end
    put("B" .. lay .. "C", x, y, rep(BAR, ulen(s)))
    put("T" .. lay .. "K", x, y, s)
    return x, w
end
-- typing: the letter at pos black on cyan
function UI.E(x, y, s, pos)
    put("B" .. lay .. "C", x + (pos - 1) * ADV, y, BAR)
    local ch = sub(s, pos, pos)
    if ch ~= " " and ch ~= "_" and ch ~= "" then put("T" .. lay .. "K", x + (pos - 1) * ADV, y, ch) end
    UI.T(x, y, sub(s, 1, pos - 1) .. " " .. sub(s, pos + 1), "C")
end
function UI.done(n)
    for id, q in pairs(pools) do
        if sub(id, 2, 2) == tostring(n) then
            for i = q.n + 1, q.was do local h = q.h[i]; if h.s ~= " " then h.s = " "; h.S:set(" ") end end
            q.peak = max(q.peak or 0, q.n)
            q.was, q.n = q.n, 0
        end
    end
end
UI.pools = pools

local shown = {}
function UI.num(name, v) if shown[name] ~= v then shown[name] = v; pset(name, v) end end
function UI.str(name, v) if v == nil or v == "" then v = " " end if shown[name] ~= v then shown[name] = v; P(name):set(v) end end

-- ------------------------------------------------------------------ lines: a text as long as the line. "#" is a full step, A-P sixteenths of one, "d" half a step (dashes)
local STEP = L.LSTEP
local tail = {}
for k = 1, 16 do tail[k] = char(64 + k) end
function UI.long(len, dashed)
    if len <= 0 then return " " end
    local n = floor(len / STEP)
    if dashed then return rep("d", max(1, floor(len / STEP + 0.5))) end
    local k = floor((len - n * STEP) / STEP * 16 + 0.5)
    return rep("#", n) .. (k > 0 and tail[k] or (n == 0 and "A" or ""))
end
local lines = {}
for c, n in pairs(L.LINE) do
    local q = { max = n, n = 0, was = 0, h = {} }
    for i = 1, n do local p = "ML_" .. c .. i .. "_"; q.h[i] = { X = P(p .. "X"), Y = P(p .. "Y"), R = P(p .. "R"), S = P(p .. "S"), s = " " } end
    lines[c] = q
end
-- a line of the flight plan between two points of the sliding map (display units), cut off at a circle around cx, cy
function UI.line(c, x0, y0, x1, y1, cx, cy, r, dashed)
    local dx, dy = x1 - x0, y1 - y0
    local l2 = dx * dx + dy * dy
    if l2 < 1e-7 then return end
    local fx, fy = x0 - cx, y0 - cy
    local b, q = fx * dx + fy * dy, fx * fx + fy * fy - r * r
    local d = b * b - l2 * q
    if d <= 0 then return end
    d = sqrt(d)
    local t0, t1 = max(0, (-b - d) / l2), min(1, (-b + d) / l2)
    if t0 >= t1 then return end
    local p = lines[c]
    local i = p.n + 1
    if i > p.max then UI.over["L" .. c] = (UI.over["L" .. c] or 0) + 1 return end
    p.n = i
    local h = p.h[i]
    local X, Y, R, s = x0 + dx * t0, y0 + dy * t0, atan2(dy, dx), UI.long((t1 - t0) * sqrt(l2), dashed)
    if h.x ~= X then h.x = X; h.X:set(X) end
    if h.y ~= Y then h.y = Y; h.Y:set(Y) end
    if h.r ~= R then h.r = R; h.R:set(R) end
    if h.s ~= s then h.s = s; h.S:set(s) end
end
function UI.lines_done()
    for _, q in pairs(lines) do
        for i = q.n + 1, q.was do local h = q.h[i]; if h.s ~= " " then h.s = " "; h.S:set(" ") end end
        q.peak = max(q.peak or 0, q.n)
        q.was, q.n = q.n, 0
    end
end
UI.linepools = lines

-- ------------------------------------------------------------------ marks: a symbol (letter of da20_mapsym) and a name on the sliding map
local marks = {}
for c, n in pairs(L.MARK) do
    local q = { max = n, n = 0, was = 0, h = {} }
    for i = 1, n do local p = "MM_" .. c .. i .. "_"; q.h[i] = { X = P(p .. "X"), Y = P(p .. "Y"), S = P(p .. "S"), N = P(p .. "N"), B = c == "F" and P(p .. "B") or nil, s = " ", t = " " } end
    marks[c] = q
end
function UI.room(c) local q = marks[c]; return q.n < q.max end
function UI.mark(c, x, y, sym, name)
    local q = marks[c]
    local i = q.n + 1
    if i > q.max then UI.over["M" .. c] = (UI.over["M" .. c] or 0) + 1 return end
    q.n = i
    local h = q.h[i]
    if sym == nil or sym == "" then sym = " " end
    if name == nil or name == "" then name = " " end
    if h.x ~= x then h.x = x; h.X:set(x) end
    if h.y ~= y then h.y = y; h.Y:set(y) end
    if h.s ~= sym then h.s = sym; h.S:set(sym) end
    if h.t ~= name then
        h.t = name; h.N:set(name)
        if h.B then h.B:set(name == " " and " " or rep(BAR, ulen(name))) end            -- (names in the flight plan stand on white)
    end
end
function UI.marks_done()
    for _, q in pairs(marks) do
        for i = q.n + 1, q.was do local h = q.h[i]; if h.s ~= " " then h.s = " "; h.S:set(" ") end if h.t ~= " " then h.t = " "; h.N:set(" "); if h.B then h.B:set(" ") end end end
        q.peak = max(q.peak or 0, q.n)
        q.was, q.n = q.n, 0
    end
end
UI.markpools = marks
