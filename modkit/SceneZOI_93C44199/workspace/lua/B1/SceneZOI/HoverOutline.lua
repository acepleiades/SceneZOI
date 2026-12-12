-- Change only the two visuals; native hit testing and click menus stay active.
local M = {}
local parent_path = "/Game/Sample/Materials/M_OutlinePostProcess.M_OutlinePostProcess"
local owner, volume_class, outline_parent, last_error
local widths = {}
local elapsed = 0
local hidden_name, previous_opacity

local function restore_name()
    if hidden_name and hidden_name:IsValid() and hidden_name:GetRenderOpacity() == 0 then
        hidden_name:SetRenderOpacity(previous_opacity)
    end
    hidden_name, previous_opacity = nil, nil
end

local function suppress_name()
    local system = inzoi.UB1System.Get()
    local ui = system and system.ManagerMap:Find(inzoi.EB1ManagerType.UI)
    local window = ui and ui.CachedWindowMap:Find(inzoi.EB1UIType.CursorActorInfo)
    local name = window and window:IsValid() and window.BW_Text_Name
    if name ~= hidden_name then restore_name() end
    if name and name:IsValid() then
        local opacity = name:GetRenderOpacity()
        if opacity ~= 0 then
            name:SetRenderOpacity(0)
            hidden_name, previous_opacity = name, opacity
        end
    end
end

local function report(err)
    local message = tostring(err)
    if message ~= last_error then print("[SceneZOI] Hover outline: " .. message) end
    last_error = message
end

local function restore(seen)
    for material, width in pairs(widths) do
        if not seen or not seen[material] then
            local ok, err = pcall(function()
                if material:IsValid() and material:K2_GetScalarParameterValue("Thickness") == 0 then
                    material:SetScalarParameterValue("Thickness", width)
                end
            end)
            if ok then widths[material] = nil else report(err) end
        end
    end
end

local function suppress(context)
    volume_class = volume_class or assert(UE.UClass.Load("/Script/Engine.PostProcessVolume"))
    outline_parent = outline_parent or assert(UE.UObject.Load(parent_path))
    local seen = {}
    for _, volume in ipairs(UE.UGameplayStatics.GetAllActorsOfClass(context, volume_class)) do
        for _, blend in ipairs(volume.Settings.WeightedBlendables.Array) do
            local material = blend.Object
            if material and material:IsA(UE.UMaterialInstanceDynamic:StaticClass()) and material.Parent == outline_parent then
                seen[material] = true
                if widths[material] == nil then
                    local width = material:K2_GetScalarParameterValue("Thickness")
                    if width ~= 0 then
                        material:SetScalarParameterValue("Thickness", 0)
                        widths[material] = width
                    end
                end
            end
        end
    end
    restore(seen)
end

function M.focus(session, context, dt)
    if not session or session.stopping then
        owner = nil
        restore()
        if hidden_name then
            local ok, err = pcall(restore_name)
            if not ok then report(err) end
        end
        return
    end
    -- The game may first create or replace the cursor widget after scene entry.
    local name_ok, name_err = pcall(suppress_name)
    if not name_ok then report(name_err) end
    elapsed = elapsed + dt
    if owner == session and elapsed < 2 then return end
    owner, elapsed = session, 0
    -- Streaming can replace the native volume or material during a session.
    local ok, err = pcall(suppress, context)
    if not ok then report(err) elseif name_ok then last_error = nil end
end

function M.leave(session)
    if not session or owner == session then M.focus(nil) end
end

return M
