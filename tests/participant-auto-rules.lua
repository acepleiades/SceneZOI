package.path = "modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;" .. package.path
local Rules = require("SceneZOI.ParticipantAutoRules")
local V = require("SceneZOI.DataValidation")
local policy = {id="example.badge", actions={dance="actor",sing="target",wave="actor"},
    auto_on={"dance"}, auto_rules=true}
local function resolve(action, wearer, partner, session)
    return Rules.resolve(policy, session or "session-a", wearer or "11", partner or "22", action)
end
local function set(key, mode, priority, scope)
    local args = V.copy(scope or {})
    args.policy_id, args.rule_id = policy.id, args.rule_id or "shared"
    args.mode, args.priority = mode, priority
    return Rules.set(key, key:match("^[^|]+"), policy, args)
end
local function remove(key, id)
    return Rules.remove(key, policy, {policy_id=policy.id,rule_id=id or "shared"})
end

-- Old declarations enable every supported action. An empty list enables none.
Rules.validate(policy)
assert(resolve("dance").on and not resolve("sing").on)
local legacy = {id=policy.id,actions=policy.actions}
Rules.validate(legacy)
assert(Rules.resolve(legacy, nil, "11", nil, "sing").on)
legacy.auto_on = {}
Rules.validate(legacy)
assert(not Rules.resolve(legacy, nil, "11", nil, "dance").on)
assert(not pcall(Rules.set,"a","a",legacy,{policy_id=policy.id,rule_id="x",mode="on",priority=1}))
assert(not pcall(Rules.validate,{actions=policy.actions,auto_rules="true"}))
for _, invalid in ipairs({false, "dance", {"other"}, {"sing","sing"}, {dance=true}}) do
    assert(not pcall(Rules.validate,{actions=policy.actions,auto_on=invalid}))
end

-- Global coverage, a permanent exemption and a temporary personal override.
assert(set("event", "on", 100))
assert(not set("event", "on", 100))
assert(not resolve("other").on and resolve("sing").on)
assert(set("trait", "off", 50, {participant_id="22",actions={"dance"},flags={"example.exempt"}}))
assert(set("effect", "off", 200, {wearer_id="11",flags={"example.tired"}}))
local result = resolve("dance")
assert(not result.on and result.addon_id=="effect" and result.rule_id=="shared")
assert(result.flags["example.exempt"] and result.flags["example.tired"])
result.flags["example.exempt"] = nil
assert(resolve("dance").flags["example.exempt"])
assert(not resolve("sing").flags["example.exempt"])
assert(resolve("dance","22","11").flags["example.exempt"])
assert(not resolve("dance","33","44").flags)
assert(not Rules.resolve(policy,"session-a","11",nil,"sing").on)
assert(not remove("other"))
assert(remove("effect") and not remove("effect"))
assert(resolve("dance").on and resolve("dance").flags["example.exempt"])
assert(Rules.release("event") and not Rules.release("event"))
assert(not resolve("dance").on and not resolve("sing").on)
assert(Rules.resolve(policy,"session-a","11",nil,"dance").on)
assert(resolve("dance","11","33").on)

-- Upsert moves a rule without retaining its old filters. Releasing one
-- endpoint leaves rules with the same names on a second endpoint intact.
assert(set("trait", "on", 1, {partner_id="33",actions={"sing"}}))
assert(resolve("dance").on and not resolve("dance").flags)
assert(resolve("sing","11","33").on and not resolve("sing","33","11").on)
assert(set("trait|second", "off", 1000, {session_id="session-a",participant_id="33",wearer_id="11"}))
assert(not resolve("sing","11","33").on and resolve("sing","11","33","session-b").on)
assert(resolve("dance","33","11").on and resolve("dance","11","44").on)
assert(not Rules.end_session("session-b") and Rules.end_session("session-a"))
assert(resolve("sing","11","33").on and not Rules.end_session("session-a"))
assert(Rules.reset() and not Rules.reset())

-- A directed choice beats an either-side choice at equal priority. A
-- narrower action list wins when the two rules otherwise match equally.
assert(set("either", "on", 20, {participant_id="22"}))
assert(set("partner", "off", 20, {partner_id="22"}))
assert(not resolve("dance").on and resolve("dance","22","11").on)
assert(set("list", "on", 20, {partner_id="22",actions={"dance","sing"}}))
assert(set("one", "off", 20, {partner_id="22",actions={"dance"}}))
assert(not resolve("dance").on and resolve("sing").on)
assert(Rules.reset())

-- Priority precedes specificity. Ties favor ON, then stable IDs regardless of insertion order.
for _, mode in ipairs({"off","on"}) do
    local other = mode == "off" and "on" or "off"
    assert(set(mode, mode, 100))
    assert(set(other, other, 100))
    assert(resolve("sing").on)
    assert(set("exact", "off", 100, {wearer_id="11",partner_id="22",actions={"dance","sing"}}))
    assert(not resolve("sing").on and resolve("wave").on)
    assert(set("b", "on", 100, {wearer_id="11",partner_id="22",actions={"sing"}}))
    assert(set("a", "on", 100, {wearer_id="11",partner_id="22",actions={"sing"}}))
    assert(resolve("sing").addon_id=="a")
    assert(set("override", "off", 101))
    assert(not resolve("sing").on)
    assert(Rules.reset())
end

-- Validation failures must leave the existing rule in place.
assert(set("a","on",10))
for _, bad in ipairs({
    {wearer_id=11}, {partner_id="0"}, {participant_id="01"}, {wearer_id="11",partner_id="11"},
    {wearer_id="11",partner_id="22",participant_id="33"}, {session_id=false},
    {flags={}}, {flags={"x","x"}}, {flags={"bad flag"}}, {actions={}}, {actions={"sing","sing"}},
    {actions={"missing"}}, {rule_id="bad id"}, {unsupported=true},
}) do assert(not pcall(set, "a", "off", 10, bad)) end
for _, invalid in ipairs({0,1.5,"10",1001}) do assert(not pcall(set, "a", "off", invalid)) end
assert(not pcall(set, "a", "auto", 1))
assert(not pcall(Rules.remove, "a", policy, {policy_id="unrelated",rule_id="shared"}))
assert(resolve("sing").on)
assert(Rules.reset())

-- Capacity limits only new entries, so even a full owner can replace and retire rules.
for n=1,256 do assert(set("a","on",10,{rule_id="row."..n})) end
assert(not pcall(set,"a","off",20))
assert(set("a","off",20,{rule_id="row.1"}) and not resolve("sing").on)
assert(set("b","on",25) and resolve("sing").on)
assert(Rules.release("a") and Rules.release("b") and not Rules.reset())
