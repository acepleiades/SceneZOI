package.path = "modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;" .. package.path
local P = require("SceneZOI.ParticipantPolicies")
local Protocol = require("SceneZOI.Protocol")
local V = require("SceneZOI.DataValidation")
local function compile(rule)
    return P.compile({by_kind={participant_policy={{source="test",owner="test",data=rule}}}},
        {actions={fellatio={},vaginal_sex={}}})
end
local rule = {schema_version=1,id="test.external",addon_id="test",body="male",rating="EXPLICIT",
    actions={fellatio="target",vaginal_sex="actor"},variant_id="test.variant"}
local definitions, warnings = compile(rule)
assert(#warnings==0 and definitions[rule.id])
assert(not P.can_delegate(definitions[rule.id],"test.delegate"))
local delegating = V.copy(rule); delegating.delegates={"test.delegate"}
local compiled = compile(delegating)
assert(P.can_delegate(compiled[rule.id],"test.delegate") and not P.can_delegate(compiled[rule.id],"test.foreign"))
for _,bad in ipairs({false, "test.delegate", {[2]="test.delegate"}, {"test.delegate","test.delegate"}, {"bad id"}}) do
    delegating.delegates=bad
    local invalid, errors = compile(delegating)
    assert(not invalid[rule.id] and #errors==1)
end
local people={{id="11",role="first",body="male"},{id="12",role="second",body="male"},
    {id="13",role="other",body="female"}}
local session={participants=people}
local function resolve(rating,actions,modes)
    local node={id="test.scene",content_rating=rating,actions=actions,participants={}}
    local candidates=P.resolve(node,people,definitions,nil,session,modes)
    session.node=node
    local state=P.snapshot(session)[rule.id]
    assert(state and not state.participants["13"])
    return state,candidates
end
local state,selected=resolve("GENERAL",{})
assert(not state.visible and not next(selected))
assert(state.participants["11"].name=="11")
people[1].task_name="11"
people[1].outfit_name=Protocol.encode("Íris Test")
assert(P.snapshot(session)[rule.id].participants["11"].name=="Íris Test")
state,selected=resolve("EXPLICIT",{{type="fellatio",actor="other",target="first"}})
assert(state.visible and state.participants["11"].on and not state.participants["12"].on)
assert(selected["11"].body_region[1].variant_id==rule.variant_id and not selected["12"])
P.enter(session)
state,selected=resolve("EXPLICIT",{{type="vaginal_sex",actor="second",target="other",performer="other"}})
assert(not state.participants["11"].on and state.participants["12"].on and not selected["11"] and selected["12"])
P.enter(session)
state=P.snapshot(session)[rule.id]
assert(state.participants["11"].policy_revision==1 and state.participants["12"].policy_revision==1)
session.participant_policy_modes=P.modes(session,rule.id,"11","on")
state=resolve("GENERAL",{})
assert(state.visible and state.participants["11"].on and not state.participants["11"].auto)
session.participant_policy_modes=P.modes(session,rule.id,"11","auto")
state=resolve("GENERAL",{})
assert(state.visible and not state.participants["11"].on and state.participants["11"].auto)
state,selected=resolve("EXPLICIT",{{type="fellatio",actor="other",target="first"}})
P.reject(session,selected["11"].body_region[1].key,people[1],"injected failure")
state,selected=resolve("EXPLICIT",{{type="fellatio",actor="other",target="first"}})
assert(state.participants["11"].visual_status=="preparation_failed" and not selected["11"])
session={participants=people}
state=resolve("GENERAL",{})
assert(not state.visible and state.participants["11"].auto)
state=resolve("EXPLICIT",{})
P.enter(session)
local scoped = P.scope(session, rule, "11", {action="vaginal_sex",other_id="13"})
assert(not pcall(P.scope, session, rule, "11", {action="vaginal_sex",other_id="11"}))
assert(not pcall(P.scope, session, rule, "11", {action="unrelated",other_id="13"}))
session.participant_policy_modes=P.modes(session,rule.id,"11","off",scoped)
state=resolve("EXPLICIT",{})
assert(state.participants["11"].scope.other_id=="13" and state.participants["11"].auto and not state.participants["11"].on)
P.commit(session,rule.id,"11",{addon_id="test.delegate",request_id="scoped"})
state=resolve("EXPLICIT",{{type="vaginal_sex",actor="first",target="other"}})
P.enter(session)
state=P.snapshot(session)[rule.id]
assert(not state.participants["11"].auto and not state.participants["11"].on and state.participants["11"].change.request_id=="scoped")
state=resolve("EXPLICIT",{{type="vaginal_sex",actor="first",target="second"}})
assert(state.participants["11"].auto and state.participants["11"].on)
state=resolve("EXPLICIT",{{type="vaginal_sex",actor="first",target="other"},{type="fellatio",actor="other",target="first"}})
assert(state.participants["11"].auto and state.participants["11"].on)
session.participant_policy_modes=P.modes(session,rule.id,"11","on")
state=resolve("EXPLICIT",{{type="vaginal_sex",actor="first",target="other"}})
assert(state.participants["11"].on and not state.participants["11"].scope)

session={participants=people}
local first_to_other={type="vaginal_sex",actor="first",target="other"}
local first_with_other={type="fellatio",actor="other",target="first"}
local second_to_first={type="fellatio",actor="second",target="first"}
local unrelated={type="fellatio",actor="first",target="second"}
local pair_scope=P.scope(session,rule,"11",{other_id="13"})
assert(not pcall(P.scope,session,rule,"11",{}))
assert(not pcall(P.scope,session,rule,"11",{other_id="99"}))
assert(not pcall(P.scope,session,rule,"11",{other_id="11"}))
local function row(actions,rating)
    return resolve(rating or "EXPLICIT",actions).participants["11"]
end
local function agreement(other,mode,request)
    local receipt={addon_id="test.delegate",request_id=request}
    session.participant_policy_modes=P.modes(session,rule.id,"11",mode,{other_id=other},receipt)
    return receipt
end
local initial=row({first_with_other})
assert(initial.on and initial.auto and not initial.pair_scopes)
P.enter(session)
local first_agreement=agreement(pair_scope.other_id,"off","first")
local pending=row({first_with_other})
assert(not pending.pair_scopes and not pending.active_pair_scopes, "Prepared changes cannot publish a new receipt")
P.commit(session,rule.id,"11",first_agreement)
for _,actions in ipairs({{first_with_other},{first_to_other},{first_with_other,first_to_other},{first_to_other,unrelated}}) do
    local applied=row(actions)
    assert(not applied.on and not applied.auto and applied.active_pair_scopes["13"])
    assert(applied.pair_scopes["13"].mode=="off" and applied.pair_scopes["13"].change.request_id=="first")
    applied.pair_scopes["13"].change.request_id="edited"
end
local mixed=row({first_with_other,second_to_first})
assert(mixed.on and mixed.auto and mixed.pair_scopes["13"] and not mixed.active_pair_scopes)
local ambiguous=row({first_with_other,{type="fellatio",target="first"}})
assert(ambiguous.on and ambiguous.auto and not ambiguous.active_pair_scopes)
local dormant=row({unrelated},"GENERAL")
assert(not dormant.on and dormant.auto and dormant.pair_scopes["13"] and not dormant.active_pair_scopes)

local second_agreement=agreement("12","on","second")
row({second_to_first})
P.commit(session,rule.id,"11",second_agreement)
local changed=row({second_to_first})
assert(changed.on and not changed.auto and changed.active_pair_scopes["12"] and not changed.active_pair_scopes["13"])
assert(changed.pair_scopes["12"].change.request_id=="second" and changed.pair_scopes["13"].change.request_id=="first")
mixed=row({first_with_other,second_to_first})
assert(mixed.on and mixed.auto and not mixed.active_pair_scopes, "Mixed decisions return the wearer to AUTO")
local third_agreement=agreement("12","off","third")
row({first_with_other,second_to_first})
P.commit(session,rule.id,"11",third_agreement)
local shared=row({first_with_other,second_to_first})
assert(not shared.on and not shared.auto and shared.active_pair_scopes["12"] and shared.active_pair_scopes["13"])
assert(shared.pair_scopes["12"].change.request_id=="third" and shared.pair_scopes["13"].change.request_id=="first")
assert(not row({first_to_other}).on)
for _,mode in ipairs({"on","off","auto"}) do
    agreement("13","off","replaced")
    row({first_to_other})
    P.commit(session,rule.id,"11")
    session.participant_policy_modes=P.modes(session,rule.id,"11",mode)
    row({first_to_other})
    P.commit(session,rule.id,"11")
    local cleared=P.snapshot(session)[rule.id].participants["11"]
    assert(not cleared.pair_scopes and not cleared.active_pair_scopes, "Owner mode must clear all pair receipts")
end
session={participants=people,revision=1}
local partner_default = P.scope(session,rule,"11",{other_id="13",default=true})
assert(not pcall(P.scope,session,rule,"11",{other_id="13",default=false}))
assert(not pcall(P.scope,session,rule,"11",{other_id="13",default=true,action="vaginal_sex"}))
local default_receipt = {addon_id="test.default",request_id="default"}
local function set_default(actions, rating, scope, mode, receipt)
    local previous = row(actions,rating)
    local expected = {expected_revision=1,expected_policy_revision=previous.policy_revision,
        expected_on=previous.on,expected_auto=previous.auto}
    P.check_expected(session,rule.id,"11",expected,scope)
    session.participant_policy_modes = P.modes(session,rule.id,"11",mode,scope,receipt)
    local prepared = row(actions,rating)
    assert(not prepared.active_pair_defaults and not (prepared.pair_defaults and
        prepared.pair_defaults[scope.other_id]), "A prepared default cannot publish its receipt")
    P.commit(session,rule.id,"11",nil,nil,true)
    return P.snapshot(session)[rule.id].participants["11"]
end

local early_default = set_default({},"GENERAL",partner_default,"off",default_receipt)
assert(early_default.auto and not early_default.active_pair_defaults and not early_default.change)
assert(early_default.pair_defaults["13"].change.request_id=="default")
for _,actions in ipairs({{first_with_other},{first_to_other},{first_with_other,first_to_other}}) do
    local default = row(actions)
    P.enter(session)
    assert(not default.on and default.auto and default.active_pair_defaults["13"])
    assert(not default.active_pair_scopes, "A default is not an explicit agreement")
end
assert(row({second_to_first}).on)
assert(row({first_with_other,second_to_first}).on, "A single default cannot affect a different contact")
assert(row({first_with_other,{type="fellatio",target="first"}}).on)

local shared_default = set_default({first_with_other,second_to_first},"EXPLICIT",
    P.scope(session,rule,"11",{other_id="12",default=true}),"off",{addon_id="test.default",request_id="shared"})
assert(not shared_default.on and shared_default.auto and shared_default.active_pair_defaults["12"]
    and shared_default.active_pair_defaults["13"])

session.participant_policy_modes=P.modes(session,rule.id,"11","on",scoped,{addon_id="test.explicit",request_id="legacy"})
row({first_to_other,second_to_first})
P.commit(session,rule.id,"11")
assert(row({first_to_other,second_to_first}).on, "A legacy scoped protect choice takes precedence over mixed defaults")
assert(not row({first_with_other}).on, "A vaginal-only choice leaves the oral default available")

local explicit_receipt = agreement("13","on","explicit")
row({first_to_other})
P.commit(session,rule.id,"11",explicit_receipt)
local explicit_on = row({first_to_other})
assert(explicit_on.on and not explicit_on.auto and explicit_on.active_pair_scopes["13"]
    and not explicit_on.active_pair_defaults)
assert(explicit_on.pair_defaults["13"].change.request_id=="default")

local manual = {participant_id="11",toggle="enabled",mode="on",previous_on=false}
session.participant_policy_modes=P.modes(session,rule.id,"11","on")
row({first_to_other})
P.commit(session,rule.id,"11",nil,manual)
local manual_on = row({first_to_other})
assert(manual_on.on and not manual_on.auto and manual_on.player_change and not manual_on.active_pair_defaults)
session.participant_policy_modes=P.modes(session,rule.id,"11","auto")
row({first_to_other})
P.commit(session,rule.id,"11")
local restored_default = row({first_to_other})
assert(not restored_default.on and restored_default.auto and restored_default.active_pair_defaults["13"])
assert(not restored_default.player_change and not restored_default.pair_scopes)

session={participants=people,revision=1}
for _,scope in ipairs({false, pair_scope, scoped}) do
    row({first_to_other})
    local change = {addon_id="test.explicit",request_id="protected"}
    session.participant_policy_modes=P.modes(session,rule.id,"11","on",scope or nil,change)
    row({first_to_other})
    P.commit(session,rule.id,"11",change)
    local before = row({first_to_other})
    local dormant_default = set_default({first_to_other},"EXPLICIT",partner_default,"off",default_receipt)
    assert(dormant_default.on and not dormant_default.auto and not dormant_default.active_pair_defaults)
    assert(dormant_default.change.request_id=="protected" and dormant_default.policy_revision==before.policy_revision)
    assert(dormant_default.pair_defaults["13"].mode=="off")
    session={participants=people,revision=1}
end
do
    local modern = V.copy(rule)
    modern.actions.anal_sex = "actor"
    modern.player_scope = {pair_actions={"vaginal_sex"},on="pair",off="by_action"}
    local function compile_modern(candidate)
        return P.compile({by_kind={participant_policy={{source="test",owner="test",data=candidate}}}},
            {actions={fellatio={},vaginal_sex={},anal_sex={}}})
    end
    local modern_definitions, errors = compile_modern(modern)
    assert(modern_definitions[rule.id] and #errors == 0)
    for _, invalid_scope in ipairs({true, {}, {pair_actions={"vaginal_sex"}}, {on="pair",off="by_action",pair_actions={"kiss"}}, {on="pair",off="by_action",pair_actions={"vaginal_sex","vaginal_sex"}}}) do
        local invalid = V.copy(modern)
        invalid.player_scope = invalid_scope
        local rejected, warnings = compile_modern(invalid)
        assert(not rejected[rule.id] and #warnings == 1)
    end
    local modern_people = {{id="21",role="wearer",body="male"}, {id="22",role="first",body="female"},
        {id="23",role="second",body="female"}}
    local modern_session = {participants=modern_people,revision=0}
    local oral = {type="fellatio",actor="first",target="wearer"}
    local other_oral = {type="fellatio",actor="second",target="wearer"}
    local anal = {type="anal_sex",actor="wearer",target="first"}
    local vaginal = {type="vaginal_sex",actor="wearer",target="first"}
    local other_vaginal = {type="vaginal_sex",actor="wearer",target="second"}
    local function current()
        return P.snapshot(modern_session)[rule.id].participants["21"]
    end
    local function resolve_current()
        P.resolve(modern_session.node, modern_people, modern_definitions, nil, modern_session)
    end
    local function enter(actions, rating)
        modern_session.revision = modern_session.revision + 1
        modern_session.node = {id="test.modern",content_rating=rating or "EXPLICIT",actions=actions,participants={}}
        resolve_current()
        P.enter(modern_session)
        return current()
    end
    local function click(mode, chooser, toggle, attachment_refresh)
        local player_change = {participant_id=chooser or "21",toggle=toggle or "enabled",
            mode=mode,previous_on=current().on}
        local scope = P.player_change_scope(modern_session, modern, "21", mode, player_change)
        modern_session.participant_policy_modes =
            P.modes(modern_session, rule.id, "21", mode, scope, nil, player_change)
        local old = current().player_change
        resolve_current()
        local pending = current().player_change
        assert(V.equal(old, pending) or not pending, "Preparing a mesh must never publish the new receipt")
        if attachment_refresh then modern_session.revision = modern_session.revision + 1 end
        P.commit(modern_session, rule.id, "21", nil, player_change)
        return current(), player_change
    end
    local function delegate(other_id, mode, default)
        local change = {addon_id="test.delegate",request_id=other_id}
        modern_session.participant_policy_modes =
            P.modes(modern_session, rule.id, "21", mode, {other_id=other_id,default=default}, change)
        resolve_current()
        P.commit(modern_session, rule.id, "21", change, nil, default)
        return current()
    end

    assert(enter({oral}).player_contact.other_id=="22")
    local removed, receipt = click("off", "22")
    assert(not removed.on and removed.active_action_scopes["22"] and not removed.active_pair_scopes)
    assert(receipt.scope.action=="fellatio" and receipt.id==removed.player_change.id
        and receipt.id==removed.action_scopes["22"].player_change.id)
    local next_action = enter({anal})
    assert(not next_action.on and next_action.active_action_scopes["22"] and not next_action.player_change,
        "Changing non-pair actions keeps the exact partner's pending choice without replaying the click")
    local other_partner = enter({other_vaginal})
    assert(other_partner.on and other_partner.auto and other_partner.action_scopes["22"].player_change.id==receipt.id)
    local pair_boundary = enter({vaginal})
    assert(pair_boundary.on and pair_boundary.auto and pair_boundary.action_scopes["22"] and not pair_boundary.active_action_scopes)
    assert(enter({oral, other_oral}).on and current().player_contact==false)
    assert(not pcall(P.player_change_scope, modern_session, modern, "21", "off", {participant_id="21"}))
    assert(enter({oral,{type="fellatio",target="wearer"}}).on and current().player_contact==false)
    enter({vaginal})
    assert(not pcall(P.player_change_scope, modern_session, modern, "21", "off", {participant_id="23"}))
    local first, first_receipt = click("off", nil, nil, true)
    assert(not first.on and first.active_pair_scopes["22"] and not first.action_scopes
        and first.pair_scopes["22"].player_change.id==first_receipt.id and first_receipt.scope.action==nil)
    assert(first.player_change.id == first_receipt.id and first.player_change.scene_revision == modern_session.revision,
        "An in-place attachment refresh must publish the committed click at the new revision")
    assert(enter({other_vaginal}).on)
    local second, second_receipt = click("off", "23")
    assert(not second.on and second.pair_scopes["22"].player_change.id==first_receipt.id
        and second.pair_scopes["23"].player_change.id==second_receipt.id)
    assert(enter({vaginal,other_vaginal}).on==false and current().player_contact==false,
        "Matching deliberate choices can cover a mixed-contact scene without enabling an ambiguous button")
    assert(enter({oral}).on==false)
    local restored = click("on", "22")
    assert(restored.on and restored.pair_scopes["22"].mode=="on" and restored.pair_scopes["23"].mode=="off")
    assert(enter({vaginal,other_vaginal}).on)
    enter({vaginal})
    delegate("22","off",true)
    local automatic = click("auto", "21", "auto")
    assert(not automatic.on and automatic.auto and not automatic.pair_scopes["22"]
        and automatic.pair_scopes["23"].player_change.id==second_receipt.id)
    enter({vaginal})
    local delegated = delegate("22","on")
    assert(delegated.pair_scopes["22"].change.request_id=="22" and delegated.pair_scopes["23"].player_change)
    assert(enter({other_oral}).on==false and not current().player_change)
    assert(enter({}, "GENERAL").player_contact==false, "A group lead-in cannot guess the wearer's partner")

    table.remove(modern_people)
    local handjob = {type="handjob",actor="first",target="wearer"}
    enter({handjob})
    local auto = click("auto", "22", "auto")
    assert(not auto.on and auto.auto and auto.player_contact.lead_in)
    local forced = click("on", "22")
    assert(forced.on and not forced.auto and forced.active_pair_scopes["22"])
    assert(enter({oral}).on and not current().auto)
    for _, rating in ipairs({"GENERAL", "SUGGESTIVE"}) do
        local idle = enter({}, rating)
        assert(not idle.on and idle.player_contact==false and idle.pair_scopes["22"].mode=="on")
        assert(not pcall(P.player_change_scope, modern_session, modern, "21", "off", {participant_id="21"}))
    end
    assert(enter({handjob}).on and not current().auto, "The pair's manual ON resumes in an explicit scene")
    local removed_in_lead_in, lead_in_click = click("off", "22")
    assert(not removed_in_lead_in.on and not removed_in_lead_in.auto and removed_in_lead_in.active_action_scopes["22"])
    assert(lead_in_click.scope.lead_in and lead_in_click.scope.action == nil and not removed_in_lead_in.pair_scopes["22"])
    assert(not enter({oral}).on and not current().auto)
    enter({vaginal})
    assert(current().auto and current().active_pair_defaults["22"] and not current().active_action_scopes,
        "Lead-in OFF leaves the coital decision to the normal policy and any authorized delegate")
    enter({handjob})
    local reset = click("auto", "21", "auto")
    assert(reset.auto and not reset.on and not reset.action_scopes and reset.pair_defaults["22"].mode == "off")
    assert(enter({oral}).auto and not current().on, "AUTO restores the partner's delegated default")
    assert(enter({{type="fellatio",target="wearer"}}).player_contact == false,
        "Missing contact endpoints cannot fall back to the roster")

    modern.player_scope.on, modern.player_scope.off = "by_action", "pair"
    modern_definitions, errors = compile_modern(modern)
    assert(modern_definitions[rule.id] and #errors == 0)
    modern_session = {participants=modern_people,revision=0}
    enter({handjob})
    local limited, narrow = click("on")
    assert(limited.on and narrow.scope.lead_in and limited.active_action_scopes["22"])
    assert(enter({oral}).on and not current().auto)
    assert(enter({vaginal}).on and current().auto, "Reverse ON yields to the rule at the boundary")
    enter({oral})
    local wide, wide_receipt = click("off")
    assert(not wide.on and not wide_receipt.scope.action and wide.active_pair_scopes["22"])
    assert(not enter({vaginal}).on and not current().auto, "Reverse OFF follows the pair across actions")
    modern_people[3] = {id="23",role="second",body="female"}
    assert(enter({other_vaginal}).on and current().auto and current().pair_scopes["22"])
    assert(enter({vaginal,other_vaginal}).on and current().player_contact == false)
    enter({vaginal})
    assert(click("auto").auto and not current().pair_scopes)
    modern.player_scope.off = "unknown"
    assert(not compile_modern(modern)[rule.id])
end
do
    local Rules = require("SceneZOI.ParticipantAutoRules")
    local scoped = V.copy(rule)
    scoped.auto_on, scoped.auto_rules = {"vaginal_sex"}, true
    definitions = compile(scoped)
    session = {participants=people,token="session.one"}
    local first = {type="vaginal_sex",actor="first",target="other"}
    local second = {type="vaginal_sex",actor="second",target="other"}
    local extra = {type="fellatio",actor="second",target="first"}
    local function suggest(key, fields)
        fields.policy_id, fields.rule_id = scoped.id, "coverage"
        assert(Rules.set(key,key,scoped,fields))
    end
    suggest("effect", {priority=200,mode="off",partner_id="13",wearer_id="11",session_id=session.token})
    local function both() return resolve("EXPLICIT",{first,second}).participants end
    local pair = both()
    assert(not pair["11"].on and pair["12"].on and pair["11"].auto)
    assert(pair["11"].auto_by_partner["13"].vaginal_sex.addon_id=="effect")
    assert(not resolve("EXPLICIT",{first,extra}).participants["11"].on)
    suggest("event",{priority=100,mode="on"})
    local active = resolve("EXPLICIT",{first,extra}).participants["11"]
    assert(active.on and active.auto and active.auto_by_partner["12"].fellatio.addon_id=="event",
        "One contact with AUTO ON must retain a shared mesh")
    assert(not resolve("GENERAL",{first,extra}).participants["11"].on)
    session.token = "session.two"
    assert(both()["11"].on, "A rule for the other session leaked")
    suggest("trait",{priority=50,mode="off",participant_id="13",flags={"test.exempt"},actions={"vaginal_sex"}})
    assert(both()["12"].auto_by_partner["13"].vaginal_sex.flags["test.exempt"])
    assert(Rules.release("event"))
    assert(not both()["11"].on and not both()["12"].on)
    Rules.reset()

    -- The SDK accepts 32 participants. A global recommendation should not
    -- overflow its inbound JSON limit by enumerating every hypothetical pair.
    local group, actions = {}, {}
    for i=1,32 do
        group[i]={id=tostring(i),role="p"..i,body="male"}
        if i%2==0 then actions[#actions+1]={type="fellatio",actor="p"..(i-1),target="p"..i} end
    end
    local scene={id="test.large",content_rating="EXPLICIT",actions=actions}
    suggest("event",{priority=100,mode="on"})
    P.resolve(scene, group, definitions)
    local snapshot = P.snapshot({node=scene,participants=group})
    assert(snapshot[rule.id].participants["2"].on and not snapshot[rule.id].participants["1"].on)
    assert(#require("SceneZOI.Json").encode(snapshot) < 20000)
    Rules.reset()
end
print("Participant policies passed: directed scope, independent partners and wearers, exact player receipts, ambiguity, reset and cosmetic recovery.")
