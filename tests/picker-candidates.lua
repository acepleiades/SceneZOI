package.path = "modkit/SceneZOI_93C44199/workspace/lua/B2/?.lua;" .. package.path
local Json = require("SceneZOI.Json")
local Picker = require("SceneZOIStarter.PickerCandidates")
local people, read, scans, calls = {}, {}, 0, {}
local function person(id, first, householdId, spawned)
    local p = {}
    function p:GetEntityId() return {Value = id} end
    function p:GetHouseholdEntityId() return {Value = householdId} end
    function p:GetFirstName() return first end
    function p:GetLastName() return "Test" end
    function p:IsSpawned() return spawned end
    people[id] = p
    return p
end
local viewer = person(11, "Viewer", 101, true)
local visitor = person(12, "Visiting", 102, true)
local partner = person(13, "Spouse", 101, true)
local unknown = person(14, "Visiting", 103, true)
local offsite = person(15, "Away", 101, false)
local ghost = person(16, "Ghost", 101, true)

person(17, "Relative", 102, true)

local social = {}
local roles = {[12] = {{Id = "romance7", Category = "conditional"}}}
function social:FindRelationshipData(target)
    read[target.Value] = true
    if target.Value ~= 14 then
        return {bIsFamilyRelationship = target.Value == 17, RelationshipInfoList = roles[target.Value]}
    end
end
function social:FindRelationshipStatData(target, stat)
    if (target.Value == 13 or target.Value == 17) and stat == "Family" then return {Value = 60, CurrentRelationshipId = "family6"} end
    if stat == "Romance" then return {Value = 91, CurrentRelationshipId = "Romance7"} end
    if stat == "Friendship" then return {Value = -52, CurrentRelationshipId = "friendship2"} end
    if stat == "Business" then return {Value = 0, CurrentRelationshipId = "business4"} end
end
function viewer:GetComponent(kind)
    if kind == "Bio" then return {GetSpouseCharacter = function() return partner end} end
    if kind == "Relationship" then return social end
end
local manager = {}
function manager:GetAllEntities(kind)
    assert(kind == "Character")
    scans = scans + 1
    return {visitor, offsite, ghost, partner, unknown, viewer, visitor}
end
function manager:FindCharacter(target) return people[target.Value] end
local snapshots = {
    ["household.get_members"] = {members = {{entity_id = 13, relationship_label = "Spouse", job_name = "private"}}},
    ["site.get_visitors"] = {visitors = {{entity_id = 12, relationship_label = "True Love", portrait_url = "https://example.invalid/12.png"}}},
    ["contacts.get_all"] = {contacts = {{entity_id = 12, portrait_url = "coui://inzoi/cache/12.png"}, {entity_id = 14, portrait_url = "coui://inzoi/" .. string.rep("a", 600)}, {entity_id = 777}}},
}
local lovable = true
inzoi = {
    EB1ConditionType = {IsLovable = 1}, EB1BaseObject = {Self = 1},
    EB1CompareType = {Equal = 1}, EB1UseHandType = {Default = 1}, EB1ScriptReason = {Coop = 1},
    FB1Condition = function() return {} end,
    FB2ScriptContext = function(owner, target, reason)
        assert(owner.Value == 11 and reason == 1)
        return {target = target.Value}
    end,
    FB2Script_Relationship = {Condition_IsLovable = function(context, condition)
        assert(condition.Command == inzoi.EB1ConditionType.IsLovable)
        if context.target == 12 then return lovable end
        return context.target == 13
    end},
    EB2ComponentType = {Bio = "Bio", Relationship = "Relationship"}, EB2EntityType = {Character = "Character"},
    getB2Manager = function(kind) assert(kind == "FB2EntityManager") return manager end,
    FB1EntityId = function() return {} end,
    cli = {execute = function(command)
        calls[#calls + 1] = command
        return true, "", Json.encode(assert(snapshots[command]))
    end},
}

local checked = 0
package.loaded["SceneZOIStarter.DebugRoster"] = {scope = function(owner, m, step)
    assert(owner == viewer and manager == m and step == 2)
    checked = checked + 1
    return function(person)
        if person == ghost then return "ghost" end
        return "available"
    end
end}
local rows = Picker.collect(viewer, nil, 2)
assert(rows[2].ghost and not rows[1].ghost)
assert(scans == 1 and #calls == 3 and #rows == 5)
assert(rows[1].id == "11" and rows[1].household and not read[11])
assert(rows[2].id == "16" and rows[3].id == "13", "Household first, including a ghost")
assert(rows[3].relationship == "Spouse" and rows[3].meters[1].kind == "family")
assert(table.concat(rows[3].categories, ",") == "family,friendship,household")
assert(rows[4].id == "12" and rows[4].name == "Visiting Test" and rows[5].id == "14")
assert(not rows[4].relationship and not rows[4].role_id and rows[4].portrait_url == "coui://inzoi/cache/12.png")
assert(table.concat(rows[4].categories, ",") == "love,friendship")
assert(rows[4].meters[1].value == .91 and rows[4].meters[1].tier == 7)
assert(rows[4].meters[2].value == -.52 and rows[4].meters[3].tier == 4)
assert(not rows[5].portrait_url and Json.encode(rows[5].meters) == "[]" and not Json.encode(rows):find("private"))
assert(not read[15] and not read[777])

-- The same visitor retains a high Romance stat even when the native pair
-- result changes. Hide just that meter and its Love filter membership.
local function noRomance()
    local cards = Picker.collect(viewer, {"12"})
    assert(#cards == 1 and cards[1].id == "12")
    local card = cards[1]
    assert(#card.meters == 2 and card.meters[1].kind == "friendship" and card.meters[2].kind == "business")
    assert(table.concat(card.categories, ",") == "friendship")
    assert(not card.relationship and not card.role_id, "A hidden Romance level cannot become the subtitle")
end
lovable = false
noRomance()
lovable = nil
noRomance()
local native = inzoi.FB2Script_Relationship
inzoi.FB2Script_Relationship = nil
noRomance()
inzoi.FB2Script_Relationship = native
lovable = true
assert(Picker.collect(viewer, {"12"})[1].meters[1].kind == "love")

-- The spouse has no family flag. The other relative lives elsewhere.
-- Both also have Romance data, and only the spouse passes IsLovable.
local family = Picker.collect(viewer, {"13", "17"})
assert(#family == 2 and family[1].household and not family[2].household)
for _, card in ipairs(family) do
    local meters = card.meters
    assert(#meters == 3 and meters[1].kind == "family" and meters[1].tier == 6 and meters[1].value == .60)
    assert(meters[2].kind == "friendship" and meters[3].kind == "business")
end
assert(table.concat(family[2].categories, ",") == "family,friendship")

-- Resolve the native display string after the B2-to-B1 transfer. The four
-- tracks have distinct keys, even when two tiers share an English name.
package.path = "modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;" .. package.path
local Presentation = require("SceneZOIStarter.PickerPresentation")
local labels = {
    Relationship_romance7_DisplayNameTextId = "True Love",
    Relationship_romance6_DisplayNameTextId = "Sweetheart",
    Relationship_Youth_Lover_DisplayNameTextId = "Sweetheart",
    Relationship_friendship5_DisplayNameTextId = "Close",
    Relationship_business7_DisplayNameTextId = "Business Partner",
    Relationship_family6_DisplayNameTextId = "Close",
    Relationship_business4_DisplayNameTextId = "...",
    Relationship_friendship2_DisplayNameTextId = "Distant",
}
local lookups = {}
UE = {UKismetTextLibrary = {TextFromStringTable = function(path, key)
    if key == "Widget_HouseMate_Text" then
        assert(path == "/Game/Data/String/UI/ST_Widget.ST_Widget")
        return "Roommate"
    end
    assert(path == "/Game/Data/String/Data/ST_Relationship.ST_Relationship")
    lookups[key] = (lookups[key] or 0) + 1
    return labels[key]
end}}
local displayed = Json.decode(Json.encode(rows))
Presentation.labels(displayed)
assert(displayed[3].relationship == "Spouse" and displayed[3].meters[1].label == "Close")
assert(not displayed[4].relationship, "A visitor's main stat is not a title")
assert(displayed[4].meters[1].label == "True Love" and displayed[4].meters[2].label == "Distant")
assert(displayed[4].meters[3].label == "..." and lookups.Relationship_business4_DisplayNameTextId == 1)
labels.Relationship_romance7_DisplayNameTextId = "真愛"
labels.Relationship_business4_DisplayNameTextId = "……"
Presentation.labels(displayed)
assert(displayed[4].meters[1].label == "真愛" and displayed[4].meters[3].label == "……")
assert(lookups.Relationship_business4_DisplayNameTextId == 2)

-- A contact with a named relationship can have a completely different
-- strongest stat. Native IDs, not the English translation, distinguish the two.
roles[12][2] = {Id = "Youth_Lover", Category = "Independent"}
snapshots["contacts.get_all"].contacts[2].relationship_label = "Unknown"
snapshots["contacts.get_all"].contacts[4] = {entity_id = 17, relationship_label = "Daughter"}
local named = Json.decode(Json.encode(Picker.collect(viewer, {"12", "14", "17"})))
assert(named[1].role_id == "Youth_Lover")
named[1].meters[1].tier = 6
named[3].meters[2].tier = 5
Presentation.labels(named)
assert(named[1].relationship == "Sweetheart" and named[1].meters[1].label == "Sweetheart")
assert(not named[1].role_id and not named[2].relationship)
assert(named[3].relationship == "Daughter")
assert(named[3].meters[1].label == "Close" and named[3].meters[2].label == "Close")

-- With a shared household, the native picker keeps both roles. The
-- summary may return only the named relationship, even on a roommate.
local shared = Picker.collect(viewer, {"12"})
shared[1].household, shared[1].relationship = true, "Sweetheart"
shared[1].meters[1].tier = 6
Presentation.labels(shared)
assert(shared[1].relationship == "Roommate" and shared[1].role_label == "Sweetheart")
assert(shared[1].meters[1].label == "Sweetheart")
assert(not named[3].role_label and not displayed[3].role_label)

labels.Relationship_Youth_Lover_DisplayNameTextId = "Partenaire"
labels.Relationship_romance6_DisplayNameTextId = "Mon cœur"
local french = Picker.collect(viewer, {"12"})
french[1].meters[1].tier = 6
Presentation.labels(french)
assert(french[1].relationship == "Partenaire" and french[1].meters[1].label == "Mon cœur")
roles[12][2] = nil

local fallback = {
    {relationship = "真愛", meters = {{kind = "love", tier = 7}}},
    {relationship = "Close", meters = {{kind = "family", tier = 6}}},
    {relationship = "Distant", meters = {{kind = "friendship", tier = 2}}},
    {relationship = "Business Partner", meters = {{kind = "business", tier = 7}}},
    {relationship = "……", meters = {{kind = "business", tier = 4}}},
    {relationship = "Roommate", meters = {{kind = "love", tier = 6}}},
}
Presentation.labels(fallback)
for i = 1, 5 do assert(not fallback[i].relationship and fallback[i].meters[1].label) end
assert(fallback[6].relationship == "Roommate" and fallback[6].meters[1].label == "Mon cœur")

local missing = {{meters = {
    {kind = "love", tier = 6}, {kind = "family", tier = 3}, {kind = "business", tier = 5},
    {kind = "friendship", tier = 5}, {kind = "love", value = .99}, {kind = "unknown", tier = 1},
}}}
local reads = 0
UE.UKismetTextLibrary.TextFromStringTable = function(_, key)
    reads = reads + 1
    if reads == 1 then return "[MISSING STRING TABLE ENTRY]" end
    if reads == 2 then return key end
    if reads == 3 then return nil end
    error("Table unavailable")
end
Presentation.labels(missing)
assert(reads == 4)
for _, meter in ipairs(missing[1].meters) do assert(meter.label == nil) end

read, calls = {}, {}
assert(Json.encode(Picker.collect(viewer, {})) == "[]" and #calls == 0)
rows = Picker.collect(viewer, {"14", "12", "15", "14", "777"})
assert(scans == 1 and #rows == 2 and rows[1].id == "14" and rows[2].id == "12")
assert(read[14] and read[12] and not read[11] and not read[13] and not read[15] and not read[16])
inzoi.cli.execute = function() return true, "", "invalid" end
viewer.GetComponent = nil
rows = Picker.collect(viewer, {"12", "11"})
assert(#rows == 2 and rows[2].id == "11" and #rows[1].meters == 0 and not rows[1].portrait_url)
package.loaded["SceneZOIStarter.DebugRoster"].proximity = function(owner, m, step)
    assert(owner == viewer and m == manager and step == 3)
    return function(person) return person:GetEntityId().Value ~= 14 and "nearby" or nil end
end
rows = Picker.collect(viewer, {"14", "16", "12"}, 3)
assert(#rows == 2 and rows[1].id == "16" and not rows[1].ghost and rows[2].id == "12")
assert(checked == 1 and scans == 1, "Proximity narrows the supplied IDs without running debug eligibility")
print("Picker candidate discovery passed.")
assert(not Picker.collect(viewer, {"16"})[1].ghost and checked == 1, "Caller owns the ghost policy")
