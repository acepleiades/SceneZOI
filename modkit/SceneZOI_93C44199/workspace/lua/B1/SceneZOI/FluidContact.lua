-- Scene participants have collision disabled. Treat the Hand Placement
-- samples as small, front-facing discs in the current animated pose.
local M = {}
local regions = {
    -- Surface, nearby bone, conservative search radius in cm.
    {"head", "head", 23}, {"chest", "spine_04", 30}, {"shoulder", "spine_04", 36},
    {"belly", "spine_02", 29}, {"waist", "spine_01", 31}, {"crotch", "pelvis", 24},
    {"thigh", "thigh_twistCor_01_l", 34, "l"}, {"thigh", "thigh_twistCor_01_r", 34, "r"},
}

-- ContactMath.skin requests the bones for a patch. Read each transform
-- at most once across all regions and segments in this tick.
local function bone(pose, name)
    local mesh = pose.mesh
    local value = false
    if mesh:GetBoneIndex(name) >= 0 then
        local t = mesh:GetSocketTransform(name, 0)
        local p, q, s = t.Translation, t.Rotation, t.Scale3D
        if s.X*s.Y*s.Z > 1e-7 then
            value = {p.X,p.Y,p.Z, q.X,q.Y,q.Z,q.W, s.X,s.Y,s.Z}
        end
    end
    pose[name] = value
    return value
end
local lazy = {__index=bone}

-- Cull against the dominant bone before blending up to eight transforms.
-- Rotate the segment midpoint into each bone's axes just once per segment.
-- Allow the whole segment, the disc radius and 10 cm of secondary motion
-- scaled by the weight on the remaining bones.
local function candidate(s, t, a)
    if not t then return true end
    if t.query ~= s then
        t.query = s
        local x,y,z = s.x+.5*s.dx-t[1], s.y+.5*s.dy-t[2], s.z+.5*s.dz-t[3]
        local i,j,k,w = -t[4],-t[5],-t[6],t[7]
        local u,v,r = j*z-k*y, k*x-i*z, i*y-j*x
        t.mx = x+2*(w*u+j*r-k*v)
        t.my = y+2*(w*v+k*u-i*r)
        t.mz = z+2*(w*r+i*v-j*u)
    end
    local x,y,z = t.mx-a[3]*t[8], t.my-a[4]*t[9], t.mz-a[5]*t[10]
    local radius = s.radius + 10*(1-a[2])
    return x*x+y*y+z*z <= radius*radius
end

local function field(pose, body, region, s)
    local points = pose.fields[region]
    if not points then
        local patch = require("SceneZOI.SurfaceSamples").get(body, region[1])
        points = {patch=patch}
        pose.fields[region] = points
    end
    if points.patch then
        local waiting = {}
        for side, surface in pairs(points.patch) do
            if not region[4] or side == region[4] then
                for _, list in ipairs(surface) do
                    local a = list[1]
                    if not points[list] and candidate(s, pose[a[1]], a) then
                        points[list] = true
                        waiting[#waiting+1] = list
                    end
                end
            end
        end
        if #waiting > 0 then
            for _,p in ipairs(require("SceneZOI.ContactMath").skin(pose,waiting,true)) do
                points[#points+1] = p
            end
        end
    end
    return points
end

-- Squared distance to the segment, including the endpoints. A fast pulse
-- can cross an entire region between samples.
local function near(s, p, radius)
    if not p then return false end
    local x,y,z = p[1]-s.x, p[2]-s.y, p[3]-s.z
    local t = math.max(0, math.min(1, (x*s.dx+y*s.dy+z*s.dz)/s.length2))
    x,y,z = x-t*s.dx, y-t*s.dy, z-t*s.dz
    local r = radius*math.max(1,p[8],p[9],p[10])
    return x*x+y*y+z*z <= r*r
end

local function intersect(s, points)
    local dx,dy,dz = s.dx,s.dy,s.dz
    for _, p in ipairs(points) do
        local n = p.n
        local speed = dx*n[1]+dy*n[2]+dz*n[3]
        if speed < -1e-6 then
            local x,y,z = p[1]-s.x, p[2]-s.y, p[3]-s.z
            local t = (x*n[1]+y*n[2]+z*n[3])/speed
            if t >= 0 and t <= 1 and t < s.best then
                x,y,z = x-t*dx, y-t*dy, z-t*dz
                if x*x+y*y+z*z <= 2.25^2 then s.best = t end
            end
        end
    end
end

local function check(cache, person, s)
    local pose = cache[person]
    if not pose then
        local actor = person.actor
        local mesh = actor and (not actor.IsValid or actor:IsValid()) and actor.Mesh
        if not mesh or (mesh.IsValid and not mesh:IsValid()) then cache[person] = false; return end
        pose = setmetatable({mesh=mesh, fields={}}, lazy)
        cache[person] = pose
    end
    if not near(s, pose.pelvis, 115) then return end
    for _, region in ipairs(regions) do
        if near(s, pose[region[2]], region[3]) then
            intersect(s, field(pose, person.body, region, s))
        end
    end
end

-- The caller owns a new frame for each emitter tick. No native references
-- or sampled positions survive a tick or an outfit change.
function M.segment(frame, from, to)
    local dx,dy,dz = to.X-from.X, to.Y-from.Y, to.Z-from.Z
    local length2 = dx*dx+dy*dy+dz*dz
    if length2 < 1e-10 then return end
    local s = {x=from.X,y=from.Y,z=from.Z,dx=dx,dy=dy,dz=dz,length2=length2,best=2,radius=.5*math.sqrt(length2)+2.25}
    local cache = frame.fluidContacts or {}
    frame.fluidContacts = cache
    local owner = frame.owner
    for _, person in ipairs(frame.participants) do
        if person ~= owner and not (owner.id and owner.id == person.id)
            and person.actor ~= owner.actor and cache[person] ~= false
            and (person.body == "female" or person.body == "male") then
            -- Losing one native wrapper must not discard other receivers.
            if not pcall(check, cache, person, s) then cache[person] = false end
        end
    end
    if s.best <= 1 then return s.best end
end
return M
