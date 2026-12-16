-- Read the Basic group's discovery rules without opening a group or changing membership.
-- Add-ons can opt into proximity alone. Only Debug Start applies the rest of the policy.
local M = {}

local function condition(id, command, evaluate)
    local context = inzoi.FB2ScriptContext(id, id, inzoi.EB1ScriptReason.Coop)
    local c = inzoi.FB1Condition()
    c.Command, c.BaseObject = command, inzoi.EB1BaseObject.Self
    c.CompareType, c.UseHand = inzoi.EB1CompareType.Equal, inzoi.EB1UseHandType.Default
    c.S1, c.S2, c.F1, c.F2 = "None", "None", 0, 0
    return evaluate(context, c)
end

-- AOI cells are 10 m wide, centred on multiples of 1000 cm. When the
-- simulation centre lags a teleport, keep the query centred on the requester.
local function cell(value)
    return math.floor(value / 1000 + 0.5)
end

local function nearby(owner, step)
    local grid = inzoi.getB2Subsystem("FB2AOISystem")
    local origin = owner:GetLocation()
    if grid and grid:IsInAOI(origin, 0) then
        return function(pos) return grid:IsInAOI(pos, step) end
    end
    local x, y = cell(origin.X), cell(origin.Y)
    return function(pos)
        return math.abs(cell(pos.X) - x) <= step and math.abs(cell(pos.Y) - y) <= step
    end
end

-- Build once per scan and again on confirmation. Keep no native references between ticks.
function M.proximity(owner, manager, step)
    local viewer = owner:GetEntityId().Value
    local group = owner:GetZoiGroupId().Value
    local grouped = group ~= inzoi.FB1ZoiGroupId().Value
    local siteId = owner:GetLocatedSiteId()
    local site = siteId.Value > 0 and manager:FindSite(siteId)
    local inRange = nearby(owner, step)
    return function(person)
        local id = person:GetEntityId()
        if id.Value == viewer or (grouped and person:GetZoiGroupId().Value == group) then return "member" end
        if inRange(person:GetLocation()) or (site and site:IsVisitor(id)) then return "nearby" end
    end
end

function M.scope(owner, manager, step)
    local proximity = M.proximity(owner, manager, step)
    return function(person)
        local location = proximity(person)
        if not location then return end
        local id = person:GetEntityId()
        if location ~= "member" then
            if not person:CanJoinZoiGroup() or person:IsInRabbitHole()
                or person:GetGrowthStep() < inzoi.EB1GrowthStep.Child
                or condition(id, inzoi.EB1ConditionType.IsFromRemoteCity,
                    inzoi.FB2Script_City.Condition_IsFromRemoteCity) then return end
        end
        if condition(id, inzoi.EB1ConditionType.IsGhostCharacter,
            inzoi.FB2Script_Character.Condition_IsGhostCharacter) then return "ghost" end
        return "available"
    end
end

return M
