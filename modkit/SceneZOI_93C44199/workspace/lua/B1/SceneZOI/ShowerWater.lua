-- The leased booth supplies its own emitter and showerhead transform. Never
-- play a native wash interaction or stop effects owned by another system.
local M = {}
local function record(current, code, reason)
    require("SceneZOI.Diagnostics").record("shower_water", {
        session_id=current.token, furniture_id=current.furniture.id, code=code,
        reason=reason and tostring(reason) or nil, slot=current.water and current.water.slot,
        sound=current.water and current.water.sound,
        steam=current.water and current.water.steam ~= nil
    })
end

-- The furniture mist occupies roughly 100 x 110 cm, centered 95 cm along
-- its local Y axis. Center it on the booth floor, including rotated booths.
-- Use the system directly so the lease owns exactly one emitter, even when
-- changing clips or renewing the short-lived water streams.
local function start_steam(water)
    local class = assert(UE.UClass.Load("/Script/Niagara.NiagaraComponent"), "No Niagara component")
    local mist = assert(UE.UObject.Load("/Game/FX/FX_NS/NS_B_SaunaSmoke_002.NS_B_SaunaSmoke_002"), "No booth mist")
    local offset = UE.FTransform()
    offset.Translation = UE.FVector(0, -95, 0)
    offset.Scale3D = UE.FVector(1, 1, 1)
    local transform = UE.UKismetMathLibrary.ComposeTransforms(offset, water.actor:GetTransform())
    local fx = assert(water.actor:AddComponentByClass(class, true, UE.FTransform(), false))
    water.steam = fx
    fx:K2_SetWorldTransform(transform, false, nil, true)
    fx:SetAsset(mist, true)
    fx:Activate(true)
    water.steam_check, water.steam_paused = 1, false
end

local function stop_steam(water)
    local fx = water.steam
    if not fx then return end
    water.steam = nil
    pcall(function() fx:Deactivate() end)
    pcall(function() fx:K2_DestroyComponent(water.actor) end)
end

local function steam_failed(current, err)
    stop_steam(current.water)
    record(current, "steam_unavailable", err)
end

local function tick_steam(water, paused)
    if water.steam_paused ~= paused then
        water.steam:SetPaused(paused)
        water.steam_paused = paused
    end
    if not paused and water.steam_check <= 0 then
        water.steam_check = 1
        if not water.steam:IsActive() then water.steam:Activate(true) end
    end
end

local function showerhead(actor)
    local best, score, ambiguous
    for _, slot in ipairs(actor.RuntimeSlotInfos) do
        local data = slot.SlotComponentData
        if data.SlotType == inzoi.EB1SlotType.Fx and data.FxSlot.NiagaraFXObject then
            local meta = data.FxSlot
            local name = tostring(meta.NiagaraFXObject):lower()
            -- Prefer the full stream over the light spray. A custom booth may
            -- have a single differently named overhead effect. Ignore floor FX.
            local rank = name:find("water_shower_002",1,true) and 3
                or name:find("shower",1,true) and 2 or 1
            if slot.RelativeTransform.Translation.Z > 100 or rank > 1 then
                if not score or rank > score then
                    best, score, ambiguous = slot, rank, false
                elseif rank == score then
                    ambiguous = true
                end
            end
        end
    end
    if not best or ambiguous then return end
    for _, component in ipairs(actor:K2_GetComponentsByClass(UE.USceneComponent:StaticClass())) do
        if component:GetName() == best.ParentComponentName then
            local transform = UE.UKismetMathLibrary.ComposeTransforms(best.RelativeTransform, component:K2_GetComponentToWorld())
            return best.SlotName, best.SlotComponentData.FxSlot.NiagaraFXObject, transform
        end
    end
end

-- Stock streams expire after about 13 simulation seconds. Let the first
-- drops of the next stream fall before retiring the previous one. Reuse
-- both components even if a session runs for hours.
local function play(water)
    local index = 3 - water.index
    local fx = water.effects[index]
    if not fx then
        fx = assert(water.actor:AddComponentByClass(inzoi.UB1FXComponent:StaticClass(), true, UE.FTransform(), false))
        water.effects[index] = fx
        fx:K2_SetWorldTransform(water.transform, false, nil, true)
        fx:SetFXObject(water.class)
    end
    fx:PlayFXObject()
    water.index, water.elapsed = index, 0
end

-- A booth's animation normally triggers a MetaSound separately from the
-- spray. Keep one spatial source for the whole lease, across FX and node loops.
local function start_sound(water)
    local path = require("SceneZOI.NativeSofas").use_sound(water.actor)
    if not path then return end
    water.sound = path
    local asset = UE.UObject.Load(path)
    assert(asset and asset:IsA(UE.USoundBase:StaticClass()), "Invalid booth sound")
    local audio = require("SceneZOI.SoundNative")
    local voice = {check_in=0.5}
    water.voice = voice
    audio.create(voice, water.actor, {}, "sfx")
    audio.move(voice, water.transform.Translation)
    voice.component:SetSound(asset)
    voice.stopped = false
    voice.component:Play(0)
end

local function tick_sound(water, dt, paused)
    local voice = water.voice
    require("SceneZOI.SoundNative").pause(voice, paused)
    if paused then return end
    voice.check_in = voice.check_in - dt
    if voice.check_in > 0 then return end
    -- Some object sounds are finite. A looping source must never be restarted.
    voice.check_in = 0.25
    if not voice.component:IsPlaying() then
        voice.component:Play(0)
        voice.check_in = 1
    end
end

local function stop_sound(water)
    if not water.voice then return end
    local voice = water.voice
    water.voice = nil
    local ok = pcall(require("SceneZOI.SoundNative").destroy, voice)
    if not ok then pcall(function() voice.component:K2_DestroyComponent(water.actor) end) end
end

local function sound_failed(current, err)
    stop_sound(current.water)
    record(current, "sound_unavailable", err)
end

function M.stop(current)
    local water = current.water
    if not water then return end
    current.water = nil
    -- A booth can already have streamed out. Cleanup must never block release.
    stop_steam(water)
    stop_sound(water)
    for _, fx in ipairs(water.effects) do
        pcall(function() fx:StopFXObject() end)
        pcall(function() fx:K2_DestroyComponent(water.actor) end)
    end
    record(current, "stopped")
end

local function start(current)
    local actor = assert(require("SceneZOI.Furniture").actor(current.furniture.id))
    local slot, class, transform = showerhead(actor)
    if not slot then record(current, "no_showerhead"); return end
    current.water = {actor=actor, slot=slot, class=class, transform=transform, effects={}, index=2}
    play(current.water)
    local ok, err = pcall(start_sound, current.water)
    if not ok then sound_failed(current, err) end
    ok, err = pcall(start_steam, current.water)
    if not ok then steam_failed(current, err) end
    record(current, "started")
end

local function failed(current, err)
    M.stop(current)
    record(current, "unavailable", err)
end

function M.begin(current)
    if current.water or not current.furniture_ready or current.furniture.profile.kind ~= "shower.booth" then return end
    local ok, err = pcall(start, current)
    if not ok then failed(current, err) end
end

function M.tick(current, dt, scale)
    local water = current.water
    if water.voice then
        local ok, err = pcall(tick_sound, water, dt, scale == 0)
        if not ok then sound_failed(current, err) end
    end
    local seconds = dt * scale
    if water.steam then
        water.steam_check = water.steam_check - seconds
        if water.steam_check <= 0 or water.steam_paused ~= (scale == 0) then
            local ok, err = pcall(tick_steam, water, scale == 0)
            if not ok then steam_failed(current, err) end
        end
    end
    water.elapsed = water.elapsed + seconds
    if water.retiring and water.elapsed >= 0.6 then
        local ok, err = pcall(function() water.retiring:StopFXObject() end)
        if not ok then failed(current, err); return end
        water.retiring = nil
    end
    if water.elapsed >= 11.5 then
        water.retiring = water.effects[water.index]
        local ok, err = pcall(play, water)
        if not ok then failed(current, err) end
    end
end
return M
