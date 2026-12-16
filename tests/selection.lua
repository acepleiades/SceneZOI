package.path="modkit/SceneZOI_93C44199/workspace/lua/B2/?.lua;"..package.path
local replies,opened={},0
local now=100;os.time=function()return now end
local groups,people,mutations={},{},0
local function person(n)
 if not people[n] then people[n]={GetEntityId=function()return {Value=n}end,GetZoiGroupId=function()return {Value=groups[n] or 0}end}end
 return people[n]
end
local owner=person(1);person(2);person(3)
local function mutation() mutations=mutations+1 end
local manager={RequestOpenZoiGroupCreateWidget=function()opened=opened+1 end,
 RemoveZoiGroupMember=mutation,BreakZoiGroup=mutation}
inzoi={EB1ZoiGroupEditReason={CreateGroup=1},FB1ZoiGroupId=function()return {Value=0}end,
 FB1EntityId=function()return {Value=0}end,
 getB2Manager=function(name)
  if name=="FB2EntityManager"then return {FindCharacter=function(_,e)return people[e.Value]end}end
  assert(name=="FB2ZoiGroupManager");return manager
 end,
 cli={execute=function()return true,"",'{"entity_id":1}'end},
 message={send_to_client=function(_,_,packet)replies[#replies+1]=packet end}}
-- A stale message from an older client must not mutate a native group.
groups[1],groups[3]=7,7
require("Zoi.SceneZOIStarter").on_lua_message({},owner,"SceneZOI.API.Depart","SZ2|stale")
assert(#replies==0 and mutations==0 and groups[1]==7 and groups[3]==7)
groups[1],groups[3]=0,0
local S=require("SceneZOIStarter.Selection")
local function closed(token)S.message(owner,{token,"closed"});for i=1,3 do S.tick()end end
local function open(token)S.open(owner,token,true);S.tick();S.tick()end
assert(not pcall(open,"unbound"))
S.bind()
assert(not pcall(S.open,owner,"old_debug",false) and opened==0)
open("missing");S.create({Value=1},{person(2)});people[2]=nil;closed("missing")
assert(replies[#replies]:find("|error|",1,true))
person(2)
open("timeout");now=now+9;S.tick();assert(replies[#replies]:find("|error|",1,true))
assert(S.create({Value=1},{person(3)}));closed("timeout")
assert(replies[#replies]=="SZ2|timeout|cancelled|none")
local native_calls=0
function manager:CreateZoiGroup()native_calls=native_calls+1;return {Value=42}end
local hook=require("Systems.B2ZoiGroupManager")
assert(hook.Override_CreateZoiGroup(manager,1,{Value=1},{person(2)},true).Value==42 and native_calls==1)
open("hook");assert(hook.Override_CreateZoiGroup(manager,1,{Value=1},{person(2)},true).Value==0 and native_calls==1)
closed("hook")
local function open_partner(token) S.open(owner,token,true);S.tick();S.tick() end
groups[2]=9
open_partner("partner")
assert(S.create({Value=1},{person(2),person(1)}))
closed("partner")
assert(replies[#replies]=="SZ2|partner|selected|2" and groups[2]==9 and mutations==0)
open_partner("partner_only")
assert(S.create({Value=1},{person(2)}))
closed("partner_only")
assert(replies[#replies]=="SZ2|partner_only|selected|2" and groups[2]==9 and mutations==0)
open_partner("partner_self_only")
assert(S.create({Value=1},{person(1)}))
closed("partner_self_only")
assert(replies[#replies]=="SZ2|partner_self_only|cancelled|none")
open_partner("partner_extra")
S.create({Value=1},{person(1),person(2),person(3)});closed("partner_extra")
assert(replies[#replies]=="SZ2|partner_extra|cancelled|none")
open_partner("partner_without_initial")
S.create({Value=1},{person(2),person(3)});closed("partner_without_initial")
assert(replies[#replies]=="SZ2|partner_without_initial|cancelled|none")
groups[1]=9
assert(not pcall(open_partner,"already_grouped") and groups[1]==9 and mutations==0)
S.clear()
print("Native partner adapter preserves groups and obsolete departure messages have no effect.")
