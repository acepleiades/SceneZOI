-- Client-side presentation for the participant picker.
local M = {}
local relationshipTable = "/Game/Data/String/Data/ST_Relationship.ST_Relationship"
local widgetTable = "/Game/Data/String/UI/ST_Widget.ST_Widget"
local tracks = {love = "romance", friendship = "friendship", business = "business", family = "family"}

local function nativeLabel(source, key)
    local value = tostring(UE.UKismetTextLibrary.TextFromStringTable(source, key))
    if value:find("%S") and value ~= "nil" and value ~= key and not value:find("MISSING STRING TABLE", 1, true) then
        return value
    end
end

-- B2 derives the tier from CurrentRelationshipId. Never infer a level from a
-- gauge percentage. Resolve each key once per open in the client's language,
-- including the culture-specific punctuation used for a neutral relationship.
function M.labels(rows)
    local cache = {}
    local function lookup(source, key)
        if cache[key] == nil then
            local ok, value = pcall(nativeLabel, source, key)
            cache[key] = ok and value or false
        end
        return cache[key] or nil
    end
    local function displayName(id)
        return lookup(relationshipTable, "Relationship_" .. id .. "_DisplayNameTextId")
    end
    for _, row in ipairs(rows) do
        for _, meter in ipairs(row.meters or {}) do
            local track, tier = tracks[meter.kind], math.tointeger(meter.tier)
            if track and tier and tier >= 1 and tier <= 7 then
                meter.label = displayName(track .. tier)
                -- Even a family summary can fall back to a level. Never
                -- deduplicate the labels of two independent gauges.
                if row.relationship == meter.label then row.relationship = nil end
            end
        end
        -- An independent role can share its wording with a level. A
        -- non-relative in the same household also has a roommate title.
        if row.role_id then
            local title = displayName(row.role_id)
            local roommate = row.household and lookup(widgetTable, "Widget_HouseMate_Text")
            if title and roommate and title ~= roommate then
                row.role_label, row.relationship = title, roommate
            else
                row.relationship = title or row.relationship
            end
            row.role_id = nil
        end
    end
end

-- The caller owns the per-open portrait queue. Each request does at most
-- one GPU readback, so never poll this on tick.
local side = 48
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local symbols = {}
for i = 0, 63 do symbols[i] = alphabet:sub(i + 1, i + 1) end

-- A 24-bit BMP with a 54-byte header and 48-pixel rows needs neither row
-- padding nor base64 padding. Encode each BGR triplet directly from FColor.
local function triplet(a, b, c)
    return symbols[a >> 2] .. symbols[((a & 3) << 4) | (b >> 4)]
        .. symbols[((b & 15) << 2) | (c >> 6)] .. symbols[c & 63]
end

local function bitmap(samples)
    local pixels = side * side
    if not samples or samples:Num() ~= pixels then return nil, "portrait_size" end
    local header = string.pack("<c2I4I4I4I4I4I4I2I2I4I4I4I4I4I4",
        "BM", 54 + pixels * 3, 0, 54, 40, side, side, 1, 24, 0, pixels * 3, 0, 0, 0, 0)
    local encoded = {"data:image/bmp;base64,"}
    for i = 1, #header, 3 do
        encoded[#encoded + 1] = triplet(header:byte(i, i + 2))
    end
    local first, varied
    for row = side - 1, 0, -1 do
        for x = 1, side do
            local color = samples:Get(row * side + x)
            local code = triplet(color.B, color.G, color.R)
            first = first or code
            varied = varied or code ~= first
            encoded[#encoded + 1] = code
        end
    end
    if not varied then return nil, "portrait_blank" end
    return table.concat(encoded)
end

local function component_portrait(actor)
    for _, part in ipairs(actor:K2_GetComponentsByClass(inzoi.UB1PortraitComponent:StaticClass())) do
        if part.Portrait then return part.Portrait end
    end
end

local function cached_portrait(actor)
    local managers = inzoi.UB1System.Get().ManagerMap
    local capture = managers:Find(inzoi.EB1ManagerType.SceneCapture)
    return capture and capture.PortraitCacheMap:Find(actor:GetEntityId())
end

local function render(lib, actor, target, texture)
    local canvas, _, context = lib.BeginDrawCanvasToRenderTarget(actor, target, nil, nil, nil)
    if not context then return nil, "portrait_context" end
    -- Always pair the draw, including if the texture vanished or a binding failed.
    local drawn = pcall(function()
        local zero = UE.FVector2D(0, 0)
        canvas:K2_DrawTexture(texture, zero, UE.FVector2D(side, side), zero, UE.FVector2D(1, 1),
            UE.FLinearColor(1, 1, 1, 1), UE.EBlendMode.BLEND_Translucent, 0, zero)
    end)
    lib.EndDrawCanvasToRenderTarget(actor, context)
    if not drawn then return nil, "portrait_draw" end
    local success, samples = lib.ReadRenderTarget(actor, target, nil, true)
    -- Some UnLua versions place out parameters before the native return value.
    if type(samples) == "boolean" then success, samples = samples, success end
    if not success then return nil, "portrait_read" end
    return bitmap(samples)
end

local function capture(actor)
    local ok, texture = pcall(component_portrait, actor)
    if not ok or not texture then texture = cached_portrait(actor) end
    if not texture or not texture:IsA(UE.UTexture:StaticClass()) then return nil, "portrait_missing" end
    local lib = UE.UKismetRenderingLibrary
    if not lib or not lib.CreateRenderTarget2D or not lib.ReleaseRenderTarget2D
        or not lib.BeginDrawCanvasToRenderTarget or not lib.EndDrawCanvasToRenderTarget
        or not lib.ReadRenderTarget or not string.pack then
        return nil, "portrait_unsupported"
    end
    local target = lib.CreateRenderTarget2D(actor, side, side, UE.ETextureRenderTargetFormat.RTF_RGBA8_SRGB,
        UE.FLinearColor(0.38, 0.43, 0.50, 1), false, false)
    if not target then return nil, "portrait_target" end
    local rendered, uri, reason = pcall(render, lib, actor, target, texture)
    lib.ReleaseRenderTarget2D(target)
    if not rendered then return nil, "portrait_render" end
    return uri, reason
end

function M.portrait(actor)
    local ok, uri, reason = pcall(capture, actor)
    if not ok then return nil, "portrait_unavailable" end
    return uri, reason
end

return M
