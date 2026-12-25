package.path = 'modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;' .. package.path
local icons = require('SceneZOI.ThoughtIcons')
local function widget(opacity)
    return {
        opacity=opacity, writes=0,
        IsValid=function(self) return not self.dead end,
        GetRenderOpacity=function(self) return self.opacity end,
        SetRenderOpacity=function(self, value)
            assert(not self.dead)
            if self.fail then error('temporary write failure') end
            self.writes, self.opacity = self.writes+1, value
        end,
    }
end
local function bubble(inner)
    return {BW_WidgetSwitcher_Type=inner,IsValid=function() return true end,
        SetRenderOpacity=function() error('outer bubble belongs to the native animation') end}
end
local function list(items)
    return {reads=0, ToTable=function(self) self.reads=self.reads+1; return items end, Num=function() return #items end}
end
local function handler(pool,active)
    return {
        IsValid=function(self) return not self.dead end,
        IsA=function(_,class) return class == 'speech' end,
        InnerThoughtIconWidgetPool=list(pool), ActiveInnerThoughtIconObjects=list(active),
        WidgetPool={ToTable=function() error('touched speech pool') end},
        ActiveObjects={ToTable=function() error('touched live speech') end},
    }
end
local handlers, lookups = {}, 0
inzoi = {
    UB1System={Get=function()
        lookups = lookups+1
        return {ManagerMap={Find=function(_,key)
            assert(key=='ui')
            return {UIHandlerMap=list(handlers)}
        end}}
    end},
    EB1ManagerType={UI='ui'}, UB1SpeechBubbleUIHandler={StaticClass=function() return 'speech' end},
}
local a,b = {},{}
local portrait, spare, invisible = widget(.75), widget(1), widget(0)
local active={{InnerThoughtIconWidget=bubble(portrait)}}
local pool={bubble(spare),bubble(invisible)}
icons.focus(nil)
assert(lookups==0)
icons.focus(a) -- UI not yet available
handlers[1]=handler(pool,active)
icons.focus(a)
assert(portrait.opacity==0 and spare.opacity==0 and invisible.writes==0)
active[2]={InnerThoughtIconWidget=table.remove(pool,1)}
local extra=widget(.5)
active[3]={InnerThoughtIconWidget=bubble(extra)}
icons.focus(a)
assert(lookups==2 and extra.opacity==0 and spare.writes==1 and portrait.writes==1)
icons.leave(b) -- background exit
icons.focus(b)
icons.leave(a)
assert(portrait.opacity==0 and spare.opacity==0)
spare.opacity=.4 -- another owner changed the value
extra.dead=true
portrait.fail=true
icons.focus(nil)
assert(spare.opacity==.4 and invisible.writes==0 and extra.writes==1)
portrait.fail=false
icons.focus(nil)
assert(portrait.opacity==.75 and lookups==2)
icons.focus(a)
handlers[1].dead=true
local replacement=widget(.8)
handlers[1]=handler({bubble(replacement)},{})
icons.focus(a)
assert(replacement.opacity==0)
a.stopping=true
icons.focus(a)
assert(replacement.opacity==.8 and portrait.opacity==.75 and spare.opacity==.4)
icons.focus(b)
icons.leave() -- save / unload
assert(replacement.opacity==.8)
-- A broken native widget must not prevent its neighbors from being hidden.
local broken, healthy, visible = widget(1), widget(.9), widget(.8)
broken.fail=true
local spares = {bubble(broken), bubble(healthy)}
local active_fault=widget(.6)
active_fault.fail=true
handlers[1]=handler(spares,{{InnerThoughtIconWidget=bubble(active_fault)},{InnerThoughtIconWidget=bubble(visible)}})
icons.focus(b)
assert(healthy.opacity==0 and visible.opacity==0,'One write failure exposed other thoughts')
broken.fail, active_fault.fail=false, false
icons.focus(b)
assert(broken.opacity==0 and active_fault.opacity==0,'Retry failed writes to spare and active icons')
local added=widget(1)
spares[#spares+1]=bubble(added)
icons.focus(b)
assert(added.opacity==0,'Cover new spare widgets before they become active')
local bound=lookups
for _=1,100 do icons.focus(b) end
assert(lookups==bound and handlers[1].InnerThoughtIconWidgetPool.reads==3,'Stable pools need no more scans')
assert(healthy.writes==1 and visible.writes==1 and added.writes==1)
icons.leave()
assert(healthy.opacity==.9 and visible.opacity==.8 and added.opacity==1 and broken.opacity==1 and active_fault.opacity==.6)
print('Native thought icons follow only the controlled session, preserving speech and restoring pooled widgets.')
