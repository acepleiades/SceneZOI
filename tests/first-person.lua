package.path = "modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;" .. package.path
local camera = require("SceneZOI.FirstPerson")
local protocol = require("SceneZOI.Protocol")
local types = {ShoulderView=0, QuarterView=1, Free=2, CCTV=6, PhotoMode=10}
local viewer, view, lock, target = "42", types.QuarterView, 0, nil
local mode = {}
local wall, hud = "1", "hud/WBP_TopMenu/BW_Button_Wall"
local dx, dy, held, axis = 0, 0, false, 0
local function vector(x,y,z) return {X=x,Y=y,Z=z} end
local function angles(p,y,r) return {Pitch=p,Yaw=y,Roll=r} end
local function mesh(name, hidden)
    return {GetName=function()return name end, bVisible=true, bHiddenInGame=hidden, bCastHiddenShadow=false,
        VisibilityBasedAnimTickOption=3,
        SetHiddenInGame=function(self,on,children) assert(not children);self.bHiddenInGame=on end}
end
local head,hair,body = mesh("Head",false),mesh("Hair",true),mesh("CharacterMesh0",false)
local frame, height = angles(7,30,-12), 30
local has_neck=true
head.GetBoneIndex=function(_,name)return not has_neck and name:match("^neck_") and -1 or 12 end
local head_asset,skin={},{}
head.GetSkeletalMeshAsset=function()return head_asset end
head.GetNumMaterials=function()return 1 end
head.GetMaterial=function(_,i)assert(i==0);return skin end
head.GetSocketLocation=function(_,name)return vector(10,name=="FACIAL_L_Eye" and 8 or 12,height)end
head.GetSocketRotation=function(_,name)assert(name=="FACIAL_C_FacialRoot");return frame end
local face_hair=mesh("FaceHair",false)
local slots={Find=function(self,k)return self[k] end}
local separate,extra
local actor={Mesh=body,AppearanceComponent={NamedComponents=slots},K2_GetComponentsByClass=function()
    local out={hair,body,face_hair}
    if head then out[#out+1]=head end
    if separate then out[#out+1]=separate end
    if extra then out[#out+1]=extra end
    return out
end}
local detached
local manager={GetCurrentCameraModeType=function()
    if target and target==detached then return types.CCTV end
    return view
end,GetCurrentCameraMode=function()return mode end}
local original={}
local top={GetName=function()return "B1TopViewPawn_1" end,GetClass=function()return {GetName=function()return "B1TopViewPawn" end}end,
    GetTransform=function()return original end,K2_GetComponentsByClass=function()return {}end,
    K2_SetActorTransform=function(_,t)assert(t==original)end}
target=top
local hidden={[face_hair]=true}
function hidden:Contains(mesh)return self[mesh]==true end
function hidden:AddUnique(mesh)assert(not self[mesh]);self[mesh]=true end
function hidden:RemoveItem(mesh)assert(self[mesh]);self[mesh]=nil end
local pc={HiddenPrimitiveComponents=hidden,GetControlRotation=function()return original end,SetControlRotation=function(_,r)assert(r==original)end,
    ChangeCameraMode=function()error("First person must preserve the player's native camera and controls")end,
    GetViewTarget=function()return target end,
    GetCharacterEntityId=function()return {Value=viewer}end,GetB1Character=function()return actor end,
    SetViewTargetWithBlend=function(_,t)target=t end,SetIgnoreLookInput=function(_,v)lock=lock+(v and 1 or -1)end,
    IsInputKeyDown=function(_,k)assert(k.KeyName=="RightMouseButton");return held end,
    GetInputMouseDelta=function()return dx,dy end,GetInputAnalogKeyState=function(_,k)return k.KeyName=="Gamepad_RightX" and axis or 0 end}
local class={StaticClass=function(self)return self end}
local neck_class={StaticClass=class.StaticClass}
local function add_neck(camera,kind)
    assert(kind==neck_class)
    local neck={
        SetCollisionEnabled=function(_,v)assert(v==0)end, SetGenerateOverlapEvents=function(_,v)assert(not v)end,
        SetCastShadow=function(_,v)assert(not v)end, SetTickableWhenPaused=function(_,v)assert(v)end,
        SetTickGroup=function(self,v)self.group=v end,
        K2_AttachToComponent=function(self,parent)assert(parent==head);self.parent=parent;return true end,
        K2_SetRelativeTransform=function()end,
        bHiddenInGame=false,SetHiddenInGame=function(self,on,children)assert(not children);self.bHiddenInGame=on end,
        SetSkinnedAssetAndUpdate=function(self,v)
            assert(not self.asset or not v or self.asset==v, "Clear an old skeleton before swapping same-size assets")
            self.asset=v
        end, SetMaterial=function(self,i,v)assert(i==0);self.skin=v end,
        CopyPoseFromSkeletalComponent=function(self,source)
            assert(source==head and not self.dead)
            if not self.frozen then self.pose=frame end
        end,
        SetBoneScaleByName=function(self,name,v,space)
            assert(name=="Head" and space==1 and v.X==0 and v.Y==0 and v.Z==0)
            self.written=v
        end,
        GetBoneScaleByName=function(self,name,space)
            assert(name=="Head" and space==1)
            return self.frozen and vector(1,1,1) or self.written
        end,
        GetSocketTransform=function(self,name,space)
            assert(name=="Head" and space==2)
            return {Scale3D=self.evaluated or vector(1,1,1)}
        end,
        K2_DestroyComponent=function(self,owner)
            assert(owner==camera and not self.dead)
            self.dead=true
            camera.necks[self]=nil
            camera.neck=next(camera.necks)
        end}
    camera.necks[neck]=true
    camera.neck=neck
    return neck
end
local spawn={GetPlayerController=function()return pc end,GetPlayerCameraManager=function()return manager end,
    BeginDeferredActorSpawnFromClass=function(_,camera_class)
        assert(camera_class==UE.ACineCameraActor)
        local lens={Filmback={}, SetFilmback=function(self,v) self.Filmback=v end,
            SetFieldOfView=function(self,v) self.fov=v end,SetCustomNearClippingPlane=function(self,v) self.near=v end}
        detached={necks={},AddComponentByClass=add_neck,K2_SetActorLocationAndRotation=function(self,pos,r)self.pos,self.rot=pos,r end,
            GetCineCameraComponent=function()return lens end,K2_DestroyActor=function(self)self.dead=true end}
        return detached
    end,FinishSpawningActor=function()end}
UE={FKey=function()return {}end,FTransform=function()return {}end,FRotator=angles,FVector=vector,
    UGameplayStatics=spawn,
    ACineCameraActor=class,USceneComponent=class,USkeletalMeshComponent=class,UPoseableMeshComponent=neck_class,
    UKismetMathLibrary={ComposeRotators=function(local_rot, parent)return {offset=local_rot,parent=parent}end}}
local toast_count=0
inzoi={EB1CameraModeType=types,cli={execute=function(command)
    if command=='toast.show message="Right-click and drag to look around." lifetime=5 immediate=true' then
        toast_count=toast_count+1;return true
    end
    if command:find("section=scenezoi_settings key=camera",1,true) then return true end
    if command:find("ui.find",1,true) then
        if not hud then return false end
        return true,nil,'[{"ref":"'..hud..wall..'"}]'
    end
    local target_mode = command:match("^building%.set_wall_view mode=(%w+_?%w*)$")
    if target_mode then
        wall = assert(({view_all="0",view_outer="1",hide_all="2"})[target_mode])
        return true
    end
    if command=="ui.click force=true ref="..hud.."2" then assert(wall=="2");wall="4";return true end
    error(command)
end}}
local session={token="session.1"}
local serial=0
local function click(on,id,interactive)
    serial=serial+1
    camera.request(session,protocol.pack(session.token,id or viewer,serial,on and "on" or "off"),viewer,actor,interactive~=false)
end
-- Model the ordering that exposed a one-frame seam on the live player.
-- Normal scene components can already have evaluated when B1 runs.
local function tick(allow)
    local prior=detached.neck.pose
    camera.update_eyes(1/60,allow~=false)
    local neck=detached.neck
    neck.rendered=neck.group==5 and neck.pose or prior
end
-- Retail stops refreshing an excluded head after the last visible frames.
-- The displayed collar and the eyes both sample that same native pose.
local function animate(next_frame, next_height)
    if not hidden[head] or head.VisibilityBasedAnimTickOption==0 then
        frame,height=next_frame,next_height
    end
    tick()
    assert(detached.neck.pose==next_frame and detached.rot.parent.parent==next_frame and detached.pos.Z==next_height,
        "The collar and eye sockets must keep up with the body while the head is excluded")
    assert(detached.neck.rendered==next_frame, "The normal and recovery copies must evaluate after B1 writes this frame")
end
local function expected(y,p)
    assert(detached.rot.offset.Yaw==y and detached.rot.offset.Pitch==p)
    assert(detached.rot.parent.parent==frame and detached.pos.Y==10 and detached.pos.Z==height)
end
-- Static accessories are absent from K2_GetComponentsByClass(SkeletalMesh).
-- Model the native appearance maps, including split and mixed-socket items.
local function array(...)
    local values={...}
    return {Num=function()return #values end,Get=function(_,i)return values[i] end}
end
local function accessory(name,socket,owner)
    local m=mesh(name,false)
    m.GetOwner=function()return owner or actor end
    m.IsValid=function(self)return not self.removed end
    m.IsA=function(self,kind)return self.asset~=nil and kind==UE.USkeletalMeshComponent end
    m.GetSkeletalMeshAsset=function(self)return self.asset end
    return {SocketName=socket,MeshComponent=m}
end
local function group(...)return {SocketMeshComponents=array(...)}end
local app=actor.AppearanceComponent
local headphones=accessory("HairAccessory_0","SOC_head_top")
local glasses=accessory("Frame","SOC_M_Glasses")
local lens=accessory("Lens","None")
local left,right=accessory("EarL","SOC_FACIAL_L_Ear2"),accessory("EarR","SOC_FACIAL_R_Ear2")
local print_face,print_hand=accessory("Printed1","FACIAL_C_FacialRoot"),accessory("Printed2","hand_r")
local other=accessory("Foreign","SOC_head_top",{})
local hat=accessory("Hat","None").MeshComponent
local outfit=accessory("Outfit","None").MeshComponent
local scarf=accessory("Scarf","None").MeshComponent
hat.asset,outfit.asset={},{}
app.MergedGarmentMesh=outfit.asset
local worn={HairAccessory=group(headphones),Glasses=group(glasses,lens),Earring=group(left,right),Mask=group(other)}
app.AccessoryComponents={ToTable=function()return worn end}
app.PrintedAccessoryComponents=array(group(print_face,print_hand))
inzoi.EB1GarmentType={Hat=6,Scarf=16}
app.GarmentMeshComponents={Find=slots.Find,[6]={MeshComponents=array(hat,outfit)},[16]={MeshComponents=array(scarf)}}
hidden[left.MeshComponent]=true
right.MeshComponent.bCastHiddenShadow=true
click(true)
tick();click(true)
for _,piece in ipairs({headphones,glasses,lens,right,print_face}) do
    local m=piece.MeshComponent
    assert(hidden[m] and not m.bHiddenInGame and m.bCastHiddenShadow)
end
assert(hidden[hat] and not hidden[outfit] and not hidden[scarf])
assert(not hidden[print_hand.MeshComponent] and not hidden[other.MeshComponent] and not left.MeshComponent.bCastHiddenShadow)
hidden[glasses.MeshComponent]=nil
tick(false)
assert(hidden[glasses.MeshComponent],"Reapply a cleared view mask")
local oldphones=headphones.MeshComponent
headphones=accessory("HairAccessory_0","SOC_head_top")
worn.HairAccessory=group(headphones)
app.PrintedAccessoryComponents=array(group(print_hand))
tick()
assert(not hidden[oldphones] and not oldphones.bCastHiddenShadow and hidden[headphones.MeshComponent])
assert(not hidden[print_face.MeshComponent] and not print_face.MeshComponent.bCastHiddenShadow)
worn.HairAccessory=nil
tick()
assert(not hidden[headphones.MeshComponent] and not headphones.MeshComponent.bCastHiddenShadow)
worn.HairAccessory=group(headphones)
tick()
assert(toast_count==1, 'Repeated on requests must not repeat the entry hint')
assert(target==detached and view==types.QuarterView and lock==1 and wall=="0")
local lens=detached:GetCineCameraComponent()
assert(lens.bOverride_CustomNearClippingPlane and lens.near==1 and lens.fov==90)
assert(lens.Filmback.SensorWidth/lens.Filmback.SensorHeight==16/9 and lens.bConstrainAspectRatio==false and lens.PostProcessBlendWeight==0)
assert(hidden[head] and hidden[hair] and not hidden[body] and not head.bHiddenInGame and head.bCastHiddenShadow)
assert(detached.neck.asset==head_asset and detached.neck.pose==frame and detached.neck.skin==skin)
assert(detached.neck.bUseAttachParentBound)
assert(body.VisibilityBasedAnimTickOption==3 and hair.VisibilityBasedAnimTickOption==3 and face_hair.VisibilityBasedAnimTickOption==3)
for i=1,240 do animate(angles(i%15,30,-12),30+i/100) end
-- The camera copy can reject writes after many loops with the exact same
-- component and asset. A still animation must never trigger a replacement.
local stale=detached.neck
for i=1,180 do tick(false) end
assert(detached.neck==stale and not stale.dead)
stale.frozen=true
tick()
local fresh=detached.neck
assert(fresh~=stale and fresh.bHiddenInGame and not stale.bHiddenInGame and not stale.dead)
assert(fresh.asset==head_asset and fresh.skin==skin and fresh.parent==head)
skin={}
tick()
assert(fresh==detached.neck and fresh.skin==skin and stale.skin==skin and fresh.bHiddenInGame and not stale.dead)
fresh.evaluated=fresh.written
animate(angles(-8,14,11),42)
assert(stale.dead and not fresh.bHiddenInGame and not fresh.dead)
assert(target==detached and lock==1 and hidden[head] and head.VisibilityBasedAnimTickOption==0)
-- Never reveal a replacement prepared for an outfit that has gone away.
fresh.frozen=true
tick()
local abandoned=detached.neck
assert(abandoned~=fresh and abandoned.bHiddenInGame)
fresh.frozen=false
head_asset,skin={},{}
tick()
assert(abandoned.dead and detached.neck==fresh and not fresh.dead and fresh.asset==head_asset and fresh.skin==skin)
has_neck=false
head_asset={}
tick()
assert(camera.active(session) and fresh.bHiddenInGame and not fresh.asset and not hidden[body],
    "An eye rig without a neck must leave the body alone")
has_neck=true
head_asset={}
tick()
-- Navigation can reset native ticking without replacing the head or its asset.
session.revision=2
head.VisibilityBasedAnimTickOption=3
tick(false)
animate(angles(-54,45,9),16)
assert(detached.neck.asset==head_asset)
dx,dy=9000,9000
tick();expected(0,0)
held=true
dx,dy=16,-8
tick();expected(10,-5)
local settings=require("SceneZOI.Settings")
local edit_session={client="test",sequence="1",revision=1}
settings.request(edit_session,"camera",protocol.pack("test","1","settings_camera",1,1,80))
tick();expected(18,-9) -- An edit during the same view affects the next drag on both axes.
dx,dy=9000,9000
for _=1,50 do tick();expected(85,70) end
frame,height=angles(74,-178,85),19
head_asset,skin={},{}
dx,dy=0,0
tick();expected(85,70)
assert(detached.neck.asset==head_asset and detached.neck.skin==skin and detached.neck.pose==frame)
dx,dy=-9000,-9000
tick(false);expected(85,70)
tick();expected(-85,-60)
-- Replacing a garment can reset visibility and replace a material or component.
skin={};hair.bHiddenInGame=false
tick();assert(hidden[head] and hidden[hair] and detached.neck.skin==skin and not detached.neck.bHiddenInGame)
local old=head
head=nil;tick();assert(detached.neck.bHiddenInGame and camera.active(session))
assert(not hidden[old] and not old.bCastHiddenShadow and old.VisibilityBasedAnimTickOption==3)
head=mesh("Head",false)
head.VisibilityBasedAnimTickOption=2
for _,k in ipairs({"GetSkeletalMeshAsset","GetMaterial","GetNumMaterials","GetBoneIndex","GetSocketLocation","GetSocketRotation"}) do head[k]=old[k] end
tick()
assert(not hidden[old] and not old.bCastHiddenShadow and hidden[head] and detached.neck.parent==head)
assert(head.VisibilityBasedAnimTickOption==0)
assert(not detached.neck.bHiddenInGame and detached.neck.skin==skin)
-- A different viewer or outfit can supply a completely different head and skin.
-- Prefer a live mapped head, even if the previous component is still present.
local replacement=head
extra=replacement
head=mesh("CustomFace",false)
for k,v in pairs(extra) do if k:match("^Get") and k~="GetName" then head[k]=v end end
head_asset,skin={},{}
slots.Head=head
tick()
assert(not hidden[extra] and hidden[head] and detached.neck.parent==head)
assert(detached.neck.asset==head_asset and detached.neck.skin==skin)
-- A stale map entry and facial bones on a beard must not select either one.
slots.Head=extra
extra=nil
head.GetMaterialIndex=function(_,key)return key=="shader_head_shader" and 3 or -1 end
face_hair.GetBoneIndex=head.GetBoneIndex
tick()
assert(detached.neck.parent==head and hidden[head] and not hidden[body])
separate=mesh("CustomCollar",false)
separate.GetSkeletalMeshAsset=function()return {} end
separate.GetBoneIndex=head.GetBoneIndex
slots.Neck=separate
tick()
assert(not hidden[separate] and detached.neck.bHiddenInGame and camera.active(session),
    "A separately visible neck must not be doubled")
separate.bHiddenInGame=true
separate.GetMaterialIndex=function()return -1 end
tick()
assert(not detached.neck.bHiddenInGame and not hidden[separate])
separate,slots.Neck,slots.Head=nil,nil,nil
head=replacement
tick()
hair.bHiddenInGame=true;head.bHiddenInGame=true;tick()
assert(detached.neck.bHiddenInGame and not head.bCastHiddenShadow)
held,axis=false,1
tick();expected(-83,-60)
viewer="43";tick()
assert(lock==0 and view==types.QuarterView and target==top and detached.dead and not camera.active(session))
assert(head.bHiddenInGame and not head.bCastHiddenShadow and hair.bHiddenInGame and wall=="1")
assert(head.VisibilityBasedAnimTickOption==2, "Switching viewer must restore the replacement head's own policy")
assert(not hidden[head] and not hidden[hair] and hidden[face_hair], "Release only this camera's exclusions")
assert(hidden[left.MeshComponent] and not hidden[right.MeshComponent] and right.MeshComponent.bCastHiddenShadow)
assert(not hidden[glasses.MeshComponent] and not hidden[headphones.MeshComponent] and not hidden[hat])
assert(not glasses.MeshComponent.bCastHiddenShadow and not hat.bCastHiddenShadow)
head.bHiddenInGame=false
camera.focus(nil,viewer)
click(true,"42");click(true,nil,false);assert(not camera.active(session))
view,target=types.ShoulderView,actor
click(true);tick();click(false)
assert(not hidden[headphones.MeshComponent] and not hidden[glasses.MeshComponent] and hidden[left.MeshComponent])
assert(toast_count==2, 'Only a new successful entry should display another hint')
assert(view==types.ShoulderView and target==actor and lock==0 and detached.dead)
click(true);tick();view=types.PhotoMode;target={};camera.leave(session)
assert(view==types.PhotoMode and lock==0 and detached.dead and not head.bHiddenInGame)
assert(head.VisibilityBasedAnimTickOption==2)
view,target=types.QuarterView,top
click(true);head.VisibilityBasedAnimTickOption=1;click(false)
assert(head.VisibilityBasedAnimTickOption==1, "Preserve a different policy selected before release")
head.VisibilityBasedAnimTickOption=0
click(true);click(false)
assert(head.VisibilityBasedAnimTickOption==0, "Keep an already continuously animated head unchanged")
head.VisibilityBasedAnimTickOption=3
local boneIndex=head.GetBoneIndex
head.GetBoneIndex=function()return -1 end
click(true)
assert(not camera.active(session) and head.VisibilityBasedAnimTickOption==3 and not hidden[head] and detached.dead,
    "A failed entry must clean up the head tick and the view exclusion")
head.GetBoneIndex=boneIndex
for _, initial in ipairs({"0","1","2","4"}) do
    wall=initial;click(true);assert(wall=="0");click(false);assert(wall==initial)
end
wall="1";click(true);wall="2";click(false);assert(wall=="2", "Preserve a manual change")
wall="4";click(true);local before_hud=hud;hud=nil;click(false);assert(wall=="0")
hud=before_hud;camera.focus(nil,viewer);assert(wall=="4", "Restore after the HUD returns")
wall="1";click(true);hud=nil;click(false);hud="new/"..before_hud;camera.focus(nil,viewer)
assert(wall=="0", "Never restore an old world's cutaway in a new HUD")
print("Independent first person passed: sustained input, head-relative limits, pose tracking, modal input and camera cleanup.")
