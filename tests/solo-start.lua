-- Manual start confirms a roster independently of native group selection.
package.path="modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;"..package.path
local P=require("SceneZOI.Protocol")
local cfg,sent,cap,count,hovered,pressed,enabled,dimmed,caption={}, {}, 4,"1 / 3",false,false,nil,nil,"OK"
local visible,solo_exists,authorized,menu,shown_as=false,true,nil,false,0
local actor={GetEntityId=function()return {Value=1}end}
local actors={["1"]=actor}
local button={SetIsEnabled=function(_,v)enabled=v end,IsHovered=function()return hovered end,IsPressed=function()return pressed end}
local ok={BW_Button=button,BW_Text={GetText=function()return caption end,SetText=function(_,v)caption=v end}}
setmetatable(ok,{__newindex=function(t,k,v)if k=="bIsDimmed"then dimmed=v else rawset(t,k,v)end end})
local widget={BW_WBP_GroupOption={GetVisibility=function()return 0 end,SetVisibility=function()end},BW_WBP_ButtonOK=ok,
 BW_Text_MainTitle={SetText=function()end},BW_Text_TitleNum={GetText=function()return count end},
 IsVisible=function()return visible end,OnClickedClose=function()visible=false end,
 GetVisibility=function()return shown_as end,SetVisibility=function(_,v)shown_as=v;visible=(v~=1 and v~=2)end}
local handler={SelectWidget=widget,IsA=function()return true end}
local noop=function()end
package.loaded["SceneZOI.Runtime"]={authorize_rejected_focus=function(_,t)authorized=t end}
package.loaded["SceneZOI.DataFiles"]={refresh=function() error("Solo Start must reuse the startup declarations") end}
package.loaded["SceneZOI.Sessions"]={holder=function(id)return id=="8"and"other"or nil end}
package.loaded["SceneZOI.Catalog"]={refresh=noop,get_snapshot=function()return {nodes={}}end}
package.loaded["SceneZOI.Traits"]={capture=function(a)return {id=tostring(a:GetEntityId().Value)}end}
package.loaded["SceneZOI.Localization"]={text=function(t)return t end,toast=noop,refresh=noop}
package.loaded["SceneZOI.StartingScenes"]={choose=function(_,roster)
 if #roster==1 and solo_exists then return {node="pack.solo",bindings={female=roster[1].id}} end
 if #roster>=2 then return {node="pack.pair",bindings={a=roster[1].id,b=roster[2].id}} end
end}
UE={UObject={Load=function()return {MaxZoiGroupMemberNum={Find=function()return cap end,Add=function(_,_,v)cap=v end}}end}}
inzoi={EB1ManagerType={UI=1},EB1ZoiGroupType={Default=1},UB1ZoiGroupEditUIHandler={StaticClass=noop},
 UB1System={Get=function()return {ManagerMap={Find=function()return {UIHandlerMap={ToTable=function()return {handler}end}}end}}end},
 message={send_to_sim=function(_,_,v)sent[#sent+1]=v end},cli={execute=function(line)
  if line=="ui.get_blocking"then return true,"",menu and '{"blocked":false,"input_block_ui_type":"","pause_reasons":["GameMenu","ZoiGroupSelect"]}'or'{"blocked":false,"pause_reasons":["ZoiGroupSelect"]}'end
  local k=line:match(" key=([^ ]+)");if line:find("cfg_save",1,true)then cfg[k]=line:match(" value=(.*)") else return cfg[k]~=nil,"",cfg[k] end
  return true,""
 end}}
package.loaded['SceneZOI.Settings']={debug_start_enabled=function()return true end}
local game_scale=0
package.loaded["SceneZOI.Clock"]={game_scale=function()return game_scale end}
local E=require("SceneZOIStarter.Entry");E.boot()
local ok_open,err_open=pcall(E.open_partner,actor,noop)
assert(not ok_open and err_open:match("game_paused$")and cap==4 and #sent==0,
    "A paused partner request leaves the native picker cap and simulation queue alone")
game_scale=1
E.open_partner(actor,noop)
assert(cap==2 and #sent==1 and P.unpack(sent[1])[2]=="open_partner",
    "A fresh request can open the native partner picker after resuming")
E.stop()
assert(cap==4,"The regular picker cancel restores its cap")
local viewer='1'
package.loaded["SceneZOI.Controller"]={controlled_id=function()return viewer end}
local Json=require('SceneZOI.Json')
local function tick()E.tick(.2,actors,false)end
local function open(token,venue)
 cfg.selection_request=P.pack(token,"open","1",venue or "none")
 tick();assert(sent[#sent]==P.pack(token,"browse","debug",2))
 local rows={{id="1"},{id="2"},{id="3"},{id="8"},{id="9"}}
 E.reply(actor,P.pack(token,"page",1,1,P.encode(Json.encode(rows))));tick()
 assert(P.unpack(cfg.picker_state)[2]=="open" and cap==4)
 local model=Json.decode(P.decode(P.unpack(cfg.picker_view)[3]))
 assert(model.self=="optional" and model.initial_ids[1]=="1" and model.max==3 and model.debug)
end
local function choose(token,ids,groups,unload)
 cfg.picker_action=P.pack(token,"confirm",ids);tick()
 assert(sent[#sent]==P.pack(token,"finish",ids))
 E.reply(actor,P.pack(token,"confirmed",ids,groups))
 if unload then actors[unload]=nil end
 tick()
end
open("one");choose("one","1","none")
assert(cfg.selection_state:find("|selected|1|pack.solo|female:1|",1,true))
open("hover");cfg.picker_action=P.pack("hover","cancel");tick()
assert(sent[#sent]==P.pack("hover","dismiss"))
E.reply(actor,P.pack("hover","dismissed"));tick()
assert(P.unpack(cfg.selection_state)[2]=="cancelled" and authorized=="hover")
open("menu");menu=true;tick();assert(P.unpack(cfg.picker_state)[2]=="hidden")
menu=false;tick();assert(P.unpack(cfg.picker_state)[2]=="open")
cfg.selection_request=P.pack("menu","cancel");tick()
assert(P.unpack(cfg.picker_state)[2]=="closed")
open("switched");viewer="2";tick();assert(sent[#sent]==P.pack("switched","dismiss"));viewer="1"
local started
package.loaded["SceneZOI.AddonAPI"]={start_from_picker=function(_,ids,chosen,_,_,groups)
 started=table.concat(ids,"+")..":"..chosen.node;assert(groups[1]=="7"and groups[2]=="none")
 return {accepted=true}
end}
for _,id in ipairs({"2","3","8","9"})do actors[id]={GetEntityId=function()return {Value=id}end}end
open("npc");choose("npc","3+2","7+none")
assert(started=="3+2:pack.pair"and authorized=="npc"and cfg.selection_state:find("|unavailable|npc_scene|",1,true))
open("reselect");choose("reselect","2+1","7+7")
assert(P.unpack(cfg.selection_state)[3]=="1+2","Viewer-first handoff after re-selection")
open("gone");choose("gone","2+9","none+none","9")
assert(authorized=="gone" and cfg.selection_state:find("|unavailable|participant_not_found|",1,true))
open("lost")
cfg.picker_action=P.pack("lost","confirm","1+2");tick()
E.reply(actor,P.pack("lost","unavailable","participant_unavailable","2"));tick()
assert(authorized=="lost" and P.unpack(cfg.selection_state)[3]=="participant_unavailable")
assert(P.unpack(cfg.picker_state)[2]=="closed")
open("injected")
cfg.picker_action=P.pack("injected","confirm","1+900");tick()
assert(P.unpack(cfg.selection_state)[3]=="participant_unavailable" and sent[#sent]==P.pack("injected","dismiss"))
package.loaded["SceneZOI.AddonAPI"].start_from_picker=function()error("participant_too_far")end
open("far");choose("far","2+3","none+none")
assert(P.unpack(cfg.selection_state)[3]=="participant_too_far")
open("held");choose("held","1+8","none+none")
assert(authorized=="held" and cfg.selection_state:find("|unavailable|participant_busy|",1,true))
solo_exists=false
open("no_solo");choose("no_solo","1","none")
assert(P.unpack(cfg.selection_state)[3]=="no_starting_scene")
solo_exists=true
print("Manual start passed: explicit solo, cancel, menu, viewer switch, background, reselection, unavailable and held participant.")

local choices={{id='left',label='Left seats'},{id='right',label='Right seats'}}
local sofa_profile={kind='sofa.pair'}
package.loaded['SceneZOI.Furniture']={pickable=function()return sofa_profile,choices[1]end,
 available=function(_,id,ids)assert(ids[1]=='1'and ids[2]=='2');return sofa_profile,{id=id or choices[1].id}end,
 choices=function()return choices end}
local function sofa_open(token)
 open(token,"50");choose(token,"1+2","none+none")
end
sofa_open('pair_choice')
local state=P.unpack(cfg.selection_state);assert(state[2]=='choosing_pair'and #Json.decode(P.decode(state[8]))==2,'Both eligible anchors are offered after roster selection')
cfg.selection_pair=P.pack('older_token','choose','right');tick();assert(P.unpack(cfg.selection_state)[2]=='choosing_pair','Old pair clicks cannot carry into a new picker')
cfg.selection_pair=P.pack('pair_choice','choose','right');tick()
assert(sent[#sent]==P.pack('pair_choice','recheck','1+2',2))
E.reply(actor,P.pack('pair_choice','confirmed','1+2','none+none'));tick()
assert(P.unpack(cfg.selection_state)[2]=='choosing_pair','An old roster acknowledgement cannot approve seats')
E.reply(actor,P.pack('pair_choice','rechecked','1+2','none+none'));tick();state=P.unpack(cfg.selection_state)
assert(state[2]=='selected'and state[7]=='right','The explicit second anchor survives into the scene start')
sofa_open('pair_moved');cfg.selection_pair=P.pack('pair_moved','choose','left');tick()
E.reply(actor,P.pack('pair_moved','unavailable','participant_unavailable','2'));tick()
assert(P.unpack(cfg.selection_state)[3]=='participant_unavailable' and authorized=='pair_moved')
sofa_open('pair_cancel');cfg.selection_pair=P.pack('pair_cancel','cancel');tick();assert(P.unpack(cfg.selection_state)[2]=='cancelled'and authorized=='pair_cancel')
choices={choices[1]};sofa_open('one_pair');state=P.unpack(cfg.selection_state);assert(state[2]=='selected'and state[7]=='left','A single eligible pair skips the extra picker')
print('Sofa picker passed: two visible choices, explicit second anchor, stale-token rejection, Cancel and one-pair shortcut.')
