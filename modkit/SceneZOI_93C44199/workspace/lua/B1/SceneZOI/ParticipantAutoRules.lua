-- Automatic recommendations are scoped to the registering integration lease.
-- Explicit choices and the committed appearance stay with ParticipantPolicies.
local V = require("SceneZOI.DataValidation")
local M = {}
local policies = {} -- policy ID -> integration key -> rule ID -> compiled rule

local function identifiers(list, maximum, supported)
    local set = {}
    for _, id in ipairs(V.array(list, maximum)) do
        V.id(id)
        assert(not set[id], "Duplicate automatic policy entry")
        assert(not supported or supported[id], "Unsupported participant policy action")
        set[id] = true
    end
    return set
end

function M.validate(policy)
    if policy.auto_on ~= nil then identifiers(policy.auto_on, 32, policy.actions) end
    if policy.auto_rules ~= nil then V.boolean(policy.auto_rules) end
end

local function check(policy, args)
    assert(policy and policy.auto_rules == true and policy.id == V.id(args.policy_id),
        "participant_policy_unavailable")
    V.id(args.rule_id)
end

local function prepare(addon_id, policy, args)
    V.fields(args, {"policy_id","rule_id","mode","priority","actions","flags",
        "wearer_id","partner_id","participant_id","session_id"}, {"policy_id","rule_id","mode","priority"})
    check(policy, args)
    assert(args.mode == "on" or args.mode == "off", "Invalid automatic policy mode")
    V.number(args.priority, 1, 1000, true)
    if args.session_id ~= nil then V.name(args.session_id) end
    for _, field in ipairs({"wearer_id","partner_id","participant_id"}) do
        local id = args[field]
        assert(id == nil or type(id) == "string" and id:match("^[1-9]%d*$"), "Invalid participant ID")
    end
    local rule = {addon_id=addon_id, rule_id=args.rule_id, session_id=args.session_id,
        wearer_id=args.wearer_id, partner_id=args.partner_id, participant_id=args.participant_id,
        priority=args.priority, on=args.mode == "on"}
    assert(not rule.wearer_id or rule.wearer_id ~= rule.partner_id, "Expected distinct participants")

    -- An either-side filter plus a different fixed Zoi identifies a directed pair.
    -- Redundant filters must not confer additional priority.
    local either = rule.participant_id
    if either and (rule.wearer_id or rule.partner_id) then
        if either ~= rule.wearer_id and either ~= rule.partner_id then
            assert(not (rule.wearer_id and rule.partner_id), "Conflicting participant IDs")
            rule.wearer_id = rule.wearer_id or either
            rule.partner_id = rule.partner_id or either
        end
        rule.participant_id = nil
    end
    if args.flags ~= nil then
        rule.flags = identifiers(args.flags, 16)
        assert(next(rule.flags), "Empty automatic policy flags")
    end
    local count = 0
    for _ in pairs(policy.actions) do count = count + 1 end
    if args.actions ~= nil then
        rule.actions = identifiers(args.actions, 32, policy.actions)
        assert(next(rule.actions), "Empty automatic policy actions")
    end
    rule.action_count = rule.actions and #args.actions or count
    rule.specificity = (rule.session_id and 1 or 0) + (rule.wearer_id and 1 or 0)
        + (rule.partner_id and 1 or 0) + (rule.participant_id and 1 or 0)
        + (rule.action_count < count and 1 or 0)
    return rule
end

function M.set(key, addon_id, policy, args)
    local rule = prepare(addon_id, policy, args)
    local owners = policies[policy.id] or {}
    local rules = owners[key] or {}
    if V.equal(rules[rule.rule_id], rule) then return false end
    if not rules[rule.rule_id] then
        local size = 0
        for _ in pairs(rules) do size = size + 1 end
        assert(size < 256, "Automatic policy rule limit exceeded")
    end
    rules[rule.rule_id] = rule
    owners[key] = rules
    policies[policy.id] = owners
    return true
end

function M.remove(key, policy, args)
    V.fields(args, {"policy_id","rule_id"}, {"policy_id","rule_id"})
    check(policy, args)
    local owners = policies[policy.id]
    local rules = owners and owners[key]
    if not rules or not rules[args.rule_id] then return false end
    rules[args.rule_id] = nil
    if not next(rules) then owners[key] = nil end
    if not next(owners) then policies[policy.id] = nil end
    return true
end

function M.release(key)
    local changed = false
    for id, owners in pairs(policies) do
        if owners[key] then
            owners[key], changed = nil, true
            if not next(owners) then policies[id] = nil end
        end
    end
    return changed
end

function M.end_session(session_id, owner)
    if not session_id then return false end
    local changed = false
    for id, owners in pairs(policies) do
        for key, rules in pairs(owners) do
            for name, rule in pairs(rules) do
                if rule.session_id == session_id and (not owner or key == owner) then
                    rules[name], changed = nil, true
                end
            end
            if not next(rules) then owners[key] = nil end
        end
        if not next(owners) then policies[id] = nil end
    end
    return changed
end

function M.reset()
    local changed = next(policies) ~= nil
    policies = {}
    return changed
end

local function wins(a, b)
    if not b then return true end
    if a.priority ~= b.priority then return a.priority > b.priority end
    if a.specificity ~= b.specificity then return a.specificity > b.specificity end
    if (a.participant_id == nil) ~= (b.participant_id == nil) then return not a.participant_id end
    if a.action_count ~= b.action_count then return a.action_count < b.action_count end
    if a.on ~= b.on then return a.on end
    if a.addon_id ~= b.addon_id then return a.addon_id < b.addon_id end
    return a.rule_id < b.rule_id
end

function M.resolve(policy, session_id, wearer_id, partner_id, action)
    if not policy.actions[action] then return {on=false} end
    local owners = policy.auto_rules and policies[policy.id]
    local winner, flags
    if owners then
        for _, rules in pairs(owners) do
            for _, rule in pairs(rules) do
                if (not rule.session_id or rule.session_id == session_id)
                    and (not rule.wearer_id or rule.wearer_id == wearer_id)
                    and (not rule.partner_id or rule.partner_id == partner_id)
                    and (not rule.participant_id or rule.participant_id == wearer_id or rule.participant_id == partner_id)
                    and (not rule.actions or rule.actions[action]) then
                    if wins(rule, winner) then winner = rule end
                    -- Independent facts remain true when a higher priority rule changes the switch.
                    if rule.flags then
                        flags = flags or {}
                        for id in pairs(rule.flags) do flags[id] = true end
                    end
                end
            end
        end
    end
    if winner then
        return {on=winner.on, addon_id=winner.addon_id, rule_id=winner.rule_id, flags=flags}
    end
    if policy.auto_on == nil then return {on=true} end
    for _, id in ipairs(policy.auto_on) do
        if action == id then return {on=true} end
    end
    return {on=false}
end

return M
