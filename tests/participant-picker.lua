-- Validate selection independently of the renderer and any group membership.
package.path="modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;"..package.path
local J=require("SceneZOI.Json")
local R=require("SceneZOIStarter.PickerRules")
local function rejects(fn,...)assert(not pcall(fn,...),"Invalid choice accepted")end
local rows,actors={},{}
for _,id in ipairs({"1","2","3","4"})do
    rows[#rows+1]={id=id,name="Test "..id};actors[id]={id=id}
end
local function prepare(args)return R.prepare(R.request(args,"1"),"1",rows,actors)end
local invite={mode="roster",self="required",candidate_ids={"1","2","3"},min=2,max=2,disabled={["3"]="Busy"}}
local state=prepare(invite)
assert(#state.model.people==3 and state.model.initial_ids[1]=="1")
assert(R.confirm(state,{"1","2"}).outcome=="confirmed")
for _,ids in ipairs({{},{"1"},{"2","1"},{"1","3"},{"1","4"},{"1","2","3"},{"1","1"}})do rejects(R.confirm,state,ids)end
local empty=prepare({mode="roster",self="excluded",candidate_ids=J.array(),min=1,max=2})
assert(J.encode(empty.model.people)=="[]" and J.encode(empty.model.candidate_ids)=="[]")
rejects(R.confirm,empty,{"2"})
rejects(prepare,{mode="roster",self="required",min=1,max=2,candidate_ids={"2"}})
rejects(prepare,{mode="roster",self="excluded",min=1,max=2,candidate_ids={"1"}})
rejects(prepare,{mode="roster",self="optional",min=1,max=2,candidate_ids={"1","1"}})
rejects(prepare,{mode="roster",self="optional",min=1,max=2,candidate_ids={"1"},debug=true})
local debugState=R.prepare({debug=true,mode="roster",self="optional",min=1,max=3,initial_ids={"1"}},"1",rows,actors)
assert(#debugState.model.people==4 and table.concat(R.confirm(debugState,{"4","3"}).participants,"+")=="4+3")
local roles={mode="roles",candidate_ids={"1","2","3","4"},slots={
    {role="guide",label="Guide",locked_id="1"},
    {role="guest",label="Guest",candidate_ids={"2","3"}},
    {role="host",label="Host",candidate_ids={"2","4"}}}}
local cast=prepare(roles)
local result=R.confirm(cast,{"1","3","2"})
assert(result.bindings.guest=="3" and result.bindings.host=="2")
rejects(R.confirm,cast,{"1","2","2"})
rejects(R.confirm,cast,{"3","2","4"})
rejects(R.confirm,cast,{"1","4","2"})
roles.slots[2].locked_id="1";rejects(prepare,roles)
roles.slots[2].locked_id=nil
package.loaded["SceneZOI.Catalog"]={get_snapshot=function()return {nodes={photo={participants={guide={},guest={only="3"},host={}}}}}end}
package.loaded["SceneZOI.Traits"]={capture=function(a)return a end,matches=function(role,a)return not role.only or role.only==a.id end}
roles.scene_id="photo"
local named=prepare(roles)
assert(table.concat(named.model.slots[2].candidate_ids,"+")=="3")
rejects(R.confirm,named,{"1","2","4"})
assert(R.confirm(named,{"1","3","4"}).bindings.host=="4")
package.loaded["SceneZOI.Localization"]={text=function(s)return "Translated "..s end}
rows[1].ghost,rows[4].ghost=true,true
local ghost=R.prepare({debug=true,mode="roster",self="optional",min=1,max=3,initial_ids={"1"}},"1",rows,actors)
assert(#ghost.model.people==4 and J.encode(ghost.model.initial_ids)=="[]")
assert(ghost.model.disabled["1"]=="Translated Ghosts cannot join a debug scene.")
rejects(R.confirm,ghost,{"1"})
rejects(R.confirm,ghost,{"2","4"})
assert(R.confirm(ghost,{"2","3"}).outcome=="confirmed")
assert(R.confirm(prepare(invite),{"1","2"}).outcome=="confirmed")
print("Participant picker passed: disabled ghosts, immutable caller filters, control policy, roles and authored constraints.")
