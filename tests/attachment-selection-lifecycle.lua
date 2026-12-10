package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path
local V=require('SceneZOI.DataValidation')
local loaded,created,restored,entered={}, {}, {}, {}
local unavailable,restore_failure,waiting_mesh,ordinary_pending
local covering, missing_patch
local function no_operation()end
local noop={load=function()return {}end,prepare=function()return true end,ready=function()return not ordinary_pending end,
 enter=no_operation,sample=no_operation,guard=no_operation,restore=no_operation,leave_node=no_operation,status=function()return 'ready'end}
for _,name in ipairs({'Gaze','Expressions','Sfx','Voices','VoiceResponses','CompletionEffects','TaskActions'})do
 package.loaded['SceneZOI.'..name]=noop
end
package.loaded['SceneZOI.Diagnostics']={record=no_operation}
package.loaded['SceneZOI.Traits']={capture=function(actor)return {body=actor.body}end,
 matches=function(requirement,traits)return requirement.body==traits.body end}
package.loaded['SceneZOI.BodyRegion']={attachment_covered=function()return covering==true end,guard_clothing=function()return 0 end}
package.loaded['SceneZOI.Attachment']={
 can_handoff_coverage=function() return false end,
 load=function(node,duration)
  local mesh=node.attachment.mesh
  assert(mesh~=unavailable,'Missing selected mesh')
  loaded[#loaded+1]=mesh
  return mesh,nil,duration
 end,
 prepare=function(context,actor)
  assert(context.attachment_duration==3,'Attachment host lost the validated handoff duration')
  if context.node.attachment.mesh==missing_patch then
   -- The native adapter suppresses an optional presentation when it cannot
   -- install a safe coverage patch, while reporting ordinary readiness.
   context.coverage_unavailable=true
   return true
  end
  if context.node.attachment.mesh==waiting_mesh then
   context.attachment_wait='material_slot_1'
   return false
  end
  if not context.attachment then
   context.attachment={actor=actor,mesh=context.attachment_asset}
   created[#created+1]=context.attachment
  end
  return true
 end,
 ready=function()return true end,enter=function(context)entered[#entered+1]=context.node.attachment.mesh end,sample=no_operation,guard=no_operation,
 restore=function(context)
  local mesh=context.node.attachment.mesh
  if mesh==restore_failure then restore_failure=nil;error('Transient old replacement cleanup failure')end
  if context.attachment then
   context.attachment.destroyed=true
   restored[#restored+1]=mesh
   context.attachment=nil
  end
 end,
 status=function()return 'ready'end,
}
local Host=require('SceneZOI.Subsystems')
local first={id='1',role='first',body='male',actor={body='male'},removed_slots={}}
local second={id='2',role='second',body='male',actor={body='male'},removed_slots={}}
local function spec(role,mesh,region)
 return {participant=role,mesh=mesh,socket='pelvis',reference_bone='pelvis',retain_for_session=true,
  body_profile=region and 'test.region' or nil,_selection_slot=region and 'body_region' or nil}
end
local node={id='test.entry',duration=3,anchor_participant='first',tracks={first='a',second='b'},participants={first={body='male'},second={body='male'}},
 attachments={['test.original.first']=spec('first','original',true),
              ['test.original.second']=spec('second','second',true),
              ['test.prop']=spec('first','prop',false)},
 _attachment_slots={first={body_region='test.original.first'},second={body_region='test.original.second'}}}
local session={node=node,duration=3,participants={first,second},bindings={first=first,second=second},retained_subsystems={}}
local host=Host.new(session,Host.load(node,3));assert(host:prepare(session))
assert(#created==3 and #restored==0)
local original=session.retained_subsystems['attachment:test.original.first']
local other=session.retained_subsystems['attachment:test.original.second']
local prop=session.retained_subsystems['attachment:test.prop']
local next_node=V.copy(node);next_node.id='test.changed';next_node.attachments={['test.large.first']=spec('first','large',true)}
next_node._attachment_slots.first.body_region='test.large.first'
local replacements=Host.load(next_node,3,session)
assert(replacements.retiring['attachment:test.original.first']==original and #restored==0,
 'Preloading a replacement must retain the currently visible provider')
host:leave_node();local next_host=Host.new(session,replacements)
session.node=next_node
assert(original.restored and #restored==1 and restored[1]=='original')
assert(session.retained_subsystems['attachment:test.original.first']==nil)
assert(next_host:prepare(session) and #created==4)
assert(session.retained_subsystems['attachment:test.original.second']==other and
       session.retained_subsystems['attachment:test.prop']==prop,
 'Changing one participant replacement must preserve the other participant and ordinary retained props')
local large=session.retained_subsystems['attachment:test.large.first']

-- Selecting the same provider reuses its component and updates only node resources.
local same_node=V.copy(next_node);same_node.id='test.same'
local same_host=Host.new(session,Host.load(same_node,3,session));session.node=same_node
assert(same_host:prepare(session) and #created==4 and #restored==1)
assert(session.retained_subsystems['attachment:test.large.first']==large)

-- Invalid destinations fail during read-only preload, leaving active resources available.
local missing=V.copy(same_node);missing.id='test.missing';missing.attachments['test.large.first'].mesh='missing'
unavailable='missing'
assert(not pcall(Host.load,missing,3,session) and not large.restored and #restored==1)
unavailable=nil

-- A managed provider can change its asset under a stable attachment ID.
local changed=V.copy(same_node);changed.id='test.revised';changed.attachments['test.large.first'].mesh='revised'
local revision=Host.load(changed,3,session)
assert(revision.retiring[large.key]==large)
restore_failure='large'
assert(not pcall(Host.new,session,revision))
assert(session.retained_subsystems[large.key]==large and not large.restored,
 'A failed outgoing cleanup retains ownership and prevents the new replacement from starting')
local retry=Host.new(session,revision);session.node=changed
assert(large.restored and retry:prepare(session) and #created==5)

-- Explicitly selecting no region replacement must also suppress retained fallbacks.
local disabled=V.copy(changed);disabled.id='test.disabled';disabled.attachments={}
disabled._attachment_slots.first.body_region=false
local disabled_host=Host.new(session,Host.load(disabled,3,session));session.node=disabled
assert(disabled_host:prepare(session) and #created==5)
assert(session.retained_subsystems['attachment:test.large.first']==nil)
assert(session.retained_subsystems[other.key]==other and session.retained_subsystems[prop.key]==prop)

-- Live changes preserve every nonattachment context, including a running completion effect.
local contexts={}
for _,item in ipairs(disabled_host.items)do if item.engine.id~='attachment'then
 contexts[item.key]=item.context;item.context.running_completion=true
end end
local live=V.copy(node);live.id=disabled.id
local live_resources=Host.load(live,3,session)
assert(disabled_host:refresh_appearance(live_resources)==disabled_host);session.node=live
assert(disabled_host:prepare(session)and #created==6)
for _,item in ipairs(disabled_host.items)do if item.engine.id~='attachment'then
 assert(item.context==contexts[item.key]and item.context.running_completion,'Appearance changes restarted a nonattachment engine')
end end
disabled_host:enter_appearance();assert(#entered==3)
local live_original=session.retained_subsystems['attachment:test.original.first']
local revised=V.copy(live);revised.attachments['test.original.first'].mesh='small'
local revised_resources=Host.load(revised,3,session);restore_failure='original'
assert(not pcall(disabled_host.refresh_appearance,disabled_host,revised_resources))
assert(session.retained_subsystems[live_original.key]==live_original and not live_original.restored and #created==6)
disabled_host:refresh_appearance(revised_resources);session.node=revised
assert(disabled_host:prepare(session)and #created==7)
disabled_host:refresh_appearance(Host.load(live,3,session));session.node=live
assert(disabled_host:prepare(session)and #created==8)
assert(session.retained_subsystems[other.key]==other and session.retained_subsystems[prop.key]==prop)
disabled_host:restore();disabled_host:restore()
assert(#restored==#created,'Every created component must be restored exactly once')
local observer=V.copy(node)
observer.attachments={['test.override.first']=spec('first','waiting',false)}
observer.attachments['test.override.first']._integration_variant=true
observer.attachments['test.override.first']._selection_slot='prop'
observer._attachment_slots.first.prop='test.override.first'
local observer_session={node=observer,duration=3,participants={first,second},bindings={first=first,second=second}}
local observer_host=Host.new(observer_session,Host.load(observer,3,observer_session))
waiting_mesh,ordinary_pending='waiting',true
assert(not observer_host:prepare(observer_session) and not observer_host.pending_attachment_override,
 'A normal readiness blocker must retain the normal timeout path even with an observer variant')
ordinary_pending=false
assert(not observer_host:prepare(observer_session))
assert(observer_host.pending_attachment_override.role=='first' and observer_host.pending_attachment_override.slot=='prop',
 'Only the pending observer variant is eligible for attachment rollback after a timeout')
local timeout=observer_host.pending_attachment_override
assert(timeout.code=='attachment_prepare_timeout' and timeout.native_wait=='material_slot_1'
 and timeout.error:find('material_slot_1',1,true) and timeout.attachment_id=='test.override.first'
 and timeout.attachment_mesh=='waiting' and timeout.component_mode=='none',
 'The observer timeout must identify the variant resource and the precise native readiness blocker')
waiting_mesh=nil
assert(observer_host:prepare(observer_session) and not observer_host.pending_attachment_override)
local baseline=V.copy(observer);baseline.attachments={};baseline._attachment_slots.first.prop=nil
observer_host:refresh_appearance(Host.load(baseline,3,observer_session));observer_session.node=baseline
assert(not observer_session.retained_subsystems['attachment:test.override.first'],
 'Releasing a retained observer variant must retire it when the slot has no baseline')

-- A body-region selection made while dressed is visible to its owner but
-- cannot claim a physical attachment until the region is uncovered.
local region_override=V.copy(node)
local region_id='test.observed_region.first'
region_override.attachments={[region_id]=spec('first','alternate_region',true)}
region_override.attachments[region_id].when_undressed=true
region_override.attachments[region_id]._integration_variant=true
region_override._attachment_slots.first.body_region=region_id
local region_session={node=region_override,duration=3,participants={first,second},bindings={first=first,second=second}}
covering=true
local before=#created
local region_host=Host.new(region_session,Host.load(region_override,3,region_session))
assert(region_host:prepare(region_session) and #created==before)
local visible,status=region_host:attachment_presentation(region_id)
assert(not visible and status=='covered','A dormant region override is covered by the resolved outfit')

-- Once uncovered, an integration must yield its slot if its fitted patch
-- cannot be installed. The same authored optional resource still skips safely.
covering=false
missing_patch='alternate_region'
local ready,failure=region_host:prepare(region_session)
assert(not ready and failure.role=='first' and failure.slot=='body_region' and failure.code=='coverage_unavailable',
 'An unavailable fitted patch must restore the next body-region provider')
local ordinary=V.copy(region_override)
ordinary.attachments[region_id]._integration_variant=nil
local ordinary_session={node=ordinary,duration=3,participants={first,second},bindings={first=first,second=second}}
local ordinary_host=Host.new(ordinary_session,Host.load(ordinary,3,ordinary_session))
assert(ordinary_host:prepare(ordinary_session),'A missing authored optional presentation must remain non-fatal')

-- The hidden spare may become invalid between frames or while its owner changes appearance.
local attachment_engine=package.loaded['SceneZOI.Attachment']
local cleanup_ready=false
local cleanup_attempts=0
attachment_engine.sample=function(context) assert(not context.invalid,'Lost hidden mesh') end
attachment_engine.mesh_swap_eligible=function()return true end
attachment_engine.discard_mesh_swap=function(context)
 cleanup_attempts=cleanup_attempts+1
 assert(cleanup_ready,'Transient hidden mesh cleanup failure')
 context.discarded=true
end
local swap_session={node=node,duration=3,participants={first,second},bindings={first=first,second=second}}
local swap_host=Host.new(swap_session,Host.load(node,3,swap_session))
assert(swap_host:prepare(swap_session))
local active=swap_session.retained_subsystems['attachment:test.original.first']
local active_mesh=active.context.attachment
active.context.body_region={}
local spare={item=active, context={invalid=true}, ready=true}
active.mesh_standby=spare
assert(swap_host:sample_mesh_standbys(1)==spare)
swap_host:cancel_mesh_swap(spare)
assert(not active.mesh_standby and not spare.context.discarded and not active_mesh.destroyed)
local alternate=V.copy(node)
alternate.attachments['test.original.first']=nil
alternate.attachments['test.alternate.first']=spec('first','alternate',true)
alternate._attachment_slots.first.body_region='test.alternate.first'
assert(not swap_host:plan_mesh_swap(alternate, first),'Do not allocate another spare until the failed cleanup finishes')
swap_host:leave_node()
local next_swap_host=Host.new(swap_session,Host.load(node,3,swap_session))
assert(next_swap_host:prepare(swap_session) and active.context.attachment==active_mesh)
for _=1,120 do next_swap_host:guard(.005) end
assert(cleanup_attempts==1 and not spare.context.discarded and not active_mesh.destroyed)
next_swap_host:guard(.5)
assert(cleanup_attempts==2 and not spare.context.discarded)
cleanup_ready=true
next_swap_host:guard(1)
assert(cleanup_attempts==3 and spare.context.discarded and next_swap_host:plan_mesh_swap(alternate,first))
local last_spare=active.mesh_standby.context
cleanup_ready=false
assert(not pcall(next_swap_host.restore,next_swap_host) and active_mesh.destroyed and not last_spare.discarded,
 'Exit restores the active component even if it must retry hidden standby cleanup')
cleanup_ready=true
next_swap_host:restore()
assert(last_spare.discarded)

-- A freshly entered active attachment can have zero warm-up frames even
-- when its hidden replacement is ready to commit.
local toggle_session={node=node,duration=3,participants={first,second},bindings={first=first,second=second}}
local toggle_host=Host.new(toggle_session,Host.load(node,3,toggle_session))
assert(toggle_host:prepare(toggle_session))
local toggle=toggle_session.retained_subsystems['attachment:test.original.first']
toggle.context.attachment.ready_frames=0
local plan={item=toggle,context={node={attachment_id='test.alternate.first',attachment=spec('first','alternate',true)},
    attachment={ready_frames=3}},ready=true}
toggle.mesh_standby=plan
attachment_engine.commit_mesh_swap=function(current, standby)
    current.attachment, standby.attachment = standby.attachment, current.attachment
    current.node, standby.node = standby.node, current.node
    return standby
end
attachment_engine.warm_mesh_swap=function(_, standby)
    standby.attachment.ready_frames = standby.attachment.ready_frames + 1
    return standby.attachment.ready_frames >= 3
end
toggle_host:commit_mesh_swap(plan, 1)
assert(not plan.ready, 'Readiness belongs to the mesh that is now hidden')
for i=1,3 do
    assert(not toggle_host:sample_mesh_standbys(1))
    assert(plan.ready == (i == 3), 'Rewarm the outgoing mesh while it is hidden')
end
toggle_host:commit_mesh_swap(plan, 1)
assert(plan.ready and toggle.context.node.attachment_id == 'test.original.first',
    'A warmed reverse swap keeps the fast path')
print('Attachment selection lifecycle passed: deferred retirement, independent owners, stable reuse, missing assets, retained props, and retryable cleanup of active and hidden replacements.')

-- The coverage transfer rekeys only the exact retained wearer and is
-- read-only until the new host takes ownership.
local transfer_session = {node=node,duration=3,participants={first,second},bindings={first=first,second=second}}
local transfer_host = Host.new(transfer_session,Host.load(node,3,transfer_session))
assert(transfer_host:prepare(transfer_session))
local transfer = transfer_session.retained_subsystems['attachment:test.original.first']
local untouched = transfer_session.retained_subsystems['attachment:test.original.second']
local original_attachment = transfer.context.attachment
local retained_body = {}
transfer.context.body_region = retained_body
attachment_engine.can_handoff_coverage = function(context, target, asset)
    return context == transfer.context and target.attachment.participant == 'first'
        and target.attachment.body_profile == 'test.region'
        and (asset == 'handoff' or asset == 'original')
end
local cleared = 0
attachment_engine.clear_pending_handoff = function(context)
    assert(context == transfer.context)
    cleared = cleared + 1
end
local arriving = V.copy(node)
arriving.id = 'test.handoff'
arriving.attachments['test.original.first'] = nil
arriving.attachments['test.handoff.first'] = spec('first','handoff',true)
arriving._attachment_slots.first.body_region = 'test.handoff.first'
local warmed = Host.load(arriving,3,transfer_session)
assert(not warmed.retiring[transfer.key] and original_attachment == transfer.context.attachment and cleared == 0)
transfer_host:leave_node()
transfer_host = Host.new(transfer_session,warmed)
transfer_session.node = arriving
assert(transfer_session.retained_subsystems['attachment:test.original.first'] == nil)
assert(transfer_session.retained_subsystems['attachment:test.handoff.first'] == transfer)
assert(transfer.context.body_region == retained_body and not original_attachment.destroyed and cleared == 1)
assert(transfer_session.retained_subsystems[untouched.key] == untouched)

local fallback = V.copy(node)
fallback.id = arriving.id
transfer_host:refresh_appearance(Host.load(fallback,3,transfer_session))
transfer_session.node = fallback
assert(transfer_session.retained_subsystems['attachment:test.original.first'] == transfer)
assert(not transfer_session.retained_subsystems['attachment:test.handoff.first'] and cleared == 2)
assert(not original_attachment.destroyed and transfer.context.body_region == retained_body)
transfer_host:restore()
assert(original_attachment.destroyed)
print('Coverage handoff lifecycle passed: retained owner, rekeying, fallback refresh, and eventual restore.')
