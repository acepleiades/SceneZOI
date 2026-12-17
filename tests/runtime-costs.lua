-- Keep these call-count checks deterministic. Wall time depends on the machine.
local root='modkit/SceneZOI_93C44199/workspace/lua/'
package.path=root..'B1/?.lua;'..package.path
local clock=require('SceneZOI.Clock')
local managerReads,scale=0,1
local manager={GetTimeScale=function()return scale end}
local system={GetTimeManager=function()managerReads=managerReads+1;return manager end}
inzoi={UB1System={Get=function()return system end}}
local frame={}
assert(clock.game_scale(frame)==1)
scale=0
assert(clock.game_scale(frame)==0 and managerReads==1,'Same-tick pause must be visible')
assert(clock.game_scale({})==0 and managerReads==2,'Never reuse a manager across ticks')

local source,expected={},{}
for i=0,255 do source[i+1]=string.char(i);expected[i+1]=string.format('%02x',i)end
for _,env in ipairs({'B1','B2'})do
 local p=dofile(root..env..'/SceneZOI/Protocol.lua')
 assert(p.encode('')=='00' and p.decode('00')=='')
 assert(p.encode(table.concat(source))==table.concat(expected))
 for _,text in ipairs({'g0','a','07ff z','xx'})do assert(p.decode(text)==nil)end
 assert(p.decode(table.concat(expected):upper())==table.concat(source))
 assert(p.decode('aBBaaB')==string.char(171,186,171))
end

local furniture=require('SceneZOI.Furniture')
local json=require('SceneZOI.Json')
local encode,encodes=json.encode,0
json.encode=function(...)encodes=encodes+1;return encode(...)end
local obj={ObjectDataTableId='seat'}
local map={[{Value=8}]=obj,[{Value=9}]=obj}
local objects={seat={kind='sofa.pair',id='first'}}
local sends={}
inzoi.EB1ManagerType={Entity=1}
system.ManagerMap={Find=function()return {GameObjectMap={ToTable=function()return map end}}end}
local function noop()end
package.loaded['SceneZOI.NativeSofas']={tick=noop,scan_due=noop,prune=noop}
package.loaded['SceneZOI.SimulationRoute']={send=function(_,_,packet)sends[#sends+1]=packet end}
package.loaded['SceneZOI.Catalog']={get_snapshot=function()return {furniture={objects=objects}}end}
for _=1,5 do furniture.tick(.5,{})end
assert(#sends==10 and encodes==1,'Only the immutable profile should be cached')
objects.seat={kind='sofa.pair',id='second'}
furniture.tick(.5,{})
assert(#sends==12 and encodes==2 and sends[11]~=sends[9],'Rediscovery uses the new profile')

-- Entering a panel must not rebuild the same localized catalog every time.
json.encode=encode
package.loaded['SceneZOI.Catalog']=nil
local catalog=require('SceneZOI.Catalog')
local locale=require('SceneZOI.Localization')
local writes,builds,fail=0,0,false
local graph={one={id='one'}}
catalog.get_snapshot=function()return {nodes=graph}end
catalog.public_node=function(n,_,scope)
    builds=builds+1
    return {id=n.id,scoped=scope~=nil,locale=locale.culture,revision=locale.label_revision}
end
inzoi.cli={execute=function()writes=writes+1;return not fail end}
catalog.publish()
for _=1,50 do catalog.publish({})end
assert(writes==1 and builds==1)
local scoped={session_restrictions={}}
catalog.publish(scoped);catalog.publish(scoped)
assert(writes==2 and builds==2)
locale.culture='fr'
fail=true;catalog.publish(scoped)
fail=false;catalog.publish(scoped)
assert(writes==4 and builds==4,'An unsuccessful catalog write must retry')
locale.label_revision=locale.label_revision+1
catalog.publish(scoped)
assert(writes==5 and builds==5)
graph={two={id='two'}}
catalog.publish(scoped)
assert(writes==6 and builds==6)

-- Preparation holds the previous face. On a normal frame only sample does it.
local subs=require('SceneZOI.Subsystems')
local expressions=require('SceneZOI.Expressions')
local holds,other=0,0
local face={engine={sample=expressions.sample,guard=function()holds=holds+1 end},context={active=true}}
local host={session={node={}},retiring_mesh_standbys={},items={
    face,{engine={guard=function()other=other+1 end},context={}}
}}
subs.guard(host,.016,true)
assert(holds==0 and other==1)
subs.guard(host,.016,false)
assert(holds==1 and other==2)
face.context.active=false
subs.guard(host,.016,true)
assert(holds==2 and other==3)
-- Outfit and attachment reconciliation can cancel a scheduled sample.
face.context.active=true
host.session.attachment_overrides_dirty=true
subs.guard(host,.016,true)
assert(holds==3 and other==4)
host.session.attachment_overrides_dirty=nil
host.session.addon_outfit_slots={shirt={}}
subs.guard(host,.016,true)
assert(holds==4 and other==5)
host.session.addon_outfit_slots.shirt=nil
subs.guard(host,.016,true)
assert(holds==4 and other==6)
