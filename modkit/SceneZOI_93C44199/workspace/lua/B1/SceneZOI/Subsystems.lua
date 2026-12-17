-- Scene tracks are node-owned; explicitly retained resources live until session release.
-- Pack data selects assets and conditions, never executable hooks.
local Attachment = require("SceneZOI.Attachment")
local Body = require("SceneZOI.BodyRegion")
local Diagnostics = require("SceneZOI.Diagnostics")
local Config = require("SceneZOI.Config")
local Binding = require("SceneZOI.Binding")
local OutfitState = require("SceneZOI.OutfitState")
local Gaze = require("SceneZOI.Gaze")
local Expressions = require("SceneZOI.Expressions")
local Sfx = require("SceneZOI.Sfx")
local Voices = require("SceneZOI.Voices")
local Traits = require("SceneZOI.Traits")
local TaskActions = require("SceneZOI.TaskActions")
local CompletionEffects = require("SceneZOI.CompletionEffects")
local V = require("SceneZOI.DataValidation")
local M = {}
M.__index = M

local function copy(value)
    local result = {}
    for key, entry in pairs(value) do result[key] = entry end
    return result
end

local function compatible(spec,owner)
    if not spec._condition then return true end
    if not owner then return false end
    owner.traits=owner.traits or Traits.capture(owner.actor)
    return Traits.matches(spec._condition,owner.traits)
end

local function covered(spec, owner)
    if spec.body_profile then return Body.attachment_covered(owner.actor, spec.body_profile) end
    return OutfitState.lower_body_covered(owner.original_garments, owner.removed_slots)
end

local attachment_engine = {
    id = "attachment",
    load = function(node, duration)
        local mesh, animation, expected_duration = Attachment.load(node, duration)
        return {attachment_asset = mesh, attachment_animation = animation,
            attachment_duration = expected_duration}
    end,
    prepare = function(context, session)
        local owner = assert(session.bindings[context.node.attachment.participant], "Attachment owner is unavailable")
        context.scene_session, context.coverage_owner = session, owner
        context.removed_slots = owner.removed_slots
        local hidden, flags = covered(context.node.attachment, owner)
        context.hide_attachment = context.node.attachment.when_undressed and hidden or false
        context.coverage_flags = flags
        return Attachment.prepare(context, owner.actor)
    end,
    enter = Attachment.enter,
    ready = Attachment.ready, sample = Attachment.sample, restore = Attachment.restore, status = Attachment.status,
    guard = Attachment.guard,
    begin_outfit = Attachment.begin_outfit,
}

local function warn_unresolved_poses(node, specs)
    for role, rotations in pairs(node.attachment_rest_rotations or {}) do
        for id, bones in pairs(rotations) do
            local spec = specs[id]
            if next(bones) and (not spec or spec.participant ~= role) then
                Diagnostics.record("attachment_rest_pose_warning", {
                    scene_id=node.id, attachment_id=id, participant_role=role,
                    declared_role=spec and spec.participant,
                    detail=spec and "The attachment belongs to another role." or
                        "No attachment with this ID is declared for the scene.",
                })
            end
        end
    end
end

local function selection_slot(spec)
    return spec._selection_slot or spec.body_profile and "body_region"
end

local function selected(node, role, id, spec)
    local slots = node._attachment_slots and node._attachment_slots[role]
    local slot = selection_slot(spec)
    if spec._integration_variant then return slots and slot and slots[slot] == id end
    if not slots or not slot or slots[slot] == nil then return true end
    return slots[slot] == id
end

local function same_attachment(first, second)
    for _, field in ipairs({"mesh", "component", "socket", "reference_bone", "body_profile", "material_profile"}) do
        if first[field] ~= second[field] then return false end
    end
    return true
end

-- Each adapter context owns one physical attachment; the host owns a named collection.
local function attachments(node, duration, session, present)
    local retained = session and session.retained_subsystems or {}
    local bindings = session and Binding.resolve(session.participants, node)
    local specs, result, retiring = {}, {}, {}
    for id, spec in pairs(node.attachments or {}) do
        if selected(node, spec.participant, id, spec) then specs[id] = spec end
    end
    for _, item in pairs(retained) do
        if item.engine.id == "attachment" then
            local spec = copy(item.context.node.attachment)
            spec.participant = nil
            for role, owner in pairs(bindings) do if owner.id == item.owner_id then spec.participant = role end end
            assert(spec.participant, "Retained attachment owner is absent from the target node")
            if not selected(node, spec.participant, item.id, spec) then
                retiring[item.key] = item
            elseif not specs[item.id] then
                spec.animation = spec.retained_tracks and spec.retained_tracks[node.id]
                if spec._variant_generated then
                    spec.animation = require("SceneZOI.VariantSelection").animation(node, spec.retained_tracks,
                        spec.participant, selection_slot(spec), item.id, bindings[spec.participant])
                end
                specs[item.id] = spec
            elseif not same_attachment(specs[item.id], spec) and
                node._attachment_slots and selection_slot(specs[item.id]) then
                retiring[item.key] = item
            end
        end
    end
    result.retiring = retiring
    -- Resolve coverage and retained declarations before checking ownership. A
    -- covered attachment is still declared, and the outfit retry needn't relog.
    if not present then warn_unresolved_poses(node, specs) end
    local ids = {}
    for id in pairs(specs) do ids[#ids+1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local spec, key = specs[id], "attachment:" .. id
        if not (present and present[key]) then
        local previous = not retiring[key] and retained[key] or nil
        local owner = bindings and bindings[spec.participant]
        local directive = node.outfits and node.outfits[spec.participant]
        local removed = OutfitState.merge(owner and owner.removed_slots, directive and directive.remove_slots)
        local incompatible = not compatible(spec,owner)
        local skip = incompatible or spec.when_undressed and not previous and not OutfitState.undressed(removed) and
            (not owner or covered(spec, owner))
        if not skip then
            if previous then
                assert(owner and owner.id == previous.owner_id, "Attachment owner cannot change during retention")
                assert(same_attachment(spec, previous.context.node.attachment), "Retained attachment configuration changed")
                assert(spec.retain_for_session, "A retained attachment must keep session ownership")
            end
            local effective = copy(node)
            effective.attachment = spec
            effective.attachment_id = id
            local resources = attachment_engine.load(effective, duration)
            local handoff
            if not previous and owner and session.node and selection_slot(spec) == "body_region" and spec.retain_for_session then
                local slots = session.node._attachment_slots and session.node._attachment_slots[owner.role]
                local outgoing = slots and slots.body_region and retiring["attachment:" .. slots.body_region]
                if outgoing and not outgoing.restored and outgoing.owner_id == owner.id
                    and V.equal((session.node._body_variants or {})[owner.role], (node._body_variants or {})[spec.participant])
                    and Attachment.can_handoff_coverage(outgoing.context, effective, resources.attachment_asset) then
                    previous, handoff = outgoing, true
                    retiring[outgoing.key] = nil
                end
            end
            result[#result+1] = {id = id, key = key, engine = attachment_engine, resources = resources, node = effective,
                retained = previous, coverage_handoff = handoff, owner_id = owner and owner.id}
        end
        end
    end
    return result
end

function M.load(node, duration, session)
    local result = attachments(node, duration, session)
    for _,action in ipairs(node.actions or {}) do
        if action.type:match("^holding_") then
            local engine=require("SceneZOI.HandContact")
            if engine.target_region(action.type) then
                result[#result+1]={id=engine.id,key=engine.id,engine=engine,resources={},node=node}
                break
            end
        end
    end
    result[#result+1] = {id="completion_effects",key="completion_effects",engine={id="completion_effects",
        prepare=CompletionEffects.prepare,ready=CompletionEffects.ready,enter=CompletionEffects.enter,
        sample=CompletionEffects.sample,guard=CompletionEffects.guard,leave_node=CompletionEffects.leave_node,
        restore=CompletionEffects.restore,status=CompletionEffects.status},resources={},node=node,retain_for_session=true,
        retained=session and session.retained_subsystems and session.retained_subsystems.completion_effects}
    result[#result+1] = {id="task_actions",key="task_actions",engine={id="task_actions",prepare=TaskActions.prepare,
        ready=TaskActions.ready,enter=TaskActions.enter,sample=TaskActions.sample,guard=TaskActions.guard,
        restore=TaskActions.restore,status=TaskActions.status},resources={},node=node,retain_for_session=true,
        retained=session and session.retained_subsystems and session.retained_subsystems.task_actions}
    result[#result+1] = {id = "gaze", key = "gaze", engine = {id = "gaze", prepare = Gaze.prepare, ready = Gaze.ready,
        enter = Gaze.enter, sample = Gaze.sample, guard = Gaze.guard, leave_node = Gaze.leave_node,
        restore = Gaze.restore, status = Gaze.status}, resources = {}, node = node,
        retain_for_session = true, retained = session and session.retained_subsystems and session.retained_subsystems.gaze}
    result[#result+1] = {id="expressions",key="expressions",engine={id="expressions",prepare=Expressions.prepare,
        ready=Expressions.ready,enter=Expressions.enter,sample=Expressions.sample,guard=Expressions.guard,
        leave_node=Expressions.leave_node,restore=Expressions.restore,status=Expressions.status},resources={},node=node,
        retain_for_session=true,retained=session and session.retained_subsystems and session.retained_subsystems.expressions}
    result[#result+1] = {id="sfx",key="sfx",engine={id="sfx",prepare=Sfx.prepare,ready=Sfx.ready,
        enter=Sfx.enter,sample=Sfx.sample,guard=Sfx.guard,leave_node=Sfx.leave_node,restore=Sfx.restore,status=Sfx.status},
        resources=Sfx.load(node),node=node}
    result[#result+1] = {id="voices",key="voices",engine={id="voices",prepare=Voices.prepare,ready=Voices.ready,
        enter=Voices.enter,sample=Voices.sample,guard=Voices.guard,leave_node=Voices.leave_node,restore=Voices.restore,status=Voices.status},
        resources=Voices.load(node),node=node}
    local Response=require('SceneZOI.VoiceResponses')
    result[#result+1]={id='voice_responses',key='voice_responses',engine={id='voice_responses',prepare=Response.prepare,
        ready=Response.ready,enter=Response.enter,sample=Response.sample,guard=Response.guard,leave_node=Response.leave_node,
        restore=Response.restore,status=Response.status},resources={},node=node,retain_for_session=true,
        retained=session and session.retained_subsystems and session.retained_subsystems.voice_responses}
    return result
end

local function add(host, session, loaded_item)
    local item = loaded_item.retained or {id = loaded_item.id, key = loaded_item.key, engine = loaded_item.engine, context = loaded_item.resources}
    if loaded_item.coverage_handoff then
        Attachment.clear_pending_handoff(item.context)
        if item.key ~= loaded_item.key then
            if host.retained[item.key] == item then host.retained[item.key] = nil end
            item.id, item.key = loaded_item.id, loaded_item.key
        end
    end
    local context = item.context
    for key, value in pairs(loaded_item.resources) do context[key] = value end
    -- An absent optional animation also clears the previous node's track.
    context.attachment_animation = loaded_item.resources.attachment_animation
    context.node, context.participants = loaded_item.node, session.participants
    context.coverage_unavailable = nil
    context.defer_visibility = true
    item.owner_id = loaded_item.owner_id or item.owner_id
    if item.engine.id == "attachment" and not item.owner_id then
        local bindings = Binding.resolve(session.participants, loaded_item.node)
        item.owner_id = bindings[context.node.attachment.participant].id
    end
    item.retain_for_session = loaded_item.retain_for_session == true or
        (item.engine.id == "attachment" and context.node.attachment.retain_for_session == true)
    if item.retain_for_session then host.retained[item.key] = item end
    host.items[#host.items + 1] = item
end

local function discard_standby(host, item)
    local plan = item.mesh_standby
    if not plan then return end
    item.mesh_standby = nil
    local ok = pcall(Attachment.discard_mesh_swap, plan.context)
    -- A hidden spare can be retried independently of the visible attachment.
    if not ok then host.retiring_mesh_standbys[item.owner_id] = plan.context end
end

local function retry_standby_cleanup(host, errors)
    for owner, context in pairs(host.retiring_mesh_standbys) do
        local ok, err = pcall(Attachment.discard_mesh_swap, context)
        if ok then host.retiring_mesh_standbys[owner] = nil
        elseif errors then errors[#errors + 1] = tostring(err) end
    end
end

local function restore_item(host, item)
    discard_standby(host, item)
    item.engine.restore(item.context)
end

local function retire(host, retiring)
    local errors = {}
    for key, item in pairs(retiring or {}) do
        local ok, err = true, nil
        if not item.restored then ok, err = pcall(restore_item, host, item) end
        if ok then
            item.restored = true
            if host.retained[key] == item then host.retained[key] = nil end
        else
            errors[#errors + 1] = tostring(err)
        end
    end
    if #errors > 0 then error(table.concat(errors, "; ")) end
end

function M.new(session, loaded)
    session.retained_subsystems = session.retained_subsystems or {}
    session.retiring_mesh_standbys = session.retiring_mesh_standbys or {}
    local host = setmetatable({items = {}, retained = session.retained_subsystems,
        retiring_mesh_standbys = session.retiring_mesh_standbys, session = session}, M)
    -- Loading is read-only. Retire the outgoing selected replacement only after
    -- the caller has committed to the handoff and held its outgoing body tracks.
    retire(host, loaded.retiring)
    for _, loaded_item in ipairs(loaded) do add(host, session, loaded_item) end
    return host
end

function M:refresh_appearance(loaded)
    self.pending_attachment_override = nil
    local existing, desired, retiring = {}, {}, copy(loaded.retiring or {})
    for _, item in ipairs(self.items) do
        if item.engine.id == "attachment" then
            discard_standby(self, item)
            existing[item.key] = item
        end
    end
    for _, entry in ipairs(loaded) do
        if entry.engine.id == "attachment" then
            desired[entry.key] = true
            local previous = existing[entry.key] or entry.retained
            if entry.coverage_handoff then
                desired[entry.retained.key] = true
            elseif previous and not previous.restored and previous.owner_id == entry.owner_id and
                same_attachment(previous.context.node.attachment, entry.node.attachment) then
                entry.retained = previous
            else
                entry.retained = nil
                if previous then retiring[previous.key] = previous end
            end
        end
    end
    for key, item in pairs(existing) do if not desired[key] then retiring[key] = item end end
    -- A live appearance edit is not a scene transition. Keep completion, sound,
    -- voice and expression contexts intact while replacing only owned components.
    retire(self, retiring)
    local unchanged = {}
    for _, item in ipairs(self.items) do if item.engine.id ~= "attachment" then unchanged[#unchanged + 1] = item end end
    self.items = unchanged
    for _, entry in ipairs(loaded) do
        if entry.engine.id == "attachment" then add(self, self.session, entry) end
    end
    return self
end

local function same_other_attachments(first, second, changed)
    for id, spec in pairs(first.attachments or {}) do
        if id ~= changed and selected(first, spec.participant, id, spec) then
            local other = (second.attachments or {})[id]
            if not other or not selected(second, other.participant, id, other) or not V.equal(spec, other) then
                return false
            end
        end
    end
    return true
end

function M:mesh_swap_item(participant)
    local slots = (self.session.node._attachment_slots or {})[participant.role] or {}
    for _, item in ipairs(self.items) do
        if item.engine.id == "attachment" and item.id == slots.body_region and item.owner_id == participant.id
            and item.context.attachment and not item.context.attachment.poseable and item.context.body_region then
            return item
        end
    end
end

function M:plan_mesh_swap(target, participant)
    local item = self:mesh_swap_item(participant)
    local current = self.session.node
    local slots = (target._attachment_slots or {})[participant.role] or {}
    local spec = (target.attachments or {})[slots.body_region]
    if not item then return nil, 'no_live_body_region' end
    if self.retiring_mesh_standbys[item.owner_id] then return nil, 'retiring_standby' end
    if not spec or slots.body_region == item.id or not spec.body_profile then return nil, 'no_new_body_region' end
    if not V.equal(current._body_variants, target._body_variants) then return nil, 'body_selection_changed' end
    if not same_other_attachments(current, target, item.id) or not same_other_attachments(target, current, slots.body_region) then
        return nil, 'other_attachments_changed'
    end
    local saved = item.mesh_standby
    if saved and saved.context.node.attachment_id == slots.body_region and V.equal(saved.context.node.attachment, spec) then
        if Attachment.mesh_swap_eligible(item.context, saved.context) then return saved end
        discard_standby(self, item)
        if self.retiring_mesh_standbys[item.owner_id] then return nil, 'retiring_standby' end
    end
    local effective = copy(target)
    effective.attachment, effective.attachment_id = spec, slots.body_region
    local asset, clip, duration = Attachment.load(effective, self.session.duration)
    local context = {node=effective, attachment_asset=asset, attachment_animation=clip, attachment_duration=duration}
    local eligible, reason = Attachment.mesh_swap_eligible(item.context, context)
    if not eligible then return nil, reason or 'incompatible_attachment' end
    discard_standby(self, item)
    if self.retiring_mesh_standbys[item.owner_id] then return nil, 'retiring_standby' end
    local plan = {item=item, context=context}
    item.mesh_standby = plan
    return plan
end

function M:warm_mesh_swap(plan, position)
    assert(plan.item.mesh_standby == plan, "Attachment standby changed")
    plan.ready = Attachment.warm_mesh_swap(plan.item.context, plan.context, position)
    return plan.ready
end

function M:cancel_mesh_swap(plan)
    if plan.item.mesh_standby == plan then discard_standby(self, plan.item) end
end

function M:commit_mesh_swap(plan, position)
    local item = plan.item
    assert(item.mesh_standby == plan and plan.ready, "Attachment standby is not ready")
    local context = item.context
    plan.context = Attachment.commit_mesh_swap(context, plan.context, position)
    -- The outgoing mesh is now the standby. Entering the node may have
    -- restarted its animation after the original component warm-up.
    plan.ready = plan.context.attachment.ready_frames >= 3
    if self.retained[item.key] == item then self.retained[item.key] = nil end
    item.id = context.node.attachment_id
    item.key = "attachment:" .. item.id
    item.retain_for_session = context.node.attachment.retain_for_session == true
    if item.retain_for_session then self.retained[item.key] = item end
end

function M:sample_mesh_standbys(position)
    for _, item in ipairs(self.items) do
        local plan = item.mesh_standby
        if plan then
            local ok, err
            if plan.ready then ok, err = pcall(Attachment.sample, plan.context, position)
            else ok, err = pcall(self.warm_mesh_swap, self, plan, position) end
            if not ok then return plan, err end
        end
    end
end

function M:enter_appearance()
    for _, item in ipairs(self.items) do
        if item.engine.appearance_ready then item.engine.appearance_ready(item.context) end
        if item.engine.id == "attachment" then item.engine.enter(item.context) end
    end
end

function M:attachment_presentation(id)
    for _, item in ipairs(self.items) do
        if item.engine.id == "attachment" and item.id == id and not item.restored then
            local context = item.context
            if context.coverage_unavailable then return false, "coverage_unavailable" end
            if context.attachment then
                local ok, hidden = pcall(function()return context.attachment.component.bHiddenInGame end)
                if ok then return hidden == false, hidden and "covered" or nil end
            end
            return false, "not_presented"
        end
    end
    local spec = (self.session.node.attachments or {})[id]
    local owner = spec and self.session.bindings[spec.participant]
    if owner and spec.body_profile and spec.when_undressed and covered(spec, owner) then return false, "covered" end
    return false, "not_presented"
end

local function prepare_item(item,session)
    -- Preparation can intentionally rebuild a parent. Wait for it before
    -- calling the engine's readiness check.
    return item.engine.prepare(item.context,session) ~= false and item.engine.ready(item.context)
end

local function override_failure(item, code, message)
    local context = item.context
    local spec = context.node.attachment
    local attachment = context.pending_attachment or context.attachment
    local native_wait = context.attachment_wait
    if code == "attachment_prepare_timeout" then
        native_wait = native_wait or (attachment and "component_warmup" or "component_creation")
        message = "Native attachment preparation timed out: " .. native_wait
    end
    return {role=spec.participant, slot=spec._selection_slot, code=code, error=message,
        attachment_id=item.id, attachment_mesh=spec.mesh, body_profile=spec.body_profile,
        component_mode=attachment and (attachment.poseable and "poseable" or "skeletal") or "none",
        native_wait=native_wait}
end

function M:prepare(session)
    -- A manual outfit edit can satisfy an optional attachment condition for the
    -- first time. Evaluate after the resolved appearance barrier, using this
    -- node's declared resources; no earlier scene visit or player restart is needed.
    local present = {}
    for _, item in ipairs(self.items) do present[item.key] = true end
    for _, loaded_item in ipairs(attachments(session.node, session.duration, session, present)) do
        if not present[loaded_item.key] then add(self, session, loaded_item) end
    end
    local ready,ordinary_pending,pending_override = true,false,nil
    self.pending_attachment_override = nil
    for _, item in ipairs(self.items) do
        if item.engine.id == "attachment" then
            item.context.scene_revision = session.revision
            local owner = session.bindings[item.context.node.attachment.participant]
            item.owner_id = item.owner_id or owner.id
            assert(item.owner_id == owner.id, "Attachment participant changed during the session")
        end
        local spec = item.engine.id == "attachment" and item.context.node.attachment
        if spec and spec._integration_variant then
            local ok, prepared = pcall(prepare_item,item,session)
            if not ok then
                return false,override_failure(item,nil,tostring(prepared))
            end
            if item.context.coverage_unavailable then
                return false,override_failure(item,"coverage_unavailable",
                    "The rendered body cannot use this attachment's coverage patch.")
            end
            if not prepared then
                ready = false
                pending_override = pending_override or override_failure(item,"attachment_prepare_timeout")
            end
        elseif not prepare_item(item,session) then
            ready,ordinary_pending = false,true
        end
    end
    if not ordinary_pending then self.pending_attachment_override = pending_override end
    return ready
end

function M:sample(position)
    for _, item in ipairs(self.items) do item.engine.sample(item.context, position) end
end

function M:keep_body_unmerged(participant, node, bindings)
    for _, item in ipairs(self.items) do
        if item.owner_id == participant.id and item.context.body_region then return true end
    end
    -- A manual edit may be the first activation. This does not load the optional
    -- assets or alter entry behavior; it only keeps that edit's native body layout.
    for id, spec in pairs(node and node.attachments or {}) do
        if selected(node, spec.participant, id, spec) and spec.body_profile and
            bindings[spec.participant] == participant and compatible(spec,participant) then return true end
    end
    return false
end

function M:body_visibility(participant, mesh, asset)
    local result, seen
    seen = {}
    local function capture(item)
        if seen[item] or item.restored or item.owner_id ~= participant.id then return end
        seen[item] = true
        local body = item.context.body_region
        if not body then return end
        for _, record in ipairs(body.masked or {}) do
            if record.mesh == mesh and record.asset == asset then
                -- Report only our original masks. A false garment/native mask
                -- remains false; another body asset's section layout is unrelated.
                result = result or {}
                for section,states in pairs(record.sections)do
                    result[section]=result[section]or{}
                    for _,state in ipairs(states)do result[section][state.lod]=state.shown end
                end
            end
        end
    end
    for _, item in ipairs(self.items) do capture(item) end
    for _, item in pairs(self.retained) do capture(item) end
    return result
end

function M:guard(dt, will_sample)
    if next(self.retiring_mesh_standbys) then
        local age = (self.session.mesh_standby_cleanup_age or 0) + (dt or 0)
        if age >= Config.heartbeat_interval then
            retry_standby_cleanup(self)
            age = 0
        end
        self.session.mesh_standby_cleanup_age = age
    end
    -- A covering outfit deliberately prevents attachment creation. Its native
    -- body mask still needs protection throughout/after appearance handoffs.
    local session=self.session;local seen={};local bindings=session.bindings
    for id,spec in pairs(session.node.attachments or {})do
        bindings=bindings or Binding.resolve(session.participants,session.node)
        local owner=bindings[spec.participant]
        if owner and selected(session.node, spec.participant, id, spec) and spec.body_profile and compatible(spec,owner)then
            local key=owner.id..'|'..spec.body_profile
            if not seen[key]then
                seen[key]=true
                owner.clothing_mask_repairs=(owner.clothing_mask_repairs or 0)+Body.guard_clothing(owner.actor,spec.body_profile)
            end
        end
    end
    -- Add-on overrides can start an appearance change later in this tick,
    -- cancelling the sample even though the session is playing right now.
    if will_sample and (session.attachment_overrides_dirty or
        (session.addon_outfit_slots and next(session.addon_outfit_slots))) then
        will_sample = false
    end
    for _, item in ipairs(self.items) do
        -- Active expressions reassert both the montage and the fixed pose in
        -- sample(). Keep the untimed guard for outgoing poses during preparation.
        if item.engine.guard and not (will_sample and item.engine.sample == Expressions.sample and item.context.active) then
            item.engine.guard(item.context)
        end
    end
end

function M:begin_outfit(change)
    for _, item in ipairs(self.items) do
        if item.engine.outfit_changing then item.engine.outfit_changing(item.context,change.participant) end
        if item.owner_id == change.participant.id and item.engine.begin_outfit then
            discard_standby(self, item)
            item.engine.begin_outfit(item.context, change.participant, change)
        end
    end
end

function M:enter()
    for _, item in ipairs(self.items) do item.engine.enter(item.context) end
end

local function restore(host, items, closing)
    local errors = {}
    for index = #items, 1, -1 do
        local item = items[index]
        if not item.restored then
            local ok, err = pcall(restore_item, host, item)
            if ok then item.restored = true else errors[#errors + 1] = tostring(err) end
        end
    end
    if closing then retry_standby_cleanup(host, errors) end
    if #errors > 0 then error(table.concat(errors, "; ")) end
end

function M:leave_node()
    local temporary = {}
    for _, item in ipairs(self.items) do
        discard_standby(self, item)
        if item.engine.leave_node then item.engine.leave_node(item.context) end
        if not item.retain_for_session then temporary[#temporary + 1] = item end
    end
    restore(self, temporary)
end

function M:restore()
    local items, seen = {}, {}
    for _, item in ipairs(self.items) do items[#items + 1] = item; seen[item] = true end
    for _, item in pairs(self.retained) do if not seen[item] then items[#items + 1] = item end end
    restore(self, items, true)
end

function M:tracks(session)
    local tracks = {}
    for _, item in ipairs(self.items) do
        if item.engine.id == "attachment" and item.context.attachment_animation and not item.context.coverage_unavailable then
            local role = item.context.node.attachment.participant
            tracks[#tracks + 1] = {id = "attachment." .. item.id, kind = "attachment",
                participant_id = session.bindings[role].id}
        end
    end
    return tracks
end

function M:status()
    local values = {}
    for _, item in ipairs(self.items) do values[#values + 1] = item.engine.status(item.context) end
    return #values == 0 and "optional_engines=none" or table.concat(values, ":")
end

return M
