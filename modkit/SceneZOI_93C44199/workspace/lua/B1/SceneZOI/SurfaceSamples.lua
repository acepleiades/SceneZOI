-- The game loads each body/region table once, on first use. These samples
-- are shared by all sessions. Pose transforms and fitted points stay local.
local M={}
function M.get(body,region)
    if body~="male" and body~="female" then return end
    -- HandContact supplies only its mapped regions and the source palm.
    local name="SceneZOI.Surfaces."..body.."_"..region
    local ok,patch=pcall(require,name)
    if ok and type(patch)=="table" and patch.l and patch.r then return patch end
    -- Keep playing with the authored pose if a module is absent from the pack.
    print("[SceneZOI] Hand samples unavailable: "..name)
end
return M
