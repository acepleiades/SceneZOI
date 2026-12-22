package.path="modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;"..package.path
local events = {}
package.loaded["SceneZOI.Diagnostics"] = {record=function(name, fields)
    assert(name=="shower_water")
    events[#events+1]=fields.code
end}
local actor, effects = {}, {}
local steam, mist, fault = {}, "/Game/FX/FX_NS/NS_B_SaunaSmoke_002.NS_B_SaunaSmoke_002"
local sound_path,voices="/Mod/Water.Water",{}
package.loaded["SceneZOI.NativeSofas"]={use_sound=function(a)assert(a==actor);return sound_path end}
package.loaded["SceneZOI.SoundNative"]={
    create=function(v,a,spec,kind)
        assert(a==actor and kind=="sfx")
        voices[#voices+1]=v
        v.component={
            SetSound=function(_,clip) v.clip=clip.path end,
            Play=function() v.plays=(v.plays or 0)+1; v.live=true end,
            IsPlaying=function() return v.live end
        }
    end,
    move=function(v,p) v.height=p.Z end,
    pause=function(v,pause) v.paused=pause end,
    destroy=function(v) v.destroyed=true; v.live=false end,
}
package.loaded["SceneZOI.Furniture"] = {actor=function(id) assert(id=="7"); return actor end}
inzoi = {EB1SlotType={Fx=1}, UB1FXComponent={StaticClass=function() return "FX" end}}
UE = {FTransform=function()return {} end, USceneComponent={StaticClass=function()return "scene" end},
      UClass={Load=function(path) assert(path=="/Script/Niagara.NiagaraComponent");return "mist" end},
      FVector=function(x,y,z) return {X=x,Y=y,Z=z} end,
      USoundBase={StaticClass=function()return "sound" end},
      UObject={Load=function(path)
          if path==mist and fault=="missing" then return end
          if path=="/Missing" then return end
          return {path=path,IsA=function(_,c)return c=="sound"end}
      end},
      UKismetMathLibrary={ComposeTransforms=function(t, world)
          if world=="booth" then
              local p=t.Translation
              assert(p.X==0 and p.Y==-95 and p.Z==0)
              assert(t.Scale3D.X==1 and t.Scale3D.Y==1 and t.Scale3D.Z==1)
              return {space="booth"}
          end
          return {Translation={Z=t.Translation.Z+world}}
      end}}
function actor:GetTransform() return "booth" end
function actor:K2_GetComponentsByClass()
    return {{GetName=function()return "head" end, K2_GetComponentToWorld=function()return 3 end}}
end
function actor:AddComponentByClass(class)
    if class=="mist" then
        local fx={plays=0}
        function fx:K2_SetWorldTransform(t) self.space=t.space end
        function fx:SetAsset(asset,reset)
            if fault=="assign" then error("cannot assign") end
            assert(asset.path==mist and reset); self.mist=asset
        end
        function fx:Activate(reset)
            assert(reset and self.mist and self.space=="booth" and not self.destroyed)
            self.plays=self.plays+1; self.active=true
        end
        function fx:SetPaused(value) self.paused=value end
        function fx:IsActive()
            if fault=="gone" then error("booth streamed out") end
            return self.active
        end
        function fx:Deactivate() self.active=false end
        function fx:K2_DestroyComponent(owner) assert(owner==actor); self.destroyed=true end
        steam[#steam+1]=fx
        return fx
    end
    assert(class=="FX")
    local fx={}
    function fx:K2_SetWorldTransform(t) self.height=t.Translation.Z end
    function fx:SetFXObject(o) self.class=o end
    function fx:PlayFXObject() assert(not self.alive and not self.destroyed); self.alive=true end
    function fx:StopFXObject() self.alive=false end
    function fx:K2_DestroyComponent(a) assert(a==actor); self.destroyed=true end
    table.insert(effects,fx)
    return fx
end
local function slot(z, name)
    return {SlotName="stream", ParentComponentName="head", RelativeTransform={Translation={Z=z}},
            SlotComponentData={SlotType=1,FxSlot={NiagaraFXObject=name}}}
end
local W = require("SceneZOI.ShowerWater")
local s = {token="a",furniture={id="7",profile={kind="shower.booth"}}}
actor.RuntimeSlotInfos={slot(3,"splash"),slot(200,"custom")}
W.begin(s)
assert(not s.water)
s.furniture_ready=true
s.furniture.profile.kind="bed.single"
W.begin(s)
assert(#effects==0 and #steam==0)
s.furniture.profile.kind="shower.booth"
W.begin(s); W.begin(s)
assert(#effects==1 and effects[1].class=="custom" and effects[1].height==203)
local voice=assert(voices[1])
local fog=assert(s.water.steam)
assert(#steam==1 and steam[1]==fog and fog.plays==1)
assert(#voices==1 and voice.height==203 and voice.plays==1 and voice.clip==sound_path)
W.tick(s,1,0)
assert(voice.paused and fog.paused and s.water.elapsed==0)
for _=1,5 do
    W.tick(s,11.5,1)
    assert(#effects==2 and effects[1].alive and effects[2].alive)
    W.tick(s,0.61,1)
    assert(effects[1].alive~=effects[2].alive)
end
assert(not voice.paused and voice.plays==1 and #voices==1,'Stream renewal must not restart the audio')
assert(not fog.paused and fog.plays==1 and #steam==1,'One mist across all stream renewals')
fog.active=false
W.tick(s,1,0)
assert(fog.plays==1)
W.tick(s,1,1)
assert(fog.plays==2 and #steam==1)
voice.live=false
W.tick(s,0.31,2)
assert(voice.plays==2,'Finite sounds resume when complete')
W.stop(s); W.stop(s)
assert(voice.destroyed and not voice.live and fog.destroyed and not fog.active)
assert(not s.water and effects[1].destroyed and effects[2].destroyed)
actor.RuntimeSlotInfos={slot(3,"splash")}
W.begin(s)
assert(not s.water and events[#events]=="no_showerhead")
actor.RuntimeSlotInfos={slot(245,"BP_Water_Shower_001"),slot(245,"BP_Water_Shower_002")}
W.begin(s)
assert(effects[3].class=="BP_Water_Shower_002")
W.tick(s,11.5,1)
effects[3].StopFXObject=function()error("booth unloaded")end
W.tick(s,1,1)
assert(not s.water and effects[3].destroyed and effects[4].destroyed and events[#events]=="unavailable")
assert(voices[2].destroyed and steam[2].destroyed)
sound_path="/Missing"
W.begin(s)
assert(s.water and not s.water.voice and events[#events-1]=="sound_unavailable")
W.stop(s)
sound_path=nil
W.begin(s)
assert(s.water and not s.water.voice and #voices==2)
W.stop(s)
sound_path="/Mod/Water.Water"
for _,mode in ipairs({"missing","assign","gone"}) do
    fault=mode
    local count=#steam
    W.begin(s)
    W.tick(s,1,1)
    assert(s.water and not s.water.steam and s.water.voice.live and s.water.effects[1].alive)
    assert(events[#events]=="steam_unavailable" or events[#events-1]=="steam_unavailable")
    if mode=="missing" then assert(#steam==count)
    else assert(#steam==count+1 and steam[#steam].destroyed) end
    W.stop(s)
end
