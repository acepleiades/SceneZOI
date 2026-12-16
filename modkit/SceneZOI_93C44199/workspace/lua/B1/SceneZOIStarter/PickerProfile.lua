-- Use the native profile delegate on inZOI's cached selector. Opening or
-- populating a selection window would interfere with another mod's draft.
local M={}
local function window(kind)
    local ui=inzoi.UB1System.Get().ManagerMap:Find(inzoi.EB1ManagerType.UI)
    return ui.CachedWindowMap:Find(kind)
end
local function selector()
    local w=window(inzoi.EB1UIType.CoopRelationshipSelectZoi)
    if w and w.OnClickZoiProfileButton and not w:IsVisible() then return w end
end
function M.available()
    local ok,w=pcall(selector)
    return ok and w~=nil
end
function M.visible()
    local ok,visible=pcall(function()
        local child=window(inzoi.EB1UIType.RelationshipProfile)
        return child and child:IsVisible()
    end)
    return ok and visible or false
end

local function open(p,actors,id)
    local w=selector()
    if not w or not p.rules.model.profiles or id==p.viewer or not p.rules.present[id] then return false end
    local other=actors[id]
    if not other or actors[p.viewer]~=p.actor then return false end
    -- Pass only the actual viewer and target. The game supplies the profile,
    -- its information locks, Relationship Log and native modal pause.
    w:OnClickZoiProfileButton(p.actor:GetEntityId(),other:GetEntityId())
    return true
end

-- The native character cache can finish asynchronously. While waiting,
-- keep the web view hidden and continue its ordinary heartbeat. Never remove
-- the game's RelationshipProfile pause ourselves, even on cancellation.
function M.update(p,actors,f,now,blocked,child)
    if p.waitingProfile then
        if child or M.visible() then
            p.waitingProfile=nil
            p.inProfile=true
        elseif now-p.waitingProfile>=5 then
            p.waitingProfile=nil
            p.profileFailed=true
        end
    end
    if p.inProfile and not child and not M.visible() then p.inProfile=nil end
    local seq=f and f[2]=="profile" and tonumber(f[3])
    if seq and seq>0 and seq%1==0 and seq>(p.profileSeq or 0) then
        p.profileSeq=seq
        p.lastUi=now
        local ok,opened=false,false
        if not blocked and not p.waitingProfile and not p.inProfile then
            ok,opened=pcall(open,p,actors,f[4])
        end
        p.profileFailed=not (ok and opened)
        if not p.profileFailed then p.waitingProfile=now end
    end
    return blocked or p.waitingProfile~=nil or p.inProfile==true
end
return M
