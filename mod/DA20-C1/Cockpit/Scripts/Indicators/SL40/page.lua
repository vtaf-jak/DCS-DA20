-- SL40 COM 2 display: one line of 16 characters, red-orange 5 x 7 dot matrix (unlit dots faintly visible), over the black window of the
-- model; the lettering and the little lamps in the window belong to the model. Text from Systems/sl40.lua.
dofile(LockOn_Options.script_path .. "Indicators/da20_ind_defs.lua")
dofile(LockOn_Options.script_path .. "Indicators/display_sizes.lua")
HALF_W = DISPLAY_HALF_W.SL40
local A = ASPECT
-- the characters take 47 % of the window, a third of its height (measured on photos of two DA20-C1)
local X0, Y0, SZ, ADV = -0.88, 0.004, 0.056, 0.0594
local function wide(e) e.stringdefs[2] = ADV * HALF_W return e end
grp("sl40_root", 0, 0, nil, { "SL40_PWR" }, { vis(0) })
wide(text("sl40_unlit", X0, Y0, "~~~~~~~~~~~~~~~~", "SL40_FU", SZ, "LeftCenter", "sl40_root", nil, nil, 1, NOCLIP))
wide(text("sl40_txt", X0, Y0, nil, "SL40_FA", SZ, "LeftCenter", "sl40_root", "SL40_TXT", nil, 1, NOCLIP))
-- dims by itself after dark, between the two display levels of its system functions
dimmer("sl40", "SL40_DIM", "sl40_root", A)
