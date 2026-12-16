-- Opening a native child must never open its selector or edit a group.
package.path="modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;"..package.path
local profile=require("SceneZOIStarter.PickerProfile")
local calls,opened,editing=0,false,false
local selector={
    IsVisible=function()return editing end,
    OnClickZoiProfileButton=function(_,from,to)
        assert(from.Value==1 and to.Value==2)
        calls=calls+1
    end
}
local window={IsVisible=function()return opened end}
local cache={[154]=selector,[141]=window}
local ui={CachedWindowMap={Find=function(_,id)return cache[id] end}}
local system={ManagerMap={Find=function(_,kind)assert(kind==5);return ui end}}
inzoi={UB1System={Get=function()return system end},EB1ManagerType={UI=5},
       EB1UIType={CoopRelationshipSelectZoi=154,RelationshipProfile=141}}
local function actor(n)return {GetEntityId=function()return {Value=n}end}end
local actors={["1"]=actor(1),["2"]=actor(2),["3"]=actor(3)}
local p={viewer="1",actor=actors["1"],rules={model={profiles=true},present={["1"]=true,["2"]=true}}}
local function request(seq,id)return {"token","profile",tostring(seq),id}end
assert(profile.available())
local f=request(1,"2")
assert(profile.update(p,actors,f,0,false))
assert(profile.update(p,actors,f,1,false))
assert(calls==1,"Repeat delivery during native load must not reopen")
opened=true
assert(profile.update(p,actors,nil,2,true,true))
assert(profile.update(p,actors,nil,20,false),"Visible child still owns input")
opened=false
assert(not profile.update(p,actors,f,21,false))
assert(calls==1 and not p.profileFailed)
for i,id in ipairs({"1","3","999"})do
    assert(not profile.update(p,actors,request(i+1,id),21,false))
    assert(p.profileFailed)
end
assert(calls==1,"Only an offered target other than the viewer is valid")
assert(profile.update(p,actors,request(5,"2"),22,false))
assert(not profile.update(p,actors,nil,28,false) and p.profileFailed)
editing=true
assert(not profile.available() and not profile.update(p,actors,request(6,"2"),29,false))
editing=false
actors["2"]=nil
assert(not profile.update(p,actors,request(7,"2"),30,false))
cache[154]=nil
assert(not profile.available())
assert(calls==2)
print("Picker profiles passed: native callback, pending and visible child, stale IDs, retry, timeout and missing widget.")
