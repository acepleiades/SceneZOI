-- Use the same native, directional pair condition in the picker and in sessions.
local M = {}

local function evaluate(owner, target)
    local context = inzoi.FB2ScriptContext(owner:GetEntityId(), target, inzoi.EB1ScriptReason.Coop)
    local condition = inzoi.FB1Condition()
    condition.Command = inzoi.EB1ConditionType.IsLovable
    condition.BaseObject = inzoi.EB1BaseObject.Self
    condition.CompareType = inzoi.EB1CompareType.Equal
    condition.UseHand = inzoi.EB1UseHandType.Default
    condition.S1, condition.S2 = "None", "None"
    condition.F1, condition.F2 = 0, 0
    return inzoi.FB2Script_Relationship.Condition_IsLovable(context, condition)
end

function M.isLovable(owner, target)
    local ok, result = pcall(evaluate, owner, target)
    return ok and result == true
end

return M
