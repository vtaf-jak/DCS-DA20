-- Two seats: tells the flight model DLL which seat this player sits in, and shows short messages about the shared cockpit.
local shown, fly, wait, keys, slow = nil, nil, 0, nil, nil

local function say(s)
    if print_message_to_user then pcall(print_message_to_user, s) end
end

function da20_crew_take()
    local st = pget("DA20_LINK_STATE")
    if st == 2 then
        if pget("DA20_LINK_FLY") > 0.5 then say("DA20: you already have the controls") end
        pset("DA20_CTL_REQ", pget("DA20_CTL_REQ") + 1)
    elseif st > 0 then say("DA20: the controls can only be handed over while the two cockpits are linked") end
end
-- C went straight to DCS and to the DLL: only the messages are left to do here
local function key_pressed(st)
    local k = pget("DA20_LINK_KEY")
    if keys and k > keys and st > 0 and st ~= 2 then say("DA20: the controls can only be handed over while the two cockpits are linked") end
    keys = k
end

-- called twice a second by clock.lua
function da20_crew_status()
    local seat = 0
    if get_player_crew_index then
        local ok, i = pcall(get_player_crew_index)
        if ok and type(i) == "number" then seat = i + 1 end
    else
        seat = 1
    end
    if seat < 1 or seat > 2 then seat = 1 end
    pset("DA20_SEAT", seat)

    local st, f = pget("DA20_LINK_STATE"), pget("DA20_LINK_FLY")
    if st ~= shown then
        if st == 2 then say(seat == 2 and "DA20: shared cockpit connected (you are in the right seat)" or "DA20: shared cockpit connected (right seat is on board)")
        elseif st == 3 and shown == 2 then say("DA20: shared cockpit link lost")
        elseif st == 4 then say("DA20: no shared cockpit, the two players have different versions of the mod") end
        shown, wait = st, 0
    end
    if seat == 2 and st == 1 then
        wait = wait + 1
        if wait == 40 then say("DA20: no link to the left seat's computer yet. DA20_link.log in the mod folder says why") end
    end
    key_pressed(st)
    local mine = pget("DA20_LINK_HERE")
    if st == 2 then
        if fly ~= nil and f ~= fly then
            say(f > 0.5 and "DA20: you have the controls" or "DA20: the other seat has the controls")
            slow = f > 0.5 and mine < 0.5 and 0 or nil
        end
        -- DCS follows a moment later: from then on the aircraft is moved by this player's computer
        if slow then
            slow = slow + 1
            if mine > 0.5 then slow = nil elseif slow == 8 then slow = nil; say("DA20: DCS keeps the aircraft on the other computer, it will react a little late") end
        end
        fly = f
    else
        fly, slow = nil, nil
    end
end
