package.path = 'modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;tests/?.lua;' .. package.path
local F = require('support.runtime-fixture').new()
local Runtime, Events = F.Runtime, F.Events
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
Catalog.get_snapshot = function() return {participant_policies={[policy]={addon_id='test'}}} end
Catalog.resolve_appearance = function(target, _, _, _, _, modes)
    for key,value in pairs(scene(modes[policy]['1']=='on')) do target[key] = value end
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
print('Participant policy swaps passed: queued/committed state, direct standby swap, unchanged clock and failure rollback.')
