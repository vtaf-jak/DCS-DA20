-- Shared cockpit: the device that takes part in DCS's own connection between the crew of one aircraft. Its class is made by the flight model DLL
-- (efm/src/crew_net.cpp in the source), which sends and receives; the script only sets how often it is called.
make_default_activity(0.02)
function post_initialize() end
function update() end
function SetCommand(command, value) end
need_to_be_closed = false
