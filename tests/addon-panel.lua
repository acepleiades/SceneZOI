package.path = 'modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;' .. package.path
local J = require('SceneZOI.Json')
local Protocol = require('SceneZOI.Protocol')
local Control = require('SceneZOI.AddonControl')
local Events = require('SceneZOI.Events')
local Panel = require('SceneZOI.AddonPanel')
local function actor(id) return {GetEntityId = function() return {Value = id} end} end
local observer, listener = actor(1), actor(2)
local session = {token = 'external.scene.1', client = 'client', sequence = '1', revision = 1, started = true,
    node = {kind = 'loop', content_rating = 'GENERAL'}}
Control.init(session)
package.loaded['SceneZOI.Runtime'] = {
    actors = {}, snapshot = function() end,
    api_session = function(id) assert(id == session.token, 'session_not_found'); return session end,
    is_addon_owner = function() return false end,
    release_integration = function(key) Control.release(session, key) end,
}
local policies = {}
package.loaded['SceneZOI.Catalog'] = {refresh = function() end,
    get_snapshot = function() return {participant_policies=policies,panel_icons={['wardrobe.badge']={path='M0 0L4 0L2 4Z'}}} end}
package.loaded['SceneZOI.SceneSearch'] = {}
local events, response, published = {}, nil, nil
inzoi = {cli = {execute = function(command)
    published = command:match('key=panel_actions_state value=(.+)') or published
    return true, ''
end}, message = {send_to_sim = function(id, kind, content)
    if kind == 'SceneZOI.API.Event' then events[id.Value] = J.decode(content).event
    elseif kind == 'SceneZOI.API.Response' then response = J.decode(content) end
end}}
local API = require('SceneZOI.AddonAPI')
API.boot()
local serial = 0
local function request(from, addon, operation, args)
    serial = serial + 1
    API.receive(from, J.encode({api_version = 1, addon_id = addon, client_id = 'sdk', request_id = 'r' .. serial,
        operation = operation, arguments = args or {}}))
    return response
end
local function call(operation, args) return request(observer, 'test.panel', operation, args) end
assert(call('get_version').result.features.panel_actions == 1)
local args = {session_id = session.token, action_id = 'test', label = '<Neutral> café', pressed = false, content_rating = 'EXPLICIT'}
assert(call('set_panel_action', args).code == 'capability_not_granted')
assert(call('register_integration', {capabilities = {'panel'}}).ok)
assert(call('subscribe', {scope = 'owned', events = {'panel_action_clicked'}}).ok)
assert(request(listener, 'other.listener', 'subscribe', {scope = 'all'}).ok)
assert(call('set_panel_action', args).ok and #Panel.rows(session) == 0, 'Rating filter hides a button in unrelated nodes')
session.node.content_rating = 'EXPLICIT'
local row = Panel.rows(session)[1]
assert(row.label == args.label and row.pressed == false and row.enabled == true)
local function click(count, ticket, revision, binding, allowed)
    local raw = Protocol.pack(session.client, session.sequence, 'panel_action', count, revision,
        session.token, ticket, binding)
    Panel.request(session, raw, function() return allowed ~= false end, function(owner, action)
        Events.emit('panel_action_clicked', {id = session.token, panel_action = {action_id = action}}, nil, nil, owner)
    end)
    Events.flush()
end
click(1, row.ticket, 0, 0)
click(2, row.ticket, 1, 0, false)
assert(not next(events), 'Stale or blocked clicks cannot be delivered')
click(3, row.ticket, 1, 0)
assert(events[1].panel_action.action_id == 'test' and not events[2], 'Only the registered button client receives the click')
events = {}
click(3, row.ticket, 1, 0)
session.panel_action_binding = 1
click(4, row.ticket, 1, 0)
assert(not next(events), 'Duplicate clicks and commands from the former focus binding are refused')
assert(call('set_panel_action', args).ok and Panel.rows(session)[1].ticket == row.ticket, 'Idempotent writes retain the current ticket')
args.pressed = true
assert(call('set_panel_action', args).ok)
local updated = Panel.rows(session)[1]
assert(updated.id == row.id and updated.ticket ~= row.ticket and updated.pressed == true)
click(5, row.ticket, 1, 1)
assert(not next(events), 'A changed state invalidates the previously presented click ticket')
Panel.publish(session)
local fields = Protocol.unpack(published)
assert(fields[4] == session.token and tonumber(fields[5]) == 5 and J.decode(Protocol.decode(fields[7]))[1].label == args.label)
args.label = 'bad\nlabel'
assert(not call('set_panel_action', args).ok and Panel.rows(session)[1].ticket == updated.ticket)
session.node.kind = 'transition'
assert(#Panel.rows(session) == 0)
click(6, updated.ticket, 1, 1)
assert(not next(events))
session.node.kind = 'loop'
assert(call('clear_panel_action', {session_id = session.token, action_id = 'test'}).ok and #Panel.rows(session) == 0)
args.label = 'Test'
for index = 1, 8 do
    args.action_id = 'test' .. index
    assert(call('set_panel_action', args).ok)
end
args.action_id = 'overflow'
assert(call('set_panel_action', args).code == 'panel_action_limit')
local group = {session_id = session.token, action_id = 'a_protect.11', label = 'Barrier protection',
    dock = 'bottom', icon = 'wardrobe.badge', control_style='icon_toggle', group_layout='adaptive', show_state = true, pressed = true,
    group_id = 'participant.11', group_label = 'First Zoi'}
assert(call('set_panel_action', group).ok, 'The bottom dock remains available with eight legacy actions')
local auto = {session_id = session.token, action_id = 'b_auto.11', label = 'AUTO', dock = 'bottom',
    show_state = true, pressed = false, group_id = group.group_id, group_label = group.group_label}
assert(call('set_panel_action', auto).ok)
local second = {session_id = session.token, action_id = 'a_protect.12', label = 'Barrier protection',
    dock = 'bottom', show_state = true, pressed = false, icon = 'wardrobe.badge', control_style='icon_toggle', group_layout='adaptive',
    group_id = 'participant.12', group_label = 'Second Zoi'}
assert(call('set_panel_action', second).ok)
local grouped = Panel.rows(session)
assert(#grouped == 11 and grouped[1].icon == 'wardrobe.badge' and grouped[1].dock == 'bottom'
    and grouped[1].pressed == true and grouped[1].show_state == true)
assert(grouped[1].glyph.path == 'M0 0L4 0L2 4Z' and not grouped[2].glyph)
assert(grouped[1].group == grouped[3].group and grouped[1].group ~= grouped[2].group,
    'Actions group by participant independently of action-ID ordering')
assert(grouped[1].group_label == 'First Zoi' and grouped[2].group_label == 'Second Zoi')
assert(not grouped[4].dock and not grouped[4].policy_toggle, 'Default actions retain their existing wire format')
group.icon = '<svg></svg>'
assert(not call('set_panel_action', group).ok)
group.icon = 'wardrobe.badge'
group.dock = 'top'
assert(not call('set_panel_action', group).ok)
group.dock = 'bottom'
group.pressed = nil
assert(not call('set_panel_action', group).ok)
assert(Panel.rows(session)[1].ticket == grouped[1].ticket, 'Malformed presentation commands preserve the previous ticket')
session.preparing = true
local preparing = Panel.rows(session)
assert(#preparing == 3 and not preparing[1].enabled, 'Only disabled bottom actions remain during preparation')
session.stopping = true
assert(#Panel.rows(session) == 0, 'Stopping the session hides both docks')
session.preparing, session.stopping = nil, nil
Control.tick(12, {session})
assert(#Panel.rows(session) == 0 and not call('set_panel_action', args).ok, 'An expired integration removes all its actions')
Panel.publish(session)
assert(#J.decode(Protocol.decode(Protocol.unpack(published)[7])) == 0, 'Clearing the last action publishes an empty tray')

assert(call('get_version').result.features.panel_policy_actions == true)
policies['test.rule'] = {addon_id='test.panel',body='male'}
session.participants = {{id='11',role='first',body='male'}, {id='12',role='second',body='female'}}
local wearer = {on=false,auto=true}
local state = {visible=false,participants={['11']=wearer}}
session.node._participant_policy_state = {['test.rule']=state}
local policy = {session_id=session.token,action_id='a_policy',dock='bottom',label='Protection',show_state=true,
    pressed=true,policy_control={policy_id='test.rule',participant_id='11',toggle='enabled'}}
assert(call('register_integration', {capabilities={'panel'}}).ok)
assert(call('set_panel_action', policy).code == 'capability_not_granted')
assert(request(listener, 'other.listener', 'register_integration', {capabilities={'panel','attachments'}}).ok)
assert(request(listener, 'other.listener', 'set_panel_action', policy).code == 'participant_policy_unavailable')
assert(call('register_integration', {capabilities={'attachments'}}).ok)
assert(call('set_panel_action', policy).code == 'capability_not_granted')
assert(call('register_integration', {capabilities={'panel','attachments'}}).ok)
policy.policy_control.participant_id = '999'
assert(call('set_panel_action', policy).code == 'participant_not_found')
policy.policy_control.participant_id = '12'
assert(call('set_panel_action', policy).code == 'participant_policy_unavailable')
policy.policy_control.participant_id = '11'
policy.policy_control.client_id = 'forged'
assert(call('set_panel_action', policy).code == 'invalid_request')
policy.policy_control.client_id = nil
policy.policy_control.toggle = 'invalid'
assert(call('set_panel_action', policy).code == 'invalid_request')
policy.policy_control.toggle = 'enabled'
assert(call('set_panel_action', policy).ok and #Panel.rows(session) == 0,
    'Register a valid binding before the policy becomes visible')
local automatic = {session_id=session.token,action_id='b_policy_auto',dock='bottom',label='AUTO',show_state=true,
    pressed=false,policy_control={policy_id='test.rule',participant_id='11',toggle='auto'}}
assert(call('set_panel_action', automatic).ok)
state.visible = true
local visible = Panel.rows(session)
local bound, dial = visible[1], visible[2]
assert(bound.pressed == false and dial.pressed == true, 'Only committed policy state determines both toggle values')
policy.pressed = false
assert(call('set_panel_action', policy).ok and Panel.rows(session)[1].ticket == bound.ticket,
    'Replayed pressed values do not invalidate a live policy ticket')
Panel.publish(session)
local wire = J.decode(Protocol.decode(Protocol.unpack(published)[7]))[1]
assert(wire.policy_toggle == true and not wire.policy_control and not wire.addon_id and not wire.client_id)

local clicked
local function click_policy(count, ticket)
    Panel.request(session, Protocol.pack(session.client, session.sequence, 'panel_action', count, session.revision,
        session.token, ticket, session.panel_action_binding), function() return true end, function(owner,id,control)
        clicked = {owner=owner,id=id,control=control}
    end)
end
wearer.on = true
click_policy(100, bound.ticket)
assert(not clicked and session.panel_action_ack == 100, 'A derived state change immediately invalidates an old ticket')
local protected = Panel.rows(session)[1]
assert(protected.ticket ~= bound.ticket and protected.pressed == true)
click_policy(101, protected.ticket)
assert(clicked.owner == 'test.panel|sdk|1' and clicked.id == 'a_policy')
local control = clicked.control
assert(control.policy_id == 'test.rule' and control.participant_id == '11' and control.toggle == 'enabled' and
    control.addon_id == 'test.panel' and control.client_id == 'sdk')
clicked = nil
wearer.auto = false
click_policy(102, dial.ticket)
assert(not clicked)
click_policy(103, Panel.rows(session)[2].ticket)
assert(clicked.control.toggle == 'auto')
clicked = nil
state.visible = false
click_policy(104, protected.ticket)
assert(not clicked and #Panel.rows(session) == 0)
state.visible = true
assert(Panel.rows(session)[1].ticket ~= protected.ticket, 'Reappearance issues a new ticket')

local visible_policy = Panel.rows(session)[1]
assert(call('set_panel_action', {session_id=session.token,action_id='plain',label='Plain'}).ok)
session.participant_policy_swap = {}
local waiting = Panel.rows(session)
assert(not waiting[1].enabled and not waiting[2].enabled and waiting[3].enabled,
    'Only policy controls lock while the host is applying a policy')
click_policy(105, visible_policy.ticket)
assert(not clicked and session.panel_action_ack == 105, 'A ticket cannot activate a second asynchronous swap')
session.participant_policy_swap = nil
assert(Panel.rows(session)[1].enabled)
click_policy(106, visible_policy.ticket)
assert(clicked and clicked.control.toggle == 'enabled', 'A settled policy control can be used again')
print('Scene panel actions passed: scoped clicks, rating, idempotent updates, stale input, click ack, slot limit and lease cleanup.')
