-- Reuse the B2 participant fixture so these cases exercise the normal message path.
return function(runtime, make_owner, tick, release)
    local P = require("SceneZOI.Protocol")
    local Json = require("SceneZOI.Json")
    local mock = inzoi
    local scene_data = package.loaded["SceneZOI.SceneData"]
    local outfit = package.loaded["SceneZOI.Outfit"]
    local original_scene_data, original_apply, original_restore = scene_data.simulation, outfit.apply, outfit.restore
    scene_data.simulation = assert(loadfile("modkit/SceneZOI_93C44199/workspace/lua/B2/SceneZOI/SceneData.lua"))().simulation
    outfit.apply = function(owner) owner.outfit_writes = (owner.outfit_writes or 0) + 1 end
    outfit.restore = function() end

    local native, last_reply = true
    inzoi = setmetatable({
        EB1BodyAgeType = {Adult = 2, Child = 3},
        EB1ConditionType = {IsLovable = 1},
        EB1BaseObject = {Self = 1},
        EB1CompareType = {Equal = 1},
        EB1UseHandType = {Default = 1},
        EB1ScriptReason = {Coop = 1},
        FB1Condition = function() return {} end,
        FB2ScriptContext = function(owner, target, reason)
            assert(owner.Value == 9001 and target.Value == 9002 and reason == 1)
            return {}
        end,
        FB2Script_Relationship = {Condition_IsLovable = function() return native end},
        message = {send_to_client = function(_, kind, packet)
            local fields = kind == "SceneZOI.Reply" and P.unpack(packet)
            if fields and (fields[2] == "ready" or fields[2] == "rejected") then last_reply = fields end
        end},
    }, {__index = mock})

    local function prepare(token, rating, age, requirement)
        last_reply = nil
        local state, owner = {}, make_owner(9001)
        owner.body_age = age
        function owner:GetBodyAgeType() return self.body_age end
        local set_collision = owner.SetCollisionEnabled
        function owner:SetCollisionEnabled(value)
            self.disabled_collision = self.disabled_collision or value == false
            set_collision(self, value)
        end
        local node = {id = "test.pair", content_rating = rating,
            participants = {lead = {body = "female", body_age = requirement or "Adult"}, other = {body = "female"}},
            roster = {lead = "9001", other = "9002"}}
        runtime.on_begin(state, owner)
        runtime.on_lua_message(state, owner, "SceneZOI.Prepare",
            P.pack(token, "9001", node.id, 1, "0", "lead", P.encode(Json.encode(node))))
        return state, owner
    end
    local function commit(token, state, owner)
        runtime.on_lua_message(state, owner, "SceneZOI.Commit", P.pack(token))
    end
    local function rejected(reason)
        return last_reply and last_reply[2] == "rejected" and last_reply[3] == reason
    end

    local unknown = prepare("unknown-body-age", "GENERAL", nil, "UnknownBodyAge")
    assert(rejected("body_type") and not unknown.lease, "An unresolved enum and missing native reading must fail closed")

    for _, cause in ipairs({"pair", "body"}) do
        native = true
        local token = "changed-before-commit-" .. cause
        local state, owner = prepare(token, "EXPLICIT", 2)
        assert(state.lease and not state.lease.committed)
        owner.queued = 2
        if cause == "pair" then native = false else owner.body_age = 3 end
        commit(token, state, owner)
        assert(rejected(cause == "pair" and "not_lovable" or "body_type"), "First Commit must recheck eligibility")
        assert(not state.lease or not state.lease.committed, "Denied participant must stay uncommitted")
        assert(owner.queued == 2 and owner.clears == 0 and owner.cancels == 0 and not owner.autonomy_refreshes
            and owner.collision and not owner.collision_writes and not owner.position_writes and not owner.outfit_writes,
            "First-Commit denial must precede native participant mutation")
        if state.lease then release(state, owner, token) end
    end

    native = true
    local token = "changed-before-ready"
    local state, owner = prepare(token, "SUGGESTIVE", 2)
    commit(token, state, owner)
    assert(state.lease and state.lease.committed and not state.lease.ready, "The first Commit only observes idle once")
    native = false
    tick(state, owner)
    assert(rejected("not_lovable") and not (state.lease and state.lease.ready), "Rating must be rechecked before Ready")
    assert(owner.collision and not owner.disabled_collision and not owner.outfit_writes,
        "Ready denial must precede collision and outfit takeover")
    if state.lease then release(state, owner, token) end

    for index, initial in ipairs({false, true}) do
        native = initial
        token = "general-refresh-" .. index
        state, owner = prepare(token, "GENERAL", 2)
        commit(token, state, owner)
        assert(state.lease and not state.lease.ready)
        native = not initial
        tick(state, owner)
        assert(state.lease.ready and last_reply[2] == "ready" and last_reply[6] == (native and "1" or "0"),
            "General must become Ready and report current pair status even when eligibility changes")
        release(state, owner, token)
    end

    inzoi = mock
    scene_data.simulation = original_scene_data
    outfit.apply, outfit.restore = original_apply, original_restore
    print("Participant eligibility passed: unknown body age, first Commit, Ready, and updated General pair status.")
end
