-- Read the current viewer's selection once. No group or interaction state is touched.
local Json = require("SceneZOI.Json")
local Protocol = require("SceneZOI.Protocol")
local Relationship = require("SceneZOI.Relationship")
local M = {}

local function optional(read)
    local ok, value = pcall(read)
    if ok then return value end
end

local function text(value)
    if type(value) == "string" and value:find("%S") and value:lower() ~= "none" then return value end
end

local function portrait(url)
    -- The picker may transport a short game resource URL, never the image
    -- bytes, a local file path or an address that would issue a web request.
    if type(url) == "string" and #url <= 512 and url:match("^coui://inzoi/[%w_./%-]+$")
        and not url:find("..", 1, true) then return url end
end

-- These B2 summaries cover different populations. They can add a caption or a
-- cached portrait, never a new candidate or any fields from a private profile.
local function decorate(byId, viewer, command, field)
    local ok, _, raw = inzoi.cli.execute(command)
    if not ok or not raw then return end
    for _, info in ipairs(Json.decode(raw)[field] or {}) do
        local row = byId[tostring(info.entity_id)]
        if row then
            if field == "members" then row.household = true end
            -- A visitor/contact summary may just name the strongest meter.
            -- Only household and family records supply kinship or roommate titles.
            if row.id ~= viewer and (field == "members" or row.family) then
                row.relationship = row.relationship or text(info.relationship_label)
            end
            row.portrait_url = row.portrait_url or portrait(info.portrait_url)
        end
    end
end

local function meter(row, component, target, stat, kind)
    local data = optional(function() return component:FindRelationshipStatData(target, stat) end)
    local value = data and data.Value
    if type(value) ~= "number" or not (math.abs(value) < math.huge) then return end
    local track = tostring(data.CurrentRelationshipId):lower()
    local tier = tonumber(track:match("^" .. stat:lower() .. "([1-7])$"))
    -- Native signed range is -100..100. Keep neutral bars on cards without
    -- making every acquaintance appear on every relationship tab.
    row.meters[#row.meters + 1] = {kind = kind, tier = tier, value = math.max(-1, math.min(1, value / 100))}
    local active = (tier and tier ~= 4) or (not tier and value ~= 0)
    if kind ~= "family" and active then
        row.categories[#row.categories + 1] = kind
    end
end

local function describe(row, owner, component, target, spouse)
    local data = component:FindRelationshipData(target)
    local family = row.id == spouse or (data and data.bIsFamilyRelationship)
    if family then
        row.family = true
        row.categories[#row.categories + 1] = "family"
    end
    if not data then return end
    -- The first track changes to Family for spouses and relatives.
    if family then
        meter(row, component, target, "Family", "family")
    elseif Relationship.isLovable(owner, target) then
        meter(row, component, target, "Romance", "love")
    end
    meter(row, component, target, "Friendship", "friendship")
    meter(row, component, target, "Business", "business")

    -- A named relationship can share its translation with a stat tier.
    -- Keep the native identity even when the corresponding bar is hidden.
    if not family then
        for _, role in ipairs(data.RelationshipInfoList or {}) do
            if tostring(role.Category):lower() == "independent" then
                row.role_id = text(tostring(role.Id or ""))
                if row.role_id then break end
            end
        end
    end
end

local function household(character)
    local id = Protocol.id(character:GetHouseholdEntityId())
    if id:match("^[1-9]%d*$") then return id end
end

local function order(viewer)
    return function(a, b)
        if a.id == b.id then return false end
        if a.id == viewer or b.id == viewer then return a.id == viewer end
        if a.household ~= b.household then return a.household end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end
end

---Only Debug Start requests discovery. Explicit add-on lists preserve their
---order and never implicitly add the viewer. Return data only.
---@param owner FB2Character
---@param candidateIds string[]|nil
---@param step integer|nil Basic radius for debug discovery or an opted-in roster
---@return table[]
function M.collect(owner, candidateIds, step)
    local result = Json.array()
    if candidateIds and #candidateIds == 0 then return result end
    local manager = assert(inzoi.getB2Manager("FB2EntityManager"))
    local viewer = Protocol.id(owner:GetEntityId())
    local home = optional(function() return household(owner) end)
    local component = optional(function() return owner:GetComponent(inzoi.EB2ComponentType.Relationship) end)
    local spouse = optional(function()
        local partner = owner:GetComponent(inzoi.EB2ComponentType.Bio):GetSpouseCharacter()
        return partner and Protocol.id(partner:GetEntityId())
    end)
    local status
    if not candidateIds then
        status = require("SceneZOIStarter.DebugRoster").scope(owner, manager, assert(step))
    elseif step then
        status = require("SceneZOIStarter.DebugRoster").proximity(owner, manager, step)
    end
    local byId = {}
    local function add(nativeId, current)
        local id = Protocol.id(nativeId)
        if byId[id] then return end
        local person = current or (id == viewer and owner or manager:FindCharacter(nativeId))
        if not person or not person:IsSpawned() then return end
        local state
        if status then
            state = status(person)
            if not state then return end
        end
        local first = optional(function() return text(person:GetFirstName()) end)
        local last = optional(function() return text(person:GetLastName()) end)
        local name = first and last and (first .. " " .. last) or first or last or id
        local same = home ~= nil and home == optional(function() return household(person) end)
        local row = {id = id, name = name, household = same, categories = Json.array(), meters = Json.array()}
        if state == "ghost" then row.ghost = true end
        byId[id], result[#result + 1] = row, row
        if component and id ~= viewer then pcall(describe, row, owner, component, nativeId, spouse) end
    end
    if candidateIds then
        for _, id in ipairs(candidateIds) do
            local entity = inzoi.FB1EntityId()
            entity.Value = assert(math.tointeger(id))
            add(entity)
        end
    else
        add(owner:GetEntityId())
        for _, current in pairs(manager:GetAllEntities(inzoi.EB2EntityType.Character)) do
            add(current:GetEntityId(), current)
        end
    end
    if #result == 0 then return result end
    pcall(decorate, byId, viewer, "household.get_members", "members")
    pcall(decorate, byId, viewer, "site.get_visitors", "visitors")
    pcall(decorate, byId, viewer, "contacts.get_all", "contacts")
    for _, row in ipairs(result) do
        row.family = nil
        if row.household then row.categories[#row.categories + 1] = "household" end
    end
    if not candidateIds then table.sort(result, order(viewer)) end
    return result
end

return M
