-- Versioned public B2 -> B1 native message API. This module owns no playback.
local V=require('SceneZOI.DataValidation')
local J=require('SceneZOI.Json')
local P=require('SceneZOI.Protocol')
local C=require('SceneZOI.Config')
local Catalog=require('SceneZOI.Catalog')
local Search=require('SceneZOI.SceneSearch')
local MatchDiagnostics=require('SceneZOI.MatchDiagnostics')
local Events=require('SceneZOI.Events')
local Services=require('SceneZOI.AddonServices')
local Control=require('SceneZOI.AddonControl')
local Plan=require('SceneZOI.Plan')
local Trace=require('SceneZOI.AddonTrace')
local Diagnostics=require('SceneZOI.Diagnostics')
local M={version=1}
local cursor=0
local cache,order,subscribers,pending,serial,handle,instance={},{},{},nil,0,nil,nil
local background_starts={}
local function runtime()return require('SceneZOI.Runtime')end
local function cfg(key,value)
 local ok,message,data=inzoi.cli.execute('uimod.cfg_'..(value and 'save'or 'load')..' mod_id='..C.mod_id..' section='..C.section..' key='..key..(value and ' value='..value or ''))
 if value then assert(ok,message or 'API UI bridge failed')end
 return ok and(data or message)or nil
end
local function deliver(actor,kind,data)
 -- The actor can be released between events; one dead endpoint must not stop the others.
 local ok,err=pcall(function()inzoi.message.send_to_sim(actor:GetEntityId(),kind,J.encode(data))end)
 if not ok then print('[SceneZOI] Add-on delivery failed: '..tostring(err))end
 return ok
end
local function alive(actor)return actor~=nil and pcall(function()return actor:GetEntityId()end)end
-- The Zoi an add-on asked through can stream out mid-scene; the controlled Zoi is always loaded.
local function stable_endpoint()
 local actors=runtime().actors
 local ok,id=pcall(require('SceneZOI.Controller').controlled_id,actors)
 return ok and id and actors[id]or nil
end
local function subscriber_key(sub,actor)return sub.addon_id..'|'..sub.client_id..'|'..P.id(actor:GetEntityId())end
-- One subscription per add-on client survives; the rest of a dead endpoint's duplicates are retired.
local function revive_subscribers()
 local dead={}
 for k,sub in pairs(subscribers)do if not alive(sub.actor)then dead[#dead+1]={key=k,sub=sub}end end
 for _,row in ipairs(dead)do
  subscribers[row.key]=nil
  local covered=false
  for _,other in pairs(subscribers)do if other.addon_id==row.sub.addon_id and other.client_id==row.sub.client_id then covered=true end end
  local actor=not covered and stable_endpoint()
  if actor then row.sub.actor=actor;subscribers[subscriber_key(row.sub,actor)]=row.sub end
 end
end
local function event_to(sub,event,targeted)
 if not targeted and not M.in_scope(sub,event)then return end
 if sub.names['*']or sub.names[event.name]then
  deliver(sub.actor,'SceneZOI.API.Event',{api_version=1,instance_id=instance,addon_id=sub.addon_id,client_id=sub.client_id,event=V.copy(event)})
 end
end
local function targeted_subscriber(recipient,event)
 local exact=subscribers[recipient]
 if exact or event.name~='speech_changed'then return exact end
 -- The session creator can queue speech through a different Zoi after
 -- switching control. Notify one existing subscription for the same client
 -- without moving the ticket, integration or subscription to another Zoi.
 local addon,client=recipient:match('^([^|]+)|([^|]+)|[^|]+$')
 for _,sub in pairs(subscribers)do
  if sub.addon_id==addon and sub.client_id==client and (sub.names['*']or sub.names[event.name])then return sub end
 end
end
-- An add-on always hears its own sessions. Others see the focused scene unless they opted in.
function M.in_scope(sub,event)
 if event.addon_id==sub.addon_id and event.addon_client_id==sub.client_id then return true end
 if sub.scope=='all'then return true end
 if sub.scope=='owned'then return false end
 return event.focused~=false
end
local function key(req,endpoint_id)return req.addon_id..'|'..req.client_id..'|'..endpoint_id..'|'..req.request_id end
-- An add-on that reconnects through another Zoi can still ask about its own request.
local latest={}
local function request_key(req)return req.addon_id..'|'..req.client_id..'|'..req.request_id end
local function emit_failure(row,code,message)
 row.status={phase='failed',code=code,message=message}
 local event={name='session_start_failed',request_id=row.req.request_id,addon_id=row.req.addon_id,code=code,message=message}
 local endpoint=alive(row.actor)and row.actor or stable_endpoint()or row.actor
 deliver(endpoint,'SceneZOI.API.Event',{api_version=1,instance_id=instance,addon_id=row.req.addon_id,client_id=row.req.client_id,event=event})
 Diagnostics.record(event.name,{request_id=event.request_id,addon_id=event.addon_id,code=code,
  scene_id=row.entry.node,furniture_id=row.entry.furniture,bindings=row.entry.bindings})
end
-- All starts classify household/NPC participants without altering gameplay groups.
-- A caller can additionally require a specific membership at startup.
local function group_request(row,id)
 local expected=row.expected_group_id or 'any'
 if row.from_picker then expected=assert(row.picker_groups[id])end
 return 'SceneZOI.API.CheckGroup',P.pack(row.token,expected)
end
function M.fail_start(token,reason)
 local row=pending and pending.token==token and pending or background_starts[token]
 if not row then return end
 for id in pairs(row.group_checks)do require('SceneZOI.SimulationRoute').discard(group_request(row,id)) end
 local Sessions=require('SceneZOI.Sessions')
 local code=reason=='gameplay_group_changed'and reason or 'start_failed'
 if row==pending then
  pending=nil;pcall(cfg,'api_start','none')
 else
  background_starts[token]=nil
  local detail=tostring(reason):match('([a-z_]+)$')
  if detail=='session_limit'or detail=='participant_too_far'then code=detail end
 end
 Sessions.release(token)
 if row.from_picker then
  -- Debug starts have no gameplay add-on listening for this failure event.
  local unavailable=reason=='Participant unloaded' or code=='participant_too_far' or code=='gameplay_group_changed'
  pcall(require('SceneZOI.Localization').toast,unavailable and 'A selected Zoi is no longer available. Please choose again.'
    or 'Session entry failed. The diagnostic records contain the reason.')
 end
 emit_failure(row,code,tostring(reason))
end
function M.context(token,fields)
 if not token then return nil end
 local row=assert(pending and pending.token==token and pending.stage=='ui'and pending,'Unknown/expired add-on start')
 assert(fields[4]==row.entry.initiator and fields[5]==row.entry.node,'Add-on start identity changed')
 local assignments={};for role,id in pairs(row.entry.bindings)do assignments[#assignments+1]=role..':'..id end;table.sort(assignments)
 assert(fields[6]==table.concat(assignments,'+')and (fields[7]or 'none')==(row.entry.furniture or 'none'),'Add-on start roster/context changed')
 assert((fields[9]or 'none')==(row.entry.furniture_pair_id or 'none'),'Add-on furniture pair changed')
 return row
end
function M.created(row,current)
 if not row then return end
 require('SceneZOI.Sessions').transfer(row.token,current.token)
 row.status={phase='preparing',session_id=current.token}
 background_starts[row.token]=nil
 if pending==row then pending=nil;pcall(cfg,'api_start','none')end
end
function M.has_pending()return pending~=nil end
function M.group_reply(actor,content)
 local f=P.unpack(content);if not f then return end
 local row=pending and pending.token==f[1]and pending or background_starts[f[1]];if not row then return end
 local id=P.id(actor:GetEntityId());if row.group_checks[id]~=false then return end
 if f[2]~='matched'then M.fail_start(row.token,'gameplay_group_changed');return end
 row.group_checks[id]=true
 if f[3]=='household'then row.has_household=true end
end
local function owned(req)
 local r=runtime();local s=r.snapshot(req.arguments.session_id)
 assert(s and s.id==req.arguments.session_id,'session_not_found')
 assert(r.is_addon_owner(req.addon_id,req.client_id,s.id),'session_not_owned')
 return s
end
local function roster(args)
 if args.participants==nil then return nil end
 V.array(args.participants,32);assert(#args.participants>=1,'At least one participant is required')
 local rows,seen={},{}
 for _,id in ipairs(args.participants)do
  assert(type(id)=='string'and id:match('^%d+$')and not seen[id],'Invalid/duplicate participant ID');seen[id]=true
  rows[#rows+1]=require('SceneZOI.Traits').capture(assert(runtime().actors[id],'Participant is not loaded'))
 end
 return rows
end
local function appearance(value,ids)
 if value==nil then return nil end
 assert(V.object(value),'Expected appearance selections by participant ID')
 local known,count,selections={},0,{}
 for _,id in ipairs(ids)do known[id]=true end
 for id,spec in pairs(value)do
  assert(type(id)=='string'and id:match('^%d+$')and known[id],'participant_not_found')
  count=count+1
  selections[id]=require('SceneZOI.VariantData').validate_selection(spec)
 end
 assert(count<=#ids,'Too many appearance selections')
 return selections
end
local function profile(args)
 if args.furniture_pair_id then V.id(args.furniture_pair_id);assert(args.furniture_id,'A furniture pair requires a furniture ID')end
 if args.furniture_id then
  assert(type(args.furniture_id)=='string'and args.furniture_id:match('^%d+$'),'Invalid furniture ID')
  local selected,pair=require('SceneZOI.Furniture').available(args.furniture_id,args.furniture_pair_id,args.participants)
  assert(selected,'furniture_unavailable');return selected,pair
 end
end
local function find(args,data,row)
 local q=Search.criteria(data.metadata,args.search);local people=roster(args);local furniture=profile(args)
 assert(not furniture or people,'Furniture queries require participants')
 local report=MatchDiagnostics.new()
 local rows=Search.find(data,q,people,furniture,args.bindings,report)
 if #rows==0 then row.match=report:summary(people,furniture,args.bindings)end
 return rows
end
local function start(actor,req,row,data,preflight)
 local args=req.arguments
 V.fields(args,{'participants','initiator','furniture_id','furniture_pair_id','scene_id','search','session_restrictions','context','bindings','appearance','start_mode','background','expected_group_id','placement','check_start_distance','lifetime','goals','restrictions','auto_restrictions','end_policy','post_completion_stay_seconds','skip_post_completion_stay_after_manual','task_progress_multiplier','stages','stage_progress','required_stages','stage_preferences','stage_priorities','variety_groups','auto_speed'},{'participants','initiator'})
 local expected=args.expected_group_id
 if expected~=nil and expected~='none' then
  -- Native group IDs are positive signed 64-bit integers. Keep the wire
  -- value textual so JSON numbers cannot round an ID to a different group.
  assert(type(expected)=='string'and expected:match('^[1-9]%d*$')and
   (#expected<19 or #expected==19 and expected<='9223372036854775807'),'Invalid expected_group_id')
 end
 if args.background~=nil then V.boolean(args.background)end
 if args.check_start_distance~=nil then
  assert(preflight,'check_start_distance requires validate_start');V.boolean(args.check_start_distance)
 end
 local autonomous=req.operation=='start_autonomous_scene'or preflight and args.start_mode=='start_autonomous_scene'
 if not autonomous then for _,field in ipairs(Plan.fields)do assert(args[field]==nil,'Plan fields require start_autonomous_scene')end end
 local background=args.background==true or autonomous
 if not background then
  assert(not runtime().snapshot()and not pending,'session_already_running')
  assert(not require('SceneZOI.Autosave').restoring(),'restore_pending')
  local controller=UE.UGameplayStatics.GetPlayerController(actor,0)
  assert(controller and P.id(controller:GetCharacterEntityId())==args.initiator,'initiator_not_controlled')
 end
 local placement=M.placement(args.placement)
 local people=assert(roster(args));local member=false;for _,person in ipairs(people)do if person.id==args.initiator then member=true end end;assert(member,'Initiator must participate')
 local ids={};for _,person in ipairs(people)do ids[#ids+1]=person.id end
 local selections=appearance(args.appearance,ids)
 assert(not require('SceneZOI.SaveBridge').restore_waiting(),'restore_pending')
 local furniture,selected_pair=profile(args)
 local spot_ids=selected_pair and selected_pair.spots
 assert(not require('SceneZOI.SaveBridge').overlaps(ids,args.furniture_id,spot_ids),'restore_pending')
 local Sessions=require('SceneZOI.Sessions')
 if args.furniture_id then assert(not Sessions.furniture_holder(args.furniture_id,spot_ids),'furniture_unavailable')end
 for _,id in ipairs(ids)do assert(not Sessions.holder(id),'participant_busy')end
 -- Backward compatibility with add-ons that use session_restrictions on the original start operations.
 local restrictions=Search.criteria(data.metadata,args.restrictions or args.session_restrictions)
 local search=Search.criteria(data.metadata,args.search)
 local spec=autonomous and Plan.parse(args,data.tasks.definitions,ids,data.metadata)or nil
 local lifetime=M.lifetime(args.lifetime,spec)
 local mode=preflight and(args.start_mode or(args.scene_id and 'start_scene'or 'start_at_hub'))or req.operation
 assert(mode=='start_at_hub'or mode=='start_scene'or mode=='start_random_scene'or mode=='start_autonomous_scene','Invalid start mode')
 if mode=='start_at_hub'then search.starting_hub_only=true end
 local named=mode=='start_scene'or autonomous and args.scene_id~=nil
 local report=MatchDiagnostics.new(named and args.scene_id)
 local rows=Search.find(data,search,people,furniture,args.bindings,report);local allowed={}
 for _,candidate in ipairs(rows)do
  local node=data.nodes[candidate.scene_id]
  if named and candidate.scene_id~=args.scene_id then report:reject('scene_id')
  elseif not Search.allowed(data.nodes,node,restrictions)then report:reject('restrictions',candidate.scene_id)
  elseif spec and spec.auto_restrictions and not Search.allowed(data.nodes,node,spec.auto_restrictions)then report:reject('auto_restrictions',candidate.scene_id)
  else allowed[#allowed+1]=candidate end
 end
 if named then V.id(args.scene_id)end
 if #allowed==0 then row.match=report:summary(people,furniture,args.bindings)end
 local chosen
 if autonomous then chosen=Plan.pick_entry(data,spec,allowed,people,restrictions)
 else chosen=assert(Search.random(allowed),'no_matching_scenes')end
 if args.context then assert(V.object(args.context)and #J.encode(args.context)<=4096,'Invalid/oversized add-on context')end
 local pair_id=selected_pair and selected_pair.id
 if preflight and args.furniture_id then require('SceneZOI.Furniture').prepare(args.furniture_id,data.nodes[chosen.scene_id],pair_id)end
 if background and args.check_start_distance~=false then
  runtime().check_start_distance(data.nodes[chosen.scene_id],chosen.bindings,placement.max_start_distance_cm,args.furniture_id)
 end
 if preflight then return {valid=true,scene_id=chosen.scene_id,bindings=V.copy(chosen.bindings),
  anchor_participant_id=chosen.bindings[data.nodes[chosen.scene_id].anchor_participant],
  furniture_pair_id=pair_id,reservation=false,assets_checked=false,startup_rechecks=true,
  route_uncertain=spec and spec.route_uncertain or nil}end
 serial=serial+1;row.token='api.'..os.time()..'.'..serial;row.age=0;row.retry=1;row.stage='checking_groups';row.group_checks={}
 row.expected_group_id=expected
 local reserved,reason=Sessions.reserve(row.token,ids,args.furniture_id,spot_ids);assert(reserved,reason)
 for _,p in ipairs(people)do row.group_checks[p.id]=false end
 row.entry={initiator=args.initiator,node=chosen.scene_id,bindings=chosen.bindings,furniture=args.furniture_id,furniture_pair_id=pair_id,api_token=row.token}
 row.restrictions=restrictions;row.context=V.copy(args.context);row.appearance=selections;row.status={phase='accepted',scene_id=chosen.scene_id}
 row.placement,row.lifetime,row.plan=placement,lifetime,spec
 if background then background_starts[row.token]=row else pending=row end
 -- Ensure the caller receives start failures/end events even without a subscription.
 local sk=req.addon_id..'|'..req.client_id..'|'..P.id(actor:GetEntityId())
 if not subscribers[sk]then subscribers[sk]={addon_id=req.addon_id,client_id=req.client_id,actor=actor,names={['*']=true}}end
 return {accepted=true,scene_id=chosen.scene_id,start_request_id=req.request_id,furniture_pair_id=pair_id,autonomous=autonomous or nil,
  stages=spec and spec.stage_count or nil,route_uncertain=spec and spec.route_uncertain or nil}
end
local function execute(actor,req,row)
 local args=req.arguments;local op=req.operation
 if op=='queue_speech' or op=='get_speech' or op=='cancel_speech' or op=='finish_speech' then
  local session=runtime().api_session(args.session_id)
  return require('SceneZOI.Speech').request(session,req,subscriber_key(req,actor),
   runtime().is_addon_owner(req.addon_id,req.client_id,session.token),runtime().actors)
 end
 local handled,result=Services.execute(actor,req)
 if handled then
  -- AUTO registrations can affect zero or many sessions. Each changed session
  -- emits its own appearance event once the decision has committed.
  if runtime().api_control_event and not op:match('^get_')and op~='renew_integration'and op~='register_integration'
   and op~='set_participant_auto_rule'and op~='remove_participant_auto_rule'then runtime().api_control_event(req)end
  return result
 end
 -- Backward compatibility with add-ons that read maximum_sessions as the single focused session limit.
 if op=='get_version'then return {api_version=1,runtime_build=C.build,instance_id=instance,maximum_sessions=1,maximum_npc_sessions=C.max_npc_sessions,features={participant_picker=1,participant_picker_proximity=1,preserve_gameplay_group=1,preserve_groups_by_default=1,require_ungrouped=1,session_speech=1,panel_actions=1,panel_action_layouts=1,panel_action_presentation=1,participant_policy_toggle_scopes=1,panel_policy_actions=true,participant_policies=1,participant_policy_delegation=1,participant_policy_action_scope=1,participant_policy_pair_scope=1,participant_policy_player_scope=1,participant_policy_pair_default=1,participant_auto_rules=1,stop_session_display_reason=1,partner_picker=1,partner_picker_candidate_filter=1,preflight_start_distance=1,autonomous_scenes=1,autonomous_stages=1,autonomous_stage_progress=1,autonomous_post_completion_stay=1,autonomous_stage_priorities=1,autonomous_auto_restrictions=1,autonomous_joint_goal_routes=1,autonomous_manual_completion_exit=1,autonomous_auto_speed_minimum=1,session_registry=1,event_scopes=1,background_sessions=1,placement=1,session_lifetimes=1,scene_metadata=1,scene_search=1,session_restrictions=1,events=2,explicit_bindings=1,preflight=1,furniture_discovery=1,exact_furniture_search=1,furniture_pairs=1,shared_interaction_menu=1,session_results=1,integration_leases=1,live_controls=1,presentation_overrides=1,facial_poses=1,head_attachments=1,appearance_variants=1,attachment_variant_overrides=1,attachment_variant_replace_existing=1,addon_data=1,session_start_origin=1,scene_identity=1}}end
 if op=='open_participant_picker'then
  local viewer=P.id(actor:GetEntityId())
  assert(require('SceneZOI.Controller').controlled_id(runtime().actors)==viewer,'initiator_not_controlled')
  assert(not pending and not runtime().is_active(),'session_already_running')
  local options=require('SceneZOIStarter.PickerRules').request(args,viewer)
  local function finished(result)
   if not row.picker then return end
   row.picker=nil
   result.name='participant_picker_finished'
   result.request_id=req.request_id
   row.status={phase='completed',result=result}
   deliver(actor,'SceneZOI.API.Event',{api_version=1,instance_id=instance,addon_id=req.addon_id,client_id=req.client_id,event=result})
  end
  row.picker=require('SceneZOIStarter.Entry').open_picker(actor,options,finished)
  row.status={phase='picking'}
  return {accepted=true}
 end
 if op=='cancel_participant_picker'then
  V.fields(args,{'picker_request_id'},{'picker_request_id'})
  local k=V.copy(req);k.request_id=V.id(args.picker_request_id)
  local target=cache[key(k,P.id(actor:GetEntityId()))]
  assert(target and target.picker,'request_not_found')
  require('SceneZOIStarter.Entry').cancel_picker(target.picker)
  return {cancelled=true}
 end
 if op=='open_partner_picker'then
  V.fields(args,{'candidate_ids'})
  local candidates
  if args.candidate_ids~=nil then
   V.array(args.candidate_ids,1024);candidates={}
   for _,id in ipairs(args.candidate_ids)do
    assert(type(id)=='string'and id:match('^[1-9]%d*$'),'Invalid candidate ID')
    candidates[id]=true
   end
  end
  assert(require('SceneZOI.Controller').controlled_id(runtime().actors)==P.id(actor:GetEntityId()),'initiator_not_controlled')
  assert(not runtime().is_active(),'session_already_running')
  local function finished(code,partner)
   if code=='selected'and candidates and not candidates[partner]then code,partner='partner_ineligible',nil end
   local event={name='partner_picker_finished',request_id=req.request_id,code=code,partner_id=partner}
   deliver(actor,'SceneZOI.API.Event',{api_version=1,instance_id=instance,addon_id=req.addon_id,client_id=req.client_id,event=event})
  end
  require('SceneZOIStarter.Entry').open_partner(actor,finished)
  return {opened=true}
 end
 if op=='subscribe'or op=='unsubscribe'then
  V.fields(args,{'events','scope'});local sk=req.addon_id..'|'..req.client_id..'|'..P.id(actor:GetEntityId())
  if op=='unsubscribe'then subscribers[sk]=nil;return {subscribed=false}end
  V.array(args.events or {'*'},32);local names={};for _,n in ipairs(args.events or {'*'})do if n~='*'then V.id(n)end;names[n]=true end
  -- Backward compatibility with subscriptions made before scope was added.
  local scope=args.scope or 'focused';assert(scope=='focused'or scope=='owned'or scope=='all','Invalid subscription scope')
  subscribers[sk]={addon_id=req.addon_id,client_id=req.client_id,actor=actor,names=names,scope=scope};return {subscribed=true,scope=scope,event_cursor=cursor,session=runtime().snapshot()or J.null}
 end
 if op=='get_session'then
  V.fields(args,{'session_id'});local s=runtime().snapshot(args.session_id);if args.session_id then assert(s and s.id==args.session_id,'session_not_found')end;return {session=s or J.null,event_cursor=cursor}
 end
 if op=='list_sessions'then V.fields(args,{});return {sessions=runtime().snapshots(),event_cursor=cursor}end
 if op=='set_auto_mode'then
  V.fields(args,{'session_id','enabled'},{'session_id','enabled'});V.boolean(args.enabled);owned(req)
  return runtime().set_auto_mode(args.session_id,args.enabled)
 end
 if op=='renew_session'then
  V.fields(args,{'session_id'},{'session_id'});owned(req);runtime().renew_session(args.session_id);return {renewed=true}
 end
 if op=='get_request_status'then
  V.fields(args,{'request_id'},{'request_id'});local k=V.copy(req);k.request_id=args.request_id;local r=assert(cache[key(k,P.id(actor:GetEntityId()))]or latest[request_key(k)],'request_not_found');return V.copy(r.status or {phase='completed',response=r.response})
 end
 if op=='stop_session'then
  V.fields(args,{'session_id','display_reason'},{'session_id'});owned(req)
  local session=runtime().api_session(args.session_id)
  local display_reason=V.stop_display_reason(args.display_reason)
  if session.stopping then return {accepted=true} end -- Preserve the original stop and its author.
  session.stop_display_reason=display_reason
  session.stop_origin={addon_id=req.addon_id,client_id=req.client_id,reason='creator_stop'}
  runtime().stop('ok',args.session_id)
  return {accepted=true}
 end
 if op=='navigate_to_scene'then
  V.fields(args,{'session_id','scene_id'},{'session_id','scene_id'});owned(req);V.id(args.scene_id)
  return runtime().navigate_to(args.session_id,args.scene_id)
 end
 if op=='cancel_start'then
  V.fields(args,{'start_request_id'},{'start_request_id'})
  local target
  local function mine(candidate)return candidate and candidate.req.addon_id==req.addon_id and candidate.req.client_id==req.client_id and candidate.req.request_id==args.start_request_id end
  if mine(pending)then target=pending end
  for _,candidate in pairs(background_starts)do if mine(candidate)then target=candidate end end
  assert(target,'request_not_found')
  M.fail_start(target.token,'Cancelled by its add-on');return {accepted=true}
 end
 local data=Catalog.get_snapshot()
 if op=='find_furniture'then
  V.fields(args,{'origin_id','radius_m','scene_id','include_unavailable','participants','furniture_id'},{'origin_id'})
  if args.participants then roster(args)end
  return require('SceneZOI.Furniture').find(args,runtime().actors,data)
 end
 if op=='validate_start'then
  local ok,value=pcall(start,actor,req,row,data,true)
  if ok then return value end
  local message=tostring(value);local code=message:match('([a-z_]+)$')or 'invalid_request'
  local known={session_already_running=true,restore_pending=true,initiator_not_controlled=true,no_matching_scenes=true,furniture_unavailable=true,participant_busy=true,participant_too_far=true,goal_unreachable=true,required_stage_unavailable=true,participant_not_found=true,task_not_found=true,task_provider_unavailable=true}
  return {valid=false,code=known[code]and code or 'invalid_request',message=message,reservation=false}
 end
 if op=='get_definitions'then V.fields(args,{});return {tags=V.copy(data.metadata.tags),actions=V.copy(data.metadata.actions),tasks=V.copy(data.tasks.definitions),content_ratings={'GENERAL','SUGGESTIVE','EXPLICIT'}}end
 if op=='get_scene'then
  V.fields(args,{'scene_id'},{'scene_id'});local node=Catalog.get(args.scene_id)
  local view=Catalog.public_node(node);view.scene_identity=V.copy(node._scene_identity);return view
 end
 if op=='find_scenes'or op=='choose_random_scene'then
  V.fields(args,{'participants','furniture_id','furniture_pair_id','search','bindings'});local rows=find(args,data,row)
  if op=='find_scenes'then return {scenes=rows,count=#rows}end
  return {scene=Search.random(rows)or J.null,count=#rows}
 end
 if op=='start_scene'or op=='start_random_scene'or op=='start_at_hub'or op=='start_autonomous_scene'then return start(actor,req,row,data)end
 error('unknown_operation')
end
function M.receive(actor,content)
 local ok,req=pcall(J.decode,content,65536)
 if not ok then Trace.rejected(actor,nil,instance,'invalid_json',content);return end
 local valid=pcall(function()
  V.fields(req,{'api_version','addon_id','client_id','request_id','operation','arguments','expected_instance_id'},{'api_version','addon_id','client_id','request_id','operation'})
  for _,k in ipairs({'addon_id','client_id','request_id','operation'})do V.id(req[k])end
  assert(V.object(req.arguments or {}),'Invalid arguments')
 end)
 if not valid then Trace.rejected(actor,req,instance,'invalid_envelope',content);return end
 Diagnostics.note_addon(req.addon_id)
 local endpoint_id=P.id(actor:GetEntityId())
 local k=key(req,endpoint_id);local old=cache[k]
 if old and old.raw==content then
  Trace.response(req,old.response,endpoint_id,deliver(actor,'SceneZOI.API.Response',old.response),true);return
 end
 local response={api_version=1,instance_id=instance,addon_id=req.addon_id,client_id=req.client_id,request_id=req.request_id}
 if old then
  response.ok=false;response.code='request_id_reused'
  Trace.response(req,response,endpoint_id,deliver(actor,'SceneZOI.API.Response',response));return
 end
 local row={req=req,actor=actor,raw=content};req.arguments=req.arguments or {}
 local success,value=pcall(function()assert(req.api_version==1,'unsupported_api_version');assert(not req.expected_instance_id or req.expected_instance_id==instance,'host_changed');return execute(actor,req,row)end)
 response.ok=success
 if success then response.result=value;response.code='ok'
 else
  local message=tostring(value);response.message=message
  local known={picker_busy=true,picker_unavailable=true,session_not_found=true,session_not_owned=true,session_not_ready=true,session_already_running=true,navigation_locked=true,speed_locked=true,participant_busy=true,session_limit=true,participant_too_far=true,goal_unreachable=true,required_stage_unavailable=true,session_has_no_plan=true,
   no_matching_scenes=true,scene_restricted=true,initiator_not_controlled=true,furniture_unavailable=true,incompatible_furniture=true,unsupported_api_version=true,
   unknown_operation=true,request_not_found=true,restore_pending=true,capability_not_granted=true,integration_not_registered=true,invalid_capability=true,panel_action_limit=true,participant_not_found=true,task_not_found=true,task_provider_unavailable=true,outfit_item_not_found=true,effect_already_exists=true,host_changed=true,integration_limit=true,attachment_limit=true,expression_set_not_found=true,expression_context_not_found=true,incompatible_expression_set=true,facial_pose_not_found=true,incompatible_facial_pose=true}
  known.attachment_variant_not_found,known.attachment_variant_incompatible,known.attachment_override_limit=true,true,true
  known.participant_policy_unavailable,known.participant_policy_conflict=true,true
  local candidate=message:match('([a-z_]+)$')
  response.code=known[candidate]and candidate or 'invalid_request'
  if (req.operation=='open_partner_picker' or req.operation=='open_participant_picker') and candidate=='game_paused'then
   response.code='game_paused';response.message=require('SceneZOI.Localization').text('Paused with the game clock')
  end
  if message:find('Scene is restricted for this session',1,true)then response.code='scene_restricted'end
 end
 row.response=response;cache[k]=row;order[#order+1]=k;latest[request_key(req)]=row
 while #order>256 do
  local oldest=table.remove(order,1);local gone=cache[oldest]
  if gone and gone.picker then order[#order+1]=oldest
  elseif gone and(not pending or pending~=gone)then
   cache[oldest]=nil
   if latest[request_key(gone.req)]==gone then latest[request_key(gone.req)]=nil end
  end
 end
 Trace.response(req,response,endpoint_id,deliver(actor,'SceneZOI.API.Response',response),false,row.match)
 row.match=nil
end
-- Bounded on purpose: anything without a player panel needs a finite life.
-- The picker with the controlled Zoi unselected: the background path an add-on uses, nobody to answer to.
function M.start_from_picker(actor,ids,chosen,furniture,pair_id,groups)
 -- Check each membership observed at confirmation. The participants can belong to different groups.
 local expected={}
 for i,id in ipairs(ids)do
  local value=groups and groups[i]
  assert(value=='none' or type(value)=='string' and value:match('^[1-9]%d*$'),'Invalid picker membership')
  expected[id]=value
 end
 local req={api_version=1,addon_id='scenezoi.picker',client_id='picker',request_id='picker.'..os.time()..'.'..math.random(1,1073741823),operation='start_scene',
  arguments={participants=J.array(ids),initiator=ids[1],background=true,scene_id=chosen.node,bindings=chosen.bindings,furniture_id=furniture,furniture_pair_id=pair_id,placement={max_start_distance_m=100}}}
 return start(actor,req,{req=req,actor=actor,origin_id=ids[1],from_picker=true,picker_groups=expected},Catalog.get_snapshot())
end
function M.placement(value)
 local out={max_start_distance_cm=C.background_max_start_distance_cm,exit='restore'}
 if value==nil then return out end
 V.fields(value,{'max_start_distance_m','exit'})
 if value.max_start_distance_m~=nil then V.number(value.max_start_distance_m,0,100);out.max_start_distance_cm=value.max_start_distance_m*100 end
 if value.exit~=nil then assert(value.exit=='restore'or value.exit=='stay','Invalid exit position policy');out.exit=value.exit end
 return out
end
function M.lifetime(value,spec)
 if value==nil then
  local seconds=C.background_default_seconds
  -- A plan asked to run longer than the default must not be cut short by it. Pauses count against this.
  if spec and spec.end_policy.type=='duration'then seconds=math.max(seconds,math.min(C.background_max_seconds,spec.end_policy.seconds*1.5+60))end
  return {deadline_seconds=seconds}
 end
 V.fields(value,{'deadline_seconds','lease_seconds'})
 assert((value.deadline_seconds==nil)~=(value.lease_seconds==nil),'Choose a deadline or an owner lease')
 if value.deadline_seconds then V.number(value.deadline_seconds,1,C.background_max_seconds);return {deadline_seconds=value.deadline_seconds}end
 V.number(value.lease_seconds,1,C.background_max_seconds);return {lease_seconds=value.lease_seconds}
end
function M.boot()
 cache,order,subscribers,pending,serial={},{},{},nil,0;cursor=0
 background_starts={}
 Control.reset()
 require('SceneZOI.ParticipantAutoRules').reset()
 instance='host.'..os.time()..'.'..math.random(1,1073741823)
 Diagnostics.boot(instance)
 cfg('api_start','none');cfg('api_start_result','none')
 if handle then Events.unsubscribe(handle)end
 handle=Events.subscribe('*',function(event,recipient)
  cursor=cursor+1;event.event_cursor=cursor
  event.api_version=1;event.instance_id=instance;event.session_id=event.id
  revive_subscribers()
  if recipient then
   local sub=targeted_subscriber(recipient,event)
   if sub then event_to(sub,event,true)end
   return
  end
  for _,sub in pairs(subscribers)do event_to(sub,event)end
  if event.request_id then
   for _,row in pairs(cache)do if row.status and row.status.session_id==event.id then row.status={phase=event.phase,session_id=event.id,event=event.name,code=event.code}end end
  end
 end)
 return instance
end
local function groups_ready(row)
 for _,done in pairs(row.group_checks)do if not done then return false end end
 return true
end
local function check_groups(row)
 for id,done in pairs(row.group_checks)do if not done then
  local actor=runtime().actors[id];if not actor then M.fail_start(row.token,'Participant unloaded');return false end
  require('SceneZOI.SimulationRoute').send(actor,group_request(row,id))
 end end
 return true
end
local function update_background(dt)
 local rows={};for _,row in pairs(background_starts)do rows[#rows+1]=row end
 for _,row in ipairs(rows)do
  row.age=row.age+dt;row.retry=row.retry+dt
  if row.age>15 then M.fail_start(row.token,'Start bridge timed out')
  else
   if groups_ready(row)then
    local ok,err=pcall(runtime().start_background,row)
    if not ok then M.fail_start(row.token,err)end
   elseif row.retry>=.5 then row.retry=0;check_groups(row)end
  end
 end
end
local function update(dt)
 update_background(math.max(tonumber(dt)or 0,0))
 if not pending then return end
 local row=pending;row.age=row.age+math.max(tonumber(dt)or 0,0);row.retry=row.retry+math.max(tonumber(dt)or 0,0)
 if row.age>15 then M.fail_start(row.token,'Start bridge timed out');return end
 if runtime().snapshot()then M.fail_start(row.token,'Another session started');return end
 if row.stage=='checking_groups'then
  if groups_ready(row)then row.stage='ui';cfg('api_start',P.encode(J.encode({token=row.token,entry=row.entry})))
  elseif row.retry>=.5 then
   row.retry=0
   check_groups(row)
  end
 elseif row.stage=='ui'then
  local raw=cfg('api_start_result');local encoded=raw and raw:match('([0-9a-f]+)')
  -- cfg_load may return a JSON wrapper; extract only its value.
  if raw and raw:sub(1,1)=='{'then local ok,v=pcall(J.decode,raw);encoded=ok and v.value or nil end
  local text=encoded and P.decode(encoded);local ok,v=pcall(J.decode,text or '')
  if ok and v.token==row.token and v.started==false then M.fail_start(row.token,v.message or 'Controls declined the start')end
 end
end
function M.tick(dt)
 local ok,err=pcall(update,dt)
 if not ok and pending then M.fail_start(pending.token,tostring(err))end
end
return M
