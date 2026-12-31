-- DA20-C1 heard from outside (external views, other players, on the ground beside it): idle and full-power recordings of a
-- light single, played faster or slower with the engine. DCS runs this script for every DA20-C1 and calls onUpdate each frame.
-- One file on purpose: helper scripts with common names (Tools.lua ...) clash with those of other mods.
local IDLE_RPM, POWER_RPM = 897, 2430          -- engine speed in the recordings
local RELATED_RPM = 2800                       -- coreRPM_1 = 1.0 (efm/src/dcs_api.cpp)

local A = ED_AudioAPI
local host = A.createHost(A.ContextWorld, "Aircraft")
local idle = A.createSource(host, "Aircrafts/DA20-C1/da20_ext_idle")
local power = A.createSource(host, "Aircrafts/DA20-C1/da20_ext_power")

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end

local function play(src, pitch, gain)
    if not src then return end
    if gain < 0.01 then
        A.stopSource(src)
        return
    end
    A.setSourcePitch(src, pitch)
    A.setSourceGain(src, gain)
    if not A.isSourcePlaying(src) then A.playSourceLooped(src) end
end

function onUpdate(p)
    A.setHostPosition(host, p.posx, p.posy, p.posz)
    A.setHostOrientation(host, p.orienta, p.orientb, p.orientc, p.orientd)
    A.setHostVelocity(host, p.velx, p.vely, p.velz)
    A.setHostTimestamp(host, p.timestamp)
    local r = p.coreRPM_1 or 0
    local rpm = r > 5 and r or r * RELATED_RPM
    local thrust = clamp(p.thrust_1 or 0, 0, 1)
    local turning = clamp((rpm - 60) / 400, 0, 1)
    local hi = clamp((rpm - 1050) / 500, 0, 1)                    -- idle blends into the power recording
    play(idle, clamp(rpm / IDLE_RPM, 0.2, 2.0), turning * math.cos(hi * math.pi / 2) * 0.7)
    -- a two-blade propeller gets much louder with its tip speed, and with thrust
    play(power, clamp(rpm / POWER_RPM, 0.3, 1.4), math.sin(hi * math.pi / 2) * (0.35 + 0.65 * (rpm / POWER_RPM) ^ 2) * (0.6 + 0.4 * thrust))
end

function onEvent_cockpitCreate() end
function onEvent_cockpitDestroy() end
