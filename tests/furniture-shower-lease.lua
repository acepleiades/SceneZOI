package.path='modkit/SceneZOI_93C44199/workspace/lua/B2/?.lua;'..package.path
local P,J=require('SceneZOI.Protocol'),require('SceneZOI.Json')
local function state(name)
 return {ComponentName=name,SlotName=name,Blocked=false,SlotOccupyingReasons={},OccupyingEntityId={Value=0}}
end
local spray,door,audio=state('Spray'),state('ModdedFXEntry'),state('Audio')
local s={SlotStateInfos={spray,door,audio},GetOwnerEntityId=function()return {Value=50}end}
local occupied,callbacks=false,0
local o={ObjectTableId='ModdedBooth',GetComponent=function()return s end,IsInUse=function()return occupied end,
 GetEntityId=s.GetOwnerEntityId,GetObjectTableRow=function()return {FilterCategory='ShowerBooth',ObjectCategory='None'}end,
 HasObjectTag=function()return false end}
local owner={GetEntityId=function()return {Value=1}end}
local other={GetEntityId=function()return {Value=2}end}
local last
inzoi={FB1EntityId=function()return {}end,FB2TargetSlotParam=function()return {}end,
 EB2ComponentType={Slot=14},EB1SlotType={Interaction=1},EB1SlotOccupyingReason={None=0,Restricted=8},
 getB2Manager=function()return {FindGameObject=function()return o end}end,
 message={send_to_client=function(_,_,p)last=P.unpack(p)end}}
function s:FindSlotStateInfoBySlotParam(kind,param)
 assert(kind==1)
 if param.ComponentName==door.ComponentName then return door end
end
function s:TryOccupySlot(kind,param)
 callbacks=callbacks+1
 assert(kind==1 and param.ComponentName==door.ComponentName and param.SlotName==door.SlotName,'Only use the native entrance')
 assert(param.OccupyEntityId.Value==1 and param.OccupyingReason==8 and not param.bCheckCanMove)
 door.OccupyingEntityId=param.OccupyEntityId;door.SlotOccupyingReasons={8}
 return true
end
function s:RemoveOccupyingReasonByEntityId(person,reason)
 assert(reason==8)
 if door.OccupyingEntityId.Value==person.Value and door.SlotOccupyingReasons[1]==reason then
  door.OccupyingEntityId={Value=0};door.SlotOccupyingReasons={}
 end
end
local M=require('SceneZOI.FurnitureLease')
M.hooks=true
local profile={schema_version=1,id='scenezoi.shower.native.50',kind='shower.booth',objects={'ModdedBooth'},surface_height_cm=5.08}
local function send(token,action,who)
 last=nil
 M.message(who or owner,P.pack(token,'50',action,P.encode(J.encode(profile)),'none'))
 return assert(last)[3]
end
occupied=true
assert(send('busy','acquire')=='busy'and callbacks==0)
occupied=false
door.Blocked=true;assert(send('blocked','acquire')=='busy'and callbacks==0);door.Blocked=false
assert(send('first','acquire')=='held'and callbacks==1 and M.blocked(s))
assert(send('first','heartbeat')=='held'and send('second','acquire',other)=='busy')
assert(send('status','look')=='busy'and callbacks==1)
assert(send('first','release')=='released'and not M.blocked(s)and door.OccupyingEntityId.Value==0)
assert(send('status','look')=='free')
assert(send('second','acquire')=='held')
door.OccupyingEntityId={Value=2};door.SlotOccupyingReasons={1}
assert(send('second','heartbeat')=='missing'and last[4]=='native_shower_owner_changed')
assert(not M.blocked(s)and door.OccupyingEntityId.Value==2 and door.SlotOccupyingReasons[1]==1,'Preserve a foreign occupant')
door.OccupyingEntityId={Value=0};door.SlotOccupyingReasons={}
assert(send('third','acquire')=='held')
o.GetObjectTableRow=function()return {FilterCategory='Bath'}end
assert(send('third','heartbeat')=='missing'and last[4]=='native_shower_layout_changed'and not M.blocked(s))
assert(not pcall(send,'fourth','acquire')and callbacks==3,'Recheck native category before acquisition')
print('Whole-booth leases passed for native slot type, exclusive use, owner changes, model changes and release.')
