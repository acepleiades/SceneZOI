-- A session assigns identity to explicit roles once. Nodes may validate, never reassign it.
local Traits = require("SceneZOI.Traits")
local M = {}
function M.validate(node, role, body)
    local requirement = assert(node.participants[role], "Participant role is absent from this node")
    assert(not body or requirement.body == body, "Participant body is unsupported by this role")
    return role
end

-- Share one native read per participant. A failed read is also a result
-- for this pass, and will be retried on the next one.
function M.capture_traits(participant, samples)
    if samples and samples[participant] ~= nil then return samples[participant] end
    local sample = false
    if participant.actor then
        local ok, value = pcall(Traits.capture, participant.actor)
        if ok and value then sample = value end
    end
    if samples then samples[participant] = sample end
    return sample
end

-- Linked nodes keep their body layout, but can refine the growth stages allowed for each role.
function M.matches_growth_requirements(participant, requirement, samples)
    if not requirement.growth_steps then return true end
    local sample = M.capture_traits(participant, samples)
    if not sample then return false end
    local ok, matches = pcall(Traits.matches, requirement, sample)
    return ok and matches == true
end

function M.resolve(participants, node, samples)
    local bindings, count = {}, 0
    for _ in pairs(node.participants) do count = count + 1 end
    assert(count == #participants, "Node participant count does not match this session")
    for _, participant in ipairs(participants) do
        local role = M.validate(node, participant.role, participant.body)
        local spec = node.participants[role]
        if spec.growth_steps and participant.actor then
            assert(M.matches_growth_requirements(participant, spec, samples), "Incompatible destination requirements")
        end
        assert(not bindings[role], "Two participants cannot occupy the same role")
        bindings[role] = participant
    end
    for role in pairs(node.tracks) do assert(bindings[role], "Body track has no participant") end
    assert(bindings[node.anchor_participant], "Scene anchor participant is unavailable")
    return bindings
end
return M
