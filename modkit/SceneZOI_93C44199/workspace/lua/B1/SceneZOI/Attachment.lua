-- Optional skinned attachment. Component creation and cleanup retain the tested lifecycle.
local M = {}
local Body = require("SceneZOI.BodyRegion")
local Color = require("SceneZOI.MaterialMatch")
local Config = require("SceneZOI.Config")
local Diagnostics = require("SceneZOI.Diagnostics")
local OutfitState = require("SceneZOI.OutfitState")
local RestPose = require("SceneZOI.AttachmentRestPose")
local COMPONENT_SPACE = 2
local KEEP_RELATIVE = 0
local function attachment_parent(actor,spec)
    if spec.component=="head"then return require("SceneZOI.GazeNative").head(actor)end
    return actor.Mesh
end

local function component_mesh(attachment)
    if attachment.poseable then return attachment.component:GetSkinnedAsset() end
    return attachment.component:GetSkeletalMeshAsset()
end

-- Node handoffs may change tracks and meshes while keeping the same coverage
-- owner. Retain that coverage only when we can verify the active body and the
-- shared skeleton before changing the scene.
function M.can_handoff_coverage(active, target, asset)
    local attachment, body = active.attachment, active.body_region
    local outgoing, incoming = attachment and attachment.spec, target.attachment
    if not outgoing or active.outfit_visibility_hold or active.coverage_unavailable
        or not body or not body.mesh or not (body.native_surface or (body.coverage_committed and body.patch))
        or not outgoing.body_profile or outgoing.body_profile ~= incoming.body_profile
        or outgoing.material_profile ~= incoming.material_profile or outgoing.socket ~= incoming.socket
        or outgoing.reference_bone ~= incoming.reference_bone
        or (outgoing.component or "body") ~= (incoming.component or "body")
        or (outgoing.when_undressed == true) ~= (incoming.when_undressed == true) then return false end
    local ok, compatible = pcall(function()
        local actor = attachment.actor
        local mesh = component_mesh(attachment)
        if body.actor ~= actor or actor.Mesh ~= body.mesh or body.mesh:GetSkeletalMeshAsset() ~= body.asset
            or attachment_parent(actor, incoming) ~= attachment.parent or not mesh
            or (active.pending_attachment and mesh ~= asset) then return false end
        local skeleton = mesh:GetSkeleton()
        return skeleton ~= nil and skeleton == asset:GetSkeleton()
    end)
    return ok and compatible
end

local function warn(session, bone, reason)
    local explanation = reason == "protected_attachment_anchor" and
        "Changing the reference bone or an ancestor would move the attachment off its anchor."
        or tostring(reason)
    Diagnostics.record("attachment_rest_pose_warning", {scene_id=session.node.id,
        attachment_id=session.node.attachment_id, participant_role=session.node.attachment.participant,
        revision=session.scene_revision, bone=bone, detail=Diagnostics.detail(explanation)})
    print("[SceneZOI] Attachment rest pose: " .. explanation .. (bone and (" (" .. bone .. ")") or ""))
end

local function authored_rotations(session)
    local spec = session.node.attachment
    local role = (session.node.attachment_rest_rotations or {})[spec.participant]
    local bones = role and role[session.node.attachment_id]
    return bones and next(bones) and bones or nil
end

local function load_animation(path, duration)
    local animation = assert(UE.UObject.Load(path), "Scene attachment animation is unavailable")
    assert(animation:IsA(UE.UAnimationAsset:StaticClass()), "Expected an attachment animation asset")
    local length = animation:GetPlayLength()
    assert(type(length) == "number" and length > 0 and length < math.huge,
        "Attachment animation has an invalid duration")
    assert(math.abs(length - duration) <= Config.max_duration_difference,
        "Attachment and participant animation durations differ")
    return animation
end

function M.load(node, duration)
    local spec = node.attachment
    if not spec then return nil, nil, nil end
    local asset = UE.UObject.Load(spec.mesh)
    assert(asset, "Scene attachment mesh is unavailable")
    local animation
    if spec.animation then
        animation = load_animation(spec.animation, duration)
    end
    return asset, animation, duration
end

-- Some native outfits still win after the simulation rebuilt our own layer.
-- A conditional attachment can prepare hidden only for that confirmed result.
local function resolved_cover(actor, context, slot, id)
    local spec, participant = context.node.attachment, context.coverage_owner
    return spec.when_undressed and spec.body_profile and participant and participant.actor == actor
        and participant.outfit_repaired and context.scene_revision and participant.outfit_revision == context.scene_revision
        and participant.expected_garments[slot] == id and Body.attachment_covered(actor, spec.body_profile)
end

local function clothes_removed(actor, context)
    local node = context.node
    local garments = actor.AppearanceComponent.AppearanceSetting.FinalStyle.Outfit.Garments
    local owner = node.attachment.participant
    local slots = context.removed_slots and OutfitState.slots(context.removed_slots)
        or (node.outfits and node.outfits[owner] and node.outfits[owner].remove_slots) or {}
    for _, kind in ipairs(slots) do
        local garment = garments:Find(kind)
        -- Final appearance can normalize both underwear slots; use the same rule
        -- as the participant appearance barrier. Replacement bodies use these slots.
        if garment and not OutfitState.base_slot(kind) then
            local id = tostring(garment.GarmentId or "None")
            if id == "None" or id == "" then id = tostring(garment.MeshId or "None") end
            if id ~= "None" and id ~= "" and not resolved_cover(actor, context, kind, id) then
                return false, kind .. ":" .. id
            end
        end
    end
    return true, "clothes_ready"
end

function M.status(session)
    if not session.node.attachment then return "attachment=none" end
    if session.coverage_unavailable then return "attachment=coverage_unavailable" end
    local waiting = session.attachment_wait
    if waiting then return "attachment_wait=" .. waiting end
    local attachment = session.attachment
    if attachment then
        local parent, component = attachment.parent, attachment.component
        local a, b = parent:GetSocketTransform(session.node.attachment.socket, 0), component:GetSocketTransform(session.node.attachment.reference_bone, 0)
        local mathlib, error_max = UE.UKismetMathLibrary, 0
        for _, point in ipairs({UE.FVector(0,0,0), UE.FVector(1,0,0), UE.FVector(0,1,0), UE.FVector(0,0,1)}) do
            local x, y = mathlib.TransformLocation(a, point), mathlib.TransformLocation(b, point)
            error_max = math.max(error_max, math.sqrt((x.X-y.X)^2 + (x.Y-y.Y)^2 + (x.Z-y.Z)^2))
        end
        local p = attachment.actor:K2_GetActorLocation()
        local origin = mathlib.TransformLocation(a, UE.FVector(0,0,0))
        local playback = "attachment_track=static"
        if attachment.animation then
            local position = component:GetPosition()
            playback = string.format("attachment_time=%.6f:clock_error_s=%.6f", position,
                math.abs(position - (attachment.position or 0)))
        end
        return string.format("frames=%d:bones=%d:materials=%d:pelvis_error_cm=%.6f:actor=%.1f,%.1f,%.1f:pelvis=%.1f,%.1f,%.1f:body_visible=%s:body_hidden=%s:attachment_hidden=%s",
            attachment.ready_frames, component:GetNumBones(), component:GetNumMaterials(), error_max,
            p.X,p.Y,p.Z,origin.X,origin.Y,origin.Z,tostring(parent:IsVisible()),tostring(parent.bHiddenInGame),tostring(component.bHiddenInGame)) .. ":" .. playback .. ":" .. Body.status(session) .. ":" .. Color.status(attachment) .. ":coverage_flags=" .. tostring(session.coverage_flags or 0) ..
            ":kept_visible_edits=" .. (attachment.kept_visible_edits or 0) .. ":visible_outfit_ticks=" .. (attachment.visible_outfit_ticks or 0) .. ":visibility_repairs=" .. (attachment.visibility_repairs or 0)
    end
    for _, participant in ipairs(session.participants) do
        if participant.role == session.node.attachment.participant then
            local _, detail = clothes_removed(participant.actor, session)
            return "waiting_appearance=" .. detail
        end
    end
    return "waiting_participants"
end

local function create_component(session, slot, actor, parent, poseable)
    local spec = session.node.attachment
    local class = poseable and assert(UE.UPoseableMeshComponent, "PoseableMeshComponent is unavailable") or UE.USkeletalMeshComponent
    -- AddComponentByClass with deferred finish=false registers the component with its owner.
    local component = actor:AddComponentByClass(class:StaticClass(), true, UE.FTransform(), false)
    assert(component, "Could not create the attachment skeletal component")
    local attachment = {component = component, actor = actor, parent = parent, ready_frames = 0, poseable = poseable,
        spec = spec}
    session[slot] = attachment
    component:SetHiddenInGame(true, true)
    component:SetCollisionEnabled(0)
    component:SetGenerateOverlapEvents(false)
    component:SetSimulatePhysics(false)
    if poseable then
        component:SetSkinnedAssetAndUpdate(session.attachment_asset, true)
        assert(component:GetSkinnedAsset() == session.attachment_asset, "Poseable attachment mesh could not be assigned")
    else
        component:SetSkeletalMeshAsset(session.attachment_asset)
        -- The mesh's skeleton is independent of its parent's animation.
        component:SetAnimationMode(1)
    end
    assert(component:GetBoneIndex(spec.reference_bone) >= 0, "Attachment skeleton has no configured reference bone")
    local rest_reference
    if poseable then
        attachment.pose, rest_reference = RestPose.bind(component, spec.reference_bone)
    else
        rest_reference = component:GetSocketTransform(spec.reference_bone, COMPONENT_SPACE)
    end
    local offset = UE.UKismetMathLibrary.InvertTransform(rest_reference)
    attachment.offset = offset
    assert(component:K2_AttachToComponent(parent, spec.socket, KEEP_RELATIVE, KEEP_RELATIVE, KEEP_RELATIVE, false),
        "Could not attach attachment to the configured socket")
    -- Inverse bind offset cancels the attachment's own root-to-reference transform; snapping only its
    -- component origin to the target socket would apply the authored reference offset a second time.
    component:K2_SetRelativeTransform(offset, false, nil, true)
    component:AddTickPrerequisiteComponent(parent)
    component:PrestreamTextures(3, true, 0)
end

local function reparent(attachment, parent, spec)
    if attachment.parent == parent then return end
    local component = attachment.component
    if component.RemoveTickPrerequisiteComponent then component:RemoveTickPrerequisiteComponent(attachment.parent) end
    assert(component:K2_AttachToComponent(parent, spec.socket, KEEP_RELATIVE, KEEP_RELATIVE, KEEP_RELATIVE, false))
    component:K2_SetRelativeTransform(attachment.offset, false, nil, true)
    component:AddTickPrerequisiteComponent(parent)
    attachment.parent, attachment.ready_frames = parent, 0
end

local function destroy_component(session, slot)
    local attachment = session[slot]
    if attachment then
        attachment.component:K2_DestroyComponent(attachment.actor)
        session[slot] = nil
    end
end

function M.clear_pending_handoff(session)
    destroy_component(session, "pending_attachment")
end

function M.prepare(session, actor)
    local spec = session.node.attachment
    if not spec or session.coverage_unavailable then return true end
    local clothes_ready, detail = clothes_removed(actor, session)
    if not clothes_ready then session.attachment_wait = detail; return false end
    if spec.body_profile then
        local prepared, reason = Body.prepare(session, actor)
        if reason == "coverage_unavailable" then
            destroy_component(session, "pending_attachment")
            destroy_component(session, "attachment")
            session.attachment_wait, session.outfit_visibility_hold = nil, nil
            session.coverage_unavailable = true
            return true
        end
        if not prepared then
            session.attachment_wait = "body_prepare:" .. Body.status(session)
            return false
        end
    end
    local parent = attachment_parent(actor,spec)
    if not parent then session.attachment_wait = "parent"; return false end
    session.attachment_wait = nil
    assert(parent:GetBoneIndex(spec.socket) >= 0, "Participant has no configured socket bone")
    local attachment = session.attachment
    if attachment then reparent(attachment, parent, spec) end
    if session.pending_attachment then
        reparent(session.pending_attachment, parent, spec)
        return true
    end

    -- Scene data and the preview editor address named scene-owned attachments.
    -- Add-on effects without that identity can use the ordinary skeletal rest pose.
    local poseable = session.node.attachment_id ~= nil and not session.attachment_animation and not session.attachment_pose_unavailable
    local same_mesh = attachment and component_mesh(attachment) == session.attachment_asset
    if same_mesh and attachment.poseable == poseable then return true end
    local slot = attachment and "pending_attachment" or "attachment"
    if poseable then
        local ok, err = pcall(create_component, session, slot, actor, parent, true)
        if ok then return false end
        destroy_component(session, slot)
        session.attachment_pose_unavailable = true
        warn(session, nil, "Bone rotations are unavailable on this attachment: " .. tostring(err))
        if same_mesh then return true end
    end
    create_component(session, slot, actor, parent, false)
    M.change_animation(session, session[slot])
    return false
end

function M.begin_outfit(session, owner, change)
    session.coverage_unavailable = nil
    Body.begin_outfit(session,owner,change)
    local attachment, spec = session.attachment, session.node.attachment
    if not attachment then return end
    local keep = not attachment.component.bHiddenInGame and spec.when_undressed and spec.body_profile and
        not Body.attachment_covered(owner.actor, spec.body_profile) and Body.after_outfit(owner, change, spec.body_profile) == false
    session.outfit_visibility_hold = keep and "visible" or "hidden"
    if keep then attachment.kept_visible_edits = (attachment.kept_visible_edits or 0) + 1
    else attachment.component:SetHiddenInGame(true, true) end
end

function M.guard(session)
    if session.coverage_unavailable then return end
    local spec = session.node.attachment
    local hold = session.outfit_visibility_hold
    local scene = session.scene_session
    local playing = spec.when_undressed and scene and scene.started and not scene.preparing and not scene.stopping
    local covered, coverage_state
    if spec.body_profile then covered, coverage_state = Body.guard(session, playing and not hold) end
    local attachment = session.attachment
    if not attachment then return end
    -- Keep the outgoing visibility during handoffs. A manual outfit edit can
    -- still conceal the attachment immediately while its new outfit resolves.
    if coverage_state ~= "native_body_changed" then
        if hold then
            covered = hold == "hidden" or Body.attachment_covered(attachment.actor, spec.body_profile)
        elseif not playing or covered == nil then
            return
        end
    end
    local hidden = covered
    if attachment.component.bHiddenInGame ~= hidden then
        if not hidden and not hold and attachment.parent ~= attachment_parent(attachment.actor, spec) then return end
        attachment.component:SetHiddenInGame(hidden, true)
        if not hidden then attachment.visibility_repairs = (attachment.visibility_repairs or 0) + 1 end
    end
    if hold and not hidden then attachment.visible_outfit_ticks = (attachment.visible_outfit_ticks or 0) + 1 end
end

-- Switch only the animation on the retained component; preserve bind offset, body patch and colors.
function M.change_animation(session, incoming)
    local attachment = assert(incoming or session.attachment, "Attachment component is missing")
    if attachment.poseable then return end
    local cached = session.attachment_animation
    if attachment.animation == cached then return end
    local component = attachment.component
    local animation, stage = cached, "resolve_animation"
    local ok, err = pcall(function()
        if cached then
            local duration = session.attachment_duration or session.node.duration
            assert(type(duration) == "number" and duration > 0, "Attachment animation duration is unavailable")
            -- Lua userdata does not retain an Unreal asset through appearance
            -- preparation. Resolve immediately before PlayAnimation owns it,
            -- while the retained component still holds its outgoing clip.
            animation = load_animation(assert(session.node.attachment.animation,
                "Attachment animation path is unavailable"), duration)
        end
        stage = "configure_component"
        component.VisibilityBasedAnimTickOption = 0
        component.bEnableUpdateRateOptimizations = false
        if animation then
            stage = "play_animation"
            component:PlayAnimation(animation, true)
            stage = "position_animation"
            component:SetPlayRate(0)
            component:SetPosition(0, false)
            assert(component:GetAnimInstance(), "Attachment animation instance was not initialized")
        else
            stage = "clear_animation"
            -- When using a regular skeletal component, clear the outgoing clip so
            -- the single-node component can evaluate its reference pose.
            component:SetAnimation(nil)
        end
    end)
    if not ok then
        local host = session.scene_session
        local scene_id = session.node.id or host and host.node.id
        local revision = session.scene_revision or host and host.revision
        local failure = tostring(revision) .. "|" .. tostring(scene_id) .. "|" .. stage
        if session.attachment_animation_failure ~= failure then
            session.attachment_animation_failure = failure
            pcall(function()
                local owner = session.coverage_owner
                if not owner then
                    for _, participant in ipairs(session.participants or {}) do
                        if participant.role == session.node.attachment.participant then owner = participant; break end
                    end
                end
                local function valid(object)
                    local known, value = pcall(function() return UE.UKismetSystemLibrary.IsValid(object) end)
                    if known and type(value) == "boolean" then return value end
                end
                Diagnostics.record("attachment_animation_failed", {scene_id=scene_id,
                    session_id=host and host.token, effect_id=session.attachment_effect_id,
                    attachment_id=session.node.attachment_id, participant_role=session.node.attachment.participant,
                    participant_id=owner and owner.id, revision=revision,
                    animation=session.node.attachment.animation, expected_duration=session.attachment_duration or session.node.duration,
                    stage=stage, component_valid=valid(component), cached_animation_valid=valid(cached),
                    detail=Diagnostics.detail(tostring(err))})
            end)
        end
        error(err, 0)
    end
    session.attachment_animation = animation
    attachment.animation, attachment.position, attachment.ready_frames = animation, 0, 0
end

local function resources_ready(session, attachment, body)
    local component = attachment.component
    assert(attachment_parent(attachment.actor,session.node.attachment) == attachment.parent, "Participant attachment parent changed during preparation")
    assert(component_mesh(attachment) == session.attachment_asset, "Attachment mesh was replaced")
    local clothes_ready, detail = clothes_removed(attachment.actor, session)
    if component:GetNumBones() == 0 or not clothes_ready then
        session.attachment_wait = clothes_ready and "bones" or detail
        attachment.ready_frames = 0
        return false
    end
    local material_count = component:GetNumMaterials()
    local required_materials = session.node.attachment.material_profile and 2 or 1
    assert(material_count >= required_materials, "Attachment has insufficient material slots")
    for index = 0, material_count - 1 do
        if not component:GetMaterial(index) then
            session.attachment_wait = "material_slot_" .. index
            attachment.ready_frames = 0
            return false
        end
    end
    -- Apply participant colors while hidden, before switching body coverage or playback.
    if session.node.attachment.material_profile and not Color.ready(attachment, body, session.node.attachment.material_profile) then
        session.attachment_wait = Color.status(attachment)
        attachment.ready_frames = 0
        return false
    end
    return true
end

function M.ready(session)
    if not session.node.attachment or session.coverage_unavailable then return true end
    local attachment = session.pending_attachment or session.attachment
    if not attachment then session.attachment_wait = "component"; return false end
    if not resources_ready(session, attachment, session.body_region) then return false end
    if session.node.attachment.body_profile and not Body.ready(session) then
        session.attachment_wait = "body_ready:" .. Body.status(session)
        return false
    end
    session.attachment_wait = nil
    -- This is a post-load component warm-up, not a guessed delay in place of asset loading.
    -- Framework-managed attachments warm up hidden until the body-track handoff.
    if not session.defer_visibility and not session.pending_attachment and not attachment.poseable then
        attachment.component:SetHiddenInGame(false, true)
    end
    attachment.ready_frames = attachment.ready_frames + 1
    return attachment.ready_frames >= 3
end

local swap_fields = {"participant", "socket", "reference_bone", "body_profile", "material_profile", "animation"}

-- Only replace the surface already protected by this attachment's coverage owner.
-- An outfit/body/anchor change still needs the ordinary appearance barrier.
function M.mesh_swap_eligible(active, staged)
    local outgoing, incoming = active.node.attachment, staged.node.attachment
    local attachment, body = active.attachment, active.body_region
    if not outgoing or not incoming or active.node.id ~= staged.node.id or not attachment or attachment.poseable or
        active.pending_attachment or active.outfit_visibility_hold or active.coverage_unavailable or
        outgoing.body_profile == nil or not body or not body.mesh or
        not (body.native_surface or (body.coverage_committed and body.patch)) or
        (outgoing.component or "body") ~= (incoming.component or "body") or
        (outgoing.when_undressed == true) ~= (incoming.when_undressed == true) then return false end
    for _, field in ipairs(swap_fields) do
        if outgoing[field] ~= incoming[field] then return false end
    end
    local ok, eligible = pcall(function()
        local actor = attachment.actor
        if body.actor ~= actor or actor.Mesh ~= body.mesh or body.mesh:GetSkeletalMeshAsset() ~= body.asset or
            attachment_parent(actor, incoming) ~= attachment.parent or
            attachment.component:GetSkeletalMeshAsset() ~= active.attachment_asset then return false end
        local standby = staged.attachment
        if standby and (standby.actor ~= actor or standby.parent ~= attachment.parent or
            standby.component:GetSkeletalMeshAsset() ~= staged.attachment_asset) then return false end
        local old_skeleton = active.attachment_asset:GetSkeleton()
        local new_skeleton = staged.attachment_asset:GetSkeleton()
        return old_skeleton ~= nil and old_skeleton == new_skeleton
    end)
    return ok and eligible
end

function M.warm_mesh_swap(active, staged, position)
    assert(M.mesh_swap_eligible(active, staged), "Live attachment layout changed during preparation")
    staged.removed_slots, staged.participants = active.removed_slots, active.participants
    staged.scene_session, staged.coverage_owner = active.scene_session, active.coverage_owner
    staged.scene_revision = active.scene_revision
    if not staged.attachment then
        local outgoing = active.attachment
        create_component(staged, "attachment", outgoing.actor, outgoing.parent, false)
        M.change_animation(staged)
    end
    local incoming = staged.attachment
    assert(incoming.component.bHiddenInGame, "Staged attachment must stay hidden")
    M.sample(staged, position)
    -- Borrow the committed body material for matching. Never re-prepare or
    -- restore the body patch from this hidden component's context.
    if not resources_ready(staged, incoming, active.body_region) then return false end
    staged.attachment_wait = nil
    incoming.ready_frames = incoming.ready_frames + 1
    return incoming.ready_frames >= 3
end

function M.commit_mesh_swap(active, staged, position)
    assert(M.mesh_swap_eligible(active, staged), "Live attachment layout changed during commit")
    local outgoing, incoming = active.attachment, staged.attachment
    assert(incoming and incoming.ready_frames >= 3 and incoming.component.bHiddenInGame,
        "Staged attachment is not ready")
    if incoming.position ~= position then M.sample(staged, position) end
    local hidden = outgoing.component.bHiddenInGame
    local replaced, error_message = pcall(function()
        -- Apply both visibility changes in one update. Reveal first so a failed
        -- replacement cannot expose the underlying body region.
        incoming.component:SetHiddenInGame(hidden, true)
        outgoing.component:SetHiddenInGame(true, true)
    end)
    if not replaced then
        pcall(incoming.component.SetHiddenInGame, incoming.component, true, true)
        pcall(outgoing.component.SetHiddenInGame, outgoing.component, hidden, true)
        error(error_message, 0)
    end
    active.node, staged.node = staged.node, active.node
    active.attachment_asset, staged.attachment_asset = staged.attachment_asset, active.attachment_asset
    active.attachment_animation, staged.attachment_animation = staged.attachment_animation, active.attachment_animation
    active.attachment_duration, staged.attachment_duration = staged.attachment_duration, active.attachment_duration
    active.attachment, staged.attachment = incoming, outgoing
    return staged
end

function M.discard_mesh_swap(staged)
    local attachment = staged and staged.attachment
    if not attachment then return end
    local known, valid = pcall(function() return UE.UKismetSystemLibrary.IsValid(attachment.component) end)
    if known and valid == false then
        staged.attachment = nil
        return
    end
    destroy_component(staged, "attachment")
end

local function apply_rotation(session, bone, rotation, attachment)
    local ok, applied, result = pcall(RestPose.apply, attachment or session.attachment, bone, rotation)
    if ok and applied then return true, result end
    warn(session, bone, ok and result or applied)
    return false, ok and result or "pose_update_failed"
end

local function enter_pose(session, attachment)
    if attachment.rotations and attachment.pose_scene == session.node.id and
        attachment.pose_revision == session.scene_revision then return end
    for bone in pairs(attachment.rotations or {}) do
        local ok, reason = RestPose.apply(attachment, bone, nil)
        assert(ok, reason)
    end
    attachment.rotations = {}
    attachment.pose_scene, attachment.pose_revision = session.node.id, session.scene_revision
    local authored = authored_rotations(session) or {}
    local names = {}
    for bone in pairs(authored) do names[#names+1] = bone end
    table.sort(names)
    for _, bone in ipairs(names) do
        local applied, name = apply_rotation(session, bone, authored[bone], attachment)
        if applied then attachment.rotations[name] = authored[bone] end
    end
end

-- Commit with the body tracks in one B1 update. A retained component keeps its
-- outgoing pose throughout preparation; a new component warms up while hidden.
function M.enter(session)
    if session.coverage_unavailable then return end
    local incoming = session.pending_attachment
    local attachment = incoming or session.attachment
    M.change_animation(session, attachment)
    if attachment.poseable then enter_pose(session, attachment) end
    Body.enter(session)
    local hidden = session.hide_attachment == true
    if incoming then
        local previous = session.attachment
        local was_hidden = previous.component.bHiddenInGame
        local committed, failure = pcall(function()
            incoming.component:SetHiddenInGame(hidden, true)
            previous.component:SetHiddenInGame(true, true)
        end)
        if not committed then
            pcall(incoming.component.SetHiddenInGame, incoming.component, true, true)
            pcall(previous.component.SetHiddenInGame, previous.component, was_hidden, true)
            error(failure, 0)
        end
        session.attachment, session.pending_attachment = incoming, previous
        destroy_component(session, "pending_attachment")
    else
        attachment.component:SetHiddenInGame(hidden, true)
    end
    session.outfit_visibility_hold = nil
end

function M.preview(session, include_hidden_edits)
    local attachment = session.attachment
    if not attachment or not attachment.poseable or
        session.pending_attachment or session.attachment_animation or authored_rotations(session) or
        not attachment.rotations or attachment.pose_scene ~= session.node.id or
        attachment.pose_revision ~= session.scene_revision or #attachment.pose.bones == 0 then return nil end
    local hidden = attachment.component.bHiddenInGame
    if hidden and (not include_hidden_edits or not next(attachment.rotations)) then return nil end
    return {mesh=session.node.attachment.mesh, bones=attachment.pose.bones, rotations=attachment.rotations,
        hidden=hidden and true or nil}
end

function M.preview_rotation(session, bone, rotation)
    if not M.preview(session) then return false, "preview_unavailable" end
    local ok, result = apply_rotation(session, bone, rotation)
    if ok then session.attachment.rotations[result] = rotation end
    return ok, result
end

function M.sample(session, position)
    if session.coverage_unavailable or not session.attachment_animation then return end
    local attachment = assert(session.attachment, "Animated attachment component is missing")
    assert(attachment.component:GetAnimationMode() == 1, "Attachment animation mode changed")
    -- No independent playback clock: use precisely the same wrapped time as both montages.
    -- Suppress notifies when seeking, especially when crossing the loop boundary.
    attachment.component:SetPosition(position, false)
    attachment.position = position
end

function M.restore(session)
    Body.restore(session)
    destroy_component(session, "pending_attachment")
    destroy_component(session, "attachment")
end

return M
