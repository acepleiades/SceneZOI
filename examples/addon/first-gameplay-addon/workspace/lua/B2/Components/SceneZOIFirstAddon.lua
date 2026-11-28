local Client = require("SceneZOIAddon.Client")
local M = {}

-- Give your own add-on a unique ID when you adapt this example.
local ADDON_ID = "tutorial.first_scene"
local firstControlledId
local attempted = false
local run

local function log(...)
    print("[Hello SceneZOI]", ...)
end

local function send(operation, arguments)
    run.client:request(run.owner, operation, operation, arguments or {})
end

local function onResponse(reply)
    if not reply.ok then
        log(reply.request_id, reply.code)
        run = nil
        return
    end

    local result = reply.result
    if reply.request_id == "get_version" then
        local available = result.features and result.features.autonomous_scenes
        log("get_version OK", "autonomous_scenes =", available)
        if available ~= 1 then
            log("Update SceneZOI to a build with autonomous_scenes.")
            run = nil
            return
        end

        local preflight = {start_mode = "start_autonomous_scene"}
        for key, value in pairs(run.arguments) do preflight[key] = value end
        send("validate_start", preflight)
    elseif reply.request_id == "validate_start" then
        if not result.valid then
            log("validate_start refused", result.code)
            run = nil
            return
        end
        if inzoi.FB2ControllerSystem.GetPossessEntityId().Value ~= run.entityId then
            log("Controlled Zoi changed during preflight.")
            run = nil
            return
        end
        log("validate_start OK", result.scene_id)
        send("start_autonomous_scene", run.arguments)
    elseif reply.request_id == "start_autonomous_scene" then
        log("start request accepted =", result.accepted)
    end
end

local function onEvent(event)
    if event.request_id ~= "start_autonomous_scene" then return end
    if event.name == "session_started" then
        run.sessionId = event.session_id
        log("session_started", event.session_id, event.node_id)
    elseif event.name == "session_start_failed" then
        log("session_start_failed", event.code)
        run = nil
    elseif event.name == "session_ended" and event.session_id == run.sessionId then
        local facts = event.result_facts or {}
        local plan = event.plan or {}
        log("session_ended", "outcome =", plan.outcome, "stop_reason =", facts.stop_reason,
            "cleanup_complete =", facts.cleanup_complete)
        run = nil
    end
end

-- A B2 Stat component callback gives us its owner's native entity ID.
local function findZoi(id)
    local manager = inzoi.getB2Manager("FB2EntityManager")
    return manager and manager:FindCharacter(id)
end

function M.on_tick(self, component)
    if attempted then
        -- Each Stat component ticks. Only the original Zoi ticks our client.
        if not run then return end
        local nativeId = component:GetOwnerEntityId()
        if nativeId.Value ~= run.entityId then return end
        local owner = findZoi(nativeId)
        if not owner then return end

        -- SDK retries use real seconds. The simulation delta can be scaled.
        local now = os.time()
        local elapsed = math.max(0, now - run.lastTick)
        run.owner, run.lastTick = owner, now
        run.client:tick(elapsed, owner)
        return
    end

    local controlledId = inzoi.FB2ControllerSystem.GetPossessEntityId()
    local nativeId = component:GetOwnerEntityId()
    if not controlledId or controlledId.Value <= 0 or controlledId.Value ~= nativeId.Value then return end

    if firstControlledId == nil then
        firstControlledId = controlledId.Value
        log("Ready. Switch to a different adult Zoi for the timed idle.")
        return
    end
    if firstControlledId == controlledId.Value then return end

    local owner = findZoi(nativeId)
    if not owner then return end
    local gender = owner:GetGenderType()
    local types = inzoi.EB1GenderType
    local scene = gender == types.Female and "scenezoi.solo_idle_female"
        or gender == types.Male and "scenezoi.solo_idle_male"
    if not scene then return end

    attempted = true
    local participant = tostring(nativeId.Value)
    run = {
        entityId = nativeId.Value,
        owner = owner,
        lastTick = os.time(),
        arguments = {
            initiator = participant,
            participants = {participant},
            scene_id = scene,
            restrictions = {allowed_content_ratings = {"GENERAL"}},
            end_policy = {type = "duration", seconds = 20, clock = "real"},
            auto_speed = false,
        },
    }
    run.client = Client.new(ADDON_ID, {response = onResponse, event = onEvent})
    send("get_version")
end

function M.on_lua_message(self, component, kind, content)
    if not run or (kind ~= "SceneZOI.API.Response" and kind ~= "SceneZOI.API.Event") then return end
    local nativeId = component:GetOwnerEntityId()
    if nativeId.Value ~= run.entityId then return end
    local owner = findZoi(nativeId)
    if not owner then return end

    run.owner = owner
    run.client:refresh_owner(owner)
    run.client:on_message(kind, content)
end

function M.on_end(self, component)
    if run and component:GetOwnerEntityId().Value == run.entityId then
        log("The request carrier unloaded. Check the session outcome in SceneZOI's log.")
        run = nil
    end
end

return M
