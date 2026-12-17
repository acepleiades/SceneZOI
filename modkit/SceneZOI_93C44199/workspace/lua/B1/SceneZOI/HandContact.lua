local Math=require("SceneZOI.ContactMath")
local Config=require("SceneZOI.Config")
local M={id="hand_contact"}
local function log(c,msg)print("[Fit17] "..c.node.id.." "..msg)end
local function same(row,name,q)
 if not row or tostring(row.BoneName)~=name or row.Depth~=-1 then return false end
 local t=row.Transform;local p,s,r=t.Translation,t.Scale3D,t.Rotation
 return math.abs(p.X)+math.abs(p.Y)+math.abs(p.Z)+math.abs(s.X)+math.abs(s.Y)+math.abs(s.Z)<1e-8
   and math.abs(r.X-q[1])+math.abs(r.Y-q[2])+math.abs(r.Z-q[3])+math.abs(r.W-q[4])<1e-6
end
local function locate(rows,name,e)
 if same(rows[e.idx],name,e.q) then return e.idx end
 local found
 for i,row in ipairs(rows) do
   if same(row,name,e.q) then
     assert(not found,"ambiguous correction")
     found=i
   end
 end
 return found
end
local function clear(c,p)
 local lease=p.lease
 if not lease then return end
 if not lease.post:IsValid()then p.lease=nil;return end
 local a=lease.post.AdditiveBones;local n=a:Num();local rows=a:ToTable()
 for i=n,1,-1 do
    local row=rows[i]
    local key=tostring(row.BoneName)
    local v=lease.keys[key]
    if v and same(row,key,v.q)then
       a:Remove(i);lease.keys[key]=nil
    end
 end
 log(c,("removed=%d remaining=%d before=%d"):format(n-a:Num(),a:Num(),lease.count))
 p.lease=nil
end
local function set(c,p,alpha)
 local post=p.a:GetPostProcessInstance()
 local array=post.AdditiveBones
 if not p.lease then p.lease={keys={},post=post,count=array:Num()} end
 local lease=p.lease
 assert(lease.post==post,"body changed")
 local prev=array:ToTable()
 for name,t in pairs(p.plan) do
   local base=p.start[name] or {0,0,0,1}
   local v={}
   for j=1,4 do v[j]=base[j]+alpha*(t[j]-base[j]) end
   local k=math.sqrt(v[1]^2+v[2]^2+v[3]^2+v[4]^2)
   for i=1,4 do v[i]=v[i]/k end
   local d=inzoi.FB1AdditiveBoneData();d.BoneName=name;d.Depth=-1
   local x=UE.FTransform()
   x.Rotation=UE.FQuat(v[1],v[2],v[3],v[4])
   x.Translation=UE.FVector(0,0,0);x.Scale3D=UE.FVector(0,0,0);d.Transform=x
   local e=lease.keys[name]
   local idx=e and locate(prev,name,e)
   if idx then
     e.idx=idx
     array:Set(e.idx,d);e.q=v
   else
     array:Add(d);lease.keys[name]={idx=array:Num(),q=v}
   end
 end
 if alpha==1 then
   -- Keys used only by the previous solution have just reached identity.
   for i=array:Num(),1,-1 do
     for name,e in pairs(lease.keys)do
       if e.idx==i and p.retire[name] then
          array:Remove(i);lease.keys[name]=nil
          for _,other in pairs(lease.keys)do if other.idx>i then other.idx=other.idx-1 end end
          break
       end
     end
   end
   log(c,("applied=%d before=%d"):format(array:Num()-lease.count,lease.count))
 end
end
local Settings=require("SceneZOI.Settings")
-- Descriptive holds (including wrists) stay available to add-ons but never
-- load samples, start a fit or link actors' arms. Only these keys drive IK.
local targets={
 holding_waist="waist", holding_belly="belly", holding_chest="chest",
 holding_shoulder="shoulder", holding_thigh="thigh", holding_hand="hand",
 holding_crotch="crotch", holding_head="head"
}
function M.target_region(actionType)
 return targets[actionType]
end
local Garments=require("SceneZOI.ContactGarments")
local sides={"l","r"}
local function bones(set,patches)
 for _,points in pairs(patches)do
  for _,pt in ipairs(points)do for _,a in ipairs(pt)do set[a[1]]=true end end
 end
end
local function pose(p)
 local mesh=p.a
 local out={}
 for b in pairs(p.bones)do
  if mesh:GetBoneIndex(b)>=0 then
   local t=mesh:GetSocketTransform(b,0)
   local v,r,s=t.Translation,t.Rotation,t.Scale3D
   if s.X*s.Y*s.Z>1e-7 then out[b]={v.X,v.Y,v.Z,r.X,r.Y,r.Z,r.W,s.X,s.Y,s.Z} end
  end
 end
 return out
end
local function choices(c,p,now)
 local m=pose(p)
 local best,options={},{l={},r={}}
 -- Each actor has its own pose even when two actors share reference data.
 -- Discard both pose and skinned fields after this scan.
 local targets={}
 for _,s in ipairs(sides)do
  local hand=m["hand_"..s]
  local palm=Math.skin(m,p.ref.palm[s])
  for _,act in ipairs(p.actions)do
   local t=act.to
   local cache=targets[t]
   if not cache then cache={pose=t==p and m or pose(t)};targets[t]=cache end
   local pick
   if palm and hand then
    for _,side in ipairs(sides)do
     if not (t==p and s==side and (act.part=="hand" or act.part=="arm")) then
      local patch=t.ref[act.part][side]
      local field=cache[patch]
      if not field then field=Math.skin(cache.pose,patch,true);cache[patch]=field end
      local score=Math.score(hand,palm,field,s)
      if score and (not pick or score.rank<pick.rank)then
       pick=score;pick.side=side;pick.field=field;pick.palm=palm;pick.m=m;pick.act=act
      end
     end
    end
   end
   if pick then
    log(c,("scan %s.%s %s.%s.%s distance=%.2f facing=%.2f depth=%.2f"):format(p.role,s,t.role,act.part,pick.side,pick.dist,pick.facing,pick.depth))
    if pick.dist<=5 and pick.facing>.20 then
     options[s][act]=pick
     if not best[s] or pick.rank<best[s].rank then best[s]=pick end
    end
   end
  end
 end
 -- Two different declarations take precedence over assigning both
 -- palms to a single patch when both palms pass all proximity checks.
 if #p.actions>1 then
  local low=math.huge
  for _,left in ipairs(p.actions) do
   for _,right in ipairs(p.actions)do
    local l,r=options.l[left],options.r[right]
    if left~=right and l and r and l.rank+r.rank<low then
     low=l.rank+r.rank;best.l,best.r=l,r
    end
   end
  end
 end
 -- Proximity alone can mistake a passing palm for a second grip.
 -- Keep a deliberate single hold when the other hand is nearly edge-on.
 if best.l and best.r and best.l.act==best.r.act then
  local near,other="l","r"
  if best.r.facing>best.l.facing then near,other=other,near end
  if best[near].facing>.8 and best[other].facing<.58 and best[near].dist<best[other].dist then best[other]=nil end
 end
 return best
end
local function verify(c,p)
 local m=pose(p)
 local poses={[p]=m}
 for s,w in pairs(p.choice)do
  if w.fitted then
   local t=w.act.to
   if not poses[t] then poses[t]=pose(t) end
   local field=Math.skin(poses[t],t.ref[w.act.part][w.side],true)
   local v=Math.score(m["hand_"..s],Math.skin(m,p.ref.palm[s]),field,s)
   if v then
    log(c,("check %s.%s %s.%s.%s gap=%.3f dist=%.3f goal=%.1f"):format(p.role,s,t.role,w.act.part,w.side,v.depth,v.dist,w.cm))
   end
  end
 end
end
local function calc(c,p,s)
 local w=p.choice[s];if not w then return end
 local a=w.act
 local cm,hits,bits=Garments.margin(a.to.cover,w.masks,w.side,c.baseMM,c.clothingMM)
 w.cm=cm
 local ok,all,shift,tilt=pcall(Math.fit,w.m,s,w.palm,w.field,cm)
 if not ok then log(c,"declined "..p.role.."."..s.." "..a.part.." "..tostring(all));return end
 w.fitted=true
 for key,value in pairs(all)do p.plan[key]=value end
 log(c,("fit %s.%s %s.%s.%s shift=%.3f tilt=%.2f cloth=%.1f hits=%d mask=%08x original=%.3f"):format(p.role,s,a.to.role,a.part,w.side,shift,tilt,cm,hits,bits,w.depth))
end
-- Follow the simulation clock. This clock pauses with inZOI and is
-- independent of per-scene speed, montage loops and node-local resets.
local function time(c)
 local clock=c.session.clock
 return clock.game_elapsed or clock.elapsed
end
local function reset(c,p)
 clear(c,p)
 p.plan,p.choice,p.retire,p.start={},{},{},{}
 p.a=p.participant.actor.Mesh
 p.phase="wait";p.begin=time(c);p.ready=p.begin+.075;p.sampled=false
 p.checks=0
end
local function build(c)
 -- Only active holds need the samples. A missing table must not block playback.
 local ok,Ref=pcall(require,"SceneZOI.SurfaceSamples")
 if not ok or type(Ref)~="table" then return end
 local players={}
 local function player(role,region)
  local p=players[role]
  if p and p.ref[region] then return p end
  local b,def=c.session.bindings[role],c.node.participants[role]
  if not b or not b.actor or not def then return end
  local patch=Ref.get(def.body,region)
  if not patch then return end
  if not p then
   p={role=role,participant=b,ref={},actions={},deps={},bones={},a=b.actor.Mesh}
   p.cover=Garments.read(b.actor)
   players[role]=p
   log(c,("cover %s raw=%08x outer=%08x"):format(role,p.cover.raw,p.cover.body))
  end
  p.ref[region]=patch
  return p
 end
 local roles={}
 for _,act in ipairs(c.node.actions or {})do
  local part=M.target_region(act.type)
  local t=part and player(act.target,part)
  local p=t and player(act.actor,"palm")
  if p then
   if #p.actions==0 then
    roles[#roles+1]=act.actor
    bones(p.bones,p.ref.palm)
    for _,name in ipairs({"upperarm","lowerarm","clavicle","hand","index_01","middle_01","ring_01","pinky_01","index_02","middle_02","ring_02","pinky_02"})do
     for _,s in ipairs(sides)do p.bones[name.."_"..s]=true end
    end
   end
   bones(t.bones,t.ref[part])
   p.actions[#p.actions+1]={part=part,to=t}
   if p~=t and (part=="hand" or part=="arm" or part=="forearm" or part=="elbow")then p.deps[t]=true end
  elseif part then log(c,"annotation "..act.type) end
 end
 table.sort(roles)
 local active,done={},{}
 local function place(p)
  if done[p] or #p.actions==0 then return end
  active[p]=true
  for _,role in ipairs(roles)do
   local t=players[role]
   if p.deps[t]then
    if active[t]then log(c,"cyclic grip, leave "..p.role.." unmodified");p.skip=true
    else place(t) end
   end
  end
  active[p]=nil;done[p]=true
  if not p.skip then c.players[#c.players+1]=p;reset(c,p)end
 end
 for _,role in ipairs(roles)do place(players[role])end
 if #c.players>0 then c.byrole=players end
end
local function intact(p)
 if p.participant.actor.Mesh~=p.a then return false end
 if not p.lease then return true end
 local post=p.a:GetPostProcessInstance()
 if not post or post~=p.lease.post or not post:IsValid() then return false end
 local rows=post.AdditiveBones:ToTable()
 for name,e in pairs(p.lease.keys)do if not locate(rows,name,e)then return false end end
 return true
end
local function refresh(c)
 c.changing=nil
 local changed,swapped={},{}
 for _,p in pairs(c.byrole)do
  p.cover=Garments.read(p.participant.actor)
  if not intact(p) then p.a=p.participant.actor.Mesh;changed[p]=true;swapped[p]=true end
 end
 for _,p in ipairs(c.players)do
  local rebuild=changed[p]
  for _,a in ipairs(p.actions)do
   if changed[a.to] and (p.deps[a.to] or swapped[a.to])then rebuild=true end
  end
  if rebuild then reset(c,p);changed[p]=true
  else
   for _,w in pairs(p.choice)do
    local cm=Garments.margin(w.act.to.cover,w.masks,w.side,c.baseMM,c.clothingMM)
    if w.cm and cm~=w.cm then
     p.plan,p.phase,p.checks={},"left",0;p.begin=time(c);changed[p]=true
     log(c,"refit "..p.role)
    end
   end
  end
 end
end
local function advance(c,p,now)
 if p.phase=="done" or p.phase=="stop" then return end
 if p.phase=="wait" then
  -- Entry may run on the same update as the first sample. Let the
  -- animation graph publish the new pose before inspecting the bones.
  if not p.sampled then p.sampled=true;return end
  for t in pairs(p.deps)do
   if t.phase and t.phase~="done" and t.phase~="stop" and t.phase~="check" then p.ready=now+.045;return end
  end
  if now<p.ready then return end
  p.a=p.participant.actor.Mesh
  p.choice=choices(c,p,now)
  p.phase="confirm";p.nextAt=now+.05
  p.deadline=now+(#p.actions>=2 and 2.35 or 1.0)
 elseif p.phase=="confirm" then
  if now<p.nextAt then return end
  local other=choices(c,p,now)
  -- The pose can still be easing in at entry, particularly the free hand.
  -- Retry the unmodified pose before committing an incomplete or moving fit.
  local settled,valid=true,{}
  for _,s in ipairs(sides)do
   local w,v=p.choice[s],other[s]
   if w or v then
    local stable=w and v and w.act==v.act and math.abs(w.depth-v.depth)<=.48
      and math.abs(w.dist-v.dist)<=.65 and math.abs(w.facing-v.facing)<=.20
    if stable and w.side~=v.side then
     local part=w.act.part
     stable=part~="thigh" and part~="hand"
    end
    if stable then valid[s]=v else settled=false end
   end
  end
  -- A native arm gesture can still be active after the other hand is in
  -- place. Give two distinct declared holds time to settle. A single
  -- declaration can use either hand alone and must not wait for a second.
  local partial=#p.actions>=2 and (not other.l or not other.r or other.l.act==other.r.act)
  if (partial or not settled or not next(other)) and now<p.deadline then
   p.choice=other;p.nextAt=now+((partial or not next(other)) and .16 or .06)
   return
  end
  p.choice=valid
  p.phase="left"
 elseif p.phase=="left" then
  calc(c,p,"l");p.phase="right"
  if p.choice.l and p.choice.r then return end
 end
 if p.phase=="right" then
  calc(c,p,"r")
  p.start,p.retire={},{}
  if p.lease then
   for key,e in pairs(p.lease.keys)do
    p.start[key]=e.q
    if not p.plan[key]then p.plan[key]={0,0,0,1};p.retire[key]=true end
   end
  end
  if not next(p.plan)then p.phase="done";log(c,"unchanged "..p.role);return end
  p.phase="blend";p.at=now
 elseif p.phase=="blend" then
  local u=math.min(1,math.max(.03,(now-p.at)/.12))
  set(c,p,u*u*(3-2*u))
  if u==1 then
   log(c,("settled %s seconds=%.3f"):format(p.role,now-p.begin))
   -- Readback measures an already applied fit. It never drives the pose.
   if Config.hand_placement_diagnostics then
    p.phase="check";p.nextAt=now+.15
   else
    p.phase="done"
   end
  end
 elseif p.phase=="check" and now>=p.nextAt then
  verify(c,p);p.checks=p.checks+1;p.nextAt=now+.52
  if p.checks>=4 then p.phase="done";log(c,"complete "..p.role)end
 end
end
function M.prepare(c,session)c.session=session;return true end
function M.ready(c)return true end
function M.status(c)return c.enabled and "hand_contact=on" or "hand_contact=off" end
function M.outfit_changing(c,participant)c.changing=true end
local function update(c)
 if not c.players or not c.byrole then return end
 local ok,reason=pcall(refresh,c)
 if not ok then log(c,"wardrobe fault "..tostring(reason));M.restore(c)end
end
-- Saved preferences are shared across sessions. Refit from the captured
-- uncorrected pose, so changing clearance repeatedly cannot compound offsets.
local function sync(c,appearance)
 local enabled,base,extra=Settings.hand_placement()
 if c.enabled==enabled and c.baseMM==base and c.clothingMM==extra and not appearance then return end
 c.enabled,c.baseMM,c.clothingMM=enabled,base,extra
 if not enabled then
  if c.players then M.restore(c) end
 elseif c.players then
  update(c)
 else
  c.players={}
  local ok,reason=pcall(build,c)
  if not ok then log(c,"enter fault "..tostring(reason));M.restore(c)end
 end
end
function M.appearance_ready(c)
 c.changing=nil
 if c.entered then sync(c,true) end
end
function M.enter(c)
 c.entered=true;c.changing=nil
 sync(c,true)
end
function M.sample(c,position)
 if c.changing or not c.entered then return end
 sync(c,false)
 if not c.players or not c.byrole then return end
 local now=time(c)
 for role,p in pairs(c.byrole) do
  if p.a~=p.participant.actor.Mesh or (p.lease and p.lease.post~=p.a:GetPostProcessInstance()) then update(c);return end
 end
 for _,p in ipairs(c.players)do
  local ok,e=pcall(advance,c,p,now)
  if not ok then log(c,"fault "..tostring(e));p.phase="stop";pcall(clear,c,p)end
 end
end
function M.restore(c)
 for _,p in ipairs(c.players or {})do
  local ok,reason=pcall(clear,c,p)
  if not ok then log(c,"cleanup fault "..tostring(reason)) end
 end
 c.players=nil;c.byrole=nil
end
return M
