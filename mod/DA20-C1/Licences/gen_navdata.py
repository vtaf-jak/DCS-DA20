#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Map and navigation data of the GNS 430W and the G500 for the DCS maps Caucasus, Persian Gulf and Syria:
Cockpit/Scripts/Systems/navdata/<Map>.lua. Usage: gen_navdata.py <folder with the downloaded sources> [map ...]

Sources (folders below the given one):
  bm/x/mpl_toolkits/basemap_data   GSHHG 2.x full resolution coastline and lakes (LGPL), from the PyPI package basemap-data-hires
  ne/geojson                       Natural Earth 1:10m rivers, roads, railways, borders, cities (public domain)
  x-plane-navdata                  X-Plane navigation data, cycle 2012.08 (GPL v3): intersections, airways, runway surfaces and lights
  vatspy-data-project              control centre boundaries and names (CC BY-SA 4.0)

Coordinates are DCS metres (x north, z east), by each map's own transverse Mercator projection. Lines and areas are cut into square
tiles of three levels of detail; in a tile a point is two whole numbers, in units of tile size / 2000 from its south west corner."""
import collections, json, math, os, sys
import numpy as np
import shapely
from shapely.geometry import box, LineString, MultiLineString, Polygon, MultiPolygon, shape
from shapely.ops import unary_union, linemerge
from pyproj import Transformer

HERE = os.path.dirname(os.path.abspath(__file__))


def airways(src, area, xz):
    """the airways of the G500 map: NAME,1 low or 2 high,x,z,x,z (tens of metres);..."""
    la0, la1, lo0, lo1 = area
    seg = {}
    for l in open(os.path.join(src, "x-plane-navdata/earth_awy.dat"), encoding="latin1"):
        p = l.split()
        if len(p) != 10:
            continue
        try:
            a, b, c, d = float(p[1]), float(p[2]), float(p[4]), float(p[5])
        except ValueError:
            continue
        if not any(la0 - 0.5 <= y <= la1 + 0.5 and lo0 - 0.5 <= x <= lo1 + 0.5 for y, x in ((a, b), (c, d))):
            continue
        k = tuple(sorted((p[0], p[3]))) + (p[6],)
        q = seg.setdefault(k, [set(), xz(a, b), xz(c, d)])
        q[0].update(p[9].split("-"))
    return ";".join("%s,%s,%d,%d,%d,%d" % ("-".join(sorted(n)[:2]), k[2], round(u[0] / 10), round(u[1] / 10), round(v[0] / 10), round(v[1] / 10)) for k, (n, u, v) in sorted(seg.items()))
OUT = os.path.join(HERE, "..", "mod", "DA20-C1", "Cockpit", "Scripts", "Systems", "navdata")

# projection: as in pydcs (dcs/terrain/*/projection.py); area: latitude and longitude limits of the detailed data
MAPS = {
    "Caucasus": dict(lon0=33, fe=-99516.9999999732, fn=-4998114.999999984, area=(40.2, 47.6, 34.0, 47.6)),
    "PersianGulf": dict(lon0=57, fe=75755.99999999645, fn=-2894933.0000000377, area=(22.4, 30.6, 50.4, 60.2)),
    "Syria": dict(lon0=39, fe=282801.00000003993, fn=-3879865.9999999935, area=(31.0, 38.6, 29.4, 43.4)),
}
#          tile size m, simplify tolerance m, smallest water area m2, what
LEVELS = [(40000, 45, 1.5e5), (200000, 450, 1.2e7), (1000000, 4500, 6e8)]
UNITS = 2000


def meta(src, name):
    for l in open(os.path.join(src, name)):
        p = l.split()
        yield int(p[0]), float(p[1]), int(p[2]), float(p[3]), float(p[4]), int(p[5]), int(p[6])


def gshhs(src, b, minarea):
    """land, lakes, islands ... as shapely polygons (lon, lat) clipped to the box b"""
    d = os.path.join(src, "bm/x/mpl_toolkits/basemap_data")
    out = collections.defaultdict(list)
    f = open(os.path.join(d, "gshhs_f.dat"), "rb")
    for typ, area, n, s, nn, off, cnt in meta(d, "gshhsmeta_f.dat"):
        if nn < b.bounds[1] or s > b.bounds[3] or (0 <= area < minarea):
            continue
        f.seek(off)
        a = np.frombuffer(f.read(cnt), "<f4").astype(float).reshape(n, 2)
        if a[:, 0].max() < b.bounds[0] or a[:, 0].min() > b.bounds[2]:
            continue
        p = Polygon(a)
        if not p.is_valid:
            p = p.buffer(0)
        p = p.intersection(b)
        if not p.is_empty:
            out[typ].append(p)
    return out


def polys(g):
    if g.is_empty:
        return
    if g.geom_type == "Polygon":
        yield g
    elif hasattr(g, "geoms"):
        for x in g.geoms:
            yield from polys(x)


def lines(g):
    if g.is_empty:
        return
    if g.geom_type in ("LineString", "LinearRing"):
        yield g
    elif hasattr(g, "geoms"):
        for x in g.geoms:
            yield from lines(x)


def geojson(src, name, b):
    d = json.load(open(os.path.join(src, "ne/geojson", name)))
    for f in d["features"]:
        if not f["geometry"]:
            continue
        g = shape(f["geometry"])
        if g.intersects(b):
            yield f["properties"], g.intersection(b)


def main(src, only):
    os.makedirs(OUT, exist_ok=True)
    for name, m in MAPS.items():
        if only and name not in only:
            continue
        prj = Transformer.from_crs("EPSG:4326", "+proj=tmerc +lat_0=0 +lon_0=%s +k=0.9996 +x_0=%.6f +y_0=%.6f +ellps=WGS84 +units=m" % (m["lon0"], m["fe"], m["fn"]), always_xy=True)

        def tf(g):                                       # lon/lat -> (z east, x north)
            return shapely.transform(g, lambda a: np.column_stack(prj.transform(a[:, 0], a[:, 1])))

        la0, la1, lo0, lo1 = m["area"]
        near = box(lo0, la0, lo1, la1)
        far = box(m["lon0"] - 26, max(-5, la0 - 22), m["lon0"] + 26, min(70, la1 + 20))
        mid = box(lo0 - 7, la0 - 6, lo1 + 7, la1 + 6)
        tiles = [collections.defaultdict(lambda: collections.defaultdict(list)) for _ in LEVELS]
        for lv, (size, tol, amin) in enumerate(LEVELS):
            area = (near, mid, far)[lv]
            # dense edges: the clip box's own sides must stay straight in latitude after the projection
            area = shapely.segmentize(area, 0.25)
            w = gshhs(src, area, {0: 0.0, 1: 8, 2: 500}[lv])
            land = unary_union(w[1]) if w[1] else Polygon()
            water = area.difference(land)
            if w[2]:
                water = water.union(unary_union(w[2]))
            if w[3]:
                water = water.difference(unary_union(w[3]))
            water = tf(water).buffer(0).simplify(tol, preserve_topology=True).buffer(0)
            water = unary_union([Polygon(p.exterior, [i for i in p.interiors if Polygon(i).area > amin / 3]) for p in polys(water) if p.area > amin])
            layers = {"W": water}

            def put(key, geoms, t=tol, shortest=0.0):
                g = [x for x in geoms if not x.is_empty]
                if not g:
                    return
                u = unary_union(g)
                if u.geom_type == "MultiLineString":
                    u = linemerge(u)
                layers[key] = MultiLineString([l for l in (x.simplify(t) for x in lines(u)) if l.length > shortest])

            rank = (99, 7, 3)[lv]
            put("V", [tf(shapely.segmentize(g, 0.25)) for p, g in geojson(src, "ne_10m_rivers_lake_centerlines_scale_rank.geojson", area)
                      if p.get("featurecla", "").startswith("River") and (p.get("scalerank") or 0) <= rank]
                + ([tf(g) for p, g in geojson(src, "ne_10m_rivers_europe.geojson", area)] if lv == 0 else []))
            road = collections.defaultdict(list)
            if lv < 2:
                for p, g in geojson(src, "ne_10m_roads.geojson", area):
                    t = p.get("type") or ""
                    if "Ferry" in t:
                        continue
                    r = "A" if t in ("Major Highway", "Beltway", "Bypass") else ("B" if t == "Secondary Highway" else "C")
                    if lv == 1 and r != "A" and (p.get("scalerank") or 9) > 7:
                        continue
                    road[r].append(tf(g))
                for r in "ABC":
                    put(r, road[r])
                if lv == 0:
                    put("T", [tf(g) for p, g in geojson(src, "ne_10m_railroads.geojson", area)])
            put("N", [tf(shapely.segmentize(g, 0.25)) for p, g in geojson(src, "ne_10m_admin_0_boundary_lines_land.geojson", area)])

            unit = size / UNITS
            for key, g in layers.items():
                zx0, xx0, zx1, xx1 = g.bounds
                for iz in range(math.floor(zx0 / size), math.floor(zx1 / size) + 1):
                    for ix in range(math.floor(xx0 / size), math.floor(xx1 / size) + 1):
                        sq = box(iz * size, ix * size, (iz + 1) * size, (ix + 1) * size)
                        c = g.intersection(sq)
                        if c.is_empty:
                            continue
                        parts = []
                        if key == "W":
                            for p in polys(c):
                                if p.area > 0.99995 * sq.area:
                                    parts = ["F"]
                                    break
                                parts += [r.coords for r in [p.exterior, *p.interiors]]
                        else:
                            parts = [l.coords for l in lines(c) if l.length > unit * 2]
                        txt = []
                        for co in parts:
                            if co == "F":
                                txt = ["F"]
                                break
                            a = np.rint((np.asarray(co)[:, :2] - (iz * size, ix * size)) / unit).astype(int)
                            keep = np.ones(len(a), bool)
                            keep[1:] = (np.diff(a, axis=0) != 0).any(axis=1)
                            a = a[keep]
                            if len(a) >= (3 if key == "W" else 2):
                                txt.append(" ".join("%d %d" % (z, x) for z, x in a))
                        if txt:
                            tiles[lv]["%d:%d" % (ix, iz)][key] = "/".join(txt)

        # ------------------------------------------------------------------ points
        def xz(la, lo):
            z, x = prj.transform(lo, la)
            return x, z

        fixes = {}
        for l in open(os.path.join(src, "x-plane-navdata/earth_fix.dat"), encoding="latin1"):
            p = l.split()
            if len(p) != 3 or not (len(p[2]) == 5 and p[2].isalpha() and p[2].isupper()):
                continue
            try:
                la, lo = float(p[0]), float(p[1])
            except ValueError:
                continue
            if la0 - 1 <= la <= la1 + 1 and lo0 - 1 <= lo <= lo1 + 1:
                fixes[p[2]] = xz(la, lo)
        cities = []
        for p, g in geojson(src, "ne_10m_populated_places_simple.geojson", far):
            pop = p.get("pop_max") or 0
            inside = la0 <= g.y <= la1 and lo0 <= g.x <= lo1
            c = 3 if pop > 200000 else (2 if pop > 50000 else 1)
            if not inside and c < 3:
                continue
            n = (p.get("nameascii") or p["name"]).upper().replace("'", "").replace('"', "")
            cities.append((n[:14], *xz(g.y, g.x), c, int(pop)))
        cities.sort(key=lambda c: -c[4])

        apt = {}
        cur = None
        for l in open(os.path.join(src, "x-plane-navdata/apt.dat"), encoding="latin1"):
            p = l.split()
            if not p:
                continue
            if p[0] == "1" and len(p) > 5:
                cur = p[4]
            elif p[0] in ("16", "17"):
                cur = None
            elif p[0] == "100" and cur and len(p) > 11:
                la, lo = float(p[9]), float(p[10])
                if la0 <= la <= la1 and lo0 <= lo <= lo1:
                    s = {"1": "ASPHALT", "2": "CONCRETE", "3": "TURF", "4": "DIRT", "5": "GRAVEL", "12": "DIRT"}.get(p[2], "HARD")
                    apt.setdefault(cur, []).append((p[8], s, int(p[6])))

        firs = []
        bd = {f["properties"]["id"]: f for f in json.load(open(os.path.join(src, "vatspy-data-project/Boundaries.geojson")))["features"]}
        sec = open(os.path.join(src, "vatspy-data-project/VATSpy.dat"), encoding="latin1").read().split("[FIRs]")[1].split("[UIRs]")[0]
        for l in sec.splitlines():
            p = l.split("|")
            if len(p) < 4 or "-" in p[0] or p[0] != p[3] or p[0] not in bd or any(f[0] == p[0] for f in firs) or p[0] in ("LTXX", "UKR", "LLPT", "LLSC"):
                continue
            g = shape(bd[p[0]]["geometry"]).buffer(0).intersection(far)
            if g.is_empty or not g.intersects(near) or p[1].endswith("Terminal"):
                continue
            g = tf(g).simplify(1500)
            rings = [" ".join("%d %d" % (round(z / 100), round(x / 100)) for z, x in q.exterior.coords) for q in polys(g) if q.area > 1e8]
            if rings:
                firs.append((p[0], p[1].split("(")[0].strip().upper(), "/".join(rings)))

        q = json.dumps
        with open(os.path.join(OUT, name + ".lua"), "w") as f:
            f.write("-- GENERATED by tools/gen_navdata.py: map and navigation data for the DCS map %s, in DCS metres (x north, z east). For the simulator only.\n" % name)
            f.write("-- Coast and lakes: GSHHG (LGPL). Rivers, roads, railways, borders, cities: Natural Earth (public domain). Intersections, airways, runway\n"
                    "-- surfaces: X-Plane navigation data, cycle 2012.08 (GPL v3). Control centres: VAT-Spy data project (CC BY-SA 4.0).\n")
            f.write("NAVDATA = { map = %s, lon0 = %s, fe = %.3f, fn = %.3f,\n" % (q(name), m["lon0"], m["fe"], m["fn"]))
            z0, x0, z1, x1 = tf(shapely.segmentize(near, 0.5)).bounds
            f.write("area = { %d, %d, %d, %d },          -- x, x, z, z\n" % (x0, x1, z0, z1))
            f.write("-- intersections: name,x,z (tens of metres)\nfix = \"%s\",\n" % ";".join("%s,%d,%d" % (n, round(p[0] / 10), round(p[1] / 10)) for n, p in sorted(fixes.items())))
            f.write("-- airways: name,1 low or 2 high,x,z,x,z (tens of metres)\nawy = \"%s\",\n" % airways(src, m["area"], xz))
            f.write("-- cities: name,x,z (tens of metres), 3 large 2 medium 1 small\ncity = \"%s\",\n" % ";".join("%s,%d,%d,%d" % (n, round(x / 10), round(z / 10), c) for n, x, z, c, _ in cities))
            f.write("-- runways: number,surface,lights (0 none)\napt = {%s},\n" % ", ".join("%s = \"%s\"" % (k, ";".join("%s,%s,%d" % r for r in v)) for k, v in sorted(apt.items()) if k.isalnum() and k[0].isalpha()))
            f.write("-- control centres: code, name, area (z x in hundreds of metres)\nfir = {\n%s},\n" % "".join("{ %s, %s, \"%s\" },\n" % (q(a), q(b_), c) for a, b_, c in firs))
            f.write("-- tiles [level][\"x:z\"]: W water, V rivers, A B C roads (large to small), T railways, N borders; F = all water\ntiles = {\n")
            for lv, (size, tol, _) in enumerate(LEVELS):
                f.write("{ size = %d,\n" % size)
                for k in sorted(tiles[lv]):
                    f.write("[\"%s\"] = { %s },\n" % (k, ", ".join("%s = \"%s\"" % (a, b_) for a, b_ in sorted(tiles[lv][k].items()))))
                f.write("},\n")
            f.write("} }\n")
        print(name, "fixes", len(fixes), "cities", len(cities), collections.Counter(c[3] for c in cities), "airports", len(apt), "centres", [a[0] for a in firs],
              "tiles", [len(t) for t in tiles], "kB", os.path.getsize(os.path.join(OUT, name + ".lua")) // 1024)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2:])
