-- One released subscriber must not stop event delivery to the others.
package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path
local J=require('SceneZOI.Json')
local function actor(id)return {GetEntityId=function()return {Value=id}end}end
local live,gone,later=actor(1),actor(2),actor(3)
package.loaded['SceneZOI.Runtime']={actors={},snapshot=function()end}
package.loaded['SceneZOI.Catalog']={refresh=function()end,get_snapshot=function()return {}end}
package.loaded['SceneZOI.SceneSearch']={}
local received,response={},nil
inzoi={cli={execute=function()return true,''end},message={send_to_sim=function(id,kind,content)
 if kind=='SceneZOI.API.Event'then received[id.Value]=(received[id.Value]or 0)+1
 elseif kind=='SceneZOI.API.Response'then response=J.decode(content)end
end}}
local API=require('SceneZOI.AddonAPI');API.boot()
local serial=0
local function request(from,addon,client,op,args)
 serial=serial+1
 API.receive(from,J.encode({api_version=1,addon_id=addon,client_id=client,request_id='r'..serial,operation=op,arguments=args}))
 return response
end
local function subscribe(from,addon)
 assert(request(from,addon,'client','subscribe',{events={'*'}}).ok)
end
subscribe(live,'live.addon');subscribe(gone,'gone.addon');subscribe(later,'later.addon')
local E=require('SceneZOI.Events')
E.emit('session_started',{id='scene.1',phase='playing'});E.flush()
assert(received[1]==1 and received[2]==1 and received[3]==1,'Every live subscriber receives the event')
-- The native object is released: reading its ID throws.
gone.GetEntityId=function()error('attempt to call UFunction on released object')end
E.emit('node_entered',{id='scene.1',phase='playing'});E.flush()
assert(received[1]==2 and received[3]==2,'A released subscriber must not stop delivery to the others')
assert(received[2]==1)
-- A dead endpoint is retired, so it is not retried on every later event.
local reads=0
gone.GetEntityId=function()reads=reads+1;error('released')end
E.emit('session_ended',{id='scene.1',phase='ended'});E.flush()
assert(received[1]==3 and received[3]==3 and reads==0,'A confirmed-dead subscriber is retired')
-- An add-on whose only endpoint unloads keeps hearing its scenes through the controlled Zoi, once.
local controlled=actor(4)
package.loaded['SceneZOI.Runtime'].actors={['4']=controlled}
UE={UGameplayStatics={GetPlayerController=function()return {GetCharacterEntityId=function()return {Value=4}end}end}}
later.GetEntityId=function()error('released')end
E.emit('session_ended',{id='scene.2',phase='ended'});E.flush()
assert(received[4]==1,'The event moves to a loaded endpoint')
E.emit('session_ended',{id='scene.3',phase='ended'});E.flush()
assert(received[4]==2,'And stays there, without duplicates')
-- With another live subscription the add-on needs no second one.
local first,second=actor(5),actor(6);subscribe(first,'pair.addon');subscribe(second,'pair.addon')
local before=received[4];first.GetEntityId=function()error('released')end
E.emit('session_ended',{id='scene.4',phase='ended'});E.flush()
assert(received[6]==1 and received[4]==before+1,'A covered add-on is not moved to a second endpoint')

-- A creator can submit speech through a newly controlled Zoi after starting
-- the session through another one. Keep the ticket bound to the actual caller.
local runtime=package.loaded['SceneZOI.Runtime']
local session={token='scene.5',revision=1,node={id='base'},participants={{id='1',actor=live},{id='6',actor=second}}}
runtime.actors['1'],runtime.actors['6']=live,second
runtime.api_session=function(id)assert(id==session.token);return session end
runtime.is_addon_owner=function(addon,client)return addon=='pair.addon' and client=='client' end
assert(request(actor(7),'pair.addon','client.two','subscribe',{events={'*'}}).ok)
local args={session_id=session.token,key='remark.1',revision=1,priority=10,lines={{speaker_id='1',row='Greeting'}}}
received={}
assert(request(controlled,'pair.addon','client','queue_speech',args).ok)
E.flush()
assert(received[6]==1 and next(received)==6 and not next(received,6),'Only the original client receives the speech update')
local ticket={session_id=session.token,key=args.key}
assert(not request(second,'pair.addon','client','get_speech',ticket).ok)
assert(request(controlled,'pair.addon','client','get_speech',ticket).result.state=='queued')
-- Respect explicit event filters and never reroute unrelated panel events.
assert(request(controlled,'pair.addon','client','subscribe',{events={'session_started'}}).ok)
assert(request(controlled,'pair.addon','client','cancel_speech',ticket).ok)
E.emit('panel_action_clicked',{id=session.token},nil,nil,'pair.addon|client|99')
E.flush()
assert(received[6]==1 and not received[4])
print('Add-on delivery passed for released subscribers and speech status after a carrier change.')
