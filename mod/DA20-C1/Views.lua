-- Camera settings. The cockpit model origin sits at the pilot's (left seat) eye point. Both seats use that same point and the
-- same cockpit model; the right seat only starts, and may move its head, SEAT2 metres further right.
local SEAT2 = 0.532
ViewSettings = {
    Cockpit = {
        [1] = {
            CockpitLocalPoint      = { -0.246, 0.798, -0.266 },
            CameraViewAngleLimits  = { 20.0, 120.0 },
            CameraAngleRestriction = { false, 90.0, 0.5 },
            CameraAngleLimits      = { 200.0, -80.0, 90.0 },
            EyePoint               = { 0.0, 0.0, 0.0 },
            ShoulderSize           = 0.2,
            Allow360rotation       = false,
            limits_6DOF            = {
                x = { -0.38, 0.30 },     -- far enough back to look into the baggage area (ELT)
                y = { -0.25, 0.10 },     -- the canopy is about 0.18 m above the eye
                z = { -0.18, 0.45 },
                roll = 60.0,
            },
        },
        [2] = {
            CockpitLocalPoint      = { -0.246, 0.798, -0.266 },
            CameraViewAngleLimits  = { 20.0, 120.0 },
            CameraAngleRestriction = { false, 90.0, 0.5 },
            CameraAngleLimits      = { 200.0, -80.0, 90.0 },
            EyePoint               = { 0.0, 0.0, 0.0 },
            ShoulderSize           = 0.2,
            Allow360rotation       = false,
            limits_6DOF            = {
                x = { -0.38, 0.30 },
                y = { -0.25, 0.10 },
                z = { SEAT2 - 0.40, SEAT2 + 0.18 },
                roll = 60.0,
            },
        },
    },
    Chase = {
        LocalPoint    = { -6.0, 1.5, -2.5 },
        AnglesDefault = { 0.0, -8.0 },
    },
    Arcade = {
        LocalPoint    = { -15.0, 4.0, 0.0 },
        AnglesDefault = { 0.0, -8.0 },
    },
}

local function view(fov, h, v, x, y, z)
    return { viewAngle = fov, hAngle = h, vAngle = v, x_trans = x, y_trans = y, z_trans = z, rollAngle = 0.0 }
end
-- a close look at something: tx ahead, ty up, tz right of the left seat's eye (m); from the point x, y, z
local function look(fov, tx, ty, tz, x, y, z)
    local d = math.sqrt((tx - x) ^ 2 + (tz - z) ^ 2)
    return view(fov, -math.deg(math.atan2(tz - z, tx - x)), math.deg(math.atan2(ty - y, d)), x, y, z)
end

-- DCS: entry n + 1 is snap view n (LWin + Num n, held). The keys 3, 4, 5 and 6 (held) look at the G500, the GNS 430, the engine gauges
-- and the radio stack: snap views 2, 0, 3 and 7.
local function snaps(z0, zmin, zmax)
    local function near(z) return math.max(zmin, math.min(zmax, z)) end
    return {
        [1]  = look(28.0, 0.670, -0.212, 0.367, 0.25, -0.13, near(0.367)),     -- 0: GNS 430
        [2]  = look(58.0, 0.675, -0.360, 0.080, 0.15, -0.10, near(0.080)),     -- 1: switches along the bottom
        [3]  = look(46.0, 0.675, -0.228, 0.007, 0.22, -0.13, near(0.007)),     -- 2: G500
        [4]  = look(56.0, 0.690, -0.255, 0.540, 0.24, -0.15, near(0.440)),     -- 3: engine gauges
        [5]  = view(90.0, 80.0, 0.0, 0.0, 0.0, z0),                            -- 4: left
        [6]  = look(64.0, 0.675, -0.190, 0.200, 0.05, -0.02, near(0.200)),     -- 5: the whole panel
        [7]  = view(90.0, -80.0, 0.0, 0.0, 0.0, z0),                           -- 6: right
        [8]  = look(48.0, 0.672, -0.235, 0.367, 0.24, -0.13, near(0.367)),     -- 7: radio stack
        [9]  = view(90.0, 0.0, 30.0, 0.0, 0.0, z0),                            -- 8: up
        [10] = look(50.0, 0.677, -0.290, 0.700, 0.22, -0.15, near(0.600)),     -- 9: circuit breakers
        [11] = view(30.0, 0.0, 0.0, 0.0, 0.0, z0),                             -- mirrors (none)
        [12] = view(30.0, 0.0, 0.0, 0.0, 0.0, z0),
        [13] = view(75.0, 0.0, -12.0, 0.0, 0.0, z0),                           -- the normal view
    }
end
SnapViews = {
    [1] = snaps(0.0, -0.17, 0.44),
    [2] = snaps(SEAT2, SEAT2 - 0.39, SEAT2 + 0.17),
}
