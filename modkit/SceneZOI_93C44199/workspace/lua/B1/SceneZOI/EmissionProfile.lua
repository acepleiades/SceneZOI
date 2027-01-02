-- Built-in completion response for the shared five-joint phallus rig.
-- A content pack must supply both a matching live attachment and an exposed action.
-- Harem Room starts two identical emitters two game seconds apart. Each runs
-- for one simulation second at 0.75x. Represent the two simultaneous particle
-- layers as one tapered stream, resampling the moving outlet five times.
local pulses = {}
local samples, speed = 5, 0.75
local interval = 1 / (samples * speed)
for burst = 0, 1 do
    for i = 0, samples - 1 do
        local f = i / (samples - 1)
        pulses[#pulses+1] = {
            delay = burst * 2 + i * interval, duration = interval,
            speed = 238 - 112 * f, radius = 0.34 - 0.10 * f,
        }
    end
end

return {
    task = "excitement", event = "orgasm", body = "male",
    profile = "scenezoi.male_crotch", root = "pelvis",
    chain = {"spline_01_x", "spline_02_x", "spline_03_x", "spline_04_x", "spline_05_x"},
    -- HZoi's terminal face intersects this ray at 3.6477 cm from the final joint.
    offset = {0, -3.64, 0.06}, -- cm in the last joint's frame, also sets the outward direction
    barrier = "barrier_protection.external",
    exposed = {
        handjob = "target", penile_masturbation = "target", penile_licking = "target",
        breast_job = "target", buttjob = "target", footjob = "target", thighjob = "target",
        grinding_penis = "target", penis_to_penis_rubbing = "either",
        rubbing_penis_against_face = "actor", ejaculation_on_butt = "actor",
        ejaculation_on_chest = "actor", ejaculation_on_face = "actor", ejaculation_on_vulva = "actor",
    },
    enclosed = {vaginal_sex = "actor", anal_sex = "actor", fellatio = "target", deep_throating = "target"},
    color = {0.94, 0.91, 0.83},
    pulses = pulses,
}
