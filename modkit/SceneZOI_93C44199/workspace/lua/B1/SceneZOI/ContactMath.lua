local sqrt,abs,min,max=math.sqrt,math.abs,math.min,math.max
local function vec(a,b,c)return {a,b,c}end
local function add(x,y)return {x[1]+y[1],x[2]+y[2],x[3]+y[3]}end
local function sub(x,y)return {x[1]-y[1],x[2]-y[2],x[3]-y[3]}end
local function mul(x,s)return {x[1]*s,x[2]*s,x[3]*s}end
local function dot(x,y)return x[1]*y[1]+x[2]*y[2]+x[3]*y[3]end
local function len(x)return sqrt(dot(x,x))end
local function norm(x)local l=len(x);assert(l>.00001,"zero");return mul(x,1/l)end
local function cross(x,y)return {x[2]*y[3]-x[3]*y[2],x[3]*y[1]-x[1]*y[3],x[1]*y[2]-x[2]*y[1]}end
local function q(t)return {t[4],t[5],t[6],t[7]}end
local function inv(a)return {-a[1],-a[2],-a[3],a[4]}end
local function qm(a,b)local v=add(cross(a,b),add(mul(a,b[4]),mul(b,a[4])));v[4]=a[4]*b[4]-dot(a,b);return v end
-- Rotate without allocating intermediate vectors at each bone influence.
local function rotate(a,b,c,d,x,y,z)
 local s,r,u=b*z-c*y,c*x-a*z,a*y-b*x
 return x+2*(d*s+(b*u-c*r)),y+2*(d*r+(c*s-a*u)),z+2*(d*u+(a*r-b*s))
end
local function turn(q,v)
 return {rotate(q[1],q[2],q[3],q[4],v[1],v[2],v[3])}
end
local function arc(a,b)
 a=norm(a);b=norm(b);local w=sqrt(2*(1+dot(a,b)));assert(w>1.7)
 local v=mul(cross(a,b),1/w);v[4]=w*.5;return v
end
local function qrv(v)
 local a=len(v)
 if a<.000001 then return {0,0,0,1}end
 local r=mul(v,math.sin(a/2)/a);r[4]=math.cos(a/2);return r
end
-- Keep accumulators in locals. Only materialize the final point and normal.
local function skin(pose,points,wantNormals)
 local out={}
 for _,list in ipairs(points) do
  local x,y,z,nx,ny,nz,w=0,0,0,0,0,0,0
  for _,a in ipairs(list) do
   local t=pose[a[1]]
   if t then
    local k=a[2]
    local i,j,l=rotate(t[4],t[5],t[6],t[7],a[3]*t[8],a[4]*t[9],a[5]*t[10])
    x,y,z=x+k*(t[1]+i),y+k*(t[2]+j),z+k*(t[3]+l)
    if wantNormals then
     i,j,l=rotate(t[4],t[5],t[6],t[7],a[6]/t[8],a[7]/t[9],a[8]/t[10])
     nx,ny,nz=nx+k*i,ny+k*j,nz+k*l
    end
    w=w+k
   end
  end
  if w>.9 and (not wantNormals or nx*nx+ny*ny+nz*nz>1e-8) then
   local k=1/w
   local r={x*k,y*k,z*k}
   if wantNormals then
    local scale=1/sqrt(nx*nx+ny*ny+nz*nz)
    r.n={nx*scale,ny*scale,nz*scale};r.mask=list.mask
   end
   out[#out+1]=r
  elseif not wantNormals then return nil end
 end
 return out
end
local function nearest(p,b)
 local d,j=1e9,nil
 local px,py,pz=p[1],p[2],p[3]
 for i=1,#b do
  local t=b[i]
  local dx=px-t[1]
  local xx=dx*dx
  if xx<d then
   local y,z=py-t[2],pz-t[3]
   local u=xx+y*y+z*z
   if u<d then d=u;j=i end
  end
 end
 return j,d
end
local function solve(A)
 for j=1,6 do
  local v=A[j];local c=v[j];assert(c>1e-8)
  for k=j,7 do v[k]=v[k]/c end
  for i=1,6 do if i~=j then local row=A[i];local a=row[j];for k=j,7 do row[k]=row[k]-a*v[k] end end end
 end
 local x={};for i=1,6 do x[i]=A[i][7] end
 return x
end
local function clamp(x,r)local a=len(x);return a<=r and x or mul(x,r/a) end

local M={skin=skin}
function M.score(h,points,b,s)
 if not points or #b<5 then return end
 local ds,signs,masks={}, {},{}
 local surface={0,0,0}
 for j=1,12 do
   local i,d2=nearest(points[j],b)
   ds[j]=sqrt(d2)
   signs[j]=dot(sub(points[j],b[i]),b[i].n)
   masks[j]=b[i].mask
   surface=add(surface,b[i].n)
 end
 table.sort(ds);table.sort(signs)
 local median=(ds[6]+ds[7])/2
 local facing=turn(inv(q(h)),surface)[2]*(s=="l" and 1 or -1)/max(1e-6,len(surface))
 return {dist=median, facing=facing,masks=masks,depth=(signs[6]+signs[7])/2,
         rank=median+.85*(1-facing)}
end
local function fit(m,s,palm,body,clearance)
 local points,b,n={},{},{}
 local hand=m["hand_"..s]
 local rot=inv(q(hand))
 for i,v in ipairs(palm)do points[i]=turn(rot,sub(v,hand))end
 for i,v in ipairs(body)do b[i]=turn(rot,sub(v,hand));n[i]=turn(rot,v.n)end
 local center={0,0,0}
 for i=1,12 do center=add(center,points[i])end
 center=mul(center,1/12)
 local _,start=nearest(center,b)
 assert(start<49,"distant")
 -- Preserve intent detection against the original patch. Move only the
 -- contact surface for the hand AND the digit pass, along local normals.
 if clearance and clearance>0 then
    for i=1,#b do b[i]=add(b[i],mul(n[i],clearance)) end
 end
 local v,rv={0,0,0},{0,0,0}
 local reg={.85,.85,.85,5,8,5}
 for it=1,6 do
  local X={v[1],v[2],v[3],rv[1],rv[2],rv[3]};local A={}
  for j=1,6 do A[j]={0,0,0,0,0,0,-reg[j]*X[j]};A[j][j]=reg[j] end
  local qr=qrv(rv)
  for j,x in ipairs(points)do
   local u=turn(qr,x);local p=add(u,v)
   local i,d=nearest(p,b)
   if d<36 then
   local N=n[i];local dist=dot(sub(p,b[i]),N);local r=cross(u,N)
   local a={N[1],N[2],N[3],r[1],r[2],r[3],-.06-dist}
   local weight=(j<=12 and 1 or (j%2==0 and .7 or .42))
   -- Suppress tangential pulls toward a rim and far-side finger contacts.
   weight=weight*min(1,5/max(1,d-dist*dist))
   if dist<-.34 then weight=weight*6 end
   for k=1,6 do local ak=a[k]*weight;local row=A[k]
    for l=1,7 do row[l]=row[l]+ak*a[l] end
   end
   end
  end
  local dx=solve(A)
  v=clamp(add(v,mul(dx,.65)),4.1)
  rv=clamp(add(rv,mul({dx[4],dx[5],dx[6]},.65)),.178)
 end
 -- Limit motion along the surface. On a narrow grip, opposing normals
 -- can otherwise make the optimizer slide along a limb to avoid a fingertip.
 local depths,avg={},{0,0,0}
 local rot=qrv(rv)
 for j=1,12 do
  local z=add(turn(rot,points[j]),v)
  local k=nearest(z,b)
  avg=add(avg,n[k]);depths[j]=dot(sub(z,b[k]),n[k])
 end
 if len(avg)>5 then
  table.sort(depths)
  local axis=norm(avg)
  local push=dot(v,axis)
  local slip=sub(v,mul(axis,push))
  local gap=(depths[6]+depths[7])*.5
  local inset=min(.72,.65*max(0,gap-.23),max(0,depths[1]+.8+.4*(clearance or 0)))
  local trial=clamp(add(mul(axis,push-inset),clamp(slip,1.45)),4.1)
  -- Never trade a shallower palm for a deep collision around a narrow edge.
  local low=math.huge
  for j=1,12 do
   local z=add(turn(rot,points[j]),trial)
   local k=nearest(z,b)
   low=min(low,dot(sub(z,b[k]),n[k]))
  end
  if low>=min(-.86-.4*(clearance or 0),depths[1]-.08) then v=trial end
 end
 local angles={}
 local h=m["hand_"..s];local iq=inv(q(h));local qr=qrv(rv)
 for k,name in ipairs({"index","middle","ring","pinky"})do
    local joint=m[name.."_02_"..s]
    local pivot=turn(iq,sub(joint,h))
    local axis=turn(iq,turn(q(joint),{0,0,-1}))
    local best=1e6;local change=0
    for step=-6,6 do
       local angle=step*.034906585
       local rt=qrv(mul(axis,angle));local cost=angle*angle*.85
       for j=13+2*k,14+2*k do
          local raw=add(pivot,turn(rt,sub(points[j],pivot)))
          local p=add(turn(qr,raw),v)
          local i,d=nearest(p,b)
          local dist=dot(sub(p,b[i]),n[i])
          local miss=dist-(j%2==0 and .04 or .18)
          if d<20 then cost=cost+miss*miss*(j%2==0 and 1 or .6)+min(0,dist+.13)^2*6 else cost=cost+20 end
       end
       if cost<best then best=cost;change=angle end
    end
    angles[k]=change
 end
 return v,rv,angles
end
local function arm(m,s,shift,rv)
 local suffix="_"..s
 local S=m["upperarm"..suffix];local E=m["lowerarm"..suffix];local H=m["hand"..suffix]
 local target=add(H,turn(q(H),shift))
 local line=sub(target,S);local dist=len(line);line=norm(line)
 local upper=sub(E,S);local lower=sub(H,E)
 local reach=len(upper)+len(lower)
 if dist>=reach-.08 then
  dist=reach-.08;target=add(S,mul(line,dist))
  assert(len(sub(target,H))<4.2,"reach")
 end
 assert(dist>abs(len(upper)-len(lower))+.2,"folded")
 local pole=norm(sub(upper,mul(line,dot(line,upper))))
 local a=(dot(upper,upper)-dot(lower,lower)+dist*dist)/(2*dist)
 local elbow=add(S,add(mul(line,a),mul(pole,sqrt(dot(upper,upper)-a*a))))
 local du=arc(upper,sub(elbow,S));local dl=arc(lower,sub(target,elbow))
 local function pre(t,d)local z=q(t);return qm(inv(z),qm(d,z))end
 return {["upperarm"..suffix]=pre(m["clavicle"..suffix],du),
 ["lowerarm"..suffix]=pre(S,qm(inv(du),dl)),
 ["hand"..suffix]=pre(E,qm(inv(dl),qm(q(H),qm(qrv(rv),inv(q(H))))))}
end



function M.fit(m,s,palm,body,clearance)
 local delta,rv,angles=fit(m,s,palm,body,clearance)
 local all=arm(m,s,delta,rv)
 for i,part in ipairs({"index","middle","ring","pinky"})do
    local name=part.."_02_"..s
    local a,b=m[part.."_01_"..s],m[name]
    if a and b and len(sub(b,a))<10 and math.abs(angles[i])>.001 then
       local rel=qm(inv(q(a)),q(b))
       all[name]=qm(rel,qm(qrv({0,0,-angles[i]}),inv(rel)))
    end
 end
 for bone,d in pairs(all) do assert(d[4]>.98,"unsafe "..bone)end
 return all,len(delta),len(rv)*180/math.pi
end
return M
