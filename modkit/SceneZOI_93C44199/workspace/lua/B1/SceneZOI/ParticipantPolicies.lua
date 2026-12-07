-- Inert scene-action switches supplied by installed add-ons. Evaluate before
-- attachment selection so every playing event sees the same protection state.
local V = require("SceneZOI.DataValidation")
local Protocol = require("SceneZOI.Protocol")
local M = {}
local prefix = "participant_policy:"

local function sorted(rows)
    local ids = {}
    for id in pairs(rows or {}) do ids[#ids+1] = id end
    table.sort(ids)
    return ids
end

function M.compile(source, metadata)
    local definitions, warnings = {}, {}
    for _, document in ipairs(source.by_kind.participant_policy or {}) do
        local rule = document.data
        local ok, err = pcall(function()
            V.fields(rule, {"schema_version","id","addon_id","body","rating","actions","variant_id"},
                {"schema_version","id","addon_id","body","rating","actions","variant_id"})
            assert(rule.schema_version == 1, "Unsupported participant policy schema")
            V.id(rule.id); V.id(rule.addon_id); V.id(rule.variant_id)
            assert(rule.id:sub(1,#document.owner+1)==document.owner..".", "Policy must use its pack namespace")
            assert(rule.body=="male" or rule.body=="female", "Invalid participant body")
            assert(rule.rating=="GENERAL" or rule.rating=="SUGGESTIVE" or rule.rating=="EXPLICIT", "Invalid scene rating")
            assert(V.object(rule.actions) and next(rule.actions), "Expected a map of actions to wearer roles")
            for action, side in pairs(rule.actions) do
                assert(metadata.actions[action], "Unregistered policy action: " .. action)
                assert(side=="actor" or side=="target", "Expected actor or target")
            end
            assert(not definitions[rule.id] or V.equal(definitions[rule.id],rule), "Conflicting participant policy")
            definitions[rule.id] = V.copy(rule)
        end)
        if not ok then warnings[#warnings+1] = document.source .. ": " .. tostring(err) end
    end
    return definitions,warnings
end

local function failure_key(id, participant)
    return id .. "|" .. participant
end

function M.resolve(node, participants, definitions, candidates, session, modes)
    node._participant_policy_state = {}
    if not next(definitions or {}) then return candidates end
    local seen = session and session.participant_policy_seen or {}
    local failures = session and session.participant_policy_failures or {}
    modes = modes or session and session.participant_policy_modes or {}
    candidates = candidates or {}
    for _,id in ipairs(sorted(definitions)) do
        local rule = definitions[id]
        local visible = seen[id] == true or node.content_rating == rule.rating
        local desired, rows = {}, {}
        if node.content_rating == rule.rating then
            for _,action in ipairs(node.actions or {}) do
                local side = rule.actions[action.type]
                if side and action[side] then desired[action[side]] = true end
            end
        end
        for _,person in ipairs(participants or {}) do
            local body = person.traits and person.traits.body or person.body or node.participants[person.role].body
            if body == rule.body then
                local mode = (modes[id] or {})[person.id]
                local on = mode == "on" or not mode and desired[person.role] == true
                rows[person.id] = {on=on,auto=mode==nil,name=person.task_name}
                local failed = (failures[node.id] or {})[failure_key(id, person.id)]
                if on and not failed then
                    local slots = candidates[person.id] or {}
                    candidates[person.id] = slots
                    local stack = slots.body_region or {}
                    slots.body_region = stack
                    -- A useful protective selection takes precedence over a
                    -- cosmetic lease; the ordinary selection fallback still applies.
                    table.insert(stack,1,{key=prefix..id,variant_id=rule.variant_id,replace_existing=true})
                elseif on then
                    rows[person.id].visual_status = "preparation_failed"
                end
            end
        end
        if next(rows) then
            node._participant_policy_state[id] = {visible=visible,participants=rows}
        end
    end
    return candidates
end

function M.enter(session)
    for id,state in pairs(session.node._participant_policy_state or {}) do
        if state.visible then
            session.participant_policy_seen = session.participant_policy_seen or {}
            session.participant_policy_seen[id] = true
        end
    end
end

function M.snapshot(session)
    local node = session.node
    local result = V.copy(node._participant_policy_state or {})
    for _,person in ipairs(session.participants or {}) do
        local winner = (node._attachment_override_winners or {})[person.role]
        local inactive = ((node._attachment_override_inactive or {})[person.role] or {}).body_region or {}
        for id,state in pairs(result) do
            local row = state.participants[person.id]
            if row then
                row.name = (person.outfit_name and Protocol.decode(person.outfit_name))
                    or person.task_name or row.name or person.id
                if row.on and not row.visual_status then
                    if winner and winner.body_region == prefix..id then
                        row.visual_status = "selected"
                    else
                        row.visual_status = inactive[prefix..id] or "unavailable"
                    end
                end
            end
        end
    end
    return result
end

function M.modes(session, id, participant, mode)
    assert(mode=="auto" or mode=="on" or mode=="off", "Invalid participant policy mode")
    local state = (session.node._participant_policy_state or {})[id]
    assert(state and state.visible and state.participants[participant], "participant_policy_unavailable")
    local all = V.copy(session.participant_policy_modes or {})
    all[id] = all[id] or {}
    all[id][participant] = mode ~= "auto" and mode or nil
    return all
end

function M.reject(session, key, person, detail)
    if not key or key:sub(1,#prefix) ~= prefix then return end
    local id = key:sub(#prefix+1)
    session.participant_policy_failures = session.participant_policy_failures or {}
    local failures = session.participant_policy_failures
    failures[session.node.id] = failures[session.node.id] or {}
    failures[session.node.id][failure_key(id,person.id)] = detail
end

return M
