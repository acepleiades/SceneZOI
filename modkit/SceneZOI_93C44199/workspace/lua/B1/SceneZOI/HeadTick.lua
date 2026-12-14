-- Both first person and fixed facial poses need live bones on an unseen head.
-- Each caller owns its own lease, even if both use the same native component.
local M = {}
local ALWAYS_REFRESH = 0 -- AlwaysTickPoseAndRefreshBones
local owners = setmetatable({}, {__mode = "k"})

function M.hold(owner, head, inherited)
    local state = owners[owner]
    local current = head.VisibilityBasedAnimTickOption
    if not state then
        for _, active in pairs(owners) do
            if active.head == head then state = active; break end
        end
        state = state or {head = head, prior = current == ALWAYS_REFRESH and inherited or current}
        owners[owner] = state
    end
    -- An outfit or scene change can reset the policy on the same component.
    if current ~= ALWAYS_REFRESH then head.VisibilityBasedAnimTickOption = ALWAYS_REFRESH end
    return state.prior
end

function M.release(owner)
    local state = owners[owner]
    if not state then return end
    for other, active in pairs(owners) do
        if other ~= owner and active == state then
            owners[owner] = nil
            return
        end
    end
    if state.head.VisibilityBasedAnimTickOption == ALWAYS_REFRESH then
        state.head.VisibilityBasedAnimTickOption = state.prior
    end
    owners[owner] = nil
end

return M
