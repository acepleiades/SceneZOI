-- Scene-owned viewpoint. Only the camera actor receives a transform from look input.
local Protocol = require("SceneZOI.Protocol")
local Diagnostics = require("SceneZOI.Diagnostics")
local Json = require("SceneZOI.Json")
local M = {}
local Settings = require("SceneZOI.Settings")
local Localization = require("SceneZOI.Localization")
local default_mouse_degrees_per_unit = 0.625
local eye_near_clip_cm = 1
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

local head_parts = {Head=true, Hair=true, FaceHair=true}

local function release_part(s, part)
    local known, valid = pcall(function() return UE.UKismetSystemLibrary.IsValid(part.mesh) end)
    if known and not valid then return end
    if part.excluded then s.controller.HiddenPrimitiveComponents:RemoveItem(part.mesh) end
    if part.enabled_shadow then part.mesh.bCastHiddenShadow = false end
end

-- Clothing rebuilds can replace meshes and reset HiddenInGame. Exclude the
-- live components from this view without changing the outfit's visibility.
local function head_for_view(s)
    local head, draw_neck
    local hidden = s.controller.HiddenPrimitiveComponents
    for _, mesh in ipairs(s.actor:K2_GetComponentsByClass(UE.USkeletalMeshComponent:StaticClass())) do
        local name = mesh:GetName()
        if head_parts[name] then
            local part = s.parts[name]
            if not part or part.mesh ~= mesh then
                if part then release_part(s, part) end
                part = {mesh=mesh}
                s.parts[name] = part
            end
            part.present = true
            if not hidden:Contains(mesh) then
                hidden:AddUnique(mesh)
                part.excluded = true
            end
            local showing = part.excluded and mesh.bVisible and not mesh.bHiddenInGame
            if showing and not mesh.bCastHiddenShadow then
                mesh.bCastHiddenShadow = true
                part.enabled_shadow = true
            elseif not showing and part.enabled_shadow then
                mesh.bCastHiddenShadow = false
                part.enabled_shadow = false
            end
            if name == "Head" then head, draw_neck = mesh, showing end
        end
    end
    for name, part in pairs(s.parts) do
        if not part.present then
            release_part(s, part)
            s.parts[name] = nil
        end
        part.present = nil
    end
    return head, draw_neck
end

-- The native head mesh extends down over the collarbones. Keep that skin in
-- the eye view by collapsing the skull on a camera-owned display copy. The
-- original still supplies animated eye sockets and the complete head shadow.
local function update_neck(s, head, draw_neck)
    local neck = s.neck
    local asset = head and head:GetSkeletalMeshAsset()
    local rebound = head ~= s.head or asset ~= s.neck_asset
    if rebound then
        if head and head ~= s.head then
            assert(neck:K2_AttachToComponent(head, "None", 0, 0, 0, false))
            neck:K2_SetRelativeTransform(UE.FTransform(), false, nil, true)
        end
        s.head, s.neck_asset = head, asset
        s.eye_rig = asset and head:GetBoneIndex("FACIAL_C_FacialRoot") >= 0
            and head:GetBoneIndex("FACIAL_L_Eye") >= 0 and head:GetBoneIndex("FACIAL_R_Eye") >= 0
        s.neck_supported = s.eye_rig and head:GetBoneIndex("Head") >= 0
        neck:SetSkinnedAssetAndUpdate(s.neck_supported and asset or nil, true)
    end
    local hide_neck = not (s.neck_supported and draw_neck)
    if neck.bHiddenInGame ~= hide_neck then neck:SetHiddenInGame(hide_neck, false) end
    if not hide_neck then
        local skin = head:GetMaterial(0)
        if rebound or skin ~= s.neck_skin or not s.neck_drawn then
            for slot = 0, head:GetNumMaterials() - 1 do neck:SetMaterial(slot, head:GetMaterial(slot)) end
            s.neck_skin = skin
        end
        neck:CopyPoseFromSkeletalComponent(head)
        neck:SetBoneScaleByName("Head", s.zero_scale, 1) -- component space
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
    local neck = assert(s.camera:AddComponentByClass(UE.UPoseableMeshComponent:StaticClass(), true, UE.FTransform(), false))
    s.neck, s.zero_scale = neck, UE.FVector(0, 0, 0)
    neck:SetCollisionEnabled(0)
    neck:SetGenerateOverlapEvents(false)
    neck:SetCastShadow(false)
    neck:SetTickableWhenPaused(true)
    neck.bUseAttachParentBound = true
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
