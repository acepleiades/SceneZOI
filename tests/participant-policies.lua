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
print("Participant policies passed: pre-entry directed actions, independent wearers, session visibility, override reset and cosmetic recovery.")
