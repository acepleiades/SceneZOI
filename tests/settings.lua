package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path
local P=require('SceneZOI.Protocol');local Config=require('SceneZOI.Config')
local saved,fail,applied,updates={},false,nil,0
inzoi={cli={execute=function(line)
 local key=line:match('section=([^ ]+)')..'/'..line:match('key=([^ ]+)')
 if line:find('cfg_load',1,true)then return true,'',saved[key]or ''end
 if fail then return false end
 saved[key]=line:match('value=(.*)');return true
end}}
package.loaded['SceneZOI.SoundNative']={set_gains=function(v)applied=v;updates=updates+1 end}
local S=require('SceneZOI.Settings');S.boot()
assert(applied.sfx==1 and applied.female_voice==1 and applied.male_voice==1)
local s={client='test',sequence='1',revision=2}
local function request(count,rev,a,b,c,client,sequence)
 S.request(s,'audio',P.pack(client or 'test',sequence or '1','settings_audio',count,rev,a,b,c))
end
request(1,2,0,150,200);assert(s.player_settings.audio.code=='ok'and applied.sfx==0 and applied.female_voice==1.5 and applied.male_voice==2)
assert(saved['scenezoi_settings/audio']==P.pack('1',0,150,200))
local before=updates
request(1,2,100,100,100);assert(updates==before,'Retries must not apply twice')
request(2,2,100,100,100,'other');request(2,2,100,100,100,nil,'2');assert(updates==before,'Old/foreign sessions must be ignored')
request(2,1,100,100,100);assert(s.player_settings.audio.code=='settings_stale'and updates==before)
for i,value in ipairs({-1,201,1.5,'nan','none'})do request(i+2,2,value,100,100);assert(s.player_settings.audio.code=='settings_invalid'and updates==before)end
fail=true;request(8,2,50,50,50);assert(s.player_settings.audio.code=='settings_storage'and applied.sfx==0);fail=false
S.publish(s);local f=P.unpack(saved[Config.section..'/settings_audio_state']);assert(f[4]=='8'and f[5]=='settings_storage'and f[6]=='0'and f[8]=='200')
s.preparing=true;request(9,2,50,50,50);assert(s.player_settings.audio.ack==8);s.preparing=false
s.stopping=true;request(9,2,50,50,50);assert(updates==before);s.stopping=false
S.boot();assert(applied.sfx==0 and applied.female_voice==1.5,'Preferences must survive host/session restart')
saved['scenezoi_settings/audio']=P.pack('1',50,999,50);S.boot();assert(applied.sfx==1 and applied.female_voice==1,'Malformed saved record must fall back atomically')
saved['scenezoi_settings/audio']=P.pack('2',50,50,50);S.boot();assert(applied.sfx==1)
request(9,2,200,0,25);assert(applied.sfx==2 and applied.female_voice==0 and applied.male_voice==.25)
S.publish(s);local previous=saved[Config.section..'/settings_audio_state'];fail=true;S.publish(s);fail=false;assert(saved[Config.section..'/settings_audio_state']==previous)
print('Settings passed: defaults, persistence/restart, transactional bounds, exact session/revision ownership, retry acknowledgements, storage failure and stopped/preparing gates.')

local before_audio=saved['scenezoi_settings/audio'];local before_updates=updates
S.request(s,'task_rates',P.pack('test','1','settings_task_rates',1,2,50,200))
assert(S.task_multiplier('female')==.5 and S.task_multiplier('male')==2 and S.task_multiplier('other')==1)
assert(saved['scenezoi_settings/audio']==before_audio and updates==before_updates,'Task settings must preserve existing audio preferences/components')
assert(saved['scenezoi_settings/task_rates']==P.pack('1',50,200))
S.request(s,'task_rates',P.pack('test','1','settings_task_rates',1,2,10,10));assert(S.task_multiplier('female')==.5,'Duplicate group packets must not apply twice')
fail=true;S.request(s,'task_rates',P.pack('test','1','settings_task_rates',2,2,25,25));fail=false
assert(s.player_settings.task_rates.code=='settings_storage'and S.task_multiplier('female')==.5)
S.request(s,'task_rates',P.pack('test','1','settings_task_rates',3,1,25,25));assert(s.player_settings.task_rates.code=='settings_stale')
S.request(s,'task_rates',P.pack('test','1','settings_task_rates',4,2,501,10));assert(s.player_settings.task_rates.code=='settings_invalid')
S.request(s,'audio',P.pack('test','1','settings_audio',10,2,75,100,125));assert(S.task_multiplier('male')==2,'Audio settings must preserve task preferences')
S.publish(s);local task_frame=P.unpack(saved[Config.section..'/settings_task_rates_state']);assert(#task_frame==7 and task_frame[6]=='50'and task_frame[7]=='200')
S.boot();assert(S.task_multiplier('female')==.5 and S.task_multiplier('male')==2 and applied.sfx==.75,'Both independent groups must survive a restart')
saved['scenezoi_settings/task_rates']=P.pack('1',100,999);S.boot();assert(S.task_multiplier('female')==1 and applied.sfx==.75,'Malformed task settings must not reset audio')
print('Task settings passed: independent counters/storage, failed/stale edits, appearance body lookup, saved audio preservation and restart.')

saved['scenezoi_settings/task_rates']=P.pack('1',0,500);S.boot()
assert(S.task_multiplier('female')==.1 and S.task_multiplier('male')==5 and applied.sfx==.75,'Saved values below the new minimum clamp without losing the other body or audio preferences')
S.request(s,'task_rates',P.pack('test','1','settings_task_rates',5,2,9,500));assert(s.player_settings.task_rates.code=='settings_invalid')
S.request(s,'task_rates',P.pack('test','1','settings_task_rates',6,2,10,500));assert(S.task_multiplier('female')==.1 and S.task_multiplier('male')==5)
S.boot();assert(S.task_multiplier('female')==.1 and S.task_multiplier('male')==5,'New endpoints must persist and reload')

assert(S.camera_sensitivity_multiplier()==1)
local function camera_edit(count,value) S.request(s,'camera',P.pack('test','1','settings_camera',count,2,value)) end
camera_edit(1,25);assert(S.camera_sensitivity_multiplier()==.25)
camera_edit(2,250);S.boot();assert(S.camera_sensitivity_multiplier()==2.5)
camera_edit(3,251);assert(s.player_settings.camera.code=='settings_invalid')
camera_edit(4,24);assert(s.player_settings.camera.code=='settings_invalid')
fail=true;camera_edit(5,100);fail=false
assert(s.player_settings.camera.code=='settings_storage' and S.camera_sensitivity_multiplier()==2.5)
S.publish(s);assert(P.unpack(saved[Config.section..'/settings_camera_state'])[6]=='250')

local hand_key='scenezoi_settings/hand_placement'
local hand_state=Config.section..'/settings_hand_placement_state'
local function check_hand(enabled,base,extra)
 local on,mm,clothing=S.hand_placement()
 assert(on==enabled and mm==base and clothing==extra)
end
local function hand_edit(count,on,base,extra,rev)
 S.request(s,'hand_placement',P.pack('test','1','settings_hand_placement',count,rev or 2,on,base,extra))
end
check_hand(true,3,15)
assert(saved[hand_state]==P.pack('test','1',2,0,'ok',1,3,15))
hand_edit(1,0,15,30);check_hand(false,15,30)
assert(saved[hand_key]==P.pack('1',0,15,30))
S.boot();check_hand(false,15,30)
hand_edit(1,1,0,0);check_hand(false,15,30)
hand_edit(2,1,0,0,1);assert(s.player_settings.hand_placement.code=='settings_stale')
fail=true;hand_edit(3,1,3,15);fail=false
assert(s.player_settings.hand_placement.code=='settings_storage')
check_hand(false,15,30)
local invalid={{2,0,0},{1,16,0},{1,0,31},{1,-1,0},{1,0,-1},{0.5,0,0},{1,0.5,0},{1,0,1.5}}
for i,v in ipairs(invalid)do
 hand_edit(i+3,table.unpack(v))
 assert(s.player_settings.hand_placement.ack==i+3 and s.player_settings.hand_placement.code=='settings_invalid')
 check_hand(false,15,30)
end
assert(saved[hand_key]==P.pack('1',0,15,30),'Invalid edits must preserve all three fields')
hand_edit(12,1,0,0);S.boot();check_hand(true,0,0)
S.publish(s);assert(saved[hand_state]==P.pack('test','1',2,12,'ok',1,0,0))
saved[hand_key]=P.pack('1',0,16,10);S.boot();check_hand(true,3,15)
assert(S.camera_sensitivity_multiplier()==2.5 and S.task_multiplier('male')==5 and applied.sfx==.75)
print('Hand placement settings passed independent limits, restart, rejection, failed save and recovery.')

local retired_key='scenezoi_settings/npc_scene'
saved[retired_key]=P.pack('1',30)
S.boot()
S.request(s,'npc_scene',P.pack('test','1','settings_npc_scene',1,2,60))
S.publish(s)
assert(saved[retired_key]==P.pack('1',30) and s.player_settings.npc_scene==nil)
assert(saved[Config.section..'/settings_npc_scene_state']==nil,'The retired setting must not publish state')

assert(not S.debug_start_enabled(),'Default debug start is off')
local function debug_start(count,value)S.request(s,'debug_start',P.pack('test','1','settings_debug_start',count,2,value))end
debug_start(1,1);assert(S.debug_start_enabled())
S.boot();assert(S.debug_start_enabled(),'Debug start survives a new host')
fail=true;debug_start(2,0);fail=false;assert(S.debug_start_enabled(),'Storage failure preserves the active setting')
debug_start(3,2);assert(S.debug_start_enabled(),'Only zero or one is allowed')
debug_start(4,0);S.boot();assert(not S.debug_start_enabled(),'Disabling debug start persists')
