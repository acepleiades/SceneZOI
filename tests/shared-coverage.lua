-- The neutral region adapter is available with only SceneZOI enabled.
package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path
local J=require('SceneZOI.Json')
local f=assert(io.open('packs/scenezoi/profiles/male_crotch.json','rb'))
local raw=f:read('*a');f:close();local profile=J.decode(raw)
assert(not raw:find('HZoi_660649D8',1,true))
local compiled=require('SceneZOI.ProfileData').compile({by_kind={body_profile={{owner='scenezoi',source='male_crotch',data=profile}}}})
assert(#compiled.warnings==0 and compiled.body['scenezoi.male_crotch'])
assert(not next(compiled.rules)and not next(compiled.material),
 'Providing neutral coverage must not add anatomy, material matching or automatic attachment rules')
require('SceneZOI.Profiles').set(compiled)
local stock='/SceneZOI_93C44199/Compatibility/StockCoveragePatch.StockCoveragePatch'
local fitted='/SceneZOI_93C44199/Compatibility/ZoiBitsMaleCoveragePatch.ZoiBitsMaleCoveragePatch'
assert(profile.patch_mesh==stock and profile.section==17 and profile.coverage_bit==17)
local path='/NaturalSkin_B5AE5C0D/Mesh/SKM_Male_Base_NS.SKM_Male_Base_NS'
assert(profile.patch_mesh_overrides[path]==fitted)
local native={GetName=function()return 'SKM_Male_Base'end}
local zoibits={GetName=function()return 'SKM_Male_Base_NS'end}
local assets={[stock]={},[fitted]={},[path]=zoibits}
UE={UObject={Load=function(p)assert(not p:find('HZoi_660649D8',1,true));return assets[p]end}}
local Body=require('SceneZOI.BodyRegion')
local a,selection=Body.load(profile.id,native);assert(a==assets[stock]and selection.reason=='default_unlisted_body')
local b,matched=Body.load(profile.id,zoibits);assert(b==assets[fitted]and matched.reason=='body_mesh_override')
assert(not compiled.body['hzoi.body_layout'],'No old profile alias is retained')
print('Shared coverage passed: framework-only registration, neutral assets, stock/ZoiBits selection and no automatic anatomy.')

-- The native garment mesh row describes coverage independently of BodyFlags.
local rows={
 M_InnUnder02_001={'BottomShort'},
 M_InnUnder04_001_CT001={'BottomShort'},
 Example_ModUnderwear={'BellyLower','Buttocks'},
 NS_TransUnder_M={},
 NS_TransUnderHair_M={},
}
local mesh_paths={
 M_InnUnder02_001='/Game/Characters/Costumes/Male/Under/Undie/Undie002/Mesh/SKM_M_Costume_Under_Undie002.SKM_M_Costume_Under_Undie002',
}
local queried={}
inzoi={cli={execute=function(command)
 local payload=assert(command:match('^data%.table_get alias=GarmentInnerUnderMesh row=(.+)$'))
 local mesh_id=J.decode(payload)
 queried[mesh_id]=true
 local regions=rows[mesh_id]
 if not regions then return false,'Unknown row' end
 return true,'',J.encode({coveringRegions=J.array(regions),mesh=mesh_paths[mesh_id]})
end}}
local adjacent=(1<<16)|(1<<18)
local garments={Top={GarmentId='shirt',BodyFlags=adjacent}}
function garments:ToTable()
 local resolved={}
 for slot,garment in pairs(self)do if type(garment)=='table'then resolved[slot]=garment end end
 return resolved
end
local actor={AppearanceComponent={AppearanceSetting={FinalStyle={Outfit={Garments=garments}}}}}
compiled.body['designer.region']={section=17,coverage_bit=17}
local real={GarmentId='M_InnUnder04_001',MeshId='M_InnUnder04_001_CT001',BodyFlags=0,CoveredFlags=1<<26}
local hair={GarmentId='NS_TransUnderHair_M',MeshId='NS_TransUnderHair_M',BodyFlags=0}
local owner={actor=actor,original_outfit_metadata={
 InnerUnder={asset=real.GarmentId,flags=0,mesh_id=real.MeshId},
 Bottom={asset='trousers',flags=1<<17,mesh_id='trousers_mesh'}}}
local function after(slot,asset,enabled)
 local piece={kind='garment',key=slot,asset=asset}
 return Body.after_outfit(owner,{piece=piece,enabled=enabled and '1' or '0'},profile.id)
end

-- The stock men's swim trunks use Full and a zero mask. This also
-- applies when a player toggles them during an unrelated scene.
local trunks='M_Swim002_001'
owner.original_outfit_metadata.Full={asset=trunks,flags=0,mesh_id=trunks}
assert(after('Full',trunks,true)==true)
garments.Full={GarmentId=trunks,BodyFlags=0}
assert(Body.attachment_covered(actor,profile.id) and not Body.covered(actor,profile.id))
assert(not Body.attachment_covered(actor,'designer.region'))
assert(after('Full',trunks,false)==false)
assert(after('Bottom','trousers',false)==true)
garments.Full=nil
local baseQuery,reads=inzoi.cli.execute,0
inzoi.cli.execute=function(cmd)
 if cmd:find('alias=GarmentBottom row="custom_suit"',1,true) then
  reads=reads+1
  return true,'',J.encode({subCategories={'Swimsuit'},outfitCategoryTags={'Summer','Swimwear'}})
 end
 return baseQuery(cmd)
end
garments.Bottom={GarmentId='custom_suit',BodyFlags=0}
for i=1,50 do assert(Body.attachment_covered(actor,profile.id)) end
assert(reads==1)
garments.Bottom=nil
garments.InnerTop={GarmentId='M_Swim001_001',BodyFlags=0}
assert(not Body.attachment_covered(actor,profile.id))
garments.InnerTop=nil
inzoi.cli.execute=baseQuery

garments.Bottom={GarmentId='trousers',BodyFlags=1<<17}
garments.InnerUnder=real
local hidden,flags=after('Bottom','trousers',false)
assert(hidden and flags==adjacent,'Removing trousers must preserve coverage from underwear left on')
garments.Bottom=nil
local native_hidden,native_flags=Body.covered(actor,profile.id)
assert(not native_hidden and native_flags==adjacent,'The native body mask must retain its original flags')
assert(Body.attachment_covered(actor,profile.id),'Visible underwear must conceal the male attachment')
assert(queried[real.MeshId] and not queried[real.GarmentId],'Coverage must use the rendered mesh row ID')
assert(not Body.attachment_covered(actor,'designer.region'),'Custom profiles must retain their declared mask policy')
garments.InnerUnder={MeshId='Example_ModUnderwear',BodyFlags=0}
assert(Body.attachment_covered(actor,profile.id),'Mod-added underwear should work through native coverage metadata')
garments.InnerUnder={GarmentId='NS_TransUnder_M',MeshId='NS_TransUnder_M',BodyFlags=0}
assert(not Body.attachment_covered(actor,profile.id),'Transparent normalization must leave the attachment eligible')
garments.InnerUnder=hair
assert(not Body.attachment_covered(actor,profile.id),'The replacement body hair entry is non-covering')
garments.Bottom={GarmentId='trousers',BodyFlags=1<<17}
assert(Body.attachment_covered(actor,profile.id),'Native coverage from overlying trousers must still conceal the attachment')
garments.Bottom=nil
hidden,flags=after('InnerUnder',real.GarmentId,true)
assert(hidden and flags==adjacent,'Restoring underwear must predict concealment before the resolved appearance changes')
assert(after('InnerUnder','unknown_underwear',true)==nil,'An unknown garment must retain the conservative handoff')
garments.InnerUnder=real
hidden,flags=after('InnerUnder',real.GarmentId,false)
assert(not hidden and flags==adjacent,'Removing underwear must predict exposure without modifying the original body flags')
assert(Body.attachment_covered(actor,profile.id),'The resolved underwear remains covering until the actual outfit changes')
garments.InnerUnder=nil
assert(not Body.attachment_covered(actor,profile.id),'The resolved nude outfit must expose eligible attachments again')
garments.InnerUnder={MeshId='Example_UnknownMesh',BodyFlags=0}
assert(not Body.attachment_covered(actor,profile.id) and queried.Example_UnknownMesh,
 'An unknown resolved mesh must preserve native mask behavior')
owner.original_outfit_metadata.InnerUnder={asset='unknown_underwear',mesh_id='Example_UnknownMesh',flags=0}
assert(after('InnerUnder','unknown_underwear',true)==nil,'Unknown underwear must conceal during a proposed outfit change')
print('Underwear coverage passed: resolved and predicted garments, mod-added underwear, transparent placeholders and unchanged body masks.')

local default_underwear_id='M_InnUnder02_001'
garments.InnerUnder={GarmentId=default_underwear_id,MeshId=default_underwear_id,BodyFlags=0}
assert(Body.attachment_covered(actor,profile.id),'The actual default underwear must conceal the attachment')

-- A separate runtime can load Supponpon's override for the same garment row.
mesh_paths[default_underwear_id]='/FNC_Supponpon_E16C9E6D/Mesh/SKM_M_Titit.SKM_M_Titit'
package.loaded['SceneZOI.ClothingCoverage']=nil
package.loaded['SceneZOI.BodyRegion']=nil
Body=require('SceneZOI.BodyRegion')
hidden,flags=Body.attachment_covered(actor,profile.id)
assert(not hidden and flags==adjacent,'The exact Supponpon replacement must expose the attachment and preserve the skin mask')
owner.original_outfit_metadata.InnerUnder={asset=default_underwear_id,mesh_id=default_underwear_id,flags=0}
assert(after('InnerUnder',default_underwear_id,true)==false,'The predicted outfit must also recognize the Supponpon replacement')
garments.Bottom={GarmentId='trousers',BodyFlags=1<<17}
assert(Body.attachment_covered(actor,profile.id),'Native trousers coverage must take precedence over the mesh exception')
print('Supponpon coverage passed: stock and replacement meshes under one garment ID, predicted outfits and native clothing masks.')
