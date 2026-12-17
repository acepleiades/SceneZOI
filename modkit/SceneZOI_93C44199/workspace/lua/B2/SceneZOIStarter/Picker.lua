-- Standalone selection never asks the group manager to open, edit or create anything.
local P=require("SceneZOI.Protocol")
local J=require("SceneZOI.Json")
local M={}
local current

local function possessed(id)
    local ok,_,data=inzoi.cli.execute("entity.get_possessed")
    assert(ok and data and data:match('"entity_id"%s*:%s*"?(%d+)')==id,"Picker viewer changed")
end
local function send(p,...)
    inzoi.message.send_to_client(p.entity,"SceneZOIStarter.Selection",P.pack(p.token,...))
end
local function release()
    if not current then return end
    if current.paused then
        local time=inzoi.getB2Manager("FB2TimeManager")
        time:SetGamePaused(false,current.paused)
        assert(not time:IsContainsPauseReason(current.paused),"Picker pause did not release")
    end
    current=nil
end
function M.clear()
    if current then
        current.releasing=true
        local ok,err=pcall(release)
        if not ok then print("[SceneZOI] Retry picker pause cleanup: "..tostring(err)) end
    end
end
function M.tick()
    if current and (current.releasing or os.time()-current.beat>10) then M.clear() end
end

local function begin(p,filter,radius)
    assert(not current,"picker_busy")
    possessed(p.viewer)
    local ids
    if filter~="debug" then
        ids=J.decode(assert(P.decode(filter)))
        assert(type(ids)=="table","Invalid candidate list")
    end
    if not ids or radius then
        p.step=assert(math.tointeger(radius),"Invalid discovery radius")
        assert(p.step>=0,"Invalid discovery radius")
        p.nearbyOnly=ids~=nil
    end
    local rows=require("SceneZOIStarter.PickerCandidates").collect(p.owner,ids,p.step)
    local payload=P.encode(J.encode(J.array(rows)))
    p.offered={}
    for _,row in ipairs(rows)do p.offered[row.id]=row.ghost and "ghost" or "available" end
    local time=assert(inzoi.getB2Manager("FB2TimeManager"))
    -- Cooperate with nested native windows. Never clear a reason already held
    -- by another window or change the player's selected game speed.
    local reason=assert(inzoi.EB1PauseReason.CoopSelect)
    assert(not time:IsContainsPauseReason(reason),"Native cooperation picker is open")
    current=p
    p.paused=reason
    time:SetGamePaused(true,reason)
    assert(time:IsContainsPauseReason(reason),"Picker pause unavailable")
    local size=24000
    for pos=1,#payload,size do
        send(p,"page",1+math.floor((pos-1)/size),math.ceil(#payload/size),payload:sub(pos,pos+size-1))
    end
end
-- A sofa can offer a second decision after the picker pause has ended.
-- A recheck only reads the current roster. It never owns a picker or pause.
local function finish(p,selection)
    possessed(p.viewer)
    local manager=inzoi.getB2Manager("FB2EntityManager")
    local status
    if p.step then
        local roster=require("SceneZOIStarter.DebugRoster")
        local scope=p.nearbyOnly and roster.proximity or roster.scope
        status=scope(p.owner,manager,p.step)
    end
    local groups,seen={},{}
    for id in selection:gmatch("[^+]+") do
        assert((p.recheck or p.offered[id]) and not seen[id] and id:match("^[1-9]%d*$"),
            "Unexpected picker participant")
        seen[id]=true
        local native=inzoi.FB1EntityId();native.Value=tonumber(id)
        local person=manager:FindCharacter(native)
        local reason
        if not person or not person:IsSpawned() then
            reason="participant_not_found"
        elseif status then
            local state=status(person)
            if state=="ghost" or (p.offered and p.offered[id]=="ghost") then reason="participant_ghost"
            elseif not state then reason="participant_unavailable" end
        end
        if reason then
            if not p.recheck then release() end
            send(p,"unavailable",reason,id)
            return
        end
        local group=person:GetZoiGroupId().Value
        groups[#groups+1]=group==inzoi.FB1ZoiGroupId().Value and "none" or tostring(group)
    end
    assert(#groups>0,"Empty participant selection")
    -- Observe the viewer's current action once, before releasing the picker pause.
    -- An unavailable diagnostic must never affect the selection or cancel an action.
    local bag,queue
    if p.step and not p.nearbyOnly and seen[p.viewer] then
        local ok,b,q=pcall(function()
            if not p.owner:IsPlayingInteraction() then return "idle","none" end
            local interaction=p.owner:GetComponent(inzoi.EB2ComponentType.Interaction)
            return tostring(interaction:GetCurrentInteractionBagId()),tostring(interaction:GetCurrentInteractionQueueId())
        end)
        bag=ok and #b<=96 and b:match("^[%w_.:+%-]+$") or "unknown"
        queue=ok and #q<=96 and q:match("^[%w_.:+%-]+$") or "none"
    end
    if not p.recheck then release() end
    send(p,p.recheck and "rechecked" or "confirmed",selection,table.concat(groups,"+"),bag,queue)
end
function M.message(owner,f)
    local id=P.id(owner:GetEntityId())
    local p=current
    local ok,err=pcall(function()
        if f[2]=="recheck" then
            p={owner=owner,entity=owner:GetEntityId(),viewer=id,token=f[1],recheck=true}
            p.step=assert(math.tointeger(f[4]))
            assert(p.step>=0,"Invalid discovery radius")
            finish(p,f[3])
        elseif f[2]=="browse" then
            p={owner=owner,entity=owner:GetEntityId(),viewer=id,token=f[1],beat=os.time()}
            begin(p,f[3],f[4])
        elseif p and p.viewer==id and p.token==f[1] then
            if f[2]=="keep" then p.beat=os.time()
            elseif f[2]=="dismiss" then release();send(p,"dismissed")
            elseif f[2]=="finish" then finish(p,f[3]) end
        end
    end)
    if not ok then
        if current==p then M.clear() end
        send(p,"picker_error",P.encode(tostring(err)))
    end
end
return M
