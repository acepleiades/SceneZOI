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
        SetHiddenInGame=function(self,on,children) assert(not children);self.bHiddenInGame=on end}
end
local head,hair,body = mesh("Head",false),mesh("Hair",true),mesh("CharacterMesh0",false)
local frame, height = angles(7,30,-12), 30
head.GetBoneIndex=function()return 12 end
local head_asset,skin={},{}
head.GetSkeletalMeshAsset=function()return head_asset end
head.GetNumMaterials=function()return 1 end
head.GetMaterial=function(_,i)assert(i==0);return skin end
head.GetSocketLocation=function(_,name)return vector(10,name=="FACIAL_L_Eye" and 8 or 12,height)end
head.GetSocketRotation=function(_,name)assert(name=="FACIAL_C_FacialRoot");return frame end
local face_hair=mesh("FaceHair",false)
local actor={K2_GetComponentsByClass=function()return {hair,body,face_hair,head}end}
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
        K2_AttachToComponent=function(self,parent)assert(parent==head);self.parent=parent;return true end,K2_SetRelativeTransform=function()end,
        bHiddenInGame=false,SetHiddenInGame=function(self,on,children)assert(not children);self.bHiddenInGame=on end,
        SetSkinnedAssetAndUpdate=function(self,v)self.asset=v end, SetMaterial=function(self,i,v)assert(i==0);self.skin=v end,
        CopyPoseFromSkeletalComponent=function(self,source)assert(source==head);self.pose=frame end,
        SetBoneScaleByName=function(_,name,v,space)assert(name=="Head" and space==1 and v.X==0 and v.Y==0 and v.Z==0) end}
    camera.neck=neck
    return neck
end
local spawn={GetPlayerController=function()return pc end,GetPlayerCameraManager=function()return manager end,
    BeginDeferredActorSpawnFromClass=function(_,camera_class)
        assert(camera_class==UE.ACineCameraActor)
        local lens={Filmback={}, SetFilmback=function(self,v) self.Filmback=v end,
            SetFieldOfView=function(self,v) self.fov=v end,SetCustomNearClippingPlane=function(self,v) self.near=v end}
        detached={AddComponentByClass=add_neck,K2_SetActorLocationAndRotation=function(self,pos,r)self.pos,self.rot=pos,r end,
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
local function tick(allow)camera.update_eyes(1/60,allow~=false)end
local function expected(y,p)
    assert(detached.rot.offset.Yaw==y and detached.rot.offset.Pitch==p)
    assert(detached.rot.parent.parent==frame and detached.pos.Y==10 and detached.pos.Z==height)
end
click(true)
tick();click(true)
assert(toast_count==1, 'Repeated on requests must not repeat the entry hint')
assert(target==detached and view==types.QuarterView and lock==1 and wall=="0")
local lens=detached:GetCineCameraComponent()
assert(lens.bOverride_CustomNearClippingPlane and lens.near==1 and lens.fov==90)
assert(lens.Filmback.SensorWidth/lens.Filmback.SensorHeight==16/9 and lens.bConstrainAspectRatio==false and lens.PostProcessBlendWeight==0)
assert(hidden[head] and hidden[hair] and not hidden[body] and not head.bHiddenInGame and head.bCastHiddenShadow)
assert(detached.neck.asset==head_asset and detached.neck.pose==frame and detached.neck.skin==skin)
assert(detached.neck.bUseAttachParentBound)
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
assert(not hidden[old] and not old.bCastHiddenShadow)
head=mesh("Head",false)
for _,k in ipairs({"GetSkeletalMeshAsset","GetMaterial","GetNumMaterials","GetBoneIndex","GetSocketLocation","GetSocketRotation"}) do head[k]=old[k] end
tick()
assert(not hidden[old] and not old.bCastHiddenShadow and hidden[head] and detached.neck.parent==head)
assert(not detached.neck.bHiddenInGame and detached.neck.skin==skin)
hair.bHiddenInGame=true;head.bHiddenInGame=true;tick()
assert(detached.neck.bHiddenInGame and not head.bCastHiddenShadow)
held,axis=false,1
tick();expected(-83,-60)
viewer="43";tick()
assert(lock==0 and view==types.QuarterView and target==top and detached.dead and not camera.active(session))
assert(head.bHiddenInGame and not head.bCastHiddenShadow and hair.bHiddenInGame and wall=="1")
assert(not hidden[head] and not hidden[hair] and hidden[face_hair], "Release only this camera's exclusions")
head.bHiddenInGame=false
camera.focus(nil,viewer)
click(true,"42");click(true,nil,false);assert(not camera.active(session))
view,target=types.ShoulderView,actor
click(true);tick();click(false)
assert(toast_count==2, 'Only a new successful entry should display another hint')
assert(view==types.ShoulderView and target==actor and lock==0 and detached.dead)
click(true);tick();view=types.PhotoMode;target={};camera.leave(session)
assert(view==types.PhotoMode and lock==0 and detached.dead and not head.bHiddenInGame)
view,target=types.QuarterView,top
for _, initial in ipairs({"0","1","2","4"}) do
    wall=initial;click(true);assert(wall=="0");click(false);assert(wall==initial)
end
wall="1";click(true);wall="2";click(false);assert(wall=="2", "Preserve a manual change")
wall="4";click(true);local before_hud=hud;hud=nil;click(false);assert(wall=="0")
hud=before_hud;camera.focus(nil,viewer);assert(wall=="4", "Restore after the HUD returns")
wall="1";click(true);hud=nil;click(false);hud="new/"..before_hud;camera.focus(nil,viewer)
assert(wall=="0", "Never restore an old world's cutaway in a new HUD")
print("Independent first person passed: sustained input, head-relative limits, pose tracking, modal input and camera cleanup.")
