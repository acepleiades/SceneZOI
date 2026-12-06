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
package.loaded['SceneZOI.Catalog'] = {refresh = function() end, get_snapshot = function() return {} end}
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
Control.tick(12, {session})
assert(#Panel.rows(session) == 0 and not call('set_panel_action', args).ok, 'An expired integration removes all its actions')
Panel.publish(session)
assert(#J.decode(Protocol.decode(Protocol.unpack(published)[7])) == 0, 'Clearing the last action publishes an empty tray')
print('Scene panel actions passed: scoped clicks, rating, idempotent updates, stale input, click ack, slot limit and lease cleanup.')
