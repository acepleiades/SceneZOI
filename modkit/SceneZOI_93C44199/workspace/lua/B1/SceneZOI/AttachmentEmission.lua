-- Completion-owned sequences. Resolve the committed, presented attachment only,
-- after the policy mesh swap for this frame. Standbys are never emission sources.
local Profile = require("SceneZOI.EmissionProfile")
local Motion = require("SceneZOI.MotionResponse")
local Stream -- defer mesh setup until a compatible attachment actually completes
local M = {}

local function warn(ctx, err)
    local text = tostring(err)
    if ctx.emission_error == text then return end
    ctx.emission_error = text
    pcall(function()
        require("SceneZOI.Diagnostics").record("attachment_emission_failed", {
            session_id = ctx.session.token, scene_id = ctx.session.node.id, detail = text,
        })
    end)
end

local function matches(action, role, side)
    if side == "either" then return action.actor == role or action.target == role end
    return side and action[side] == role
end

local function exposed(node, role)
    local found = false
    for _, action in ipairs(node.actions or {}) do
        if matches(action, role, Profile.enclosed[action.type]) then return false end
        if matches(action, role, Profile.exposed[action.type]) then found = true end
    end
    return found
end

local function outlet(session, person)
    local node, role = session.node, person.role
    local policy = (node._participant_policy_state or {})[Profile.barrier]
    if policy then
        -- A failed visual replacement can still represent active protection.
        local row = policy.participants and policy.participants[person.id]
        if not row or row.on ~= false then return end
    end
    local slots = (node._attachment_slots or {})[role]
    local host = session.subsystems
    for _, item in ipairs(host.items) do
        if item.engine.id == "attachment" and item.owner_id == person.id and not item.restored
            and (not slots or slots.body_region == item.id) then
            local context = item.context
            local spec, live = context.node.attachment, context.attachment
            if spec.participant == role and spec.body_profile == Profile.profile
                and spec.socket == Profile.root and spec.reference_bone == Profile.root
                and not spec._integration_variant and not context.coverage_unavailable
                and not context.pending_attachment and not context.outfit_visibility_hold
                and live and live.actor == person.actor and host:attachment_presentation(item.id) then
                local component = live.component
                if component.bHiddenInGame == false and component:IsVisible() then return component end
            end
        end
    end
end

local function retire(ctx, shot)
    local ok, err = pcall(Stream.destroy, shot)
    if not ok then
        ctx.emission_pending = ctx.emission_pending or {}
        ctx.emission_pending[shot] = true
        warn(ctx, err)
    end
end

local function cancel(ctx, id)
    local sequence = ctx.emissions[id]
    ctx.emissions[id] = nil
    for _, shot in pairs(sequence.shots) do retire(ctx, shot) end
end

local function retry_cleanup(ctx)
    local pending = ctx.emission_pending
    ctx.emission_pending = nil
    for shot in pairs(pending) do retire(ctx, shot) end
end

function M.clear(ctx)
    if ctx.emission_pending then retry_cleanup(ctx) end
    for id in pairs(ctx.emissions or {}) do cancel(ctx, id) end
    return ctx.emission_pending == nil, ctx.emission_error
end

function M.hold(ctx)
    if not ctx.emissions then return end
    local session = ctx.session
    local change = session.outfit_change
    for id, sequence in pairs(ctx.emissions) do
        if session.revision ~= sequence.revision or (change and change.participant == sequence.person) then
            cancel(ctx, id)
        end
    end
end

-- Align once at the authored 1x rate. Subsequent bursts run on game time,
-- independent of the completion slowdown and manual playback speed.
local function sync_delay(session)
    local now = session.clock.elapsed
    if not now then return 0 end
    local timing = session.node.movement_timing
    local wait
    if timing then
        local cycle = Motion.cycle(timing, session.duration, now)
        wait = (cycle.start <= now and cycle.finish or cycle.start) - now
    else
        wait = 0.5 - now % 0.5 -- Harem Room's default two cycles per second
    end
    return wait < 0.0001 and 0 or wait
end

local function begin(ctx, session, payload)
    local task = payload.task
    if task.id ~= Profile.task or task.completion_event ~= Profile.event or not task.completed then return end
    local role, id = payload.participant_role, payload.participant_id
    local person = session.bindings[role]
    if not person or person.id ~= id or person.role ~= role then return end
    ctx.emission_seen = ctx.emission_seen or {}
    if type(task.completion_index) ~= "number" or task.completion_index <= (ctx.emission_seen[id] or 0) then return end
    ctx.emission_seen[id] = task.completion_index

    local body = person.traits and person.traits.body or person.body or session.node.participants[role].body
    if body ~= Profile.body or not exposed(session.node, role) then return end
    local component = outlet(session, person)
    if not component then return end
    for _, bone in ipairs(Profile.chain) do
        if component:GetBoneIndex(bone) < 0 then return end
    end
    local delay = sync_delay(session)
    if delay > 0 and require("SceneZOI.BodyRegion").attachment_covered(person.actor, Profile.profile) then return end
    Stream = Stream or require("SceneZOI.FluidStream")
    ctx.emissions = ctx.emissions or {}
    if ctx.emissions[id] then cancel(ctx, id) end
    ctx.emissions[id] = {person = person, component = component, role = role, revision = session.revision,
        start = session.clock.game_elapsed + delay, next_pulse = 1, shots = {}}
end

local function advance(ctx, session, sequence)
    local person, role = sequence.person, sequence.role
    if sequence.revision ~= session.revision or person.role ~= role or session.bindings[role] ~= person
        or outlet(session, person) ~= sequence.component then return false end
    local elapsed = session.clock.game_elapsed - sequence.start
    if elapsed < 0 or elapsed == sequence.elapsed then return true end
    sequence.elapsed = elapsed
    local pulses = Profile.pulses
    while pulses[sequence.next_pulse] and elapsed >= pulses[sequence.next_pulse].delay do
        if require("SceneZOI.BodyRegion").attachment_covered(person.actor, Profile.profile) then return false end
        local index = sequence.next_pulse
        local shot = {}
        sequence.shots[index] = shot -- own even partially constructed native components
        Stream.launch(shot, person.actor, sequence.component, Profile, index)
        sequence.next_pulse = index + 1
    end
    local frame = {participants = session.participants, owner = person}
    for index, shot in pairs(sequence.shots) do
        if not Stream.sample(shot, elapsed - pulses[index].delay, frame) then
            sequence.shots[index] = nil
            retire(ctx, shot)
        end
    end
    return sequence.next_pulse <= #pulses or next(sequence.shots) ~= nil
end

function M.update(session, payloads)
    local ctx = session.completion_effects
    if not ctx then return end
    if ctx.emission_pending then retry_cleanup(ctx) end
    if #payloads == 0 and not (ctx.emissions and next(ctx.emissions)) then return end
    if session.stopping or session.ended or session.preparing or session.node.kind ~= "loop" then return end
    for _, payload in ipairs(payloads) do
        local ok, err = pcall(begin, ctx, session, payload)
        if not ok then warn(ctx, err) end
    end
    for id, sequence in pairs(ctx.emissions or {}) do
        local ok, active = pcall(advance, ctx, session, sequence)
        if not ok then warn(ctx, active) end
        if not ok or not active then cancel(ctx, id) end
    end
end

return M
