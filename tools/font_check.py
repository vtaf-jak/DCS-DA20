"""Characters that fill their cell up to the edge shine into the next cell when DCS makes a font picture smaller (also from the last column round to the
first). This check lists characters that would get a line from a neighbour that way, and joints of wide symbols that would get a gap.
python3 font_check.py            (reads materials.lua and the font pictures of the mod)"""
import os, subprocess, sys
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
CK = os.path.join(HERE, "..", "mod", "DA20-C1", "Cockpit")
LUA = '''
LockOn_Options = { script_path = arg[1] .. "/Scripts/", common_script_path = "_stub/" }
local rd = dofile; dofile = function(p) if string.find(p, "_stub") then return end return rd(p) end
dofile(arg[1] .. "/Scripts/materials.lua")
for n, f in pairs(fontdescription) do
    local t = {}
    for i, c in ipairs(f.chars) do t[i] = c[1] end
    print(n .. "|" .. string.match(f.texture, "[^/\\\\\\\\]+$") .. "|" .. f.size[1] .. "|" .. f.size[2] .. "|" .. table.concat(t, ","))
end'''
JOIN = {"da20_symfont": ["QR", "ST", "UV", "WXY", "abc", "de", "fg", "qr"]}                 # symbols of several cells
UNUSED = {("da20_font", "}")}
SKIP = {"da20_halo", "da20_cells", "da20_line"}                                              # black edges under letters; flat colours without smaller levels
out = subprocess.run(["lua5.1", "-e", LUA.replace("arg[1]", repr(CK).replace("'", '"')), ], capture_output=True, text=True)
if out.returncode:
    sys.exit(out.stderr)
bad = 0
for l in sorted(out.stdout.split("\n")):
    if not l:
        continue
    name, tex, rows, cols, codes = l.split("|")
    if name in SKIP:
        continue
    rows, cols, codes = int(rows), int(cols), [int(c) for c in codes.split(",")]
    a = np.array(Image.open(os.path.join(CK, "IndicationTextures", tex)).convert("RGBA"))[..., 3].astype(int)
    ch, cw = a.shape[0] // rows, a.shape[1] // cols
    cell = lambda n: a[(n // cols) * ch:(n // cols + 1) * ch, (n % cols) * cw:(n % cols + 1) * cw]
    joined = {(p[i], p[i + 1]) for p in JOIN.get(name, []) for i in range(len(p) - 1)}
    pos = {c: n for n, c in enumerate(codes)}
    for p, q in joined:
        m, n = pos[ord(p)], pos[ord(q)]
        if n != m + 1 or n // cols != m // cols:
            print("  %s: %s and %s are not side by side" % (name, p, q)); bad += 1
    for n in range(rows * cols):
        me, right = cell(n), (n // cols) * cols + (n + 1) % cols
        nb = cell(right)
        if (chr(codes[n]) if n < len(codes) else "", chr(codes[right]) if right < len(codes) else "") in joined:
            continue
        r, l_ = me[:, -2:].max(axis=1), nb[:, :2].max(axis=1)
        for who, mine, other in ((n, r, l_), (right, l_, r)):                                # what the neighbour has at the edge and I have not
            if who < len(codes) and (name, chr(codes[who])) not in UNUSED and cell(who).max() > 8 and int((other - mine).max()) > 150 and ((other - mine) > 150).sum() > ch * 0.04:
                print("  %s: %r gets a line from its neighbour %r" % (name, chr(codes[who]), chr(codes[n + right - who]) if n + right - who < len(codes) else "")); bad += 1
    print("%-16s %3d characters checked" % (name, len(codes)))
print("ALL OK" if not bad else "%d PROBLEMS" % bad)
sys.exit(1 if bad else 0)
