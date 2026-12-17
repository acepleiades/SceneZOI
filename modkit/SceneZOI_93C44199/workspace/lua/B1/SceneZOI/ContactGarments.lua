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
    return style == 7 or tostring(style):lower():match("swimwear$") ~= nil
end

-- Look at category names, not a list of catalog items. IDs often contain
-- generic family names too. A generic dress is open below its waistband,
-- whereas a jumpsuit/legging covers each leg separately.
local function family(value)
    local key = tostring(value or ""):lower():gsub("[^a-z]", "")
    if key:find("swimsuit") or key:find("swimwear") or key:find("bikini")
       or key:find("rashguard") or key:find("wetsuit") or key:find("legging")
       or key:find("tights") or key:find("skintight") or key:find("compression")
       or key:find("leotard") or key:find("bodysuit") or key:find("underwear")
       or key:find("panties") or key == "bra" then return "thin" end
    if key:find("skirt") or key:find("dress") then return "skirt" end
    if key:find("pants") or key:find("trouser") or key:find("shorts")
       or key:find("slacks") or key:find("jumpsuit") or key:find("jeans") then return "pants" end
end

local function catalog(slot, id)
    local key = slot .. ":" .. id
    if CACHE[key] ~= nil then return CACHE[key] end
    local json = require("SceneZOI.Json")
    local ok, _, raw = inzoi.cli.execute("data.table_get alias=Garment" .. slot .. " row=" .. json.encode(id))
    if not ok then return nil end
    local row = json.decode(raw)
    local category = false
    for _, field in ipairs({"subCategories","subcategories","tags"}) do
        local values = row[field]
        if type(values) == "table" then
            for _, value in ipairs(values) do
                category = family(value) or category
                if category then break end
            end
        end
        if category then break end
    end
    local occasions = row.outfitCategoryTags
    if not category and type(occasions) == "table" and #occasions == 1 and swimStyle(occasions[1]) then
        category = "thin"
    end
    if count >= 256 then CACHE, count = {}, 0 end
    CACHE[key], count = category, count+1
    return category
end

local function classify(slot, garment, swim)
    if not STYLED[slot] then return "outer" end
    local id = tostring(get(garment, "GarmentId") or "")
    local mesh = tostring(get(garment, "MeshId") or "")
    local kind = family(mesh) or family(id)
    if not kind and id ~= "" and id ~= "None" and #id <= 128 then
        local ok, metadata = pcall(catalog, slot, id)
        if ok then kind = metadata end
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
            if kind ~= "thin" then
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
