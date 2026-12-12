package.path = 'modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;' .. package.path
local hover = require('SceneZOI.HoverOutline')
local parent, dynamic, volume_class, context = {}, {}, {}, {}
local volumes, scans = {}, 0
local function label(opacity)
    return {opacity=opacity, IsValid=function(self) return not self.dead end,
        GetRenderOpacity=function(self) return self.opacity end,
        SetRenderOpacity=function(self, value) assert(not self.dead); self.opacity=value end}
end
local name, menu_name = label(.75), label(1)
local window = {BW_Text_Name=name, IsValid=function() return true end}
local registry = {Find=function(_, kind)
    assert(kind == 'CursorActorInfo')
    return window
end}
inzoi = {EB1ManagerType={UI='UI'}, EB1UIType={CursorActorInfo='CursorActorInfo'},
    UB1System={Get=function() return {ManagerMap={Find=function(_, kind)
        assert(kind == 'UI')
        return {CachedWindowMap=registry}
    end}} end}}
UE = {
    UClass = {Load=function(path) assert(path == "/Script/Engine.PostProcessVolume"); return volume_class end},
    UObject = {Load=function(path) assert(path == "/Game/Sample/Materials/M_OutlinePostProcess.M_OutlinePostProcess"); return parent end},
    UMaterialInstanceDynamic = {StaticClass=function() return dynamic end},
    UGameplayStatics = {GetAllActorsOfClass=function(actor, kind)
        assert(actor == context and kind == volume_class)
        scans = scans + 1
        return volumes
    end},
}
local function material(source, width)
    return {
        Parent=source, width=width, IsA=function(_, kind) return kind == dynamic end,
        IsValid=function(self) return not self.dead end,
        K2_GetScalarParameterValue=function(self, key) assert(key == 'Thickness'); return self.width end,
        SetScalarParameterValue=function(self, key, value)
            assert(key == 'Thickness' and not self.dead)
            self.width = value
        end,
    }
end
local function volume(...)
    local array = {}
    for _, effect in ipairs({...}) do array[#array+1] = {Object=effect} end
    return {Settings={WeightedBlendables={Array=array}}}
end
local native, disabled, other = material(parent, 2), material(parent, 0), material({}, 8)
local first, second = {}, {}
volumes = {volume(native, disabled, other)}
hover.focus(nil) -- Only background sessions.
assert(native.width == 2 and scans == 0 and name.opacity == .75)
hover.focus(first, context, .2)
hover.focus(first, context, .2)
assert(native.width == 0 and disabled.width == 0 and other.width == 8 and scans == 1)
hover.leave(second)
assert(native.width == 0 and name.opacity == 0)
local next_name = label(.6)
window.BW_Text_Name = next_name
hover.focus(first, context, .2)
assert(name.opacity == .75 and next_name.opacity == 0)
local replacement = material(parent, 3)
volumes = {volume(replacement, disabled, other)}
hover.focus(first, context, 2)
assert(native.width == 2 and replacement.width == 0)
hover.focus(second, context, .2)
hover.leave(first)
assert(replacement.width == 0 and next_name.opacity == 0, 'Moving between active sessions preserves suppression')
hover.focus(nil)
assert(next_name.opacity == .6 and menu_name.opacity == 1)
assert(replacement.width == 3 and disabled.width == 0 and other.width == 8)
hover.focus(second, context, .2)
replacement.width = 5 -- Another effect owner made a later change.
next_name.opacity = .4
hover.leave(second)
assert(replacement.width == 5 and next_name.opacity == .4)
window = nil -- The game can create the widget on first hover.
hover.focus(first, context, .2)
window = {BW_Text_Name=next_name, IsValid=function() return true end}
hover.focus(first, context, .2)
assert(next_name.opacity == 0)
next_name.dead = true
replacement.dead = true
hover.leave() -- A world teardown can destroy the native material first.
print('World hover outline and name passed: focus, replacement, late creation and restoration.')
