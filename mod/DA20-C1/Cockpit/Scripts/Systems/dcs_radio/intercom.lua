-- DCS intercom: the radio menu needs one to reach the radios (see efm/src/radio_link.cpp)
local dev = GetSelf()
GUI = {}

local obj = get_param_handle("DA20_OBJ_ICOM")
obj:set("-")

function post_initialize()
    local hex = string.match(tostring(dev.link), "(%x+)%s*$")
    if hex then obj:set("p" .. hex) end
end

function SetCommand(command, value) end

need_to_be_closed = false
