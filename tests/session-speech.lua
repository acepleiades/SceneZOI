package.path="modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;"..package.path
local speech=require("SceneZOI.Speech")
local control=require("SceneZOI.AddonControl")
local sessions=require("SceneZOI.Sessions")
local route=require("SceneZOI.SimulationRoute")
local protocol=require("SceneZOI.Protocol")
local tasks=require("SceneZOI.Tasks")
local sent={}
route.send=function(_,_,p) sent[#sent+1]=protocol.unpack(p) end
tasks.key=function(_,_,id) return id=="progress" and id end
local actor={GetEntityId=function() return {Value=1} end}
local actors={["1"]=actor,["2"]={},["3"]={}}
local s={token="session.1",revision=1,node={id="base"},tasks={},participants={{id="1",actor=actor},{id="2"}}}
sessions.add(s)
sessions.focus(s)
local function req(op,key,owner,args)
    args=args or {}; args.key=key; args.session_id=s.token
    return speech.request(s,{operation=op,arguments=args},owner,owner=="creator",actors)
end
local function line(who,to,row)
    return {speaker_id=who,target_id=to,row=row,seconds=5}
end
local function queue(key,owner,priority,lines,holds)
    return req("queue_speech",key,owner,{revision=1,priority=priority,lines=lines,hold_tasks=holds,
        expires_in=30,handoff_seconds=holds and 3 or nil})
end
local function tick(dt,scale) speech.tick(s,dt,scale or 1,actors) end
local function ack()
    local f=sent[#sent]; assert(f[4]=="show")
    speech.ack(actor,protocol.pack(f[1],f[2],f[3],"ok"))
    return f[7]
end
local function phase(k,owner) return req("get_speech",k,owner).state end
local function held() local rate,hold=control.task(s,"1","progress"); return hold and rate==0 end
local holds={{participant_id="1",task_id="progress"}}
control.register("decision",{"presentation","tasks"})
control.register("filler",{"presentation"})
local a=line("1","2","First")
local b=line("2","1","Second")
local witness=line("3","1","Witness")
queue("filler","filler",10,{a})
queue("reaction","creator",50,{witness,b})
local decision=queue("choice","decision",100,{a,b},holds)
assert(held() and #sent==0)
assert(decision.ticket==queue("choice","decision",100,{a,b},holds).ticket)
tick(.01); assert(ack()=="First")
tick(40,0); assert(#sent==1 and held())
tick(5); assert(sent[#sent][4]=="clear" and held())
tick(.32); assert(#sent==2)
tick(.01); assert(ack()=="Second")
tick(5); assert(phase("choice","decision")=="handoff" and held())
assert(not pcall(speech.require_handoff,s,"creator","choice"))
speech.require_handoff(s,"decision","choice")
req("finish_speech","choice","decision")
assert(not held() and not pcall(speech.require_handoff,s,"decision","choice"))
tick(.7); assert(ack()=="Witness")
tick(5); tick(.7); assert(ack()=="Second"); tick(5)
tick(.7); assert(ack()=="First")
queue("new","decision",100,{b},holds)
tick(2); assert(phase("filler","filler")=="speaking")
tick(2.6); assert(phase("filler","filler")=="cancelled" and held())
tick(.7); assert(ack()=="Second")
speech.cancel(s,"decision","lease_expired"); assert(not held())
queue("gone","decision",100,{a},holds); sessions.focus(nil); tick(0)
assert(phase("gone","decision")=="queued" and held())
tick(.7); assert(ack()=="First" and held() and not sessions.focused())
sessions.focus(s); tick(1); assert(phase("gone","decision")=="speaking")
sessions.focus(nil); tick(4); assert(phase("gone","decision")=="handoff" and held())
tick(3.1); assert(phase("gone","decision")=="expired" and not held())
sessions.focus(s)
queue("handoff","decision",100,{a},holds); tick(.7); ack(); tick(5); tick(3.1)
assert(not held() and phase("handoff","decision")=="expired")
queue("noack","decision",100,{b},holds); tick(.7); tick(2.1)
assert(phase("noack","decision")=="failed" and not held())
assert(not pcall(queue,"invalid","filler",100,{a},holds))
-- Switching focus must leave both the old and new session queues alone.
local other={token="session.2",revision=1,node={id="other"},participants={{id="3",actor=actors["3"]}}}
sessions.add(other)
sessions.focus(other)
queue("background","creator",10,{a,b})
tick(1); assert(ack()=="First" and sessions.focused()==other)
sessions.focus(s); tick(5); sessions.focus(nil); tick(.7); assert(ack()=="Second")
tick(5); assert(phase("background","creator")=="finished")
queue("leaving","decision",100,{a},holds)
s.preparing=true; tick(0); assert(phase("leaving","decision")=="cancelled" and not held())
print("Session speech priority, native acknowledgements, ordered speakers, task holds, pause, interruption and handoff passed.")
