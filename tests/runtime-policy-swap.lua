package.path = 'modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;tests/?.lua;' .. package.path
local F = require('support.runtime-fixture').new()
local Runtime, Events = F.Runtime, F.Events
local Control = require('SceneZOI.AddonControl')
local leased = assert(loadfile('modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/AddonControl.lua'))()
for _,name in ipairs({'attachment_candidates','layer','register','tick','key','authorize'}) do Control[name] = leased[name] end
local Catalog = require('SceneZOI.Catalog')
local Playback = require('SceneZOI.Playback')
local Session = require('SceneZOI.Session')
local policy, wearer = 'test.policy', {id='1',role='first'}

local function scene(on)
    local mesh = on and 'test.covered.first' or 'test.base.first'
    return {id='test.node', kind='loop', attachments={[mesh]={participant='first',mesh=mesh}},
        _attachment_slots={first={body_region=mesh}},
        _participant_policy_state={[policy]={visible=true,participants={['1']={on=on,auto=false}}}}}
end

Catalog.get = function() return scene(false) end
Catalog.get_snapshot = function() return {participant_policies={[policy]={addon_id='test',delegates={'test.delegate'}}}} end
Catalog.resolve_appearance = function(target, _, _, candidates, session, modes)
    local on = (modes or session.participant_policy_modes)[policy]['1']=='on'
    for key,value in pairs(scene(on)) do target[key] = value end
    local regional = candidates['1'] and candidates['1'].body_region
    if not on and regional and regional[1] then
        local mesh = regional[1].variant_id
        target.attachments = {[mesh]={participant='first',mesh=mesh}}
        target._attachment_slots.first.body_region = mesh
    end
end

local commits, tracks, canceled, fail = {}, 0, 0, false
local plan = {context={}}
local host = {
    plan_mesh_swap=function() return plan end,
    mesh_swap_item=function() end,
    sample_mesh_standbys=function() plan.ready = true end,
    commit_mesh_swap=function(_, candidate, position)
        assert(candidate == plan and candidate.ready)
        if fail then error('injected native swap failure') end
        commits[#commits+1] = position
    end,
    cancel_mesh_swap=function(_, candidate) assert(candidate == plan); canceled = canceled+1 end,
}
Playback.hold = function() error('Compatible policy swap must never hold the montage') end
Playback.refresh_subsystem_tracks = function() tracks = tracks+1 end
local current = Session.new({token='test.session',node=scene(false),duration=4,subsystems=host,
    participant_ids={'1'},participants={wearer}})
current.started, current.preparing = true, false
current.clock.elapsed = 2
local changes = {}
Events.subscribe('appearance_changed', function(snapshot)
    changes[#changes+1] = snapshot.participant_policies[policy].participants['1'].on
end)
local function on() return Session.snapshot(current).participant_policies[policy].participants['1'].on end

local result = Runtime.api_set_participant_policy(current, policy, wearer, 'on', 'test')
assert(result.phase=='pending' and not on() and #commits==0, 'Pending swap exposes the committed policy state')
assert(not pcall(Runtime.api_set_participant_policy, current, policy, wearer, 'off', 'test'))
Runtime.tick_policy_mesh_swaps(current, 2.125)
Events.flush()
assert(on() and commits[1]==2.125 and tracks==1 and changes[1]==true)
assert(not current.preparing and current.clock.elapsed==2 and current.revision==1)

result = Runtime.api_set_participant_policy(current, policy, wearer, 'off', 'test')
Events.flush()
assert(result.accepted and not result.phase and not on() and #commits==2 and tracks==2 and changes[2]==false)

plan.ready, fail = false, true
assert(Runtime.api_set_participant_policy(current, policy, wearer, 'on', 'test').phase=='pending')
Runtime.tick_policy_mesh_swaps(current, 2.25)
Events.flush()
assert(not current.participant_policy_swap and not on() and canceled==1 and current.participant_policy_modes[policy]['1']=='off')
assert(#changes==2 and #commits==2 and not current.preparing, 'Failed swaps keep the playing attachment and its policy')

plan.ready, fail = true, false
assert(Runtime.api_set_participant_policy(current, policy, wearer, 'on', 'test').accepted)
Events.flush()
local observer = 'cosmetic.observer'
Control.register(observer, {'attachments'})
Control.layer(current, observer).attachment_variants = {['1']={body_region={variant_id='cosmetic.mesh',serial=1}}}
plan.ready = false
assert(Runtime.api_set_participant_policy(current, policy, wearer, 'off', 'test').phase=='pending')
assert(current.participant_policy_swap.target.attachments['cosmetic.mesh'])
Control.tick(12, {current})
assert(current.attachment_overrides_dirty and not current.addon_controls[observer])
Runtime.reconcile_attachment_variants(current, .01)
Runtime.tick_policy_mesh_swaps(current, 2.5)
Events.flush()
assert(not current.participant_policy_swap and on() and canceled==2 and not current.attachment_overrides_dirty,
 current.attachment_override_error or 'Lease expiry must cancel the staged replacement')
assert(#changes==3 and #commits==3 and not current.preparing, 'Lease expiry must not commit a stale standby target')
print('Participant policy swaps passed: queued/committed state, direct standby swap, unchanged clock, failure rollback and expiring cosmetic leases.')

local API, Json = require('SceneZOI.AddonAPI'), require('SceneZOI.Json')
local Sessions = require('SceneZOI.Sessions')
local actor = F.add_actor(1)
Sessions.add(current)
API.boot()
local reply
inzoi.message.send_to_sim = function(_, kind, payload)
    if kind == 'SceneZOI.API.Response' then reply = Json.decode(payload) end
end
local function request(addon, id, arguments)
    reply = nil
    API.receive(actor, Json.encode({api_version=1,addon_id=addon,client_id='test.client',
        request_id=id,operation='set_participant_policy',arguments=arguments}))
    return assert(reply)
end
local function row() return Session.snapshot(current).participant_policies[policy].participants['1'] end
local function arguments(mode)
    local state = row()
    return {session_id=current.token,policy_id=policy,participant_id='1',mode=mode,
        expected_revision=current.revision,expected_policy_revision=state.policy_revision,
        expected_on=state.on,expected_auto=state.auto}
end
local before = row()
local off = arguments('off')
assert(request('test.delegate','unregistered',off).code=='capability_not_granted')
Control.register('test.delegate|test.client|1', {'attachments'})
Control.register('test.foreign|test.client|1', {'attachments'})
assert(request('test.foreign','unlisted',off).code=='participant_policy_unavailable')
assert(request('test.delegate','auto',arguments('auto')).code=='invalid_request')
local missing = arguments('off'); missing.expected_on=nil
assert(request('test.delegate','no_guard',missing).code=='invalid_request')
for _,field in ipairs({'expected_revision','expected_policy_revision','expected_on','expected_auto'}) do
    local stale = arguments('off')
    local current_value = stale[field]
    if type(current_value)=='number' then stale[field]=current_value+1 else stale[field]=not current_value end
    assert(request('test.delegate','stale.'..field,stale).code=='participant_policy_conflict')
end
plan.ready = false
local queued = request('test.delegate','asked_off',off)
assert(queued.ok and queued.result.phase=='pending')
assert(row().on and row().policy_revision==before.policy_revision and not row().change)
assert(request('test.delegate','pending',off).code=='session_not_ready')
Runtime.tick_policy_mesh_swaps(current, 2.75)
Events.flush()
local changed = row()
assert(not changed.on and changed.policy_revision==before.policy_revision+1)
assert(changed.change.addon_id=='test.delegate' and changed.change.request_id=='asked_off')
changed.change.request_id='edited';assert(row().change.request_id=='asked_off')
assert(request('test.delegate','late',off).code=='participant_policy_conflict')
assert(Runtime.api_set_participant_policy(current, policy, wearer, 'off', 'test').accepted)
assert(not row().change and row().policy_revision==before.policy_revision+2, 'An owner reassertion clears the delegate receipt')

plan.ready, fail = false, true
assert(request('test.delegate','requested_on',arguments('on')).result.phase=='pending')
Runtime.tick_policy_mesh_swaps(current, 3)
assert(not row().on and not row().change and row().policy_revision==before.policy_revision+2)
assert(current.participant_policy_modes[policy]['1']=='off', 'A failed delegate cannot leave a pending pin')
plan.ready, fail = false, false
assert(request('test.delegate','pending_owner_choice',arguments('on')).result.phase=='pending')
local canceled_before = canceled
assert(Runtime.api_set_participant_policy(current, policy, wearer, 'off', 'test').accepted)
Runtime.tick_policy_mesh_swaps(current, 3.1)
assert(canceled==canceled_before+1 and not row().on and not row().change,
    'The policy owner supersedes an in-flight delegated swap')
print('Participant policy delegates passed: registration, opt-in, exact guards, commit attribution, owner takeover and swap failure.')

plan.ready = false
local manual = {participant_id='2', toggle='enabled', mode='on', previous_on=false}
local queued_click = Runtime.api_set_participant_policy(current, policy, wearer, 'on', 'test', nil, manual)
assert(queued_click.phase=='pending' and not row().player_change, 'A queued click is not a committed decision')
Runtime.tick_policy_mesh_swaps(current, 3.2)
local switched = row()
assert(switched.on and switched.player_change.participant_id=='2' and switched.player_change.previous_on==false)
assert(switched.player_change.toggle=='enabled' and switched.player_change.mode=='on' and not switched.change)
switched.player_change.participant_id='edited'
assert(row().player_change.participant_id=='2', 'The chooser is independent of the policy wearer')
assert(Runtime.api_set_participant_policy(current, policy, wearer, 'on', 'test').accepted)
assert(not row().player_change, 'An owner API write is not a player click')
