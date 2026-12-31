shape_name   = "Cockpit_DA20-C1"
is_EDM       = true
new_model_format = true
ambient_light    = { 255, 255, 255 }
ambient_color_day_texture    = { 72, 100, 160 }
ambient_color_night_texture  = { 40, 60, 150 }
ambient_color_from_devices   = { 50, 50, 40 }
ambient_color_from_panels    = { 35, 25, 25 }
dusk_border                  = 0.4
draw_pilot                   = false
external_model_canopy_arg    = 38
use_external_views           = false
day_texture_set_value        = 0.0
night_texture_set_value      = 0.1

local controllers = LoRegisterPanelControls()

-- all needles, lights and lever animations are bound to cockpit parameters
-- (written by the external flight model and the Lua cockpit devices)
dofile(LockOn_Options.script_path .. "gauges_generated.lua")
dofile(LockOn_Options.script_path .. "gauges_n227.lua")

need_to_be_closed = true
