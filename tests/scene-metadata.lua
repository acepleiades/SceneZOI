package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path
local J=require('SceneZOI.Json');local V=require('SceneZOI.DataValidation');local Meta=require('SceneZOI.Metadata');local Search=require('SceneZOI.SceneSearch')
local function read(p)local f=assert(io.open(p,'rb'));local v=J.decode(f:read('*a'));f:close();return v end
local source={by_kind={}}
for kind,file in pairs({tag_dictionary='tags',action_dictionary='actions'})do source.by_kind[kind]={{owner='scenezoi',source=file,data=read('packs/scenezoi/metadata/'..file..'.json')}}end
local registry=Meta.compile(source);assert(#registry.warnings==0,table.concat(registry.warnings,';'));assert(registry.action_names.embracing=='hug')
local classified={schema_version=1,id='test.actions',actions={{id='test.example',description='Example',content_rating='EXPLICIT',sexual_activity='non_penetrative'}}}
assert(Meta.dictionary(classified,'action_dictionary','test')['test.example'].sexual_activity=='non_penetrative')
for _,invalid in ipairs({'unknown',J.null,{}})do
 classified.actions[1].sexual_activity=invalid
 assert(not pcall(Meta.dictionary,classified,'action_dictionary','test'))
end
local classified_tag={schema_version=1,id='test.tags',tags={{id='test.example',description='Example',sexual_activity='non_penetrative'}}}
assert(not pcall(Meta.dictionary,classified_tag,'tag_dictionary','test'))
local function node(id,actions)
 return {id=id,label=id,kind='loop',navigation={},participants={first={body='female'},second={body='female'},third={body='male'}},tags={'doting'},participant_tags={first={'kneel'},second={'standing'}},actions=actions}
end
do
 local id='penis_to_penis_rubbing'
 local def=registry.actions[id]
 assert(def.sexual_activity=='non_penetrative' and def.content_rating=='EXPLICIT')
 assert(def.actor_requirements[1]=='penis' and def.target_requirements[1]=='penis')
 assert(registry.action_names.frot==id and not registry.action_names.frottage)
 for _,name in ipairs({id,'frot'})do
  local source={id='mutual',label='Mutual',kind='loop',participants={a={body='male'},b={body='male'}},
   actions={{type=name,actor='a',target='b'}}}
  local scene=Meta.resolve_scene(registry,source)
  assert(scene.content_rating=='EXPLICIT' and scene.actions[1].type==id)
  for _,query in ipairs({id,'frot'})do
   assert(Search.matches(scene,Search.criteria(registry,{required_actions={query}})))
  end
  assert(not Search.matches(scene,Search.criteria(registry,{required_actions={'grinding_penis'}})))
 end
end
do
 local scene=node('mixed',{{type='hug',actor='first',target='third'},{type='extra.pose',actor='third'}})
 scene.tags={'doting','extra.pose'}
 scene.participant_tags.third={'standing','Extra.Pose','extra.gesture'}
 local loaded,actions,tags=Meta.resolve_scene(registry,scene)
 assert(J.encode(loaded.tags)=='["affectionate"]' and loaded.content_rating=='GENERAL')
 assert(J.encode(loaded.participant_tags.third)=='["standing"]' and #loaded.actions==1)
 assert(actions['extra.pose'] and not actions['extra.gesture'] and tags['extra.pose'] and tags['extra.gesture'])
 assert(not pcall(Meta.resolve_name,registry,'tags','extra.pose'))
 local conflict=V.copy(registry)
 conflict.conflicting_tags['extra.pose']=true
 assert(not pcall(Meta.resolve_scene,conflict,scene))
 scene.tags={'bad!'}
 assert(not pcall(Meta.resolve_scene,registry,scene))
end
local a=Meta.resolve_scene(registry,node('one',{{type='embrace',actor='first',target='third',performer='first'}}))
assert(a.content_rating=='GENERAL'and #a.actions==1 and a.actions[1].type=='hug','A one-sided hug must not acquire a reciprocal action')
local b=Meta.resolve_scene(registry,node('two',{{type='hug',actor='first',target='third'},{type='hugging',actor='third',target='first'}}));assert(#b.actions==2)
local c=Meta.resolve_scene(registry,node('three',{{type='vaginal_sex',actor='third',target='first',performer='first'},{type='hug',actor='first',target='third'}}));assert(c.content_rating=='EXPLICIT'and c.actions[1].performer=='first')
local empty=Meta.resolve_scene(registry,node('empty',{}));assert(not empty.content_rating)
local missing,unknown=Meta.resolve_scene(registry,node('missing',{{type='made_up',actor='first'}}))
assert(unknown.made_up and J.encode(missing.actions)=='[]' and not missing.content_rating)
assert(not Search.matches(missing,Search.criteria(registry,{allowed_content_ratings={'GENERAL'}})))
local holds,skipped=Meta.resolve_scene(registry,node('holds',{
 {type='holding_hip',actor='first',target='second'},
 {type='holding_waist',actor='first',target='second'},
 {type='Holding-Hip',actor='second',target='first'},
 {type='holding_arm',actor='third',target='first'}}))
assert(skipped.holding_hip and #holds.actions==2 and holds.content_rating=='GENERAL')
assert(Search.matches(holds,Search.criteria(registry,{action_filters={
 {type='holding_waist',actor='first',target='second'},{type='holding_arm',actor='third',target='first'}}})))
assert(not pcall(Search.criteria,registry,{required_actions={'holding_hip'}}))
local grip=Meta.resolve_scene(registry,node('grip',{{type='holding_wrist',actor='first',target='second'}}))
assert(grip.content_rating=='GENERAL' and Search.matches(grip,Search.criteria(registry,{
 action_filters={{type='holding_wrist',actor='first',target='second'}}})),
 'Wrist grips remain searchable by add-ons with the original actor and target')
assert(not pcall(Search.criteria,registry,{action_filters={{type='made_up'}}}))
assert(not pcall(Meta.resolve_scene,registry,node('bad',{{type='made_up',actor='missing_role'}})))
local invalid=node('bad',{{type='hug',actor='not_a_role'}});assert(not pcall(Meta.resolve_scene,registry,invalid))
local duplicate=node('bad',{{type='hug',actor='first'},{type='embrace',actor='first'}});assert(not pcall(Meta.resolve_scene,registry,duplicate))
local q=Search.criteria(registry,{allowed_content_ratings={'GENERAL'},required_tags={'compassionate'},required_actions={'hugging'},participant_tags={first={required_tags={'kneeling'}}},action_filters={{type='hug',actor='first',target='third'}}})
assert(Search.matches(a,q)and not Search.matches(c,q)and not Search.matches(empty,q))
assert(not Search.matches(a,Search.criteria(registry,{excluded_tags={'affectionate'}})))
local transition=V.copy(a);transition.id='transition';transition.kind='transition';transition.destination=c.id
local nodes={[a.id]=a,[b.id]=b,[c.id]=c,[empty.id]=empty,[transition.id]=transition}
assert(not Search.allowed(nodes,transition,q),'A GENERAL transition must not bypass an EXPLICIT destination')
assert(#Search.find({nodes=nodes},q)==2)
assert(Search.random({},function()error('No-match must not draw')end)==nil)
assert(Search.random({a,b},function(n)assert(n==2);return 2 end).id=='two')
local conflict=V.copy(source);conflict.by_kind.tag_dictionary[#conflict.by_kind.tag_dictionary+1]={owner='extra',source='other',data={schema_version=1,id='extra.tags',tags={{id='extra.other',description='Other',aliases={'extra.same'}},{id='extra.second',description='Second',aliases={'extra.same'}}}}}
local bad=Meta.compile(conflict);assert(#bad.warnings>0 and not bad.tags['extra.other']and not bad.tags['extra.second'])
-- A contested action is distinct from a missing one, including each provider's aliases.
for _,order in ipairs({{'a','b'},{'b','a'}})do
 local disputed=V.copy(source)
 for _,suffix in ipairs(order)do
  local docs=disputed.by_kind.action_dictionary
  docs[#docs+1]={owner='extra',source=suffix,data={schema_version=1,id='extra.'..suffix,actions={
   {id='extra.move',description='Move',content_rating='GENERAL',aliases={'extra.'..suffix}}}}}
 end
 local reg=Meta.compile(disputed)
 for _,name in ipairs({'extra.move','extra.a','extra.b'})do
  local ok,err=pcall(Meta.resolve_scene,reg,node('conflict',{{type=name,actor='first'}}))
  assert(not ok and tostring(err):find('Conflicting scene action: '..name,1,true))
 end
end
local rows={{id='1',body='female'},{id='2',body='male'},{id='3',body='female'}}
local binding=Search.bind(a,rows);assert(binding and binding.first~=binding.second and binding.third=='2')
assert(not pcall(Search.criteria,registry,{allowed_content_ratings={'UNKNOWN'}}))
assert(not pcall(Search.criteria,registry,{required_tags={'not_registered'}}))
print('Metadata/search passed: real dictionaries, aliases, directed/mutual actions, performer distinction, maximum rating, unrated exclusion, all/any/none queries, transition closure, repeated bodies and deterministic alias-conflict isolation.')

local Catalog=require('SceneZOI.Catalog')
local one=V.copy(a);one.navigation={{id='blocked',target=c.id}};one.task_completion_routes={first={task=c.id}}
nodes.one=one;Catalog.value={nodes=nodes,profiles={rules={}}}
local current={session_restrictions={allowed_content_ratings={'GENERAL'}}}
assert(#Catalog.get('one',current).navigation==0)
assert(not pcall(Catalog.destination,one,'blocked',current))
assert(not pcall(Catalog.transition_destination,transition,current))
assert(not pcall(Catalog.task_destination,one,{source_node_id='one',participant_role='first',task_id='task',target=c.id},current))
print('Catalog restrictions passed: hidden navigation and rejected direct, automatic-transition and task-completion destinations.')

local json_query=Search.criteria(registry,J.decode('{"required_tags":[],"action_filters":[]}'))
assert(J.encode(json_query):find('"required_tags":%[%]')and J.encode(json_query):find('"action_filters":%[%]'),'Public criteria round-trip preserves empty arrays')
assert(J.encode(registry.tags.gentle.aliases)=='[]')

-- Descriptive posture + directed action facts are sufficient for an add-on's own label.
local examples=read('docs/examples/descriptive-metadata.json').examples
local described={}
for i,example in ipairs(examples)do
 local data=V.copy(example.metadata);data.id='description.'..i;data.kind='loop';data.label=example.review_label;data.navigation={}
 described[i]=Meta.resolve_scene(registry,data)
end
local reverse=Search.criteria(registry,{participant_tags={receiving={required_tags={'on_top','straddling_partner','facing_away'}}},action_filters={{type='vaginal_sex',actor='penetrating',target='receiving',performer='receiving'}}})
assert(Search.matches(described[2],reverse)and not Search.matches(described[3],reverse),'Facing-away receiving role distinguishes the actual layout')
local wrong=V.copy(described[2]);wrong.participant_tags.receiving={'kneeling'};wrong.participant_tags.penetrating={'on_top','straddling_partner','facing_away'}
assert(not Search.matches(wrong,reverse),'Posture facts on the wrong participant must not match')
local press=Search.criteria(registry,{participant_tags={receiving={required_tags={'lying_on_back','legs_raised','thighs_against_torso'}}},required_actions={'vaginal_sex'}})
assert(Search.matches(described[1],press)and not Search.matches(described[2],press))
assert(registry.action_names.finger_anus=='anal_fingering'and not registry.action_names.analfingering)
assert(registry.action_names.spectate=='spectating'and not registry.action_names.specate)
assert(not registry.tag_names.doggy_style and not registry.tag_names.reverse_cowgirl)
local custom={schema_version=1,id='speech.tags',tags={{id='speech.reverse_cowgirl',aliases={'speech.reverse_riding'},description='Custom position terminology.'}}}
assert(Meta.dictionary(custom,'tag_dictionary','speech')['speech.reverse_cowgirl'])
custom.tags[1].aliases={'speech.reverse riding'};assert(not pcall(Meta.dictionary,custom,'tag_dictionary','speech'))
assert(Search.criteria(registry,{required_tags={'HANDS AND KNEES'}}).required_tags[1]=='all_fours','Queries may normalize spelling independently of author declarations')
print('Descriptive metadata passed: worked variants, correct action/participant pairing, custom namespaced terms, authored spelling and normalized query convenience.')

-- Scene-wide and role-specific tags use one vocabulary but remain separate scopes.
local scoped=Meta.resolve_scene(registry,{participants={first={},second={}},tags={'intimate'},participant_tags={first={'eager'},second={'standing'}},actions={}})
assert(Search.matches(scoped,Search.criteria(registry,{required_tags={'intimate'},participant_tags={first={required_tags={'eager'}}}})))
assert(not Search.matches(scoped,Search.criteria(registry,{required_tags={'eager'}})),'Actor tags are not automatically scene tags')
assert(not Search.matches(scoped,Search.criteria(registry,{participant_tags={second={required_tags={'intimate'}}}})),'Scene tags are not inherited by actors')
assert(not registry.tags.fellatio and not registry.tags.spanking and not registry.tags.gesture)
assert(registry.actions.fellatio and registry.actions.spanking and registry.actions.holding_forearm)
assert(registry.actions.holding_head and registry.actions.holding_testicles)
for _,id in ipairs({'holding_body','holding_hip','holding_chin','holding_leg','hold_arm','holding_hands'})do
 assert(not registry.action_names[id],id)
end
print('Metadata scope passed: shared vocabulary, independent scene/role filters and directed positioning support action.')

-- Shared pose/contact vocabulary resolves and searches with the framework alone.
local shared={
 'lower_legs_crossed',
 'hands_behind_head',
 'torso_supported_by_hands',
 'torso_supported_by_elbows',
 'looking_at_partner_pelvis',
 'looking_at_partner_head',
 'missionary',
 'sitting_close_to_partner',
 'on_partner_right',
 'on_partner_left',
 'arm_over_partner_shoulder',
 'right_hand_on_partner_penis',
 'on_floor',
 'hand_on_partner_lower_body',
 'hand_on_partner_thigh',
 'hand_over_partner_hand',
 'bouncing',
}
assert(#source.by_kind.tag_dictionary==1 and source.by_kind.tag_dictionary[1].owner=='scenezoi')
for index,id in ipairs(shared)do
 assert(registry.tags[id] and Meta.resolve_name(registry,'tags',id)==id,'Missing framework-owned tag '..id)
 local described=Meta.resolve_scene(registry,{id='shared.'..index,kind='loop',navigation={},
  participants={first={},second={}},tags={id},participant_tags={first={id}},actions={}})
 local matches=Search.find({nodes={[described.id]=described}},Search.criteria(registry,{
  required_tags={id},participant_tags={first={required_tags={id}}}}))
 assert(#matches==1 and matches[1].scene_id==described.id,'Shared tag searches require no content pack')
 assert(not Search.matches(described,Search.criteria(registry,{participant_tags={second={required_tags={id}}}})),
  'Shared vocabulary must retain participant scoping')
end
for id in pairs(registry.tag_names)do assert(not id:match('^hzoi%.'),'Pack prefixes are not shared tag aliases')end
for _,old in ipairs({'arm_over_partner_right_shoulder','hand_on_partner_left_thigh','hzoi.missionary'})do
 assert(not pcall(Search.criteria,registry,{required_tags={old}}),'Replaced names are not compatibility aliases')
end
print('Shared pose metadata passed: all 17 tags resolve/search with core alone; generalized contact and retired names checked.')
