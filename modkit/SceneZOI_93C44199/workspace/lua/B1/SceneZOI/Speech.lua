-- One turn at a time in the focused session. Each exchange owns its task layer.
local V = require("SceneZOI.DataValidation")
local Control = require("SceneZOI.AddonControl")
local Tasks = require("SceneZOI.Tasks")
local Events = require("SceneZOI.Events")
local Protocol = require("SceneZOI.Protocol")
local Route = require("SceneZOI.SimulationRoute")
local Sessions = require("SceneZOI.Sessions")
local M = {}
local serial = 0
local GAP, ACK_TIMEOUT = 0.325, 2

local function state(s)
    s.speech = s.speech or {time=0, waiting={}, tickets={}, history={}, ready=0}
    return s.speech
end

local function status(t)
    return {ticket=t.ticket, key=t.key, state=t.state, line_index=t.delivered or 0, reason=t.reason}
end

local function announce(s,t,phase,reason)
    t.state,t.reason = phase,reason
    local event = status(t)
    event.id,event.node_id,event.revision = s.token,t.node,t.revision
    Events.emit("speech_changed",event,nil,nil,t.owner)
end

local function send(s,t,verb)
    local line=t.lines[t.index]
    local packet=Protocol.pack(s.token,t.ticket,t.index,verb,line.speaker_id,line.target_id,line.row)
    if verb=="show" then t.packet=packet end
    Route.send(t.carrier,"SceneZOI.Speech",packet)
end

local function clear(s,t)
    if not t.packet then return end
    Route.discard("SceneZOI.Speech",t.packet)
    t.packet=nil
    pcall(send,s,t,"clear")
end

local function finish(s,t,phase,reason)
    local q=s.speech
    if q.active==t then
        clear(s,t)
        q.active=nil
        q.ready=q.time+GAP
    end
    for i,row in ipairs(q.waiting) do
        if row==t then table.remove(q.waiting,i); break end
    end
    Control.release_layer(s,t.ticket)
    announce(s,t,phase,reason)
    q.history[#q.history+1]=t
    if #q.history>64 then
        local old=table.remove(q.history,1)
        q.tickets[old.owner.."|"..old.key]=nil
    end
end

local function duration(line)
    if line.seconds then return V.number(line.seconds,3,30) end
    if line.text_table or line.text_key then
        V.name(line.text_table); V.name(line.text_key)
        local ok,text=pcall(function()
            return tostring(UE.UKismetTextLibrary.TextFromStringTable(line.text_table,line.text_key))
        end)
        if ok and text~="" and text~="nil" and text~=line.text_key and not text:find("MISSING STRING TABLE",1,true) then
            local _,words=text:gsub("%S+","")
            local chars=utf8 and utf8.len(text) or #text
            return math.min(30,2.5+math.max(3,words/2.5,chars/15)) * 2/3
        end
    end
    return 7 * 2/3
end

local function roster(s)
    local members={}
    for _,p in ipairs(s.participants) do members[p.id]=true end
    return members
end

function M.request(s,req,owner,creator,actors)
    local args,op=req.arguments,req.operation
    V.id(args.key)
    local q=state(s)
    local identity=owner.."|"..args.key
    local t=q.tickets[identity]
    if op~="queue_speech" then
        V.fields(args,{"session_id","key"},{"session_id","key"})
        assert(t,"speech_not_found")
        if op=="cancel_speech" and (q.active==t or t.state=="queued") then finish(s,t,"cancelled","caller")
        elseif op=="finish_speech" and t.state=="handoff" then finish(s,t,"finished") end
        return status(t)
    end
    V.fields(args,{"session_id","revision","key","priority","lines","hold_tasks","expires_in","handoff_seconds"},
        {"session_id","revision","key","lines"})
    if t then return status(t) end
    if not creator then Control.authorize(s,owner,"presentation",false) end
    assert(s==Sessions.focused() and not s.stopping and not s.preparing,"session_not_ready")
    assert(args.revision==s.revision,"stale_revision")
    local priority=V.number(args.priority or 50,0,1000,true)
    local ttl=V.number(args.expires_in or (priority<=10 and 6 or 30),0.5,90)
    local handoff=V.number(args.handoff_seconds or 0,0,5)
    local members=roster(s)
    V.array(args.lines,12); assert(#args.lines>0,"Empty speech exchange")
    local lines={}
    for _,line in ipairs(args.lines) do
        V.fields(line,{"speaker_id","target_id","row","seconds","text_table","text_key"},{"speaker_id","row"})
        local speaker,target=line.speaker_id,line.target_id or line.speaker_id
        assert(type(speaker)=="string" and type(target)=="string" and actors[speaker] and actors[target]
            and (members[speaker] or members[target]),"speaker_unavailable")
        V.name(line.row); assert(line.row:match("^[%w_%.%-]+$"),"Invalid speech row")
        lines[#lines+1]={speaker_id=speaker,target_id=target,row=line.row,seconds=duration(line)}
    end
    local holds={}
    if args.hold_tasks then
        Control.authorize(s,owner,"tasks",creator)
        V.array(args.hold_tasks,64)
        for _,hold in ipairs(args.hold_tasks) do
            V.fields(hold,{"participant_id","task_id"},{"participant_id","task_id"})
            V.id(hold.task_id)
            assert(members[hold.participant_id],"participant_not_found")
            assert(s.tasks and Tasks.key(s.tasks,s.node,hold.task_id),"task_not_found")
            holds[hold.participant_id.."|"..hold.task_id]={rate_multiplier=0,completion_hold=true}
        end
    end
    if priority<=10 then
        for i=#q.waiting,1,-1 do
            local old=q.waiting[i]
            if old.owner==owner and old.priority<=10 then finish(s,old,"cancelled","superseded") end
        end
    end
    if #q.waiting>=32 then
        local last=q.waiting[#q.waiting]
        assert(priority>last.priority,"speech_queue_full")
        finish(s,last,"expired","higher_priority")
    end
    serial=serial+1
    t={ticket="speech."..serial,key=args.key,owner=owner,node=s.node.id,revision=s.revision,
        visit=s.addon_visit,stage=s.plan and s.plan.stage,priority=priority,serial=serial,
        lines=lines,expires=q.time+ttl,handoff=handoff,index=0,carrier=s.participants[1].actor}
    if next(holds) then Control.layer(s,t.ticket).tasks=holds end
    q.tickets[identity]=t
    q.waiting[#q.waiting+1]=t
    table.sort(q.waiting,function(a,b) if a.priority==b.priority then return a.serial<b.serial end return a.priority>b.priority end)
    announce(s,t,"queued")
    return status(t)
end

function M.require_handoff(s,owner,key)
    local active=s.speech and s.speech.active
    assert(active and active.owner==owner and active.key==key and active.state=="handoff","speech_handoff_expired")
end

function M.cancel(s,owner,reason)
    local q=s.speech
    if not q then return end
    for i=#q.waiting,1,-1 do
        if not owner or q.waiting[i].owner==owner then finish(s,q.waiting[i],"cancelled",reason) end
    end
    if q.active and (not owner or q.active.owner==owner) then finish(s,q.active,"cancelled",reason) end
end

function M.ack(owner,content)
    local f=Protocol.unpack(content)
    local s=f and Sessions.get(f[1])
    local q=s and s.speech
    local t=q and q.active
    if not t or t.state~="starting" or t.ticket~=f[2] or t.index~=tonumber(f[3])
        or Protocol.id(owner:GetEntityId())~=s.participants[1].id then return end
    if f[4]~="ok" then return finish(s,t,"failed","speaker_unavailable") end
    t.readable=q.time+math.min(t.lines[t.index].seconds,4.5)
    t.delivered=t.index
    t.deadline=q.time+t.lines[t.index].seconds
    announce(s,t,"speaking")
end

function M.tick(s,dt,scale,actors)
    local q=s.speech
    if not q or not (q.active or q.waiting[1]) then return end
    if s~=Sessions.focused() or s.stopping or (s.preparing and not s.appearance_refresh) then return M.cancel(s,nil,"context_changed") end
    if scale<=0 then return end
    q.time=q.time+dt
    local function stale(t)
        return t.visit~=s.addon_visit or t.node~=s.node.id or t.stage~=(s.plan and s.plan.stage)
    end
    for i=#q.waiting,1,-1 do
        local t=q.waiting[i]
        if stale(t) then finish(s,t,"cancelled","context_changed")
        elseif q.time>=t.expires then finish(s,t,"expired","queue_timeout") end
    end
    local t=q.active
    if t then
        if stale(t) then return finish(s,t,"cancelled","context_changed") end
        local line=t.lines[t.index]
        if line and (not actors[line.speaker_id] or not actors[line.target_id]) then return finish(s,t,"cancelled","speaker_unavailable") end
        if t.priority<=10 and t.state=="speaking" and q.time>=t.readable
            and q.waiting[1] and q.waiting[1].priority>t.priority then return finish(s,t,"cancelled","preempted") end
        if q.time<t.deadline then return end
        if t.state=="starting" then return finish(s,t,"failed","delivery_timeout") end
        if t.state=="handoff" then return finish(s,t,"expired","handoff_timeout") end
        if t.state=="speaking" then
            clear(s,t)
            if t.index==#t.lines then
                if t.handoff==0 then return finish(s,t,"finished") end
                t.deadline=q.time+t.handoff
                return announce(s,t,"handoff")
            end
            t.deadline=q.time+GAP
            return announce(s,t,"gap")
        end
        if t.priority<=10 and q.waiting[1] and q.waiting[1].priority>t.priority then
            return finish(s,t,"cancelled","preempted")
        end
    else
        if q.time<q.ready then return end
        t=table.remove(q.waiting,1)
        if not t then return end
        q.active=t
    end
    t.index=t.index+1
    t.deadline=q.time+ACK_TIMEOUT
    t.state="starting"
    if not pcall(send,s,t,"show") then finish(s,t,"failed","delivery_failed") end
end

return M
