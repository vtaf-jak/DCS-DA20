-- GNS 430W: what is on the screen. Positions in display pixels from the top left (240 x 128). The indicator page
-- (Indicators/GNS430/page.lua) has pools of texts, symbols and cursor bars; a page puts them where it wants with the functions of D.
--   D.start("DNAV") ... D.L(x, y, text, colour, side) ... D.finish()
-- Letter sizes T, S, L, X (GNS_LETTERS). Colours by letter: G green data, C cyan labels, W white, M magenta, Y yellow, K black, D dim, B blue.
-- {nm} {kt} {dm} (degrees magnetic) {dt} (true) {ft} ... in a text are the unit marks of one letter's width, ~ is the degree sign.
dofile(LockOn_Options.script_path .. "Indicators/GNS430/layouts.lua")
-- longer work (map picture, procedures) is done in pieces with coroutines; should DCS's Lua be without them, it is done in one go
CO = { on = type(coroutine) == "table" and coroutine.create ~= nil }
function CO.create(f) if CO.on then return coroutine.create(f) end return { f = f } end
function CO.resume(j) if CO.on then return coroutine.resume(j) end j.done = true; return pcall(j.f) end
function CO.dead(j) if CO.on then return coroutine.status(j) == "dead" end return j.done == true end
function CO.pause() if CO.on and coroutine.running() then coroutine.yield() end end
D = { over = {}, blink = true }
local D = D
local U, A = 2 / 240, 0.531
D.U, D.A = U, A
UNIT = {}
for k, n in ipairs({ "nm", "kt", "dm", "dt", "ft", "mi", "mh", "km", "kh", "mt", "gl", "ig", "kg", "lt", "lb", "fm", "dc", "df", "mb", "hg", "zz", "rt", "lf", "rx", "tx", "pt", "gs", "ms" }) do
    UNIT[n] = "\195" .. string.char(127 + k)
end
local ZERO = UNIT.zz
local memo, memo_n = {}, 0
local function conv(s, big)
    local t = memo[s]
    if not t then
        t = {}
        t[1] = string.gsub(string.gsub(s, "{(%l%l)}", UNIT), "~", "\194\176")
        t[2] = string.gsub(t[1], "0", ZERO)                     -- the large letters have a zero with a slash
        t[1], t[2] = t[1] .. "", t[2] .. ""
        if memo_n > 1500 then memo, memo_n = {}, 0 end
        memo[s] = t; memo_n = memo_n + 1
    end
    return big and t[2] or t[1]
end
local function ulen(s) local _, n = string.gsub(s, "[\128-\191]", ""); return #s - n end
D.ulen = ulen
function D.len(s) return ulen(conv(s)) end

local pools = {}
D.peak = {}
for id, cols in pairs(GNS_POOL) do
    local set = {}
    for c, max in pairs(cols) do
        local q = { max = max, n = 0, was = 0, h = {}, id = id .. c }
        for i = 1, max do
            local n = "GNS_" .. id .. c .. i .. "_"
            q.h[i] = { S = P(n .. "S"), X = P(n .. "X"), Y = P(n .. "Y"), s = " " }
        end
        set[c] = q
    end
    pools[id] = set
end
local function put(id, x, y, s, c)
    local q = pools[id][c]
    if s == "" or not q then return end
    local i = q.n + 1
    if i > q.max then D.over[q.id] = (D.over[q.id] or 0) + 1 return end
    q.n = i
    local h = q.h[i]
    x, y = -1 + x * U, A - y * U
    if h.x ~= x then h.x = x; h.X:set(x) end
    if h.y ~= y then h.y = y; h.Y:set(y) end
    if h.s ~= s then h.s = s; h.S:set(s) end
end
local function hide(id)                         -- what was used last time and is not now becomes a blank
    for _, q in pairs(pools[id]) do
        for i = q.n + 1, q.was do local h = q.h[i]; if h.s ~= " " then h.s = " "; h.S:set(" ") end end
        if q.n > (D.peak[q.id] or 0) then D.peak[q.id] = q.n end
        q.was = q.n; q.n = 0
    end
end

local shown = {}
function D.num(name, v) if shown[name] ~= v then shown[name] = v; pset(name, v) end end
function D.str(name, v) if shown[name] ~= v then shown[name] = v; P(name):set(v) end end

local POOL = { S = "TS", L = "TL", X = "TX", T = "TT", P = "QL" }
local function text(size, x, y, s, c, side)
    s = conv(s, size ~= "S" and size ~= "T")
    local adv = GNS_LETTERS[size == "P" and "L" or size][2]
    if side == "r" then x = x - ulen(s) * adv elseif side == "c" then x = x - ulen(s) * adv / 2 end
    put(POOL[size], x, y, s, c or "G")
    return x, ulen(s) * adv
end
D.text = text
function D.S(x, y, s, c, side) return text("S", x, y, s, c, side) end
function D.L(x, y, s, c, side) return text("L", x, y, s, c, side) end
function D.X(x, y, s, c, side) return text("X", x, y, s, c, side) end
function D.T(x, y, s, c, side) return text("T", x, y, s, c, side) end
-- symbols of da20_symfont, centred on x (one letter = 10 pixels)
function D.sym(x, y, s, c, pop) put(pop and "QY" or "SY", x - #s * 5, y, s, c or "M") end
function D.bar(x0, x1, y, c, small, pop) put(pop and "QA" or "BA", x0, y, string.rep("#", math.max(1, math.floor((x1 - x0) / 2 + 0.5))), c .. (small and "S" or "L")) end

-- a data field; on = the cursor is on it (it flashes black on green)
function D.field(size, x, y, s, side, on, c)
    if on and D.blink then
        local n = ulen(conv(s)) * GNS_LETTERS[size][2]
        local x0 = side == "r" and x - n or (side == "c" and x - n / 2 or x)
        D.bar(x0 - 1.5, x0 + n + 0.5, y, "G", size == "S")
        return text(size, x, y, s, "K", side)
    end
    return text(size, x, y, s, c or "G", side)
end
-- a field being typed: the letter at pos (from 1) black on green, the others as they are
function D.typing(size, x, y, s, side, pos)
    local adv, n = GNS_LETTERS[size][2], #s
    if side == "r" then x = x - n * adv elseif side == "c" then x = x - n * adv / 2 end
    local ch = string.sub(s, pos, pos)
    if D.blink or true then D.bar(x + (pos - 1) * adv - 0.5, x + pos * adv - 0.5, y, "G", size == "S") end
    if ch ~= "" and ch ~= "_" and ch ~= " " then text(size, x + (pos - 1) * adv, y, ch, "K") end
    text(size, x, y, string.sub(s, 1, pos - 1) .. " " .. string.sub(s, pos + 1), "G")
end
-- a line of a list page: the cursor bar takes its whole width
function D.row(y, s, on, dim, x0, x1)
    if on and D.blink then D.bar((x0 or 61) + 1, (x1 or 237) - 1, y, "G"); text("L", (x0 or 61) + 1.5, y, s, "K")
    else text("L", (x0 or 61) + 1.5, y, s, dim and "D" or "G") end
end
-- a choice like "Activate?": white; with the cursor on it blue on white
function D.quest(x, y, s, side, on, dim)
    if on then
        local n = ulen(conv(s)) * GNS_LETTERS.L[2]
        local x0 = side == "r" and x - n or (side == "c" and x - n / 2 or x)
        D.bar(x0 - 2, x0 + n + 1, y, "W")
        return text("L", x, y, s, "B", side)
    end
    return text("L", x, y, s, dim and "D" or "W", side)
end

local cur
function D.start(lay)
    local id = GNS_LAYOUT_ID[lay] or 1
    cur = GNS_LAYOUTS[id]
    D.num("GNS_LAY", id)
    D.num("GNS_LEFT", cur.full and 0 or 1)
    D.used = { ras = 0, own = 0, nor = 0, ptr = 0, sb = 0, tview = 0 }
end
function D.finish()
    for id in pairs(pools) do if string.sub(id, 1, 1) ~= "Q" then hide(id) end end
    local u = D.used
    D.num("GNS_RAS", u.ras); D.num("GNS_OWN_V", u.own); D.num("GNS_NOR_V", u.nor); D.num("GNS_PTR_V", u.ptr); D.num("GNS_SB_V", u.sb); D.num("GNS_TVIEW", u.tview)
end
-- scroll bar: k = part of the list shown first (0 .. 1)
function D.scroll(on, k)
    if not on then return end
    D.used.sb = 1; D.num("GNS_SB_Y", A - (52 + 51 * k) * U)
end
local function xy(n, x, y) D.num(n .. "_X", -1 + x * U); D.num(n .. "_Y", A - y * U) end
function D.own(x, y, turn, yellow) D.used.own = yellow and 2 or 1; xy("GNS_OWN", x, y); D.num("GNS_OWN_R", math.floor(-math.rad(turn) * 100) / 100) end
function D.north(x, y, turn) D.used.nor = 1; xy("GNS_NOR", x, y); D.num("GNS_NOR_R", math.floor(-math.rad(turn) * 100) / 100) end
function D.pointer(x, y) if D.blink then D.used.ptr = 1; xy("GNS_PTR", x, y) end end

-- a window over the page: width number (GNS_POPW), rows, top left corner (nil: in the middle), title
local px, py, pw
function D.window(w, rows, title, x, y, scroll)
    pw = GNS_POPW[w]
    local h = gns_pop_h(rows)
    px, py = x or 149 - pw / 2, y or 59 - h / 2
    D.num("GNS_POP", 1); D.num("GNS_POP_W", w); D.num("GNS_POP_R", rows); xy("GNS_POP", px, py)
    D.num("GNS_POP_SB", scroll and 1 or 0)
    if scroll then
        D.num("GNS_POP_SX", -1 + (px + pw - 5.5) * U)
        D.num("GNS_POP_SY", A - (py + 26 + (h - 38) * scroll) * U)
    end
    text("P", px + pw / 2, py + 10, title or "", "C", "c")
end
local function row_y(k) return py + GNS_POPT + (k - 1) * GNS_POPP end
-- line k of the window; on = chosen (blue on white), dim = cannot be chosen
function D.wrow(k, s, on, dim, x, side)
    local y = row_y(k)
    local x0 = x and px + x or px + 9
    if on then
        local n = ulen(conv(s)) * GNS_LETTERS.L[2]
        local a = side == "r" and x0 - n or (side == "c" and x0 - n / 2 or x0)
        put("QA", a - 1.5, y, string.rep("#", math.floor((x and n + 3 or pw - 20) / 2 + 0.5)), "WL")
        return text("P", x0, y, s, "B", side)
    end
    return text("P", x0, y, s, dim and "E" or "W", side)
end
function D.wtext(k, x, s, c, side) return text("P", px + x, row_y(k), s, c or "W", side) end
function D.wbar(k, x0, x1, c) put("QA", px + x0, row_y(k), string.rep("#", math.floor((x1 - x0) / 2 + 0.5)), c .. "L") end
function D.wsym(k, x, s, c) D.sym(px + x, row_y(k), s, c, true) end
function D.window_end(open)
    if not open then D.num("GNS_POP", 0) end
    hide("QA"); hide("QY"); hide("QL")
end
