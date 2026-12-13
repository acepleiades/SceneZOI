-- Run the real binding, API and picker paths against a small neutral catalog.
package.path = "modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;" .. package.path
local Json = require("SceneZOI.Json")
local Protocol = require("SceneZOI.Protocol")
local Diagnostics = require("SceneZOI.Diagnostics")
local store, reply = {}, nil
inzoi = {
    EB1BodyAgeType = {Adult=1, Default=0}, EB1GrowthStep = {Youth=32, Adult=64, Old=128},
    EB1GenderType = {Male=1, Female=2},
    cli = {execute=function(command)
        local key = assert(command:match(" key=([%w_]+)"))
        if command:find("cfg_save", 1, true) then
            store[key] = command:match(' value="([^"]*)"$') or command:match(" value=(.*)")
            return true
        end
        if store[key] then return true, "", store[key] end
        return false, "Key not found"
    end},
    message = {send_to_sim=function(_, kind, raw)
        assert(kind == "SceneZOI.API.Response")
        reply = Json.decode(raw)
        assert(not raw:find('"match"'), "Diagnostics must stay out of public replies")
    end},
}
UE = {USkeletalMeshComponent={StaticClass=function() return 1 end}}
local function actor(id, gender)
    local settings = {Gender=gender, BodyAgeType=1, GrowthStep=32}
    return {AppearanceComponent={AppearanceSetting=settings},
        GetEntityId=function() return {Value=id} end, K2_GetComponentsByClass=function() return {} end}, settings
end
local a, first = actor(1, 1)
local b, second = actor(2, 2)
local actors = {["1"]=a, ["2"]=b}
local male = {body="male", body_age="Adult", growth_steps={"Adult","Youth"}}
local female = {body="female", body_age="Adult", growth_steps={"Adult","Youth"}}
local nodes = {}
local function add(id, roles, hub, venue)
    nodes[id] = {id=id, kind="loop", content_rating="GENERAL", starting_hub=hub, participants=roles,
        furniture=venue and {kind=venue}, actions={{type="hug"}}, anchor_participant="first"}
end
add("demo.solo", {first=male}, true)
add("demo.pair", {first=male, second=female}, true)
add("demo.other", {first=male, second=female}, false)
add("demo.sofa", {first=male, second=female}, true, "sofa.pair")
local catalog = {nodes=nodes, metadata={actions={},tags={}}, tasks={definitions={}}}
package.loaded["SceneZOI.Catalog"] = {get_snapshot=function() return catalog end}
package.loaded["SceneZOI.Runtime"] = {actors=actors, authorize_rejected_focus=function() end,
    check_start_distance=function() end}
package.loaded["SceneZOI.Controller"] = {controlled_id=function() return "1" end}
package.loaded["SceneZOI.Settings"] = {debug_start_enabled=function() return false end}
package.loaded["SceneZOI.Localization"] = {refresh=function() end, toast=function() end}
local api = require("SceneZOI.AddonAPI")
api.boot()
local function includes(text, ...)
    for _, part in ipairs({...}) do assert(text:find(part,1,true), part .. " missing from " .. text) end
end
local function call(id, operation, args)
    reply = nil
    api.receive(a, Json.encode({api_version=1, addon_id="demo", client_id="test", request_id=id,
        operation=operation, arguments=args}))
    Diagnostics.flush()
    assert(reply and reply.request_id == id)
    local line = assert(store.api_trace:match("([^\n]+)\n$"))
    includes(line, "request_id="..id.." ")
    return line
end
local request = {participants={"1","2"}, initiator="1", start_mode="start_autonomous_scene",
    end_policy={type="addon"},context={private="secret"}}
first.GrowthStep = 128
local line = call("stage","validate_start", request)
assert(reply.ok and not reply.result.valid and reply.result.code=="no_matching_scenes")
includes(line, "body=male, body_age=Adult, id=1", "body=female, body_age=Adult, id=2", "furniture_kind=ground",
    "rejected={furniture=1, growth_step=2, participant_count=1}", "total=4",
    "by_id={1=growth_step, 2=body}", "role=first", "scene_id=demo.other")
for _, field in ipairs({"growth_step=Old", "growth_steps=", "mesh_name=", "secret"}) do
    assert(not line:find(field,1,true), "Unexpected diagnostic detail: " .. field)
end
first.GrowthStep, first.BodyAgeType = 32, 0
line = call("age","validate_start", request)
includes(line, "body_age=Default", "body_age=2", "by_id={1=body_age, 2=body}")
local entry = require("SceneZOIStarter.Entry")
entry.boot()
store.selection_request = Protocol.pack("pick.solo","open","1","none")
entry.tick(.25, actors, false)
Diagnostics.flush()
includes(store.scene_history, "picker_id=pick.solo", "entry_mode=solo", "selected_ids=[1]",
    "code=no_starting_scene", "rejected={body_age=1, furniture=1, participant_count=1, starting_hub=1}")
assert(Protocol.unpack(store.selection_state)[3]=="no_starting_scene")
first.BodyAgeType, second.Gender = 1, 1
line = call("body","validate_start", request)
includes(line, "rejected={body=2, furniture=1, participant_count=1}", "by_id={1=body, 2=body}")
second.Gender = 2
line = call("compatible","find_scenes",{participants={"2","1"}})
assert(reply.ok and reply.result.count==2 and not line:find("match="))
line = call("empty","choose_random_scene",{participants={"1","2"},bindings={first="2"}})
includes(line, "pinned_id=2", "by_id={1=fits, 2=body}")
assert(reply.ok and reply.result.count==0)
line = call("named","start_scene",{background=true,initiator="1",participants={"1","2"},
    scene_id="demo.pair", session_restrictions={allowed_content_ratings={"SUGGESTIVE"}}})
assert(not reply.ok and reply.code=="no_matching_scenes")
includes(line, "rejected={furniture=1, participant_count=1, restrictions=1, scene_id=1}", "requested_rejection=restrictions")
line = call("missing","start_scene",{background=true,initiator="1",participants={"1","2"},scene_id="demo.absent"})
includes(line, "requested_rejection=not_in_catalog")
line = call("venue","start_scene",{background=true,initiator="1",participants={"1","2"},scene_id="demo.sofa"})
includes(line, "requested_rejection=furniture")
request.auto_restrictions = {allowed_content_ratings={"SUGGESTIVE"}}
line = call("auto","validate_start",request)
includes(line, "auto_restrictions=2")
-- Every role fits someone individually, but two roles need the same Zoi.
add("demo.group", {first=male, second=male, third=female}, true)
actors["3"] = actor(3, 2)
line = call("group","find_scenes",{participants={"1","2","3"}})
includes(line, "role_conflict=1", "by_id={1=fits, 2=body, 3=body}")
assert(not api.has_pending())
print("Match diagnostics passed for API searches, preflight, direct starts, solo, pins and group assignments.")
