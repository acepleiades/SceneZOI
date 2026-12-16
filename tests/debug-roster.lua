package.path = "modkit/SceneZOI_93C44199/workspace/lua/B2/?.lua;" .. package.path
local Roster = require("SceneZOIStarter.DebugRoster")
local people = {}
local function person(id, x, y)
    local p = {location = {X = x, Y = y, Z = 0}, group = -1, site = 0, growth = 64}
    function p:GetEntityId() return {Value = id} end
    function p:GetLocation() return self.location end
    function p:GetZoiGroupId() return {Value = self.group} end
    function p:GetLocatedSiteId() return {Value = self.site} end
    function p:CanJoinZoiGroup() return not self.busy end
    function p:IsInRabbitHole() return self.away == true end
    function p:GetGrowthStep() return self.growth end
    people[id] = p
    return p
end

local viewer = person(11, 10100, -10100)
local other = person(12, 12499, -12500)
local site, manager, grid = {}, {}, {}
function manager:FindSite(id) assert(id.Value == 75) return site end
function site:IsVisitor(id) return people[id.Value].visitor == true end
function grid:IsInAOI(location, step)
    if step == 0 then
        assert(location == viewer.location)
        return self.centred
    end
    assert(location == other.location and step == 3)
    return self.inside
end
inzoi = {
    getB2Subsystem = function(name) assert(name == "FB2AOISystem") return grid end,
    FB1ZoiGroupId = function() return {Value = -1} end,
    EB1GrowthStep = {Toddler = 2, Child = 4, Adult = 64},
    EB1ConditionType = {IsFromRemoteCity = 164, IsGhostCharacter = 202},
    EB1BaseObject = {Self = 1}, EB1CompareType = {Equal = 1},
    EB1UseHandType = {Default = 1}, EB1ScriptReason = {Coop = 1},
    FB1Condition = function() return {} end,
    FB2ScriptContext = function(owner, target, reason)
        assert(owner.Value == target.Value and reason == inzoi.EB1ScriptReason.Coop)
        return people[owner.Value]
    end,
    FB2Script_City = {Condition_IsFromRemoteCity = function(who, c)
        assert(c.Command == inzoi.EB1ConditionType.IsFromRemoteCity and c.BaseObject == inzoi.EB1BaseObject.Self)
        return who.remote == true
    end},
    FB2Script_Character = {Condition_IsGhostCharacter = function(who, c)
        assert(c.Command == inzoi.EB1ConditionType.IsGhostCharacter and c.BaseObject == inzoi.EB1BaseObject.Self)
        return who.ghost == true
    end},
}

-- Respect the live radius setting and the native answer even at a fixed position.
grid.centred, grid.inside = true, false
local proximity = Roster.proximity(viewer, manager, 3)
assert(proximity(viewer) and not proximity(other), "Outside the native radius")
local status = Roster.scope(viewer, manager, 3)
assert(status(other) == nil, "Ungrouped Zois do not share a group")
grid.inside = true
assert(proximity(other))
-- Location-only callers never evaluate the manual launcher's other policies.
local candidate = {
    GetEntityId = other.GetEntityId, GetLocation = other.GetLocation, location = other.location,
    CanJoinZoiGroup = function() error("Unexpected group eligibility check") end,
    IsInRabbitHole = function() error("Unexpected activity check") end,
    GetGrowthStep = function() error("Unexpected growth check") end,
}
assert(proximity(candidate))
assert(status(other) == "available")
other.ghost = true
assert(proximity(other) == "nearby", "The caller owns ghost handling")
assert(status(other) == "ghost")
other.ghost = false
for _, flag in ipairs({"busy", "away", "remote"}) do
    other[flag] = true
    assert(proximity(other) and status(other) == nil, flag)
    other[flag] = false
end
other.growth = inzoi.EB1GrowthStep.Toddler
assert(status(other) == nil)
other.growth = inzoi.EB1GrowthStep.Child
assert(status(other) == "available")

-- After a teleport the AOI centre can lag the viewer. The corner is in range,
-- while one centimetre farther on either axis crosses the viewer's grid.
grid.centred = false
status = Roster.scope(viewer, manager, 2)
assert(status(other) == "available")
proximity = Roster.proximity(viewer, manager, 2)
assert(proximity(other))
other.location.X = 12500
assert(not proximity(other))
assert(status(other) == nil)
other.location.X, other.location.Y = 12499, -12501
assert(status(other) == nil)

other.location.X, other.visitor = 25000, true
assert(status(other) == nil, "No site at the viewer's position")
viewer.site = 75
status = Roster.scope(viewer, manager, 2)
proximity = Roster.proximity(viewer, manager, 2)
assert(proximity(other) and status(other) == "available", "Far visitor on this site")
other.busy = true
assert(status(other) == nil, "The visitor exception only affects distance")

-- Existing members and the viewer do not need to qualify for joining again.
other.visitor, viewer.busy = false, true
viewer.group, other.group = 9, 8
status = Roster.scope(viewer, manager, 2)
assert(status(viewer) == "available" and status(other) == nil)
proximity = Roster.proximity(viewer, manager, 2)
assert(not proximity(other), "Another group has no distance exception")
other.group = 9
assert(proximity(other), "An existing group member is in scope")
assert(status(other) == "available")
viewer.ghost, other.ghost = true, true
assert(status(viewer) == "ghost" and status(other) == "ghost")
print("Debug roster passed: AOI, grid boundaries, visitors, groups, ghosts and native exclusions.")
