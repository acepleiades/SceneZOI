package.path="modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;"..package.path
local D=require("SceneZOI.Diagnostics")
local history,reply,reads="",nil,0
D.save=function(key,value)
    if key=="scene_history" then history=value end
    return true
end
D.load=function(key)
    if key=="selection_handoff" then
        reads=reads+1
        if reply==nil then error("UI unavailable") end
        return reply
    end
    if key=="selection_state" then return "SZ2|next|selected|1+2" end
    if key=="selection_request" then return "SZ2|next|open|1" end
    return ""
end
local function select(token)
    D.record("picker_selected",{picker_id=token,scene_id="test.greeting"})
end
local function row(token)
    for line in history:gmatch("[^\n]+") do
        if line:find("event=picker_handoff",1,true) and line:find("picker_id="..token,1,true) then return line end
    end
end
D.boot("test")
select("confirmed")
D.record("start_requested",{picker_id="confirmed"})
select("denied")
D.record("start_rejected",{picker_id="denied"})
D.tick(1)
assert(reads==0 and not row("confirmed") and not row("denied"))
select("busy")
reply="SZ2|busy|control_changed|3|ui.123"
D.tick(1)
assert(row("busy"):find("code=control_changed") and row("busy"):find("controlled_id=3") and row("busy"):find("ui_boot=ui.123"))
select("missing")
D.tick(1)
assert(not row("missing"),"A stale reply must not explain another selection")
reply=nil
for i=1,4 do D.tick(1) end
assert(row("missing"):find("code=no_ui_report"))
assert(row("missing"):find("request_picker_id=next") and row("missing"):find("state_picker_id=next"))
select("limited")
reply="SZ2|limited|catalog_limited|none|ui.123"
D.tick(1)
assert(not row("limited"),"A retry in progress is not a failure")
D.record("start_requested",{picker_id="limited"})
select("stalled")
reply="SZ2|stalled|watching_selection|none|ui.123"
for i=1,5 do D.tick(1) end
assert(not row("limited") and row("stalled"):find("code=watching_selection") and row("stalled"):find("selection_status=selected"))
select("delayed")
reply="SZ2|delayed|written|none|ui.123"
D.tick(1)
D.record("start_requested",{picker_id="delayed"})
select("lost")
reply="SZ2|lost|written|none|ui.123"
for i=1,5 do D.tick(1) end
assert(not row("delayed") and row("lost"):find("code=start_unobserved"))
local before=reads
D.tick(1)
assert(reads==before,"No polling after the last handoff")
select("abandoned")
D.shutdown()
assert(row("abandoned"):find("code=runtime_unloaded"))
