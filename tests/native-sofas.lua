package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path
local J=require('SceneZOI.Json');local V=require('SceneZOI.DataValidation')
local now,queries=100,0;os.time=function()return now end
local function native_array(rows)
 rows.Num=function(self)return rawlen(self)end
 return setmetatable(rows,{__len=function()error('Native TArray has no Lua length operator')end})
end
local function transform(x,y)return {Translation={X=x or 0,Y=y or 0,Z=0},Rotation={X=0,Y=0,Z=0,W=1}}end
local slots={}
local function add(name,x,tags,kind,age)
 slots[#slots+1]={ComponentName=name,SlotName=name,ParentComponentName='Mesh',ParentSlotName='None',ParentSocketName='None',
  RelativeTransform=transform(x,70),SlotComponentData={SlotType=kind or 1,InteractionSlot={BodyAge=age or 0,EnableOnlyInteractionTags=tags}}}
end
add('arbitraryA',45,{'Sit'});add('arbitraryB',-45,{'Sit'});add('passoutA',45,{'Sit_PassOut'})
add('prop',0,{},2);add('standingChild',0,{'Baby_Stand'},1,2)
local actor={ObjectDataTableId='ModAddedModel',RuntimeSlotInfos=native_array(slots)}
function actor:GetTransform()return transform()end
function actor:K2_GetComponentsByClass()return {{GetName=function()return'Mesh'end,K2_GetComponentToWorld=function()return transform()end}}end
inzoi={EB1SlotType={Interaction=1},EB1BodyAgeType={Default=0,Adult=1},cli={execute=function(command)
 queries=queries+1;assert(command=='data.table_get alias=Object row="ModAddedModel"')
 return true,'',J.encode({objectTags={'Object_Sofa'}})
end}}
UE={USceneComponent={StaticClass=function()return 1 end},UKismetMathLibrary={
 InvertTransform=function(t)return t end,ComposeTransforms=function(a)return a end}}
local log={};package.loaded['SceneZOI.Diagnostics']={record=function(_,fields)log[#log+1]=fields end}
local M=require('SceneZOI.NativeSofas')
assert(M.is_sofa({objectTags={'Object_Sofa'}})and M.is_sofa({filterCategory='Sofa'}))
assert(not M.is_sofa({displayName='Sofa',objectTags={'Seat'},filterCategory='Chair'}),'Translated names never classify furniture')
local p=assert(M.profile('90',actor));assert(#p.sitting_spots==2 and #p.seat_pairs==1)
assert(queries==1 and #log==1)
for _=1,100 do assert(M.profile('90',actor)==p)end
assert(queries==1 and #log==1,'Picker polling reuses metadata/layout without per-frame CLI calls or logs')
now=103;assert(M.profile('90',actor)and queries==1,'A layout refresh reuses the cached object row')
assert(M.peek('90',actor))
local count=0;local original=M.profile;M.profile=function()count=count+1 end
M.begin_scan({{id='1',actor=actor},{id='2',actor=actor},{id='3',actor=actor},{id='4',actor=actor},{id='5',actor=actor}})
M.tick();assert(count<=2 and count>0,'A city scan is bounded per render tick');M.tick();M.tick();assert(count==5)
now=114;M.tick();assert(M.scan_due(),'An empty queue must not postpone future discovery forever')
M.cache['1']={actor=actor,model=actor.ObjectDataTableId,slot_count=actor.RuntimeSlotInfos:Num(),background_retry=300}
count=0;M.begin_scan({{id='1',actor=actor}});M.tick()
assert(count==0,'Unchanged non-sofas use a cheap native-count check during background scans')
M.cache['1'].slot_count=-1;M.begin_scan({{id='1',actor=actor}});M.tick()
assert(count==1,'Native slot initialization/rebuild invalidates a negative discovery cache')
M.profile=original
M.prune({});assert(not next(M.cache)and not next(M.models)and not next(M.reported),'Unload drops object wrappers and model caches')
print('Native sofa discovery passed: semantic tags/category, native-array iteration, posture filtering, cached reads, bounded background work and unload cleanup.')

-- The booth's only Interaction marker is an entrance with no activity tags.
-- Two DLC booths have no model-specific object tags, only the filter category.
local rows={
 DlcOnly={filterCategory='ShowerBooth',objectCategory='None',objectTags={'Shower_Check'},objectSoundNotifyId='CustomSound'},
 CustomSound={soundNotifyMap={Use='/Custom/Water.Water',open='/Custom/Door.Door'}},
 Custom={objectTags={'ShowerBooth'}},
 Bathtub={displayName='Shower Booth',filterCategory='Bathtub',objectTags={'Shower_Check'}},
 Other={objectCategory='ShowerBooth'}
}
local reads={}
inzoi.EB1SlotType.Fx=3
inzoi.cli.execute=function(cmd)
 local model=assert(cmd:match('row="([^"]+)"'))
 reads[model]=(reads[model]or 0)+1
 return true,'',J.encode(assert(rows[model]))
end
local function fixture(model)
 local entrance={SlotComponentData={SlotType=1,InteractionSlot={BodyAge=0,EnableOnlyInteractionTags={}}},ComponentName='ArbitraryDoor',SlotName='Access'}
 local water={SlotComponentData={SlotType=3},ComponentName='ArbitrarySpray',SlotName='Water'}
 return {ObjectDataTableId=model,RuntimeSlotInfos=native_array({entrance,water})}
end
local dlc,other=fixture('DlcOnly'),fixture('Other')
M.begin_scan({{id='92',actor=dlc}});M.tick()
local shower=assert(M.peek('92',dlc))
assert(shower.kind=='shower.booth'and shower.id=='scenezoi.shower.native.92'and shower.surface_height_cm==5.08)
assert(shower.sitting_spots==nil and shower.offset_cm==nil and not shower.yaw_degrees)
assert(log[#log].profile_source=='native_shower_booth'and log[#log].code=='automatic_shower_booth')
for i=1,50 do assert(M.profile('92',dlc)==shower)end
assert(reads.DlcOnly==1 and M.profile('93',other).kind=='shower.booth')
assert(not reads.CustomSound and not M.use_sound(other),'Discovery and silent booths need no sound lookup')
assert(M.use_sound(dlc)=='/Custom/Water.Water'and reads.CustomSound==1 and reads.DlcOnly==1)
assert(not M.profile('94',fixture('Bathtub')),'Names and broad shower activity tags do not classify a booth')
local custom=fixture('Custom')
custom.RuntimeSlotInfos[2]=nil
M.begin_scan({{id='95',actor=custom}});M.tick()
assert(not reads.Custom,'No per-model CLI reads on background scans of ordinary props without FX')
assert(M.profile('95',custom).kind=='shower.booth'and reads.Custom==1,'Direct requests can recognize custom booths without stock FX slots')
local no_entry=fixture('Other')
no_entry.RuntimeSlotInfos[1]=no_entry.RuntimeSlotInfos[2]
assert(not M.profile('96',no_entry),'An FX slot alone cannot reserve a booth')
M.prune({});assert(not next(M.cache)and not next(M.models)and not next(M.reported))
print('Native shower discovery passed for category-only, tagged, custom, missing and unrelated fixtures.')
