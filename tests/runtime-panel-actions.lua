package.path = 'modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;tests/?.lua;' .. package.path
local F = require('support.runtime-fixture').new()
local R, P, cfg = F.Runtime, F.Protocol, F.cfg
local Config = require('SceneZOI.Config')
local Control = require('SceneZOI.AddonControl')
local Json = require('SceneZOI.Json')
local Sessions = require('SceneZOI.Sessions')
local Panel = require('SceneZOI.AddonPanel')

function Control.layer(session, owner)
    session.addon_controls = session.addon_controls or {}
    session.addon_controls[owner] = session.addon_controls[owner] or {}
    return session.addon_controls[owner]
end

F.add_actor(1)
F.add_actor(2)
R.boot()
local request = {token='start.panel',has_household=true,lifetime={deadline_seconds=600},
    placement={max_start_distance_cm=1500,exit='restore'},req={addon_id='example.addon',client_id='client',request_id='start'},
    restrictions={},entry={initiator='1',node='test.node',bindings={first='1',second='2'}}}
assert(Sessions.reserve(request.token, {'1','2'}))
local token = R.start_background(request)
local session = R.api_session(token)
local record = P.encode(Json.encode({token=token,collision=true}))
for id = 1, 2 do R.save_reply(F.actors[id], P.pack(token, 'snapshot', record)) end
local journal = Json.decode(P.decode(cfg.save_snapshot))
cfg.save_ready = P.pack(journal.host, journal.revision, 'ready')
R.tick(.05)
for id = 1, 2 do F.reply(token, id, 'ready', 'female:npc', session.revision) end
R.tick(.05)
assert(R.snapshot(token).phase == 'playing')
Sessions.focus(session)

local owner, clicks = 'test.dock|client', 0
Panel.set(session, owner, {action_id='toggle',label='Toggle',pressed=false})
F.Events.subscribe('panel_action_clicked', function(snapshot)
    assert(snapshot.panel_action.action_id == 'toggle')
    clicks = clicks + 1
end)
R.tick(.031)
local row = Panel.rows(session)[1]
local function queue_click(count)
    cfg.panel_action = P.pack(session.client, session.sequence, 'panel_action', count,
        session.revision, token, row.ticket, session.panel_action_binding or 0)
end
local function ack() return tonumber(P.unpack(cfg.panel_actions_state)[5]) end

queue_click(1)
R.tick(.031)
assert(.05 + .05 + .031 + .031 < Config.poll_interval, 'Fast-panel test must run before the normal poll')
assert(clicks == 1 and ack() == 1, 'Deliver and acknowledge the click before the normal configuration poll')
F.time_scale = 0
queue_click(2)
R.tick(.031)
assert(clicks == 1 and ack() == 2, 'A paused game rejects the action and still acknowledges its packet')
F.time_scale = 1

local state = {on=false,auto=true}
session.node._participant_policy_state = {['test.policy']={visible=true,participants={['1']=state}}}
session.subsystems.mesh_swap_item = function() end
session.subsystems.sample_mesh_standbys = function() end
local binding = {policy_id='test.policy',participant_id='1',toggle='enabled',addon_id='test.dock',client_id='client'}
Panel.set(session, owner, {action_id='policy',label='Policy',dock='bottom',pressed=false}, binding)
local applied = 0
R.api_set_participant_policy = function(current, policy, person, mode, addon)
    assert(current == session and policy == binding.policy_id and person.id == '1' and
        mode == 'on' and addon == binding.addon_id)
    applied = applied + 1
    state.on = true
    return {accepted=true}
end
for _, action in ipairs(Panel.rows(session)) do if action.label == 'Policy' then row = action end end
queue_click(3)
R.tick(.031)
assert(applied == 1 and clicks == 1 and ack() == 3, 'Bound control commits in the same poll without a remote click event')
local reported = Json.decode(P.decode(P.unpack(cfg.panel_actions_state)[7]))
assert(reported[#reported].label=='Policy' or reported[1].label=='Policy')
for _, action in ipairs(reported) do
    if action.label=='Policy' then assert(action.pressed and action.ticket~=row.ticket) end
end

cfg.request = P.pack(session.client, session.sequence, 'exit')
queue_click(4)
R.tick(.031)
assert(clicks == 1 and applied == 1, 'Exit wins over a pending fast-panel action')
print('Fast panel transport passed: native policy commit, sub-poll click delivery/ack, pause and Exit priority.')
