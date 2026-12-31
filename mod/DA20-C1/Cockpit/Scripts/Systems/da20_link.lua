-- Shared cockpit, the script side (network side: efm/src/crew_link.cpp).
--
-- The systems of the aircraft run on the left seat's computer. On the right seat's computer the same devices stand still while the
-- link is up: every cockpit parameter they would have written arrives from the left seat, and every click or key is passed on to
-- the left seat, carried out there, and comes back as a changed parameter.
--   DA20_LINK_MODE (from the DLL): 0 alone, 1 linked and the systems run here, 2 linked and this is the right seat
--   LNK_P<command>: position of a switch, breaker, lever or knob (+ 10; 0 = not known), left seat to right seat
--   LNK_C_<device>: the last clicks of the right seat, "C<session>,<number of the first>:<command>=<value>;..."
--   LNK_A_<device>: the same from the automatic start and shutdown (autostart.lua), on the computer where the systems run
-- A device file uses it in two places:
--   local dev = da20_link_dev(GetSelf())        instead of GetSelf()
--   da20_link_install("NAME", DT, options)      as its last line
-- options.here = commands that act on the computer they are given on; options.right = function run on the right seat each update
dofile(LockOn_Options.script_path .. "Systems/da20_link_cmds.lua")

local KEEP = 24                         -- clicks kept in the list until the other side must have seen them
local raw = nil
local now = 0
local pos, mine, hold, expect, held = {}, {}, {}, {}, {}
local queue, qn, sid = {}, 0, nil
local seat2, auto = { seq = 0 }, { seq = 0 }      -- what has been read of the two lists
local first_axis = {}

local function mode() return pget("DA20_LINK_MODE") end

-- position of a click element, as last set by a click or by the device itself
local function note(c, v)
    if not DA20_LINK_POS[c] then return end
    pos[c] = v
    if mode() ~= 2 then P("LNK_P" .. c):set(v + 10) end
end

function da20_link_dev(dev)
    raw = dev
    return setmetatable({}, { __index = function(t, k)
        local f = dev[k]
        if type(f) ~= "function" then return f end
        local w
        if k == "performClickableAction" then
            w = function(_, c, v, e) note(c, v); return dev:performClickableAction(c, v, e) end
        elseif k == "listen_command" then
            w = function(_, c) mine[c] = true; return dev:listen_command(c) end
        else
            w = function(_, ...) return f(dev, ...) end
        end
        rawset(t, k, w)
        return w
    end })
end

-- moves a click element without treating the answer of the game as another click
local function move(c, v)
    pos[c] = v
    expect[c] = { v = v, t = now + 0.5 }
    raw:performClickableAction(c, v, false)
end

function da20_link_install(name, dt, opt)
    opt = opt or {}
    local here = opt.here or {}
    local o_set, o_update = SetCommand, update
    local out = P("LNK_C_" .. name)

    local function publish()
        out:set(string.format("C%d,%d:%s", sid, qn - #queue + 1, table.concat(queue, ";")))
    end
    local function send(c, v)
        qn = qn + 1
        queue[#queue + 1] = string.format("%d=%.5g", c, v)
        while #queue > KEEP do table.remove(queue, 1) end
        publish()
    end

    function SetCommand(c, v)
        local e = expect[c]
        if e then
            if now <= e.t and math.abs(e.v - v) < 0.002 then return end
            expect[c] = nil
        end
        if mode() ~= 2 or here[c] then
            note(c, v)
            return o_set(c, v)
        end
        if DA20_LINK_AXIS[c] then       -- a lever on the right seat's own hardware counts once it is moved
            if not first_axis[c] then first_axis[c] = v end
            if first_axis[c] ~= true then
                if math.abs(v - first_axis[c]) < 0.06 then return end
                first_axis[c] = true
            end
        end
        if DA20_LINK_POS[c] then pos[c] = v; hold[c] = now + 1.0 end
        if sid then send(c, v) end
    end

    -- left seat: carry out one click of the right seat
    local function remote(c, v)
        if not mine[c] or here[c] then return end
        if DA20_LINK_POS[c] then
            note(c, v)
            o_set(c, v)
            if pos[c] == v then move(c, v) end      -- (unless the device put it somewhere else)
        else
            held[c] = (DA20_LINK_HOLD[c] and v ~= 0) and true or nil
            o_set(c, v)
        end
    end
    local function read_list(param, r)
        local s = P(param):get()
        if type(s) ~= "string" or s == r.text then return end
        r.text = s
        local id, first, body = string.match(s, "^C(%d+),(%d+):(.*)$")
        if not id then return end
        first = tonumber(first)
        local list = {}
        for c, v in string.gmatch(body, "(%d+)=([%-%+%.%deE]+)") do list[#list + 1] = { tonumber(c), tonumber(v) } end
        if id ~= r.id then
            r.id = id
            r.seq = first == 1 and 0 or first + #list - 1        -- (an old list from before we were here is not replayed)
        end
        for i, e in ipairs(list) do
            local k = first + i - 1
            if k > r.seq then
                r.seq = k
                if e[1] and e[2] then remote(e[1], e[2]) end
            end
        end
    end
    -- the right seat is gone: nothing stays pressed
    local function release()
        for c in pairs(held) do
            held[c] = nil
            o_set(c, 0)
            local stop = DA20_LINK_STOP[c]
            if stop and mine[stop] then o_set(stop, 0) end
        end
    end

    local was = 0
    local function run()
        now = now + dt
        local m = mode()
        if m == 2 then
            if not sid then
                sid = math.floor(((get_absolute_model_time and get_absolute_model_time() or 0) * 1000) % 900000) + 1
                publish()
            end
            if was ~= 2 then first_axis = {} end
            was = m
            if opt.right then opt.right() end
            for c in pairs(mine) do
                if DA20_LINK_POS[c] and not here[c] and now >= (hold[c] or 0) then
                    local v = pget("LNK_P" .. c)
                    if type(v) == "number" and v > 5 and (not pos[c] or math.abs(v - 10 - pos[c]) > 0.004) then move(c, v - 10) end
                end
            end
            return
        end
        if m == 1 then read_list("LNK_C_" .. name, seat2) elseif was == 1 then release() end
        read_list("LNK_A_" .. name, auto)
        was = m
        if o_update then return o_update() end
    end
    -- the time this device takes, for DA20_perf.log (written by the flight model when the game stutters)
    local clock = type(os) == "table" and type(os.clock) == "function" and os.clock or nil
    if not clock then update = run; return end
    local spent, n, h = 0, 0, P("DA20_LUA_" .. name)
    h:set(0)
    function update()
        local t = clock()
        run()
        spent = spent + (clock() - t) * 1000
        n = n + 1
        if n >= 5 then n = 0; h:set(spent) end
    end
end
