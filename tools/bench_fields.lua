-- The airfields of a theatre for the test benches, rebuilt from the localizer antennas in its Beacons.lua (DCS's own lists are not needed).
-- bench_fields(file) -> { { x, z, name, rl = { runway records as terrain.getRunwayList gives them } }, ... } by name
function bench_fields(folder)
    local fields = {}
    beacons = nil
    local f = assert(loadfile(folder .. "/Beacons.lua") or loadfile(folder .. "/beacons.lua"))
    f()
    local n = 0
    for _, b in pairs(beacons) do
        if b.type == BEACON_TYPE_ILS_LOCALIZER and b.position and b.direction then
            local x, z, c = b.position[1], b.position[3], (b.direction + 180) % 360
            local a
            for _, q in ipairs(fields) do if (q.x - x) ^ 2 + (q.z - z) ^ 2 < 6000 ^ 2 then a = q end end
            if not a then n = n + 1; a = { x = x, z = z, name = tostring(b.display_name or ("FIELD " .. n)), rl = {} }; fields[n] = a end
            local r = math.rad(c)
            local num = (math.floor((c - 5) / 10 + 0.5) - 1) % 36 + 1
            local twin
            for _, q in ipairs(a.rl) do if math.abs((q.c - c + 90) % 180 - 90) < 3 and math.abs((q.edge1x - x) * math.sin(r) - (q.edge1y - z) * math.cos(r)) < 120 then twin = true end end
            if not twin then
                a.rl[#a.rl + 1] = { c = c, edge1name = string.format("%02d", num), edge1x = x - math.cos(r) * 2900, edge1y = z - math.sin(r) * 2900,
                                    edge2name = string.format("%02d", (num + 17) % 36 + 1), edge2x = x - math.cos(r) * 300, edge2y = z - math.sin(r) * 300 }
                a.x, a.z = x - math.cos(r) * 1600, z - math.sin(r) * 1600
            end
        end
    end
    beacons = nil
    table.sort(fields, function(p, q) return p.name < q.name end)
    return fields
end
