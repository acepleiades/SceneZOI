package.path="modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;"..package.path
local profile=require("SceneZOI.EmissionProfile")
local actor,component={},{}
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function noop()end
local function near(a,b) assert(math.abs(a-b)<1e-6,tostring(a).." differs from "..tostring(b)) end
local frame={owner={actor=actor},participants={}}
local receiver,world,traces,overlaps
package.loaded["SceneZOI.FluidContact"]={
    segment=function(current) assert(current==frame);return receiver end,
}
local stream=require("SceneZOI.FluidStream")
local function new_mesh()
    local mesh={SetGenerateOverlapEvents=noop,SetCastShadow=noop}
    function mesh:SetCollisionEnabled(mode)assert(mode==0)end
    function mesh:K2_SetWorldLocation(p)self.origin=p end
    function mesh:CreateDynamicMaterialInstance()return {SetVectorParameterValue=noop,SetScalarParameterValue=noop}end
    function mesh:CreateMeshSection(slot,points,triangles,normals,uv,colors,tangents,collision)
        assert(not self.points and slot==0 and not collision and #triangles>0)
        for _,i in ipairs(triangles)do assert(i>=0 and i<#points)end
        assert(#points==#normals and #points==#uv)
        self.points=points
    end
    function mesh:UpdateMeshSection(slot,points)
        assert(slot==0 and #self.points==#points)
        self.points=points
    end
    function mesh:K2_DestroyComponent(owner)
        assert(owner==actor and not self.destroyed)
        self.destroyed=true
    end
    return mesh
end
function actor:AddComponentByClass()return new_mesh()end
local rotation="forward"
function component:GetSocketTransform(bone,space)
    assert(bone=="spline_05_x" and space==0)
    return {Translation=vec(1,2,3)}
end
UE={FVector=vec,FTransform=noop,FVector2D=vec,FLinearColor=noop,FHitResult=noop,
    ECollisionChannel={ECC_Visibility=3},UClass={Load=function()return {}end},UObject={Load=function()return {}end},
    UKismetMathLibrary={TransformLocation=function(t,v)
        near(v.X,0)
        near(v.Y,-3.64)
        near(v.Z,0.06)
        if rotation=="up" then return vec(1,2,6.64)end
        return vec(1-v.Y,2,3)
    end},
    UKismetSystemLibrary={IsValid=function(c)return not c.destroyed end},
    UGameplayStatics={BreakHitResult=function(p)return true,p.inside or false,0,0,nil,p,nil,nil,nil,p.other end}}
inzoi={UB1FunctionLibrary={B1LineTraceSingle=function(_,owner,a,b,complex,ignored,channel)
    assert(owner==actor and not complex and ignored[1]==actor and channel==3)
    traces=traces+1
    if overlaps then
        for i,object in ipairs(overlaps)do
            if not ignored[i+1] then return true,{inside=true,other=object} end
            assert(ignored[i+1]==object)
        end
    end
    if not world then return false end
    return true,vec(a.X+(b.X-a.X)*world,a.Y+(b.Y-a.Y)*world,a.Z+(b.Z-a.Z)*world)
end}}

local function launch(i)
    traces=0
    local shot={}
    stream.launch(shot,actor,component,profile,i)
    return shot
end
local function destroy(shot)
    local mesh=shot.mesh
    stream.destroy(shot)
    stream.destroy(shot)
    assert(mesh.destroyed)
end

-- A moving participant may be closer than a wall, or behind it.
for _,fractions in ipairs({{.7,.2},{.3,.9},{.8,nil},{nil,.4}})do
    world,receiver=fractions[1],fractions[2]
    local shot=launch(1)
    assert(stream.sample(shot,0,frame) and traces==0)
    assert(stream.sample(shot,.03,frame))
    near(shot.time,.03*math.min(world or 1,receiver or 1))
    assert(shot.hit and traces==1)
    assert(stream.sample(shot,.1,frame) and traces==1)
    assert(not stream.sample(shot,.31,frame))
    destroy(shot)
end
-- A shower can report two overlapping volumes at the source. The next
-- segment must still be able to hit those same actors from outside.
local stall,prop={},{}
overlaps,world,receiver={stall,prop},nil,nil
local enclosed=launch(1)
assert(stream.sample(enclosed,.02,frame) and traces==3 and not enclosed.hit)
near(enclosed.time,.02)
overlaps,world={},.6
assert(stream.sample(enclosed,.04,frame) and traces==4 and enclosed.hit)
near(enclosed.time,.032)
destroy(enclosed)
-- A separate blocker in the very same segment still stops the stream.
overlaps,world={stall},.4
local blocked=launch(1)
assert(stream.sample(blocked,.02,frame) and traces==2 and blocked.hit)
near(blocked.time,.008)
destroy(blocked)
overlaps,receiver={stall,prop},.2
local closer=launch(1)
assert(stream.sample(closer,.02,frame) and traces==3 and closer.hit)
near(closer.time,.004)
destroy(closer)
-- An unresolved or pathological overlap must not loop forever.
overlaps,world,receiver={{},{},{},{},{},{}},nil,nil
local stuck=launch(1)
assert(not stream.sample(stuck,.02,frame) and traces==5)
destroy(stuck)
overlaps=nil
local shot=launch(2)
near(shot.origin.X,4.64)
near(shot.x,profile.pulses[2].speed)
assert(stream.sample(shot,.1,frame) and traces==3)
-- The last ring has a nonzero radius. Measure its center across opposite vertices.
local points=shot.mesh.points
local tip=points[#points]
near((tip.X+points[#points-4].X)*.5,shot.x*.1)
assert(tip.Z < -4.8 and tip.Z > -5)
assert(stream.sample(shot,.2,frame))
assert(not stream.sample(shot,3,frame),"no hit must still expire")
destroy(shot)

rotation="up"
shot=launch(3)
assert(stream.sample(shot,.12,frame))
for _,p in ipairs(shot.mesh.points) do
    assert(math.abs(p.X)+math.abs(p.Y)+math.abs(p.Z)<100,"invalid vertical path")
end
destroy(shot)

-- The Unity emitters last one second at 0.75 simulation speed.
assert(#profile.pulses==10)
for burst=0,1 do
    local start=2*burst
    for i=1,5 do
        local p=profile.pulses[burst*5+i]
        near(p.delay,start+(i-1)*4/15)
        near(p.delay+p.duration,start+i*4/15)
        near(p.speed,profile.pulses[i].speed)
        near(p.radius,profile.pulses[i].radius)
    end
end
