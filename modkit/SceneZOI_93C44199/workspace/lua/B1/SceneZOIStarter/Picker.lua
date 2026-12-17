-- One draft in the controls view. The game owns any relationship profile opened above it.
local P=require("SceneZOI.Protocol")
local J=require("SceneZOI.Json")
local Rules=require("SceneZOIStarter.PickerRules")
local Route=require("SceneZOI.SimulationRoute")
local Profile=require("SceneZOIStarter.PickerProfile")
local Presentation=require("SceneZOIStarter.PickerPresentation")
local M={}
local channel="SceneZOIStarter.Select"

local function send(p,kind,data)
    Route.send(p.actor,channel,P.pack(p.token,kind,data))
end
local function save(p,key,data)
    p.cfg("uimod.cfg_save","picker_"..key,data)
end
local function action(p)
    local f=P.unpack(p.cfg("uimod.cfg_load","picker_action"))
    if f and f[1]==p.token then return f end
end
local function status(p,kind)
    save(p,"state",P.pack(p.token,kind,p.profileSeq,p.profileFailed and "failed" or nil))
    p.profileAck=p.profileSeq
end
-- Read the same setting as Basic. Use its stock two cells if the asset is absent.
local function discoveryRadius()
    local ok,value=pcall(function()
        return UE.UObject.Load("/Game/Data/DataAsset/DA_ZoiGroup.DA_ZoiGroup").GroupCandidateRadiusStep
    end)
    if ok and type(value)=="number" and value>=0 and math.tointeger(value) then return math.tointeger(value) end
    return 2
end
function M.begin(p,cfg)
    p.cfg=cfg
    p.viewer=P.id(p.actor:GetEntityId())
    p.pages={}
    local filter=p.options.debug and "debug" or P.encode(J.encode(p.options.candidate_ids))
    local radius=(p.options.debug or p.options.nearby) and discoveryRadius() or nil
    p.browse=P.pack(p.token,"browse",filter,radius)
    p.stage="loading"
    p.started=os.time()
    Route.send(p.actor,channel,p.browse)
end
function M.recheck(p,cfg)
    -- Continue with the exact confirmed order. The player may have spent
    -- several game minutes choosing adjacent seats since the original check.
    p.cfg,p.result,p.groups,p.released=cfg,nil,nil,false
    p.stage,p.finishing,p.recheck="finishing",os.time(),true
    p.browse=P.pack(p.token,"recheck",table.concat(p.answer.participants,"+"),discoveryRadius())
    Route.send(p.actor,channel,p.browse)
end
function M.close(p)
    if not p.cfg then return end
    Route.discard(channel,p.browse)
    if p.recheck then p.cfg=nil;return end
    if not p.released then pcall(send,p,"dismiss") end
    pcall(status,p,"closed")
    pcall(save,p,"view","none")
    pcall(save,p,"portrait","none")
    p.cfg=nil
end

function M.reply(p,f)
    if f[2]=="picker_error" then p.failure=P.decode(f[3]) or "Picker unavailable"
    elseif f[2]=="page" and p.stage=="loading" then
        local i,n=tonumber(f[3]),tonumber(f[4])
        if not i or not n or i<1 or n>96 or i>n or (p.count and p.count~=n) then
            p.failure="Invalid picker page"
            return
        end
        p.count=n
        p.pages[i]=f[5]
    elseif f[2]=="unavailable" and p.stage=="finishing" and p.answer then
        p.selected_ids=p.answer.participants
        if f[3]=="participant_not_found" then p.unloaded_ids={f[4]} end
        p.denial=f[3]
        p.released=true
    elseif f[2]==(p.recheck and "rechecked" or "confirmed") and p.stage=="finishing" and p.answer and f[3]==table.concat(p.answer.participants,"+") then
        p.interaction_bag_id,p.queue_id=f[5],f[6]
        p.groups={}
        for group in (f[4] or ""):gmatch("[^+]+") do p.groups[#p.groups+1]=group end
        p.released=true
    elseif f[2]=="dismissed" and p.stage=="finishing" and not p.answer then p.released=true end
end
local function show(p,actors)
    if not p.count then return end
    for i=1,p.count do if not p.pages[i] then return end end
    local rows=J.decode(P.decode(table.concat(p.pages)))
    p.pages=nil
    p.rules,p.denial=Rules.prepare(p.options,p.viewer,rows,actors)
    if not p.rules then
        -- Release the selection pause before the caller displays its empty-list notice.
        p.stage,p.finishing="finishing",os.time()
        send(p,"dismiss")
        return
    end
    local model=p.rules.model
    model.token=p.token
    model.profiles=Profile.available()
    Presentation.labels(model.people)
    save(p,"view",P.pack(p.token,"view",P.encode(J.encode(model))))
    status(p,"open")
    p.hidden=false
    p.stage="visible"
    p.lastUi=os.time()
    p.images={}
end
local function portrait(p,actors,id)
    if not id or not p.rules.present[id] or p.images[id] or not actors[id] then return end
    p.images[id]=true
    local ok,image=pcall(Presentation.portrait,actors[id])
    local data=ok and type(image)=="string" and image or nil
    -- A single transient slot. No images in history or the save journal.
    save(p,"portrait",P.pack(p.token,id,data and P.encode(data) or "none"))
end
local function suspended()
    local ok,_,raw=inzoi.cli.execute("ui.get_blocking")
    if not ok or not raw then return false end
    local parsed,state=pcall(J.decode,raw)
    if not parsed or type(state)~="table" then return false end
    local blocked=state.input_block_ui_type=="GameMenu"
    if state.input_block_ui_type=="RelationshipProfile" then return true,true end
    for _,reason in ipairs(state.pause_reasons or {})do
        if reason=="RelationshipProfile" then return true,true end
        if reason=="GameMenu" or reason=="SaveLoadPopup" then blocked=true end
    end
    return blocked
end
function M.tick(p,dt,actors)
    if p.failure then error(p.failure)end
    if require("SceneZOI.Controller").controlled_id(actors)~=p.viewer or actors[p.viewer]~=p.actor then
        return {outcome="cancelled"}
    end
    local now=os.time()
    if p.released then
        if p.denial then return {outcome="unavailable",code=p.denial} end
        if p.answer then
            assert(#p.groups==#p.answer.participants,"Missing membership check")
            if not p.options.debug then
                for _,id in ipairs(p.answer.participants)do assert(actors[id],"participant_not_found")end
            end
        end
        return p.answer or {outcome="cancelled"}
    end
    if p.stage=="finishing" then
        assert(now-p.finishing<8,"Picker release timed out")
        return
    end
    if p.stage=="loading" then
        assert(now-p.started<10,"Picker discovery timed out")
        show(p,actors)
        if p.stage~="visible" then return end
    end
    if now~=p.lastKeep then send(p,"keep");p.lastKeep=now end
    p.poll=(p.poll or 0)-dt
    if p.poll>0 and dt>0 then return end
    p.poll=.12
    local f=action(p)
    local hidden=Profile.update(p,actors,f,now,suspended())
    if hidden~=p.hidden or p.profileSeq~=p.profileAck then
        status(p,hidden and "hidden" or "open")
        p.hidden=hidden
    end
    if f and f[2]=="live" then
        if p.beat~=f[3] then p.beat=f[3];p.lastUi=now end
        if not hidden then portrait(p,actors,f[4]) end
    elseif f and (f[2]=="confirm" or f[2]=="cancel") then
        if f[2]=="confirm" then
            local ids={}
            for id in (f[3] or ""):gmatch("[^+]+") do ids[#ids+1]=id end
            if p.options.debug then
                for _,id in ipairs(ids) do
                    if p.rules.model.disabled[id] or not p.rules.present[id] then
                        p.selected_ids=ids
                        p.denial=p.rules.model.disabled[id] and "participant_ghost" or "participant_unavailable"
                        return {outcome="unavailable"}
                    end
                end
            end
            p.answer=Rules.confirm(p.rules,ids)
        end
        p.stage="finishing";p.finishing=now
        status(p,"closed")
        send(p,p.answer and "finish" or "dismiss",p.answer and table.concat(p.answer.participants,"+"))
        return
    end
    assert(now-p.lastUi<10,"Picker UI stopped responding")
end
return M
