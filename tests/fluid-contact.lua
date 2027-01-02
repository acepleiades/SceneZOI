package.path = "modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;" .. package.path
local contact = require("SceneZOI.FluidContact")
assert(not package.loaded["SceneZOI.SurfaceSamples"], "Loading the renderer must not load samples")
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function receiver(id, x, body)
    local mesh = {x=x, reads={}, valid=true}
    function mesh:IsValid() return self.valid end
    function mesh:GetBoneIndex(b)
        return (b=="pelvis" or b=="head" or b=="spine_04") and 0 or -1
    end
    function mesh:GetSocketTransform(b, space)
        assert(space==0)
        self.reads[b] = (self.reads[b] or 0)+1
        local z = b=="pelvis" and -65 or b=="head" and 0 or -43
        return {Translation=vec(self.x,0,z),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    end
    return {actor={Mesh=mesh},body=body or "female",id=id}
end
local owner = receiver(1, 1, "male")
local function frame(...)
    return {owner=owner,participants={owner,...}}
end

local a,b = vec(0,0,0),vec(50,0,0)
local invalid, far, duplicate = receiver(2,10), receiver(3,500), receiver(1,5)
invalid.actor.Mesh.valid = false
local broken = receiver(4,1)
function broken.actor.Mesh:GetBoneIndex() error("stale native wrapper") end
assert(not contact.segment(frame(invalid,far,broken,duplicate),a,b))
assert(not next(owner.actor.Mesh.reads) and not next(duplicate.actor.Mesh.reads))
assert(not next(invalid.actor.Mesh.reads) and far.actor.Mesh.reads.pelvis==1 and not far.actor.Mesh.reads.head)
assert(not package.loaded["SceneZOI.SurfaceSamples"], "A distant actor must not load any region")

-- Use the real rig's head samples. Aim into a sample along its outward normal.
local samples = require("SceneZOI.SurfaceSamples")
for _, body in ipairs({"male","female"}) do
    local target = receiver(5,0,body)
    local sample
    for _, point in ipairs(samples.get(body,"head").l) do
        if #point==1 and point[1][1]=="head" then sample=point[1]; break end
    end
    local function offset(distance)
        return vec(sample[3]+distance*sample[6],sample[4]+distance*sample[7],sample[5]+distance*sample[8])
    end
    local hit = contact.segment(frame(target),offset(4),offset(-2))
    assert(hit and hit>0 and hit<=.667, "Expected a front-facing " .. body .. " head hit")
end

-- Two weighted bones define a moving plane at X = mesh.x + 1 cm.
local scans = 0
samples.get = function(_, region)
    assert(region=="head", "Distant regions should not be skinned")
    scans = scans+1
    return {l={}, r={{{"head",.5,0,0,0,-1,0,0},{"spine_04",.5,2,0,43,-1,0,0}}}}
end
local near,other = receiver(6,9),receiver(7,29)
local f = frame(other,broken,near)
assert(contact.segment(f,a,b)==.2, "Earliest receiver wins")
assert(contact.segment(f,a,b)==.2 and scans==2, "One field per region per receiver per tick")
assert(near.actor.Mesh.reads.head==1 and near.actor.Mesh.reads.spine_04==1)
assert(not contact.segment(f,b,a), "Ignore outgoing paths")
assert(not contact.segment(f,vec(0,3,0),vec(50,3,0)), "Reject points beyond the disc")
assert(not contact.segment(f,a,a), "Ignore zero length")
near.actor.Mesh.x=19
assert(contact.segment(frame(near),a,b)==.4, "Refresh the pose on the next tick")
assert(contact.segment(frame(near),a,vec(20,0,0))==1, "Count an endpoint hit")
assert(contact.segment(frame(near),vec(20,0,0),b)==0, "Count an initial hit")
-- A first, distant ray must not suppress a later hit in the same frame.
-- With a quarter-turn and nonuniform scale, local X=6 becomes world Y=12.
local rotated = receiver(9,0)
local m = rotated.actor.Mesh
local original = m.GetSocketTransform
function m:GetSocketTransform(bone, space)
    local value = original(self,bone,space)
    value.Rotation = {X=0,Y=0,Z=.5^0.5,W=.5^0.5}
    value.Scale3D.X = 2
    return value
end
samples.get = function(_, region)
    if region=="head" then return {l={{{"head",1,6,0,0,-1,0,0}}}, r={}} end
end
local tick = frame(rotated)
assert(not contact.segment(tick,vec(0,-12,0),vec(0,-10,0)))
local fraction = contact.segment(tick,vec(0,11,0),vec(0,13,0))
assert(fraction and math.abs(fraction-.5)<1e-6)
print("Fluid contact passed with weighted surfaces, moving receivers, invalid actors and lazy sampling.")
