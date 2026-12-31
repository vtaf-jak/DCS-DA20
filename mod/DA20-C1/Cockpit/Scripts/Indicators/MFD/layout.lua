-- G500 MFD: where things stand on its pages and how many texts of each kind there are. Read by the page (Indicators/MFD/page.lua) and by the
-- device (Systems/MFD/*.lua). Display units: x -1 .. 1, y -4/3 .. 4/3.
local A = 4 / 3
MFDL = {
    TS = 0.049, ADV = 0.049 / 0.54 * 0.42,             -- height of the capitals and width of a letter on the text pages
    LS = 0.056, LADV = 0.056 / 0.54 * 0.42,            -- the same for names on the map
    -- texts that a page can put anywhere: layer 1 (pages) and 2 (windows over them); colours: W white C cyan G green M magenta Y yellow R red D dark L grey K black
    TEXT = { [1] = { W = 64, C = 84, G = 20, M = 12, Y = 22, R = 8, D = 24, L = 12, K = 8 }, [2] = { W = 26, C = 30, G = 4, D = 6, Y = 14, K = 6 } },
    BARS = { [1] = { C = 4, K = 4, W = 4 }, [2] = { C = 3, K = 2, W = 6 } },
    -- things on the map: A airports, navaids and intersections (white names), T towns (grey), F waypoints of the flight plan (black on white), S other labels (blue)
    MARK = { A = 44, T = 22, F = 26, S = 14 },
    LINE = { W = 44, M = 16 },                         -- legs of the flight plan
    LSTEP = 0.04,                                      -- length of a full letter of the line font
    TRAFFIC = 8,
    -- page numbers (MFD_PG)
    PG = { MAP = 1, TERRAIN = 2, TRAFFIC = 3, SETUP = 4, LRU = 5, DBACTV = 6, DBSYNC = 7, FPL = 8, WPT = 9, RWY = 10, DIR = 11, START = 12, MAPSET = 13 },
}
local L = MFDL
-- frames with a title in their upper line: page, x0, x1, top, bottom, title; b = black inside is drawn unless it is the map window
L.BOX = {
    { "SETUP", -0.955, -0.045, 1.232, 0.925, "DISPLAY BRIGHTNESS" }, { "SETUP", -0.955, -0.045, 0.825, 0.272, "AIRSPEEDS (PFD)" }, { "SETUP", -0.955, -0.045, 0.172, -0.381, "PFD OPTIONS" },
    { "SETUP", -0.015, 0.955, 1.232, 0.679, "DATE / TIME" }, { "SETUP", -0.015, 0.955, 0.579, 0.272, "MFD DISPLAY UNITS" }, { "SETUP", -0.015, 0.955, 0.172, -0.258, "SYSTEM DISPLAY UNITS" },
    { "LRU", -0.955, 0.955, 1.232, -1.06, "LRU INFO" },
    { "DBACTV", -0.955, 0.955, 1.232, -1.06, "DATABASE" },
    { "DBSYNC", -0.955, 0.955, 1.232, -1.06, "DATABASE SYNC" },
    { "FPL", -0.955, 0.955, 1.232, -0.42, "ACTIVE FLIGHT PLAN" }, { "FPL", -0.955, 0.955, -0.515, -0.675, "MINIMUMS" }, { "FPL", -0.955, 0.955, -0.77, -1.05, "ACTIVE LEG INFO" },
    { "WPT", -0.955, 0.955, 1.232, 0.80, "IDENT, FACILITY, CITY" }, { "WPT", -0.955, 0.955, 0.69, 0.266, "INFO" },
    { "RWY", -0.955, 0.955, 1.232, 0.80, "IDENT, FACILITY, CITY" }, { "RWY", -0.955, 0.955, 0.69, 0.06, "RUNWAYS" }, { "RWY", -0.955, 0.955, -0.045, -1.05, "FREQUENCIES" },
    { "DIR", -0.955, 0.955, 1.232, 0.80, "IDENT, FACILITY, CITY" }, { "DIR", -0.955, 0.955, 0.69, -1.05, "AIRPORT DIRECTORY" },
    { "START", -0.955, 0.955, 0.80, -0.90, "DATABASE" },
}
-- the map of the Waypoint Information page: its window, middle and radius of the ring round the waypoint
L.WIN = { -1, 1, -A + 0.19, 0.175 }
L.WRING = { y = -0.480, r = 0.330 }
-- words that never change: page, x, y, text, colour, side
local R1, P = 1.122, 0.124
L.WORD = {
    { "SETUP", -0.93, R1, "LEVEL" }, { "SETUP", -0.93, R1 - P, "MODE" },
    { "SETUP", -0.93, 0.715, "GLIDE" }, { "SETUP", -0.93, 0.591, "Vr" }, { "SETUP", -0.93, 0.467, "Vx" }, { "SETUP", -0.93, 0.343, "Vy" },
    { "SETUP", -0.93, 0.062, "WIND VECTOR" }, { "SETUP", -0.93, -0.062, "NAV STATUS" }, { "SETUP", -0.93, -0.186, "TEMP REFERENCE" }, { "SETUP", -0.93, -0.310, "CDI PREVIEW" },
    { "SETUP", 0.01, R1, "DATE" }, { "SETUP", 0.01, R1 - P, "TIME" }, { "SETUP", 0.01, R1 - 2 * P, "TIME FORMAT" }, { "SETUP", 0.01, R1 - 3 * P, "TIME OFFSET" },
    { "SETUP", 0.01, 0.467, "DIS, SPD" }, { "SETUP", 0.01, 0.343, "ALT, VS" },
    { "SETUP", 0.01, 0.062, "NAV ANGLE" }, { "SETUP", 0.01, -0.062, "PRESS" }, { "SETUP", 0.01, -0.186, "TEMP" },
    { "LRU", -0.22, 1.115, "STATUS", "c" }, { "LRU", 0.30, 1.115, "SERIAL NUMBER", "c" }, { "LRU", 0.93, 1.115, "VERSION", "r" },
    { "DBSYNC", -0.93, 1.115, "DATABASE" }, { "DBSYNC", 0.16, 1.115, "CYCLE/VER", "c" }, { "DBSYNC", 0.50, 1.115, "SRC", "c" }, { "DBSYNC", 0.93, 1.115, "STATUS", "r" },
    { "FPL", -0.93, -0.60, "SOURCE" }, { "FPL", 0.10, -0.60, "ALTITUDE" }, { "FPL", -0.93, -0.98, "ACTIVE LEG ESA" }, { "FPL", 0.24, -0.98, "ROUTE ESA" },
    { "WPT", -0.93, 0.583, "BRG" }, { "WPT", -0.93, 0.461, "DIS" }, { "WPT", -0.93, 0.339, "ELEV" },
}
