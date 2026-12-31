-- Diamond DA20-C1 Eclipse (G500 glass cockpit) for DCS World
-- External flight model + clickable cockpit community mod
local self_ID = "DA20-C1 by community"

declare_plugin(self_ID, {
    installed      = true,
    dirName        = current_mod_path,
    displayName    = _("DA20-C1 Eclipse"),
    fileMenuName   = _("DA20-C1"),
    update_id      = "DA20-C1",
    version        = "1.0.0",
    state          = "installed",
    developerName  = _("DA20-C1 mod"),
    info           = _("Diamond DA20-C1 Eclipse two-seat trainer: Continental IO-240-B (125 hp), fixed-pitch propeller, G500 PFD/MFD. External flight model calibrated to the DA20-C1 AFM."),
    binaries       = { "DA20_EFM" },
    LogBook        = { { name = _("DA20-C1"), type = "DA20-C1" } },
    Missions       = { { name = _("DA20-C1"), dir = "Missions" } },      -- Missions/QuickStart: main menu, INSTANT ACTION
    Skins          = { { name = _("DA20-C1"), dir = "Skins/1" } },       -- icons of the main menu (the INSTANT ACTION page needs this entry)
    InputProfiles  = { ["DA20-C1"] = current_mod_path .. "/Input/DA20-C1" },
})

mount_vfs_model_path    (current_mod_path .. "/Shapes")
mount_vfs_model_path    (current_mod_path .. "/Cockpit/Shapes")
mount_vfs_texture_path  (current_mod_path .. "/Textures")
mount_vfs_texture_path  (current_mod_path .. "/Cockpit/Textures")
mount_vfs_liveries_path (current_mod_path .. "/Liveries")
mount_vfs_sound_path    (current_mod_path .. "/Sounds")

dofile(current_mod_path .. "/Views.lua")
dofile(current_mod_path .. "/Suspension.lua")

local FM = {
    [1] = self_ID,
    [2] = "DA20_EFM",
    center_of_mass    = { 0.0, 0.0, 0.0 },
    -- Ixx (roll), Iyy (yaw), Izz (pitch), Ixy  [kg m2] - empty aircraft + crew estimate
    moment_of_inertia = { 900.0, 1850.0, 1150.0, 0.0 },
    suspension        = suspension,
    disable_built_in_oxygen_system = true,
}

make_flyable("DA20-C1", current_mod_path .. "/Cockpit/Scripts/", FM, current_mod_path .. "/comm.lua")

dofile(current_mod_path .. "/DA20-C1.lua")
make_view_settings("DA20-C1", ViewSettings, SnapViews)

plugin_done()
