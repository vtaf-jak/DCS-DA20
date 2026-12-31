-- cockpit API stubs for the two-player test (test/crewtest.cpp); the host program supplies h_get, h_set, h_click, h_dispatch, h_time, h_seat, h_att
function get_param_handle(name)
    return { set = function(self, v)
                 if type(v) == "string" and tonumber(v) ~= nil then v = tonumber(v) end      -- as DCS does
                 h_set(name, v) end,
             get = function(self) return h_get(name) end }
end
LockOn_Options = { script_path = SCRIPTS, common_script_path = "", init_conditions = { birth_place = "GROUND_HOT" }, date = { month = 6, day = 1 } }
local listened = {}
function GetSelf()
    return { listen_command = function(self, c) assert(type(self) == "table" and c); listened[c] = true end,
             performClickableAction = function(self, c, v, e)
                 h_click(c, v)
                 if ECHO and SetCommand then SetCommand(c, v) end end }
end
function h_listens(c) return listened[c] and true or false end
local T0 = 43210
get_base_data = function() return {
    getPitch = function() return (h_att()) end, getRoll = function() local _, r = h_att(); return r end,
    getHeading = function() return 1.0 + 0.02 * h_time() end, getMagneticHeading = function() return 5.0 - 0.02 * h_time() end,
    getSelfCoordinates = function() return -50000 + 40 * h_time(), 300, 600000 + 20 * h_time() end, getSelfVelocity = function() return 40, 0, 20 end,
    getTrueHeading = function() return 1.0 end } end
function make_default_activity(dt) DEVICE_DT = dt end
function get_terrain_related_data(n)
    if n == "Airdromes" then return { [1] = { reference_point = { x = -45000, y = 610000 }, code = "UGKO", names = { en = "Kutaisi" } } } end
end
function get_mission_route() return { { x = -50000, y = 600000, name = "" }, { x = -40000, y = 620000 }, { x = -30000, y = 640000 } } end
function get_absolute_model_time() return T0 + h_time() end
function get_model_time() return 100 + h_time() end
-- (under Windows os.clock counts the time that passes, here only the processor time of the test: the scripts' time budgets need the former)
do local c = os.clock; os.clock = function() return h_time() + c() end end
function dispatch_action(_, c, v) h_dispatch(c, v) end
function print_message_to_user(s) h_say(s) end
function create_sound_host() return { create_sound = function() return { play_continue = function() end, stop = function() end, update = function() end, play_once = function() end } end } end
function get_player_crew_index() return h_seat() end
package.preload.terrain = function() return { GetHeight = function(x, z) return 300 + (x % 1000) + (z % 700) end, GetSurfaceType = function() return 1 end } end
