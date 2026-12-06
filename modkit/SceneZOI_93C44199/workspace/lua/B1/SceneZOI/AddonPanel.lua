-- Data-only actions owned by an integration for the lifetime of a scene.
local Config = require("SceneZOI.Config")
local Control = require("SceneZOI.AddonControl")
local Json = require("SceneZOI.Json")
local Protocol = require("SceneZOI.Protocol")
local V = require("SceneZOI.DataValidation")

local M = {}
local maximum_actions, last_ticket = 8, 0
local ratings = {GENERAL = true, SUGGESTIVE = true, EXPLICIT = true}

local function write(key, value)
    return inzoi.cli.execute("uimod.cfg_save mod_id=" .. Config.mod_id .. " section=" .. Config.section ..
        " key=" .. key .. " value=" .. value)
end

function M.boot()
    pcall(write, "panel_action", "none")
    pcall(write, "panel_actions_state", "none")
end

local function visit(session, callback)
    for owner, layer in pairs(session.addon_controls or {}) do
        for id, action in pairs(layer.panel_actions or {}) do callback(owner, id, action) end
    end
end

function M.active(session)
    for _, layer in pairs(session.addon_controls or {}) do
        if layer.panel_actions and next(layer.panel_actions) then return true end
    end
    return false
end

local function ready(session)
    return session.started and not session.preparing and not session.stopping and session.node.kind ~= "transition"
end

local function matches(action, session)
    return not action.content_rating or action.content_rating == session.node.content_rating
end

function M.set(session, owner, args)
    local id = V.id(args.action_id)
    local label = V.name(args.label)
    assert(#label <= 120 and not label:find("%c") and not label:find("\226\128[\168\169]") and
        (not utf8 or utf8.len(label)), "Invalid panel action label")
    if args.enabled ~= nil then V.boolean(args.enabled) end
    if args.pressed ~= nil then V.boolean(args.pressed) end
    if args.content_rating ~= nil then assert(ratings[args.content_rating], "Invalid panel action rating") end
    local layer = Control.layer(session, owner)
    local actions = layer.panel_actions or {}
    if not actions[id] then
        local count = 0
        visit(session, function() count = count + 1 end)
        assert(count < maximum_actions, "panel_action_limit")
    end
    local values = {label = label, pressed = args.pressed, enabled = args.enabled ~= false, content_rating = args.content_rating}
    local previous = actions[id]
    if not (previous and V.equal(previous.values, values)) then
        last_ticket = last_ticket + 1
        actions[id] = {id = previous and previous.id or last_ticket, ticket = last_ticket, values = values}
        layer.panel_actions = actions
    end
    return {accepted = true}
end

function M.clear(session, owner, id)
    V.id(id)
    local layer = (session.addon_controls or {})[owner]
    if layer and layer.panel_actions then layer.panel_actions[id] = nil end
    return {cleared = true}
end

function M.rows(session)
    local rows = Json.array({})
    if not ready(session) then return rows end
    visit(session, function(owner, id, action)
        if matches(action.values, session) then
            local values = action.values
            rows[#rows + 1] = {id = action.id, ticket = action.ticket, label = values.label, pressed = values.pressed,
                enabled = values.enabled, order = owner .. "|" .. id}
        end
    end)
    table.sort(rows, function(a, b) return a.order < b.order end)
    for _, row in ipairs(rows) do row.order = nil end
    return rows
end

function M.request(session, raw, allowed, clicked)
    local fields = Protocol.unpack(raw)
    if not fields or #fields ~= 8 or fields[1] ~= session.client or fields[2] ~= session.sequence or
        fields[3] ~= "panel_action" or fields[6] ~= session.token or
        tonumber(fields[8]) ~= (session.panel_action_binding or 0) then return end
    local count, revision, ticket = tonumber(fields[4]), tonumber(fields[5]), tonumber(fields[7])
    if not count or count % 1 ~= 0 or count < 1 or count > 9007199254740991 or
        count <= (session.panel_action_ack or 0) then return end
    session.panel_action_ack = count
    if revision ~= session.revision or not ready(session) then return end
    visit(session, function(owner, id, action)
        if action.ticket == ticket and action.values.enabled and matches(action.values, session) and allowed() then
            clicked(owner, id)
        end
    end)
end

function M.publish(session)
    local rows = M.rows(session)
    if #rows == 0 and not session.panel_action_published then return end
    local packet = Protocol.pack(session.client, session.sequence, session.revision, session.token,
        session.panel_action_ack or 0, session.panel_action_binding or 0, Protocol.encode(Json.encode(rows)))
    if session.panel_action_state == packet then return end
    local ok = write("panel_actions_state", packet)
    if ok then session.panel_action_state, session.panel_action_published = packet, true end
end

return M
