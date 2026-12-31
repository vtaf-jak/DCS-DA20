#!/bin/sh
# make dcstest: builds the stand-ins and runs the DLL in them (needs wine64). $1: folder for the work
D=$(cd "$(dirname "$0")/../.." && pwd); T=${1:-/tmp/dcstest}; W=/usr/lib/wine/wine64; rm -rf "$T"; mkdir -p "$T/home"
G="x86_64-w64-mingw32-g++ -O1 -std=c++17 -static -w"
$G -shared -o "$T/edCore.dll" "$D/test/dcs/fake.cpp" "$D/test/dcs/core.def" || exit 1
$G -shared -o "$T/CockpitBase.dll" "$D/test/dcs/fake.cpp" "$D/test/dcs/cockpit.def" || exit 1
grep -v "send_message" "$D/test/dcs/cockpit.def" > "$T/less.def"; mkdir -p "$T/less"; $G -shared -o "$T/less/CockpitBase.dll" "$D/test/dcs/fake.cpp" "$T/less.def" || exit 1
$G -o "$T/crewnet.exe" "$D/test/dcs/crewnet.cpp" || exit 1
cp "$D/bin/DA20_EFM.dll" "$T/"; cp "$T/crewnet.exe" "$T/edCore.dll" "$D/bin/DA20_EFM.dll" "$T/less/"
for s in 0 1; do mkdir -p "$T/m$s"; ln -sfn "$D/../mod/DA20-C1/Cockpit" "$T/m$s/Cockpit"; printf 'direct = no\n' > "$T/m$s/crew_link.txt"; done
run() { dir=$1; shift; (cd "$dir" && env -i PATH=/usr/bin:/bin:/usr/lib/wine HOME="$T/home" WINEDLLOVERRIDES="mscoree=;mshtml=" WINEDEBUG=-all "$@"); }
run "$T" $W crewnet.exe >/dev/null 2>&1; bad=0
pair() { name=$1; dir=$2; shift 2; echo "== $name"; run "$dir" "$@" $W crewnet.exe 0 "Z:$T/m0" "p$$$name" > "$T/o0" 2>&1 & a=$!; run "$dir" "$@" $W crewnet.exe 1 "Z:$T/m1" "p$$$name" > "$T/o1" 2>&1 || bad=1; wait $a || bad=1; cat "$T/o0" "$T/o1"; grep -E "through DCS" "$T/m0/DA20_link.log" | head -4; }
pair link "$T"
pair newer "$T" FAKE_NEWER=1
pair less "$T/less" FAKE_SINGLE=1 FAKE_LESS=1
pair single "$T" FAKE_SINGLE=1
pair nodevice "$T" FAKE_NODEVICE=1
[ $bad = 0 ] && echo "ALL OK" || { echo FAILED; exit 1; }
