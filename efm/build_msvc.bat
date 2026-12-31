@echo off
rem Build DA20_EFM.dll with Visual Studio (run from an "x64 Native Tools Command Prompt for VS")
if not exist bin mkdir bin
cl /nologo /O2 /std:c++17 /EHsc /LD /MT /D_WIN32_WINNT=0x0601 /DMINIUPNP_STATICLIB /Ithird_party\miniupnpc\include /Ithird_party\miniupnpc\src /Fe:bin\DA20_EFM.dll src\fm_core.cpp src\dcs_api.cpp src\radio_link.cpp src\crew_link.cpp src\crew_net.cpp src\follow.cpp src\rain.cpp src\taxiways.cpp third_party\miniupnpc\src\*.c ws2_32.lib iphlpapi.lib
del *.obj 2>nul
echo Built bin\DA20_EFM.dll - copy it to Saved Games\DCS\Mods\aircraft\DA20-C1\bin\
