package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;'..package.path
local garments = require("SceneZOI.ContactGarments")
local settings = require("SceneZOI.Settings")
local enabled, base, extra = settings.hand_placement()
assert(enabled and base == 3 and extra == 15)

local waist, thigh = 0x10000, 0x40000
local function outfit(slots, style)
    local final = {StyleCategory=style, Outfit={Garments=slots}}
    return garments.read({AppearanceComponent={AppearanceSetting={FinalStyle=final}}})
end
local function margin(expected, snapshot, points, b, e)
    local cm = garments.margin(snapshot, points, "l", b or base, e or extra)
    assert(math.abs(cm * 10 - expected) < 1e-7,
        ("expected %d mm, got %g cm"):format(expected, cm))
end

local top = {BodyFlags=waist, CoveredFlags=thigh}
local layered = outfit({Top=top, Jacket=top})
margin(3, nil, {waist})
margin(3, outfit({}), {waist})
margin(3, layered, {})
margin(3, layered, {thigh})
margin(3, layered, {waist, thigh, thigh})
margin(18, layered, {waist, thigh})
margin(18, layered, {waist, waist})
margin(15, layered, {waist}, 0, 15)
margin(3, layered, {waist}, 3, 0)
margin(0, layered, {waist}, 0, 0)
margin(45, layered, {waist}, 15, 30)
margin(12, outfit({}), {waist}, 12, 30)

local skirt = outfit({Bottom={BodyFlags=waist | thigh, MeshId="skirt"}})
margin(18, skirt, {waist})
margin(3, skirt, {thigh})
margin(18, outfit({Bottom={BodyFlags=thigh, MeshId="pants"}}), {thigh})
margin(3, outfit({Full={BodyFlags=waist}}, "Swimwear"), {waist})
margin(3, outfit({Gloves=top, Socks=top, Bottom={MeshId="tights", BodyFlags=waist}}), {waist})

print("Hand placement passed: millimeters, bare skin, thin layers, coverage threshold, skirts, zero and stacked garments.")

-- Exercise the actual scene loader and the per-actor plan. A wrist declaration
-- must neither start a solver on its own nor count as a second contact.
local subsystems = require("SceneZOI.Subsystems")
local sfx = require("SceneZOI.Sfx")
local loadAudio = sfx.load
sfx.load = function() return {} end
local wrist = {type="holding_wrist", actor="a", target="b"}
local waistHold = {type="holding_waist", actor="a", target="b"}
local hand = {type="holding_hand", actor="b", target="a"}
local function contact(actions)
    local node = {id="grip", participants={a={body="male"},b={body="female"}}, actions=actions}
    for _, item in ipairs(subsystems.load(node, 1)) do
        if item.id == "hand_contact" then
            local ctx = {node=node}
            local session = {bindings={a={actor={Mesh={}}},b={actor={Mesh={}}}},clock={elapsed=0}}
            assert(item.engine.prepare(ctx, session))
            item.engine.enter(ctx)
            return ctx
        end
    end
end
assert(not contact({wrist}), "Wrist-only scenes must skip hand placement")
assert(not contact({{type="holding_arm",actor="a",target="b"}}))
assert(not contact({{type="holding_palm",actor="a",target="b"}}))
assert(not contact({{type="holding_unknown",actor="a",target="b"}}))
assert(not package.loaded["SceneZOI.SurfaceSamples"], "Metadata-only actions cannot load hand samples")
local function loaded()
    local files={}
    for name in pairs(package.loaded) do
        local module=name:match("^SceneZOI%.Surfaces%.(.+)$")
        if module then files[#files+1]=module end
    end
    table.sort(files)
    return table.concat(files,",")
end
assert(loaded()=="")
local single=assert(contact({waistHold}))
assert(loaded()=="Bones,female_waist,male_palm", loaded())
local second=assert(contact({waistHold}))
assert(single.byrole.a~=second.byrole.a and single.byrole.a.ref.palm==second.byrole.a.ref.palm)
assert(single.byrole.b.ref.waist==second.byrole.b.ref.waist, "Samples must be shared between sessions")
local self=assert(contact({{type="holding_thigh",actor="a",target="a"}}))
assert(self.byrole.a.ref.thigh and self.byrole.a.ref.palm and not self.byrole.b)
assert(loaded()=="Bones,female_waist,male_palm,male_thigh", loaded())
local module="SceneZOI.Surfaces.female_head"
package.preload[module]=function() error("missing region") end
local missing=assert(contact({{type="holding_head",actor="a",target="b"},waistHold}))
assert(#missing.players==1 and #missing.byrole.a.actions==1 and missing.byrole.a.actions[1].part=="waist")
package.preload[module]=nil

for _, actions in ipairs({{wrist,waistHold}, {waistHold,wrist}}) do
    local ctx = assert(contact(actions))
    local holder = ctx.byrole.a
    assert(#ctx.players == 1 and #holder.actions == 1 and holder.actions[1].part == "waist")
    assert(not next(holder.deps) and #ctx.node.actions == 2)
end
local chain = assert(contact({wrist,waistHold,hand}))
assert(#chain.players == 2 and chain.players[1].role == "a" and chain.players[2].role == "b")
assert(chain.byrole.b.deps[chain.byrole.a] and not chain.byrole.a.deps[chain.byrole.b],
    "A wrist annotation must not create a cycle with a real hand hold")
-- Fast-forward an empty correction to the end of its blend. Counting bone
-- queries catches diagnostic scans even if they never change the output.
local engine=require("SceneZOI.HandContact")
local config=require("SceneZOI.Config")
assert(config.hand_placement_diagnostics==false)
for _,diagnostics in ipairs({false,true}) do
    config.hand_placement_diagnostics=diagnostics
    local ctx=assert(contact({waistHold}))
    local holder=ctx.byrole.a
    local reads=0
    local post={
        AdditiveBones={Num=function()return 0 end, ToTable=function()return {} end},
        IsValid=function()return true end
    }
    holder.a.GetPostProcessInstance=function()return post end
    holder.a.GetBoneIndex=function()reads=reads+1;return -1 end
    holder.phase,holder.at="blend",0
    for i=1,6 do
        ctx.session.clock.elapsed=i
        engine.sample(ctx)
    end
    assert(holder.phase=="done" and holder.checks==(diagnostics and 4 or 0))
    assert((reads>0)==diagnostics)
    engine.restore(ctx)
end
config.hand_placement_diagnostics=false

-- Check all first-use module names and both halves of the source reference.
local samples=require("SceneZOI.SurfaceSamples")
local counts={waist=326,belly=260,chest=220,shoulder=246,thigh=432,hand=204,crotch=170,head=182,palm=44}
for part,total in pairs(counts) do
    if part~="palm" then assert(engine.target_region("holding_"..part)==part) end
    for _,body in ipairs({"male","female"}) do
        local patch=assert(samples.get(body,part))
        assert(#patch.l>0 and #patch.r>0 and #patch.l+#patch.r==total)
    end
end
assert(not loaded():find("wrist",1,true))
print("Hand contact passed: regional loads, shared samples, fallback and optional diagnostics.")
sfx.load = loadAudio
print("Wrist grips passed: authored wrist pose, independent waist fit and hand dependencies.")
