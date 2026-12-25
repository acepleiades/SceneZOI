-- Scenes run beside each other with their own roster, panel binding, lifetime and failure.
package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;tests/?.lua;'..package.path
local F=require('support.runtime-fixture').new()
-- Exercise real focus and cleanup with a spare thought icon in the native HUD.
local opacity, writes = 1, 0
local function valid() return true end
local icon = {IsValid=valid, GetRenderOpacity=function() return opacity end,
 SetRenderOpacity=function(_,value) opacity, writes = value, writes+1 end}
local handler = {IsValid=valid, IsA=valid, ActiveInnerThoughtIconObjects={Num=function() return 0 end},
 InnerThoughtIconWidgetPool={Num=function() return 1 end, ToTable=function()
  return {{IsValid=valid, BW_WidgetSwitcher_Type=icon}}
 end}}
local system = inzoi.UB1System.Get()
system.ManagerMap={Find=function() return {UIHandlerMap={ToTable=function() return {handler} end}} end}
inzoi.UB1System.Get=function() return system end
inzoi.EB1ManagerType={UI='ui'}
inzoi.UB1SpeechBubbleUIHandler={StaticClass=function() return 'speech' end}
require('SceneZOI.Config').max_npc_sessions=2 -- The rule is under test here, not the shipped number.
local R,P,cfg=F.Runtime,F.Protocol,F.cfg
local J=require('SceneZOI.Json');local Sessions=require('SceneZOI.Sessions')
local ended={}
F.Events.subscribe('session_ended',function(e)ended[e.id]=e end)
for id=1,10 do F.add_actor(id)end
cfg.focus_session=P.pack('9','old.session','old.ui','1','1','test.node','preparing')
cfg.request=P.pack('old.ui','1','start','1','test.node','first:1+second:2','none')
R.boot()
assert(P.unpack(cfg.focus_session)[2]=='none','Boot must clear focus left by a terminated runtime')
R.tick(.25)
assert(not R.any_active(),'The persisted request must not restart the old session')
local function journal_ack()
 local j=J.decode(P.decode(cfg.save_snapshot));cfg.save_ready=P.pack(j.host,j.revision,'ready')
end
local function offer(token,ids)
 local record=P.encode(J.encode({token=token,collision=true}))
 for _,id in ipairs(ids)do R.save_reply(F.actors[id],P.pack(token,'snapshot',record))end
 journal_ack()
end
local function ready(token,ids,revision)
 for _,id in ipairs(ids)do F.reply(token,id,'ready','female:npc',revision or 1)end
 R.tick(.05);R.tick(.05)
end
local beat=0
local function heartbeat(client,sequence)beat=beat+1;cfg.heartbeat=P.pack(client,sequence,'heartbeat','b'..beat)end
local function release(token,ids)for _,id in ipairs(ids)do F.reply(token,id,'released')end;R.flush_notifications()end
local function player_scene(sequence,a,b)
 cfg.request=P.pack('ui',sequence,'start',tostring(a),'test.node','first:'..a..'+second:'..b,'none')
 heartbeat('ui',sequence);R.tick(.25)
 local token=assert(R.snapshot()).id
 offer(token,{a,b});R.tick(.05);ready(token,{a,b})
 return token
end
local serial=0
local function row(a,b,household,options)
 serial=serial+1;options=options or {}
 return {token='start.'..serial,has_household=household,lifetime=options.lifetime or {deadline_seconds=600},
  placement={max_start_distance_cm=1500,exit=options.exit or 'restore'},req={addon_id='test.addon',client_id='test.client',request_id='r'..serial},
  restrictions={},entry={initiator=tostring(a),node='test.node',bindings={first=tostring(a),second=tostring(b)}}}
end
local function background(a,b,household,options)
 local start=row(a,b,household,options)
 -- The API reserves the roster when it accepts a start.
 local reserved,why=Sessions.reserve(start.token,{tostring(a),tostring(b)})
 if not reserved then error('A participant is already in a scene: '..why)end
 local ok,result=pcall(R.start_background,start)
 if not ok then Sessions.release(start.token);error(result)end
 return result
end
local function playing(token,ids)offer(token,ids);R.tick(.05);ready(token,ids);assert(R.snapshot(token).phase=='playing')end
local function panel_reaches_focused(count)
 local shown=Sessions.focused()
 cfg.navigation=P.pack(shown.client,shown.sequence,'navigate',tostring(count),'test.nowhere',tostring(shown.revision),shown.token)
 R.tick(.25)
 assert(cfg.navigation_state:find('|'..count..'|',1,true),'The panel reaches the focused scene')
end
local function place(id,x)F.actors[id].K2_GetActorLocation=function()return {X=x,Y=0,Z=0}end end
for id,x in pairs({[3]=1000,[4]=1000,[5]=2000,[6]=2000,[7]=3000,[8]=3000,[9]=5000,[10]=5000})do place(id,x)end
-- The player's own scene.
local player=player_scene(1,1,2)
assert(opacity==0 and writes==1,'Entering a controlled scene hides thoughts')
assert(R.snapshot().id==player and F.autosave.enabled==false,'The controlled Zoi\'s scene holds the autosave suspension')
assert(cfg.focus_session:find(player,1,true),'The panel is told which scene it shows')
-- A background scene beside it.
F.clear_sent()
local npc=background(3,4,false)
assert(npc~=player and Sessions.count()==2 and R.snapshot().id==player,'The default snapshot stays the focused scene')
for _,row_ in ipairs(F.sent)do assert(row_.id==3 or row_.id==4,'A scene only talks to its own participants')end
playing(npc,{3,4})
local before=F.samples[player];R.tick(.05);assert(F.samples[player]==before+1 and F.samples[npc]>=1,'Both scenes advance')
assert(not cfg.state:find('host',1,true),'A scene without the panel never writes the panel state')
-- A reply for an unknown session changes nothing.
F.reply('nothing',3,'rejected','busy');assert(R.snapshot(npc).phase=='playing'and R.snapshot().phase=='playing')
-- Nobody is in two scenes at once.
local ok,err=pcall(background,3,5,false);assert(not ok and tostring(err):find('already in a scene',1,true))
-- NPC-only scenes are capped; scenes with household Zois do not count.
local second=background(5,6,false);assert(R.npc_only_count()==2)
ok,err=pcall(background,7,8,false);assert(not ok and tostring(err):find('session_limit',1,true),'The NPC-only cap applies')
local family=background(7,8,true);assert(Sessions.count()==4 and R.npc_only_count()==2,'A household scene does not use an NPC slot')
playing(second,{5,6})
-- A player's own start is never refused because of NPC scenes: it is limited only by its own roster.
R.stop('ok',family);release(family,{7,8})
-- The panel and autosave follow the controlled Zoi.
F.controlled=3;R.tick(.25)
assert(opacity==0 and writes==1,'A background exit and a direct handoff must never flash thoughts')
local focus=P.unpack(cfg.focus_session)
assert(R.snapshot().id==npc and focus[2]==npc,'Controlling a participant shows that scene')
heartbeat(focus[3],focus[4])
local phase=P.unpack(cfg.state)
assert(phase[1]==focus[3] and phase[2]==focus[4],'The panel state now belongs to that scene')
assert(F.autosave.enabled==false and require('SceneZOI.Autosave').owner()==npc,'The suspension moves with the controlled Zoi')
-- This scene never wrote a Start packet, and its panel still works.
panel_reaches_focused(7)
local input_released=0;package.loaded['SceneZOI.Native'].release_input=function()input_released=input_released+1 end
F.controlled=10;R.tick(.25)
assert(opacity==1 and writes==2,'Only background sessions remain')
assert(R.snapshot()==nil and cfg.focus_session:find('none',1,true),'A free Zoi shows no scene')
for _=1,4 do R.tick(.25)end
assert(input_released==1,'Leaving every scene gives the input back')
assert(not cfg.state:find('error',1,true),'The mailbox keeps a Start packet: it must not run again while its scene is out of focus')
assert(R.snapshot(player).phase=='playing','Leaving a scene does not end it')
assert(F.autosave.enabled==true,'With no eligible owner the autosave setting is restored')
assert(R.snapshot(player).phase=='playing'and R.snapshot(npc).phase=='playing','Scenes keep playing without the panel')
-- The player's own scene plays on while they control someone else (scenes side by side), however long it takes.
for _=1,300 do R.tick(.25)end
assert(R.snapshot(player).phase=='playing','The own scene of the player plays on away from its panel')
assert(cfg.state:find('|none|0|idle|',1,true),'A free Zoi leaves no scene phase for the starter to refuse on')
F.controlled=9
local other=player_scene(2,9,10)
assert(R.snapshot().id==other and R.snapshot(player).phase=='playing','A second manual start leaves the first scene playing')
F.controlled=1;heartbeat('ui',1);R.tick(.25);assert(R.snapshot().id==player)
assert(R.snapshot(other).phase=='playing','Switching back leaves the second scene playing')
R.stop('ok',other);release(other,{9,10})
assert(opacity==0,'Ending another scene must not release the focused HUD')
R.stop('ok',player);release(player,{1,2})
assert(opacity==1,'Exiting the controlled session restores thoughts immediately')
assert(Sessions.holder('1')==nil,'Its roster is free again')
-- An owner lease has to be renewed.
local leased=background(7,8,true,{lifetime={lease_seconds=4}})
playing(leased,{7,8})
for _=1,10 do R.tick(.25)end;assert(R.snapshot(leased).phase=='playing')
R.renew_session(leased)
for _=1,10 do R.tick(.25)end;assert(R.snapshot(leased).phase=='playing','A renewal extends the lease')
for _=1,10 do R.tick(.25)end;assert(R.snapshot(leased).phase=='exiting');release(leased,{7,8});assert(ended[leased].code=='owner_expired')
-- Visiting a scene restarts neither its deadline nor its ceiling, and a lease runs even while it is on screen.
local visited=background(7,8,true,{lifetime={deadline_seconds=6}});playing(visited,{7,8})
for _=1,16 do R.tick(.25)end
F.controlled=7;R.tick(.25);assert(R.snapshot().id==visited);F.controlled=10;R.tick(.25)
for _=1,12 do R.tick(.25)end;assert(R.snapshot(visited).phase=='exiting','The time without a panel adds up');release(visited,{7,8});assert(ended[visited].code=='lifetime_expired')
local watched=background(7,8,true,{lifetime={lease_seconds=2}});playing(watched,{7,8})
F.controlled=7;for _=1,10 do R.tick(.25)end;assert(R.snapshot(watched).phase=='exiting','An owner that is gone ends the scene it is watched in');F.controlled=10;R.tick(.25)
release(watched,{7,8});assert(ended[watched].code=='owner_expired')
-- A failure stays in its own scene.
F.sample_error=second;R.tick(.25);F.sample_error=nil
assert(R.snapshot(second).phase=='exiting'and R.snapshot(npc).phase=='playing','One scene failing must not end another')
release(second,{5,6});assert(ended[second].code=='runtime_error')
-- Crowded floor: the second standing scene asks for a nearby safe spot.
F.clear_sent()
local near=background(5,6,false)
local placement
for _,sent in ipairs(F.sent)do if sent.kind=='SceneZOI.Placement'then placement=sent end end
assert(not placement,'Enough room needs no placement')
place(7,2010);place(8,2010)
local crowded=background(7,8,true,{exit='stay'})
for _,sent in ipairs(F.sent)do if sent.kind=='SceneZOI.Placement'then placement=sent end end
assert(placement and placement.id==7,'The anchor Zoi looks for floor')
offer(crowded,{7,8});R.tick(.05)
for _,id in ipairs({7,8})do F.reply(crowded,id,'ready','female:npc',1)end;R.tick(.05);R.tick(.05)
assert(R.snapshot(crowded).phase=='preparing','Playback waits for a spot')
R.reply(F.actors[7],P.pack(crowded,'placement','2300.0','0.0','0.0'));R.tick(.05);R.tick(.05)
assert(R.snapshot(crowded).phase=='playing')
-- Offered a spot another scene has since taken, it looks again rather than standing on it.
local function placements()local n=0;for _,sent in ipairs(F.sent)do if sent.kind=='SceneZOI.Placement'then n=n+1 end end;return n end
place(9,2310);place(10,2310);F.clear_sent()
local racing=background(9,10,true);assert(placements()==1)
F.clear_sent();R.reply(F.actors[9],P.pack(racing,'placement','2300.0','0.0','0.0'));assert(placements()==1,'A taken spot is not claimed')
R.reply(F.actors[9],P.pack(racing,'placement','none','0'));assert(R.snapshot(racing).phase=='exiting');release(racing,{9,10})
-- Exit: an ordinary end may stay in place, anything else goes back.
F.clear_sent();R.stop('ok',crowded)
for _,sent in ipairs(F.sent)do if sent.kind=='SceneZOI.Release'then assert(sent.fields[2]=='stay')end end
-- The simulation can refuse a spot the client thought was fine: the client then follows it back.
local moved_back;package.loaded['SceneZOI.Native'].restore_position=function(person)moved_back=person.id end
F.reply(crowded,7,'released','ok',1);assert(moved_back=='7','A refused stay does not leave the two sides apart')
release(crowded,{8})
-- No floor at all: a background scene gives up, cleanly.
place(9,2005);place(10,2005)
local nowhere=background(9,10,true)
R.reply(F.actors[9],P.pack(nowhere,'placement','none','0'))
assert(R.snapshot(nowhere).phase=='exiting');release(nowhere,{9,10});assert(ended[nowhere].code=='placement_unavailable')
-- Too far apart when playback would begin: refused rather than snapping across the street.
place(9,5000);place(10,5000)
local far_start=background(9,10,true)
offer(far_start,{9,10});R.tick(.05)
place(10,9000)
for _,id in ipairs({9,10})do F.reply(far_start,id,'ready','female:npc',1)end;R.tick(.05);R.tick(.05)
assert(R.snapshot(far_start).phase=='exiting');release(far_start,{9,10});assert(ended[far_start].code=='participant_too_far')
-- A Zoi streaming out ends only its own scene.
place(9,7000);place(10,7000)
local streamed=background(9,10,true);playing(streamed,{9,10})
R.unregister(F.actors[9])
assert(R.snapshot(streamed).phase=='exiting'and R.snapshot(npc).phase=='playing'and R.snapshot(near).phase~='exiting','Only that scene is affected')
F.reply(streamed,10,'released');R.flush_notifications();assert(ended[streamed].code=='participant_unloaded')
-- A save ends every scene; those with a panel and those without.
F.controlled=3;R.tick(.25)
assert(opacity==0 and R.snapshot().id==npc)
cfg.save_request='save.1';R.tick(.25)
assert(opacity==1,'Saving restores thoughts without waiting for release replies')
assert(R.snapshot(near).phase=='exiting'and R.snapshot(npc).phase=='exiting')
release(near,{5,6});release(npc,{3,4});assert(ended[npc].code=='saving')
assert(not R.any_active())
-- A Start packet left in the mailbox never runs again, however many scenes have ended since.
F.controlled=10
for _=1,34 do local passing=background(3,4,true);R.stop('ok',passing);release(passing,{3,4})end
R.tick(.25);R.tick(.25);assert(not R.any_active(),'Nothing started by itself')
-- NPC-only sessions without an author timer use the shared real-time background deadline.
local default_npc=background(3,4,false);playing(default_npc,{3,4})
F.time_scale=0
for _=1,2399 do R.tick(.25)end
assert(R.snapshot(default_npc).phase=='playing','The background deadline allows the full window while paused')
R.tick(.25);assert(R.snapshot(default_npc).phase=='exiting')
release(default_npc,{3,4});assert(ended[default_npc].code=='lifetime_expired')
assert(not Sessions.holder('3') and not Sessions.holder('4'))

-- An explicit NPC deadline still wins over that default.
F.time_scale=1
local timed_npc=background(3,4,false,{lifetime={deadline_seconds=2}});playing(timed_npc,{3,4})
for _=1,7 do R.tick(.25)end
assert(R.snapshot(timed_npc).phase=='playing')
R.tick(.25);assert(R.snapshot(timed_npc).phase=='exiting')
release(timed_npc,{3,4});assert(ended[timed_npc].code=='lifetime_expired')
print('Concurrent sessions passed: independent rosters and failures, panel and autosave following the controlled Zoi, bounded background life, owner leases, NPC-only cap, placement and save.')
