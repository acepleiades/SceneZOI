package.path="modkit/SceneZOI_93C44199/workspace/lua/B2/?.lua;"..package.path
local P=require("SceneZOI.Protocol")
local Picker=require("SceneZOIStarter.Picker")
local viewer,now="1",100
os.time=function()return now end
local reasons={[17]=true}
local clock={}
function clock:IsContainsPauseReason(key)return reasons[key] or false end
function clock:SetGamePaused(flag,key)assert(key==36);reasons[key]=flag end
local missing,blocked
local function person(n)
    return {GetEntityId=function()return {Value=n}end,IsSpawned=function()return missing~=n end,
            GetZoiGroupId=function()return {Value=n==2 and 7 or 0}end}
end
local owner=person(1)
local msg
inzoi={EB1PauseReason={CoopSelect=36},FB1EntityId=function()return {}end,FB1ZoiGroupId=function()return {Value=0}end,
    cli={execute=function()return true,"",'{"entity_id":'..viewer..'}'end},
    getB2Manager=function(name)
        if name=="FB2TimeManager" then return clock end
        assert(name=="FB2EntityManager","Picker touched another system: "..name)
        return {FindCharacter=function(_,e)return person(e.Value)end}
    end,
    message={send_to_client=function(_,kind,data)
        assert(kind=="SceneZOIStarter.Selection")
        msg=P.unpack(data)
    end}}
package.loaded['SceneZOIStarter.PickerCandidates']={collect=function(_,ids)
    if ids and #ids==0 then return {} end
    return {{id="1"},{id="2"},{id="3"}}
end}
package.loaded["SceneZOIStarter.DebugRoster"]={scope=function(_,_,step)
    assert(step==2)
    return function(p)
        if p:GetEntityId().Value==2 then return blocked end
        return "available"
    end
end}
blocked="available"
local function request(...)Picker.message(owner,{...})end
package.loaded["SceneZOIStarter.DebugRoster"].proximity=function(_,_,step)
    assert(step==3)
    return function(p) return p:GetEntityId().Value==1 or blocked end
end
local ids=P.encode('["1","2"]')
request("geo","browse",ids,"3")
request("geo","finish","1+2")
assert(msg[2]=="confirmed" and not reasons[36])
blocked=nil
request("moved-away","browse",ids,"3")
request("moved-away","finish","1+2")
assert(msg[2]=="unavailable" and msg[3]=="participant_unavailable" and not reasons[36])
request("all","browse",ids)
request("all","finish","1+2")
assert(msg[2]=="confirmed" and not reasons[36], "A plain roster ignores proximity")
blocked="available"
inzoi.EB2ComponentType={Interaction=1}
function owner:IsPlayingInteraction()return true end
function owner:GetComponent(kind)
    assert(kind==1 and reasons[36])
    return {GetCurrentInteractionBagId=function()return "test_advice" end,GetCurrentInteractionQueueId=function()return 12 end}
end
request("busy","browse","debug","2")
request("busy","finish","1+2")
assert(msg[2]=="confirmed" and msg[5]=="test_advice" and msg[6]=="12" and not reasons[36])
function owner:GetComponent()error("native action unavailable")end
request("unknown","browse","debug","2")
request("unknown","finish","1+2")
assert(msg[2]=="confirmed" and msg[5]=="unknown" and not reasons[36])
request("a","browse","debug","2")
assert(msg[2]=="page" and reasons[36] and reasons[17])
request("stale","dismiss");assert(reasons[36])
request("a","finish","2+3")
assert(msg[2]=="confirmed" and msg[3]=="2+3" and msg[4]=="7+none" and not reasons[36] and reasons[17])
request("b","browse",P.encode("[]"))
assert(msg[2]=="page" and P.decode(msg[5])=="[]")
request("b","finish","2")
assert(msg[2]=="picker_error" and not reasons[36])
for i,reason in ipairs({"participant_unavailable","participant_ghost","participant_not_found"}) do
    local token="gone"..i
    request(token,"browse","debug","2")
    assert(msg[2]=="page" and reasons[36])
    blocked=({[2]="ghost",[3]="available"})[i]
    missing=i==3 and 2 or nil
    request(token,"finish","1+2")
    assert(msg[2]=="unavailable" and msg[3]==reason and msg[4]=="2")
    assert(not reasons[36] and reasons[17])
    missing=nil
end
reasons[36]=true
request("seats","recheck","1+2","2")
assert(msg[2]=="rechecked" and msg[4]=="none+7" and reasons[36])
blocked=nil
request("moved","recheck","1+2","2")
assert(msg[2]=="unavailable" and msg[3]=="participant_unavailable" and reasons[36])
request("c","browse","debug","2")
assert(msg[2]=="picker_error" and reasons[36],"Never steal another pause")
reasons[36]=false;request("d","browse","debug","2")
now=now+8;request("d","keep");now=now+8;Picker.tick()
assert(reasons[36]);now=now+3;Picker.tick()
assert(not reasons[36] and reasons[17])
request("e","browse","debug","2");viewer="3";request("e","finish","1")
assert(msg[2]=="picker_error" and not reasons[36])
print("Picker simulation passed: isolated pause ownership, expiry, viewer loss, no group writes and exact selection.")
