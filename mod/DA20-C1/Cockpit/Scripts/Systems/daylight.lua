-- How dark it is outside, from the sun's height at the aircraft's place, the mission date and the mission clock:
-- 0 = daylight (sun 4 degrees up or more) .. 1 = night (6 degrees below the horizon).
local sensor_d = get_base_data()
local TZ = { Caucasus = 4, PersianGulf = 4, ["Persian Gulf"] = 4, Syria = 3, Nevada = -7, Normandy = 1, TheChannel = 1,
             ["The Channel"] = 1, MarianaIslands = 10, ["Mariana Islands"] = 10, Falklands = -3, SouthAtlantic = -3,
             ["South Atlantic"] = -3, Sinai = 2, SinaiMap = 2, Kola = 3, Afghanistan = 4.5, Iraq = 3, GermanyCW = 1 }
local tz = nil
do
    local ok, name = pcall(get_terrain_related_data, "name")
    if ok and name then tz = TZ[name] end
end

local function day_of_year()
    local d = LockOn_Options.date
    if type(d) ~= "table" or not d.month or not d.day then return 172 end      -- unknown: midsummer
    return math.floor(30.44 * (d.month - 1) + d.day + 0.5)
end

function da20_sun_elevation()
    local t = get_absolute_model_time and get_absolute_model_time() or 43200
    local lat, lon = 43, nil
    local ok, la, lo = pcall(function()
        local x, _, z = sensor_d.getSelfCoordinates()
        local a, b = lo_to_geo_coords(x, z)
        return a, b
    end)
    if ok and type(la) == "number" and type(lo) == "number" then lat, lon = la, lo end
    local n = day_of_year() + math.floor(t / 86400)
    local decl = math.rad(-23.44) * math.cos(2 * math.pi / 365 * (n + 10))
    local b = 2 * math.pi / 364 * (n - 81)
    local eot = 9.87 * math.sin(2 * b) - 7.53 * math.cos(b) - 1.5 * math.sin(b)       -- minutes
    local solar = (t % 86400) / 3600 + eot / 60
    if lon and tz then solar = solar - tz + lon / 15 end                             -- zone time -> local solar time
    local h = math.rad(15 * (solar - 12))
    local phi = math.rad(lat)
    return math.deg(math.asin(math.sin(phi) * math.sin(decl) + math.cos(phi) * math.cos(decl) * math.cos(h)))
end

function da20_night()
    local ok, e = pcall(da20_sun_elevation)
    if not ok then return 0 end
    return clamp((4 - e) / 10, 0, 1)
end
