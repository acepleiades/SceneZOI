package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path
local F=require('SceneZOI.FurnitureData');local V=require('SceneZOI.DataValidation');local Json=require('SceneZOI.Json')
local p={schema_version=1,id='author.bed',kind='bed.single',objects={'ModelA','ModelB'},surface_height_cm=5}
F.profile(p);assert(F.compatible({furniture={kind='bed.single'}},p));assert(not F.compatible({},p));assert(not F.compatible({furniture={kind='bed.queen'}},p));assert(F.compatible({},nil))
local compiled=F.compile({by_kind={furniture_profile={{source='a',data=p},{source='bad',data={}}}}})
assert(compiled.objects.ModelA.id==p.id and #compiled.warnings==1)
local bad=V.copy(p);bad.surface_height_cm=0/0;assert(not pcall(F.profile,bad));bad=V.copy(p);bad.objects={'ModelA','ModelA'};assert(not pcall(F.profile,bad))
local Choose=require('SceneZOI.StartingScenes');inzoi={EB1BodyAgeType={Adult=1}}
local roles={lead={body='male'},partner={body='female'}}
local nodes={standing={starting_hub=true,participants=roles},single={starting_hub=true,participants=roles,furniture={kind='bed.single'}},queen={starting_hub=true,participants=roles,furniture={kind='bed.queen'}}}
local roster={{id='1',body='male'},{id='2',body='female'}}
assert(Choose.choose(nodes,roster).node=='standing');assert(Choose.choose(nodes,roster,nil,p).node=='single')
local scene=require('SceneZOI.SceneData')
local native=Json.decode(TEST_SCENE_PACKS).scenezoi
local ids={};for _,n in ipairs(native.nodes)do ids[n.id]=n;scene.node(n,'scenezoi')end
assert(ids['scenezoi.bed_single_idle'].duration==4 and ids['scenezoi.bed_queen_idle'].duration==4)
assert(V.equal(ids['scenezoi.bed_single_idle'].tracks,ids['scenezoi.bed_queen_idle'].tracks));assert(#native.nodes==7)
local shower=assert(ids['scenezoi.shower_idle'])
assert(shower.starting_hub and shower.hub=='shower.booth' and shower.furniture.kind==shower.hub)
assert(shower.duration==3 and shower.fps==60 and shower.furniture.surface_height_cm==5.08)
for _,role in ipairs({'female','male'}) do
 local outfit=shower.outfits[role]
 assert(outfit.preserve_swimwear and #outfit.remove_slots==11 and not shower.attachments)
 assert(shower.tracks[role]:find('SceneZOI_Shower_idle_',1,true))
end
local sofa=assert(ids['scenezoi.sofa_idle'])
assert(sofa.starting_hub and sofa.hub=='sofa.pair'and sofa.duration==4 and sofa.fps==60)
assert(sofa.furniture.kind=='sofa.pair'and sofa.furniture.surface_height_cm==44 and not sofa.outfits)
for _,body in ipairs({'female','male'})do
 local n=ids['scenezoi.solo_idle_'..body];local roles=0;for _ in pairs(n.participants)do roles=roles+1 end
 assert(n.starting_hub and n.hub=='standing'and roles==1 and n.anchor_participant==body and n.tracks[body]:find('/Game/Characters/Anims/Locomotion/',1,true)==1,'Solo hubs: one role, stock idle clip')
 assert(n.participants[body].body_age=='Adult' and not n.participants[body].growth_steps and not n.participants[body].is_lovable,'Solo hubs use adult bodies without a partner condition')
end
print('Furniture data passed: profile validation/isolation, independent single/queen contexts, standing-entry exclusion and actual neutral hubs.')
