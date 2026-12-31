-- Diamond DA20-C1 Eclipse - unit definition
-- Player aircraft fly the external flight model (bin/DA20_EFM.dll). The SFM_Data block below is only used
-- for AI-controlled DA20s and is a simplified fit to the same AFM numbers.
local LB = 0.45359237
local FT = 0.3048
local KT = 0.514444

local function all_countries()
    return {"Abkhazia","Algeria","Argentina","Australia","Austria","Belarus","Belgium","Brazil","Bulgaria","Canada","China","Chile",
        "Croatia","Cuba","Czech Republic","Cyprus","Denmark","Egypt","Finland","France","Georgia","Germany","Ghana","Greece","Honduras",
        "Hungary","India","Indonesia","Insurgents","Iran","Iraq","Israel","Italy","Japan","Jordan","Kazakhstan","Lebanon","Libya",
        "Malaysia","Mexico","Morocco","The Netherlands","Nigeria","North Korea","Norway","Oman","Pakistan","Peru","Philippines","Poland",
        "Qatar","Romania","Russia","Saudi Arabia","Serbia","Slovakia","Slovenia","South Africa","South Korea","South Ossetia","Spain",
        "Sudan","Sweden","Switzerland","Syria","Thailand","Tunisia","Turkey","UK","Ukraine","United Arab Emirates",
        "UN","USA","USAF Aggressors","Venezuela","Vietnam","Yemen",
        "CJTF Blue","CJTF Red","Afghanistan","Bahrain","Bolivia","Ecuador","Ethiopia","GDR","Kuwait","New Zealand","Portugal","USSR","Yugoslavia"}
end

DA20_C1 = {
    Name        = "DA20-C1",
    DisplayName = _("DA20-C1 Eclipse (G500)"),
    ViewSettings = ViewSettings,
    Countries   = all_countries(),

    HumanCockpit     = true,
    HumanCockpitPath = current_mod_path .. "/Cockpit/Scripts/",

    Picture = "DA20-C1.png",
    Rate    = 5,
    Shape   = "DA20-C1",
    shape_table_data = {
        {
            file        = "DA20-C1",
            life        = 6,
            vis         = 2,
            desrt       = "DA20-C1-wreck",
            fire        = { 120, 1 },
            username    = "DA20-C1",
            index       = WSTYPE_PLACEHOLDER,
            classname   = "lLandPlane",
            positioning = "BYNORMAL",
        },
        { name = "DA20-C1-wreck", file = "DA20-C1-wreck", fire = { 240, 2 } },
    },
    mapclasskey = "P0091000064",
    attribute   = { wsType_Air, wsType_Airplane, wsType_Cruiser, WSTYPE_PLACEHOLDER, "Transports" },
    Categories  = {},
    WorldID     = WSTYPE_PLACEHOLDER,

    -------------------------------------------------------------------------------------------- masses
    M_empty     = 1166 * LB + 6,     -- 535 kg incl. unusable fuel and oil
    M_nominal   = 1580 * LB,
    M_max       = 1764 * LB,         -- 800 kg MTOW
    M_fuel_max  = 24.5 * 3.785 * 0.719,  -- 66.7 kg: 24 US gal usable + 0.5 unusable
    H_max       = 13120 * FT,
    average_fuel_consumption = 0.0018,
    CAS_min     = 45 * KT,
    V_opt       = 105 * KT,
    V_take_off  = 52 * KT,
    V_land      = 55 * KT,
    V_max_sea_level = 135 * KT,
    V_max_h     = 130 * KT,
    Vy_max      = 4.2,
    Mach_max    = 0.25,
    Ny_min      = -2.2,
    Ny_max      = 4.4,
    Ny_max_e    = 4.4,
    AOA_take_off = 0.12,
    bank_angle_max = 60,
    range       = 900,

    -------------------------------------------------------------------------------------------- geometry
    length      = 7.17,
    height      = 2.19,
    wing_area   = 11.6,
    wing_span   = 10.87,
    wing_type   = 0,
    flaps_maneuver = 0.33,
    has_afteburner = false,
    has_speedbrake = false,
    has_differential_stabilizer = false,
    radar_can_see_ground = false,
    stores_number = 0,
    is_tanker   = false,
    tand_gear_max = 0.577,
    nose_gear_pos   = { 1.315, -0.93, 0.0 },
    main_gear_pos   = { -0.31, -0.93, 0.95 },
    nose_gear_amortizer_direct_stroke        = 0.0,
    nose_gear_amortizer_reversal_stroke      = -0.06,
    nose_gear_amortizer_normal_weight_stroke = -0.04,
    main_gear_amortizer_direct_stroke        = 0.0,
    main_gear_amortizer_reversal_stroke      = -0.08,
    main_gear_amortizer_normal_weight_stroke = -0.06,
    nose_gear_wheel_diameter = 0.42,
    main_gear_wheel_diameter = 0.42,

    -------------------------------------------------------------------------------------------- engine (AI / misc)
    sounderName    = "Aircraft/Planes/DA20-C1",       -- engine heard from outside: Sounds/Sounders/Aircraft/Planes/DA20-C1.lua
    thrust_sum_max = 175,
    thrust_sum_ab  = 175,
    engines_count  = 1,
    engines_nozzles = {
        [1] = { pos = { 1.12, -0.40, 0.17 }, elevation = -60, diameter = 0.05, exhaust_length_ab = 0.0,
                exhaust_length_ab_K = 0.0, smokiness_level = 0.02, engine_number = 1 },
    },
    IR_emission_coeff    = 0.04,
    IR_emission_coeff_ab = 0,
    RCS = 1.2,
    detection_range_max = 0,

    crew_size = 2,
    crew_members = {
        [1] = { ejection_seat_name = 0, drop_canopy_name = 0, pos = { -0.246, 0.30, -0.266 }, canopy_pos = { 0.0, 0.0, 0.0 },
                can_be_playable = true, ejection_order = 1, role = "pilot", role_display_name = _("Pilot (left seat)") },
        [2] = { ejection_seat_name = 0, drop_canopy_name = 0, pos = { -0.246, 0.30, 0.266 }, canopy_pos = { 0.0, 0.0, 0.0 },
                can_be_playable = true, ejection_order = 2, role = "instructor", role_display_name = _("Right seat") },
    },
    CanopyGeometry = { azimuth = { -160.0, 160.0 }, elevation = { -45.0, 90.0 } },
    fires_pos = {
        [1] = { 0.2, 0.0, 0.0 }, [2] = { -0.2, -0.3, 1.2 }, [3] = { -0.2, -0.3, -1.2 }, [4] = { -0.3, -0.2, 2.6 },
        [5] = { -0.3, -0.2, -2.6 }, [6] = { -0.4, -0.15, 4.2 }, [7] = { -0.4, -0.15, -4.2 }, [8] = { -2.0, 0.1, 0.0 },
        [9] = { 1.3, 0.0, 0.0 }, [10] = { 1.3, 0.0, 0.0 }, [11] = { 1.3, 0.0, 0.0 },
    },

    Sensors = {},
    Countermeasures = {},
    HumanRadio = {
        frequency    = 124.000,
        editable     = true,
        minFrequency = 118.000,
        maxFrequency = 136.975,
        modulation   = MODULATION_AM,
    },
    panelRadio = {
        [1] = {
            name = _("COM1 (GNS 430W)"),
            range = { { min = 118.0, max = 136.975 } },
            channels = {},
        },
    },

    Pylons = {},
    -- weights, read by the flight model (empty aircraft 535 kg, maximum take-off mass 800 kg)
    AddPropAircraft = {
        { id = "PilotWeight",     control = "spinbox", label = _("Pilot (left seat)"),      defValue = 80, min = 40, max = 120, dimension = "kg", playerOnly = true },
        { id = "PassengerWeight", control = "spinbox", label = _("Passenger (right seat)"), defValue = 0,  min = 0,  max = 120, dimension = "kg", playerOnly = true,
          hint = _("0: empty seat. A second player counts with 80 kg if this is 0.") },
        { id = "BaggageWeight",   control = "spinbox", label = _("Baggage (20 kg at most)"), defValue = 0, min = 0,  max = 20,  dimension = "kg", playerOnly = true },
        -- who may take the aircraft over with C in a shared cockpit (DCS's own option for its two-seaters)
        { id = "NetCrewControlPriority", control = "comboList", label = _("Controls with two players"), playerOnly = true, defValue = -2, wCtrl = 150,
          values = { { id = -2, dispName = _("Both may take them") }, { id = -1, dispName = _("Ask the other one") },
                     { id = 0, dispName = _("Left seat first") }, { id = 1, dispName = _("Right seat first") } } },
    },
    Tasks = { aircraft_task(Transport) },
    DefaultTask = aircraft_task(Transport),

    -------------------------------------------------------------------------------------------- failures (mission editor)
    Failures = {
        { id = "ENGINE_FAILURE",     label = _("Engine failure"),                     enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "ENGINE_ROUGH",       label = _("Engine running rough"),               enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "MAGNETO_L",          label = _("Left magneto failure"),               enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "MAGNETO_R",          label = _("Right magneto failure"),              enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "FUEL_PUMP_ENGINE",   label = _("Engine-driven fuel pump failure"),    enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "FUEL_PUMP_ELECTRIC", label = _("Electric fuel pump failure"),         enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "GENERATOR",          label = _("Generator failure"),                  enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "FLAP_MOTOR",         label = _("Flap motor failure"),                 enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "TRIM_RUNAWAY",       label = _("Electric trim runaway (nose up)"),    enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "PITOT_BLOCKED",      label = _("Pitot tube blocked"),                 enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "STATIC_BLOCKED",     label = _("Static port blocked"),                enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "AHRS",               label = _("G500 AHRS failure"),                  enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
        { id = "ADC",                label = _("G500 air data computer failure"),     enable = false, hh = 0, mm = 0, mmint = 1, prob = 100 },
    },

    -------------------------------------------------------------------------------------------- AI flight model
    SFM_Data = {
        aerodynamics = {
            Cy0      = 0.30,
            Mzalfa   = 4.5,
            Mzalfadt = 0.8,
            kjx      = 2.0,
            kjz      = 0.0011,
            Czbe     = -0.012,
            cx_gear  = 0.0,
            cx_flap  = 0.045,
            cy_flap  = 0.55,
            cx_brk   = 0.0,
            table_data = {
                --  M     Cx0     Cya    B      B4     Omxmax  Aldop  Cymax
                { 0.00, 0.032,  0.083, 0.039, 0.0,   1.2,    15.0,  1.45 },
                { 0.10, 0.032,  0.083, 0.039, 0.0,   1.3,    15.0,  1.45 },
                { 0.20, 0.033,  0.083, 0.039, 0.0,   1.3,    15.0,  1.45 },
                { 0.30, 0.036,  0.083, 0.040, 0.0,   1.2,    15.0,  1.40 },
                { 0.60, 0.060,  0.083, 0.060, 0.0,   0.8,    12.0,  1.10 },     -- (never reached: keeps DCS from extending the lines above)
                { 0.90, 0.150,  0.070, 0.200, 0.0,   0.3,     8.0,  0.60 },
            },
        },
        engine = {
            Nmg      = 30.0,
            MinRUD   = 0.0,
            MaxRUD   = 1.0,
            MaksRUD  = 1.0,
            ForsRUD  = 1.0,
            -- 3 = E_TURBOPROP: DCS then flies the bot with the thrust table below, which is that of the DA20. With 2 (E_PISTON) it works out the power
            -- from cylinder volume, manifold pressure and some twenty more values; without them the bot's position was "not a number" (black screen)
            typeng   = 3,
            hMaxEng  = 5.0,
            dcx_eng  = 0.0015,
            cemax    = 0.037,
            cefor    = 0.037,
            dpdh_m   = 280.0,
            dpdh_f   = 280.0,
            table_data = {
                --  M     Pmax(N) Pfor(N)
                { 0.00, 1750.0, 1750.0 },
                { 0.10, 1450.0, 1450.0 },
                { 0.15, 1150.0, 1150.0 },
                { 0.20,  850.0,  850.0 },
                { 0.25,  560.0,  560.0 },
                { 0.30,  300.0,  300.0 },
                { 0.60,   50.0,   50.0 },
                { 0.90,   50.0,   50.0 },
            },
        },
    },

    -------------------------------------------------------------------------------------------- damage
    Damage = verbose_to_dmg_properties({
        -- every collision shell and line of DA20-C1.edm needs a cell here, or DCS drops the whole damage model
        -- ("Corrupt damage model" in dcs.log)
        ["NOSE_CENTER"]         = { critical_damage = 3 },
        ["COCKPIT"]             = { critical_damage = 1 },
        ["ENGINE"]              = { critical_damage = 2 },
        ["FUSELAGE_LEFT_SIDE"]  = { critical_damage = 3 },
        ["FUSELAGE_RIGHT_SIDE"] = { critical_damage = 3 },
        ["FUSELAGE_BOTTOM"]     = { critical_damage = 4 },
        ["FUSELAGE_TOP"]        = { critical_damage = 4 },
        ["WING_L_IN"]           = { critical_damage = 4, deps_cells = { "WING_L_CENTER" } },
        ["WING_R_IN"]           = { critical_damage = 4, deps_cells = { "WING_R_CENTER" } },
        ["WING_L_CENTER"]       = { critical_damage = 3, deps_cells = { "WING_L_OUT" } },
        ["WING_R_CENTER"]       = { critical_damage = 3, deps_cells = { "WING_R_OUT" } },
        ["WING_L_OUT"]          = { critical_damage = 2 },
        ["WING_R_OUT"]          = { critical_damage = 2 },
        ["TAIL"]                = { critical_damage = 3, deps_cells = { "RUDDER", "STABILIZATOR_L", "STABILIZATOR_R" } },
        ["STABILIZATOR_L"]      = { critical_damage = 2 },
        ["STABILIZATOR_R"]      = { critical_damage = 2 },
        ["RUDDER"]              = { critical_damage = 1 },
        ["WHEEL_F"]             = { critical_damage = 2 },
        ["WHEEL_L"]             = { critical_damage = 2 },
        ["WHEEL_R"]             = { critical_damage = 2 },
        -- propeller: any contact goes to the flight model, which bends it (ed_fm_on_damage, prop strike)
        ["BLADE_1_OUT"]         = { critical_damage = 1 },
        ["BLADE_2_OUT"]         = { critical_damage = 1 },
    }, {
        -- collision lines: which cell a contact counts for
        ["FRONT_GEAR"] = 83, ["LEFT_GEAR"] = 84, ["RIGHT_GEAR"] = 85,
        ["WING_L_LINE"] = 23, ["WING_R_LINE"] = 24, ["TAIL_LINE"] = 55,
        ["STAB_L_LINE"] = 47, ["STAB_R_LINE"] = 48,
        ["PROP_LINE_1"] = 66, ["PROP_LINE_2"] = 69,
    }),
    DamageParts = {},

    -------------------------------------------------------------------------------------------- lights (AI / multiplayer)
    -- the external lights (args 190-193 nav / tail / strobe, 208 landing, 209 taxi) are driven by the flight model DLL
    -- from the panel switches, breakers and bus voltage. They are deliberately not listed here: DCS's own light
    -- controller would otherwise write its (off) state into the same arguments every frame and the lights never show.
    lights_data = { typename = "collection", lights = {} },

    net_animation = { 453, 454, 455, 456, 0, 3, 5, 9, 10, 11, 12, 15, 16, 17, 38, 190, 191, 192, 193, 208, 209, 413, 414, 415, 430, 431, 432, 450, 451, 452, 457 },

    LandRWCategories    = { { Name = "AirfieldLanding" } },
    TakeOffRWCategories = { { Name = "AirfieldTakeoff" } },
}

add_aircraft(DA20_C1)
