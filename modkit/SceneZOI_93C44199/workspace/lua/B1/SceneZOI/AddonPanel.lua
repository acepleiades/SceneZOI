-- Data-only actions owned by an integration for the lifetime of a scene.
local Config = require("SceneZOI.Config")
local Control = require("SceneZOI.AddonControl")
local Json = require("SceneZOI.Json")
local Protocol = require("SceneZOI.Protocol")
local V = require("SceneZOI.DataValidation")

local M = {}
local dock_limits, last_ticket = {top = 8, bottom = 128}, 0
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

local function policy_row(session, control)
    local policy = (session.node._participant_policy_state or {})[control.policy_id]
    return policy and policy.visible and policy.participants[control.participant_id]
end

local function enabled(session, values, chooser)
    if not values.enabled then return false end
    local control = values.policy_control
    if not control then return true end
    if session.participant_policy_swap then return false end
    local row = policy_row(session, control)
    local contact = row and row.player_contact
    if contact == false then return false end
    return not contact or chooser == nil or chooser == control.participant_id or chooser == contact.other_id
end

local function label(value)
    V.name(value)
    assert(#value <= 120 and not value:find("%c") and not value:find("\226\128[\168\169]") and
        (not utf8 or utf8.len(value)), "Invalid panel action label")
    return value
end

local function presentation(session, action)
    local control = action.values.policy_control
    if not control then return true, action.values.pressed end
    local row = policy_row(session, control)
    local pressed
    if row then
        local field = control.toggle == "auto" and "auto" or "on"
        pressed = row[field]
    end
    if action.policy_pressed ~= pressed then
        last_ticket = last_ticket + 1
        action.policy_pressed, action.ticket = pressed, last_ticket
    end
    return pressed ~= nil, pressed
end

function M.set(session, owner, args, policy_control)
    local id = V.id(args.action_id)
    local title = label(args.label)
    local dock = args.dock or "top"
    assert(dock_limits[dock], "Invalid panel action dock")
    if args.group_id ~= nil then
        assert(dock == "bottom", "Panel action groups require the bottom dock")
        V.id(args.group_id)
    end
    if args.group_label ~= nil then
        assert(args.group_id, "Panel action group labels require a group ID")
        label(args.group_label)
    end
    local glyph
    if args.icon ~= nil then
        assert(dock == "bottom", "Panel icons require the bottom dock")
        glyph = (require("SceneZOI.Catalog").get_snapshot().panel_icons or {})[V.id(args.icon)]
        assert(glyph and args.control_style == "icon_toggle", "Expected a registered icon for an icon toggle")
    end
    if args.control_style ~= nil then
        assert(dock == "bottom" and type(args.pressed) == "boolean", "Control styles require a bottom-dock toggle")
        assert(args.control_style == "icon_toggle" and args.icon or args.control_style == "dial" and not args.icon,
            "Invalid toggle style or icon")
    end
    if args.group_layout ~= nil then
        assert(args.group_layout == "adaptive" and args.group_id, "Adaptive layout requires a bottom-dock group")
    end
    if args.show_state ~= nil then V.boolean(args.show_state) end
    assert(not args.show_state or dock == "bottom" and args.pressed ~= nil, "State labels require a bottom-dock toggle")
    if args.enabled ~= nil then V.boolean(args.enabled) end
    if args.pressed ~= nil then V.boolean(args.pressed) end
    if args.content_rating ~= nil then assert(ratings[args.content_rating], "Invalid panel action rating") end
    local layer = Control.layer(session, owner)
    local actions = layer.panel_actions or {}
    local previous = actions[id]
    if not previous or previous.values.dock ~= dock then
        local count = 0
        visit(session, function(_, _, action)
            if action.values.dock == dock then count = count + 1 end
        end)
        assert(count < dock_limits[dock], "panel_action_limit")
    end
    local values = {label = title, enabled = args.enabled ~= false, content_rating = args.content_rating,
        dock = dock, group = args.group_id and (owner .. "|" .. args.group_id), group_label = args.group_label,
        icon = args.icon, glyph = glyph, control_style = args.control_style, group_layout = args.group_layout,
        show_state = args.show_state == true or nil, policy_control = policy_control}
    if not policy_control then values.pressed = args.pressed end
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

function M.rows(session, chooser)
    local rows = Json.array({})
    if not session.started or session.stopping then return rows end
    local interactive = ready(session)
    visit(session, function(owner, id, action)
        local values = action.values
        if (interactive or values.dock == "bottom") and matches(values, session) then
            local visible, pressed = presentation(session, action)
            if visible then
                rows[#rows + 1] = {id = action.id, ticket = action.ticket, label = values.label, pressed = pressed,
                    enabled = interactive and enabled(session, values, chooser), order = owner .. "|" .. id,
                    dock = values.dock == "bottom" and "bottom" or nil, group = values.group, group_label = values.group_label,
                    icon = values.icon, glyph = values.glyph, control_style = values.control_style, group_layout = values.group_layout,
                    show_state = values.show_state, policy_toggle = values.policy_control and true or nil}
            end
        end
    end)
    table.sort(rows, function(a, b) return a.order < b.order end)
    local group_ids, sent_icons = {}, {}
    for _, row in ipairs(rows) do
        row.order = nil
        if row.glyph then
            if sent_icons[row.icon] then row.glyph = nil else sent_icons[row.icon] = true end
        end
        if row.group then
            group_ids[row.group] = group_ids[row.group] or row.id
            row.group = group_ids[row.group]
        end
    end
    return rows
end

function M.request(session, raw, allowed, clicked, chooser)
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
        if action.ticket == ticket and enabled(session, action.values, chooser) and matches(action.values, session) then
            -- Re-resolve the live toggle before accepting the ticket, even if
            -- the next panel snapshot has not reached the browser yet.
            if presentation(session, action) and action.ticket == ticket and allowed() then
                clicked(owner, id, V.copy(action.values.policy_control))
            end
        end
    end)
end

function M.publish(session, chooser)
    local rows = M.rows(session, chooser)
    if #rows == 0 and not session.panel_action_published then return end
    local packet = Protocol.pack(session.client, session.sequence, session.revision, session.token,
        session.panel_action_ack or 0, session.panel_action_binding or 0, Protocol.encode(Json.encode(rows)))
    if session.panel_action_state == packet then return end
    local ok = write("panel_actions_state", packet)
    if ok then session.panel_action_state, session.panel_action_published = packet, true end
end

return M
