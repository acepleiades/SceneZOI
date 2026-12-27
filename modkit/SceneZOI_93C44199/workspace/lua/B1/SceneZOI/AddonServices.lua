-- Additional public operations; all access to live state stays behind Runtime.
local V=require('SceneZOI.DataValidation')
local J=require('SceneZOI.Json')
local Control=require('SceneZOI.AddonControl')
local Effects=require('SceneZOI.AddonEffects')
local Panel=require('SceneZOI.AddonPanel')
local AutoRules=require('SceneZOI.ParticipantAutoRules')
local M={}
local Tasks=require('SceneZOI.Tasks')
local function runtime()return require('SceneZOI.Runtime')end
local operations={register_integration=true,renew_integration=true,release_integration=true,request_stop=true,
 set_panel_action=true,clear_panel_action=true,set_participant_policy=true,
 set_participant_auto_rule=true,remove_participant_auto_rule=true,
 get_session_result=true,get_navigation=true,get_task_state=true,set_speed=true,set_speed_multiplier=true,
 modify_task_progress=true,set_task_progress=true,set_task_controls=true,set_voice_mute=true,
 set_expression_override=true,clear_expression_override=true,set_outfit_item=true,get_outfit_state=true,
 add_attachment=true,remove_attachment=true,get_overrides=true,release_overrides=true,get_expression_sets=true,get_facial_poses=true,
 set_attachment_variant_override=true,clear_attachment_variant_override=true,
 get_appearance_variants=true,get_appearance=true,set_appearance=true,clear_appearance=true}
function M.execute(actor,req)
 local op,args=req.operation,req.arguments
 if not operations[op]then return false end
 local key=Control.key(req.addon_id,req.client_id,tostring(actor:GetEntityId().Value))
 if op=='register_integration'then V.fields(args,{'capabilities'},{'capabilities'});Control.validate_capabilities(args.capabilities);runtime().release_integration(key);return true,Control.register(key,args.capabilities)end
 if op=='renew_integration'then V.fields(args,{});return true,Control.renew(key)end
 if op=='release_integration'then
  V.fields(args,{});runtime().release_integration(key);return true,{released=true}
 end
 if op=='get_session_result'then V.fields(args,{'session_id'},{'session_id'});V.name(args.session_id);return true,{result=Control.result(args.session_id)or J.null}end
 if op=='get_expression_sets'then V.fields(args,{});return true,{sets=V.copy(require('SceneZOI.ExpressionLibrary').get().sets)}end
 if op=='get_facial_poses'then V.fields(args,{});return true,{poses=V.copy(require('SceneZOI.FacialPoseLibrary').get().poses)}end
 if op=='get_appearance_variants'then
  V.fields(args,{'body'});if args.body~=nil then assert(args.body=='male'or args.body=='female','Unsupported appearance body')end
  return true,V.copy(require('SceneZOI.Catalog').variants(args.body))
 end
 if op=='set_participant_auto_rule' or op=='remove_participant_auto_rule' then
  Control.authorize(nil,key,'participant_auto_rules')
  local policy=(require('SceneZOI.Catalog').get_snapshot().participant_policies or {})[V.id(args.policy_id)]
  local changed
  if op=='set_participant_auto_rule' then
   if args.session_id~=nil then
    local session=runtime().api_session(args.session_id)
    assert(not session.stopping,'session_not_ready')
    for _,field in ipairs({'wearer_id','partner_id','participant_id'}) do
     if args[field]~=nil then
      local member=false
      for _,person in ipairs(session.participants)do if person.id==args[field]then member=true;break end end
      assert(member,'participant_not_found')
     end
    end
   end
   changed=AutoRules.set(key,req.addon_id,policy,args)
  else
   changed=AutoRules.remove(key,policy,args)
  end
  -- A replacement may also affect the previous scope of this rule.
  if changed then runtime().auto_rules_changed(args.policy_id) end
  return true,{applied=true,changed=changed,rule_id=args.rule_id}
 end
 local s=runtime().api_session(args.session_id)
 local function authorize(cap)assert(not s.stopping,'session_not_ready');Control.authorize(s,key,cap,runtime().is_addon_owner(req.addon_id,req.client_id,s.token))end
 local function fields(names,required)
  local all={'session_id'};for _,n in ipairs(names)do all[#all+1]=n end
  local need={'session_id'};for _,n in ipairs(required or {})do need[#need+1]=n end;V.fields(args,all,need)
 end
 local function participant(id)
  if id==nil then id=args.participant_id end
  assert(type(id)=='string','participant_not_found')
  for _,p in ipairs(s.participants)do if p.id==id then return p end end;error('participant_not_found')
 end
 local function ready()assert(not s.preparing and not s.stopping,'session_not_ready')end
 if op=='set_panel_action'then
  fields({'action_id','label','pressed','enabled','content_rating','dock','group_id','group_label','icon','show_state','control_style','group_layout','policy_control'},{'action_id','label'})
  authorize('panel')
  local control=args.policy_control
  if control==nil then return true,Panel.set(s,key,args)end
  authorize('attachments')
  V.fields(control,{'policy_id','participant_id','toggle'},{'policy_id','participant_id','toggle'})
  V.id(control.policy_id)
  assert(control.toggle=='enabled'or control.toggle=='auto','Invalid policy panel toggle')
  local policy=(require('SceneZOI.Catalog').get_snapshot().participant_policies or {})[control.policy_id]
  assert(policy and policy.addon_id==req.addon_id,'participant_policy_unavailable')
  local person=participant(control.participant_id)
  local role=(s.node.participants or {})[person.role]
  local body=person.traits and person.traits.body or person.body or role and role.body
  assert(body==policy.body,'participant_policy_unavailable')
  return true,Panel.set(s,key,args,{policy_id=control.policy_id,participant_id=person.id,toggle=control.toggle,
   addon_id=req.addon_id,client_id=req.client_id})
 end
 if op=='clear_panel_action'then
  fields({'action_id'},{'action_id'})
  authorize('panel')
  return true,Panel.clear(s,key,args.action_id)
 end
 if op=='set_participant_policy'then
  fields({'policy_id','participant_id','mode','expected_revision','expected_policy_revision','expected_on','expected_auto','scope','speech_key'},
   {'policy_id','participant_id','mode'})
  authorize('attachments');ready();V.id(args.policy_id)
  if args.speech_key then require('SceneZOI.Speech').require_handoff(s,key,args.speech_key) end
  return true,runtime().api_set_participant_policy(s,args.policy_id,participant(),args.mode,req.addon_id,req)
 end
 if op=='get_appearance'then fields({});return true,runtime().api_get_appearance(s)end
 if op=='set_appearance'then
  fields({'appearance'},{'appearance'})
  -- Body and attachment variants belong to the session creator. Integration
  -- capabilities may control effects, but cannot replace another add-on's choices.
  assert(runtime().is_addon_owner(req.addon_id,req.client_id,s.token),'session_not_owned')
  ready();assert(V.object(args.appearance),'Expected appearance selections')
  return true,runtime().api_set_appearance(s,args.appearance)
 end
 if op=='clear_appearance'then
  fields({'participant_id'},{'participant_id'})
  assert(runtime().is_addon_owner(req.addon_id,req.client_id,s.token),'session_not_owned')
  ready();local p=participant()
  return true,runtime().api_clear_appearance(s,p.id)
 end
 if op=='set_attachment_variant_override'or op=='clear_attachment_variant_override'then
  local setting=op=='set_attachment_variant_override'
  local required={'participant_id','slot'}
  if setting then
   required[#required+1]='variant_id'
   fields({'participant_id','slot','variant_id','replace_existing'},required)
  else fields(required,required) end
  authorize('attachments')
  local p=participant()
  V.id(args.slot)
  if setting then
   ready();V.id(args.variant_id)
   if args.replace_existing~=nil then V.boolean(args.replace_existing) end
  end
  return true,runtime().api_attachment_variant_override(s,key,p,args.slot,args.variant_id,args.replace_existing)
 end
 if op=='request_stop'then
  fields({'reason','display_reason'},{'reason'});authorize('interrupt');V.id(args.reason)
  s.stop_display_reason=V.stop_display_reason(args.display_reason)
  s.stop_origin={addon_id=req.addon_id,client_id=req.client_id,reason=args.reason}
  runtime().stop('addon_requested',s.token)
  return true,{accepted=true}
 end
 if op=='get_navigation'then fields({});return true,runtime().api_navigation(s)end
 if op=='get_task_state'then fields({});return true,{definitions=Tasks.public_definitions(s.tasks,s),participants=Tasks.inspect(s.tasks,s)}end
 if op=='get_overrides'then
  fields({})
  local view=Effects.snapshot(s,key)
  local layer=(s.addon_controls or {})[key]
  view.attachment_variant_overrides=layer and layer.attachment_variants and
   runtime().api_attachment_variant_overrides(s,key)or J.array({})
  return true,view
 end
 if op=='get_outfit_state'then
  fields({});local people=J.array({})
  for _,p in ipairs(s.participants)do people[#people+1]={participant_id=p.id,items=V.copy(p.outfit_items or {})}end
  return true,{participants=people,phase=s.preparing and 'preparing'or 'ready'}
 end
 if op=='release_overrides'then
  fields({});Effects.release(s,key);Control.release_layer(s,key)
  if AutoRules.end_session(s.token,key) then s.auto_rules_dirty=true end
  return true,{released=true}
 end
 if op=='set_speed'then fields({'speed_index'},{'speed_index'});authorize('speed');ready();runtime().api_speed(s,args.speed_index);return true,{speed_index=s.clock.index}end
 if op=='set_speed_multiplier'then fields({'multiplier'},{'multiplier'});authorize('speed');ready();V.number(args.multiplier,.1,2);Control.layer(s,key).speed_multiplier=args.multiplier;return true,{multiplier=args.multiplier}end
 if op=='modify_task_progress'or op=='set_task_progress'or op=='set_task_controls'then
  fields({'participant_id','task_id','amount','value','rate_multiplier','completion_hold'},{'participant_id','task_id'});authorize('tasks');ready()
  local p=participant();V.id(args.task_id)
  local task_key,reason=Tasks.key(s.tasks,s.node,args.task_id)
  assert(task_key,reason or 'task_not_found')
  local d=s.tasks.definitions[task_key]
  local entry=s.tasks.participants[p.id][args.task_id]
  if op=='set_task_controls'then
   assert(args.amount==nil and args.value==nil and(args.rate_multiplier~=nil or args.completion_hold~=nil),'Invalid task controls')
   if args.rate_multiplier~=nil then V.number(args.rate_multiplier,0,10)end
   if args.completion_hold~=nil then V.boolean(args.completion_hold)end
   local layer=Control.layer(s,key);local k=p.id..'|'..args.task_id;layer.tasks[k]=layer.tasks[k]or {}
   for _,n in ipairs({'rate_multiplier','completion_hold'})do if args[n]~=nil then layer.tasks[k][n]=args[n]end end
  else
   assert(args.rate_multiplier==nil and args.completion_hold==nil,'Invalid task progress fields')
   if op=='modify_task_progress'then assert(args.value==nil,'Use amount for modify');V.number(args.amount,-d.maximum,d.maximum);entry.value=math.max(0,math.min(d.maximum,entry.value+args.amount))
   else assert(args.amount==nil,'Use value for set');V.number(args.value,0,d.maximum);entry.value=args.value end
   if op=='set_task_progress'or entry.value<d.maximum then entry.pending_handoff=nil end
  end
  return true,{participant_id=p.id,task_id=args.task_id,value=entry.value,maximum=d.maximum,percent=100*entry.value/d.maximum,completions=entry.completions,completion_deferred_until_playing_tick=true}
 end
 if op=='set_voice_mute'then fields({'participant_id','muted'},{'participant_id','muted'});authorize('presentation');participant();V.boolean(args.muted);Control.layer(s,key).voice_mutes[args.participant_id]=args.muted or nil;return true,{muted=Control.muted(s,args.participant_id)}end
 if op=='set_expression_override'or op=='clear_expression_override'then
  fields({'participant_id','expression_set','context','facial_pose'},{'participant_id'});authorize('presentation');local p=participant()
  if op=='clear_expression_override'then
   assert(args.expression_set==nil and args.context==nil and args.facial_pose==nil,'Invalid clear fields')
   Control.layer(s,key).expressions[p.id]=nil
  else
   assert(args.context~=nil or args.facial_pose~=nil,'Empty expression override')
   assert((args.expression_set~=nil)==(args.context~=nil),'Expression set and context must be supplied together')
   local expression_set,context
   if args.context~=nil then
    expression_set=require('SceneZOI.ExpressionKeys').required(args.expression_set);context=require('SceneZOI.ExpressionKeys').required(args.context)
    local set=assert(require('SceneZOI.ExpressionLibrary').get().sets[expression_set],'expression_set_not_found')
    assert(set.body==(p.expression_body or p.body),'incompatible_expression_set');assert(set.contexts[context],'expression_context_not_found')
   end
   if args.facial_pose~=nil then
    V.id(args.facial_pose);local pose=assert(require('SceneZOI.FacialPoseLibrary').get().poses[args.facial_pose],'facial_pose_not_found')
    assert(pose.poses[p.expression_body or p.body],'incompatible_facial_pose')
   end
   local layer=Control.layer(s,key)
   layer.expressions[p.id]={expression_set=expression_set,context=context,facial_pose=args.facial_pose,serial=Control.touch(layer)}
  end
  local layer=Control.layer(s,key)
  Control.touch(layer);return true,{accepted=true,temporary=true}
 end
 if op=='set_outfit_item'then fields({'participant_id','item_id','enabled'},{'participant_id','item_id','enabled'});authorize('outfits');ready();V.name(args.item_id);return true,Effects.outfit(s,key,args.participant_id,args.item_id,args.enabled)end
 if op=='add_attachment'then fields({'participant_id','effect_id','attachment'},{'participant_id','effect_id','attachment'});authorize('attachments');ready();Control.layer(s,key);return true,Effects.attach(s,key,args)end
 if op=='remove_attachment'then fields({'effect_id'},{'effect_id'});authorize('attachments');Effects.release(s,key,args.effect_id);return true,{accepted=true}end
 error('unknown_operation')
end
return M
