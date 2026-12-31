.PHONY: dll test crewtest dcstest clean
# DA20-C1 EFM build
#   make dll    -> bin/DA20_EFM.dll  (cross-compiled with MinGW-w64, fully static, no extra runtime DLLs)
#   make test   -> runs the offline calibration harness against AFM numbers
# On Windows with Visual Studio instead: open a "x64 Native Tools" prompt and run build_msvc.bat
CXX_WIN  ?= x86_64-w64-mingw32-g++
CXX      ?= g++
SRC      = src/fm_core.cpp src/dcs_api.cpp src/radio_link.cpp src/crew_link.cpp src/crew_net.cpp src/follow.cpp src/rain.cpp src/taxiways.cpp
# miniupnpc (BSD 3-clause, third_party/miniupnpc/LICENSE): opens the shared cockpit's port on the router
CC_WIN   ?= x86_64-w64-mingw32-gcc
UPNP     = $(patsubst third_party/miniupnpc/src/%.c,obj/%.o,$(wildcard third_party/miniupnpc/src/*.c))
CXXFLAGS = -O2 -std=c++17 -Wall -Wextra -Wno-unused-parameter

dll: bin/DA20_EFM.dll
obj/%.o: third_party/miniupnpc/src/%.c
	mkdir -p obj
	$(CC_WIN) -O2 -w -DMINIUPNP_STATICLIB -D_WIN32_WINNT=0x0601 -Ithird_party/miniupnpc/include -Ithird_party/miniupnpc/src -c $< -o $@
bin/DA20_EFM.dll: $(SRC) $(UPNP) src/crew_link.h src/crew_net.h src/follow.h src/radio_link.h src/taxiways.h src/fm_core.h src/fm_math.h
	mkdir -p bin
	$(CXX_WIN) $(CXXFLAGS) -D_WIN32_WINNT=0x0601 -shared -static -static-libgcc -static-libstdc++ -o $@ $(SRC) $(UPNP) -Wl,--kill-at -s -lws2_32 -liphlpapi

test: test/structtest test/harness test/starttest test/maneuvers test/radiotest test/striketest test/breakertest test/systest test/followtest
	./test/followtest
	./test/radiotest
	./test/structtest
	./test/systest
	./test/breakertest
	./test/striketest
	./test/harness
	./test/starttest
	./test/maneuvers
test/harness: test/harness.cpp src/fm_core.cpp src/fm_core.h
	$(CXX) $(CXXFLAGS) -o $@ test/harness.cpp src/fm_core.cpp
test/radiotest: test/radiotest.cpp src/radio_link.cpp src/radio_link.h
	$(CXX) $(CXXFLAGS) -o $@ test/radiotest.cpp src/radio_link.cpp
test/breakertest: test/breakertest.cpp src/fm_core.cpp src/fm_core.h
	$(CXX) $(CXXFLAGS) -o $@ test/breakertest.cpp src/fm_core.cpp
test/striketest: test/striketest.cpp src/fm_core.cpp src/fm_core.h
	$(CXX) $(CXXFLAGS) -o $@ test/striketest.cpp src/fm_core.cpp
test/followtest: test/followtest.cpp test/maneuvers.cpp src/follow.cpp src/follow.h src/fm_core.cpp src/fm_core.h
	$(CXX) $(CXXFLAGS) -o $@ test/followtest.cpp src/follow.cpp src/fm_core.cpp
test/structtest: test/structtest.cpp test/maneuvers.cpp src/fm_core.cpp src/fm_core.h
	$(CXX) $(CXXFLAGS) -o $@ test/structtest.cpp src/fm_core.cpp
test/systest: test/systest.cpp $(SRC) src/fm_core.h
	$(CXX) $(CXXFLAGS) -o $@ test/systest.cpp $(SRC) -lpthread
test/maneuvers: test/maneuvers.cpp src/fm_core.cpp src/fm_core.h
	$(CXX) $(CXXFLAGS) -o $@ test/maneuvers.cpp src/fm_core.cpp
test/starttest: test/starttest.cpp src/fm_core.cpp src/fm_core.h
	$(CXX) $(CXXFLAGS) -o $@ test/starttest.cpp src/fm_core.cpp

# two players over the real link, with the real cockpit scripts (needs liblua5.1-0-dev); about 70 s each
test/crewtest: test/crewtest.cpp $(SRC) src/crew_link.h src/crew_net.h src/follow.h src/fm_core.h
	$(CXX) $(CXXFLAGS) -DDA20_TEST -o $@ test/crewtest.cpp $(SRC) -llua5.1 -lpthread
crewtest: test/crewtest
	./test/crewtest ../mod/DA20-C1 0 0
	./test/crewtest ../mod/DA20-C1 0.15 1
	./test/crewtest ../mod/DA20-C1 0 0 dcs
	./test/crewtest ../mod/DA20-C1 0.05 0 both
	./test/crewtest ../mod/DA20-C1 0 0 native

# the DLL in a stand-in for DCS, with the crew connection of DCS (needs wine64)
dcstest: dll
	./test/dcs/run.sh

# flies the training missions with the real flight model (needs liblua5.1-0-dev and unzip)
test/lessontest: test/lessontest.cpp test/maneuvers.cpp src/fm_core.cpp src/fm_core.h
	$(CXX) $(CXXFLAGS) -o $@ test/lessontest.cpp src/fm_core.cpp -llua5.1
lessontest: test/lessontest
	for f in ../mod/DA20-C1/Missions/QuickStart/*.miz; do ./test/lessontest "$$f" || exit 1; done

clean:
	rm -rf bin obj test/harness test/starttest test/maneuvers test/radiotest test/striketest test/breakertest test/systest test/structtest test/followtest test/dbg test/proptest test/propeng
