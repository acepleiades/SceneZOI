local Config = require("SceneZOI.Config")
local Protocol = require("SceneZOI.Protocol")
local Native = require("SceneZOI.Native")
local Subsystems = require("SceneZOI.Subsystems")
local Session = require("SceneZOI.Session")
local Playback = require("SceneZOI.Playback")
local Clock = require("SceneZOI.Clock")
local Events = require("SceneZOI.Events")
local Diagnostics = require("SceneZOI.Diagnostics")
local Catalog = require("SceneZOI.Catalog")
local Binding = require("SceneZOI.Binding")
local V = require("SceneZOI.DataValidation")
local Appearance = require("SceneZOI.Appearance")
local TemporaryBody = require("SceneZOI.TemporaryBody")
local ClothingCoverage = require("SceneZOI.ClothingCoverage")
local OutfitControl = require("SceneZOI.OutfitControl")
local AttachmentPreview = require("SceneZOI.AttachmentPreview")
local Settings = require("SceneZOI.Settings")
local Localization = require("SceneZOI.Localization")
local Personality = require("SceneZOI.Personality")
local VoicePersonality = require("SceneZOI.VoicePersonality")
local Json = require("SceneZOI.Json")
local M = {actors = {}}
local registrations, unregistrations, non_owner_unregistrations = 0, 0, 0
local last_registered_id, last_unregistered_id
local registered_actor_ids = {}
local deferred_registrations = 0

local CompletionEffects = require('SceneZOI.CompletionEffects')
local AttachmentEmission = require('SceneZOI.AttachmentEmission')
local Tasks = require('SceneZOI.Tasks')
local TaskRoutes = require('SceneZOI.TaskRoutes')
local Furniture=require('SceneZOI.Furniture')
local ShowerWater=require('SceneZOI.ShowerWater')
local Controller=require('SceneZOI.Controller')
local FirstPerson=require('SceneZOI.FirstPerson')
local HoverOutline=require('SceneZOI.HoverOutline')
local ThoughtIcons=require('SceneZOI.ThoughtIcons')
local Save=require('SceneZOI.SaveBridge')
local Autosave=require('SceneZOI.Autosave')
local Addons=require('SceneZOI.AddonAPI')
local Search=require('SceneZOI.SceneSearch')
local SceneVisuals=require('SceneZOI.SceneVisuals')
local Control=require('SceneZOI.AddonControl')
local Effects=require('SceneZOI.AddonEffects')
local ModeGuard=require('SceneZOI.ModeGuard')
local Sessions=require('SceneZOI.Sessions')
local Plan = require("SceneZOI.Plan")
local AddonPanel = require("SceneZOI.AddonPanel")
local ParticipantPolicies = require("SceneZOI.ParticipantPolicies")
local AutoRules = require("SceneZOI.ParticipantAutoRules")
-- Session tokens (client.sequence.serial) key the save journal's recovery records, which outlive this Lua state.
-- The serial starts at a number of this launch's own (time and chance), not at 0: a new session can never reuse the
-- token of a record deferred from an earlier launch. The token keeps its shape (the last field is digits).
local serial = (os.time() % 100000) * 10000 + math.random(0, 9999)
local poll_elapsed = 0
local panel_poll_elapsed, panel_poll_interval = 0, 0.030
local state_value
local boot_request, last_save_request
local direct_serial, focus_serial = 0, 0
local background_client
local completed, completion_order = {}, {}
local shown_end_notice
local pending_focus, last_focus
local last_start_packet
local rejected_focus = {}
local host_diagnostic_seconds = 0
local DIAGNOSTIC_LIMIT = 1000000000

local function command(name, key)
    return name .. " mod_id=" .. Config.mod_id .. " section=" .. Config.section .. " key=" .. key
end

function M.diagnostic(value)
    local safe = tostring(value):gsub("[^%w_.:+%-]", "_"):sub(1, 1500)
    pcall(inzoi.cli.execute, command("uimod.cfg_save", "diagnostic") .. " value=" .. safe)
    -- Cleanup publishes a final status immediately; keep the cause available after it finishes.
    if tostring(value):find("failed:", 1, true) then
        pcall(inzoi.cli.execute, command("uimod.cfg_save", "last_error") .. " value=" .. safe)
    end
    print("[SceneZOI] " .. tostring(value))
end

local function read(key)
    local ok, message, data = inzoi.cli.execute(command("uimod.cfg_load", key))
    if ok then return data or message end
end

local function publish(client, sequence, phase, code, stop_notice)
    local value = Protocol.pack(client or "none", sequence or 0, phase, code or "ok", stop_notice)
    if value == state_value then return end
    local ok, message = inzoi.cli.execute(command("uimod.cfg_save", "state") .. " value=" .. value)
    if ok then state_value = value
    else print("[SceneZOI] Status bridge failed: " .. tostring(message)) end
end

local function remember(client, sequence, phase, code, actor, silent, stop_notice)
    local key = client .. "|" .. sequence
    if not completed[key] then completion_order[#completion_order + 1] = key end
    completed[key] = {phase = phase, code = code, actor = actor, stop_notice = stop_notice}
    if #completion_order > 32 then completed[table.remove(completion_order, 1)] = nil end
    if not silent then publish(client, sequence, phase, code, stop_notice) end
end

local function tell(participant, kind, content)
    if kind == "SceneZOI.Prepare" or kind == "SceneZOI.Heartbeat" then
        local observed = participant.lease_send_diagnostic
        if not observed then
            observed = {prepare_attempts = 0, heartbeat_attempts = 0}
            participant.lease_send_diagnostic = observed
        end
        local count = kind == "SceneZOI.Prepare" and "prepare_attempts" or "heartbeat_attempts"
        observed[count] = math.min(observed[count] + 1, DIAGNOSTIC_LIMIT)
        observed.last_kind, observed.last_attempt_at = kind, host_diagnostic_seconds
        -- The route may queue the message, or native delivery may fail later.
        -- These counters describe host attempts, never simulation receipt.
    end
    require("SceneZOI.SimulationRoute").send(participant.actor, kind, content)
end

local function notify(current, name, code, source)
    current.event_index = (current.event_index or 0) + 1
    local snapshot = Session.snapshot(current)
    snapshot.event_index = current.event_index
    Events.emit(name, snapshot, code, {client = current.client, sequence = current.sequence, source = source,
        unload_detail = name == "session_ended" and current.unload_detail or nil})
end

-- Only the session the controls are bound to writes the controls' mailboxes.
local function has_panel(current) return Sessions.focused() == current end

local function controlling_participant_id(current)
    local known, id = pcall(Controller.controlled_id, M.actors)
    if known and id ~= nil and Sessions.holder(id) == current.token then return id end
end

local function is_controlling_participant(current) return controlling_participant_id(current) ~= nil end

local function publish_phase(current, phase, code)
    if has_panel(current) then publish(current.client, current.sequence, phase, code) end
end

local function phase_of(current)
    return current.stopping and "exiting" or current.preparing and "preparing" or "playing"
end

-- Tells the controls which session they now show; the panel follows the controlled Zoi.
local function publish_focus(ended, phase, code, stop_notice)
    focus_serial = focus_serial + 1
    local current = Sessions.focused()
    local value
    if current then
        shown_end_notice = nil
        value = Protocol.pack(focus_serial, current.token, current.client, current.sequence,
            current.revision, current.node.id, phase_of(current))
    elseif ended then
        -- Focus and status are polled independently. Deliver the terminal status
        -- here too so losing focus never races the notice off the screen.
        value = Protocol.pack(focus_serial, "none", ended.client, ended.sequence, phase, code, stop_notice)
    else
        value = Protocol.pack(focus_serial, "none")
    end
    pcall(inzoi.cli.execute, command("uimod.cfg_save", "focus_session") .. " value=" .. value)
end

local function publish_playback(current)
    if not has_panel(current) then return end
    local clock = current.clock
    local packet = Protocol.pack(current.client, current.sequence, current.last_speed_command, clock.index,
        string.format("%.4f", clock.scale), string.format("%.4f", clock.effective),
        current.token, current.camera_viewer or "none", FirstPerson.active(current) and "on" or "off", current.camera_ack or 0)
    if current.playback_state == packet then return end
    local ok, message = inzoi.cli.execute(command("uimod.cfg_save", "playback_state") .. " value=" .. packet)
    if ok then current.playback_state = packet
    else M.diagnostic("Playback status will retry: " .. tostring(message)) end
end

local function select_playback_speed(current, index, source)
    if current.clock:select(index) then notify(current, "playback_speed_changed", nil, source) end
    publish_playback(current)
end

local function apply_plan_speed(current)
    local index = Plan.speed_index(current)
    if index and index ~= current.clock.index then select_playback_speed(current, index, "auto_plan") end
end

local function playback_request(raw, paused)
    local current = Sessions.focused()
    local fields = Protocol.unpack(raw)
    if not current or current.stopping or not fields or fields[1] ~= current.client or
        fields[2] ~= current.sequence or fields[3] ~= "speed" then return end
    local count, index = tonumber(fields[4]), tonumber(fields[5])
    if not count or count % 1 ~= 0 or count <= 0 or not index or index % 1 ~= 0 or
        not Config.playback_speeds[index] then return end
    if count > current.last_speed_command then
        current.last_speed_command = count
        if not paused and not Plan.speed_index(current) then select_playback_speed(current, index, "player"); return end
        Diagnostics.record("playback_speed_refused", {session_id = current.token, code = paused and "game_paused" or "speed_locked", requested_index = index})
    end
    publish_playback(current)
end

-- Only the scene with the controlled Zoi may hold the single global autosave suspension.
local function reconcile_autosave()
    local focused = Sessions.focused()
    if focused and not focused.stopping then
        local ok, err = pcall(Autosave.transfer, focused.token)
        if not ok then M.diagnostic("Autosave suspension failed: " .. tostring(err)) end
    else
        Autosave.restore() -- Independent retries continue while idle if the setting write fails.
    end
end

-- What this session's cleanup could not confirm stays in the journal for later recovery.
local function retain_unconfirmed(old)
    local unconfirmed = {}
    for _, participant in ipairs(old.participants) do
        if not participant.released then unconfirmed[#unconfirmed + 1] = participant.id end
    end
    for _, participant in ipairs(old.unloaded or {}) do
        if participant.restoration == "deferred_recovery" or participant.presentation_deferred then
            unconfirmed[#unconfirmed + 1] = participant.id
        end
    end
    pcall(Save.finish, old.token, unconfirmed, old.furniture ~= nil and not old.furniture_released)
    return #unconfirmed == 0
end

local function finish_stop(old, code)
    if not Sessions.has(old) then return end
    local had_panel = has_panel(old)
    local addon_stop = old.stop_origin.addon_id ~= nil
    -- The panel's focus can lag behind a character switch by a poll interval.
    local show_for_current = had_panel and (not addon_stop or
        old.addon_stop_observed and is_controlling_participant(old))
    if show_for_current and old.stop_reason == "participant_unloaded" then
        show_for_current = is_controlling_participant(old)
    end
    old.final_focus = had_panel or old.focus_at_stop == true
    local confirmed = retain_unconfirmed(old)
    Sessions.remove(old)
    AutoRules.end_session(old.token)
    if had_panel and Catalog.publish then pcall(Catalog.publish)end
    reconcile_autosave()
    code = code or "ok"
    old.ended = true
    old.cleanup_code=code
    old.cleanup_complete=Session.cleanup_complete(old) and confirmed
    Effects.retain(old)
    notify(old, "session_ended", code)
    Diagnostics.watch_exit(old)
    Control.ended(old,Session.snapshot(old))
    local controlled = Session.controlled(old)
    local normal = {ok = true, saving = true, character_editor = true, addon_requested = true, lifetime_expired = true, owner_expired = true,
        goal_unreachable = true, required_stage_unavailable = true, no_progress = true, playback_budget_exceeded = true,
        sofa_unavailable = true}
    local panel_code, stop_notice = code, nil
    if old.stop_origin.addon_id and (code == "ok" or code == "addon_requested") then
        if old.cleanup_complete then
            stop_notice = Protocol.encode(old.stop_display_reason) -- "00" means use the localized default.
        else
            panel_code = "restore_error"
        end
    end
    -- Store a quiet close for both the focused panel and later replays of
    -- the same Start. Keep the real end code for logs, add-ons and recovery.
    -- A separate cleanup failure must still reach the panel.
    if code == "participant_unloaded" or (code == "furniture_changed" and old.furniture_unloaded) then
        panel_code = "ok"
    end
    local panel_phase = normal[panel_code] and "idle" or "error"
    if show_for_current and stop_notice then
        local members = {}
        for _, participant in ipairs(old.participants) do members[participant.id] = true end
        shown_end_notice = {client = old.client, sequence = old.sequence, members = members}
    end
    -- Background completions retire the request without leaving a notice to display on return.
    remember(old.client, old.sequence, panel_phase, panel_code, controlled and controlled.actor, not show_for_current, stop_notice)
    if had_panel then
        pcall(inzoi.cli.execute,command('uimod.cfg_save','last_exit')..' value='..Protocol.pack(old.client,old.sequence,code,old.stop_code))
        if show_for_current then publish_focus(old, panel_phase, panel_code, stop_notice)
        else
            publish("none", 0, "idle", "ok")
            publish_focus()
            pending_focus = {actor = controlled and controlled.actor, age = 0, client = old.client, sequence = old.sequence}
        end
        if code=='saving'then
            pcall(require('SceneZOI.Localization').toast,'SceneZOI ended because the game is saving.')
        end
    end
    M.diagnostic("Ended " .. old.token .. ": " .. code .. (old.unload_detail and " - " .. old.unload_detail or ""))
end

local function finish_if_ready(current)
    if Sessions.has(current) and Session.cleanup_ready(current) then
        finish_stop(current, current.stop_code)
    end
end

-- Only an ordinary end may leave Zois where the scene put them; anything else uses the original snapshot.
local function stays_in_place(old)
    return old.exit_policy == "stay" and (old.stop_code == "ok" or old.stop_code == "addon_requested")
end

local function request_release(old)
    if old.furniture and not old.furniture_released and not old.furniture_deferred then
        local ok,err=pcall(tell,old.furniture_owner,'SceneZOI.Furniture',Protocol.pack(old.token,old.furniture.id,'release',old.furniture_ready and 'held' or 'unconfirmed',
            old.furniture.selected_pair_id or 'none',old.furniture.slots and Protocol.encode(Json.encode(old.furniture.slots))or 'none',
            old.furniture.spot_ids and Protocol.encode(Json.encode(old.furniture.spot_ids))or 'none'))
        if not ok then M.diagnostic('Furniture release delivery will retry: '..tostring(err))end
    end
    if not old.addon_effects_restored then
        local ok,err=pcall(Effects.restore,old);old.addon_effects_restored=ok
        if not ok then M.diagnostic('Add-on effect cleanup will retry: '..tostring(err))end
    end
    if not old.clothing_coverage_restored then
        local ok, err = pcall(ClothingCoverage.restore, old)
        old.clothing_coverage_restored = ok
        if not ok then M.diagnostic("Clothing coverage cleanup will retry: " .. tostring(err)) end
    end
    if not old.subsystems_restored then
        local ok, err = pcall(old.subsystems.restore, old.subsystems)
        old.subsystems_restored = ok
        if not ok then M.diagnostic("Attachment cleanup failed: " .. tostring(err)) end
    end
    if not old.temporary_bodies_restored then
        local ok, err = pcall(TemporaryBody.restore, old)
        old.temporary_bodies_restored = ok
        if not ok then M.diagnostic("Temporary body cleanup will retry: " .. tostring(err)) end
    end
    local stay = stays_in_place(old)
    for _, participant in ipairs(old.participants) do
        participant.keep_position = stay
        if not participant.client_restored then
            local ok, err = pcall(Native.restore, participant)
            participant.client_restored = ok
            if not ok and participant.restore_error ~= tostring(err) then
                participant.restore_error = tostring(err)
                M.diagnostic("Client restore failed: " .. tostring(err))
            end
        end
        if not participant.released then
            local snapshot = old.save_ready and old.save_records and old.save_records[participant.id]
            local ok, err = pcall(tell, participant, "SceneZOI.Release", Protocol.pack(old.token,
                stay and "stay" or "restore", snapshot and Protocol.encode(Json.encode(snapshot)) or "none"))
            if not ok then M.diagnostic("Release delivery failed: " .. tostring(err)) end
        end
    end
    finish_if_ready(old)
end

local function stop_session(old, code)
    if old.water then ShowerWater.stop(old) end
    HoverOutline.leave(old)
    ThoughtIcons.leave(old)
    FirstPerson.leave(old)
    require("SceneZOI.Speech").cancel(old,nil,"session_ending")
    if old.stopping then request_release(old); return end
    -- Initialize all cleanup state before callbacks can acknowledge a release.
    old.stop_reason=code or 'ok'
    old.focus_at_stop=has_panel(old)
    old.stop_origin=old.stop_origin or {source='framework',reason=old.stop_reason}
    if old.stop_origin.addon_id then old.addon_stop_observed = is_controlling_participant(old) end
    old.stopping, old.stop_code, old.age, old.heartbeat = true, code or "ok", 0, 0
    reconcile_autosave()
    if has_panel(old) then
        pcall(inzoi.cli.execute,command('uimod.cfg_save','last_stop')..' value='..Protocol.pack(old.client,old.sequence,old.stop_code,old.node.id))
    end
    notify(old, "session_ending", old.stop_code)
    publish_phase(old, "exiting", old.stop_code)
    request_release(old)
end

-- With a token: that session. Without one: the session the controls show.
function M.stop(code, token)
    if token then
        local target = Sessions.get(token)
        if target then stop_session(target, code) end
        return
    end
    if code=='mod_unloaded'then HoverOutline.leave();Autosave.restore()end
    if code=='mod_unloaded'or code=='saving'then
        ThoughtIcons.leave()
        for _,current in ipairs(Sessions.list())do stop_session(current,code)end
        if code=='mod_unloaded'then SceneVisuals.restore()end
        return
    end
    local old = Sessions.focused()
    if old then stop_session(old, code) end
end

-- Edge IDs belong to the source, even when multiple menus share a destination.
local function panel_exclusions(current, pass)
    local node = current.node
    if pass.menus[node.id] then return pass.menus[node.id] end
    local blocked = {}
    for _, edge in ipairs(node.navigation or {}) do
        if not Catalog.allowed(pass.scope.nodes[edge.target], current, pass) then
            blocked[#blocked + 1] = edge.id
        end
    end
    pass.menus[node.id] = "+" .. table.concat(blocked, "+")
    return pass.menus[node.id]
end

local function publish_node(current, code, heartbeat)
    if not has_panel(current) then return end
    local pass = Catalog.navigation_pass(current)
    if heartbeat and pass.menus[current.node.id] then return end
    local packet = Protocol.pack(current.client, current.sequence, current.revision,
        current.node.id, current.last_navigation, code or "ok", current.token,
        current.lovable_blocked and 0 or 1, panel_exclusions(current, pass))
    if current.node_state == packet then return end
    local ok, message = inzoi.cli.execute(command("uimod.cfg_save", "navigation_state") .. " value=" .. packet)
    assert(ok, message or "Could not publish scene navigation")
    current.node_state = packet
end

local function publish_plan(current)
    if not has_panel(current) then return end
    local plan = current.plan
    local packet = plan and Protocol.pack(current.client, current.sequence, 1, plan.auto_mode and 1 or 0, plan.stage, plan.stage_count, Plan.speed_index(current) and 1 or 0)
        or Protocol.pack(current.client, current.sequence, 0, 0, 0, 0, 0)
    if current.plan_state == packet then return end
    pcall(inzoi.cli.execute, command("uimod.cfg_save", "plan_state") .. " value=" .. packet)
    current.plan_state = packet
end

local function guard_presentation(current, dt)
    -- Native merging normally omits clothing-covered body regions. Unmerged
    -- bodies need that same mask before region attachments add their own mask.
    local ready = ClothingCoverage.guard(current)
    current.subsystems:guard(dt, current.started and not current.preparing)
    return ready
end

local function keep_body_unmerged(current, participant)
    return current.node._body_variants and current.node._body_variants[participant.role] ~= nil or
        current.subsystems:keep_body_unmerged(participant, current.node,
            require("SceneZOI.Binding").resolve(current.participants, current.node))
end

local function prepare_packet(current, participant)
    return Protocol.pack(current.token, current.initiator, current.node.id, current.revision,
        keep_body_unmerged(current, participant) and 1 or 0, participant.role,
        Protocol.encode(Json.encode(Catalog.simulation(current.node,participant,current.participants))))
end

local function plan_allows(plan, node_id)
    local restrictions = plan and plan.auto_restrictions
    if not restrictions then return true end
    local nodes = Catalog.get_snapshot().nodes
    return Search.allowed(nodes, nodes[node_id], restrictions)
end

local function auto_allows(current, node_id)
    return not (current.plan and current.plan.auto_mode) or plan_allows(current.plan, node_id)
end

local function create_session(client, sequence, initiator, node_id, roster, furniture_id, addon, furniture_pair_id, solo_launcher, background)
    local node = Catalog.get(node_id)
    local restrictions = addon and addon.restrictions or solo_launcher and Config.solo_restrictions
    if addon or restrictions then
        assert(Search.allowed(Catalog.get_snapshot().nodes,node,restrictions),'Scene is restricted for this session')
    end
    if addon then
        assert(plan_allows(addon.plan, node_id), 'Scene is restricted in Auto-mode')
    end
    assert((node.furniture~=nil)==(furniture_id~=nil),'Scene requires the matching furniture context')
    local furniture=furniture_id and Furniture.prepare(furniture_id,node,furniture_pair_id)or nil
    local participants, participant_ids, seen, roles = {}, {}, {}, {}
    for assignment in roster:gmatch("[^+]+") do
        local role, id = assignment:match("^([%w_.-]+):(%d+)$")
        assert(role and node.participants[role] and not roles[role] and not seen[id], "Invalid or duplicate role assignment")
        local holder = Sessions.holder(id)
        assert(not holder or (addon and holder == addon.token), "A participant is already in another session.")
        local actor = assert(M.actors[id], "All participants must be loaded nearby")
        local participant = Native.capture(actor)
        participant.id, participant.role = id, role
        Appearance.capture(participant)
        participants[#participants+1], participant_ids[#participant_ids+1] = participant, id
        roles[role], seen[id] = true, true
    end
    assert(seen[initiator], "Scene initiator must belong to the fixed roster")
    require("SceneZOI.Binding").resolve(participants, node)
    Catalog.resolve_appearance(node, participants, addon and addon.appearance or {})
    local assets, duration = Catalog.load(node)
    local loaded_subsystems = Subsystems.load(node, duration)
    serial = serial + 1
    local from_picker = not addon or addon.from_picker == true
    local current = Session.new({
        token = client .. "." .. sequence .. "." .. serial, client = client, sequence = sequence,
        initiator = initiator, participant_ids = participant_ids, participants = participants,
        start_origin = {source = solo_launcher and 'solo_launcher' or from_picker and 'manual_picker' or 'addon',
            operation = from_picker and 'start' or addon.req.operation, initiator_id = initiator,
            background = background == true, planned = addon ~= nil and addon.plan ~= nil},
        assets = assets, node = node, duration = duration, require_resolved_outfit = true,furniture=furniture,anchor=furniture and furniture.anchor,
        appearance_selections = require('SceneZOI.DataValidation').copy(addon and addon.appearance or {}),
        session_restrictions = require('SceneZOI.DataValidation').copy(restrictions),
    })
    current.tasks=Tasks.new(Catalog.get_snapshot().tasks,participants,node)
    for _,person in ipairs(participants) do
        person.task_name = person.outfit_name and Protocol.decode(person.outfit_name) or person.id
    end
    current.subsystems = Subsystems.new(current, loaded_subsystems)
    require('SceneZOI.VariantSelection').report(current)
    if furniture then
        current.furniture_owner=participants[1]
        for _,participant in ipairs(participants)do if participant.id==initiator then current.furniture_owner=participant end end
    end
    if addon then
        current.addon_id,current.addon_client_id,current.request_id=addon.req.addon_id,addon.req.client_id,addon.req.request_id
        current.addon_context=require('SceneZOI.DataValidation').copy(addon.context)
    end
    assert(not Save.overlaps(participant_ids, furniture_id,furniture and furniture.spot_ids), "restore_pending")
    if not addon then assert(Sessions.reserve(current.token, participant_ids, furniture_id,furniture and furniture.spot_ids)) end
    return current
end

-- A standing scene that would crowd another one moves to the nearest safe floor. Beds are simply busy.
local function plan_placement(current, must_fit)
    if current.furniture then return end
    local owner = current.participants[1]
    for _, participant in ipairs(current.participants) do
        if participant.role == current.node.anchor_participant then owner = participant end
    end
    -- The picker's NPC scene plays where the first Zoi picked is standing.
    for _, participant in ipairs(current.participants) do
        if current.origin_id and tostring(participant.id) == current.origin_id then owner = participant; current.place_owner = participant end
    end
    local point = owner.actor:K2_GetActorLocation()
    if Sessions.spot_free(current.token, point, Config.standing_spacing_cm) then
        Sessions.claim_spot(current.token, point)
        return
    end
    current.placement_pending, current.placement_must_fit = true, must_fit
    local taken = {}
    for _, spot in ipairs(Sessions.spots(current.token)) do
        taken[#taken + 1] = string.format("%.1f,%.1f", spot.X, spot.Y)
    end
    tell(owner, "SceneZOI.Placement", Protocol.pack(current.token, Config.standing_spacing_cm,
        Protocol.encode(table.concat(taken, ";"))))
end

local function begin(fields)
    local client, sequence, _, initiator, node_id, roster = table.unpack(fields)
    assert(initiator and roster, "Scene entry needs an initiator and explicit role assignments")
    local addon=Addons.context(fields[8]~='none'and fields[8]or nil,fields)
    assert(addon or not Addons.has_pending(),'Another scene start is pending')
    local furniture_id=fields[7]~='none'and fields[7]or nil
    -- Keep the original launcher's policy even if debug mode changes during the session.
    local solo_launcher = not addon and fields[10] == 'solo' or nil
    local current = create_session(client, sequence, initiator, node_id, roster, furniture_id, addon,fields[9]~='none'and fields[9]or nil,solo_launcher)
    current.manual_sofa_start = not addon and current.furniture and current.furniture.profile.kind=='sofa.pair' or false
    Sessions.add(current)
    Sessions.focus(current)
    Addons.created(addon,current)
    if Catalog.publish then Catalog.publish(current)end
    Autosave.transfer(current.token)
    publish(client, sequence, "preparing", "ok")
    publish_focus()
    publish_plan(current)
    plan_placement(current, false)
    notify(current, "session_preparing")
    M.diagnostic("Preparing " .. current.token)
    for _,participant in ipairs(current.participants)do tell(participant,'SceneZOI.Prepare',prepare_packet(current,participant))end
end

-- Every start limit in one place: NPC-only scenes are capped, a player's own never are.
function M.npc_only_count()
    local count = 0
    for _, current in ipairs(Sessions.list()) do if current.npc_only then count = count + 1 end end
    return count
end

local function start_distance_ok(anchor, others, limit)
    local origin = anchor:K2_GetActorLocation()
    for _, actor in ipairs(others) do
        local point = actor:K2_GetActorLocation()
        local dx, dy, dz = point.X - origin.X, point.Y - origin.Y, point.Z - origin.Z
        if dx * dx + dy * dy + dz * dz > limit * limit then return false end
    end
    return true
end

-- Checked again just before playback: they may have drifted since the start was accepted.
local function participants_close(current)
    if not current.max_start_distance_cm then return true end
    local anchor, actors = current.participants[1].actor, {}
    local object = current.furniture and Furniture.actor(current.furniture.id)
    for _, person in ipairs(current.participants) do
        actors[#actors + 1] = person.actor
        if person.role == current.node.anchor_participant then anchor = person.actor end
    end
    return start_distance_ok(object or anchor, actors, current.max_start_distance_cm)
end

function M.check_start_distance(node, bindings, limit, furniture_id)
    local anchor = assert(M.actors[bindings[node.anchor_participant]], "Participant is not loaded")
    local others = {}
    for _, id in pairs(bindings) do others[#others + 1] = assert(M.actors[id], "Participant is not loaded") end
    local object = furniture_id and Furniture.actor(furniture_id)
    assert(start_distance_ok(object or anchor, others, limit), "participant_too_far")
end

-- A scene that does not need the panel: no UI round trip, and it can run beside the player's own.
function M.start_background(row)
    local npc_only = not row.has_household
    assert(not npc_only or M.npc_only_count() < Config.max_npc_sessions, "session_limit")
    local entry = row.entry
    local assignments = {}
    for role, id in pairs(entry.bindings) do assignments[#assignments + 1] = role .. ":" .. id end
    table.sort(assignments)
    direct_serial = direct_serial + 1
    local current = create_session(background_client, tostring(direct_serial), entry.initiator, entry.node,
        table.concat(assignments, "+"), entry.furniture, row,entry.furniture_pair_id,nil,true)
    current.npc_only, current.lifetime, current.exit_policy = npc_only, row.lifetime, row.placement.exit
    current.origin_id = row.origin_id
    if row.plan then current.plan = Plan.new(row.plan) end
    current.max_start_distance_cm = row.placement.max_start_distance_cm
    Sessions.add(current)
    Addons.created(row, current)
    apply_plan_speed(current)
    plan_placement(current, true)
    notify(current, "session_preparing")
    M.diagnostic("Preparing background " .. current.token)
    for _,participant in ipairs(current.participants)do tell(participant,'SceneZOI.Prepare',prepare_packet(current,participant))end
    return current.token
end

function M.renew_session(id)
    local current = assert(Sessions.get(id), "session_not_found")
    current.lease_age = 0
end
function M.furniture_reply(actor,fields)
    local c=Sessions.get(fields[1])
    if not c or not c.furniture or fields[2]~=c.furniture.id or actor~=c.furniture_owner.actor then return end
    if c.furniture.selected_pair_id and fields[7]~=c.furniture.selected_pair_id then return end
    if c.furniture.selected_pair_id and fields[3]=='held'then
        local ok,slots=pcall(Json.decode,Protocol.decode(fields[8])or '')
        if not ok or not require('SceneZOI.FurniturePairs').same_slots(slots,c.furniture.slots)then
            Diagnostics.record('furniture_reply', {session_id=c.token, furniture_id=fields[2], owner_id=c.furniture_owner.id,
                furniture_pair_id=c.furniture.selected_pair_id, code='invalid_reservation', reason='native_slots_mismatch', stopping=c.stopping==true})
            stop_session(c,'furniture_unavailable');return
        end
        c.furniture.slots=slots
    end
    if (not c.furniture_ready or fields[3]~='held') and not (c.stopping and c.furniture_released) then
        Diagnostics.record('furniture_reply', {session_id=c.token, furniture_id=fields[2], owner_id=c.furniture_owner.id,
            furniture_pair_id=fields[7]~='none'and fields[7]or nil,
            code=fields[3], reason=fields[4], component=fields[5], slot=fields[6], stopping=c.stopping==true})
    end
    if c.stopping then
        if fields[3] == 'released' then
            c.furniture_released, c.furniture_deferred = true, nil
            finish_if_ready(c)
        end
        return
    end
    if fields[3]=='preparing'then
        c.furniture_wait=fields[4]or 'native_preparation'
        return
    end
    if fields[3]~='held'then
        -- A manual start can lose its selected seats after the picker closes.
        -- Only ordinary availability denials before playback are quiet; native
        -- teardown/mapping failures and interruptions of a playing scene keep
        -- their error panel and diagnostic details.
        local unavailable={native_occupied=true,held_by_other_scene=true,native_entity_ineligible=true,
            furniture_unloaded=true,no_slot_available=true}
        if c.manual_sofa_start and not c.started and fields[3]=='busy'and unavailable[fields[4]]then
            pcall(Localization.toast,'The requested seats on this sofa are unavailable for this scene.')
            stop_session(c,'sofa_unavailable')
        else stop_session(c,'furniture_unavailable')end
        return
    end
    if not c.furniture_ready then
        c.furniture_ready=true
        c.furniture_wait=nil
        for _,p in ipairs(c.participants)do tell(p,'SceneZOI.Commit',Protocol.pack(c.token))end
    end
end

local function start_playback(current)
    Playback.enter(current)
    current.preparing = false
    ParticipantPolicies.enter(current)
    for _, participant in ipairs(current.participants) do
        local location, rotation = participant.actor:K2_GetActorLocation(), participant.actor:K2_GetActorRotation()
        tell(participant, "SceneZOI.Anchor", Protocol.pack(current.token,
            location.X, location.Y, location.Z, rotation.Pitch, rotation.Yaw, rotation.Roll))
    end
    current.age = 0
    current.clock:reset_node()
    if not current.started then
        current.started = true
        if current.furniture then ShowerWater.begin(current) end
        notify(current, "session_started")
        for _, participant in ipairs(current.participants) do
            Diagnostics.record("wardrobe_ready", require("SceneZOI.WardrobeDiagnostics").sample(current, participant, "entry"))
        end
    end
    Control.enter(current)
    notify(current, "node_entered")
    publish_node(current)
    publish_phase(current, "playing", "ok")
    M.diagnostic("Playing " .. current.token .. " node=" .. current.node.id .. " revision=" .. current.revision)
end

function M.register(actor)
    local id = Protocol.id(actor:GetEntityId())
    registrations=registrations+1;last_registered_id=id
    -- A binding can begin before the native actor has its entity ID.
    local value=tonumber(id)
    if not value or value<0 then deferred_registrations=deferred_registrations+1;return nil end
    if M.actors[id] ~= actor then require("SceneZOI.SimulationRoute").forget(id) end
    M.actors[id] = actor
    registered_actor_ids[actor]=id
    return id
end

-- The actor is gone: stop touching it, and report honestly what is known about its restoration.
local function drop_unloaded(current, actor)
    for index, participant in ipairs(current.participants) do
        if participant.actor == actor then
            table.remove(current.participants, index)
            current.unloaded = current.unloaded or {}
            current.unloaded[#current.unloaded + 1] = participant
            participant.restoration = participant.released and "restored" or "deferred_recovery"
            if participant.changed and participant.desired and participant.transform and
                not (participant.restored and participant.restored.position) then
                participant.presentation_deferred = Save.defer_position(current.token, participant.id,
                    participant.desired, participant.transform)
            end
            if participant == current.furniture_owner and current.furniture and not current.furniture_released then
                -- Only this Zoi can release it. The journal keeps the furniture for when it returns.
                current.furniture_deferred = true
            end
            return true
        end
    end
end

function M.unregister(actor)
    -- Teardown may already have reset GetEntityId() to Invalid.
    local id = registered_actor_ids[actor] or Protocol.id(actor:GetEntityId())
    registered_actor_ids[actor]=nil
    unregistrations=unregistrations+1;last_unregistered_id=id
    if M.actors[id] ~= actor then non_owner_unregistrations=non_owner_unregistrations+1 end
    for _, current in ipairs(Sessions.list()) do
        if drop_unloaded(current, actor) then
            if not current.stopping then
                current.unload_detail = "inZOI unloaded Zoi " .. id .. ". This can happen when the controlled Zoi is far away."
            end
            stop_session(current, "participant_unloaded")
        end
    end
    -- A late on_end from an older object must not remove its replacement.
    if M.actors[id] == actor then
        M.actors[id] = nil
        require("SceneZOI.SimulationRoute").forget(id)
    end
end

-- Capture only when requested, not every tick or lifecycle callback.
function M.publish_actor_registration_status(requested_id)
    local ids={}
    for id in pairs(M.actors) do ids[#ids+1]=id end
    table.sort(ids)
    local count=#ids
    local equivalent
    for _,id in ipairs(ids) do
        if id~=requested_id and tonumber(id)==tonumber(requested_id) then equivalent=id;break end
    end
    while #ids>64 do table.remove(ids) end
    local identities={}
    for _,id in ipairs(ids) do
        local ok,current_id=pcall(function()return Protocol.id(M.actors[id]:GetEntityId())end)
        identities[#identities+1]={registered_id=id,current_id=ok and current_id or 'unavailable'}
    end
    local value={runtime_build=Config.build,requested_id=requested_id,
        actor_identities=Json.array(identities),deferred_register_calls=deferred_registrations,
        requested_registered=M.actors[requested_id]~=nil,registered_count=count,
        registered_ids=Json.array(ids),equivalent_numeric_id=equivalent,
        register_calls=registrations,unregister_calls=unregistrations,
        non_owner_unregister_calls=non_owner_unregistrations,
        last_registered_id=last_registered_id,last_unregistered_id=last_unregistered_id}
    local ok,message=inzoi.cli.execute(command('uimod.cfg_save','actor_registration')..' value='..Protocol.encode(Json.encode(value)))
    assert(ok,message)
    return value
end

function M.save_reply(actor,content)
    local fields=Protocol.unpack(content)
    if fields then Save.offer(Sessions.get(fields[1]),actor,fields)end
end

local release_causes = {
    host_request = true, lease_expired = true, simulation_save = true, simulation_load = true,
    simulation_end = true, participant_update_error = true, participant_message_error = true,
    retired_prepare = true, prepare_error = true, save_recovery = true, eligibility_changed = true,
}

local function diagnostic_seconds(value)
    return math.floor(math.min(math.max(value or 0, 0), DIAGNOSTIC_LIMIT) * 1000 + .5) / 1000
end

local function lease_send_diagnostic(current)
    local people, seen = Json.array({}), {}
    for _, roster in ipairs({current.participants, current.unloaded or {}}) do
        for _, person in ipairs(roster) do
            if not seen[person.id] then
                seen[person.id] = true
                local observed = person.lease_send_diagnostic or {}
                local ok, route = pcall(function()
                    return require("SceneZOI.SimulationRoute").status(person.actor)
                end)
                people[#people + 1] = {participant_id = person.id, role = person.role,
                    actor_registered = M.actors[person.id] == person.actor,
                    prepare_attempts = observed.prepare_attempts or 0,
                    heartbeat_attempts = observed.heartbeat_attempts or 0,
                    last_kind = observed.last_kind,
                    seconds_since_last_attempt = observed.last_attempt_at and
                        diagnostic_seconds(host_diagnostic_seconds - observed.last_attempt_at) or nil,
                    route = ok and route or {state = "unavailable"}}
            end
        end
    end
    return {last_dt = diagnostic_seconds(current.lease_host_last_dt),
        max_dt = diagnostic_seconds(current.lease_host_max_dt), participants = people}
end

local function report_participant_release(current, participant, cause, diagnostic, transport)
    if participant.release_cause_reported then return end
    participant.release_cause_reported = true
    Diagnostics.record("participant_release", {session_id = current.token, scene_id = current.node.id,
        participant_id = participant.id, role = participant.role, revision = current.revision,
        phase = phase_of(current), cause = release_causes[cause] and cause or "unreported",
        simulation_diagnostic = Diagnostics.detail(diagnostic), transport = transport,
        host_lease_diagnostic = lease_send_diagnostic(current)})
end

function M.reply(actor, content)
    local fields = Protocol.unpack(content)
    if fields and fields[2] == "released_unloaded" then
        -- Relayed through the controlled Zoi: this participant's own client actor is gone.
        pcall(Save.resolve, fields[1], fields[3])
        local owner = Sessions.get(fields[1])
        local cause = fields[4]
        if owner and release_causes[cause] and cause ~= "host_request" then
            for _, participants in ipairs({owner.participants, owner.unloaded or {}}) do
                for _, participant in ipairs(participants) do
                    if participant.id == fields[3] then
                        report_participant_release(owner, participant, cause, fields[5], "relay")
                        break
                    end
                end
            end
        end
        for _, participant in ipairs(owner and owner.unloaded or {}) do
            if participant.id == fields[3] then participant.released, participant.restoration = true, "released_on_unload" end
        end
        Control.note_restoration(fields[1], fields[3], "released_on_unload")
        return
    end
    local current = fields and Sessions.get(fields[1])
    if not current then return end
    local kind, detail = fields[2], fields[3]
    if kind == "placement" then
        if current.stopping or not current.placement_pending then return end
        current.placement_pending = nil
        local x, y, z = tonumber(fields[3]), tonumber(fields[4]), tonumber(fields[5])
        if x and y and z then
            local spot = {X = x, Y = y, Z = z}
            current.placement_tries = (current.placement_tries or 0) + 1
            if Sessions.spot_free(current.token, spot, Config.standing_spacing_cm) then
                current.spot = spot
                Sessions.claim_spot(current.token, spot)
            elseif current.placement_tries < 3 then
                -- Another scene took it while this one was looking.
                plan_placement(current, current.placement_must_fit)
            elseif current.placement_must_fit then
                stop_session(current, "placement_unavailable")
            end
        elseif current.placement_must_fit then
            stop_session(current, "placement_unavailable")
        end
        return
    end
    if kind == "overlay_cut" then
        local scan, interaction_id = fields[5], fields[6]
        local scan_id = scan and scan:match("^[1-9]%d*$") and math.tointeger(tonumber(scan))
        if current.stopping or not (current.preparing or current.started) or not current.save_ready or
            tonumber(fields[4]) ~= current.revision or not detail or not scan_id then return end
        for _, participant in ipairs(current.participants) do
            if participant.actor == actor and scan_id > (participant.overlay_scan_id or 0) then
                participant.overlay_scan_id = scan_id
                local ok, approved, count = pcall(Native.cut_task_overlays, participant, detail, interaction_id)
                local matches = ok and #approved > 0 and table.concat(approved, "+") or "none"
                tell(participant, "SceneZOI.OverlayCut", Protocol.pack(current.token, current.revision, scan, matches))
                if matches ~= "none" then
                    pcall(inzoi.cli.execute, command("uimod.cfg_save", "overlay_cut") .. " value=" ..
                        Protocol.pack(current.token, participant.id, count, matches))
                end
                break
            end
        end
        return
    end
    if kind == "prepare_wait" then
        if not current.stopping and current.preparing and tonumber(fields[4]) == current.revision then
            for _, participant in ipairs(current.participants) do
                if participant.actor == actor and not participant.node_ready then
                    Diagnostics.prepare_wait(current, participant, fields)
                    break
                end
            end
        end
        return
    end
    if kind == "released" then
        for _, participant in ipairs(current.participants) do
            if participant.actor == actor then
                if current.stopping then
                    participant.released, participant.restoration = true, "restored"
                    if fields[4] == "1" then pcall(Native.restore_position, participant) end
                    if detail ~= "ok" then current.stop_code = "restore_error" end
                    finish_if_ready(current)
                else
                    report_participant_release(current, participant, fields[5], fields[6], "direct")
                    -- The simulation can release before the UI save request reaches this poll.
                    local reason = fields[5] == "simulation_save" and "saving" or "interrupted"
                    stop_session(current, detail == "ok" and reason or detail)
                end
                break
            end
        end
        return
    end
    if fields[5] and kind ~= "outfit" and kind ~= "ready" then M.diagnostic("Participant preparation failed: " .. fields[5]) end
    if current.stopping then return end
    if kind == "outfit" then OutfitControl.receive(current, actor, fields); return end
    if current.outfit_change and kind == "ready" then return end
    if kind == "rejected" then
        Diagnostics.record("participant_rejected", {session_id=current.token, scene_id=current.node.id,
            revision=current.revision, participant_id=Protocol.id(actor:GetEntityId()), code=detail or "prepare_error",
                simulation_diagnostic=fields[5]})
        stop_session(current, detail or "prepare_error"); return
    end
    if kind ~= "ready" or not current.preparing or tonumber(fields[4]) ~= current.revision then return end
    for _, participant in ipairs(current.participants) do
        if participant.actor == actor then
            local body, control = detail:match("^(%a+):(%a+)$")
            assert(body and (control=="controlled" or control=="npc"), "Invalid participant identity reply")
            if not participant.node_ready then
                Diagnostics.record("participant_ready", {session_id=current.token, scene_id=current.node.id,
                    revision=current.revision, participant_id=participant.id, role=participant.role,
                    body=body, control=control, elapsed=current.age, wait=Diagnostics.wait_status(current, participant)})
            end
            participant.body, participant.control, participant.node_ready = body, control, true
            participant.lovable_blocked = fields[6] == "0"
            if current.revision == 1 and participant.autonomy_at_entry == nil then
                if fields[5] == "autonomy_entry:on" then participant.autonomy_at_entry = true end
                if fields[5] == "autonomy_entry:off" then participant.autonomy_at_entry = false end
            end
        end
    end
    if Session.all(current, "node_ready") then
        current.lovable_blocked = false
        for _, participant in ipairs(current.participants) do
            if participant.lovable_blocked then
                current.lovable_blocked = true
                break
            end
        end
        local ok = pcall(Session.bind, current)
        if not ok then stop_session(current, "binding_error"); return end
        -- B2 readiness does not mean that B1 has finished loading/attaching the object.
        -- Keep the scene in Preparing; the B1 tick opens playback only after that barrier.
        current.participants_ready = true
    end
end

local function change_node(current, node, assets, duration, loaded_subsystems)
    assert(Catalog.allowed(node, current), "Scene is restricted for this session")
    require("SceneZOI.Speech").cancel(current,nil,"node_leaving")
    notify(current, "node_leaving")
    current.participant_policy_swap = nil
    Playback.leave_node(current)
    local subsystems = Subsystems.new(current, loaded_subsystems)
    Session.change_node(current, node, assets, duration, subsystems)
    require('SceneZOI.VariantSelection').report(current)
    -- A verdict on an older node ("Scene navigation changed. Choose again.") must not come back with every later move.
    current.navigation_code = nil
    notify(current, "node_preparing")
    publish_phase(current, "preparing", "ok")
    for _, participant in ipairs(current.participants) do tell(participant, "SceneZOI.Prepare", prepare_packet(current, participant)) end
end

local function route_event(current,route,name,code)
    current.event_index = (current.event_index or 0) + 1
    local snapshot = Session.snapshot(current)
    snapshot.event_index = current.event_index
    snapshot.task_route = require("SceneZOI.DataValidation").copy(route)
    Events.emit(name,snapshot,code)
end

local function route_completion(current,route)
    local ok,node,assets,duration,loaded=pcall(function()
        local target=Catalog.task_destination(current.node,route,current)
        require("SceneZOI.Binding").resolve(current.participants,target)
        local clips,length=Catalog.load(target)
        return target,clips,length,Subsystems.load(target,length,current)
    end)
    if not ok then
        current.navigation_code="task_route_error"
        M.diagnostic("Task route unavailable: from="..route.source_node_id.." role="..route.participant_role..
            " task="..route.task_id.." target="..route.target.." cause="..tostring(node))
        route_event(current,route,"task_route_failed","task_route_error")
        publish_node(current,current.navigation_code)
        return
    end
    M.diagnostic("Task route selected: from="..route.source_node_id.." role="..route.participant_role..
        " participant="..route.participant_id.." task="..route.task_id.." target="..route.target)
    route_event(current,route,"task_route_selected")
    local shake = node.kind == "transition" and CompletionEffects.routed_shake(current.completion_effects, route)
    change_node(current,node,assets,duration,loaded)
    -- Queue after outgoing cleanup. The transition's playback entry starts its shake clock.
    if shake then current.completion_effects.pending_shake = shake end
end

local function finish_transition(current)
    if current.transition_finished then return true end
    current.transition_finished = true
    notify(current, "transition_completed")
    local ok, node, assets, duration, loaded = pcall(function()
        assert(auto_allows(current, current.node.destination), 'Scene is restricted in Auto-mode')
        local target = Catalog.transition_destination(current.node,current)
        local next_node = Plan.next_route_node(current)
        if next_node and next_node ~= target.id then
            target = Catalog.get(next_node, current)
        end
        require("SceneZOI.Binding").resolve(current.participants, target)
        local clips, length = Catalog.load(target)
        return target, clips, length, Subsystems.load(target, length, current)
    end)
    if not ok then
        M.diagnostic("Transition destination failed: " .. tostring(node))
        stop_session(current, "transition_destination_error")
        return false
    end
    change_node(current, node, assets, duration, loaded)
    return true
end

local function navigate(raw, paused)
    local current = Sessions.focused()
    local fields = Protocol.unpack(raw)
    if not current or current.stopping or not fields or fields[1] ~= current.client or
        fields[2] ~= current.sequence or fields[3] ~= "navigate" or fields[7] ~= current.token then return end
    local count, revision = tonumber(fields[4]), tonumber(fields[6])
    if not count or count % 1 ~= 0 or count <= 0 then return end
    -- A click can arrive before the panel sees pause. Consume it now so its
    -- retained mailbox cannot change poses unexpectedly when the clock resumes.
    if paused and count > current.last_navigation then
        current.last_navigation = count
        current.navigation_code = "navigation_locked"
        Diagnostics.record("navigation_refused", {session_id=current.token, code="game_paused", edge_id=fields[5]})
        publish_node(current, current.navigation_code)
        return
    end
    -- No new action can overtake an in-flight node change. Retries wait for readiness.
    if current.preparing then return end
    if count <= current.last_navigation then return end
    current.last_navigation = count
    if revision ~= current.revision then
        current.navigation_code = "stale_navigation"
        Diagnostics.record("navigation_refused", {session_id=current.token, code=current.navigation_code,
            edge_id=fields[5], requested_revision=revision, revision=current.revision})
        publish_node(current, current.navigation_code)
        return
    end
    if current.node.kind == "transition" or Plan.locked(current) then
        current.navigation_code = "navigation_locked"
        Diagnostics.record("navigation_refused", {session_id=current.token, code=current.navigation_code,
            edge_id=fields[5], scene_id=current.node.id, auto_mode=Plan.locked(current)})
        publish_node(current, current.navigation_code)
        return
    end
    -- Validate and load every target resource before touching current playback or outfits.
    local ok, node, assets, duration, loaded_subsystems = pcall(function()
        local target = Catalog.destination(current.node, fields[5],current)
        local clips, length = Catalog.load(target)
        local loaded = Subsystems.load(target, length, current)
        return target, clips, length, loaded
    end)
    if not ok then
        current.navigation_code = "navigation_error"
        Diagnostics.record("navigation_refused", {session_id=current.token, code=current.navigation_code,
            edge_id=fields[5], scene_id=current.node.id, detail=Diagnostics.detail(node)})
        M.diagnostic("Navigation rejected: " .. tostring(node))
        publish_node(current, current.navigation_code)
        return
    end
    change_node(current, node, assets, duration, loaded_subsystems)
end

local function outfit_packet(current)
    local change = current.outfit_change
    return Protocol.pack(current.token, change.counter, change.item, change.enabled, current.revision,
        keep_body_unmerged(current, change.participant) and 1 or 0)
end

local function cancel_policy_swap(current)
    local swap = current.participant_policy_swap
    if not swap then return end
    current.subsystems:cancel_mesh_swap(swap.plan)
    if swap.automatic then current.auto_rules_dirty = true end
    current.participant_policy_swap = nil
end

local function begin_outfit(current,change)
    cancel_policy_swap(current)
    current.participant_policy_preload = nil
    current.internal_outfit_counter=math.max(current.internal_outfit_counter or 0,change.participant.outfit_counter or 0)+1
    change.counter=current.internal_outfit_counter
    current.outfit_change, current.preparing, current.age, current.appearance_frames = change, true, 0, 0
    current.appearance_wait, current.preparation_stage, current.outfit_code = nil, nil, "ok"
    for _, participant in ipairs(current.participants) do participant.between_nodes = true end
    current.subsystems:begin_outfit(change)
    notify(current, "outfit_changing")
    publish_phase(current, "preparing", "ok")
    tell(change.participant, "SceneZOI.Outfit", outfit_packet(current))
end
local function outfit_request(raw, paused)
    local current = Sessions.focused()
    if not current or current.stopping then return end
    local change = OutfitControl.request(current, raw)
    if not change then return end
    if paused then change.error = "game_paused" end
    if change.error then
        current.acknowledged_outfit, current.outfit_code = change.counter, change.error
        return
    end
    change.client_counter=change.counter
    Effects.player_outfit(current,change.participant.id,change.item,change.enabled=='1')
    begin_outfit(current,change)
end

local function finish_outfit(current)
    current.subsystems:enter()
    Playback.refresh_subsystem_tracks(current)
    current.acknowledged_outfit=current.outfit_change.client_counter or current.acknowledged_outfit
    current.outfit_code="ok"
    Diagnostics.record("wardrobe_ready", require("SceneZOI.WardrobeDiagnostics").sample(
        current, current.outfit_change.participant, "change"))
    current.outfit_change, current.preparing, current.age = nil, false, 0
    -- The same node resumes at its held time; no new node, anchor or snapshot.
    for _, participant in ipairs(current.participants) do participant.between_nodes = false end
    notify(current, "outfit_changed")
    publish_phase(current, "playing", "ok")
end

local function finish_appearance(current)
    -- Held body tracks already target the current native instance at their last
    -- sample. Enter only attachments; ordinary voices and completion effects
    -- belong to the existing scene visit and must not restart here.
    current.subsystems:enter_appearance()
    Playback.refresh_subsystem_tracks(current)
    current.preparing, current.appearance_refresh, current.age = false, nil, 0
    for _, participant in ipairs(current.participants) do participant.between_nodes = false end
    local policy = current.participant_policy_refresh
    if policy then
        ParticipantPolicies.commit(current, policy.id, policy.participant_id, policy.change, policy.player_change,
            policy.default_changed)
        current.participant_policy_refresh = nil
    end
    ParticipantPolicies.enter(current)
    notify(current, 'appearance_changed')
    publish_node(current)
    publish_phase(current, 'playing', 'ok')
end

local function set_auto_mode(current, enabled)
    if enabled and current.plan and not current.plan.auto_mode and current.node.kind == 'transition'
        and not plan_allows(current.plan, current.node.id) then
        return 'scene_restricted'
    end
    if Plan.set_auto(current, enabled) then
        apply_plan_speed(current)
        notify(current, "plan_auto_mode_changed")
        publish_plan(current)
    end
end

local function auto_mode_request(raw, paused)
    local current = Sessions.focused()
    local fields = Protocol.unpack(raw)
    if not current or current.stopping or not fields or fields[1] ~= current.client or
        fields[2] ~= current.sequence or fields[3] ~= "auto_mode" then return end
    local count = tonumber(fields[4])
    if not count or count % 1 ~= 0 or count <= (current.last_auto_mode or 0) then return end
    current.last_auto_mode = count
    if paused then
        Diagnostics.record("auto_mode_refused", {session_id=current.token, code="game_paused"})
        return
    end
    if tonumber(fields[6]) ~= current.revision then return end -- Sent before a scene change it could not see.
    local code = set_auto_mode(current, fields[5] == "1")
    if code then Diagnostics.record("auto_mode_refused", {session_id=current.token, code=code}) end
end

-- Every control carries its own session identity, so it can be read whatever the request mailbox holds.
local function apply_panel_controls(focused)
    -- Read the native clock here, rather than the previous playback sample.
    -- Public add-on calls and system cleanup retain their own lifecycle rules.
    local paused = Clock.game_scale() == 0
    playback_request(read("playback"), paused)
    outfit_request(read("outfit"), paused)
    Settings.request(focused,"task_rates",read("settings_task_rates"))
    Settings.request(focused,"audio",read("settings_audio"))
    Settings.request(focused,"camera",read("settings_camera"))
    Settings.request(focused,"hand_placement",read("settings_hand_placement"))
    Settings.request(focused,"debug_start",read("settings_debug_start"))
    Personality.request(focused,read("personality"))
    local camera = read("first_person")
    if camera and camera ~= focused.last_camera_packet then
        focused.last_camera_packet = camera
        local viewer = controlling_participant_id(focused)
        FirstPerson.request(focused, camera, viewer, M.actors[viewer], not paused and ModeGuard.can_restore_input())
    end
    VoicePersonality.request(focused,read("voice"))
    navigate(read("navigation"), paused)
    auto_mode_request(read("auto_mode"), paused)
    AttachmentPreview.request(focused, read("attachment_preview"), paused)
    if focused.panel_action_published and not AddonPanel.active(focused) then AddonPanel.publish(focused) end
end

local function panel_leaving(focused, fields)
    return focused and fields and fields[1] == focused.client and fields[2] == focused.sequence and
        (fields[3] == "exit" or fields[3] == "save")
end

local function apply_policy_button(current, binding)
    local chooser = controlling_participant_id(current)
    if not chooser then return end
    local policy = (current.node._participant_policy_state or {})[binding.policy_id]
    local row = policy and policy.visible and policy.participants[binding.participant_id]
    if not row then return end
    for _, participant in ipairs(current.participants) do
        if participant.id == binding.participant_id then
            local mode = row.on and 'off' or 'on'
            if binding.toggle == 'auto' then mode = not row.auto and 'auto' or (row.on and 'on' or 'off') end
            local player_change = {participant_id=chooser, toggle=binding.toggle, mode=mode, previous_on=row.on}
            local ok, result = pcall(M.api_set_participant_policy, current, binding.policy_id, participant, mode,
                binding.addon_id, nil, player_change)
            if ok then
                M.api_control_event({addon_id=binding.addon_id, client_id=binding.client_id,
                    operation='set_participant_policy', arguments={session_id=current.token}})
            else
                Diagnostics.record('panel_policy_action_failed', {session_id=current.token, scene_id=current.node.id,
                    participant_id=participant.id, detail=Diagnostics.detail(tostring(result))})
            end
            return
        end
    end
end

local function poll_panel_actions(focused, dt)
    if not focused or focused.stopping or not AddonPanel.active(focused) then
        panel_poll_elapsed = 0
        return
    end
    panel_poll_elapsed = panel_poll_elapsed + dt
    if panel_poll_elapsed < panel_poll_interval then return end
    panel_poll_elapsed = 0

    -- Active docks get their own short poll. Only a new click needs the extra
    -- mailbox reads that give an already queued Exit or save first priority.
    local raw = read("panel_action")
    if raw and raw ~= focused.last_panel_action_packet then
        local save_request = read("save_request")
        if save_request and save_request ~= last_save_request or
            panel_leaving(focused, Protocol.unpack(read("request"))) then return end
        focused.last_panel_action_packet = raw
        AddonPanel.request(focused, raw, function()
            return Clock.game_scale() ~= 0 and is_controlling_participant(focused) and ModeGuard.can_restore_input()
        end, function(owner, action_id, policy_control)
            if policy_control then apply_policy_button(focused, policy_control); return end
            focused.event_index = (focused.event_index or 0) + 1
            local snapshot = Session.snapshot(focused)
            snapshot.event_index = focused.event_index
            snapshot.panel_action = {action_id = action_id}
            Events.emit("panel_action_clicked", snapshot, nil, {client = focused.client, sequence = focused.sequence}, owner)
        end, controlling_participant_id(focused))
    end
    AddonPanel.publish(focused, controlling_participant_id(focused))
end

local function poll()
    -- Cleanup finishing is too early for input focus: wait for the DOM close acknowledgement.
    local focused = Sessions.focused()
    local focus_raw = read("focus")
    local focus = Protocol.unpack(focus_raw)
    if not focused and focus_raw ~= last_focus and focus then
        local actor
        if focus[3] == "closed" then
            local ended = completed[focus[1] .. "|" .. focus[2]]
            actor = ended and ended.actor
            if shown_end_notice and focus[1] == shown_end_notice.client and focus[2] == shown_end_notice.sequence then
                shown_end_notice = nil
                publish_focus()
            end
        elseif focus[3] == "rejected" and focus[4] then
            local key = focus[5]
            local candidate = key and rejected_focus[key]
            if candidate and Protocol.id(candidate:GetEntityId()) == focus[4] then actor = candidate; rejected_focus[key] = nil end
        end
        if actor then pending_focus, last_focus = {actor = actor, age = 0,client=focus[1],sequence=focus[2]}, focus_raw end
    end
    -- A save exits every scene, whether or not one has a panel.
    local save_request = read("save_request")
    if save_request and save_request ~= last_save_request then
        last_save_request = save_request
        for _, current in ipairs(Sessions.list()) do
            if not current.stopping then stop_session(current, "saving") end
        end
    end
    -- A heartbeat can never replace Start or Exit: it has its own mailbox.
    local heartbeat = Protocol.unpack(read("heartbeat"))
    if focused and heartbeat and heartbeat[1] == focused.client and heartbeat[2] == focused.sequence then
        -- Config persists: an unchanged old heartbeat must not keep a disconnected UI alive.
        if heartbeat[4] ~= focused.last_heartbeat then
            focused.last_heartbeat, focused.ui_age = heartbeat[4], 0
        end
    end
    local raw = read("request")
    local fields = raw ~= boot_request and Protocol.unpack(raw) or nil
    -- An add-on's start never wrote a Start packet, and a switch of control leaves another scene's there.
    local leaving = panel_leaving(focused, fields)
    if focused and not leaving then apply_panel_controls(focused) end
    if not raw or raw == boot_request then return end
    if not fields or #fields < 3 then return end
    local client, sequence, action = fields[1], fields[2], fields[3]
    local previous = completed[client .. "|" .. sequence]
    if previous then
        -- A persistent Start must never replay a session-end notice.
        if not previous.stop_notice and (not focused or client==focused.client and sequence==focused.sequence) then
            publish(client,sequence,previous.phase,previous.code)
        end
        return
    end
    -- The mailbox keeps a scene's Start packet: while that scene is out of focus it is not a new request.
    for _, current in ipairs(Sessions.list()) do
        if current ~= focused and current.client == client and current.sequence == sequence then return end
    end
    if focused then
        if client ~= focused.client or sequence ~= focused.sequence then
            if action == "start" then
                Diagnostics.record("start_rejected", {client = client, sequence = sequence, scene_id = fields[5], picker_id = fields[11], code = "busy"})
                remember(client,sequence,"error","busy",nil,true)
                pcall(require('SceneZOI.Localization').toast,'A SceneZOI session is already in progress. End it before starting another.')
            end
            return
        end
        if action == "exit" or action == "save" then M.stop(action=="save"and "saving"or "ok") end
        return
    end
    if action == "start" then
        local request = {client = client, sequence = sequence, initiator_id = fields[4], scene_id = fields[5],
            bindings = fields[6], furniture_id = fields[7], api_start_id = fields[8], picker_id = fields[11],
            initiator_registered = fields[4] ~= nil and M.actors[fields[4]] ~= nil}
        if Autosave.restoring() then
            request.code = "restore_pending"
            Diagnostics.record("start_rejected", request)
            remember(client,sequence,"error","restore_pending");return
        end
        if raw == last_start_packet then return end -- The mailbox keeps it after its scene has gone.
        last_start_packet = raw
        Diagnostics.record("start_requested", request)
        local ok, err = pcall(begin, fields)
        if not ok then
            Addons.fail_start(fields[8],err)
            M.diagnostic("Entry failed: " .. tostring(err))
            request.code = tostring(err):find("already in another session", 1, true) and "busy" or "entry_error"
            request.detail = Diagnostics.detail(err)
            Diagnostics.record("start_rejected", request)
            local manual = fields[8]==nil or fields[8]=='none'
            local profile = manual and fields[7]and fields[7]~='none'and Furniture.profile and Furniture.profile(fields[7])
            local pair_id = fields[9]~='none'and fields[9]or nil
            local valid_pair = pair_id==nil or pcall(require('SceneZOI.DataValidation').id,pair_id)
            local unavailable = tostring(err):match('furniture_unavailable$')or tostring(err):match('Furniture sitting pair is unavailable$')
            if not Sessions.focused()and profile and profile.kind=='sofa.pair'and valid_pair and unavailable then
                -- The local reservation may change between selection and Start.
                -- Add-ons retain their structured failure; only a manual picker
                -- request receives this expected unavailable-sofa toast.
                pcall(Localization.toast,'The requested seats on this sofa are unavailable for this scene.')
                remember(client, sequence, 'idle', 'sofa_unavailable', M.actors[fields[4]])
            elseif Sessions.focused() then M.stop("entry_error")
            else
                remember(client, sequence, "error", request.code)
            end
        end
    elseif action == "exit" or action == "save" then
        -- An Exit arriving before Start also retires this request ID.
        remember(client, sequence, "idle", "ok")
    end
end

function M.boot()
    host_diagnostic_seconds = 0
    -- A crash can leave an old focus packet on disk even though the new registry is empty.
    publish_focus()
    Localization.refresh()
    Settings.boot()
    AddonPanel.boot()
    -- Panel commands persist on disk and use the client and sequence to identify a session.
    background_client, direct_serial = Addons.boot(), 0
    Autosave.boot()
    Save.boot()
    -- Persisted Start/Exit packets belong to the previous runtime, not a new session.
    boot_request = read("request")
    last_save_request = read("save_request")
    last_focus = read("focus")
    publish("none", 0, "idle", "ok")
    inzoi.cli.execute(command("uimod.cfg_save", "runtime_build") .. " value=" .. Config.build .. "")
    M.diagnostic("Runtime ready")
end

-- The controls follow the Zoi the player controls.
local function bind_panel(current)
    current.ui_age = 0
    state_value = nil
    current.playback_state, current.node_state, current.outfit_state = nil, nil, nil
    current.last_task_payload, current.personality_state, current.voice_state = nil, nil, nil
    current.attachment_preview_state = nil
    Settings.forget(current)
    publish(current.client, current.sequence, phase_of(current), "ok")
    publish_node(current)
    publish_playback(current)
    current.plan_state = nil
    current.panel_action_state = nil
    current.panel_action_binding = (current.panel_action_binding or 0) + 1
    publish_plan(current)
    if Catalog.publish then pcall(Catalog.publish, current) end
end

local function update_focus(dt)
    local known, id = pcall(Controller.controlled_id, M.actors)
    if not known or not id then return end -- An unknown lookup is not evidence of a switch.
    local target = Sessions.get(Sessions.holder(id))
    FirstPerson.focus(target, id)
    local old = Sessions.focused()
    -- A stopped background session or a streamed-out session cannot capture the panel on return.
    if target and target.stopping and (target.stop_origin.addon_id and not target.addon_stop_observed or
        target.stop_reason == "participant_unloaded" and target ~= old) then target = nil end
    HoverOutline.focus(target, target and (M.actors[id] or Controller.focus_actor(M.actors)), dt)
    ThoughtIcons.focus(target)
    local previous_notice = shown_end_notice
    if target or shown_end_notice and not shown_end_notice.members[id] then shown_end_notice = nil end
    if target == old then
        if shown_end_notice ~= previous_notice then
            publish("none", 0, "idle", "ok")
            publish_focus()
        end
        return
    end
    Sessions.focus(target)
    if target then bind_panel(target)
    else
        publish("none", 0, "idle", "ok")
        if Catalog.publish then pcall(Catalog.publish) end
        if old and M.actors[id] then pending_focus = {actor = M.actors[id], age = 0, client = old.client, sequence = old.sequence} end
    end
    -- The panel reads the scoped catalog once when it binds to this focus.
    publish_focus()
    reconcile_autosave()
end

local function background_limit_reached(current, dt)
    local lifetime = current.lifetime
    if not lifetime then return nil end
    -- An add-on's scene adds up its time without a panel: visiting it restarts nothing.
    current.background_age = (current.background_age or 0) + dt
    if current.background_age >= Config.background_max_seconds then return "lifetime_expired" end
    if lifetime.deadline_seconds and current.background_age >= lifetime.deadline_seconds then return "lifetime_expired" end
end

-- A lease is about the owner still being there, whoever is watching.
local function owner_lease_lapsed(current, dt)
    local seconds = current.lifetime and current.lifetime.lease_seconds
    if not seconds then return false end
    current.lease_age = (current.lease_age or 0) + dt
    return current.lease_age >= seconds
end

local function update(dt)
    dt = Clock.delta(dt)
    local focused = Sessions.focused()
    if not focused then Localization.tick(dt)end
    poll_elapsed = poll_elapsed + dt
    if poll_elapsed >= Config.poll_interval then
        local elapsed = poll_elapsed
        poll_elapsed=0;Autosave.tick(focused~=nil);Save.tick(M.actors);poll();update_focus(elapsed)
    end
    local mode=ModeGuard.update(dt,Sessions.count()>0 or pending_focus~=nil)
    if mode.editor then
        for _,current in ipairs(Sessions.list())do if not current.stopping then stop_session(current,'character_editor')end end
    end
    poll_panel_actions(Sessions.focused(), dt)
    if pending_focus then
        pending_focus.age = pending_focus.age + dt
        -- Let the UI click dispatch settle; never steal focus from a newly opened scene.
        if Sessions.focused() then pending_focus = nil
        elseif pending_focus.age >= 0.1 and (not pending_focus.checked_at or pending_focus.age-pending_focus.checked_at>=Config.poll_interval) then
            pending_focus.checked_at=pending_focus.age
            local allowed,context=ModeGuard.can_restore_input()
            local reason=not context.known and 'lookup_pending' or context.editor and 'character_editor' or context.blocked and 'modal_ui' or 'gameplay'
            if not allowed and pending_focus.deferred_reason~=reason then
                pending_focus.deferred_reason=reason
                pcall(inzoi.cli.execute,command('uimod.cfg_save','input_restore')..' value='..Protocol.pack(pending_focus.client,pending_focus.sequence,'deferred',reason))
            end
            if allowed then
                local actor = Controller.focus_actor(M.actors,pending_focus.actor)
                local finished=pending_focus
                pending_focus = nil
                local ok, err = true,nil
                if actor then ok,err=pcall(Native.release_input,actor)end
                pcall(inzoi.cli.execute,command('uimod.cfg_save','input_restore')..' value='..Protocol.pack(finished.client,finished.sequence,not ok and 'failed' or actor and 'restored' or 'no_actor',reason))
                if not ok then M.diagnostic("Input restore failed: " .. tostring(err)) end
            end
        end
    end
    Effects.idle()
    Control.tick(dt,Sessions.view(),function(key)
        for _,current in ipairs(Sessions.list())do
            require("SceneZOI.Speech").cancel(current,key,"lease_expired")
            Effects.release(current,key)
        end
    end)
end

-- Carries out what a plan asked for. Every automatic move goes through the same validated handoff.
local function apply_plan(current, action)
    if action.event == "plan_stage_changed" then apply_plan_speed(current) end
    if action.event then notify(current, action.event, nil, action.reason); publish_plan(current) end
    if action.navigate then
        Diagnostics.record("plan_navigation", {session_id = current.token, scene_id = current.node.id,
            next_node_id = action.navigate, destination = current.plan.heading, reason = action.reason, stage = current.plan.stage})
    end
    if action.stop then stop_session(current, action.stop); return end
    if not action.navigate then return end
    local ok, node, assets, duration, loaded = pcall(function()
        local target = Catalog.get(action.navigate, current)
        assert(auto_allows(current, target.id), 'Scene is restricted in Auto-mode')
        require("SceneZOI.Binding").resolve(current.participants, target)
        local clips, length = Catalog.load(target)
        return target, clips, length, Subsystems.load(target, length, current)
    end)
    if not ok then
        M.diagnostic("Automatic navigation failed: " .. tostring(node))
        current.plan.state, current.plan.outcome = "finished", "goal_unreachable"
        stop_session(current, "goal_unreachable")
        return
    end
    change_node(current, node, assets, duration, loaded)
end

local function advance(current, dt, frame)
    current.lease_host_last_dt = math.min(dt, DIAGNOSTIC_LIMIT)
    current.lease_host_max_dt = math.max(current.lease_host_max_dt or 0, current.lease_host_last_dt)
    current.age, current.heartbeat = current.age + dt, current.heartbeat + dt
    if current.stopping then
        if current.age > Config.prepare_timeout then finish_stop(current, "restore_timeout")
        elseif current.heartbeat >= Config.heartbeat_interval then
            current.heartbeat = 0
            request_release(current)
        end
        return
    end
    -- A completed native get-up can revise the original entry transform after
    -- initial commit. Persist that standing position before any scene anchor.
    local journal_ready = Save.ready(current)
    if not current.save_committed and journal_ready then
        current.save_committed=true
        if current.furniture and current.save_ready then
            Diagnostics.record("furniture_acquire_requested", {session_id = current.token, furniture_id = current.furniture.id,
                furniture_pair_id = current.furniture.selected_pair_id, furniture_spots = current.furniture.spot_ids,
                owner_id = current.furniture_owner.id})
            tell(current.furniture_owner,'SceneZOI.Furniture',Protocol.pack(current.token,current.furniture.id,'acquire',Protocol.encode(Json.encode(current.furniture.profile)),current.furniture.selected_pair_id or 'none',Protocol.encode(Json.encode(Json.array(current.participant_ids)))))
        else for _,p in ipairs(current.participants)do tell(p,'SceneZOI.Commit',Protocol.pack(current.token))end end
    end
    if journal_ready then
        for _, participant in ipairs(current.participants) do
            local checkpoint = current.entry_checkpoints and current.entry_checkpoints[participant.id]
            if checkpoint and participant.entry_checkpoint_sent ~= checkpoint and Save.ready(current) then
                tell(participant, 'SceneZOI.EntrySaved', Protocol.pack(current.token, checkpoint))
                participant.entry_checkpoint_sent = checkpoint
            end
        end
    end
    if not Sessions.has(current) or current.stopping then return end
    if owner_lease_lapsed(current, dt) then stop_session(current, "owner_expired"); return end
    if not has_panel(current) then
        local expired = background_limit_reached(current, dt)
        if expired then stop_session(current, expired); return end
    end
    if current.furniture then
        local valid,detail=Furniture.valid(current.furniture)
        if not valid then
            if current.started and detail == "furniture_unloaded" then
                current.furniture_unloaded = true
                current.unload_detail = "inZOI unloaded furniture " .. current.furniture.id .. ". This can happen when the controlled Zoi is far away."
            else
                M.diagnostic("Furniture changed: " .. tostring(detail))
            end
            stop_session(current, "furniture_changed")
            return
        end
    end
    if current.started and not current.preparing and not TemporaryBody.guard(current) then
        -- A native clothing rebuild can replace FinalBody outside our outfit
        -- request. Hold the existing pose and resume its clock after readiness.
        cancel_policy_swap(current)
        current.participant_policy_preload = nil
        current.preparing, current.appearance_refresh, current.age, current.appearance_frames = true, true, 0, 0
        current.appearance_wait, current.preparation_stage = nil, 'temporary_body'
        for _, participant in ipairs(current.participants) do participant.between_nodes = true end
        notify(current, 'appearance_changing')
        publish_phase(current, 'preparing', 'ok')
    end
    local clothing_ready = guard_presentation(current, dt)
    if has_panel(current) then
        current.ui_age = current.ui_age + dt
        if current.ui_age > Config.lease_timeout then stop_session(current, "ui_disconnected"); return end
    end
    if current.preparing and current.age > Config.prepare_timeout then
        local pending_override = current.subsystems.pending_attachment_override
        if pending_override and current.preparation_stage == "attachment" and current.participants_ready
            and not current.placement_pending and not current.outfit_change then
            M.reject_attachment_variant_override(current,pending_override)
            return
        end
        local code = current.outfit_change and "outfit_timeout" or not current.participants_ready and "prepare_timeout"
            or current.preparation_stage == "attachment" and "attachment_timeout" or "appearance_timeout"
        local change = current.outfit_change
        local operation = change and (" outfit=" .. change.participant.id .. ":" .. change.item .. ":enabled=" .. change.enabled ..
            ":count=" .. change.counter .. ":ack=" .. tostring(change.acknowledged)) or ""
        local ok, status = pcall(current.subsystems.status, current.subsystems)
        local waiting = Json.array({})
        for _, participant in ipairs(current.participants) do
            waiting[#waiting + 1] = {id = participant.id, role = participant.role, acknowledged = participant.node_ready == true,
                snapshot_received = current.save_records and current.save_records[participant.id] ~= nil or false,
                registered = M.actors[participant.id] == participant.actor,
                wait = participant.node_ready and {phase = "ready"} or Diagnostics.wait_status(current, participant)}
        end
        Diagnostics.record("preparation_timeout", {session_id = current.token, scene_id = current.node.id,
            revision = current.revision, code = code, elapsed = current.age, participants_ready = current.participants_ready == true,
            stage = current.preparation_stage, participants = waiting, placement_pending = current.placement_pending ~= nil,
            furniture_id = current.furniture and current.furniture.id, furniture_ready = current.furniture_ready == true,
            furniture_pair_id = current.furniture and current.furniture.selected_pair_id, furniture_wait = current.furniture_wait,
            save_ready = current.save_ready == true, journal_revision = current.journal_revision,
            host_lease_diagnostic = lease_send_diagnostic(current),
            appearance = Appearance.status(current), temporary_bodies = TemporaryBody.status(current),
            clothing_coverage = ClothingCoverage.status(current), subsystems = ok and status or nil})
        M.diagnostic("Preparation failed: node=" .. current.node.id .. " stage=" .. code .. operation
            .. " " .. Appearance.status(current) .. (ok and " " .. status or " subsystem_status_unavailable"))
        stop_session(current, code)
        return
    end
    if current.heartbeat >= Config.heartbeat_interval then
        current.heartbeat = 0
        if current.furniture and current.save_committed then
            tell(current.furniture_owner,'SceneZOI.Furniture',Protocol.pack(current.token,current.furniture.id,
                current.furniture_ready and 'heartbeat'or'acquire',Protocol.encode(Json.encode(current.furniture.profile)),current.furniture.selected_pair_id or 'none',Protocol.encode(Json.encode(Json.array(current.participant_ids)))))
        end
        for _, participant in ipairs(current.participants) do
            local kind = current.preparing and not current.outfit_change and "SceneZOI.Prepare" or "SceneZOI.Heartbeat"
            tell(participant,kind,prepare_packet(current,participant))
            if current.save_ready and (not current.furniture or current.furniture_ready)and not participant.node_ready then
                tell(participant,'SceneZOI.Commit',Protocol.pack(current.token))
            end
            local checkpoint = current.entry_checkpoints and current.entry_checkpoints[participant.id]
            if current.save_ready and checkpoint and not participant.node_ready then
                tell(participant, 'SceneZOI.EntrySaved', Protocol.pack(current.token, checkpoint))
            end
            if current.outfit_change and current.outfit_change.participant == participant then
                tell(participant, "SceneZOI.Outfit", outfit_packet(current))
            end
        end
        -- A new node, focus or pair verdict publishes independently. Only
        -- menus with live trait dependencies need an idle refresh.
        if not current.preparing and current.navigation_cache and next(current.navigation_cache.samples) then
            publish_node(current, current.navigation_code, true)
        end
    end
    local game_scale = Clock.game_scale(frame)
    if current.water then ShowerWater.tick(current, dt, game_scale) end
    require("SceneZOI.Speech").tick(current,dt,game_scale,M.actors)
    local previous_scale = current.clock.scale
    current.clock:advance(0, game_scale)
    if previous_scale ~= game_scale then notify(current, "game_clock_changed") end
    local pose_ready = true
    if current.preparing and current.started then pose_ready = Playback.hold(current) end
    if current.preparing and current.participants_ready and Save.ready(current) and (not current.outfit_change or current.outfit_change.acknowledged) then
        local bodies_ready = pose_ready and TemporaryBody.prepare(current)
        -- A body swap installs native section visibility before its attachment
        -- can hide the new mesh. Capture and reassert owned masks this same tick.
        if pose_ready and not bodies_ready then clothing_ready = guard_presentation(current) end
        if bodies_ready and clothing_ready and Appearance.ready(current) then
            current.preparation_stage = "attachment"
            local resources_ready,failed_override = current.subsystems:prepare(current)
            if failed_override then
                M.reject_attachment_variant_override(current,failed_override)
                return
            end
            -- Body-region preparation can itself rebuild appearance. Reapply the
            -- held pose after that mutation, and wait if no instance exists yet.
            if current.started then pose_ready = Playback.hold(current) end
            if resources_ready and pose_ready and not current.placement_pending then
                if current.appearance_refresh then finish_appearance(current)
                elseif current.outfit_change then finish_outfit(current)
                elseif not current.started and not participants_close(current) then
                    stop_session(current, "participant_too_far")
                    return
                else start_playback(current) end
            end
        else current.preparation_stage = not bodies_ready and "temporary_body" or not clothing_ready and "clothing_coverage" or "appearance" end
    end
    M.reconcile_attachment_variants(current,dt)
    if current.auto_rules_dirty then M.reconcile_auto_rules(current,dt) end
    Effects.tick(current,dt,function(p,item,enabled)
        begin_outfit(current,{participant=p,item=item,piece=p.outfit_items[item],enabled=enabled and '1'or '0',acknowledged=false})
    end)
    if not current.preparing then
        Control.sample(current,dt,game_scale)
        local modifier = Control.speed(current)
        local response_rate, responding = CompletionEffects.multiplier(current.completion_effects, dt, game_scale,
            current.clock:normal_rate(modifier))
        current.clock:advance(dt, game_scale, modifier, responding and response_rate or nil)
        local position = current.clock:position(current.duration, current.node.kind)
        Playback.sample(current, position)
        M.tick_policy_mesh_swaps(current, position)
        local completion_routes,completion_payloads={},{}
        if current.tasks and auto_allows(current, current.node.id) then Tasks.update(current.tasks, current, dt * game_scale, function(payload)
            completion_payloads[#completion_payloads+1]=payload
            local candidate=TaskRoutes.candidate(current,payload)
            if candidate and auto_allows(current, candidate.target)
                and Catalog.allowed(Catalog.get_snapshot().nodes[candidate.target], current) then
                completion_routes[#completion_routes+1] = candidate
            end
            current.event_index = (current.event_index or 0) + 1
            local snapshot = Session.snapshot(current)
            snapshot.event_index = current.event_index
            snapshot.task, snapshot.participant_id, snapshot.participant_role = payload.task, payload.participant_id, payload.participant_role
                    Events.emit("task_completed", snapshot)
            require("SceneZOI.TaskActions").trigger(current.task_actions, payload)
        end) end
        AttachmentEmission.update(current, completion_payloads)
        require('SceneZOI.VoiceResponses').trigger(current.voice_responses,completion_payloads)
        -- Resolve one route only after every participant's completion/event/action is committed.
        local completion_route = TaskRoutes.select(current,completion_routes)
        if completion_route then
            route_completion(current,completion_route)
        else
            CompletionEffects.trigger(current.completion_effects,completion_payloads)
        end
        if current.clock:finished(current.duration, current.node.kind) then
            if not finish_transition(current) then return end
        end
        local action = Plan.tick(current, dt, game_scale)
        local plan = current.plan
        if plan and plan.wait_reason ~= plan.logged_wait_reason then
            plan.logged_wait_reason = plan.wait_reason
            if plan.wait_reason then
                Diagnostics.record("plan_wait_changed", {session_id = current.token, scene_id = current.node.id,
                    reason = plan.wait_reason, stage = plan.stage, auto_mode = plan.auto_mode, speed_index = current.clock.index,
                    end_policy = plan.end_policy, real_seconds = plan.real_used, game_seconds = plan.game_used})
            end
        end
        if action then apply_plan(current, action) end
    end
    if not has_panel(current) then return end
    publish_playback(current)
    OutfitControl.publish(current)
    AttachmentPreview.publish(current, dt)
    Settings.publish(current)
    Personality.publish(current)
    VoicePersonality.publish(current)
    if current.tasks then
        current.task_publish_age = (current.task_publish_age or 0) + dt
        if current.task_publish_age >= 0.1 then
            current.task_publish_age = 0
            local data = Json.encode({rows=Json.array(Tasks.snapshot(current.tasks,current))})
            local versioned = current.revision .. "|" .. data
            if current.last_task_payload ~= versioned then
                current.task_frame = (current.task_frame or 0) + 1
                local packet = Protocol.pack(current.client, current.sequence, current.revision, current.task_frame, Protocol.encode(data))
                local ok, saved = pcall(inzoi.cli.execute, command("uimod.cfg_save", "task_state") .. " value=" .. packet)
                if ok and saved then current.last_task_payload = versioned end
            end
        end
    end
end

---@param dt number
function M.tick(dt)
    local step = Clock.delta(dt)
    host_diagnostic_seconds = math.min(host_diagnostic_seconds + step, DIAGNOSTIC_LIMIT)
    -- A failure in the shared poll must not end a scene, and one scene must not end another.
    local polled, poll_err = pcall(update, dt)
    if not polled then M.diagnostic("Runtime poll failed: " .. tostring(poll_err)) end
    local focused = Sessions.focused()
    if focused and FirstPerson.active(focused) then
        local mode = ModeGuard.update(0, true)
        local camera_ok, camera_err = pcall(FirstPerson.update_eyes, step, mode.known and not mode.blocked and Clock.game_scale() ~= 0)
        if not camera_ok then
            M.diagnostic("First-person camera update failed: " .. tostring(camera_err))
            FirstPerson.leave(focused)
        end
    end
    local frame = {}
    for _, current in ipairs(Sessions.view()) do
        local ok, err = pcall(advance, current, step, frame)
        if not ok then
            M.diagnostic("Runtime update failed: " .. tostring(err))
            Diagnostics.record("runtime_update_failed", {session_id=current.token, scene_id=current.node.id,
                revision=current.revision, detail=Diagnostics.detail(err)})
            local restored, restore_err = pcall(stop_session, current, "runtime_error")
            if not restored then
                M.diagnostic("Emergency cleanup failed: " .. tostring(restore_err))
                finish_stop(current, "restore_error")
            end
        end
    end
    local visual_members,visual_active={},false
    for _,current in ipairs(Sessions.view())do
        if not current.stopping then
            visual_active=true
            for _,person in ipairs(current.participants)do visual_members[person.id]=true end
        end
    end
    local visual_ok, visual_status=pcall(SceneVisuals.tick,M.actors,visual_active,visual_members)
    if visual_ok and (not M.visual_status or M.visual_markers~=visual_status.markers or M.visual_error~=visual_status.error) then
        local packet=Protocol.encode(Json.encode(visual_status))
        if packet~=M.visual_status then
            local saved,save_ok=pcall(inzoi.cli.execute,command('uimod.cfg_save','overhead_visuals')..' value='..packet)
            if saved and save_ok then
                M.visual_status, M.visual_markers, M.visual_error=packet, visual_status.markers, visual_status.error
            end
            -- Retain the last active sample after Exit so a failed visual trial is inspectable.
            if visual_active then pcall(inzoi.cli.execute,command('uimod.cfg_save','overhead_visuals_active')..' value='..packet)end
        end
    end
    Diagnostics.tick_exit(step, M.actors, Sessions.holder)
    Events.flush()
end

function M.authorize_rejected_focus(actor, token)
    rejected_focus[token] = actor
end

function M.flush_notifications() Events.flush() end

function M.is_addon_owner(addon_id,client_id,id)
    local current=Sessions.get(id)
    return current and current.addon_id==addon_id and current.addon_client_id==client_id or false
end
function M.navigate_to(id,scene_id)
    local current=assert(Sessions.get(id),'session_not_found')
    assert(not current.stopping and not current.preparing,'session_not_ready')
    assert(current.node.kind~='transition'and not Plan.locked(current),'navigation_locked')
    local target=Catalog.get(scene_id,current)
    assert(require('SceneZOI.DataValidation').equal(target.furniture,current.node.furniture),'incompatible_furniture')
    require('SceneZOI.Binding').resolve(current.participants,target)
    local clips,length=Catalog.load(target)
    local loaded=Subsystems.load(target,length,current)
    change_node(current,target,clips,length,loaded)
    return {accepted=true,scene_id=scene_id}
end

function M.api_control_event(req)
    local id=req.arguments and req.arguments.session_id
    local target=id and Sessions.get(id)or Sessions.focused()
    if not target then return end
    target.event_index=(target.event_index or 0)+1
    local snapshot=Session.snapshot(target)
    snapshot.integration={addon_id=req.addon_id,client_id=req.client_id,operation=req.operation}
    Events.emit('addon_control_changed',snapshot)
end
function M.set_auto_mode(id, enabled)
    local current = assert(Sessions.get(id), "session_not_found")
    assert(current.plan, "session_has_no_plan")
    assert(not current.stopping, "session_not_ready")
    local code = set_auto_mode(current, enabled)
    assert(not code, code)
    return {auto_mode = current.plan.auto_mode}
end
function M.api_session(id)
    return assert(type(id)=='string'and Sessions.get(id),'session_not_found')
end
function M.release_integration(key)
    if AutoRules.release(key) then M.auto_rules_changed() end
    Control.release(Sessions.focused(),key)
    for _,current in ipairs(Sessions.list())do
        require("SceneZOI.Speech").cancel(current,key,"integration_released")
        Effects.release(current,key);Control.release(current,key)
    end
end

function M.api_get_appearance(current)
    local V = require('SceneZOI.DataValidation')
    local resolved = {}
    local data = Catalog.get_snapshot()
    for _, participant in ipairs(current.participants) do
        local role = participant.role
        local body = current.node._body_variants and current.node._body_variants[role]
        local row = {role=role,body_variant=body and body.id or false,body_provider=body and body._owner,
            attachment_variants={}}
        for slot, id in pairs(current.node._attachment_slots and current.node._attachment_slots[role] or {}) do
            if id == false then row.attachment_variants[slot] = false
            else
                local suffix = '.' .. role
                local variant_id = id:sub(-#suffix) == suffix and id:sub(1, -#suffix - 1) or nil
                local definition = variant_id and ((data.variants and data.variants.attachments[variant_id]) or
                    (data.profiles and data.profiles.rules[variant_id]))
                row.attachment_variants[slot] = {attachment_id=id,variant_id=definition and variant_id,
                    provider=definition and definition._owner}
            end
        end
        resolved[participant.id] = row
    end
    return {appearance=V.copy(current.appearance_selections or {}),resolved=resolved,temporary=true,
        phase=current.preparing and 'preparing' or 'ready'}
end

local function resolve_appearance(current, selections, candidates, policy_modes)
    local target = Catalog.get(current.node.id, current, true)
    candidates = candidates or Control.attachment_candidates(current)
    Catalog.resolve_appearance(target, current.participants, selections, candidates, current, policy_modes)
    return target
end

local function refresh_appearance(current, target, selections, recovering)
    -- Load before changing a valid selection or retiring any resource.
    local loaded = Subsystems.load(target, current.duration, current)
    assert(Playback.hold(current), 'session_not_ready')
    current.subsystems:refresh_appearance(loaded)
    current.participant_policy_swap = nil
    if selections then current.appearance_selections = selections end
    if recovering and current.outfit_change then
        current.node = target
        current.age = 0
        require('SceneZOI.VariantSelection').report(current)
        return
    end
    local appearance_refresh = current.appearance_refresh
    Session.refresh_appearance(current, target)
    if recovering then current.appearance_refresh = appearance_refresh end
    require('SceneZOI.VariantSelection').report(current)
    notify(current, 'appearance_changing')
    publish_phase(current, 'preparing', 'ok')
    for _, participant in ipairs(current.participants) do tell(participant, 'SceneZOI.Prepare', prepare_packet(current, participant)) end
    return {accepted=true,temporary=true}
end

local function change_appearance_baseline(current,selections)
    local V = require('SceneZOI.DataValidation')
    assert(not current.preparing and not current.stopping, 'session_not_ready')
    if V.equal(current.appearance_selections or {}, selections) then return {accepted=true,unchanged=true,temporary=true} end
    local target = resolve_appearance(current,selections)
    return refresh_appearance(current,target,selections)
end

local function attachment_variant_winner(node,role,slot)
    local winners = (node._attachment_override_winners or {})[role]
    return winners and winners[slot]
end

local function attachment_variant_inactive_status(node,role,slot,key)
    local slots = (node._attachment_override_inactive or {})[role]
    return slots and slots[slot] and slots[slot][key]
end

local function same_attachment_variants(current, target)
    local V = require('SceneZOI.DataValidation')
    return V.equal(current.node.attachments, target.attachments) and
        V.equal(current.node._attachment_slots, target._attachment_slots)
end

local function refresh_attachment_variants(current,target)
    if same_attachment_variants(current, target) then
        current.node._attachment_override_winners = target._attachment_override_winners
        current.node._attachment_override_inactive = target._attachment_override_inactive
        current.node._participant_policy_state = target._participant_policy_state
        return {accepted=true,unchanged=true,temporary=true}
    end
    return refresh_appearance(current,target)
end

local function fail_policy_swap(current, swap, detail)
    cancel_policy_swap(current)
    if swap.automatic then
        -- Retry through the normal attachment path, with its existing
        -- preparation failure handling, rather than looping a failed standby.
        current.auto_rules_fallback = true
    end
    Diagnostics.record('attachment_mesh_swap_failed', {session_id=current.token, scene_id=current.node.id,
        participant_id=swap.participant.id, detail=Diagnostics.detail(tostring(detail))})
end

local function commit_policy_swap(current, swap, position)
    local ok, err = pcall(current.subsystems.commit_mesh_swap, current.subsystems, swap.plan, position)
    if not ok then fail_policy_swap(current, swap, err); return false end
    current.node, current.participant_policy_swap = swap.target, nil
    if not swap.automatic then
        current.participant_policy_modes = swap.modes
        ParticipantPolicies.commit(current, swap.id, swap.participant.id, swap.change, swap.player_change,
            swap.default_changed)
    end
    ParticipantPolicies.enter(current)
    Playback.refresh_subsystem_tracks(current)
    require('SceneZOI.VariantSelection').report(current)
    Diagnostics.record('attachment_mesh_swapped', {session_id=current.token, scene_id=current.node.id,
        revision=current.revision, participant_id=swap.participant.id, prewarmed=swap.prewarmed,
        elapsed_ms=math.floor((host_diagnostic_seconds-swap.started)*1000+.5), animation_position=position})
    notify(current, 'appearance_changed')
    return true
end

-- Mutations are rare. Coalesce them until the next safe playback update,
-- including changes to background sessions or to a rule's previous scope.
function M.auto_rules_changed(policy_id)
    for _, current in ipairs(Sessions.view()) do
        local state = current.node._participant_policy_state or {}
        if not current.stopping and (not policy_id or state[policy_id]) then
            current.auto_rules_dirty = true
            current.auto_rules_retry = nil
        end
    end
end

local function apply_auto_rules(current)
    local node = current.node
    local preview = {id=node.id, actions=node.actions, participants=node.participants, content_rating=node.content_rating}
    ParticipantPolicies.resolve(preview, current.participants, Catalog.get_snapshot().participant_policies or {}, nil, current)
    local pending = current.participant_policy_swap
    if pending then
        -- A rule for another session must not restart this wearer's warm-up.
        if V.equal(preview._participant_policy_state, pending.target._participant_policy_state) then return end
        cancel_policy_swap(current)
    end
    local changed, wearer
    for id, policy in pairs(preview._participant_policy_state) do
        local previous = node._participant_policy_state[id]
        for _, person in ipairs(current.participants) do
            local row = policy.participants[person.id]
            local old = previous and previous.participants[person.id]
            if row and old then
                if row.on ~= old.on then wearer = person end
                if row.on ~= old.on or not V.equal(row.auto_by_partner, old.auto_by_partner) then changed = true end
            end
        end
    end
    if not changed then
        -- Another appearance operation may already have resolved these
        -- rules on the live node without needing to swap its mesh.
        if ParticipantPolicies.enter(current) then notify(current, 'appearance_changed') end
        return
    end
    if not wearer then
        -- No mesh changed. Keep the existing selection and any native failures.
        node._participant_policy_state = preview._participant_policy_state
    else
        local target = resolve_appearance(current, current.appearance_selections)
        if not same_attachment_variants(current, target) and not current.auto_rules_fallback then
            -- The planner verifies that only this wearer's mesh would change.
            local plan = current.subsystems:plan_mesh_swap(target, wearer)
            if plan then
                current.participant_policy_swap = {automatic=true, plan=plan, target=target, participant=wearer,
                    started=host_diagnostic_seconds, prewarmed=plan.ready == true}
                return
            end
        end
        refresh_attachment_variants(current, target)
        if current.preparing then return end
    end
    ParticipantPolicies.enter(current)
    notify(current, 'appearance_changed')
end

function M.reconcile_auto_rules(current, dt)
    if current.preparing or current.stopping or not current.started then return end
    if current.participant_policy_swap and not current.participant_policy_swap.automatic then return end
    if current.auto_rules_retry then
        current.auto_rules_retry = current.auto_rules_retry - dt
        if current.auto_rules_retry > 0 then return end
    end
    local ok, err = pcall(apply_auto_rules, current)
    if ok then
        current.auto_rules_dirty, current.auto_rules_retry, current.auto_rules_fallback = nil, nil, nil
    else
        if not current.auto_rules_retry then
            Diagnostics.record('participant_auto_rule_refresh_pending', {session_id=current.token,
                scene_id=current.node.id,detail=Diagnostics.detail(tostring(err))})
        end
        current.auto_rules_retry, current.auto_rules_fallback = Config.heartbeat_interval, true
    end
end

local function prewarm_policy_mesh(current)
    local preload = current.participant_policy_preload
    if not preload or preload.revision ~= current.revision then
        preload = {revision=current.revision, index=1}
        current.participant_policy_preload = preload
    end
    local person = current.participants[preload.index]
    if not person then return end
    preload.index = preload.index + 1
    local item = current.subsystems:mesh_swap_item(person)
    if not item or item.mesh_standby then return end
    for id, state in pairs(current.node._participant_policy_state or {}) do
        local row = state.visible and state.participants[person.id]
        if row and row.player_contact ~= false then
            local ok, plan = pcall(function()
                local mode = row.on and 'off' or 'on'
                local rules = Catalog.get_snapshot().participant_policies or {}
                local scope = ParticipantPolicies.player_scope_for_mode(row, mode, rules[id])
                -- Preview the same choice that the switch will make, without
                -- issuing a player receipt or clearing another pair's state.
                local modes = ParticipantPolicies.modes(current, id, person.id, mode, scope, nil, scope and {})
                local target = resolve_appearance(current, current.appearance_selections, nil, modes)
                return current.subsystems:plan_mesh_swap(target, person)
            end)
            if ok and plan then return end
        end
    end
end

function M.tick_policy_mesh_swaps(current, position)
    if not next(current.node._participant_policy_state or {}) then return end
    if not current.participant_policy_swap then prewarm_policy_mesh(current) end
    local failed, err = current.subsystems:sample_mesh_standbys(position)
    local swap = current.participant_policy_swap
    if failed then
        if swap and swap.plan == failed then fail_policy_swap(current, swap, err); return end
        current.subsystems:cancel_mesh_swap(failed)
    end
    if not swap then return end
    if swap.plan.ready then commit_policy_swap(current, swap, position)
    elseif host_diagnostic_seconds - swap.started >= Config.prepare_timeout then
        fail_policy_swap(current, swap, swap.plan.context.attachment_wait or 'attachment_prepare_timeout')
    end
end

function M.api_set_participant_policy(current, policy_id, participant, mode, addon_id, request, player_change)
    assert(current.started and not current.preparing and not current.stopping, 'session_not_ready')
    local policy = (Catalog.get_snapshot().participant_policies or {})[policy_id]
    assert(policy, 'participant_policy_unavailable')
    local change, scope, default_changed
    local args = request and request.arguments
    if policy.addon_id ~= addon_id then
        assert(request and ParticipantPolicies.can_delegate(policy, addon_id), 'participant_policy_unavailable')
        -- Wait for a live automatic change to commit before accepting an
        -- agreement based on the previous state or an outdated exemption.
        assert(not (current.participant_policy_swap and current.participant_policy_swap.automatic),
            'session_not_ready')
        assert(mode == 'on' or mode == 'off', 'Invalid delegated participant policy mode')
        if args.scope ~= nil then scope = ParticipantPolicies.scope(current, policy, participant.id, args.scope) end
        ParticipantPolicies.check_expected(current, policy_id, participant.id, args, scope)
        change = {addon_id=addon_id, request_id=request.request_id}
        if scope and scope.default then default_changed = true end
    elseif args then
        assert(args.scope == nil, 'Only a delegate can scope a participant policy change')
    elseif player_change and policy.player_scope then
        scope = ParticipantPolicies.player_change_scope(current, policy, participant.id, mode, player_change)
    end
    local swap = current.participant_policy_swap
    if swap then
        assert(swap.automatic or swap.id == policy_id and swap.participant.id == participant.id
            and (policy.addon_id == addon_id and (swap.change or swap.default_changed)
                or swap.default_changed and not default_changed), 'session_not_ready')
        cancel_policy_swap(current)
    end
    local started = host_diagnostic_seconds
    local modes = ParticipantPolicies.modes(current, policy_id, participant.id, mode, scope, change, player_change)
    if default_changed then change = nil end
    local target = resolve_appearance(current,current.appearance_selections,nil,modes)
    if not same_attachment_variants(current, target) then
        local plan, ineligible = current.subsystems:plan_mesh_swap(target, participant)
        if plan then
            local swap = {plan=plan, target=target, id=policy_id, participant=participant, started=started,
                modes=modes, change=change, player_change=player_change, default_changed=default_changed,
                prewarmed=plan.ready == true}
            current.participant_policy_swap = swap
            if not plan.ready then return {accepted=true,temporary=true,phase='pending'} end
            local position = current.clock:position(current.duration, current.node.kind)
            assert(commit_policy_swap(current, swap, position), 'session_not_ready')
            return {accepted=true,temporary=true}
        end
        Diagnostics.record('attachment_mesh_swap_fallback', {session_id=current.token, scene_id=current.node.id,
            revision=current.revision, participant_id=participant.id, reason=ineligible})
    end
    local result = refresh_attachment_variants(current,target)
    current.participant_policy_modes = modes
    if current.preparing then
        current.participant_policy_refresh = {id=policy_id,participant_id=participant.id,
            change=change,player_change=player_change,default_changed=default_changed}
        if change or default_changed then result.phase = 'pending' end
    else
        ParticipantPolicies.commit(current, policy_id, participant.id, change, player_change, default_changed)
        ParticipantPolicies.enter(current)
    end
    return result
end

function M.api_attachment_variant_override(current,key,participant,slot,variant_id,replace_existing)
    local V = require('SceneZOI.DataValidation')
    local layer = (current.addon_controls or {})[key]
    local choices = V.copy(layer and layer.attachment_variants or {})
    local slots = choices[participant.id] or {}
    if variant_id == nil and slots[slot] == nil then return {accepted=true,unchanged=true,temporary=true} end
    if variant_id then
        assert(current.started and not current.preparing and not current.participant_policy_swap,'session_not_ready')
        local catalog = Catalog.get_snapshot()
        assert(catalog.variants and catalog.variants.attachments[variant_id],'attachment_variant_not_found')
        local row = {variant_id=variant_id,replace_existing=replace_existing == true or nil}
        Control.touch(row)
        slots[slot] = row
    else
        slots[slot] = nil
    end
    choices[participant.id] = next(slots) and slots or nil
    local result = {accepted=true,temporary=true}
    if current.preparing or current.participant_policy_swap then
        current.attachment_overrides_dirty = true
    else
        local candidates,count = Control.attachment_candidates(current,key,choices)
        assert(count <= 16,'attachment_override_limit')
        local target = resolve_appearance(current,current.appearance_selections,candidates)
        if variant_id then
            assert(attachment_variant_winner(target,participant.role,slot) == key or
                attachment_variant_inactive_status(target,participant.role,slot,key),'attachment_variant_incompatible')
        end
        result = refresh_attachment_variants(current,target)
    end
    Control.layer(current,key).attachment_variants = next(choices) and choices or nil
    return result
end

function M.reconcile_attachment_variants(current,dt)
    if not current.attachment_overrides_dirty or current.preparing or current.stopping then return end
    if current.participant_policy_swap then
        -- Its resolved target can still reference a released attachment lease.
        fail_policy_swap(current, current.participant_policy_swap, 'attachment_overrides_changed')
    end
    current.attachment_override_retry = (current.attachment_override_retry or 0) - dt
    if current.attachment_override_retry > 0 then return end
    local ok,err = pcall(function()
        local target = resolve_appearance(current,current.appearance_selections)
        refresh_attachment_variants(current,target)
    end)
    if ok then
        current.attachment_overrides_dirty,current.attachment_override_retry,current.attachment_override_error = nil,nil,nil
    else
        current.attachment_override_retry = Config.heartbeat_interval
        if current.attachment_override_error ~= tostring(err) then
            current.attachment_override_error = tostring(err)
            Diagnostics.record('attachment_override_restore_pending',{session_id=current.token,
                scene_id=current.node.id,detail=Diagnostics.detail(current.attachment_override_error)})
        end
    end
end

function M.reject_attachment_variant_override(current,failure)
    local person = current.bindings[failure.role]
    local key = attachment_variant_winner(current.node,failure.role,failure.slot)
    local layer = (current.addon_controls or {})[key]
    local choices = (layer and layer.attachment_variants or {})[person.id] or {}
    local row = choices[failure.slot]
    local scene_id,detail = current.node.id,Diagnostics.detail(failure.error)
    if not row then require('SceneZOI.ParticipantPolicies').reject(current,key,person,detail) end
    if row then
        if failure.code == 'coverage_unavailable' then
            -- A different scene can select a compatible body for this same lease.
            row.coverage_failures = row.coverage_failures or {}
            row.coverage_failures[scene_id] = detail
        else row.failure = detail end
    end
    Diagnostics.record('attachment_variant_override_failed',{session_id=current.token,
        scene_id=scene_id,revision=current.revision,participant_id=person.id,slot=failure.slot,
        variant_id=row and row.variant_id,attachment_id=failure.attachment_id,attachment_mesh=failure.attachment_mesh,
        body_profile=failure.body_profile,component_mode=failure.component_mode,
        native_wait=failure.native_wait and Diagnostics.detail(failure.native_wait),code=failure.code,detail=detail})
    local target = resolve_appearance(current,current.appearance_selections)
    refresh_appearance(current,target,nil,true)
end

function M.api_attachment_variant_overrides(current,key)
    local rows = Json.array({})
    local layer = (current.addon_controls or {})[key]
    for _,person in ipairs(current.participants) do
        local slots = (layer and layer.attachment_variants or {})[person.id] or {}
        for slot,choice in pairs(slots) do
            local row = {participant_id=person.id,slot=slot,variant_id=choice.variant_id,
                replace_existing=choice.replace_existing,phase='inactive',visual_ready=false}
            local failure = choice.failure or (choice.coverage_failures or {})[current.node.id]
            if failure then
                row.visual_status,row.error = 'preparation_failed',failure
            elseif attachment_variant_winner(current.node,person.role,slot) == key then
                row.phase = current.preparing and 'pending' or 'active'
                if row.phase == 'active' then
                    local id = current.node._attachment_slots[person.role][slot]
                    row.visual_ready,row.visual_status = current.subsystems:attachment_presentation(id)
                end
            else
                row.visual_status = attachment_variant_inactive_status(current.node,person.role,slot,key)
            end
            rows[#rows+1] = row
        end
    end
    table.sort(rows,function(a,b)
        if a.participant_id == b.participant_id then return a.slot < b.slot end
        return a.participant_id < b.participant_id
    end)
    return rows
end

function M.api_set_appearance(current, patch)
    local V = require('SceneZOI.DataValidation')
    assert(V.object(patch), 'Expected appearance selections by participant ID')
    local selections = V.copy(current.appearance_selections or {})
    local known, count = {}, 0
    for _, participant in ipairs(current.participants) do known[participant.id] = true end
    for id, spec in pairs(patch) do
        assert(type(id)=='string' and id:match('^%d+$') and known[id], 'participant_not_found')
        count = count + 1
        local validated = require('SceneZOI.VariantData').validate_selection(spec)
        local selected = selections[id] or {}
        if validated.body_variant ~= nil then selected.body_variant = validated.body_variant end
        if validated.attachment_variants ~= nil then
            selected.attachment_variants = selected.attachment_variants or {}
            for slot, variant in pairs(validated.attachment_variants) do selected.attachment_variants[slot] = variant end
        end
        selections[id] = selected
    end
    assert(count <= #current.participants, 'Too many appearance selections')
    return change_appearance_baseline(current, selections)
end

function M.api_clear_appearance(current, participant_id)
    local selections = require('SceneZOI.DataValidation').copy(current.appearance_selections or {})
    local known = false
    for _, participant in ipairs(current.participants) do if participant.id == participant_id then known = true end end
    assert(known, 'participant_not_found')
    selections[participant_id] = nil
    local result = change_appearance_baseline(current, selections)
    result.cleared, result.participant_id = true, participant_id
    return result
end

function M.api_speed(current,index)
    assert(not Plan.speed_index(current), "speed_locked")
    select_playback_speed(current, index, "api")
end
function M.api_navigation(current)
    local rows=Json.array({})
    if current.node.kind=='transition'or Plan.locked(current)then return {navigation=rows,locked=true}end
    local pass = Catalog.navigation_pass(current)
    for _,edge in ipairs(current.node.navigation)do
        local ok,target=pcall(Catalog.get,edge.target,current,false,pass)
        if ok and V.equal(target.furniture,current.node.furniture) and pcall(Binding.resolve,current.participants,target,pass.samples) then
            rows[#rows+1]=V.copy(edge)
        end
    end
    return {navigation=rows,locked=current.preparing or current.stopping}
end
function M.is_active()return Sessions.focused()~=nil end
function M.any_active()return Sessions.count()>0 end

-- Without an ID: the session the controls show.
function M.snapshot(id)
    local current=Sessions.focused()
    if id then current=Sessions.get(id) end
    return current and Session.snapshot(current) or nil
end

function M.snapshots()
    local rows=Json.array({})
    for _,current in ipairs(Sessions.list())do rows[#rows+1]=Session.snapshot(current)end
    return rows
end

return M
