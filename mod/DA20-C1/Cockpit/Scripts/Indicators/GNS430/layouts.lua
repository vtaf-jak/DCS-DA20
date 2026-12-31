-- Pages of the GNS 430W: the black windows and fixed labels of each page, positions in display pixels (240 x 128, from the top left),
-- measured from the screen pictures of the Pilot's Guide 190-00356-00. Used by page.lua, which draws them, and by Systems/GNS/draw.lua, which
-- finds a page's number here. A page: name, w = windows { left, top, right, bottom }, s = labels { x, y, text, side ("c" centre, "r" right), colour }.
local T = 149                                               -- middle of the page area
GNS_LAYOUTS = {
    { "NONE" },
    -- NAV group
    { "DNAV", w = { { 60, 2, 238, 33 }, { 60, 36, 238, 53 }, { 60, 67, 238, 107 } } },
    { "MAP",  w = { { 58, 0, 240, 118 } }, plain = true },
    { "MAPF", w = { { 58, 0, 185, 118 }, { 187, 14, 238, 30 }, { 187, 43, 238, 59 }, { 187, 72, 238, 88 }, { 187, 101, 238, 117 } }, plain = 1 },
    { "MSET", w = { { 58, 0, 142, 118 }, { 186, 10, 239, 26 }, { 186, 34, 239, 116 } }, plain = 1, s = { { 190, 5, "MAP SETUP", "c", "W" }, { 145, 18, "GROUP" } } },
    { "TERR", w = { { 58, 0, 240, 118 } }, plain = true, s = { { 60, 6, "TERRAIN", nil, "G" }, { T, 6, "TRK", "c", "G" }, { 238, 6, "GSL", "r", "G" } } },
    { "NCOM", w = { { 122, 1, 238, 16 }, { 60, 21, 238, 114 } } },
    { "POS",  w = { { 60, 2, 238, 32 }, { 64, 44, 119, 59 }, { 121, 44, 176, 59 }, { 178, 44, 233, 59 }, { 64, 74, 168, 101 }, { 172, 74, 236, 101 }, { 84, 103, 130, 118 },
                    { 160, 103, 197, 118 }, { 199, 103, 238, 118 } }, s = { { 116, 68, "POSITION", "c" }, { 204, 68, "TIME", "c" } } },
    { "SAT",  w = { { 60, 1, 146, 76 }, { 149, 12, 238, 27 }, { 194, 29, 238, 73 }, { 60, 78, 238, 118 } }, s = { { 150, 6, "STATUS" }, { 189, 37, "HFOM", "r" }, { 189, 51, "VFOM", "r" }, { 189, 66, "EPU", "r" } } },
    { "VNAV", w = { { 64, 27, 230, 42 }, { 64, 60, 230, 76 }, { 64, 93, 126, 109 }, { 156, 93, 218, 109 } },
              s = { { T, 5, "VERTICAL NAVIGATION", "c", "W" }, { 65, 20, "TARGET ALTITUDE" }, { 65, 53, "TARGET POSITION" }, { 65, 86, "VS PROFILE" }, { 157, 86, "VSR" } } },
    { "TRAF", w = { { 58, 0, 240, 118 } }, plain = true },
    -- flight plans, direct-to, procedures, messages
    { "FPL",  w = { { 60, 11, 82, 26 }, { 85, 11, 238, 26 }, { 60, 41, 238, 114 } } },
    { "CAT",  w = { { 105, 13, 131, 28 }, { 189, 13, 215, 28 }, { 60, 41, 238, 114 } }, s = { { T, 5, "FLIGHT PLAN CATALOG", "c", "W" }, { 72, 21, "USED" }, { 150, 21, "EMPTY" }, { 62, 35, "FPL COMMENT" } } },
    { "DCT",  w = { { 60, 15, 238, 62 }, { 82, 67, 146, 82 }, { 180, 67, 238, 82 }, { 60, 87, 143, 117 }, { 180, 87, 238, 102 } }, s = { { 60, 75, "FPL" }, { 149, 75, "NRST" }, { 157, 95, "CRS" } } },
    { "PROC", w = { { 60, 13, 238, 113 } }, s = { { T, 6, "PROCEDURES", "c", "W" } } },
    { "MSG",  w = { { 60, 13, 238, 113 } }, s = { { T, 6, "MESSAGES", "c", "W" } } },
    -- WPT group
    { "APT",  w = { { 82, 1, 202, 16 }, { 60, 29, 238, 58 }, { 60, 71, 155, 99 }, { 157, 71, 197, 99 }, { 199, 71, 238, 99 }, { 80, 102, 108, 117 }, { 146, 102, 171, 117 }, { 210, 102, 238, 117 } },
              s = { { 60, 9, "APT", nil, "W" }, { 62, 23, "FACILITY & CITY NAME" }, { 62, 65, "POSITION" }, { 177, 65, "ELEV", "c" }, { 218, 65, "FUEL", "c" }, { 60, 110, "APR" }, { 111, 110, "RADAR" }, { 174, 110, "ARSPC" } } },
    { "RWY",  w = { { 82, 1, 202, 16 }, { 60, 18, 163, 117 }, { 166, 29, 238, 45 }, { 166, 60, 238, 117 } }, s = { { 60, 9, "APT", nil, "W" }, { 167, 23, "RUNWAY" }, { 167, 54, "INFO" } } },
    { "FREQ", w = { { 82, 1, 202, 16 }, { 60, 21, 238, 114 } }, s = { { 60, 9, "APT", nil, "W" } } },
    { "APR",  w = { { 82, 1, 202, 16 }, { 60, 18, 173, 117 }, { 176, 30, 238, 57 }, { 176, 70, 238, 87 } }, s = { { 60, 9, "APT", nil, "W" }, { 177, 24, "APR" }, { 177, 64, "TRANS" } } },
    { "ARR",  w = { { 82, 1, 202, 16 }, { 60, 18, 173, 117 }, { 176, 25, 238, 41 }, { 176, 53, 238, 69 }, { 176, 81, 238, 97 } },
              s = { { 60, 9, "APT", nil, "W" }, { 177, 20, "ARRIVAL" }, { 177, 47, "TRANS" }, { 177, 75, "RUNWAY" } } },
    { "DEP",  w = { { 82, 1, 202, 16 }, { 60, 18, 173, 117 }, { 176, 25, 238, 41 }, { 176, 53, 238, 69 }, { 176, 81, 238, 97 } },
              s = { { 60, 9, "APT", nil, "W" }, { 177, 20, "DEP" }, { 177, 47, "RUNWAY" }, { 177, 75, "TRANS" } } },
    { "INT",  w = { { 82, 1, 202, 16 }, { 60, 29, 238, 45 }, { 60, 62, 160, 91 }, { 110, 97, 158, 112 }, { 160, 97, 198, 112 }, { 200, 97, 238, 112 } },
              s = { { 60, 9, "INT", nil, "W" }, { 62, 23, "REGION" }, { 62, 56, "POSITION" }, { 60, 104, "NRST VOR" } } },
    { "NDB",  w = { { 82, 1, 202, 16 }, { 60, 29, 238, 77 }, { 60, 88, 160, 117 }, { 175, 88, 238, 103 } }, s = { { 60, 9, "NDB", nil, "W" }, { 62, 23, "FACILITY, CITY & REGION" }, { 62, 82, "POSITION" }, { 180, 82, "FREQ" } } },
    { "VOR",  w = { { 82, 1, 202, 16 }, { 60, 29, 238, 77 }, { 175, 59, 238, 77 }, { 60, 88, 160, 117 }, { 175, 88, 238, 103 } }, s = { { 60, 9, "VOR", nil, "W" }, { 62, 23, "FACILITY, CITY & REGION" }, { 62, 82, "POSITION" }, { 180, 82, "FREQ" } } },
    { "USR",  w = { { 82, 1, 202, 16 }, { 60, 34, 110, 50 }, { 110, 34, 166, 50 }, { 166, 34, 226, 50 }, { 60, 51, 110, 67 }, { 110, 51, 166, 67 }, { 60, 88, 160, 117 } },
              s = { { 60, 9, "USR", nil, "W" }, { 62, 28, "REF WPT" }, { 113, 28, "RAD" }, { 172, 28, "DIS" }, { 62, 82, "POSITION" } } },
    { "ULST", w = { { 97, 14, 137, 30 }, { 186, 14, 228, 30 }, { 64, 34, 232, 115 } }, s = { { T, 5, "USER WAYPOINT LIST", "c", "W" }, { 66, 22, "USED" }, { 144, 22, "AVAIL" } } },
    -- NRST group
    { "NAPT", w = { { 60, 23, 238, 115 } }, s = { { T, 5, "NEAREST AIRPORT", "c", "W" }, { 66, 16, "APT" }, { 130, 16, "BRG", "c" }, { 177, 16, "DIS", "c" }, { 218, 16, "APR", "c" } } },
    { "NBCN", w = { { 60, 23, 238, 115 } }, s = { { 130, 16, "BRG", "c" }, { 173, 16, "DIS", "c" } } },
    { "NCTR", w = { { 60, 23, 238, 53 }, { 60, 69, 134, 113 }, { 182, 69, 238, 84 }, { 182, 89, 238, 104 } }, s = { { 62, 63, "FREQ" }, { 150, 77, "BRG" }, { 150, 97, "DIS" } } },
    { "NASP", w = { { 60, 13, 238, 115 } }, s = { { T, 5, "NEAREST AIRSPACE", "c", "W" } } },
    { "ASP",  w = { { 60, 15, 238, 30 }, { 60, 42, 238, 72 }, { 60, 86, 144, 116 }, { 148, 86, 238, 116 } }, s = { { 62, 36, "CONTROLLING AGENCY" }, { 62, 80, "STATUS" }, { 150, 80, "VERT LIMITS" } } },
    -- AUX group
    { "LIST", w = { { 60, 14, 238, 115 } } },
    { "FUEL", w = { { 60, 20, 238, 52 }, { 60, 76, 238, 108 } }, s = { { T, 5, "FUEL PLANNING", "c", "W" }, { 86, 58, "FOB", "c" }, { 146, 58, "FF", "c" }, { 212, 58, "GS", "c" } } },
    { "TRIP", w = { { 60, 20, 238, 52 }, { 60, 76, 238, 108 } }, s = { { T, 5, "TRIP PLANNING", "c", "W" }, { 90, 58, "DEP TIME", "c" }, { 212, 58, "GS", "c" }, { 86, 70, "DTK", "c" }, { 146, 70, "DIS", "c" },
              { 212, 70, "ETE", "c" }, { 86, 113, "ESA", "c" }, { 212, 113, "ETA", "c" } } },
    { "DENS", w = { { 60, 23, 238, 54 }, { 60, 78, 238, 109 } }, s = { { T, 5, "DENSITY ALT / TAS / WINDS", "c", "W" }, { 90, 17, "IND ALT", "c" }, { 150, 17, "CAS", "c" }, { 212, 17, "BARO", "c" }, { 90, 60, "TAT", "c" },
              { 150, 60, "HDG", "c" }, { 90, 72, "DEN ALT", "c" }, { 150, 72, "TAS", "c" }, { 122, 114, "WIND", "c" } } },
    { "SCHD", w = { { 60, 13, 238, 115 } }, s = { { T, 5, "SCHEDULER", "c", "W" } } },
    { "CKLS", w = { { 105, 13, 131, 28 }, { 189, 13, 215, 28 }, { 64, 32, 234, 115 } }, s = { { T, 5, "CHECKLISTS", "c", "W" }, { 72, 21, "USED" }, { 150, 21, "EMPTY" } } },
    { "CKL",  w = { { 60, 14, 238, 30 }, { 60, 34, 238, 115 } }, s = { { T, 6, "CHECKLIST", "c", "W" } } },
    { "TIMR", w = { { 60, 27, 238, 43 }, { 60, 61, 238, 77 }, { 60, 96, 238, 112 } }, s = { { T, 5, "FLIGHT TIMERS", "c", "W" }, { 62, 21, "GENERIC TIMER" }, { 62, 55, "DEPARTURE TIME" }, { 62, 90, "TOTAL TRIP TIME" } } },
    { "STAT", w = { { 62, 27, 144, 43 }, { 154, 27, 236, 43 }, { 62, 68, 144, 84 }, { 154, 68, 236, 84 } }, s = { { T, 5, "TRIP STATISTICS", "c", "W" }, { 64, 21, "TRIP ODOM" }, { 156, 21, "ODOMETER" }, { 64, 62, "AVG SPD" }, { 156, 62, "MAX SPD" } } },
    { "RAIM", w = { { 62, 24, 132, 40 }, { 146, 24, 238, 40 }, { 62, 56, 132, 72 }, { 62, 90, 238, 106 } }, s = { { T, 5, "RAIM PREDICTION", "c", "W" }, { 63, 18, "WAYPOINT" }, { 147, 18, "ARRIVAL DATE" }, { 63, 50, "ARRIVAL TIME" }, { 63, 84, "RAIM STATUS" } } },
    { "SUNR", w = { { 62, 24, 132, 40 }, { 146, 24, 238, 40 }, { 62, 62, 132, 78 }, { 146, 62, 238, 78 } }, s = { { T, 5, "SUNRISE / SUNSET", "c", "W" }, { 63, 18, "WAYPOINT" }, { 147, 18, "DATE" }, { 63, 56, "SUNRISE" }, { 147, 56, "SUNSET" } } },
    { "CDIA", w = { { 62, 26, 146, 42 }, { 152, 26, 236, 42 }, { 62, 60, 236, 76 }, { 62, 95, 146, 111 }, { 152, 95, 236, 111 } },
              s = { { T, 5, "CDI / ALARMS", "c", "W" }, { 63, 20, "SELECTED CDI" }, { 153, 20, "SYSTEM CDI" }, { 63, 54, "ILS CDI SELECTION" }, { 63, 89, "ARRIVAL ALARM" } } },
    { "UNIT", w = { { 116, 14, 238, 115 } }, s = { { T, 6, "UNITS / MAG VAR", "c", "W" }, { 61, 24, "HEADING" }, { 61, 40, "DIS, SPD" }, { 61, 56, "ALT, VS" }, { 61, 72, "PRESSURE" }, { 61, 88, "TEMP" }, { 61, 103, "FUEL" } } },
    { "PDAT", w = { { 62, 30, 236, 46 }, { 62, 70, 236, 86 } }, s = { { T, 5, "POSITION / MAP DATUM", "c", "W" }, { 63, 24, "POSITION FORMAT" }, { 63, 64, "MAP DATUM" } } },
    { "DTIM", w = { { 62, 28, 146, 44 }, { 152, 28, 236, 44 }, { 62, 68, 146, 84 }, { 152, 68, 236, 84 } }, s = { { T, 5, "DATE / TIME", "c", "W" }, { 63, 22, "DATE" }, { 153, 22, "TIME" }, { 63, 62, "TIME FORMAT" }, { 153, 62, "TIME OFFSET" } } },
    { "DISP", w = { { 126, 28, 236, 44 }, { 126, 66, 236, 82 } }, s = { { T, 5, "DISPLAY", "c", "W" }, { 128, 22, "MODE" }, { 235, 22, "LVL", "r" }, { 122, 36, "BACKLIGHT", "r" }, { 128, 60, "MODE" }, { 235, 60, "LVL", "r" }, { 122, 74, "CONTRAST", "r" } } },
    { "NAPC", w = { { 156, 30, 238, 46 }, { 156, 64, 238, 80 } }, s = { { T, 5, "NEAREST AIRPORT CRITERIA", "c", "W" }, { 61, 38, "RUNWAY SURFACE" }, { 61, 72, "MINIMUM LENGTH" } } },
    { "COMC", w = { { 170, 20, 238, 36 }, { 60, 52, 238, 115 } }, s = { { T, 5, "COM CONFIGURATION", "c", "W" }, { 61, 28, "CHANNEL SPACING" }, { 61, 46, "PRESET COM FREQS" } } },
    -- start-up
    { "BLNK", full = true, black = true },
    { "SELF", full = true, w = { { 34, 12, 138, 66 }, { 177, 12, 230, 66 }, { 3, 78, 45, 94 }, { 50, 78, 92, 94 }, { 98, 78, 140, 94 }, { 3, 108, 45, 124 }, { 50, 108, 92, 124 } },
              s = { { 120, 5, "INSTRUMENT PANEL SELF-TEST", "c", "W" }, { 31, 20, "LCDI", "r" }, { 31, 33, "LFLG", "r" }, { 31, 45, "VCDI", "r" }, { 31, 58, "VFLG", "r" }, { 173, 20, "CAP", "r" }, { 173, 38, "FOB", "r" }, { 173, 57, "FF", "r" },
                    { 4, 72, "TO/FRM" }, { 52, 72, "RMI" }, { 100, 72, "OBS" }, { 4, 102, "ANNUN" }, { 52, 102, "DTK" } } },
}
GNS_LAYOUT_ID = {}
for i, l in ipairs(GNS_LAYOUTS) do GNS_LAYOUT_ID[l[1]] = i end

-- windows that open over a page (menus, lists, questions): widths in pixels; the height follows from the number of text rows (1 to 7)
GNS_POPW = { 58, 78, 104, 134, 164, 178 }
GNS_POPR = 7                                                -- most rows
GNS_POPT, GNS_POPP = 26, 14.8                               -- first row below the top edge, distance between rows
function gns_pop_h(rows) return GNS_POPT + (rows - 1) * GNS_POPP + 12 end

-- map and terrain picture: rows of small blocks (pixels of 1.5 display pixels) from the top left corner of the page area
GNS_RX0, GNS_RPX, GNS_RCOLS, GNS_RROWS = 58, 1.5, 121, 79
-- its colours: on the map W water, A main roads, B other roads, N borders and railways, G airspace, L legs and runways, M active leg;
-- on the terrain page A and B are yellow and red
GNS_RCH = { "W", "A", "B", "N", "G", "L", "M" }

-- sprites: texts that the unit puts anywhere on the screen. For each kind and colour as many as the fullest page needs (tools/gns_test.lua
-- and random key presses found the numbers; when one is short the rest is left out)
GNS_POOL = {
    BA = { GL = 3, CL = 2, WL = 2, YL = 1, GS = 3, CS = 2, WS = 13 },                            -- bars behind text, for large (L) and small (S) letters
    SY = { M = 24, C = 20, W = 20, G = 2, Y = 8, R = 2 },                                        -- symbols
    TS = { W = 34, C = 26, M = 3, K = 16, G = 18, Y = 8 },                                       -- small letters
    TL = { G = 32, W = 6, C = 7, M = 2, K = 2, D = 10, Y = 4, B = 2 },                           -- large letters
    TX = { G = 10, K = 2, W = 3 },                                                               -- largest letters
    TT = { W = 15, G = 15 },                                                                     -- narrow numbers of the satellites
    QA = { WL = 3, GL = 2, YL = 1 },                                                             -- the same for windows on top
    QY = { M = 2 },
    QL = { W = 10, B = 2, E = 7, C = 4, G = 5, K = 2, Y = 2 },
}
GNS_LETTERS = { S = { 6.7, 6.1 }, L = { 9.2, 6.95 }, X = { 11.2, 8.5 }, T = { 6.0, 4.8 }, Y = { 0, 10 } }     -- capital height and distance of the letters in pixels
