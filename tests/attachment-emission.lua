package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path

-- Mock only rendering and native appearance queries. Two matching rigs make a
-- wrong actor/target choice observable even if the actors have identical bodies.
local launches,live={},{}
package.loaded['SceneZOI.Diagnostics']={record=function()end}
package.loaded['SceneZOI.BodyRegion']={attachment_covered=function(actor)return actor.covered==true end}
package.loaded['SceneZOI.FluidStream']={
    launch=function(shot,actor,component,profile,index)
        launches[#launches+1]={actor=actor,component=component,index=index}
        live[shot]=true
        if actor.fail then error('partial construction') end
    end,
    sample=function(shot,age)return age<.6 end,
    destroy=function(shot)
        if shot.fail_once then shot.fail_once=nil;error('component still busy')end
        live[shot]=nil
    end,
}
local E=require('SceneZOI.AttachmentEmission')
local function action(kind,actor,target)
    return {type=kind,actor=actor or 'other',target=target or 'owner',performer='other'}
end
local function event(person,index)
    return {participant_id=person.id,participant_role=person.role,
        task={id='excitement',completion_event='orgasm',completed=true,completion_index=index or 1}}
end
local function fixture()
    assert(not next(live),'previous test leaked an effect')
    launches={}
    local node={id='test.loop',kind='loop',content_rating='EXPLICIT',attachments={},_attachment_slots={},
        participants={},actions={action('handjob')}}
    local host={items={},attachment_presentation=function(self,id)return self.hidden~=id end}
    local s={node=node,token='trial',revision=1,subsystems=host,participants={},bindings={},
        clock={game_elapsed=0,scale=1},completion_effects={}}
    s.completion_effects.session=s
    for i,role in ipairs({'owner','other'})do
        local person={id=tostring(10+i),role=role,actor={},body='male',traits={body='male',body_age='Adult'}}
        local id='test.rig.'..role
        local spec={participant=role,body_profile='scenezoi.male_crotch',socket='pelvis',reference_bone='pelvis',
            when_undressed=true,mesh='/Test/Mesh.Mesh',_selection_slot='body_region'}
        local component={bHiddenInGame=false,IsVisible=function(self)return not self.invisible end,
            GetBoneIndex=function(self,bone)
                if bone=='pelvis' then return 0 end
                return bone~=self.missing and tonumber(bone:match('^spline_0([1-5])_x$')) or -1
            end}
        node.participants[role]={body='male',body_age='Adult'}
        node._attachment_slots[role]={body_region=id}
        node.attachments[id]=spec
        s.participants[i],s.bindings[role]=person,person
        host.items[i]={engine={id='attachment'},id=id,owner_id=person.id,context={
            node={id=node.id,attachment=spec,attachment_id=id},attachment={actor=person.actor,component=component}}}
    end
    return s,s.bindings.owner,host.items[1]
end
local function clear(s)
    local ctx=s.completion_effects
    assert(E.clear(ctx))
    assert(not next(live) and not next(ctx.emissions or {}) and not next(ctx.emission_pending or {}),'incomplete cleanup')
end
local function policy(s,person,row)
    s.node._participant_policy_state={['barrier_protection.external']={visible=true,participants={[person.id]=row}}}
end

-- Check every supported direction with both participants completing. Performer
-- alone never makes an owner eligible, and a paired action can have two owners.
for side,kinds in pairs({
    target={'handjob','penile_masturbation','breast_job','buttjob','footjob','thighjob','grinding_penis','penile_licking'},
    actor={'rubbing_penis_against_face','ejaculation_on_butt','ejaculation_on_chest','ejaculation_on_face','ejaculation_on_vulva'},
    both={'penis_to_penis_rubbing'},
    neither={'holding_crotch','holding_testicles','scrotal_licking','idle','vaginal_sex','anal_sex','fellatio','deep_throating'},
})do
    for _,kind in ipairs(kinds)do
        local s,p=fixture()
        local q=s.bindings.other
        s.node.actions={action(kind)}
        E.update(s,{event(p),event(q)})
        local active=s.completion_effects.emissions or {}
        assert((active[p.id]~=nil)==(side=='target' or side=='both'),kind..' target')
        assert((active[q.id]~=nil)==(side=='actor' or side=='both'),kind..' actor')
        assert(#launches==(side=='both' and 2 or side=='neither' and 0 or 1),kind)
        clear(s)
    end
end

local function blocked(why,change)
    local s,p,item=fixture()
    local payload=event(p)
    change(s,p,item,payload)
    E.update(s,{payload})
    assert(#launches==0,why)
    clear(s)
end
blocked('wrong task',function(_,_,_,e)e.task.id='charge' end)
blocked('wrong event',function(_,_,_,e)e.task.completion_event='other' end)
blocked('partial',function(_,_,_,e)e.task.completed=false end)
blocked('transition',function(s)s.node.kind='transition' end)
blocked('stopping',function(s)s.stopping=true end)
blocked('wrong participant',function(_,_,_,e)e.participant_id='12' end)
blocked('wrong body',function(s,p)p.traits.body='female';p.body='female';s.node.participants.owner.body='female' end)
blocked('absent attachment',function(s)s.subsystems.items={} end)
blocked('incorrect profile',function(_,_,i)i.context.node.attachment.body_profile='test.other' end)
blocked('wrong socket',function(_,_,i)i.context.node.attachment.socket='spine' end)
blocked('replacement variant',function(_,_,i)i.context.node.attachment._integration_variant=true end)
blocked('pending handoff',function(_,_,i)i.context.pending_attachment={} end)
blocked('outfit changing',function(_,_,i)i.context.outfit_visibility_hold='hidden' end)
blocked('incomplete chain',function(_,_,i)i.context.attachment.component.missing='spline_03_x' end)
blocked('unselected',function(s)s.node._attachment_slots.owner.body_region='other' end)
blocked('outfit',function(_,p)p.actor.covered=true end)
blocked('hidden',function(_,_,i)i.context.attachment.component.bHiddenInGame=true end)
blocked('not visible',function(_,_,i)i.context.attachment.component.invisible=true end)
blocked('not presented',function(s,_,i)s.subsystems.hidden=i.id end)
blocked('actor changed',function(_,p)p.actor={} end)
blocked('policy unresolved',function(s,p)policy(s,p,nil) end)
blocked('protection with fallback mesh',function(s,p)policy(s,p,{on=true,visual_status='preparation_failed'}) end)
for _,kind in ipairs({'anal_sex','vaginal_sex','fellatio','deep_throating'})do
    local a=(kind=='anal_sex' or kind=='vaginal_sex') and action(kind,'owner','other') or action(kind)
    blocked(kind,function(s)table.insert(s.node.actions,a) end)
    blocked(kind,function(s)table.insert(s.node.actions,1,a) end)
end

-- A different participant's blocker does not suppress this owner's self action.
local s,p,item=fixture()
s.node.actions={action('penile_masturbation','owner','owner'),action('handjob'),action('anal_sex')}
policy(s,p,{on=false,auto=true})
local function tick(t,events)
    s.clock.game_elapsed=t
    E.update(s,events or {})
end
tick(0,{event(p),event(p)})
assert(#launches==1 and launches[1].actor==p.actor and launches[1].component==item.context.attachment.component)
tick(.25)
s.clock.scale=0
for _=1,10 do tick(.25) end
assert(#launches==1 and next(live),'pause must freeze the current burst')
s.clock.scale=1
tick(.27)
assert(#launches==2)
tick(1.34)
assert(#launches==5)
tick(1.99)
assert(not next(live) and s.completion_effects.emissions[p.id],'hold the plan between bursts')
tick(2)
assert(#launches==6 and next(live))
tick(3.34)
assert(#launches==10)
tick(3.7)
assert(not next(live) and not next(s.completion_effects.emissions or {}))
tick(3.8,{event(p)})
assert(#launches==10,'an old completion replayed after expiry')
tick(3.9,{event(p,2)})
assert(#launches==11,'a fresh completion should start a new sequence')
item.context.attachment.component=s.subsystems.items[2].context.attachment.component
tick(4.3)
assert(#launches==11 and not next(live),'replacement component inherited a previous burst')
clear(s)

-- The authored animation supplies the first boundary. The gap uses game
-- seconds even when the animation is slowed or the game is paused.
for _,case in ipairs({
    {0.25, {cycles_per_second=1,peak_phase=.5}, .75},
    {1.00, {cycles_per_second=2}, .50},
    {1.25, {peak_times={.5,1.5,2.5,3.5}}, .75},
    {0.25, nil, .25},
})do
    s,p=fixture()
    s.clock.elapsed,s.node.movement_timing,s.duration=case[1],case[2],4
    tick(10,{event(p)})
    tick(10+case[3]-.001)
    assert(#launches==0 and s.completion_effects.emissions[p.id])
    local start=10+case[3]
    tick(start)
    assert(#launches==1)
    for burst=0,1 do
        for i=0,4 do
            local index=5*burst+i+1
            local due=start+2*burst+i*4/15
            if index>1 then
                tick(due-.001)
                assert(#launches==index-1)
                tick(due+.001)
                assert(#launches==index and launches[index].index==index)
            end
        end
    end
    tick(start+4)
    assert(not next(s.completion_effects.emissions))
    clear(s)
end

-- Switching on protection before release or during the quiet interval must
-- permanently cancel that completion, even when it is switched back off.
for _,blockAt in ipairs({.25,2.4})do
    s,p=fixture()
    s.clock.elapsed=.25
    s.node.movement_timing={cycles_per_second=1}
    tick(0,{event(p)})
    if blockAt>1 then tick(.75);tick(1.9);tick(2.3) end
    local expected=blockAt>1 and 5 or 0
    assert(#launches==expected)
    policy(s,p,{on=true})
    tick(blockAt)
    policy(s,p,{on=false})
    tick(3,{event(p)})
    assert(#launches==expected and not next(live) and not next(s.completion_effects.emissions))
    clear(s)
end

-- An ineligible completion cannot become eligible later by toggling protection.
s,p=fixture()
policy(s,p,{on=true})
tick(0,{event(p)})
policy(s,p,{on=false})
tick(.1,{event(p)})
assert(#launches==0)
tick(.2,{event(p,2)})
assert(#launches==1)
policy(s,p,{on=true})
tick(.6)
assert(#launches==1 and not next(live),'later pulses ignored a change to protection')
clear(s)

-- A hold on another participant freezes the clock. The emitter's own
-- outfit must never leave a visible stream on top of the new clothes.
s,p=fixture()
tick(0,{event(p)})
s.preparing=true
s.outfit_change={participant=s.bindings.other}
E.hold(s.completion_effects)
assert(next(live))
s.outfit_change.participant=p
E.hold(s.completion_effects)
assert(not next(live))
clear(s)

-- Partial launch failures are isolated to their owner. Changing scenes stops
-- the remaining sequence even when the same component is retained.
s,p=fixture()
s.node.actions={action('penis_to_penis_rubbing')}
p.actor.fail=true
tick(0,{event(p),event(s.bindings.other)})
assert(#launches==2 and not s.completion_effects.emissions[p.id])
local survivor=assert(next(live))
assert(not next(live,survivor),'failed launch leaked a partial component')
s.revision=s.revision+1
tick(.4)
assert(#launches==2 and not next(live))
clear(s)

-- A failed destroy remains owned for retry. Other owners must still be released.
s,p=fixture()
s.node.actions={action('penis_to_penis_rubbing')}
E.update(s,{event(p),event(s.bindings.other)})
local shot=assert(next(live))
local other=assert(next(live,shot))
shot.fail_once=true
local ok,reason=E.clear(s.completion_effects)
assert(ok==false and reason and live[shot] and not shot.fail_once,'expected one failed cleanup attempt')
assert(not live[other],'a failed cleanup stranded another owner')
assert(next(s.completion_effects.emission_pending),'must keep failed destroys for retry')
clear(s)
clear(s)
