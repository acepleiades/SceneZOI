-- Read once at entry and after resolved appearance events. Never retain a UE struct.
local M = {}
local FULL, FABRIC_CM = 0xffffffff, 1.5
-- EB1BodyRegion masks. LeftThighUpper..LeftToe and RightThighUpper..RightToe.
local LEGS = 0x3ffc0000
local OUTER = { Top=true, Bottom=true, Full=true, Jacket=true, Shoes=true, Scarf=true }
local STYLED = { Top=true, Bottom=true, Full=true }
local CACHE, count = {}, 0

local function get(object, field)
    if object == nil then return nil end
    local ok, value = pcall(function() return object[field] end)
    if ok then return value end
end

local function bits(n)
    return (math.tointeger(tonumber(n) or 0) or 0) & FULL
end

local function swimStyle(style)
    local name = tostring(style):lower()
    return name == "7" or name == "swimwear" or name:match("[.:]swimwear$") ~= nil
end

-- Use clothing categories, not a user's garment name or a whole outfit's
-- occasion. An everyday shirt can be layered over an actual swimsuit.
local SWIM = {swimsuit=true, swimwear=true, bikini=true, rashguard=true,
              wetsuit=true, swimtrunks=true, swimshorts=true}

-- Look at category names, not a list of catalog items. IDs often contain
-- generic family names too. A generic dress is open below its waistband,
-- whereas a jumpsuit/legging covers each leg separately.
local function family(value)
    local raw = tostring(value or ""):lower()
    local key = raw:gsub("[^a-z]", "")
    if raw:find("_swim%d") or key:find("swimsuit") or key:find("swimwear") or key:find("bikini")
       or key:find("rashguard") or key:find("wetsuit") or key:find("legging")
       or key:find("tights") or key:find("skintight") or key:find("compression")
       or key:find("leotard") or key:find("bodysuit") or key:find("underwear")
       or key:find("panties") or key == "bra" then return "thin" end
    if key:find("skirt") or key:find("dress") then return "skirt" end
    if key:find("pants") or key:find("trouser") or key:find("shorts")
       or key:find("slacks") or key:find("jumpsuit") or key:find("jeans") then return "pants" end
end

local function lookup(slot, id)
    local json = require("SceneZOI.Json")
    local ok, _, raw = inzoi.cli.execute("data.table_get alias=Garment" .. slot .. " row=" .. json.encode(id))
    if not ok then return nil end
    local row = json.decode(raw)
    local occasions = row.outfitCategoryTags or row.OutfitCategoryTags
    local category = type(occasions) == "table" and #occasions == 1 and swimStyle(occasions[1]) and "swimwear"
    for _, field in ipairs({"subCategories","subcategories","SubCategories","tags","Tags"}) do
        local values = row[field]
        if type(values) == "table" then
            for _, value in ipairs(values) do
                if SWIM[tostring(value):lower()] then category = "swimwear"; break end
                category = category or family(value) or false
            end
        end
        if category == "swimwear" then break end
    end
    return category
end

-- Body coverage can be evaluated every frame, including for a custom
-- garment without a catalog row. Cache misses as well as positive matches.
local function catalog(slot, id)
    local key = slot .. ":" .. id
    if CACHE[key] == nil then
        local ok, kind = pcall(lookup, slot, id)
        if count >= 256 then CACHE, count = {}, 0 end
        CACHE[key], count = ok and kind or false, count+1
    end
    return CACHE[key]
end

local function native_swim(value)
    local key = tostring(value or ""):lower() .. "_"
    return key:match("^[mw]_swim%d+_") or key:match("^[mw]_[a-z_]+_swim%d+_")
end

-- Full is also the native slot for men's swim trunks. Some of them
-- leave every BodyFlags bit clear even while visible.
local LOWER_SLOTS = {"Full", "Bottom", "InnerUnder"}
local lower_matches, lower_count = {}, 0
function M.swim_bottom(slot, id, mesh)
    if slot ~= "Full" and slot ~= "Bottom" and slot ~= "InnerUnder" then return false end
    id, mesh = tostring(id or ""), tostring(mesh or "")
    if (id == "" or id == "None") and (mesh == "" or mesh == "None") then return false end
    local key = slot .. ":" .. id .. ":" .. mesh
    if lower_matches[key] == nil then
        if lower_count >= 256 then lower_matches, lower_count = {}, 0 end
        lower_count = lower_count + 1
        lower_matches[key] = native_swim(id) ~= nil or native_swim(mesh) ~= nil or
            (id ~= "" and id ~= "None" and #id <= 128 and catalog(slot, id) == "swimwear")
    end
    return lower_matches[key]
end

function M.swim_bottom_worn(garments, except)
    for _, slot in ipairs(LOWER_SLOTS) do
        local item = garments[slot]
        if item and slot ~= except and M.swim_bottom(slot, item.GarmentId, item.MeshId) then return true end
    end
    return false
end

-- Table queries are B1-only. Send possible garment IDs, not a decision
-- about a slot. Task cleanup may reveal a different layer before B2 settles.
local SUIT_SLOTS = {Top=true, Bottom=true, Full=true, InnerTop=true, InnerUnder=true}
function M.swimwear(actor, slots)
    local setting = get(get(actor,"AppearanceComponent"),"AppearanceSetting")
    if not setting then return end
    local found, seen = {}, {}
    local function inspect(style)
        local garments = get(get(style,"Outfit"),"Garments")
        if not garments then return end
        for _, slot in ipairs(slots) do
            if SUIT_SLOTS[slot] then
                local garment = garments:Find(slot)
                local id = garment and tostring(garment.GarmentId or "")
                if id and id ~= "None" and id:match("%S") and not id:find("%c") and #id <= 128 and not seen[slot..":"..id] then
                    seen[slot..":"..id] = true
                    if catalog(slot, id) == "swimwear" then
                        local list = found[slot] or {}
                        if #list < 32 then list[#list+1] = id end
                        found[slot] = list
                    end
                end
            end
        end
    end
    inspect(setting.FinalStyle)
    if setting.Outfit then
        inspect(setting.Outfit.BaseStyle)
        for _, style in ipairs(setting.Outfit.ActiveStyleList or {}) do inspect(style) end
    end
    if next(found) then return found end
end

local function classify(slot, garment, swim)
    if not STYLED[slot] then return "outer" end
    local id = tostring(get(garment, "GarmentId") or "")
    local mesh = tostring(get(garment, "MeshId") or "")
    local kind = family(mesh) or family(id)
    if not kind and id ~= "" and id ~= "None" and #id <= 128 then
        kind = catalog(slot, id)
    end
    if kind then return kind end
    if swim then return "thin" end
    -- An unlabelled short bottom hiding just the very upper thighs could
    -- equally be shorts. Keep its actual section mask; never assume the
    -- whole lower body is covered just because the bottom slot is filled.
    return "outer"
end

function M.read(actor)
    local result = {body=0, layers=0, raw=0, available=false}
    local setting = get(get(actor,"AppearanceComponent"),"AppearanceSetting")
    local style = get(setting, "FinalStyle")
    local clothes = get(get(style, "Outfit"), "Garments")
    if not clothes then return result end
    local ok, garments = pcall(function()
        if type(clothes)=="table" and not clothes.ToTable then return clothes end
        return clothes:ToTable()
    end)
    if not ok or type(garments)~="table" then return result end
    local category = get(style,"StyleCategory")
    if not category or category == 0 or tostring(category) == "None" then
        category = get(get(setting, "Outfit"), "BaseStyleCategory")
    end
    local swim = swimStyle(category)
    result.available = true
    for key, garment in pairs(garments) do
        local slot = tostring(key)
        local mask = bits(get(garment,"BodyFlags"))
        result.raw = result.raw | mask
        -- Inner layers, tights, socks, gloves and accessories add no bulk.
        -- A second, thicker layer still wins through union of the remaining masks.
        if mask ~= 0 and OUTER[slot] then
            local kind = classify(slot, garment, swim)
            if kind ~= "thin" and kind ~= "swimwear" then
                local overlap = bits(get(garment,"CoveredFlags"))
                if kind == "skirt" then
                    mask = mask & ~LEGS
                    overlap = overlap & ~0x303fc000
                end
                result.body = result.body | mask
                result.layers = result.layers | overlap
            end
        end
    end
    return result
end

-- A palm straddling a seam needs half of its probes covered. Section bits
-- already include anatomical side. CoveredFlags are layer overlap diagnostics,
-- not surface evidence (even socks can acquire a waist overlap flag).
function M.margin(snapshot, sampleMasks, side, baseMM, clothingMM)
    local thick = snapshot and snapshot.body or 0
    local n, hits, mask = 0, 0, 0
    for _, value in ipairs(sampleMasks or {}) do
        local sample = bits(value)
        n, mask = n+1, mask | sample
        if (thick & sample) ~= 0 then hits = hits+1 end
    end
    local covered = n > 0 and hits*2 >= n
    local extra = covered and (clothingMM or FABRIC_CM*10) or 0
    return ((baseMM or 0) + extra) / 10, hits, mask
end

return M
