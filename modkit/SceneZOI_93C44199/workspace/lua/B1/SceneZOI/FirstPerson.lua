-- Scene-owned viewpoint. Only the camera actor receives a transform from look input.
local Protocol = require("SceneZOI.Protocol")
local Diagnostics = require("SceneZOI.Diagnostics")
local HeadTick = require("SceneZOI.HeadTick")
local Json = require("SceneZOI.Json")
local M = {}
local Settings = require("SceneZOI.Settings")
local Localization = require("SceneZOI.Localization")
local default_mouse_degrees_per_unit = 0.625
local eye_near_clip_cm = 1
local post_update_work = 5 -- ETickingGroup::TG_PostUpdateWork
local lease, pending_walls

local function key(name)
    local k = UE.FKey()
    k.KeyName = name
    return k
end

local function clamp(x, lo, hi)
    return math.min(hi, math.max(lo, x))
end

local function stick(value)
    if math.abs(value) < .18 then return 0 end
    return (value - (value > 0 and .18 or -.18)) / .82
end

local function pan(s, dt)
    local pc = s.controller
    local x, y = 0, 0
    if pc:IsInputKeyDown(s.right_mouse) then x,y = pc:GetInputMouseDelta() end
    local mouse_degrees_per_unit = default_mouse_degrees_per_unit * Settings.camera_sensitivity_multiplier()
    local seconds = math.min(dt, .1)
    s.yaw = clamp(s.yaw + x * mouse_degrees_per_unit + stick(pc:GetInputAnalogKeyState(s.stick_x))*120*seconds, -85, 85)
    s.pitch = clamp(s.pitch + y * mouse_degrees_per_unit + stick(pc:GetInputAnalogKeyState(s.stick_y))*100*seconds, -60, 70)
end

local function visible(mesh)
    return mesh and mesh.bVisible and not mesh.bHiddenInGame
end

local function eye_rig(mesh)
    return mesh:GetBoneIndex("FACIAL_C_FacialRoot") >= 0
        and mesh:GetBoneIndex("FACIAL_L_Eye") >= 0 and mesh:GetBoneIndex("FACIAL_R_Eye") >= 0
end

local function neck_rig(mesh)
    return mesh:GetBoneIndex("neck_01") >= 0 or mesh:GetBoneIndex("neck_02") >= 0
end

-- Resolve the viewer's current parts, including a replaced or renamed head.
-- We can only trust a slot if the component still belongs to this actor.
local function view_parts(actor)
    local meshes = actor:K2_GetComponentsByClass(UE.USkeletalMeshComponent:StaticClass())
    local appearance = actor.AppearanceComponent
    local slots = appearance and appearance.NamedComponents
    local mapped_head = slots and slots:Find("Head")
    local mapped_neck = slots and slots:Find("Neck")
    local body = actor.Mesh
    local head, preferred, separate, hair, beard
    for _, mesh in ipairs(meshes) do
        local name = mesh:GetName()
        if name == "Hair" then hair = mesh
        elseif name == "FaceHair" then beard = mesh
        elseif mesh ~= body then
            if name == "Head" then head = mesh end
            if mesh == mapped_head and visible(mesh) and mesh:GetSkeletalMeshAsset() and eye_rig(mesh) then
                preferred = mesh
            elseif (mesh == mapped_neck or name == "Neck") and visible(mesh)
                and mesh:GetSkeletalMeshAsset() and neck_rig(mesh) then
                separate = mesh
            end
        end
    end
    if preferred then head = preferred
    elseif not visible(head) or not head:GetSkeletalMeshAsset() then
        -- Facial hair can carry the same eye bones. Only accept a unique
        -- live face, never the torso, a hair component or an arbitrary rig.
        local merged = appearance and appearance.MergedHeadMesh
        local candidate
        for _, mesh in ipairs(meshes) do
            if mesh ~= body and mesh ~= hair and mesh ~= beard and mesh ~= separate and visible(mesh) then
                local asset = mesh:GetSkeletalMeshAsset()
                if asset and (asset == merged or mesh:GetMaterialIndex("shader_head_shader") >= 0) and eye_rig(mesh) then
                    if candidate then candidate = nil; break end
                    candidate = mesh
                end
            end
        end
        head = candidate or head
    end
    return head, hair, beard, separate
end

local function release_part(s, part)
    local known, valid = pcall(function() return UE.UKismetSystemLibrary.IsValid(part.mesh) end)
    if known and not valid then return end
    if part.excluded then s.controller.HiddenPrimitiveComponents:RemoveItem(part.mesh) end
    if part.enabled_shadow then part.mesh.bCastHiddenShadow = false end
    HeadTick.release(part)
end

-- Clothing rebuilds can replace meshes and reset HiddenInGame. Exclude the
-- live components from this view without changing the outfit's visibility.
local function exclude_part(s, name, mesh)
    local part = s.parts[name]
    if part and part.mesh ~= mesh then
        release_part(s, part)
        s.parts[name], part = nil, nil
    end
    if not mesh then return end
    if not part then
        part = {mesh=mesh}
        s.parts[name] = part
    end
    local hidden = s.controller.HiddenPrimitiveComponents
    if not hidden:Contains(mesh) then
        hidden:AddUnique(mesh)
        part.excluded = true
    end
    local showing = part.excluded and visible(mesh)
    if showing and not mesh.bCastHiddenShadow then
        mesh.bCastHiddenShadow = true
        part.enabled_shadow = true
    elseif not showing and part.enabled_shadow then
        mesh.bCastHiddenShadow = false
        part.enabled_shadow = false
    end
    return showing
end

-- inZOI mounts glasses, headphones and other accessories as separate
-- static meshes. A controller's exclusion of the parent doesn't hide them.
local head_slots = {Glasses=true, Earring=true, HairAccessory=true, Piercing=true, Mask=true}

local function head_socket(socket)
    local name = tostring(socket):lower()
    return name == "head" or name == "soc_head_top" or name == "glasses" or name == "soc_m_glasses"
        or name == "facialroot" or name == "noseupper" or name == "nostril" or name == "liplower"
        or name:match("^soc_facial_") or name:match("^facial_")
        or name:match("^[lr]_ear%d+$") or name:match("^[lr]_foreheadout$")
end

local function exclude_worn(s, mesh, merged)
    if not mesh or not mesh:IsValid() or mesh:GetOwner() ~= s.actor or mesh == s.actor.Mesh then return end
    local name = mesh:GetName()
    -- Never remove a combined outfit just to hide its hat.
    if name == "Garment" or (merged and mesh:IsA(UE.USkeletalMeshComponent:StaticClass())
        and mesh:GetSkeletalMeshAsset() == merged) then return end
    local key = "wear:" .. name
    exclude_part(s, key, mesh)
    s.parts[key].worn = true
end

local function exclude_accessory(s, group, head_slot)
    local entries = group.SocketMeshComponents
    for i = 1, entries:Num() do
        local entry = entries:Get(i)
        -- A printed accessory can attach different pieces to the head and hands.
        if head_slot or head_socket(entry.SocketName) then exclude_worn(s, entry.MeshComponent) end
    end
end

local function headwear_for_view(s)
    local appearance = s.actor.AppearanceComponent
    if appearance then
        local accessories = appearance.AccessoryComponents
        if accessories then
            for slot, group in pairs(accessories:ToTable()) do
                exclude_accessory(s, group, head_slots[slot])
            end
        end
        local prints = appearance.PrintedAccessoryComponents
        if prints then
            for i = 1, prints:Num() do exclude_accessory(s, prints:Get(i)) end
        end
        local garments = appearance.GarmentMeshComponents
        local hat = garments and garments:Find(inzoi.EB1GarmentType.Hat)
        if hat then
            local pieces = hat.MeshComponents
            for i = 1, pieces:Num() do
                exclude_worn(s, pieces:Get(i), appearance.MergedGarmentMesh)
            end
        end
    end
    for key, part in pairs(s.parts) do
        if part.worn == false then
            release_part(s, part)
            s.parts[key] = nil
        elseif part.worn then
            part.worn = false
        end
    end
end

local function head_for_view(s)
    local head, hair, beard, separate = view_parts(s.actor)
    exclude_part(s, "Hair", hair)
    exclude_part(s, "FaceHair", beard)
    local showing = exclude_part(s, "Head", head)
    headwear_for_view(s)
    if head then HeadTick.hold(s.parts.Head, head) end
    -- Only a neck hidden along with the face needs a display copy.
    return head, showing and not separate
end

-- Keep the viewer's own collar by collapsing the skull on a display copy.
-- The original supplies the animated eye sockets and the full head shadow.
local function make_neck(s)
    local neck = assert(s.camera:AddComponentByClass(UE.UPoseableMeshComponent:StaticClass(), true, UE.FTransform(), false))
    neck:SetHiddenInGame(true, false)
    neck:SetCollisionEnabled(0)
    neck:SetGenerateOverlapEvents(false)
    neck:SetCastShadow(false)
    neck:SetTickableWhenPaused(true)
    -- The default component tick can consume the previous pose before B1
    -- writes this frame's bones. Evaluate after the character and B1.
    neck:SetTickGroup(post_update_work)
    neck.bUseAttachParentBound = true
    return neck
end

local function attach_neck(neck, head)
    assert(neck:K2_AttachToComponent(head, "None", 0, 0, 0, false))
    neck:K2_SetRelativeTransform(UE.FTransform(), false, nil, true)
end

local function dress_neck(neck, head)
    for slot = 0, head:GetNumMaterials() - 1 do neck:SetMaterial(slot, head:GetMaterial(slot)) end
end

local function copy_neck(s, neck, head)
    neck:CopyPoseFromSkeletalComponent(head)
    neck:SetBoneScaleByName("Head", s.zero_scale, 1) -- component space
    -- A poseable mesh can stop accepting writes while still ticking and
    -- displaying its last pose. Check the write, never motion or loop time.
    return neck:GetBoneScaleByName("Head", 1).X == 0
end

local function update_neck(s, head, draw_neck)
    local neck = s.neck
    local asset = head and head:GetSkeletalMeshAsset()
    local rebound = head ~= s.head or asset ~= s.neck_asset
    if rebound then
        if head then attach_neck(neck, head) end
        -- Poseable meshes can retain the old RequiredBones when two
        -- different assets have the same bone count. Break that binding.
        if s.neck_asset and asset and asset ~= s.neck_asset then
            neck:SetSkinnedAssetAndUpdate(nil, true)
        end
        s.head, s.neck_asset = head, asset
        s.eye_rig = asset and eye_rig(head)
        s.neck_supported = s.eye_rig and head:GetBoneIndex("Head") >= 0 and neck_rig(head)
        neck:SetSkinnedAssetAndUpdate(s.neck_supported and asset or nil, true)
    end
    local hide_neck = not (s.neck_supported and draw_neck)
    if s.next_neck and (rebound or hide_neck) then
        s.next_neck:K2_DestroyComponent(s.camera)
        s.next_neck = nil
    end
    if neck.bHiddenInGame ~= hide_neck then neck:SetHiddenInGame(hide_neck, false) end
    if not hide_neck then
        local skin = head:GetMaterial(0)
        if rebound or skin ~= s.neck_skin or not s.neck_drawn then
            dress_neck(neck, head)
            if s.next_neck then dress_neck(s.next_neck, head) end
            s.neck_skin = skin
        end
        local pending = s.next_neck
        if pending then
            -- Socket transforms reflect the evaluated pose. Keep the last
            -- collar visible until the replacement has actually hidden its skull.
            if copy_neck(s, pending, head) and pending:GetSocketTransform("Head", 2).Scale3D.X == 0 then
                pending:SetHiddenInGame(false, false)
                neck:K2_DestroyComponent(s.camera)
                s.neck, s.next_neck = pending, nil
                Diagnostics.record("first_person_neck_recovered", {session_id=s.session.token, viewer_id=s.id})
            end
        elseif not copy_neck(s, neck, head) then
            pending = make_neck(s)
            attach_neck(pending, head)
            pending:SetSkinnedAssetAndUpdate(asset, true)
            dress_neck(pending, head)
            copy_neck(s, pending, head)
            s.next_neck = pending
        end
    end
    s.neck_drawn = not hide_neck
end

local function position(s)
    update_neck(s, head_for_view(s))
    if not s.eye_rig then return false end -- Hold the view while a replacement head loads.
    local l = s.head:GetSocketLocation("FACIAL_L_Eye")
    local r = s.head:GetSocketLocation("FACIAL_R_Eye")
    local eyes = UE.FVector((l.X+r.X)*.5, (l.Y+r.Y)*.5, (l.Z+r.Z)*.5)
    -- On the native facial rig +Z faces forward and -Y points up. The facial root
    -- follows the authored head pose, including roll, independently of animated eyeballs.
    local compose = UE.UKismetMathLibrary.ComposeRotators
    local face = compose(s.face_axes, s.head:GetSocketRotation("FACIAL_C_FacialRoot"))
    local rotation = compose(UE.FRotator(s.pitch, s.yaw, 0), face)
    s.camera:K2_SetActorLocationAndRotation(eyes, rotation, false, nil, true)
    return true
end

-- The HUD has a fourth, indoor cutaway state that the numeric wall setting
-- alone reports as view_outer. Capture the actual HUD selection on entry.
local function wall_button()
    local ok, msg, data = inzoi.cli.execute("ui.find window=Hud role=button name=BW_Button_Wall limit=8")
    if not ok then return end
    for _, row in ipairs(Json.decode(data or msg) or {}) do
        local prefix, value = (row.ref or ""):match("^(.-/WBP_TopMenu/BW_Button_Wall)([0124])$")
        if prefix then return prefix, value end
    end
end

local wall_modes = {["0"]="view_all", ["1"]="view_outer", ["2"]="hide_all"}
local function restore_walls()
    local saved = pending_walls
    if not saved then return end
    local hud, current = wall_button()
    if not hud then return end
    pending_walls = nil
    -- A replacement HUD belongs to a different game environment. A player
    -- who picked another wall setting during the scene owns that choice.
    if hud ~= saved.hud or current ~= "0" then return end
    local mode = wall_modes[saved.value] or "hide_all"
    if not inzoi.cli.execute("building.set_wall_view mode=" .. mode) then return end
    if saved.value == "4" then
        -- The native button advances from lowered walls to indoor cutaway.
        -- Invoke that exact HUD button without moving the cursor or taking focus.
        local after, value = wall_button()
        if after == hud and value == "2" then
            inzoi.cli.execute("ui.click force=true ref=" .. hud .. "2")
        end
    end
end

local function show_interior(s)
    restore_walls()
    local hud, value = wall_button()
    if value and value ~= "0" and inzoi.cli.execute("building.set_wall_view mode=view_all") then
        s.walls = {hud=hud, value=value}
    end
end

local function restore_view(s, switched)
    local types = inzoi.EB1CameraModeType
    local pc = s.controller
    -- Leave a newly selected native view alone. We own only our view target.
    if not s.camera or pc:GetViewTarget() ~= s.camera then return end
    local previous_target = s.previous_target
    if switched and s.previous == types.ShoulderView then previous_target = pc:GetB1Character() end
    if not previous_target then return end
    pc:SetViewTargetWithBlend(previous_target, 0, 0, 0, false)
    if s.previous == types.QuarterView and s.top then
        s.top:K2_SetActorTransform(s.top_transform, false, nil, true)
        for _, pivot in ipairs(s.pivots) do
            pivot.component:K2_SetRelativeTransform(pivot.transform, false, nil, true)
        end
    end
    pc:SetControlRotation(s.control_rotation)
end

local function cleanup(fn)
    local ok, err = pcall(fn)
    if not ok then print("[SceneZOI] First-person cleanup: " .. tostring(err)) end
end

function M.leave(current, switched)
    if not lease or lease.session ~= current then return end
    local s = lease
    lease = nil
    for _, part in pairs(s.parts) do
        cleanup(function() release_part(s, part) end)
    end
    if s.walls then
        pending_walls = s.walls
        cleanup(restore_walls)
    end
    cleanup(function() restore_view(s, switched) end)
    if s.block then cleanup(function() s.controller:SetIgnoreLookInput(false) end) end
    if s.camera then cleanup(function() s.camera:K2_DestroyActor() end) end
end

function M.active(current)
    return lease ~= nil and lease.session == current
end

local function bind_camera(s)
    local pc = s.controller
    local t = UE.FTransform()
    local spawn = UE.UGameplayStatics
    s.camera = assert(spawn.BeginDeferredActorSpawnFromClass(s.actor, UE.ACineCameraActor:StaticClass(), t, 1, nil))
    spawn.FinishSpawningActor(s.camera, t)
    s.neck, s.zero_scale = make_neck(s), UE.FVector(0, 0, 0)
    local component = s.camera:GetCineCameraComponent()
    -- Keep the original eye camera's framing without cinematic lens effects.
    local filmback = component.Filmback
    filmback.SensorWidth, filmback.SensorHeight = 36, 20.25
    component:SetFilmback(filmback)
    component:SetFieldOfView(90)
    component.bConstrainAspectRatio = false
    component.PostProcessBlendWeight = 0
    component.bOverride_CustomNearClippingPlane = true
    component:SetCustomNearClippingPlane(eye_near_clip_cm)
    assert(position(s), "Missing animated face or eye sockets")
    pc:SetIgnoreLookInput(true)
    s.block = true
    pc:SetViewTargetWithBlend(s.camera, 0, 0, 0, false)
    show_interior(s)
end

function M.update_eyes(dt, allow_input)
    local s = lease
    if not s then return end
    if tostring(s.controller:GetCharacterEntityId().Value) ~= s.id then
        M.leave(s.session, true)
        return
    end
    local target = s.controller:GetViewTarget()
    if target ~= s.camera then
        Diagnostics.record("first_person_view_changed", {session_id=s.session.token, viewer_id=s.id,
            mode=s.manager:GetCurrentCameraModeType(), target=target and target:GetName() or "none"})
        M.leave(s.session)
        return
    end
    if allow_input then pan(s, dt) end
    position(s)
end

function M.focus(current, id)
    if pending_walls then cleanup(restore_walls) end
    if lease and (lease.session ~= current or lease.id ~= id) then M.leave(lease.session, true) end
    if current then current.camera_viewer = id end
end

local function enter(current, id, actor)
    local pc = UE.UGameplayStatics.GetPlayerController(actor, 0)
    local manager = UE.UGameplayStatics.GetPlayerCameraManager(actor, 0)
    local previous = manager:GetCurrentCameraModeType()
    local types = inzoi.EB1CameraModeType
    if previous ~= types.QuarterView and previous ~= types.ShoulderView then return end
    local s = {session=current, id=id, actor=actor, controller=pc, manager=manager, previous=previous,
        control_rotation=pc:GetControlRotation(), parts={}, pitch=0, yaw=0,
        right_mouse=key("RightMouseButton"), stick_x=key("Gamepad_RightX"), stick_y=key("Gamepad_RightY"),
        face_axes=UE.FRotator(90,0,-90)}
    local target = pc:GetViewTarget()
    if not target then return end
    s.previous_target = target
    if previous == types.QuarterView and target and target:GetClass():GetName() == "B1TopViewPawn" then
        s.top, s.top_transform, s.pivots = target, target:GetTransform(), {}
        for _, part in ipairs(target:K2_GetComponentsByClass(UE.USceneComponent:StaticClass())) do
            local name = part:GetName()
            if name == "POVPivotSceneComponent" or name == "POVSceneComponent" then
                s.pivots[#s.pivots+1] = {component=part, transform=part:GetRelativeTransform()}
            end
        end
    end
    lease = s
    -- Switching into the native drone changes the game's input routing. A
    -- standalone view target can follow the eyes without taking over that mode.
    bind_camera(s)
    Diagnostics.record("first_person_started", {session_id=current.token, viewer_id=id})
    pcall(Localization.toast, "Right-click and drag to look around.")
end

function M.request(current, packet, viewer, actor, interactive)
    local f = Protocol.unpack(packet)
    if not f or f[1] ~= current.token or f[2] ~= viewer or not actor then return end
    local serial = tonumber(f[3])
    if not serial or serial <= (current.camera_ack or 0) or (f[4] ~= "on" and f[4] ~= "off") then return end
    current.camera_ack = serial
    if not interactive or current.stopping or current.preparing then return end
    if f[4] == "off" then M.leave(current); return end
    if M.active(current) then return end
    local ok, err = pcall(enter, current, viewer, actor)
    if not ok then
        print("[SceneZOI] First-person entry: " .. tostring(err))
        M.leave(current)
    end
end

return M
