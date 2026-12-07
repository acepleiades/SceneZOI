-- Same-scene appearance changes use readiness without becoming a new scene visit.
package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;tests/?.lua;'..package.path
local F=require('support.runtime-fixture').new()
local R,P,cfg=F.Runtime,F.Protocol,F.cfg
local V=require('SceneZOI.DataValidation')
local J=require('SceneZOI.Json')
local Sessions=require('SceneZOI.Sessions')
local Catalog=require('SceneZOI.Catalog')
local Subsystems=require('SceneZOI.Subsystems')
local Bodies=require('SceneZOI.TemporaryBody')
local node=V.copy(F.node)
node.participants={first={body='male'},second={body='female'}}
node.appearance={second={body_variant='example.default'}}
Catalog.get=function()return V.copy(node)end
local resolve_calls=0
local skeleton_problem
Catalog.resolve_appearance=function(target,people,selections,candidates)
    resolve_calls=resolve_calls+1
    target._body_variants,target._attachment_slots,target.attachments,target._attachment_override_winners={},{},{},{}
    target._attachment_override_inactive={}
    for _,person in ipairs(people)do
        assert(person.id,'Resolve appearance must see stable IDs before Session.new')
        local requested=selections[person.id]or{}
        local id=requested.body_variant
        if id==nil then id=(target.appearance[person.role]or{}).body_variant end
        if id then target._body_variants[person.role]={id=id,mesh='/Example/Body.Body',_owner='example'}end
        local slots={body_region=false}
        local inactive={}
        for slot,variant in pairs(requested.attachment_variants or{})do
            slots[slot]=variant~=false and variant..'.'..person.role or false
        end
        for slot,stack in pairs((candidates or {})[person.id] or {})do
            for _,selection in ipairs(stack) do
                local reason=selection.replace_existing and (not slots[slot] and 'no_base_attachment' or skeleton_problem)
                if reason then
                    inactive[slot]=inactive[slot] or {}
                    inactive[slot][selection.key]=reason
                else
                    target._attachment_override_winners[person.role] = target._attachment_override_winners[person.role] or {}
                    target._attachment_override_winners[person.role][slot] = selection.key
                    slots[slot]=selection.variant_id..'.'..person.role
                    break
                end
            end
        end
        target._attachment_override_inactive[person.role]=inactive
        target._attachment_slots[person.role]=slots
    end
    return target
end
local bodies_ready,body_rebuild,restore_fail=true,false,false
local restores,prepared,enters,attachment_enters,refreshes,leaves=0,0,0,0,0,0
local failed_override,stalled_override
local newly_visible,post_body_guards=false,0
Bodies.prepare=function()
    prepared=prepared+1
    -- Swapping the body installs native visibility before region guards hide it.
    if not bodies_ready then newly_visible=true end
    return bodies_ready
end
Bodies.guard=function()if body_rebuild then body_rebuild=false;return false end return true end
Bodies.restore=function()restores=restores+1;if restore_fail then error('injected body restore failure')end end
Bodies.status=function()return 'temporary_body=test'end
local load=Subsystems.load
Subsystems.load=function(target,...)
    local body=target._body_variants.second
    assert(not body or body.id~='example.load_failure','injected preflight failure')
    return load(target,...)
end
local make=Subsystems.new
Subsystems.new=function(...)
    local host=make(...)
    host.enter=function()enters=enters+1 end
    host.enter_appearance=function()attachment_enters=attachment_enters+1 end
    host.refresh_appearance=function(self)refreshes=refreshes+1;self.pending_attachment_override=nil;return host end
    host.attachment_presentation=function(_,id)return id~=''end
    local prepare=host.prepare
    host.prepare=function(self,...)
        if failed_override then
            local failure=failed_override
            failed_override=nil
            return false,failure
        end
        if stalled_override then self.pending_attachment_override=stalled_override;return false end
        return prepare(self,...)
    end
    host.leave_node=function()leaves=leaves+1 end
    local guard=host.guard
    host.guard=function(...)
        if newly_visible then newly_visible=false;post_body_guards=post_body_guards+1 end
        return guard(...)
    end
    return host
end
require('SceneZOI.Playback').enter=function(current)current.subsystems:enter()end
local entered,changed=0,0
F.Events.subscribe('node_entered',function()entered=entered+1 end)
F.Events.subscribe('appearance_changed',function()changed=changed+1 end)
F.add_actor(1);F.add_actor(2);R.boot()
local row={token='start.appearance',has_household=true,lifetime={deadline_seconds=600},
    placement={max_start_distance_cm=1500,exit='restore'},req={addon_id='example.addon',client_id='client',request_id='start'},
    restrictions={},appearance={['2']={body_variant='example.body_a'}},
    entry={initiator='1',node='test.node',bindings={first='1',second='2'}}}
assert(Sessions.reserve(row.token,{'1','2'}))
local token=R.start_background(row)
local current=R.api_session(token)
assert(resolve_calls==1 and current.appearance_selections['2'].body_variant=='example.body_a')
assert(current.appearance_selections~=row.appearance)
for _,sent in ipairs(F.sent)do
    if sent.kind=='SceneZOI.Prepare'and sent.id==2 then assert(sent.fields[5]=='1','A selected whole body must remain unmerged')end
end
local record=P.encode(J.encode({token=token,collision=true}))
for id=1,2 do R.save_reply(F.actors[id],P.pack(token,'snapshot',record))end
local journal=J.decode(P.decode(cfg.save_snapshot));cfg.save_ready=P.pack(journal.host,journal.revision,'ready')
R.tick(.05)
bodies_ready=false
for id=1,2 do F.reply(token,id,'ready','female:npc',1)end
R.tick(.05)
assert(R.snapshot(token).phase=='preparing'and prepared>0,'Body readiness must precede playback')
assert(not newly_visible and post_body_guards==1,
    'Attachment masking must run after a body mutation and before this frame is presented')
bodies_ready=true;R.tick(.05)
assert(R.snapshot(token).phase=='playing'and entered==1 and enters==1)

local tasks={sentinel=37}
current.tasks=tasks
local T=require('SceneZOI.Tasks')
T.inspect=function()return{}end;T.progress=function()return{}end;T.snapshot=function()return{}end;T.update=function()end
T.enter_node=function()error('Same-scene refresh must not reenter tasks')end
current.completion_effects={phase='ongoing'}
local effects=current.completion_effects
current.clock.elapsed,current.clock.session_elapsed=1.75,9.75
local original_revision=current.revision
assert(not pcall(R.api_set_appearance,current,{['3']={}}))
assert(not pcall(R.api_set_appearance,current,{['2']={body_variant=true}}))
assert(not pcall(R.api_set_appearance,current,{['2']={body_variant='example.load_failure'}}))
assert(current.revision==original_revision and current.clock.elapsed==1.75 and refreshes==0)
assert(current.appearance_selections['2'].body_variant=='example.body_a','Preflight failure must preserve current selection')

local result=R.api_set_appearance(current,{['2']={attachment_variants={body_region=false,tongue='example.tongue'}}})
assert(result.accepted and current.preparing and refreshes==1)
assert(current.appearance_selections['2'].body_variant=='example.body_a','Omitted fields preserve explicit choices')
assert(current.clock.elapsed==1.75 and current.clock.session_elapsed==9.75 and current.tasks==tasks and current.completion_effects==effects)
assert(leaves==0,'An appearance refresh must not leave completion/voice engines')
local view=R.api_get_appearance(current)
assert(view.appearance['2'].attachment_variants.body_region==false and view.resolved['2'].body_variant=='example.body_a')
assert(view.resolved['2'].attachment_variants.tongue.attachment_id=='example.tongue.second')
view.appearance['2'].body_variant=false
assert(current.appearance_selections['2'].body_variant=='example.body_a','Inspection must return copied selections')
for id=1,2 do F.reply(token,id,'ready','female:npc',current.revision)end
R.tick(.05)
assert(not current.preparing and current.clock.elapsed>=1.75 and current.tasks==tasks and current.completion_effects==effects)
assert(entered==1 and enters==1 and changed==1 and attachment_enters==1,'Resume must enter only attachment engines')

local held,revision=current.clock.elapsed,current.revision
body_rebuild,bodies_ready=true,false
R.tick(.05)
assert(current.preparing and current.clock.elapsed==held,'A spontaneous native rebuild must hold the existing sample')
bodies_ready=true;R.tick(.05)
assert(not current.preparing and current.revision==revision and current.clock.elapsed>=held and entered==1,
    'Spontaneous refresh resume: '..tostring(current.preparing)..'/'..tostring(current.revision)..'/'..tostring(revision)..
    '/'..tostring(current.clock.elapsed)..'/'..tostring(held)..'/'..tostring(entered)..'/'..tostring(current.preparation_stage))

assert(R.api_clear_appearance(current,'2').cleared)
assert(next(current.appearance_selections)==nil and current.node._body_variants.second.id=='example.default')
for id=1,2 do F.reply(token,id,'ready','female:npc',current.revision)end
R.tick(.05)
assert(not current.preparing and current.tasks==tasks and current.completion_effects==effects)
assert(R.api_clear_appearance(current,'2').unchanged,'Clearing an absent override must not prepare again')

local baseline={['2']={attachment_variants={prop='example.baseline'}}}
assert(R.api_set_appearance(current,baseline).accepted)
local function finish()
    for id=1,2 do F.reply(token,id,'ready','female:npc',current.revision)end
    R.tick(.05)
    assert(current.started)
end
finish()
local shadow=assert(loadfile('modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/AddonControl.lua'))()
local Control=require('SceneZOI.AddonControl')
for _,name in ipairs({'attachment_candidates','layer','touch','release','release_layer','register','tick'})do
    Control[name]=shadow[name]
end
local catalog_snapshot=Catalog.get_snapshot
local variant_ids={['example.baseline']={},['example.first']={},['example.second']={}}
Catalog.get_snapshot=function()
    local snapshot=catalog_snapshot()
    snapshot.variants={attachments=variant_ids}
    return snapshot
end
local pid=current.participants[2]
local function status(key)
    return R.api_attachment_variant_overrides(current,key)[1]
end
local function selected()
    return current.node._attachment_slots.second.prop
end
assert(not pcall(R.api_attachment_variant_override,current,'unrelated',pid,'prop','missing'))
assert(selected()=='example.baseline.second' and not current.preparing)
Control.register('first',{'attachments'})
assert(R.api_attachment_variant_override(current,'first',pid,'prop','example.first').accepted)
assert(status('first').phase=='pending' and not status('first').visual_ready)
finish()
assert(status('first').phase=='active' and status('first').visual_ready)
assert(selected()=='example.first.second')
assert(current.appearance_selections['2'].attachment_variants.prop=='example.baseline')
Control.register('second',{'attachments'})
R.api_attachment_variant_override(current,'second',pid,'prop','example.second')
finish()
assert(selected()=='example.second.second' and status('second').phase=='active' and status('first').phase=='inactive')
assert(R.api_attachment_variant_override(current,'second',pid,'prop',nil).accepted)
finish()
assert(selected()=='example.first.second' and status('first').phase=='active' and not status('second'))
R.api_attachment_variant_override(current,'second',pid,'prop','example.second')
local fallback_revision=current.revision
failed_override={role='second',slot='prop',error='injected override attachment readiness failure'}
finish()
assert(current.preparing and current.revision==fallback_revision+1 and status('second').visual_status=='preparation_failed')
finish()
assert(selected()=='example.first.second' and status('first').phase=='active' and current.tasks==tasks and entered==1,
    'A failed observer visual must return to the prior selection within the same scene visit')
R.api_attachment_variant_override(current,'second',pid,'prop','example.second')
stalled_override={role='second',slot='prop',error='Native attachment preparation timed out'}
finish()
assert(current.preparing and current.preparation_stage=='attachment')
stalled_override=nil
current.age=require('SceneZOI.Config').prepare_timeout+1
R.tick(.05)
assert(current.preparing and not current.stopping and status('second').error=='Native attachment preparation timed out')
finish()
assert(selected()=='example.first.second' and status('first').phase=='active' and entered==1,
    'An observer attachment timeout must expose the next selection and keep the scene running')
R.api_attachment_variant_override(current,'second',pid,'prop','example.second')
failed_override={role='second',slot='prop',code='coverage_unavailable',error='scene body has no fitted patch'}
finish();finish()
assert(selected()=='example.first.second' and status('second').visual_status=='preparation_failed')
assert(Control.attachment_candidates(current)['2'].prop[1].variant_id=='example.first')
assert(Control.attachment_candidates(current,nil,nil,'another_pack.compatible_scene')['2'].prop[1].variant_id=='example.second',
    'A coverage failure must not disable a retained preference on a compatible destination')
R.api_attachment_variant_override(current,'second',pid,'prop','example.second')
R.api_attachment_variant_override(current,'second',pid,'prop',nil)
finish()
assert(current.preparing and selected()=='example.first.second','Clear during preparation must be applied before playback resumes')
finish()
Control.tick(13,{current})
R.reconcile_attachment_variants(current,.05)
finish()
assert(selected()=='example.baseline.second' and not status('first') and not status('second'))

Control.register('uniform',{'attachments'})
local before_dormant=current.revision
assert(not pcall(R.api_attachment_variant_override,current,'uniform',pid,'body_region','missing',true))
local dormant=R.api_attachment_variant_override(current,'uniform',pid,'body_region','example.first',true)
local function uniform_status()
    local value=assert(status('uniform'))
    assert(value.replace_existing)
    return value
end
assert(dormant.accepted and dormant.unchanged and current.revision==before_dormant and not current.preparing,
    'A valid empty-slot lease must not interrupt playback')
assert(uniform_status().phase=='inactive' and uniform_status().visual_status=='no_base_attachment' and
    not uniform_status().visual_ready)
assert(Control.attachment_candidates(current)['2'].body_region[1].replace_existing)
local body_region={['2']={attachment_variants={body_region='example.baseline'}}}
assert(R.api_set_appearance(current,body_region).accepted)
assert(uniform_status().phase=='pending')
finish()
assert(current.node._attachment_slots.second.body_region=='example.first.second' and uniform_status().visual_ready)
body_region['2'].attachment_variants.body_region=false
assert(R.api_set_appearance(current,body_region).accepted)
finish()
assert(current.node._attachment_slots.second.body_region==false and uniform_status().visual_status=='no_base_attachment')
assert(R.api_attachment_variant_override(current,'uniform',pid,'body_region',nil).unchanged)
assert(not status('uniform') and not current.preparing)

body_region['2'].attachment_variants.body_region='example.baseline'
assert(R.api_set_appearance(current,body_region).accepted)
finish()
skeleton_problem='skeleton_mismatch'
local before_mismatch=current.revision
local mismatch=R.api_attachment_variant_override(current,'uniform',pid,'body_region','example.first',true)
assert(mismatch.accepted and mismatch.unchanged and current.revision==before_mismatch and not current.preparing,
    'A skeleton mismatch must keep the base attachment without interrupting playback')
assert(uniform_status().phase=='inactive' and uniform_status().visual_status=='skeleton_mismatch' and
    not uniform_status().visual_ready and current.node._attachment_slots.second.body_region=='example.baseline.second')
skeleton_problem=nil
current.attachment_overrides_dirty=true
R.reconcile_attachment_variants(current,.05)
finish()
assert(uniform_status().visual_ready and current.node._attachment_slots.second.body_region=='example.first.second',
    'A dormant skeleton mismatch must not discard the preference')
assert(R.api_attachment_variant_override(current,'uniform',pid,'body_region',nil).accepted)
finish()

restore_fail=true
R.stop('ok',token)
for id=1,2 do F.reply(token,id,'released')end
assert(R.snapshot(token).phase=='exiting'and not current.temporary_bodies_restored)
assert(current.participants[1].was_restored and current.participants[2].was_restored,'Body cleanup failure must not block independent native restoration')
restore_fail=false;R.tick(require('SceneZOI.Config').heartbeat_interval)
assert(restores>=2 and not R.snapshot(token),'Body cleanup must retry before declaring complete')
print('Runtime appearance passed: native barrier, atomic preflight, held clocks/tasks/effects, shadowed variants, readiness rollback, deferred clear, lease expiry and independent cleanup.')
