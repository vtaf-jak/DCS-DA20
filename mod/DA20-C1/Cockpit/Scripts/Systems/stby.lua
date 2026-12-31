-- Standby instruments: pneumatic airspeed, altimeter (own Kollsman), electric horizon with "PULL TO CAGE" knob, wet magnetic compass.
-- The horizon follows the manual of the electric unit in the real aircraft: the red flag watches the supply of its motor,
-- not the gyro. Three minutes after switching on the picture is steady; PULL TO CAGE levels the drum to the instrument CASE at once, whatever the
-- aircraft does; the knob is only pulled, not turned. The aircraft symbol has an adjuster of its own at the bottom centre, 4 degrees up and down,
-- to suit the height of the pilot's eyes (Diamond's version has a cover over it, the black tab; here the mouse wheel turns it). Without power the
-- wheel runs down in ten minutes, the first four of them are still usable. It erects itself at 5 degrees a minute, towards what a plumb bob
-- would call down: a standard rate turn or a long acceleration leaves it up to three degrees wrong, it corrects itself afterwards.
-- The compass card hangs level only while the aircraft flies straight: its magnets also feel the dip of the earth's field. Turning to the north
-- it lags behind, turning to the south it runs ahead; on east and west it swings to the north when accelerating, to the south when slowing down.
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")
dofile(LockOn_Options.script_path .. "Systems/da20_gauge_params.lua")

local dev = da20_link_dev(GetSelf())
local DT = 0.02
make_default_activity(DT)
local sensor = get_base_data()
local sin, cos, sqrt, rad, deg, atan2, asin = math.sin, math.cos, math.sqrt, math.rad, math.deg, math.atan2, math.asin

-- Between two settings of a parameter DCS moves the pointer on with the speed of the last change. A value that is set only when it changes (a
-- knob's click, or anything that comes over the network to the right seat) therefore runs away to its end stop until it is set again. So
-- everything that moves something in the cockpit and has not changed since the last update is set once more.
local still = {}
for i, n in ipairs(DA20_GAUGE_PARAMS) do still[i] = { h = get_param_handle(n) } end
local function hold_still()
    for _, q in ipairs(still) do
        local v = q.h:get()
        if type(v) == "number" then
            if v == q.v then q.h:set(v) else q.v = v end
        end
    end
end

local baro, baro_at = 29.92, 29.92  -- set with the knob; where the scale is (it follows in a moment)
local gyro_rpm = 0                  -- 0..1 spin
local caged = false
local symbol, symbol_at = 0, 0      -- height of the aircraft symbol, degrees on the pitch scale
local young = 0                     -- 1 = just started: erects faster for the first minutes
local HANG_P, HANG_R = rad(-9), rad(24)      -- how the drum hangs with the gyro stopped
-- axes: x magnetic north, y up, z east
local sx, sy, sz = 0, 1, 0          -- axis of the wheel; upright = the horizon is right
local bx, by, bz = 0, 1, 0          -- the same seen from the aircraft (forward, up, right), one step ago
local compass, compass_rate = 0, 0
local dip, dip_t = rad(60), 0

dev:listen_command(device_commands.stby_baro)
dev:listen_command(device_commands.stby_cage)
dev:listen_command(device_commands.stby_symbol)

-- the aircraft's axes: forward, up, right
local fx, fy, fz, ux, uy, uz, rx, ry, rz = 1, 0, 0, 0, 1, 0, 0, 0, 1
local function axes()
    local p, r, h = sensor.getPitch(), sensor.getRoll(), sensor.getMagneticHeading()
    local sp, cp, sr, cr, sh, ch = sin(p), cos(p), sin(r), cos(r), sin(h), cos(h)
    fx, fy, fz = cp * ch, sp, cp * sh
    ux, uy, uz = -sp * ch * cr - sh * sr, cp * cr, -sp * sh * cr + ch * sr
    rx, ry, rz = -sh * cr + sp * ch * sr, -cp * sr, ch * cr + sp * sh * sr
end
local function to_body(x, y, z) return x * fx + y * fy + z * fz, x * ux + y * uy + z * uz, x * rx + y * ry + z * rz end
local function to_earth(f, u, r) return f * fx + u * ux + r * rx, f * fy + u * uy + r * ry, f * fz + u * uz + r * rz end
local function unit(x, y, z)
    local n = sqrt(x * x + y * y + z * z)
    if n < 1e-4 then return 0, 1, 0 end
    return x / n, y / n, z / n
end
-- turns a towards b by the angle w at most
local function turn(ax, ay, az, bx_, by_, bz_, w)
    local dx, dy, dz = bx_ - ax, by_ - ay, bz_ - az
    local d = sqrt(dx * dx + dy * dy + dz * dz)
    if d < 1e-6 then return ax, ay, az end
    local k = math.min(1, w / d)
    return unit(ax + dx * k, ay + dy * k, az + dz * k)
end
local function hanging() return sin(HANG_P), cos(HANG_P) * cos(HANG_R), -cos(HANG_P) * sin(HANG_R) end

function post_initialize()
    baro = 29.92
    pset("DA20_STBY_BARO_INHG", baro)
    pset("DA20_STBY_SYMBOL", symbol)
    axes()
    if da20_is_hot() then gyro_rpm = 1
    else young = 1; sx, sy, sz = to_earth(hanging()) end
    bx, by, bz = to_body(sx, sy, sz)
    compass = deg(sensor.getMagneticHeading()) % 360
end

function SetCommand(command, value)
    if command == device_commands.stby_baro then
        baro = clamp(baro + (value > 0 and 0.01 or -0.01), 27.9, 31.4)
    elseif command == device_commands.stby_cage then
        if value > 0.5 and not caged then da20_click() end
        caged = value > 0.5
    elseif command == device_commands.stby_symbol then
        symbol = clamp(symbol + (value > 0 and 0.25 or -0.25), -4, 4)
    end
end

local function horizon(ax, ay, az)
    local powered = bus_volts() > 10 and cb_in("AH")
    if powered then gyro_rpm = math.min(1, gyro_rpm + DT / 60) else gyro_rpm = math.max(0, gyro_rpm - (0.006 + gyro_rpm) * DT / 210) end
    if powered and gyro_rpm > 0.99 then young = math.max(0, young - DT / 120) elseif gyro_rpm < 0.3 then young = 1 end
    -- a slow wheel does not hold its attitude: the drum goes with the case, and hangs over in the end
    local hold = clamp((gyro_rpm - 0.08) / 0.27, 0, 1)
    if hold < 1 then
        local cx, cy, cz = to_earth(bx, by, bz)
        sx, sy, sz = unit(cx + (sx - cx) * hold, cy + (sy - cy) * hold, cz + (sz - cz) * hold)
    end
    if caged then sx, sy, sz = turn(sx, sy, sz, ux, uy, uz, 8 * DT)
    elseif powered or gyro_rpm > 0.3 then
        local rate = rad(5 / 60) * (1 + 3 * young) * gyro_rpm
        local e = sqrt((ax - sx) ^ 2 + (ay - sy) ^ 2 + (az - sz) ^ 2)
        sx, sy, sz = turn(sx, sy, sz, ax, ay, az, rate * math.min(1, e / rad(0.5)) * DT)
    elseif gyro_rpm < 0.2 then
        local hx, hy, hz = to_earth(hanging())
        sx, sy, sz = turn(sx, sy, sz, hx, hy, hz, 0.05 * DT)
    end
    bx, by, bz = to_body(sx, sy, sz)
    local p, r = asin(clamp(bx, -1, 1)), atan2(-bz, by)
    pset("DA20_STBY_ATT_PITCH", p)
    pset("DA20_STBY_ATT_ROLL", r)
    -- for the other seat of a shared cockpit (right_horizon)
    pset("DA20_STBY_DRUM_P", p)
    pset("DA20_STBY_DRUM_R", r)
    pset("DA20_STBY_SX", sx)
    pset("DA20_STBY_SY", sy)
    pset("DA20_STBY_SZ", sz)
    pset("DA20_STBY_FREE", caged and 0 or hold)
    pset("DA20_STBY_GYRO", gyro_rpm)
    pset("DA20_STBY_ATT_FLAG", powered and 0 or 1)
end

-- The right seat of a shared cockpit: DCS shows the aircraft a little later there, and this horizon has to agree with the one outside. So it gets
-- the axis of the wheel and puts the drum where that is, seen from the aircraft as this computer shows it. A drum that goes with the case (caged,
-- or a wheel that hardly turns) is taken over as it is.
local function right_horizon()
    local p, r, free = pget("DA20_STBY_DRUM_P"), pget("DA20_STBY_DRUM_R"), pget("DA20_STBY_FREE")
    if free > 0 then
        local f, u, s = to_body(pget("DA20_STBY_SX"), pget("DA20_STBY_SY"), pget("DA20_STBY_SZ"))
        local two = 2 * math.pi
        p = p + (asin(clamp(f, -1, 1)) - p) * free
        r = (r + ((atan2(-s, u) - r + math.pi) % two - math.pi) * free + math.pi) % two - math.pi
    end
    pset("DA20_STBY_ATT_PITCH", p)
    pset("DA20_STBY_ATT_ROLL", r)
end

-- what the card shows when it is at rest: the field in the plane of the card, which hangs from its pivot and leans at most 20 degrees in its bowl
local function card(ax, ay, az)
    local cx, cy, cz = ax, ay, az
    local c = cx * ux + cy * uy + cz * uz
    if c < 0.9397 then
        local a = math.acos(clamp(c, -1, 1))
        cx, cy, cz = turn(ux, uy, uz, ax, ay, az, 2 * sin(rad(10)) * math.min(1, a / rad(20)))
    end
    local hx, hy = cos(dip), -sin(dip)
    local d = hx * cx + hy * cy
    local nx, ny, nz = hx - d * cx, hy - d * cy, -d * cz
    local k = fx * cx + fy * cy + fz * cz
    local gx, gy, gz = fx - k * cx, fy - k * cy, fz - k * cz
    local ex, ey, ez = ny * cz - nz * cy, nz * cx - nx * cz, nx * cy - ny * cx
    local a, b = gx * ex + gy * ey + gz * ez, gx * nx + gy * ny + gz * nz
    if a * a + b * b < 1e-8 then return compass end
    return deg(atan2(a, b)) % 360
end

local terrain
do local ok, t = pcall(require, "terrain"); if ok and type(t) == "table" then terrain = t end end

-- Airspeed, altimeter and compass: each seat of a shared cockpit moves its own (the flight model gives it the air data of the computer that flies)
local function plumb()                          -- which way a plumb bob in the cockpit calls up
    local nx, ny, nz = pget("DA20_NX"), pget("DA20_NY"), pget("DA20_NZ")
    if nx * nx + ny * ny + nz * nz > 0.04 then return unit(to_earth(nx, ny, nz)) end
    return 0, 1, 0
end
local function pneumatic()
    -- airspeed (from the same pitot-static probe)
    pset("DA20_STBY_ASI", clamp(pget("DA20_IAS_KT"), 0, 200))
    -- altimeter drums / needles
    local alt = pget("DA20_STBY_ALT_FT")
    pset("DA20_STBY_ALT_100", (alt % 1000) / 1000)
    pset("DA20_STBY_ALT_1000", (alt % 10000) / 10000)
    pset("DA20_STBY_ALT_10000", (alt % 100000) / 100000)
end
local function magnetic(ax, ay, az)
    -- the dip of the field follows from the latitude
    dip_t = dip_t - DT
    if dip_t <= 0 then
        dip_t = 60
        pcall(function() local x, _, z = sensor.getSelfCoordinates(); local lat = terrain.convertMetersToLatLon(x, z); if lat then dip = math.atan(2 * math.tan(rad(clamp(lat, -75, 75)))) end end)
    end
    local d = ((card(ax, ay, az) - compass + 540) % 360) - 180
    compass_rate = compass_rate + (d * 6 - compass_rate * 2.5) * DT
    compass = (compass + compass_rate * DT) % 360
    pset("DA20_COMPASS", compass)
end

local function follow(at, to, step) return math.abs(to - at) <= step and to or at + (to > at and step or -step) end

function update()
    baro_at, symbol_at = follow(baro_at, baro, 0.6 * DT), follow(symbol_at, symbol, 12 * DT)
    pset("DA20_STBY_BARO_INHG", baro_at)
    pset("DA20_STBY_SYMBOL", symbol_at)
    hold_still()

    pneumatic()
    axes()
    local ax, ay, az = plumb()
    horizon(ax, ay, az)
    magnetic(ax, ay, az)
end

da20_link_install("STBY", DT, { right = function() hold_still(); axes(); right_horizon(); pneumatic(); magnetic(plumb()) end })
need_to_be_closed = false
