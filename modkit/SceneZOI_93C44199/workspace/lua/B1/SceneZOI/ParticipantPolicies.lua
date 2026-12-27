-- Inert scene-action switches supplied by installed add-ons. Evaluate before
-- attachment selection so every playing event sees the same protection state.
local V = require("SceneZOI.DataValidation")
local Protocol = require("SceneZOI.Protocol")
local AutoRules = require("SceneZOI.ParticipantAutoRules")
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
            V.fields(rule, {"schema_version","id","addon_id","body","rating","actions","variant_id","delegates","player_scope",
                "auto_on","auto_rules"},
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
            AutoRules.validate(rule)
            if rule.delegates ~= nil then
                local delegates = {}
                for _,addon_id in ipairs(V.array(rule.delegates,16)) do
                    V.id(addon_id)
                    assert(not delegates[addon_id], "Duplicate participant policy delegate")
                    delegates[addon_id] = true
                end
            end
            if rule.player_scope ~= nil then
                V.fields(rule.player_scope, {"pair_actions","on","off"}, {"pair_actions","on","off"})
                for _, mode in ipairs({"on","off"}) do
                    local scope = rule.player_scope[mode]
                    assert(scope == "pair" or scope == "by_action", "Invalid player toggle scope")
                end
                local pair_actions = {}
                for _, action in ipairs(V.array(rule.player_scope.pair_actions, 32)) do
                    V.id(action)
                    assert(rule.actions[action], "Unsupported player scope action")
                    assert(not pair_actions[action], "Duplicate player scope action")
                    pair_actions[action] = true
                end
            end
            assert(not definitions[rule.id] or V.equal(definitions[rule.id],rule), "Conflicting participant policy")
            definitions[rule.id] = V.copy(rule)
        end)
        if not ok then warnings[#warnings+1] = document.source .. ": " .. tostring(err) end
    end
    return definitions,warnings
end

function M.can_delegate(rule, addon_id)
    for _,delegate in ipairs(rule.delegates or {}) do
        if delegate == addon_id then return true end
    end
    return false
end

local function failure_key(id, participant)
    return id .. "|" .. participant
end

local function policy_record(session, id, participant)
    return (session.participant_policy_revisions or {})[failure_key(id, participant)]
end

local function record(session, id, participant, row, revision, change, player_change)
    session.participant_policy_revisions = session.participant_policy_revisions or {}
    session.participant_policy_revisions[failure_key(id, participant)] = {
        revision=revision, on=row.on, auto=row.auto, scope=V.copy(row.scope),
        change=change, player_change=player_change, pair_scopes=V.copy(row.pair_scopes),
        action_scopes=V.copy(row.action_scopes),
        pair_defaults=V.copy(row.pair_defaults), auto_by_partner=V.copy(row.auto_by_partner),
    }
end

function M.commit(session, id, participant, change, player_change, default_changed)
    local row = session.node._participant_policy_state[id].participants[participant]
    local previous = policy_record(session, id, participant)
    if default_changed and previous and previous.on == row.on and previous.auto == row.auto then
        -- Dormant defaults do not change a committed choice or replay its receipt.
        record(session, id, participant, row, previous.revision, previous.change, previous.player_change)
        return
    end
    if player_change and player_change.scope then
        -- An attachment refresh may finish at a newer revision of the same
        -- node. Publish the click at the revision where it actually commits.
        player_change = V.copy(player_change)
        player_change.scene_revision = session.revision
    end
    record(session, id, participant, row, (previous and previous.revision or 0) + 1, change, player_change)
end

function M.check_expected(session, id, participant, expected, scope)
    V.number(expected.expected_revision,1,math.maxinteger,true)
    V.number(expected.expected_policy_revision,0,math.maxinteger,true)
    V.boolean(expected.expected_on)
    V.boolean(expected.expected_auto)
    local state = (session.node._participant_policy_state or {})[id]
    local row = state and (state.visible or scope and scope.default) and state.participants[participant]
    assert(row,'participant_policy_unavailable')
    local previous = policy_record(session, id, participant)
    assert(session.revision == expected.expected_revision and row.on == expected.expected_on
        and row.auto == expected.expected_auto and (previous and previous.revision or 0) == expected.expected_policy_revision,
        'participant_policy_conflict')
end

function M.scope(session, rule, participant, scope)
    V.fields(scope, {"action","other_id","default"}, {"other_id"})
    if scope.default ~= nil then
        assert(scope.default == true and scope.action == nil, "A policy default requires a partner scope")
    end
    if scope.action ~= nil then
        V.id(scope.action)
        assert(rule.actions[scope.action], "Unsupported participant policy action")
    end
    for _, person in ipairs(session.participants) do
        if person.id == scope.other_id and person.id ~= participant then return V.copy(scope) end
    end
    error('participant_not_found')
end

local function player_pair_action(rule, kind)
    for _, action in ipairs(rule.player_scope and rule.player_scope.pair_actions or {}) do
        if action == kind then return true end
    end
    return false
end

local function player_contact(node, person, ids, rule, roster_partner)
    if node.content_rating ~= rule.rating then return false end
    local other_id, action, pair_wide
    for _, active in ipairs(node.actions or {}) do
        local side = rule.actions[active.type]
        if side and active[side] == person.role then
            local other = ids[active[side == "actor" and "target" or "actor"]]
            if not other or other == person.id or (other_id and other_id ~= other) then return false end
            other_id = other
            action = action or active.type
            pair_wide = pair_wide or player_pair_action(rule, active.type)
        end
    end
    if other_id then return {other_id=other_id, action=not pair_wide and action or nil} end
    if roster_partner then return {other_id=roster_partner, lead_in=true} end
    return false
end

function M.player_scope_for_mode(row, mode, rule)
    local contact = row.player_contact
    if not contact then return end
    local limited = rule.player_scope[mode] == "by_action"
    return {other_id=contact.other_id, action=limited and contact.action or nil,
        lead_in=limited and contact.lead_in or nil}
end

function M.player_change_scope(session, rule, participant, mode, change)
    local row = session.node._participant_policy_state[rule.id].participants[participant]
    local scope = M.player_scope_for_mode(row, mode, rule)
    assert(scope, 'participant_policy_unavailable')
    assert(change.participant_id == participant or change.participant_id == scope.other_id, 'participant_policy_unavailable')
    session.participant_policy_player_serial = (session.participant_policy_player_serial or 0) + 1
    change.id = session.participant_policy_player_serial
    change.scope = V.copy(scope)
    change.scene_revision = session.revision
    return scope
end

local function scoped_mode(node, person, people, rule, choice)
    local scope = choice.scope
    if node.content_rating ~= rule.rating then return nil end
    local role
    for _, other in ipairs(people) do
        if other.id == scope.other_id then role = other.role; break end
    end
    if not role then return nil end
    local side = rule.actions[scope.action]
    local otherSide = side == "actor" and "target" or "actor"
    local matches, competing = false, false
    for _, action in ipairs(node.actions or {}) do
        if action.type == scope.action and action[side] == person.role then
            -- One wearer's attachment cannot represent two conflicting partners.
            if action[otherSide] == role then matches = true else competing = true end
        elseif rule.actions[action.type] and action[rule.actions[action.type]] == person.role then
            competing = true
        end
    end
    return matches and not competing and choice.mode or nil, matches
end

local function pair_scoped_mode(node, person, ids, rule, agreements, defaults, action_scopes, lead_in_partner, predictions)
    if lead_in_partner then
        local action = action_scopes and action_scopes[lead_in_partner]
        if action then return action.mode, nil, nil, {[lead_in_partner]=true} end
        local agreement = agreements and agreements[lead_in_partner]
        if agreement then return agreement.mode, {[lead_in_partner]=true} end
        return
    end
    if node.content_rating ~= rule.rating then return end
    local mode, active_choices, active_defaults, active_actions
    for _, action in ipairs(node.actions or {}) do
        local side = rule.actions[action.type]
        if side and action[side] == person.role then
            local other = ids[action[side == "actor" and "target" or "actor"]]
            if not other or other == person.id then return end
            local action_choice = action_scopes and not player_pair_action(rule, action.type) and action_scopes[other]
            local agreement = agreements and agreements[other]
            local decision = predictions and predictions[other] and predictions[other][action.type]
            -- Legacy defaults still apply below a registered rule. Explicit pair
            -- decisions always keep their existing scope and precedence.
            local choice = action_choice or agreement or
                (not (decision and decision.rule_id) and defaults and defaults[other])
            if not choice or (mode and choice.mode ~= mode) then return end
            mode = choice.mode
            if action_choice then
                active_actions = active_actions or {}
                active_actions[other] = true
            elseif agreement then
                active_choices = active_choices or {}
                active_choices[other] = true
            else
                active_defaults = active_defaults or {}
                active_defaults[other] = true
            end
        end
    end
    return mode, active_choices, active_defaults, active_actions
end

-- Resolve for each directed contact independently. A wearer has one mesh,
-- so an AUTO requirement for one contact cannot be lost to a second contact.
local function automatic(node, person, participants, ids, rule, token)
    local predictions
    if rule.auto_rules then
        -- A global rule in a group shouldn't duplicate the same prediction
        -- for every hypothetical pairing in every event. Keep active contacts
        -- and any flagged facts needed by observers before the next action.
        local active = {}
        if #participants > 2 then
            for _,action in ipairs(node.actions or {}) do
                local side = rule.actions[action.type]
                if side and action[side] == person.role then
                    local partner = ids[action[side == "actor" and "target" or "actor"]]
                    if partner then active[partner] = true end
                end
            end
        end
        for _, other in ipairs(participants) do
            if person.id ~= other.id then
                for action in pairs(rule.actions) do
                    local decision = AutoRules.resolve(rule, token, person.id, other.id, action)
                    if #participants == 2 or decision.flags or (active[other.id] and decision.rule_id) then
                        predictions = predictions or {}
                        predictions[other.id] = predictions[other.id] or {}
                        predictions[other.id][action] = decision
                    end
                end
            end
        end
    end
    if node.content_rating == rule.rating then
        for _,action in ipairs(node.actions or {}) do
            local side = rule.actions[action.type]
            if side and action[side] == person.role then
                if not rule.auto_rules and not rule.auto_on then return true end
                local other = ids[action[side == "actor" and "target" or "actor"]]
                local decision = predictions and predictions[other] and predictions[other][action.type]
                decision = decision or AutoRules.resolve(rule, token, person.id, other, action.type)
                if decision.on then return true, predictions end
            end
        end
    end
    return false, predictions
end

function M.resolve(node, participants, definitions, candidates, session, modes)
    node._participant_policy_state = {}
    if not next(definitions or {}) then return candidates end
    local seen = session and session.participant_policy_seen or {}
    local failures = session and session.participant_policy_failures or {}
    modes = modes or session and session.participant_policy_modes or {}
    candidates = candidates or {}
    local ids = {}
    for _, person in ipairs(participants or {}) do ids[person.role] = person.id end
    for _,id in ipairs(sorted(definitions)) do
        local rule = definitions[id]
        local visible = seen[id] == true or node.content_rating == rule.rating
        local rows = {}
        for _,person in ipairs(participants or {}) do
            local body = person.traits and person.traits.body or person.body or node.participants[person.role].body
            if body == rule.body then
                local desired, predictions = automatic(node, person, participants, ids, rule, session and session.token)
                local contact
                if rule.player_scope then
                    local other = #participants == 2 and (participants[1] == person and participants[2] or participants[1])
                    contact = player_contact(node, person, ids, rule, other and other.id)
                end
                local choice = (modes[id] or {})[person.id]
                local mode = choice
                local scope, pair_scopes, active_pair_scopes, pair_defaults, active_pair_defaults
                local action_scopes, active_action_scopes
                if type(choice) == "table" then
                    scope, pair_scopes, pair_defaults = V.copy(choice.scope), V.copy(choice.pair_scopes),
                        V.copy(choice.pair_defaults)
                    action_scopes = V.copy(choice.action_scopes)
                    local explicit_match
                    if scope then
                        mode, explicit_match = scoped_mode(node, person, participants, rule, choice)
                    else
                        mode = choice.mode
                    end
                    if not mode and not explicit_match and (pair_scopes or pair_defaults or action_scopes) then
                        mode, active_pair_scopes, active_pair_defaults, active_action_scopes =
                            pair_scoped_mode(node, person, ids, rule, pair_scopes, pair_defaults, action_scopes,
                                contact and contact.lead_in and contact.other_id, predictions)
                    end
                end
                local on = mode == "on" or not mode and desired
                local auto = not mode or active_pair_defaults ~= nil
                    and active_pair_scopes == nil and active_action_scopes == nil
                rows[person.id] = {on=on,auto=auto,name=person.task_name,scope=scope,
                    pair_scopes=pair_scopes,active_pair_scopes=active_pair_scopes,
                    pair_defaults=pair_defaults,active_pair_defaults=active_pair_defaults,
                    action_scopes=action_scopes,active_action_scopes=active_action_scopes,
                    player_contact=contact,auto_by_partner=predictions}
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
            node._participant_policy_state[id] = {visible=visible,participants=rows,delegates=V.copy(rule.delegates),
                auto_rules=rule.auto_rules}
        end
    end
    return candidates
end

function M.enter(session)
    local changed = false
    for id,state in pairs(session.node._participant_policy_state or {}) do
        if state.visible then
            session.participant_policy_seen = session.participant_policy_seen or {}
            session.participant_policy_seen[id] = true
        end
        for participant,row in pairs(state.participants) do
            local previous = policy_record(session, id, participant)
            if not previous then
                record(session, id, participant, row, 0)
            elseif row.on ~= previous.on or row.auto ~= previous.auto then
                changed = true
                local sameScope = row.scope and V.equal(row.scope,previous.scope)
                M.commit(session, id, participant, sameScope and previous.change or nil)
            elseif not V.equal(row.auto_by_partner, previous.auto_by_partner) then
                changed = true
                -- A lead-in prediction or exemption changed. Invalidate pending
                -- requests without inventing a new click or losing an agreement.
                record(session, id, participant, row, previous.revision + 1, previous.change)
            end
        end
    end
    return changed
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
                local previous = policy_record(session, id, person.id)
                row.policy_revision = previous and previous.revision or 0
                local committed_pairs = previous and previous.pair_scopes
                local committed_defaults = previous and previous.pair_defaults
                local committed_actions = previous and previous.action_scopes
                -- A fallback appearance refresh may already contain a prepared
                -- node while the current policy decision is still uncommitted.
                if not V.equal(row.pair_scopes, committed_pairs) then row.active_pair_scopes = nil end
                if not V.equal(row.pair_defaults, committed_defaults) then row.active_pair_defaults = nil end
                if not V.equal(row.action_scopes, committed_actions) then row.active_action_scopes = nil end
                row.pair_scopes = V.copy(committed_pairs)
                row.pair_defaults = V.copy(committed_defaults)
                row.action_scopes = V.copy(committed_actions)
                if previous and previous.on == row.on and previous.auto == row.auto then
                    row.change = V.copy(previous.change)
                    local manual = previous.player_change
                    if manual and (not manual.scope or manual.scene_revision == session.revision) then
                        row.player_change = V.copy(manual)
                    end
                end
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

function M.modes(session, id, participant, mode, scope, change, player_change)
    assert(mode=="auto" or mode=="on" or mode=="off", "Invalid participant policy mode")
    local state = (session.node._participant_policy_state or {})[id]
    assert(state and (state.visible or scope and scope.default) and state.participants[participant],
        "participant_policy_unavailable")
    local all = V.copy(session.participant_policy_modes or {})
    all[id] = all[id] or {}
    local previous = all[id][participant]
    local choice = type(previous) == "table" and previous or {mode=previous}
    if scope and scope.default then
        local defaults = choice.pair_defaults or {}
        defaults[scope.other_id] = {mode=mode,change=V.copy(change)}
        choice.pair_defaults = defaults
        all[id][participant] = choice
    elseif scope and (not scope.action or player_change) then
        local agreements = choice.pair_scopes or {}
        local actions = choice.action_scopes or {}
        agreements[scope.other_id], actions[scope.other_id] = nil, nil
        if mode ~= "auto" then
            local entry = {mode=mode,change=V.copy(change),player_change=V.copy(player_change)}
            if scope.action or scope.lead_in then
                entry.action = scope.action
                actions[scope.other_id] = entry
            else
                agreements[scope.other_id] = entry
            end
        end
        local legacy = choice.scope and choice.scope.other_id ~= scope.other_id and choice.scope or nil
        all[id][participant] = {pair_scopes=next(agreements) and agreements or nil,
            action_scopes=next(actions) and actions or nil, pair_defaults=choice.pair_defaults,
            scope=legacy, mode=legacy and choice.mode or nil}
    elseif scope then
        -- A legacy action-scoped delegate still owns one explicit action at a
        -- time. Keep other partners' committed choices beside that scope.
        local agreements, actions = choice.pair_scopes or {}, choice.action_scopes or {}
        agreements[scope.other_id], actions[scope.other_id] = nil, nil
        all[id][participant] = {mode=mode,scope=scope,pair_defaults=choice.pair_defaults,
            pair_scopes=next(agreements) and agreements or nil, action_scopes=next(actions) and actions or nil}
    elseif choice.pair_defaults then
        all[id][participant] = {mode=mode ~= "auto" and mode or nil,pair_defaults=choice.pair_defaults}
    else
        all[id][participant] = mode ~= "auto" and mode or nil
    end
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
