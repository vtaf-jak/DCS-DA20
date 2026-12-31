-- Night lighting strengths. Change a number, save, restart the mission: no model rebuild needed (1.0 = as designed,
-- 0 = off, at most 2.0). The INST LT knob dims the first two in the cockpit.
DA20_LIGHTS = {
    backlight = 1.0,     -- gauge faces, needles, radio and G500 key lettering
    flood     = 1.0,     -- the two panel lamps in the overhead light module behind the pilots' heads
    map       = 1.0,     -- the map light in the same module (MAP switch)
    night_dim = 1.0,     -- how far the green / amber / red lights and the radio displays dim after dark (0 = not at all)
}
