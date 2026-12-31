-- Clickable element templates for the DA20-C1 cockpit
cursor_mode = {
    CUMODE_CLICKABLE = 0,
    CUMODE_CLICKABLE_AND_CAMERA = 1,
    CUMODE_CAMERA = 2,
}
clickable_mode_initial_status = cursor_mode.CUMODE_CLICKABLE
use_pointer_name = true

local ANIM = 12

-- two position toggle (left click: on, right click: off; mouse wheel works too)
function da20_toggle(hint, device, command, arg, speed)
    return {
        class = { class_type.TUMB, class_type.TUMB },
        hint = hint, device = device,
        action = { command, command },
        arg = { arg, arg },
        arg_value = { 1, -1 },
        arg_lim = { { 0, 1 }, { 0, 1 } },
        cycle = false, updatable = true, use_OBB = true,
        animated = { true, true }, animation_speed = { speed or ANIM, speed or ANIM },
    }
end

-- panel rocker: each left click flips it (ON <-> OFF), the right button does nothing
function da20_rocker_lmb(hint, device, command, arg)
    return {
        class = { class_type.TUMB },
        hint = hint, device = device,
        action = { command },
        arg = { arg },
        arg_value = { 1 },
        arg_lim = { { 0, 1 } },
        cycle = true, updatable = true, use_OBB = true,
        animated = { true }, animation_speed = { ANIM },
    }
end

-- pull-type circuit breaker: left click pulls, right click pushes in (arg 1 = pulled)
function da20_breaker(hint, device, command, arg)
    return {
        class = { class_type.TUMB, class_type.TUMB },
        hint = hint, device = device,
        action = { command, command },
        arg = { arg, arg },
        arg_value = { 1, -1 },
        arg_lim = { { 0, 1 }, { 0, 1 } },
        cycle = false, updatable = true, use_OBB = true,
        animated = { true, true }, animation_speed = { ANIM, ANIM },
    }
end

-- multi position switch / key: left click steps down, right click steps up
function da20_multipos(hint, device, command, arg, count, delta, speed)
    local max = delta * (count - 1)
    return {
        class = { class_type.TUMB, class_type.TUMB },
        hint = hint, device = device,
        action = { command, command },
        arg = { arg, arg },
        arg_value = { -delta, delta },
        arg_lim = { { 0, max }, { 0, max } },
        cycle = false, updatable = true, use_OBB = true,
        animated = { true, true }, animation_speed = { speed or ANIM, speed or ANIM },
    }
end

-- flap selector: left click = one step down (extend), right click = one step up (retract); stops at CRUISE and LDG
function da20_flaps(hint, device, command, arg, count, delta)
    local max = delta * (count - 1)
    return {
        class = { class_type.TUMB, class_type.TUMB },
        hint = hint, device = device,
        action = { command, command },
        arg = { arg, arg },
        arg_value = { delta, -delta },
        arg_lim = { { 0, max }, { 0, max } },
        cycle = false, updatable = true, use_OBB = true,
        animated = { true, true }, animation_speed = { ANIM, ANIM },
    }
end

-- spring loaded centre-off rocker (trim): left click = -1 (nose down) while held, right click = +1 (nose up)
function da20_rocker(hint, device, command, arg)
    return {
        class = { class_type.BTN, class_type.BTN },
        hint = hint, device = device,
        action = { command, command },
        stop_action = { command, command },
        arg = { arg, arg },
        arg_value = { -1, 1 },
        arg_lim = { { -1, 0 }, { 0, 1 } },
        use_release_message = { true, true },
        use_OBB = true,
    }
end

-- momentary push button
function da20_button(hint, device, command, arg)
    return {
        class = { class_type.BTN },
        hint = hint, device = device,
        action = { command },
        stop_action = { command },
        arg = { arg },
        arg_value = { 1 },
        arg_lim = { { 0, 1 } },
        use_release_message = { true },
        use_OBB = true,
    }
end

-- rotary with an absolute position 0..1 (dimmers, volume)
function da20_knob_abs(hint, device, command, arg)
    return {
        class = { class_type.LEV },
        hint = hint, device = device,
        action = { command },
        arg = { arg },
        arg_value = { 0.05 },
        arg_lim = { { 0, 1 } },
        cycle = false, updatable = true, use_OBB = true,
        gain = { 0.05 },
        relative = { false },
    }
end

-- the same with a push button in it: click pushes (left button), mouse wheel turns
function da20_knob_abs_push(hint, device, push_command, command, push_arg, arg)
    return {
        class = { class_type.BTN, class_type.LEV },
        hint = hint, device = device,
        action = { push_command, command },
        stop_action = { push_command, 0 },
        stop_value = { 0, 0 },
        arg = { push_arg, arg },
        arg_value = { 1, 0.05 },
        arg_lim = { { 0, 1 }, { 0, 1 } },
        updatable = true, use_OBB = true,
        gain = { 0, 0.05 },
        relative = { false, false },
        use_release_message = { true, false },
        cycle = false,
    }
end

-- endless rotary encoder: sends +/- increments (value = delta)
function da20_knob_rel(hint, device, command, arg)
    return {
        class = { class_type.LEV },
        hint = hint, device = device,
        action = { command },
        arg = { arg },
        arg_value = { 1 },
        arg_lim = { { 0, 1 } },
        updatable = false, use_OBB = true,
        gain = { 0.05 },
        relative = { true },
        cycle = true,
    }
end

-- endless rotary encoder that is also a push button: mouse wheel turns it (value = +/- delta), a left click pushes it
function da20_knob_push(hint, device, push_command, command, push_arg, arg)
    return {
        class = { class_type.BTN, class_type.LEV },
        hint = hint, device = device,
        action = { push_command, command },
        stop_action = { push_command, 0 },
        stop_value = { 0, 0 },
        arg = { push_arg, arg },
        arg_value = { 1, 1 },
        arg_lim = { { 0, 1 }, { 0, 1 } },
        updatable = false, use_OBB = true,
        gain = { 0, 0.05 },
        relative = { false, true },
        animated = { false, false },
        animation_speed = { 0, 0 },
        use_release_message = { true, false },
        cycle = true,
    }
end

-- lever (throttle, mixture, cabin heat, defrost): drag or mouse wheel, absolute 0..1 (same values as DCS' own limited axis).
-- The element owns its argument: no gauge may drive the same one, or the two pull the lever back and forth every frame
function da20_lever(hint, device, command, arg)
    return {
        class = { class_type.LEV },
        hint = hint, device = device,
        action = { command },
        arg = { arg },
        arg_value = { 0 },
        arg_lim = { { 0, 1 } },
        cycle = false, updatable = true, use_OBB = true,
        gain = { 0.1 },
        relative = { false },
    }
end
