dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.common_script_path .. "tools.lua")
dofile(LockOn_Options.script_path .. "materials.lua")

layoutGeometry = {}

MainPanel = { "ccMainPanel", LockOn_Options.script_path .. "mainpanel_init.lua" }

local S = LockOn_Options.script_path .. "Systems/"
creators = {}
creators[devices.ELEC]        = { "avLuaDevice", S .. "elec.lua" }
creators[devices.ENGINE_CTRL] = { "avLuaDevice", S .. "engine_ctrl.lua" }
creators[devices.FLIGHT_CTRL] = { "avLuaDevice", S .. "flight_ctrl.lua" }
creators[devices.G500]        = { "avLuaDevice", S .. "g500.lua" }
creators[devices.STBY]        = { "avLuaDevice", S .. "stby.lua" }
creators[devices.GNS430]      = { "avLuaDevice", S .. "gns430.lua" }
creators[devices.AUDIO_PANEL] = { "avLuaDevice", S .. "audio_panel.lua" }
creators[devices.XPDR]        = { "avLuaDevice", S .. "xpdr.lua" }
creators[devices.SOUNDS]      = { "avLuaDevice", S .. "sounds.lua" }
creators[devices.CLOCK]       = { "avLuaDevice", S .. "clock.lua" }
creators[devices.SL40]        = { "avLuaDevice", S .. "sl40.lua" }
creators[devices.ELT]         = { "avLuaDevice", S .. "elt.lua" }
creators[devices.AUTOSTART]   = { "avLuaDevice", S .. "autostart.lua" }

-- shared cockpit through DCS's own connection between the crew (efm/src/crew_net.cpp in the source)
dofile(LockOn_Options.script_path .. "link_config.lua")
if DA20_DCS_LINK then creators[devices.CREW_NET] = { "DA20::avCrewNet", S .. "crew_net.lua" } end

-- COM1 / COM2 as real DCS radios (ATC, radio menu)
dofile(LockOn_Options.script_path .. "radio_config.lua")
if DA20_DCS_RADIO then
    creators[devices.DCS_ELEC] = { "avSimpleElectricSystem", S .. "dcs_radio/power.lua" }
    creators[devices.DCS_ICOM] = { "avIntercom", S .. "dcs_radio/intercom.lua", { devices.DCS_COM1, devices.DCS_COM2 } }
    creators[devices.DCS_COM1] = { "avUHF_ARC_164", S .. "dcs_radio/radio1.lua", { devices.DCS_ICOM, devices.DCS_ELEC } }
    creators[devices.DCS_COM2] = { "avUHF_ARC_164", S .. "dcs_radio/radio2.lua", { devices.DCS_ICOM, devices.DCS_ELEC } }
end

-- glass displays: each is drawn on a plane defined by three connectors in the cockpit model
local I = LockOn_Options.script_path .. "Indicators/"
indicators = {}
indicators[#indicators + 1] = { "ccIndicator", I .. "PFD/init.lua", nil, { { "PNT_PFD_CENTER", "PNT_PFD_DOWN", "PNT_PFD_RIGHT" } } }
indicators[#indicators + 1] = { "ccIndicator", I .. "MFD/init.lua", nil, { { "PNT_MFD_CENTER", "PNT_MFD_DOWN", "PNT_MFD_RIGHT" } } }
indicators[#indicators + 1] = { "ccIndicator", I .. "GNS430/init.lua", nil, { { "PNT_GNS_CENTER", "PNT_GNS_DOWN", "PNT_GNS_RIGHT" } } }
indicators[#indicators + 1] = { "ccIndicator", I .. "GTX330/init.lua", nil, { { "PNT_GTX_CENTER", "PNT_GTX_DOWN", "PNT_GTX_RIGHT" } } }
indicators[#indicators + 1] = { "ccIndicator", I .. "SL40/init.lua", nil, { { "PNT_SL40_CENTER", "PNT_SL40_DOWN", "PNT_SL40_RIGHT" } } }

dofile(LockOn_Options.common_script_path .. "KNEEBOARD/declare_kneeboard_device.lua")
