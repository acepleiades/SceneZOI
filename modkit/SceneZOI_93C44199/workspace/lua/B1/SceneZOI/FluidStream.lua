-- One finite pulse emitted from a moving socket. Each pulse owns one transient
-- component, in world space once launched. All distances are in centimetres.
local Contact = require("SceneZOI.FluidContact")
local M = {}
local RINGS, SIDES = 14, 8
local GRAVITY, LIMIT = 980, 1.1
local triangles, circle = {}, {}
for j = 0, SIDES-1 do
    local angle = j * 2 * math.pi / SIDES
    circle[j] = {math.cos(angle), math.sin(angle)}
end
for i = 0, RINGS-1 do
    for j = 0, SIDES-1 do
        local l, r = i*SIDES+j, i*SIDES+(j+1)%SIDES
        for _, index in ipairs({l,r,l+SIDES,r,r+SIDES,l+SIDES}) do
            triangles[#triangles+1] = index
        end
    end
end

local function endpoint(component, profile)
    local transform = component:GetSocketTransform(profile.chain[#profile.chain], 0)
    local offset = profile.offset
    local point = UE.UKismetMathLibrary.TransformLocation(transform, UE.FVector(offset[1],offset[2],offset[3]))
    local pivot = transform.Translation
    return point, point.X-pivot.X, point.Y-pivot.Y, point.Z-pivot.Z
end

function M.launch(shot, actor, component, profile, index)
    local pulse = profile.pulses[index]
    local origin, x, y, z = endpoint(component, profile)
    local length = math.sqrt(x*x+y*y+z*z)
    assert(length > .001 and length < 100, "Invalid emission direction")
    shot.origin, shot.actor, shot.source = origin, actor, component
    shot.profile, shot.pulse, shot.time = profile, pulse, 0
    local k = pulse.speed/length
    shot.x, shot.y, shot.z = x*k, y*k, z*k
    -- Perpendicular to the trajectory plane, including a near-vertical launch.
    local h = math.sqrt(x*x+y*y)
    if h < 1e-5 then shot.sx, shot.sy = 1, 0 else shot.sx, shot.sy = -y/h, x/h end

    local class = assert(UE.UClass.Load("/Script/ProceduralMeshComponent.ProceduralMeshComponent"), "No procedural mesh")
    local mesh = assert(actor:AddComponentByClass(class, true, UE.FTransform(), false))
    shot.mesh = mesh
    mesh:SetCollisionEnabled(0)
    mesh:SetGenerateOverlapEvents(false)
    mesh:SetCastShadow(false)
    mesh:K2_SetWorldLocation(origin, false, nil, true)
    local material = assert(UE.UObject.Load("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"))
    local mid = assert(mesh:CreateDynamicMaterialInstance(0, material))
    local color = profile.color
    mid:SetVectorParameterValue("Color", UE.FLinearColor(color[1], color[2], color[3], 1))
    mid:SetScalarParameterValue("Roughness", .16)
end

local function position(shot, t)
    local p = shot.origin
    return UE.FVector(p.X+shot.x*t, p.Y+shot.y*t, p.Z+(shot.z-.5*GRAVITY*t)*t)
end

local function world_hit(actor, a, b)
    -- Beds and shower stalls can enclose the outlet in one or more solid
    -- collision hulls. Starting inside a hull isn't a surface crossing.
    -- Retry this segment only, so later entry into the same object still hits.
    local ignored = {actor}
    for _ = 1, 5 do
        local hit = UE.FHitResult()
        local found, result = inzoi.UB1FunctionLibrary.B1LineTraceSingle(hit, actor, a, b, false, ignored,
            UE.ECollisionChannel.ECC_Visibility)
        if not found then return end
        local _, inside, _, _, _, p, _, _, _, other = UE.UGameplayStatics.BreakHitResult(result or hit)
        if not inside then
            local x,y,z = b.X-a.X,b.Y-a.Y,b.Z-a.Z
            local distance = math.max(1e-9, x*x+y*y+z*z)
            return math.max(0, math.min(1, ((p.X-a.X)*x+(p.Y-a.Y)*y+(p.Z-a.Z)*z)/distance))
        end
        if not other then return 0 end
        ignored[#ignored+1] = other
    end
    return 0
end

-- Only trace newly travelled distance. Do not predict where a partner will
-- be standing at the end of the arc from their pose at the start.
local function advance(shot, age, frame)
    local a = position(shot, shot.time)
    while shot.time < age do
        local t = math.min(age, shot.time+1/30)
        local b = position(shot, t)
        local fraction = math.min(world_hit(shot.actor, a, b) or 2, Contact.segment(frame, a, b) or 2)
        if fraction <= 1 then
            shot.time = shot.time + (t-shot.time)*fraction
            shot.hit = true
            return
        end
        a, shot.time = b, t
    end
end

local function draw(shot, first, last)
    local points, normals, uvs = {}, {}, {}
    local sx, sy, pulse = shot.sx, shot.sy, shot.pulse
    local dx,dy,dz = 0,0,0
    if first == 0 then
        -- Keep the trailing end at the animated outlet while fluid is flowing.
        local p = endpoint(shot.source, shot.profile)
        dx,dy,dz = p.X-shot.origin.X,p.Y-shot.origin.Y,p.Z-shot.origin.Z
    end
    for i = 0, RINGS do
        local f = i/RINGS
        local t = first+(last-first)*f
        local tail = (1-f)^3
        local x,y,z = shot.x*t+dx*tail, shot.y*t+dy*tail, (shot.z-.5*GRAVITY*t)*t+dz*tail
        local vz = shot.z-GRAVITY*t
        local nx,ny,nz = sy*vz, -sx*vz, sx*shot.y-sy*shot.x
        local length = math.max(1e-5, math.sqrt(nx*nx+ny*ny+nz*nz))
        nx,ny,nz = nx/length,ny/length,nz/length
        local radius = pulse.radius * (.5+.55*f*f) * math.min(1, math.sqrt(pulse.speed/length))
        if i == 0 or i == RINGS then radius = .01 end
        for j = 0, SIDES-1 do
            local c, s = circle[j][1], circle[j][2]
            local u,v,w = sx*c+nx*s, sy*c+ny*s, nz*s
            points[#points+1] = UE.FVector(x+u*radius,y+v*radius,z+w*radius)
            normals[#normals+1] = UE.FVector(u,v,w)
            uvs[#uvs+1] = UE.FVector2D(j/SIDES, f)
        end
    end
    if shot.drawn then
        shot.mesh:UpdateMeshSection(0, points, normals, uvs, {}, {})
    else
        shot.mesh:CreateMeshSection(0, points, triangles, normals, uvs, {}, {}, false)
        shot.drawn = true
    end
end

function M.sample(shot, age, frame)
    local first = math.max(0, age-shot.pulse.duration)
    if first >= LIMIT then return false end
    if age <= 0 then return true end
    if not shot.hit then advance(shot, math.min(age, LIMIT), frame) end
    if first >= shot.time then return false end
    draw(shot, first, shot.time)
    return true
end

function M.destroy(shot)
    if not shot.mesh then return end
    local known, valid = pcall(function() return UE.UKismetSystemLibrary.IsValid(shot.mesh) end)
    if not known or valid ~= false then shot.mesh:K2_DestroyComponent(shot.actor) end
    shot.mesh = nil
end

return M
