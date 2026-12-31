-- DA20-C1 landing gear: free castering nose wheel (castors through 60 deg, elastomer spring),
-- aluminium spring main gear with hydraulic toe brakes. Positions: aircraft axes (x fwd, y up, z right),
-- reference point = mid-range CG. The height the aircraft stands at comes from the lower ends of the collision lines
-- FRONT_GEAR / LEFT_GEAR / RIGHT_GEAR of the model (blender/build_n227.py); changing pos here had no effect in DCS.
-- Tyres 0.42 m; reference point about 0.88 m above the ground at static load. The nose wheel is not steered: rudder in the slipstream and the toe brakes turn the aircraft.
local MASS = 800.0
local g = 9.81
local nose_static = 0.16 * MASS * g
local main_static = 0.42 * MASS * g

local function wheel(t)
    return t
end

suspension = {
    wheel{ -- [0] nose
        mass = 12, damage_element = 83, moment_of_inertia = {1.0, 0.5, 1.0},
        pos = {1.315, -0.93, 0.0},
        wheel_axle_offset = 0.20,
        self_attitude = true, yaw_limit = math.rad(60.0), damper_coeff = 20.0,
        amortizer_min_length = 0.0, amortizer_max_length = 0.08, amortizer_basic_length = 0.08,
        amortizer_reduce_length = 0.08,
        amortizer_spring_force_factor = 3.1e4, amortizer_spring_force_factor_rate = 1.0,
        amortizer_static_force = nose_static * 0.45,
        amortizer_direct_damper_force_factor = 1.6e3, amortizer_back_damper_force_factor = 1.2e3,
        allowable_hard_contact_length = 0.06,
        wheel_radius = 0.21, wheel_moment_of_inertia = 0.08,
        wheel_static_friction_factor = 0.70, wheel_side_friction_factor = 0.55,
        wheel_roll_friction_factor = 0.035, wheel_glide_friction_factor = 0.50,
        wheel_damage_force_factor = 120.0, wheel_damage_speed = 80.0,
        wheel_brake_moment_max = 0.0,
        arg_post = 0, arg_amortizer = 1, arg_wheel_rotation = 101, arg_wheel_yaw = 2,
        collision_shell_name = "WHEEL_F",
    },
    wheel{ -- [1] left main
        mass = 18, damage_element = 84, moment_of_inertia = {2.0, 1.0, 2.0},
        pos = {-0.31, -0.93, -0.95},
        wheel_axle_offset = 0.0, self_attitude = false, yaw_limit = 0.0, damper_coeff = 80.0,
        amortizer_min_length = 0.0, amortizer_max_length = 0.10, amortizer_basic_length = 0.10,
        amortizer_reduce_length = 0.10,
        amortizer_spring_force_factor = 6.6e4, amortizer_spring_force_factor_rate = 1.0,
        amortizer_static_force = main_static * 0.52,
        amortizer_direct_damper_force_factor = 3.8e3, amortizer_back_damper_force_factor = 2.6e3,
        allowable_hard_contact_length = 0.08,
        wheel_radius = 0.21, wheel_moment_of_inertia = 0.12,
        wheel_static_friction_factor = 0.75, wheel_side_friction_factor = 0.75,
        wheel_roll_friction_factor = 0.030, wheel_glide_friction_factor = 0.55,
        wheel_damage_force_factor = 160.0, wheel_damage_speed = 90.0,
        wheel_brake_moment_max = 650.0,
        arg_post = 5, arg_amortizer = 6, arg_wheel_rotation = 103, arg_wheel_yaw = -1,
        collision_shell_name = "WHEEL_L",
    },
    wheel{ -- [2] right main
        mass = 18, damage_element = 85, moment_of_inertia = {2.0, 1.0, 2.0},
        pos = {-0.31, -0.93, 0.95},
        wheel_axle_offset = 0.0, self_attitude = false, yaw_limit = 0.0, damper_coeff = 80.0,
        amortizer_min_length = 0.0, amortizer_max_length = 0.10, amortizer_basic_length = 0.10,
        amortizer_reduce_length = 0.10,
        amortizer_spring_force_factor = 6.6e4, amortizer_spring_force_factor_rate = 1.0,
        amortizer_static_force = main_static * 0.52,
        amortizer_direct_damper_force_factor = 3.8e3, amortizer_back_damper_force_factor = 2.6e3,
        allowable_hard_contact_length = 0.08,
        wheel_radius = 0.21, wheel_moment_of_inertia = 0.12,
        wheel_static_friction_factor = 0.75, wheel_side_friction_factor = 0.75,
        wheel_roll_friction_factor = 0.030, wheel_glide_friction_factor = 0.55,
        wheel_damage_force_factor = 160.0, wheel_damage_speed = 90.0,
        wheel_brake_moment_max = 650.0,
        arg_post = 3, arg_amortizer = 4, arg_wheel_rotation = 102, arg_wheel_yaw = -1,
        collision_shell_name = "WHEEL_R",
    },
}
