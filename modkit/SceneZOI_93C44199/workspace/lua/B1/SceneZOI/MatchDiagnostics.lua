-- One tally per search. Only a failed search needs to format the captured
-- participants and the first unfilled role from a sample scene per reason.
local Json = require("SceneZOI.Json")
local M = {}
M.__index = M

function M.new(requested)
    return setmetatable({total = 0, rejected = {}, samples = {}, requested = requested}, M)
end

function M:reject(reason, id, role, requirement)
    self.rejected[reason] = (self.rejected[reason] or 0) + 1
    local previous = self.samples[reason]
    if self.requested and id == self.requested then self.requested_rejection = reason end
    if role and (not previous or id == self.requested or
        (previous.scene_id ~= self.requested and id < previous.scene_id)) then
        self.samples[reason] = {scene_id = id, role = role, requirement = requirement}
    end
end

local function identifier(value)
    if value == nil then return "unknown" end
    local text = tostring(value)
    if #text <= 96 and text:match("^[%w_.:+%-]+$") then return text end
    return "unknown"
end

local function lookup(enum, value)
    for name, code in pairs(enum) do
        if code == value and type(name) == "string" then return identifier(name) end
    end
end

local function enum_name(enum, value)
    -- Some native enum bindings expose only numeric values.
    if type(value) == "number" and enum then
        local ok, name = pcall(lookup, enum, value)
        if ok and name then return name end
    end
    return identifier(value)
end

local function summarize(report, roster, profile, pinned)
    local participants = Json.array({})
    for _, person in ipairs(roster or {}) do
        participants[#participants + 1] = {
            id = identifier(person.id), body = identifier(person.body),
            body_age = enum_name(inzoi and inzoi.EB1BodyAgeType, person.body_age),
            growth_step = enum_name(inzoi and inzoi.EB1GrowthStep, person.growth_step),
            mesh_name = identifier(person.mesh_name),
        }
    end
    local examples = {}
    for reason, sample in pairs(report.samples) do
        local rule = sample.requirement
        local example = {scene_id = sample.scene_id, role = sample.role,
            pinned_id = pinned and pinned[sample.role] and identifier(pinned[sample.role]),
            body = rule.body, body_age = rule.body_age and identifier(rule.body_age),
            mesh_name = rule.mesh_name and identifier(rule.mesh_name)}
        if rule.growth_steps then
            example.growth_steps = Json.array({})
            for i, name in ipairs(rule.growth_steps) do example.growth_steps[i] = identifier(name) end
        end
        local traits = require("SceneZOI.Traits")
        example.by_id = {}
        for _, person in ipairs(roster) do
            local fits, why = traits.matches(rule, person)
            example.by_id[identifier(person.id)] = fits and "fits" or why or "mismatch"
        end
        examples[reason] = example
    end
    return {total = report.total, rejected = report.rejected, participants = participants,
        requested_rejection = report.requested and (report.requested_rejection or "not_in_catalog") or nil,
        furniture_kind = profile and profile.kind or (roster and "ground" or "any"),
        role_examples = next(examples) and examples or nil}
end

function M:summary(roster, profile, pinned)
    -- No native enum or formatting failure should affect the caller's result.
    local ok, result = pcall(summarize, self, roster, profile, pinned)
    if ok then return result end
    return {total = self.total, rejected = self.rejected, detail_unavailable = true}
end

return M
