local root=TEST_ROOT or 'modkit/SceneZOI_93C44199/workspace/lua/'
package.path=root..'B1/?.lua;'..package.path
local V=require('SceneZOI.DataValidation')
local events={}
package.loaded['SceneZOI.Diagnostics']={record=function(name,fields)
 events[#events+1]={name=name,fields=V.copy(fields)}
end}
local J=require('SceneZOI.Json')
local f=assert(io.open('packs/scenezoi/profiles/male_crotch.json','rb'))
local profile=J.decode(f:read('*a'));f:close()
local stock=profile.patch_mesh
local stock_body='/Game/Characters/AvatarParts/Body/Male/Mesh/SKM_Male_Base.SKM_Male_Base'
local source_path='/NaturalSkin_B5AE5C0D/Mesh/SKM_Male_Base_NS.SKM_Male_Base_NS'
local fitted=assert(profile.patch_mesh_overrides[source_path])
local blend='/SceneZOI_93C44199/Compatibility/ZoiBitsMaleSectionBlend.ZoiBitsMaleSectionBlend'
local blend_v5='/SceneZOI_93C44199/Compatibility/ZoiBitsMaleSectionBlendV5.ZoiBitsMaleSectionBlendV5'
local v5_class='/NaturalSkin_B5AE5C0D/Anim/ABP_ZBGenital.ABP_ZBGenital_C'
local skin='/SceneZOI_93C44199/Compatibility/ZoiBitsMaleSectionBlendSkin.ZoiBitsMaleSectionBlendSkin'
local base_color='BaseColor MAIN'
local custom=V.copy(profile);custom.id='example.custom_region'
require('SceneZOI.Profiles').set({body={[profile.id]=profile,[custom.id]=custom},material={},rules={}})
local names={}
for i=1,32 do names[i]='shader_body_shader'..i end
local function asset(name)
 local a={GetName=function()return name end}
 a.Materials={ToTable=function()
  local rows={};for i,n in ipairs(names)do rows[i]={MaterialSlotName=n}end;return rows
 end}
 return a
end
local native,zoibits=asset('SKM_Male_Base'),asset('SKM_Male_Base_NS')
local assets={[stock]={},[stock_body]=native,[fitted]={},[source_path]=zoibits}
local loads,load_errors={},{}
local dynamic_class={}
UE={UObject={Load=function(path)
 loads[path]=(loads[path]or 0)+1
 if load_errors[path]then error('injected load failure')end
 return assets[path]
end},
 FTransform=function()return {}end,USkeletalMeshComponent={StaticClass=function()return {}end},
 UMaterialInstanceDynamic={StaticClass=function()return dynamic_class end},
 FVector=function(x,y,z)return {X=x,Y=y,Z=z}end,
 UKismetMathLibrary={TransformLocation=function(t)return t end}}
local Body=require('SceneZOI.BodyRegion')
local Clothing=require('SceneZOI.ClothingCoverage')
local Host=require('SceneZOI.Subsystems')
local sections={16,17,18,24}
local created,destroyed=0,0
local function mesh(a,initial)
 local m={asset=a,materials={},visibility={},writes={}}
 for slot=0,31 do
  m.materials[slot]={slot=slot}
  m.visibility[slot]={}
  for lod=0,3 do m.visibility[slot][lod]=not(initial and initial[slot]and initial[slot][lod]==false)end
 end
 m.original=V.copy(m.visibility)
 function m:GetSkeletalMeshAsset()return self.asset end
 function m:GetNumMaterials()return 32 end
 function m:GetNumLODs()return 4 end
 function m:GetMaterial(slot)return self.materials[slot]end
 function m:GetMaterialIndex(name)for i,n in ipairs(names)do if name==n then return i-1 end end;return -1 end
 function m:GetMorphTarget(name)assert(name=='Body_Muscle');return .21 end
 function m:IsMaterialSectionShown(slot,lod)return self.visibility[slot][lod]end
 function m:ShowMaterialSection(slot,section,shown,lod)
  assert(slot==section)
  if self.fail_restore==slot and shown then self.fail_restore=nil;error('retry section restore')end
  self.visibility[slot][lod]=shown
  self.writes[#self.writes+1]={asset=self.asset,section=slot,lod=lod,shown=shown}
 end
 function m:GetSocketTransform()return {X=0,Y=0,Z=0}end
 return m
end
local function fixture(a,scene_id,profile_id,initial)
 local actor={Mesh=mesh(a,initial)}
 local garments={}
 local setting={Body={bUseMeshMerge=false},FinalBody={bUseMeshMerge=false,
  OverrideMesh='None',BodyData={BodyMesh=source_path,bMergeBodyMesh=true}},
  FinalStyle={Outfit={Garments={ToTable=function()return garments end}}}}
 actor.AppearanceComponent={AppearanceSetting=setting}
 function actor.AppearanceComponent:RefreshAll()self.refreshes=(self.refreshes or 0)+1 end
 function actor:AddComponentByClass()
  created=created+1
  local p={materials={},visibility={},writes={},lods=actor.patch_lods or 4}
  function p:SetHiddenInGame(value)self.hidden,self.bHiddenInGame=value,value end
  function p:SetCollisionEnabled(value)assert(value==0)end
  function p:SetGenerateOverlapEvents(value)assert(not value)end
  function p:SetSimulatePhysics(value)assert(not value)end
  function p:SetSkeletalMeshAsset(value)self.asset=value end
  function p:GetMaterialIndex(name)for i,n in ipairs(names)do if name==n then return i-1 end end;return -1 end
  function p:K2_AttachToComponent(parent,socket)self.parent=parent;assert(socket=='None');return true end
  function p:K2_SetRelativeTransform()end
  function p:SetLeaderPoseComponent(parent)
   if actor.fail_leader then actor.fail_leader=nil;error('injected pose-sharing failure')end
   assert(parent==self.parent)
  end
  function p:AddTickPrerequisiteComponent(parent)assert(parent==self.parent)end
  function p:SetMaterial(slot,value)self.materials[slot]=value end
  function p:GetMaterial(slot)return self.materials[slot]end
  function p:CreateDynamicMaterialInstance(slot,parent,name)
   assert(slot==17 and parent==actor.cap_expected_parent and name=='SceneZOI_SectionBlendSkin',
    'The replacement must create its own material from the real native parent')
   if actor.cap_mode=='create_fail'then return nil end
   actor.cap_creates=(actor.cap_creates or 0)+1
   local cap={textures={},scalars={},vectors={},copies=0}
   function cap:K2_CopyMaterialInstanceParameters(source,quick)
    assert(quick==true)
    if actor.cap_mode=='copy_fail'then error('injected parameter-copy failure')end
    self.copies=self.copies+1
    for k,v in pairs(source.textures)do self.textures[k]=v end
    for k,v in pairs(source.scalars)do self.scalars[k]=v end
    for k,v in pairs(source.vectors)do self.vectors[k]=V.copy(v)end
   end
   function cap:SetTextureParameterValue(name,value)
    assert(name==base_color and value==assets[skin])
    if actor.cap_mode~='bind_ignored'then self.textures[name]=value end
   end
   function cap:K2_GetTextureParameterValue(name)return self.textures[name]end
   self.materials[slot]=cap
   return cap
  end
  function p:GetNumMaterials()return 32 end
  function p:GetNumLODs()return self.lods end
  function p:IsMaterialSectionShown(slot,lod)return self.visibility[lod..':'..slot]end
  function p:ShowMaterialSection(slot,section,shown,lod)
   assert(slot==section);self.visibility[lod..':'..slot]=shown
   self.writes[#self.writes+1]={section=slot,lod=lod,shown=shown}
  end
  function p:SetMorphTarget(name,value)assert(name=='Body_Muscle'and value==.21);self.morph=value end
  function p:PrestreamTextures()end
  function p:GetNumBones()return 365 end
  function p:GetSocketTransform()return {X=0,Y=0,Z=0}end
  function p:K2_DestroyComponent(owner)
   assert(owner==actor)
   if self.fail_destroy_once then self.fail_destroy_once=nil;error('retry patch destruction')end
   assert(not self.destroyed,'A patch must be destroyed exactly once')
   self.destroyed=true;destroyed=destroyed+1
  end
  if actor.cap_mode=='method'then p.CreateDynamicMaterialInstance=nil end
  return p
 end
 local owner={id='person',role='lead',actor=actor}
 local s={node={id=scene_id or 'example.scene',attachment_id='example.attachment',
  attachment={body_profile=profile_id or profile.id,participant='lead',mesh='/Example/Attachment.Attachment'}},
  coverage_owner=owner}
 local scene={token='test.scene',node=s.node,participants={owner},retained_subsystems={}}
 s.scene_session=scene
 local host=Host.new(scene,{})
 local item={owner_id=owner.id,context=s,engine={id='attachment'}}
 host.items={item};host.retained.coverage=item;scene.subsystems=host
 return actor,s,scene,owner,garments,setting
end
local function prepare(a,s)
 for _=1,8 do if Body.prepare(s,a)then return end end
 error('Body preparation did not settle')
end
local function ready(s)
 for _=1,8 do if Body.ready(s)then return end end
 error('Body patch readiness did not settle')
end
local function original(m)
 for slot=0,31 do for lod=0,3 do
  assert(m:IsMaterialSectionShown(slot,lod)==m.original[slot][lod],
   'Cleanup lost the source section/LOD baseline: '..slot..'/'..lod)
 end end
end
local function replaced(a,s,selected,mask,cap)
 local p=s.body_region.patch
 local _,clothing_flags=Body.covered(a,profile.id)
 for slot=0,31 do for lod=0,3 do
  local replace=selected[slot]==true and(slot==17 or lod<3)
  local covered=((mask or 0)&(1<<slot))~=0
  local clothed=(clothing_flags&(1<<slot))~=0
  local shown=replace and not covered and(slot==17 or a.Mesh.original[slot][lod])
  assert(p.visibility[lod..':'..slot]==shown,'Incorrect replacement section/LOD visibility: '..slot..'/'..lod)
  assert(a.Mesh:IsMaterialSectionShown(slot,lod)==(not replace and not clothed and a.Mesh.original[slot][lod]),
   'Replacement masking changed an unrelated source section: '..slot..'/'..lod)
  if replace then assert(p:GetMaterial(slot)==(slot==17 and cap or a.Mesh:GetMaterial(slot)),
   'Replacement lost the section-specific source material')end
 end end
end
local anchor={[17]=true}
local expanded={[16]=true,[17]=true,[18]=true,[24]=true}

-- An optional asset missing from an older installation retains the existing fit.
local a,s=fixture(zoibits)
prepare(a,s);ready(s)
assert(s.body_region.patch.asset==assets[fitted],'A missing optional blend asset must preserve the existing fitted patch')
replaced(a,s,anchor);Body.restore(s);original(a.Mesh)

-- A fresh runtime sees the optional asset. Any pack can explicitly select the
-- framework profile; the compatibility choice must not depend on scene owner.
assets[blend]={};package.loaded['SceneZOI.BodyRegion']=nil;Body=require('SceneZOI.BodyRegion')
for _,scene_id in ipairs({'scenezoi.example','hzoi.example','velvetzoi.example','independent.example'})do
 a,s=fixture(zoibits,scene_id,nil,{[18]={[1]=false},[24]={[2]=false}})
 prepare(a,s);ready(s)
 assert(s.body_region.patch.asset==assets[blend],'Explicit framework-profile users must share the exact-body blend')
 replaced(a,s,expanded)
 local load_count=loads[blend]
 local visibility_writes=#s.body_region.patch.writes
 for _=1,8 do assert(Body.prepare(s,a));Body.guard(s);assert(Body.ready(s))end
 assert(loads[blend]==load_count,'Stable coverage must not reload the optional mesh each update')
 assert(#s.body_region.patch.writes==visibility_writes,'Stable coverage must not repeatedly rewrite native section visibility')
 assert(s.body_region.patch.morph==.21,'Expanded coverage must keep the authored body morph')
 Body.restore(s);original(a.Mesh)
end

-- The source's distant LOD has noninterchangeable duplicate skin weights.
-- Keep its surrounding regions native; the neutral cap alone replaces LOD3.
a,s=fixture(zoibits,nil,nil,{[16]={[3]=false},[24]={[3]=false}})
prepare(a,s);ready(s);replaced(a,s,expanded)
local distant_patch=s.body_region.patch
for _,section in ipairs({16,18,24})do
 for lod=0,2 do assert(not a.Mesh:IsMaterialSectionShown(section,lod))end
 assert(a.Mesh:IsMaterialSectionShown(section,3)==a.Mesh.original[section][3])
 assert(not distant_patch:IsMaterialSectionShown(section,3))
end
assert(not a.Mesh:IsMaterialSectionShown(17,3)and distant_patch:IsMaterialSectionShown(17,3),
 'The central cap must remain active at the distant LOD')
a.Mesh.visibility[18][3]=false;a.Mesh.original[18][3]=false
a.Mesh.visibility[24][3]=true;a.Mesh.original[24][3]=true
for _,section in ipairs({16,18,24})do distant_patch:ShowMaterialSection(section,section,true,3)end
Body.guard(s);replaced(a,s,expanded)
assert(not a.Mesh:IsMaterialSectionShown(18,3)and a.Mesh:IsMaterialSectionShown(24,3),
 'An active guard must not own distant surrounding-region visibility')
Body.restore(s);original(a.Mesh)
for _,write in ipairs(a.Mesh.writes)do
 assert(write.section==17 or write.lod<3,'Coverage must never write distant surrounding-region masks, including during cleanup')
end

-- Stock, unlisted lookalikes and separately authored profiles stay single-region.
for _,case in ipairs({{native,profile.id,stock},{asset('SKM_Male_Base_NS'),profile.id,stock},{zoibits,custom.id,fitted}})do
 a,s=fixture(case[1],nil,case[2]);prepare(a,s);ready(s)
 assert(s.body_region.patch.asset==assets[case[3]])
 replaced(a,s,anchor);Body.restore(s);original(a.Mesh)
end

-- The exact stock body can provide its own surface when its patch is missing.
local saved_stock=assets[stock]
assets[stock]=nil
local stock_actor,stock_session,_,stock_owner,stock_garments=fixture(native,nil,nil,{[17]={[1]=false}})
local before_created=created
prepare(stock_actor,stock_session);ready(stock_session)
local stock_region=stock_session.body_region
assert(stock_region.native_surface and stock_region.mesh==stock_actor.Mesh and not stock_region.patch)
assert(created==before_created and #stock_actor.Mesh.writes==0)
local event=events[#events]
assert(event.name=='body_patch_native_fallback'and event.fields.body_mesh==stock_body and event.fields.patch_mesh==stock)
local stock_count,event_count=loads[stock],#events
for _=1,8 do
 assert(Body.prepare(stock_session,stock_actor)and Body.ready(stock_session))
 assert(Body.guard(stock_session,true)==false)
end
assert(loads[stock]==stock_count and #events==event_count,'Native coverage must stay settled on the same rendered body')
stock_garments.Bottom={BodyFlags=1<<17}
Body.begin_outfit(stock_session,stock_owner,{piece={kind='garment',key='Bottom',asset='Pants'},enabled='1'})
assert(Body.guard(stock_session,true)==true and #stock_actor.Mesh.writes==0)
stock_garments.Bottom=nil;Body.enter(stock_session)
assert(Body.guard(stock_session,true)==false)
original(stock_actor.Mesh)

-- A rebuild is conservatively hidden until it is checked again, and the asset
-- name alone must never allow an unpatched attachment on a replacement body.
stock_actor.Mesh=mesh(native)
local guarded,guard_reason=Body.guard(stock_session,true)
assert(guarded and guard_reason=='native_body_changed'and not Body.ready(stock_session))
prepare(stock_actor,stock_session);ready(stock_session)
assert(stock_session.body_region.mesh==stock_actor.Mesh and loads[stock]==stock_count+1)
stock_actor.Mesh.asset=asset('SKM_Male_Base')
guarded,guard_reason=Body.guard(stock_session,true)
assert(guarded and guard_reason=='native_body_changed')
local skip
for _=1,8 do
 local prepared,reason=Body.prepare(stock_session,stock_actor)
 assert(not prepared)
 if reason then skip=reason;break end
end
assert(skip=='coverage_unavailable'and not stock_session.body_region and #stock_actor.Mesh.writes==0)
assert(events[#events].name=='body_patch_unavailable')

-- Falling back after a fitted body was visible releases the old region masks
-- and the component without applying new masks to the stock surface.
a,s=fixture(zoibits,nil,nil,{[18]={[1]=false}});prepare(a,s);ready(s)
local replaced_mesh,replaced_patch=a.Mesh,s.body_region.patch
a.Mesh=mesh(native)
Body.guard(s);prepare(a,s);ready(s)
assert(replaced_patch.destroyed and s.body_region.native_surface and #a.Mesh.writes==0)
original(replaced_mesh);original(a.Mesh)
Body.restore(s);assert(#a.Mesh.writes==0)
assets[stock]=saved_stock

-- An already-active patch follows the same actual underwear as the native
-- clothing guard, even when the garment has no BodyFlags for the crotch.
inzoi={cli={execute=function(cmd)
 local id=J.decode(assert(cmd:match(' row=(.+)$')))
 assert(id=='CoveringUnderwear')
 return true,'',J.encode({coveringRegions=J.array({'BottomShort'}),mesh='/Native/Underwear.Underwear'})
end}}
for _,source in ipairs({native,zoibits})do
 local actor,session,_,owner,garments=fixture(source)
 prepare(actor,session);ready(session)
 local body=session.body_region
 local covering={GarmentId='Underwear',MeshId='CoveringUnderwear',BodyFlags=0}
 owner.original_outfit_metadata={InnerUnder={asset=covering.GarmentId,mesh_id=covering.MeshId,flags=0}}
 local piece={kind='garment',key='InnerUnder',asset=covering.GarmentId}
 local function assert_cap_hidden(hidden)
  if not body.regions then
   assert(body.patch.bHiddenInGame==hidden)
   return
  end
  for lod=0,3 do assert(body.patch:IsMaterialSectionShown(17,lod)==not hidden)end
  for _,section in ipairs({16,18,24})do
   for lod=0,2 do assert(body.patch:IsMaterialSectionShown(section,lod))end
  end
 end
 assert_cap_hidden(false)
 Body.begin_outfit(session,owner,{piece=piece,enabled='1'})
 assert_cap_hidden(true)
 garments.InnerUnder=covering
 Body.enter(session);assert(Body.guard(session,true)==true);assert_cap_hidden(true)
 Body.begin_outfit(session,owner,{piece=piece,enabled='0'})
 assert_cap_hidden(true)
 garments.InnerUnder=nil
 Body.enter(session);assert(Body.guard(session,true)==false);assert_cap_hidden(false)
 Body.restore(session);original(actor.Mesh)
end

-- Clothing and attachment ownership must exchange every section's baseline,
-- rather than remembering only the original crotch section.
local scene,owner,garments,setting
a,s,scene,owner,garments,setting=fixture(zoibits,nil,nil,{[18]={[1]=false},[24]={[2]=false}})
prepare(a,s);ready(s)
local view=scene.subsystems:body_visibility(owner,a.Mesh,zoibits)
for _,section in ipairs(sections)do for lod=0,3 do
 if section==17 or lod<3 then
  assert(view[section][lod]==a.Mesh.original[section][lod],'Clothing cannot recover the full replacement baseline')
 else assert(view[section][lod]==nil,'Coverage must not claim ownership of distant surrounding-region masks')end
end end
view[16][0]=false
assert(scene.subsystems:body_visibility(owner,a.Mesh,zoibits)[16][0],'Baseline inspection must return copies')
assert(not scene.subsystems:body_visibility({id='other'},a.Mesh,zoibits))
owner.original_outfit_metadata={Top={asset='example.shirt',flags=1<<16}}
local change={piece={kind='garment',key='Top',asset='example.shirt'},enabled='1'}
Body.begin_outfit(s,owner,change);Body.guard(s)
replaced(a,s,expanded,1<<16)
Body.enter(s);replaced(a,s,expanded)
garments.Top={BodyFlags=1<<16}
assert(Clothing.guard(scene))
change.enabled='0';Body.begin_outfit(s,owner,change);Body.guard(s)
replaced(a,s,expanded,1<<16)
garments.Top=nil;assert(Clothing.guard(scene));Body.enter(s);Body.guard(s);replaced(a,s,expanded)
Body.begin_outfit(s,owner,{piece={kind='garment',key='Unknown',asset='unknown'},enabled='1'})
for _,section in ipairs(sections)do for lod=0,3 do
 assert(not s.body_region.patch.visibility[lod..':'..section],
  'Unknown clothing metadata must not expose any surrounding skin during the handoff')
end end
Body.enter(s);replaced(a,s,expanded)
garments.Top={BodyFlags=1<<16};garments.Bottom={BodyFlags=1<<24}
assert(Clothing.guard(scene));Body.guard(s)
replaced(a,s,expanded,(1<<16)|(1<<24))
garments.Top=nil;assert(Clothing.guard(scene));Body.guard(s)
replaced(a,s,expanded,1<<24)
garments.Bottom=nil;assert(Clothing.guard(scene));Body.guard(s)
replaced(a,s,expanded)
garments.Full={BodyFlags=0xffffffff};assert(Clothing.guard(scene));Body.guard(s)
assert(not Body.covered(a,profile.id),'The native all-regions exception must preserve the anchor')
local p=s.body_region.patch
for _,section in ipairs(sections)do for lod=0,3 do
 assert(p.visibility[lod..':'..section]==(section==17),'The full-outfit exception must not expose surrounding regions')
end end
garments.Full=nil;assert(Clothing.guard(scene));Body.guard(s)
replaced(a,s,expanded)
garments.Top={BodyFlags=1<<16};garments.Bottom={BodyFlags=1<<24}
assert(Clothing.guard(scene));Body.guard(s);Body.restore(s)
for _,section in ipairs({16,24})do for lod=0,3 do assert(not a.Mesh:IsMaterialSectionShown(section,lod))end end
assert(a.Mesh:IsMaterialSectionShown(18,0)and not a.Mesh:IsMaterialSectionShown(18,1),
 'Releasing coverage must retain unrelated native hidden masks')
Clothing.restore(scene);original(a.Mesh)

-- Garments may already own the source mask before the attachment prepares.
a,s,scene,owner,garments=fixture(zoibits,nil,nil,{[18]={[1]=false}})
garments.Top={BodyFlags=(1<<16)|(1<<24)};assert(Clothing.guard(scene))
prepare(a,s);ready(s);Body.guard(s)
replaced(a,s,expanded,(1<<16)|(1<<24))
Body.restore(s);Clothing.restore(scene);original(a.Mesh)

-- All replacement regions must wait for their actual material, including a
-- late appearance MID update after the patch first became visible.
a,s=fixture(zoibits);a.Mesh.materials[16]=nil
prepare(a,s)
assert(not Body.ready(s)and a.Mesh:IsMaterialSectionShown(17,0),
 'A missing surrounding-region material must not commit partial coverage')
a.Mesh.materials[16]={slot=16};ready(s)
local replacement_material={slot=24,generation=2};a.Mesh.materials[24]=replacement_material
Body.guard(s);ready(s)
assert(s.body_region.patch:GetMaterial(24)==replacement_material,'Late section material updates must reach the visible patch')
Body.restore(s);original(a.Mesh)

-- Mesh rebuilds can enter and leave the exact compatibility path. Every old
-- component keeps its own masks until release, with no multi-region leak.
a,s=fixture(zoibits,nil,nil,{[18]={[1]=false}});prepare(a,s);ready(s)
local old_mesh,old_patch=a.Mesh,s.body_region.patch
a.Mesh=mesh(native);Body.guard(s);prepare(a,s);ready(s)
assert(old_patch.destroyed and s.body_region.patch.asset==assets[stock]);replaced(a,s,anchor)
local stock_mesh,stock_patch=a.Mesh,s.body_region.patch
a.Mesh=mesh(zoibits);Body.guard(s);prepare(a,s);ready(s)
assert(stock_patch.destroyed and s.body_region.patch.asset==assets[blend]);replaced(a,s,expanded)
Body.restore(s);original(a.Mesh);original(old_mesh);original(stock_mesh)

-- If neither compatible fit can be loaded after a rebuild, retire the coverage
-- and restore every source mask, even when native cleanup needs a retry.
a,s=fixture(zoibits,nil,nil,{[18]={[1]=false}});prepare(a,s);ready(s)
old_mesh,old_patch=a.Mesh,s.body_region.patch
local saved_blend,saved_fitted=assets[blend],assets[fitted]
assets[blend],assets[fitted]=nil,nil
a.Mesh=mesh(zoibits,{[24]={[2]=false}})
Body.guard(s)
old_mesh.fail_restore=18
local before_events,stock_loads=#events,loads[stock]
assert(not pcall(prepare,a,s),'Injected section restoration failure must stay retryable')
assert(s.body_region and old_patch.destroyed and #events==before_events+1)
local prepared,reason=Body.prepare(s,a)
assert(not prepared and reason=='coverage_unavailable'and not s.body_region)
assert(#events==before_events+1 and loads[stock]==stock_loads)
assert(events[#events].name=='body_patch_unavailable'and events[#events].fields.patch_mesh==fitted)
original(a.Mesh);original(old_mesh)
assets[blend],assets[fitted]=saved_blend,saved_fitted

-- Reusing a component for a different asset must never replay the previous
-- asset's extra-section baseline onto its replacement.
a,s=fixture(zoibits);prepare(a,s);ready(s)
old_patch=s.body_region.patch;a.Mesh.asset=native
for slot=0,31 do for lod=0,3 do a.Mesh.visibility[slot][lod]=true end end
Body.guard(s);prepare(a,s);ready(s)
assert(old_patch.destroyed and s.body_region.patch.asset==assets[stock]);replaced(a,s,anchor)
local write_count=#a.Mesh.writes;Body.restore(s);original(a.Mesh)
for i=write_count+1,#a.Mesh.writes do
 assert(a.Mesh.writes[i].section==17,'Retired multi-region masks crossed an asset change')
end

-- Failure still owns partial construction and every mask needed for cleanup.
a,s=fixture(zoibits);a.patch_lods=2
assert(not pcall(prepare,a,s),'A patch missing source LODs must fail before hiding unmatched source geometry')
original(a.Mesh);Body.restore(s);original(a.Mesh)
a,s=fixture(zoibits)
a.Mesh.GetMaterialIndex=function(_,name)return name==names[17]and 3 or 17 end
assert(not pcall(prepare,a,s)and s.body_region.patch,'A wrong named-slot layout must fail before hiding the body')
original(a.Mesh);Body.restore(s);original(a.Mesh)
a,s=fixture(zoibits,nil,nil,{[16]={[0]=false},[18]={[1]=false}})
prepare(a,s);assert(s.body_region.patch.hidden and not s.body_region.coverage_committed)
Body.restore(s);original(a.Mesh)
a,s=fixture(zoibits);a.fail_leader=true
assert(not pcall(prepare,a,s)and s.body_region.patch)
Body.restore(s);original(a.Mesh)
a,s=fixture(zoibits);prepare(a,s);ready(s)
s.body_region.patch.fail_destroy_once=true
assert(not pcall(Body.restore,s)and s.body_region)
for _,section in ipairs(sections)do assert(not a.Mesh:IsMaterialSectionShown(section,0))end
Body.restore(s);original(a.Mesh)
a,s=fixture(zoibits);prepare(a,s);ready(s);a.Mesh.fail_restore=18
assert(not pcall(Body.restore,s)and s.body_region,'A section restoration failure must retain retry state')
Body.restore(s);original(a.Mesh)

-- The optional cap atlas belongs to a patch-owned material. Shared body MIDs
-- retain every texture, tint, roughness and normal parameter without mutation.
local atlas={kind='cap_atlas'}
local function skin_material(binding)
 local m={Parent={},textures={[base_color]=binding and {}or nil,DetailNormal={},RoughnessSpecular={}},
  scalars={roughness=.46,normal_strength=.8},vectors={skin_tint={.8,.6,.4,1}},writes=0}
 function m:IsA(kind)assert(kind==dynamic_class);return true end
 function m:K2_GetTextureParameterValue(name)return self.textures[name]end
 function m:SetTextureParameterValue()self.writes=self.writes+1;error('Shared native material was edited')end
 function m:K2_CopyMaterialInstanceParameters()self.writes=self.writes+1;error('Shared native material was edited')end
 return m
end
assets[skin]=atlas
a,s=fixture(zoibits)
local source=skin_material(true);a.Mesh.materials[17]=source;a.cap_expected_parent=source.Parent
local original_albedo=source.textures[base_color]
prepare(a,s);ready(s)
local cap=assert(s.body_region.cap)
assert(cap~=source and cap.textures[base_color]==atlas and source.textures[base_color]==original_albedo)
assert(cap.textures.DetailNormal==source.textures.DetailNormal and cap.textures.RoughnessSpecular==source.textures.RoughnessSpecular)
assert(cap.scalars.roughness==.46 and cap.scalars.normal_strength==.8 and cap.vectors.skin_tint[2]==.6)
assert(cap.vectors.skin_tint~=source.vectors.skin_tint and source.writes==0)
replaced(a,s,expanded,nil,cap)
local copy_count,load_count=cap.copies,loads[skin]
for _=1,8 do Body.guard(s);assert(Body.ready(s))end
assert(cap.copies==copy_count and loads[skin]==load_count,'A stable cap must not copy uniform parameters or load the atlas every update')
source.scalars.roughness=.62;source.vectors.skin_tint[2]=.72
assert(Body.prepare(s,a));ready(s)
assert(s.body_region.cap==cap and a.cap_creates==1 and cap.scalars.roughness==.62 and cap.vectors.skin_tint[2]==.72,
 'Appearance preparation must refresh the owned material without cloning a replacement each time')
assert(cap.textures[base_color]==atlas and source.writes==0)
local next_source=skin_material(true);next_source.scalars.roughness=.31
a.Mesh.materials[17]=next_source;a.cap_expected_parent=next_source.Parent
ready(s)
local next_cap=assert(s.body_region.cap)
assert(next_cap~=cap and next_cap~=next_source and next_cap.scalars.roughness==.31 and a.cap_creates==2)
assert(next_cap.textures[base_color]==atlas and source.writes==0 and next_source.writes==0)
replaced(a,s,expanded,nil,next_cap);Body.restore(s);original(a.Mesh)

-- Any missing optional resource, method, binding or native failure falls back
-- to the source skin, with the normal body coverage lifecycle still available.
for _,failure in ipairs({'atlas','atlas_load_error','binding','parent','method','source_method','create_fail','copy_fail','bind_ignored'})do
 assets[skin]=failure~='atlas'and atlas or nil
 load_errors[skin]=failure=='atlas_load_error'
 a,s=fixture(zoibits);source=skin_material(failure~='binding')
 if failure=='parent'then source.Parent=nil end
 if failure=='source_method'then source.K2_GetTextureParameterValue=nil end
 a.Mesh.materials[17]=source;a.cap_expected_parent=source.Parent;a.cap_mode=failure
 prepare(a,s);ready(s)
 assert(not s.body_region.cap and source.writes==0,'Optional cap setup must fail safely: '..failure)
 if failure=='atlas'or failure=='atlas_load_error'then
  local report=events[#events]
  assert(report.name=='attachment_coverage_ready'and report.fields.cap_detail=='atlas_unavailable')
  assert(report.fields.cap_skin=='native')
 end
 replaced(a,s,expanded);Body.restore(s);original(a.Mesh)
end
assets[skin]=atlas
a,s=fixture(zoibits);source=skin_material(true)
a.Mesh.materials[17]=source;a.cap_expected_parent=source.Parent
prepare(a,s);ready(s);assert(s.body_region.cap)
a.cap_mode='copy_fail';assert(Body.prepare(s,a));ready(s)
assert(not s.body_region.cap and s.body_region.patch:GetMaterial(17)==source and source.writes==0,
 'A later uniform-copy failure must release the cap material and preserve the source skin')
Body.restore(s);original(a.Mesh)
assets[skin]=nil
-- v4 and v5 mount an identically named mesh. Each simulated launch has a
-- fresh class cache. Neither stock nor unrelated profiles should probe it.
do
 local marker=asset('ABP_ZBGenital_C')
 local probes=0
 UE.UClass={Load=function(path)
  probes=probes+1
  return assets[path]
 end}
 local function reload()
  package.loaded['SceneZOI.BodyRegion']=nil
  Body=require('SceneZOI.BodyRegion')
  probes=0
 end
 assets[blend_v5],assets[skin]={},atlas
 reload()
 assert(Body.load(profile.id,zoibits)==assets[blend])
 assert(Body.load(profile.id,zoibits)==assets[blend]and probes==1 and not loads[blend_v5],
  'Older installations probe once and retain their fit even with both patches packaged')
 for _,method in ipairs({'mesh_post_process','mounted_class'})do
  reload()
  zoibits.PostProcessAnimBlueprint=method=='mesh_post_process' and marker or nil
  assets[v5_class]=method=='mounted_class' and marker or nil
  assert(Body.load(profile.id,native)==assets[stock])
  assert(Body.load(profile.id,asset('SKM_Male_Base_NS'))==assets[stock])
  assert(Body.load(custom.id,zoibits)==assets[fitted] and probes==0)
  local old_wide,old_single,old_stock=loads[blend],loads[fitted],loads[stock]
  a,s=fixture(zoibits)
  source=skin_material(true)
  a.Mesh.materials[17]=source;a.cap_expected_parent=source.Parent
  prepare(a,s)
  local selected=events[#events]
  assert(selected.name=='body_patch_selected' and selected.fields.fit_detection==method
   and selected.fields.selection=='body_mesh_section_blend_v5' and selected.fields.patch_mesh==blend_v5)
  ready(s)
  assert(s.body_region.patch.asset==assets[blend_v5] and s.body_region.cap.textures[base_color]==atlas)
  replaced(a,s,expanded,nil,s.body_region.cap)
  Body.restore(s);original(a.Mesh)

  -- Never hide native sections or try a differently shaped patch if the
  -- selected v5 resource fails to load. Report the exact missing asset.
  load_errors[blend_v5]=true
  a,s=fixture(zoibits)
  local count,attempts=created,loads[blend_v5]
  for _=1,3 do assert(not Body.prepare(s,a))end
  local ok,why=Body.prepare(s,a)
  assert(not ok and why=='coverage_unavailable' and not s.body_region and count==created)
  assert(events[#events].name=='body_patch_unavailable' and events[#events].fields.patch_mesh==blend_v5)
  original(a.Mesh)
  assert(loads[blend_v5]==attempts+1 and loads[blend]==old_wide and loads[fitted]==old_single and loads[stock]==old_stock)
  assert(probes==(method=='mounted_class' and 1 or 0),'Resolve the v5 marker at most once per runtime')
  load_errors[blend_v5]=nil
 end
end
assert(created==destroyed,'Multi-region coverage leaked a patch component')
print('Multi-region coverage passed: optional fit/atlas, exact framework/body routing, stock/custom fallback, per-section clothing/LODs, owned material copies, layered ownership, rebuilds and retryable cleanup.')
