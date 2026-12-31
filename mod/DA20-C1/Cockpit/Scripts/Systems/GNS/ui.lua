-- GNS 430W: pages and what the keys do on them. A page is one function that draws itself with D and, while drawing, tells what each cursor field
-- does (PG.F: a data field, PG.Q: a question like "Activate?", PG.ROW: a line of a list); the keys then act on the field the cursor is on.
--   o.spin(s) small knob, o.ent() ENT, o.clr() CLR, o.id = { set, what, get, done } a name that is typed with the knobs, o.num = { tmpl, done } digits
-- PG.win: a window over the page (menu, list, question). PG.ent: a name or number being typed.
PG = { grp = 1, idx = { 1, 1, 1, 1 }, fi = 1, nf = 0, first = {}, sel = {}, def = {}, stack = {} }
local PG = PG
local floor, max, min = math.floor, math.max, math.min
PG.GROUPS = {
    { "NAV", { "DNAV", "MAP", "TERR", "NCOM", "POS", "SAT", "VNAV" } },
    { "WPT", { "APT", "RWY", "FREQ", "APR", "ARR", "DEP", "INT", "NDB", "VOR", "USR" } },
    { "AUX", { "PLAN", "UTIL", "SET1", "SET2" } },
    { "NRST", { "NAPT", "NINT", "NNDB", "NVOR", "NUSR", "NCTR", "NFSS", "NASP" } },
}
-- the traffic page comes in as soon as the G500's traffic system gets something (g500_traffic.lua)
function PG.traffic_in()
    local t = PG.GROUPS[1][2]
    if t[3] == "TRAF" or pget("DA20_TFC_OK") < 0.5 then return end
    table.insert(t, 3, "TRAF")
    if PG.idx[1] >= 3 then PG.idx[1] = PG.idx[1] + 1 end
end
-- page definitions: PG.def[name] = { lay = layout, draw = function, menu = function -> items, name = label at the lower right ... }
function PG.page() return PG.sp or PG.sub or PG.GROUPS[PG.grp][2][PG.idx[PG.grp]] end
function PG.cur_def() return PG.def[PG.page()] end
local function fresh()
    PG.cursor, PG.fi, PG.win, PG.ent, PG.cur, PG.chg = false, 1, nil, nil, nil, nil
    if MAP.pan then MAP.pan_end() end
    if RAS_USER ~= nil then RAS_USER = nil end
    local d = PG.cur_def()
    if d and d.enter then d.enter() end
    PG.dirty = true
end
function PG.go(g, p) PG.sp, PG.sub, PG.stack = nil, nil, {}; if g then PG.grp = g end if p then PG.idx[PG.grp] = p end fresh() end
function PG.find(name) for g, t in ipairs(PG.GROUPS) do for p, n in ipairs(t[2]) do if n == name then return g, p end end end end
local function state() return { sp = PG.sp, sub = PG.sub, grp = PG.grp, idx = PG.idx[PG.grp], fi = PG.fi, cursor = PG.cursor, look = PG.look } end
local function restore(s)
    PG.sp, PG.sub, PG.grp, PG.look = s.sp, s.sub, s.grp, s.look
    PG.idx[PG.grp] = s.idx
    fresh()
    PG.cursor, PG.fi = s.cursor, s.fi
end
local function left() if PG.page() == "MSG" then MSGS.leave() end end
function PG.open(name, cursor, fi)               -- a page of its own over the present one (a waypoint looked at from a list ...)
    left()
    PG.stack[#PG.stack + 1] = state()
    PG.sp = name
    fresh()
    PG.cursor, PG.fi = cursor or false, fi or 1
end
function PG.sub_page(name) PG.stack[#PG.stack + 1] = state(); PG.sub = name; fresh() end
function PG.back()
    left()
    local s = table.remove(PG.stack)
    if s then restore(s) else PG.sp, PG.sub = nil, nil; fresh() end
end
function PG.key_page(name, cursor, fi)           -- FPL, PROC, MSG, Direct-to: the same key again goes back to where the pilot was
    local k = #PG.stack
    while k > 0 and PG.stack[k].sp do k = k - 1 end
    local again = PG.sp == name or name == "FPL" and (PG.sp == "CAT" or PG.sp == "FPLS")
    left()
    if PG.sp and k > 0 then
        local s = PG.stack[k]
        for i = #PG.stack, k, -1 do PG.stack[i] = nil end
        if again then restore(s) return end
        PG.stack[k] = s
    elseif PG.sp then PG.sp = nil; if again then fresh() return end
    else PG.stack[k + 1] = state() end
    PG.sp = name
    fresh()
    PG.cursor, PG.fi = cursor or false, fi or 1
end

-- ------------------------------------------------------------------ fields
local function here(o)
    PG.nf = PG.nf + 1
    local on = PG.cursor and not PG.chg and PG.nf == PG.fi
    if on then PG.cur = o or {} end
    return on and not PG.win
end
function PG.F(size, x, y, s, side, o, c)
    if size == "X" and string.find(s, "^_+$") then size = "L" end
    local on = here(o)
    if on and PG.ent then D.typing(size, x, y, PG.ent.show(), side, PG.ent.pos) return true end
    D.field(size, x, y, s, side, on, c)
    return on
end
function PG.Q(x, y, s, side, o, dim) local on = here(o); D.quest(x, y, s, side, on, dim); return on end
function PG.ROW(y, s, o, dim, x0, x1) local on = here(o); D.row(y, s, on, dim, x0, x1); return on end
-- fields without the letters being drawn (the page does that itself)
PG.here = here
-- a list longer than the page: total lines, vis on the page, per fields in each; draw(i, line) for the visible ones
function PG.list(id, total, vis, per, draw)
    local base = PG.nf
    local s = PG.cursor and not PG.chg and PG.fi - base or 0
    if s < 1 or s > total * per then s = 0 end
    local row = s > 0 and floor((s - 1) / per) + 1 or 0
    local f = PG.first[id] or 1
    if row > 0 then if row < f then f = row elseif row > f + vis - 1 then f = row - vis + 1 end end
    f = clamp(f, 1, max(1, total - vis + 1))
    PG.first[id] = f
    for i = f, min(total, f + vis - 1) do PG.nf = base + (i - 1) * per; draw(i, i - f + 1) end
    PG.nf = base + total * per
    D.scroll(total > vis, total > vis and (f - 1) / (total - vis) or 0)
    return f
end
-- a label that can be changed ("Change Fields?"): get / set of the shown type, list of types
function PG.LB(x, y, key, types, side)
    local on = false
    if PG.chg then
        PG.nf = PG.nf + 1
        on = PG.nf == PG.fi
        if on then PG.cur = { spin = function() PG.types(key, types) end, ent = function() PG.types(key, types) end } end
    end
    local s = SET.f[key]
    if on and not PG.win and D.blink then
        local n = #s * 6.1 / 2
        D.bar(x - n - 1, x + n + 1, y, "C", true); D.S(x, y, s, "K", side or "c")
    else D.S(x, y, s, "C", side or "c") end
end
PG.TYPES = { BRG = "Bearing", DIS = "Distance", DTK = "Desired Track", ESA = "Enrte Safe Alt", ETA = "Est Time Arvl", ETE = "Est Time Enrte", GS = "Ground Speed", MSA = "Min Safe Alt", TKE = "Track Ang Err",
             TRK = "Track", VSR = "Vert Spd Reqd", XTK = "Crosstrk Err", GSL = "GPS MSL Altitude", ALT = "Altitude", WPT = "Active Waypoint", CUM = "Cumultv Dist.", FLOW = "Fuel Flow" }
function PG.types(key, types)
    local it = {}
    for i, t in ipairs(types) do it[i] = { string.format("%-3s - %s", t, PG.TYPES[t]), function() SET.f[key] = t; SAVE("f"); PG.fi = PG.fi % PG.nf + 1 end } end
    PG.menu("SELECT FIELD TYPE", it, 6, 6)
    for i, t in ipairs(types) do if t == SET.f[key] then PG.win.sel = i end end
end
function PG.change() PG.chg, PG.cursor, PG.fi = true, true, 1 end

-- ------------------------------------------------------------------ windows
-- items { text, function, dim }; w: width number (GNS_POPW); vis: most lines shown; at: {x, y} top left corner
function PG.menu(title, items, w, vis, at)
    PG.win = { title = title, items = items, w = w or 5, vis = min(vis or 5, #items), sel = 1, first = 1, at = at }
    while items[PG.win.sel] and items[PG.win.sel][3] do PG.win.sel = PG.win.sel + 1 end
    if not items[PG.win.sel] then PG.win.sel = 1 end
    PG.dirty = true
end
-- choose one of a few values
function PG.pick(title, names, now, done, w)
    local it = {}
    for i, n in ipairs(names) do it[i] = { n, function() done(i, n) end } end
    local m = 0
    for _, n in ipairs(names) do m = max(m, D.len(n)) end
    m = max(m + 1, #title)
    PG.menu(title, it, w or (m <= 6 and 2 or (m <= 11 and 3 or (m <= 15 and 4 or 5))), 5)
    PG.win.sel = clamp(now or 1, 1, #names)
end
function PG.ask(title, lines, yes, no)
    if type(lines) == "string" then lines = { lines } end
    PG.win = { title = title, lines = lines, yes = yes, no = no, sel = 1, w = 6 }
    PG.dirty = true
end
function PG.tell(title, lines) PG.win = { title = title, lines = lines, ok = true, w = 6 }; PG.dirty = true end
local function draw_win()
    local w = PG.win
    if not w then D.window_end(false) return end
    if w.draw then w.draw(w); D.window_end(true) return end
    if w.lines then
        D.window(w.w, #w.lines + 1, w.title)
        local pw = GNS_POPW[w.w]
        for i, s in ipairs(w.lines) do D.wtext(i, pw / 2, s, "W", "c") end
        local k = #w.lines + 1
        if w.ok then D.wbar(k, pw / 2 - 10, pw / 2 + 10, "W"); D.wtext(k, pw / 2, "OK", "B", "c")
        else
            if w.sel == 1 then D.wbar(k, pw / 2 - 48, pw / 2 - 17, "W") else D.wbar(k, pw / 2 + 24, pw / 2 + 48, "W") end
            D.wtext(k, pw / 2 - 46, "Yes?", w.sel == 1 and "B" or "W"); D.wtext(k, pw / 2 - 7, "or", "W"); D.wtext(k, pw / 2 + 26, "No?", w.sel == 2 and "B" or "W")
        end
    else
        local n, v = #w.items, w.vis
        if w.sel < w.first then w.first = w.sel elseif w.sel > w.first + v - 1 then w.first = w.sel - v + 1 end
        D.window(w.w, v, w.title, w.at and w.at[1], w.at and w.at[2], n > v and (w.first - 1) / (n - v) or nil)
        for k = 1, v do local it = w.items[w.first + k - 1]; if it then D.wrow(k, it[1], w.first + k - 1 == w.sel, it[3]) end end
    end
    D.window_end(true)
end

-- ------------------------------------------------------------------ typing. Names: only letters that lead to something known come up and the rest fills itself in
local ALL = { "", "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9" }
local CLS = { d = "0123456789", a = "012345", c = "0123", b = "01", n = "NS", e = "EW", s = "+-", t = "012" }
function PG.type_id(o)
    local n = o.max or (o.what == nil and 5 or 18)
    local E = { pos = 1, text = "", n = n, o = o }
    function E.show() local s = E.text; return s .. string.rep("_", max(0, min(n, o.pad or n) - #s)) end
    function E.spin(s)
        local pre = string.sub(E.text, 1, E.pos - 1)
        if o.free then
            if #pre < E.pos - 1 then return end
            local t = o.chars or ALL
            local now, k = string.sub(E.text, E.pos, E.pos), s > 0 and 1 or 2
            for i, c in ipairs(t) do if c == now then k = i end end
            local c = t[(k - 1 + s) % #t + 1]
            E.text = c == "" and pre or pre .. c .. string.sub(E.text, E.pos + 1)
            return
        end
        local t = DB.letters(o.set, o.what or "name", pre, E.pos)
        if #t == 0 then return end
        local now = string.sub(E.text, E.pos, E.pos)
        local i = s > 0 and 0 or 1
        if E.text ~= "" then for k, c in ipairs(t) do if c == now then i = k end end end
        local w = pre .. t[(i - 1 + s) % #t + 1]
        E.text = DB.first(o.set, o.what or "name", w, #w < E.pos) or E.text
        E.hit = DB.find(o.set, E.text, o.what)[1]
    end
    function E.move(s) E.pos = clamp(E.pos + s, 1, min(n, o.free and #E.text + 1 or #E.text)) end
    function E.accept()
        PG.ent = nil
        if E.text == "" then if o.empty then o.empty() end return end
        if o.free then o.done((string.gsub(E.text, "%s+$", ""))) return end
        local t = DB.find(o.set, E.text, o.what)
        -- the same place under one name counts once
        local u = {}
        for _, w in ipairs(t) do local twin = false; for _, q in ipairs(u) do if DB.dist(q.x, q.z, w.x, w.z) < 200 then twin = true end end if not twin then u[#u + 1] = w end end
        if #u == 0 then MSG("Invalid waypoint ident") return end
        if #u == 1 then o.done(u[1]) return end
        local it = {}
        for i = 1, min(9, #u) do
            local w = u[i]
            it[i] = { string.format("%-4s %s", ({ A = "APT", V = "VOR", N = "NDB", I = "INT", U = "USR", M = "WPT", R = "WPT" })[w.k] or "", string.sub(DB.place(w).reg ~= "" and w.reg or (w.long or ""), 1, 14)), function() o.done(w) end }
        end
        PG.menu("DUPLICATE WAYPOINTS", it, 5, 5)
    end
    return E
end
-- digits: tmpl shows all places, cls says for each what may stand there (" ": fixed; d 0-9, a 0-5, c 0-3, t 0-2, b 0-1, n N/S, e E/W, s +/-)
function PG.type_num(o)
    local t = {}
    for i = 1, #o.tmpl do t[i] = string.sub(o.tmpl, i, i) end
    local E = { pos = 1, o = o }
    local function free(i) return CLS[string.sub(o.cls, i, i)] end
    while not free(E.pos) do E.pos = E.pos + 1 end
    function E.show() return table.concat(t) end
    function E.spin(s)
        local c = free(E.pos)
        local i = string.find(c, t[E.pos], 1, true)
        i = i and (i - 1 + s) % #c + 1 or (s > 0 and 1 or #c)
        t[E.pos] = string.sub(c, i, i)
    end
    function E.move(s) local p = E.pos + s; while p >= 1 and p <= #t and not free(p) do p = p + s end if p >= 1 and p <= #t then E.pos = p end end
    function E.accept() PG.ent = nil; o.done(table.concat(t)) end
    return E
end
local function start_typing(o, s)
    if o.id then PG.ent = PG.type_id(o.id)
    else local q = o.num(); if not q then return end PG.ent = PG.type_num(q) end
    if s ~= 0 then PG.ent.spin(s) end
end

-- ------------------------------------------------------------------ keys and knobs
local function next_field() PG.fi = PG.fi < PG.nf and PG.fi + 1 or 1 end
PG.next_field = next_field
function PG.small(s)
    PG.wake()
    local w, d = PG.win, PG.cur_def()
    if w then
        if w.spin then w.spin(s) elseif w.lines then w.sel = 3 - w.sel else w.sel = clamp(w.sel + s, 1, #w.items) end
    elseif PG.ent then PG.ent.spin(s)
    elseif PG.cursor then
        local c = PG.cur
        if not c then return end
        if c.id or c.num then start_typing(c, s) elseif c.spin then c.spin(s) end
    elseif MAP.pan then MAP.pan_move(0, s)
    elseif d.small then d.small(s)
    elseif PG.sub or (PG.sp and not d.pages) then return
    elseif PG.sp then return
    else
        local n = clamp(PG.idx[PG.grp] + s, 1, #PG.GROUPS[PG.grp][2])
        if n ~= PG.idx[PG.grp] then PG.idx[PG.grp] = n; PG.stack = {}; fresh() end
    end
end
function PG.large(s)
    PG.wake()
    local w = PG.win
    if w then
        if w.move then w.move(s) elseif w.spin then w.spin(s) elseif w.lines then w.sel = 3 - w.sel else w.sel = clamp(w.sel + s, 1, #w.items) end
    elseif PG.ent then PG.ent.move(s)
    elseif PG.cursor then
        PG.fi = clamp(PG.fi + s, 1, max(1, PG.nf))
    elseif MAP.pan then MAP.pan_move(s, 0)
    elseif PG.sp then
        if PG.sp == "FPL" or PG.sp == "CAT" or PG.sp == "PROC" or PG.sp == "MSG" or PG.sp == "DCT" then
            if PG.sp == "MSG" then MSGS.leave() end
            PG.go(nil, nil)
        end
    else
        local g = clamp(PG.grp + s, 1, #PG.GROUPS)
        if g ~= PG.grp then PG.grp, PG.sub, PG.stack = g, nil, {}; fresh() end
    end
end
function PG.crsr()
    PG.wake()
    if PG.win then if not PG.win.lines or PG.win.ok then PG.win = nil end return end
    if PG.ent then PG.ent = nil return end
    if PG.chg then PG.chg, PG.cursor = nil, false return end
    if MAP.pan then MAP.pan_end() return end
    local d = PG.cur_def()
    if d.crsr then return d.crsr() end
    if PG.cursor then PG.cursor = false
    elseif d.fields ~= false then PG.cursor, PG.fi = true, d.fi or 1 end
end
function PG.enter()
    PG.wake()
    local w = PG.win
    if w then
        if w.enter then return w.enter() end
        if w.ok then PG.win = nil return end
        if w.lines then
            PG.win = nil
            local f = w.sel == 1 and w.yes or w.no
            if type(f) == "function" and (w.sel == 1 or w.no) then f() end
            return
        end
        local it = w.items[w.sel]
        if it and not it[3] then PG.win = nil; it[2]() end
        return
    end
    if PG.ent then PG.ent.accept() return end
    local d = PG.cur_def()
    if PG.cursor then
        local c = PG.cur
        if not c then return end
        if c.ent then c.ent() elseif c.id or c.num or c.spin then next_field() end
    elseif d.enter_key then d.enter_key() end
end
function PG.clear()
    PG.wake()
    if PG.win then local c = PG.win.cancel; PG.win = nil; if c then c() end return end
    if PG.ent then PG.ent = nil return end
    local d = PG.cur_def()
    if PG.cursor and PG.cur and PG.cur.clr then PG.cur.clr() return end
    if PG.chg then PG.chg, PG.cursor = nil, false return end
    if d.clr and d.clr() then return end
    if PG.cursor then PG.cursor = false return end
    if PG.sp or PG.sub then PG.back() end
end
function PG.menu_key()
    PG.wake()
    if PG.win then if not PG.win.lines then PG.win = nil end return end
    PG.ent = nil
    local d = PG.cur_def()
    local it = d.menu and d.menu() or nil
    if not it or #it == 0 then it = { { "No Options", function() end, true } } end
    PG.menu("PAGE MENU", it, d.menu_w or 5)
end
local blink_t = 0
function PG.wake() PG.dirty = true; blink_t = 0 end

-- ------------------------------------------------------------------ drawing
function PG.draw()
    blink_t = blink_t + 1
    D.blink = blink_t % 8 < 5 or PG.ent ~= nil
    local d = PG.cur_def()
    local lay = type(d.lay) == "function" and d.lay() or d.lay
    PG.nf, PG.cur = 0, nil
    D.start(lay)
    d.draw()
    if PG.cursor and PG.nf == 0 then PG.cursor = false elseif PG.fi > max(1, PG.nf) then PG.fi = max(1, PG.nf) end
    D.finish()
    draw_win()
    -- lower right: group with a box for each page, or a prompt
    local name, n, i
    if PG.sp then name, n, i = d.name or PG.sp, d.pages and d.pages[1] or 0, d.pages and d.pages[2] or 0
    else local g = PG.GROUPS[PG.grp]; name, n, i = g[1], #g[2], PG.idx[PG.grp] end
    D.str("GNS_PG_NAME", name == "" and " " or name); D.num("GNS_PG_N", n); D.num("GNS_PG_I", i)
end
