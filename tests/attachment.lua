local root=TEST_ROOT or "modkit/SceneZOI_93C44199/workspace/lua/"
package.path=root.."B1/?.lua;"..package.path
assert(loadfile("tests/support/profiles.lua"))()
local asset, material1, material2 = {}, {}, {}
local animation_class = {}
local animation={GetPlayLength=function() return 2 end,IsA=function(_,kind)return kind==animation_class end}
local idle_animation={GetPlayLength=function() return 3 end,IsA=function(_,kind)return kind==animation_class end}
local animation_available, animation_length = true, 2
animation.GetPlayLength=function() return animation_length end
local animation_starts, seeks = 0, 0
local hidden, destroyed, attached, created = true, false, false, 0
local materials_ready = false
local function transform(x,y,z,yaw) return {x=x,y=y,z=z,yaw=yaw} end
local function compose(a,b)
    local c,s=math.cos(math.rad(b.yaw)),math.sin(math.rad(b.yaw))
    return transform(c*a.x-s*a.y+b.x,s*a.x+c*a.y+b.y,a.z+b.z,a.yaw+b.yaw)
end
local rest=transform(3,7,100,90)
local target=transform(20,-50,110,-45)
local component={}
function component:SetHiddenInGame(value) hidden=value;self.bHiddenInGame=value end
function component:SetCollisionEnabled(value) assert(value==0) end
function component:SetGenerateOverlapEvents(value) assert(not value) end
function component:SetSimulatePhysics(value) assert(not value) end
function component:SetSkeletalMeshAsset(value) self.asset=value end
function component:GetSkeletalMeshAsset() return self.asset end
function component:GetBoneIndex(name) assert(name=="pelvis");return 1 end
function component:SetAnimationMode(value) assert(value==1) end
function component:GetAnimationMode() return 1 end
function component:PlayAnimation(value,looping)
    assert((value==animation or value==idle_animation) and looping)
    if animation_starts==0 then assert(hidden,"Initialize the first animation before revealing the component") end
    self.animation=value;animation_starts=animation_starts+1
end
function component:SetPlayRate(value) assert(value==0);self.rate=value end
function component:SetPosition(value,notifies)
    assert(not notifies and self.rate==0,"Seeking must not run an independent clock or fire notifies")
    self.position=value;seeks=seeks+1
end
function component:GetPosition() return self.position end
function component:GetAnimInstance() return {} end
function component:GetSocketTransform(name,space)
    assert(name=="pelvis")
    if space==2 then return rest end
    return compose(compose(rest,self.relative),target)
end
function component:K2_AttachToComponent(parent,bone,location,rotation,scale,weld)
    assert(parent==self.expected_parent and bone=="pelvis")
    assert(location==0 and rotation==0 and scale==0 and not weld)
    attached=true;return true
end
function component:K2_SetRelativeTransform(value) self.relative=value end
function component:AddTickPrerequisiteComponent(parent) assert(parent==self.expected_parent) end
function component:PrestreamTextures() end
function component:GetNumBones() return 8 end
function component:GetNumMaterials() return 2 end
function component:GetMaterial(index) if not materials_ready then return nil end;return index==0 and material1 or material2 end
function component:K2_DestroyComponent() destroyed=true end
local parent={GetBoneIndex=function() return 1 end}
component.expected_parent=parent
-- A default underwear entry may actually be nude-body geometry; it must not block readiness.
local garments={Top={GarmentId="shirt"},InnerUnder={GarmentId="M_InnUnder02_001"}}
function garments:Find(kind) return self[kind] end
local actor={Mesh=parent,AppearanceComponent={AppearanceSetting={FinalStyle={Outfit={Garments=garments}}}}}
function actor:AddComponentByClass(_,manual,_,deferred)
    assert(manual and not deferred);created=created+1;return component
end
UE={
    UObject={Load=function(path)
        if path=="test_idle_animation"then return idle_animation end
        if path:find("inZOI_paired_motion_test_Anatomy",1,true) then return animation_available and animation or nil end
        return asset
    end},
    UAnimationAsset={StaticClass=function()return animation_class end},
    USkeletalMeshComponent={StaticClass=function() return {} end},
    FTransform=function() return transform(0,0,0,0) end,
    UKismetMathLibrary={InvertTransform=function(t)
        local c,s=math.cos(math.rad(-t.yaw)),math.sin(math.rad(-t.yaw))
        return transform(c*-t.x-s*-t.y,s*-t.x+c*-t.y,-t.z,-t.yaw)
    end},
}
local patch_ready=false
local coverage_unavailable=false
local color_ready=false
local current_covered,predicted_covered=false,false
local native_body_changed=false
package.loaded["SceneZOI.MaterialMatch"]={ready=function() return color_ready end,status=function() return "color_mock" end}
package.loaded["SceneZOI.BodyRegion"]={prepare=function()
    if coverage_unavailable then return false, "coverage_unavailable" end
    return true
end,
    guard=function(_,resolve)
        if native_body_changed then return true, "native_body_changed" end
        if resolve then return current_covered end
    end,
    enter=function() end,begin_outfit=function() end,
    covered=function() return false end,attachment_covered=function() return current_covered end,
    after_outfit=function() return predicted_covered end,
    ready=function() return patch_ready end,restore=function() end,status=function() return "patch_mock" end}
local anatomy=require("SceneZOI.Attachment")
local node={duration=2,attachment={mesh="test_mesh",animation="inZOI_paired_motion_test_Anatomy",
    participant="male",socket="pelvis",reference_bone="pelvis",body_profile="test.region",
    material_profile="test.colors"},outfits={male={remove_slots={"Top","InnerUnder"}}}}
local loaded,track=anatomy.load(node,2)
local session={node=node,attachment_asset=loaded,attachment_animation=track}
anatomy.prepare(session,actor)
assert(created==0,"Do not prepare against the old clothed appearance")
garments.Top.GarmentId="None"
anatomy.prepare(session,actor)
assert(created==1 and attached and hidden)
assert(animation_starts==1 and component.position==0)
assert(component.VisibilityBasedAnimTickOption==0 and not component.bEnableUpdateRateOptimizations)
assert(not anatomy.ready(session),"Missing materials must block readiness")
materials_ready=true
assert(not anatomy.ready(session),"Skin patch readiness must also block the pair")
patch_ready=true
assert(not anatomy.ready(session) and hidden,"Colors must be applied before revealing the attachment")
color_ready=true
assert(not anatomy.ready(session) and not hidden)
assert(not anatomy.ready(session))
assert(anatomy.ready(session))
for _,position in ipairs({0.1,1.9,0.02,1.5,0}) do
    anatomy.sample(session,position)
    assert(component.position==position and session.attachment.position==position)
end
for index=1,20 do
    target=transform(index*3,index*-7,110+index,index*13)
    local actual=component:GetSocketTransform("pelvis",0)
    assert(math.abs(actual.x-target.x)<1e-8 and math.abs(actual.y-target.y)<1e-8 and
        math.abs(actual.z-target.z)<1e-8 and math.abs(actual.yaw-target.yaw)<1e-8,
        "Anatomy pelvis did not cancel its authored bind offset")
end
local original_component=session.attachment.component
local original_offset=component.relative
session.attachment_animation=idle_animation
node.attachment.animation="test_idle_animation";node.duration=3
anatomy.change_animation(session)
assert(created==1 and not destroyed and session.attachment.component==original_component)
assert(component.relative==original_offset and component.animation==idle_animation)
assert(component.position==0 and session.attachment.ready_frames==0)
anatomy.change_animation(session)
assert(animation_starts==2,"Reapplying the current animation must be a no-op")
anatomy.sample(session,2.8);assert(component.position==2.8)
local refreshed_parent={GetBoneIndex=function() return 1 end}
actor.Mesh=refreshed_parent;component.expected_parent=refreshed_parent
assert(anatomy.prepare(session,actor))
assert(session.attachment.component==original_component and session.attachment.parent==refreshed_parent and component.relative==original_offset)
assert(component.position==2.8,"Reparenting must preserve the held attachment pose")
anatomy.restore(session)
anatomy.restore(session)
assert(destroyed and not session.attachment)
animation_available=false
assert(not pcall(anatomy.load,node,2),"A requested missing animation must fail before changing the Zois")
animation_available=true;animation_length=3
assert(not pcall(anatomy.load,node,2),"A mismatched anatomy duration must fail")
animation_length=2
local config=require("SceneZOI.Config")
node.attachment.animation=nil
loaded,track=anatomy.load(node,2)
assert(not track,"An absent animation path should permit a static attachment")
session={node=node,attachment_asset=loaded}
anatomy.prepare(session,actor)
local before_seeks=seeks
anatomy.sample(session,0.5)
assert(seeks==before_seeks and animation_starts==2,"A static attachment must not initialize or seek an animation")
anatomy.restore(session)
print("Anatomy checks passed: frozen shared-time animation including wrap, hidden initialization, optional static track, missing/mismatched clips, readiness, inverse pelvis bind and cleanup.")

local neutral={node={},participants={}}
local mesh,neutral_track,duration=anatomy.load(neutral.node,3)
assert(not mesh and not neutral_track and not duration)
assert(anatomy.prepare(neutral,nil) and anatomy.ready(neutral))
anatomy.sample(neutral,1);anatomy.restore(neutral)
print("Optional attachment tests passed: neutral node creates/loads no attachment; animated and static tracks retain tested setup.")

-- Framework warm-up must not expose an incoming attachment before both bodies.
-- Retained animation stays at the outgoing pose until that same handoff.
node.attachment.animation="inZOI_paired_motion_test_Anatomy";node.duration=2
loaded,track=anatomy.load(node,2)
session={node=node,attachment_asset=loaded,attachment_animation=track,defer_visibility=true}
hidden=true
anatomy.prepare(session,actor)
assert(not anatomy.ready(session) and hidden)
assert(not anatomy.ready(session) and hidden)
assert(anatomy.ready(session) and hidden,"A ready incoming attachment must remain hidden until the bodies switch")
anatomy.enter(session)
assert(not hidden and component.animation==animation and component.position==0)
anatomy.sample(session,1.8)
local old_starts=animation_starts
session.attachment_animation=idle_animation
node.attachment.animation="test_idle_animation";node.duration=3
assert(anatomy.ready(session) and component.animation==animation and component.position==1.8)
assert(animation_starts==old_starts,"Target readiness restarted the retained outgoing attachment")
anatomy.enter(session)
assert(component.animation==idle_animation and component.position==0 and animation_starts==old_starts+1)
anatomy.restore(session)
print("Attachment handoff passed: hidden first warm-up and retained outgoing pose until the coordinated body switch.")

node.attachment.when_undressed=true
node.attachment.animation="inZOI_paired_motion_test_Anatomy";node.duration=2
session={node=node,attachment_asset=loaded,attachment_animation=track,defer_visibility=true}
anatomy.prepare(session,actor);anatomy.ready(session);anatomy.ready(session);anatomy.ready(session);anatomy.enter(session)
anatomy.sample(session,.75)
local before_starts,before_seeks=animation_starts,seeks
anatomy.begin_outfit(session,{actor=actor},{})
assert(not hidden and session.outfit_visibility_hold=="visible" and session.attachment.kept_visible_edits==1)
-- Simulate a native parent-visibility reset while the retained pose is held.
component:SetHiddenInGame(true)
anatomy.guard(session)
assert(not hidden and session.attachment.visibility_repairs==1 and component.position==.75)
current_covered=true;anatomy.guard(session);assert(hidden,"Unexpected resolved coverage must win over prediction")
current_covered=false;anatomy.guard(session);assert(not hidden)
assert(animation_starts==before_starts and seeks==before_seeks,"Visibility repair restarted playback")
anatomy.enter(session);assert(not session.outfit_visibility_hold)
predicted_covered=true
anatomy.begin_outfit(session,{actor=actor},{})
assert(hidden and session.outfit_visibility_hold=="hidden")
anatomy.guard(session);assert(hidden,"A covering edit must stay hidden even before its resolved appearance arrives")
session.hide_attachment=true;anatomy.enter(session);assert(hidden)
predicted_covered=false
anatomy.begin_outfit(session,{actor=actor},{})
assert(hidden,"An already hidden component must wait for the normal reveal barrier")
session.hide_attachment=false;anatomy.enter(session);assert(not hidden)
predicted_covered=nil
anatomy.begin_outfit(session,{actor=actor},{})
assert(hidden,"Unknown coverage must keep the conservative handoff")
anatomy.restore(session)
print("Selective outfit visibility passed: preserved exposure, native visibility repair, actual-coverage fallback, covering/unknown concealment and unchanged held playback.")

-- Clothing normalization can clear coverage after entry without a wardrobe
-- request. Reveal the already-playing attachment and keep its animation time.
session={node=node,attachment_asset=loaded,attachment_animation=track,defer_visibility=true,
    scene_session={started=true},hide_attachment=true}
current_covered=true
anatomy.prepare(session,actor);anatomy.ready(session);anatomy.ready(session);anatomy.ready(session);anatomy.enter(session)
anatomy.sample(session,.75)
before_starts,before_seeks=animation_starts,seeks
anatomy.guard(session);assert(hidden)
current_covered=false
session.scene_session.preparing=true
anatomy.guard(session);assert(hidden,"An incoming scene must wait for the visibility handoff")
session.scene_session.preparing=false
anatomy.guard(session);assert(not hidden,"Lost coverage must reveal the existing attachment during playback")
anatomy.guard(session);assert(not hidden and session.attachment.visibility_repairs==1)
session.outfit_visibility_hold="visible"
native_body_changed=true
anatomy.guard(session);assert(hidden,"A native-body fallback must hide on an unknown replacement, even during a visible outfit hold")
native_body_changed=false
session.outfit_visibility_hold=nil
anatomy.guard(session);assert(not hidden)
current_covered=true
anatomy.guard(session);assert(hidden,"Newly resolved coverage must conceal the attachment")
current_covered=false
session.outfit_visibility_hold="hidden"
anatomy.guard(session);assert(hidden,"An outfit hold must take precedence over the live sample")
assert(component.position==.75 and animation_starts==before_starts and seeks==before_seeks)
anatomy.restore(session)
print("Live attachment visibility passed: coverage changes preserve playback and respect handoff and outfit holds.")

-- An absent fit must never hold the scene or leave an animated component
-- running against a body that has already restored its native coverage.
session={node=node,attachment_asset=loaded,attachment_animation=track,defer_visibility=true}
coverage_unavailable=true
local before_creates=created
before_seeks=seeks
assert(anatomy.prepare(session,actor) and anatomy.ready(session))
anatomy.enter(session);anatomy.sample(session,.75);anatomy.guard(session)
assert(created==before_creates and seeks==before_seeks and not session.attachment)
assert(anatomy.status(session)=="attachment=coverage_unavailable")
coverage_unavailable=false
assert(anatomy.prepare(session,actor) and created==before_creates,
    "Do not retry a missing fit on every tick while another subsystem prepares")
anatomy.begin_outfit(session,{actor=actor},{})
assert(not anatomy.prepare(session,actor) and session.attachment and not session.coverage_unavailable)
anatomy.ready(session);anatomy.ready(session);assert(anatomy.ready(session));anatomy.enter(session)
destroyed=false
coverage_unavailable=true
anatomy.begin_outfit(session,{actor=actor},{})
assert(anatomy.prepare(session,actor) and anatomy.ready(session))
assert(destroyed and not session.attachment)
before_seeks=seeks
anatomy.enter(session);anatomy.sample(session,.75);anatomy.restore(session)
assert(seeks==before_seeks)
coverage_unavailable=false
print("Missing coverage leaves playback ready, retires the attachment when its fit is lost, and can recover on a later preparation.")

-- The same adapter can bind a separate skeleton to a current head component.
local head1={GetBoneIndex=function()return 1 end}
local head2={GetBoneIndex=function()return 1 end}
package.loaded['SceneZOI.GazeNative']={head=function()return actor.head end}
actor.head=head1;component.expected_parent=head1
node.attachment={participant='lead',component='head',socket='pelvis',reference_bone='pelvis',mesh='/Example/Tongue.Tongue'}
session={node=node,attachment_asset=asset,defer_visibility=true}
assert(anatomy.prepare(session,actor)==false and session.attachment.parent==head1)
local removed_parent
function component:RemoveTickPrerequisiteComponent(previous)removed_parent=previous end
actor.head=head2;component.expected_parent=head2
assert(anatomy.prepare(session,actor)and session.attachment.parent==head2 and removed_parent==head1,'Head replacement did not detach the old tick prerequisite')
anatomy.restore(session)
print('Head-component attachment: independent skeleton, replacement-head rebind and cleanup passed.')

-- A live replacement owns a second component while preserving the active body
-- patch and the current clock sample. The same two components can swap back.
local shared_skeleton, foreign_skeleton, body_asset = {}, {}, {}
function asset:GetSkeleton() return shared_skeleton end
local replacement = {GetSkeleton=function() return shared_skeleton end}
local foreign = {GetSkeleton=function() return foreign_skeleton end}
function refreshed_parent:GetSkeletalMeshAsset() return body_asset end
local body = {actor=actor, mesh=refreshed_parent, asset=body_asset, coverage_committed=true, patch={}}
local visibility = {}
function actor:AddComponentByClass(_, manual, _, deferred)
    assert(manual and not deferred)
    local child = setmetatable({expected_parent=refreshed_parent}, {__index=component})
    function child:SetHiddenInGame(value)
        if value and self.fail_hide then error("injected visibility error") end
        self.bHiddenInGame=value
        visibility[#visibility + 1] = {self, value}
    end
    function child:K2_DestroyComponent() self.destroyed=true end
    return child
end
local function swap_node(mesh, id)
    return {id="test.live",attachment_id=id,attachment={mesh=mesh,animation="inZOI_paired_motion_test_Anatomy",
        participant="male",socket="pelvis",reference_bone="pelvis",body_profile="test.region",
        material_profile="test.colors",when_undressed=true}}
end
local old_context = {node=swap_node("base", "old"),attachment_asset=asset,attachment_animation=animation,
    attachment_duration=2,body_region=body}
local old_mesh = actor:AddComponentByClass(nil,true,nil,false)
old_mesh:SetSkeletalMeshAsset(asset);old_mesh:SetHiddenInGame(false);old_mesh:SetPlayRate(0)
old_context.attachment = {actor=actor,parent=refreshed_parent,component=old_mesh,ready_frames=3,
    animation=animation,poseable=false}
local next_context = {node=swap_node("replacement", "new"),attachment_asset=replacement,
    attachment_animation=animation,attachment_duration=2}
local error_body = function() error("Mesh-only swaps must not prepare or restore the body's coverage") end
local body_adapter = require("SceneZOI.BodyRegion")
body_adapter.prepare, body_adapter.ready, body_adapter.restore = error_body, error_body, error_body
require("SceneZOI.MaterialMatch").ready = function(_, matched_body) return matched_body == body end
assert(anatomy.mesh_swap_eligible(old_context,next_context))
next_context.attachment_asset=foreign
assert(not anatomy.mesh_swap_eligible(old_context,next_context),"A different skeleton must use ordinary preparation")
next_context.attachment_asset=replacement
materials_ready=false
assert(not anatomy.warm_mesh_swap(old_context,next_context,.32))
local next_mesh = next_context.attachment.component
assert(next_mesh.bHiddenInGame and not old_mesh.bHiddenInGame and next_mesh.position==.32)
assert(next_mesh.animation==animation and not next_context.body_region)
materials_ready=true
assert(not anatomy.warm_mesh_swap(old_context,next_context,.41))
assert(not anatomy.warm_mesh_swap(old_context,next_context,.5))
assert(anatomy.warm_mesh_swap(old_context,next_context,.58))
next_context.attachment.parent = parent
assert(not anatomy.mesh_swap_eligible(old_context,next_context),"A standby cannot keep its old parent after a rebuild")
next_context.attachment.parent = refreshed_parent
next_context.attachment.actor = {}
assert(not anatomy.mesh_swap_eligible(old_context,next_context),"A standby must retain its original owner")
next_context.attachment.actor = actor
next_mesh:SetSkeletalMeshAsset(foreign)
assert(not anatomy.mesh_swap_eligible(old_context,next_context),"The native standby mesh must match its declaration")
next_mesh:SetSkeletalMeshAsset(replacement)
old_mesh.fail_hide=true
assert(not pcall(anatomy.commit_mesh_swap,old_context,next_context,.6))
assert(old_context.attachment.component==old_mesh and not old_mesh.bHiddenInGame and next_mesh.bHiddenInGame)
old_mesh.fail_hide=false
local standby=anatomy.commit_mesh_swap(old_context,next_context,.61)
assert(next_mesh.position==.61 and not next_mesh.bHiddenInGame and old_mesh.bHiddenInGame)
assert(old_context.attachment.component==next_mesh and old_context.body_region==body and not body.patch.destroyed)
assert(visibility[#visibility-1][1]==next_mesh and visibility[#visibility-1][2]==false)
assert(visibility[#visibility][1]==old_mesh and visibility[#visibility][2]==true)
assert(anatomy.warm_mesh_swap(old_context,standby,.73),"A ready standby can swap back without another warm-up")
next_mesh:SetHiddenInGame(true)
standby=anatomy.commit_mesh_swap(old_context,standby,.75)
assert(old_context.attachment.component==old_mesh and old_mesh.bHiddenInGame and old_mesh.position==.75)
anatomy.discard_mesh_swap(standby)
assert(next_mesh.destroyed and not old_mesh.destroyed and old_context.body_region==body)

-- An actor rebuild may have already destroyed the optional component.
UE.UKismetSystemLibrary = {IsValid=function(value) return value ~= next_mesh end}
function next_mesh:K2_DestroyComponent() error("Cannot destroy an invalid native component") end
standby.attachment = {actor=actor, component=next_mesh}
anatomy.discard_mesh_swap(standby)
assert(not standby.attachment and not old_mesh.destroyed and old_context.body_region == body)
print("Live mesh swap passed: exact skeleton, hidden preparation, shared time and body coverage, rollback, standby reuse and cleanup.")

-- A different node still keeps the existing coverage owner when the track
-- changes with a compatible mesh. Its outgoing component remains visible
-- until the incoming component owns the new track.
local outgoing_node = old_context.node
old_context.attachment.spec = outgoing_node.attachment
old_mesh.animation = animation
local incoming_node = swap_node("replacement", "new")
incoming_node.id, incoming_node.attachment.animation = "test.next", "test_idle_animation"
assert(anatomy.can_handoff_coverage(old_context, incoming_node, replacement))
assert(not anatomy.can_handoff_coverage(old_context, incoming_node, foreign))
incoming_node.attachment.body_profile = "test.other_region"
assert(not anatomy.can_handoff_coverage(old_context, incoming_node, replacement))
incoming_node.attachment.body_profile = "test.region"
local released = 0
body_adapter.prepare = function(ctx) return ctx.body_region == body end
body_adapter.ready = body_adapter.prepare
body_adapter.restore = function(ctx)
    if ctx.body_region then released = released + 1; ctx.body_region = nil end
end
old_mesh:SetHiddenInGame(false)
old_context.node, old_context.attachment_asset = incoming_node, replacement
old_context.attachment_animation, old_context.attachment_duration = idle_animation, 3
assert(not anatomy.prepare(old_context, actor))
local staged = old_context.pending_attachment.component
assert(staged.bHiddenInGame and not old_mesh.bHiddenInGame and old_context.body_region == body)
assert(staged.animation == idle_animation and old_mesh.animation == animation and old_mesh.position == .75)
assert(not anatomy.ready(old_context))
assert(not anatomy.ready(old_context))
assert(anatomy.ready(old_context) and staged.bHiddenInGame and not old_mesh.bHiddenInGame and released == 0)

old_mesh.fail_hide = true
assert(not pcall(anatomy.enter, old_context))
assert(old_context.attachment.component == old_mesh and staged.bHiddenInGame and not old_mesh.bHiddenInGame)
assert(anatomy.can_handoff_coverage(old_context, outgoing_node, asset), "Rollback can retain the covered outgoing mesh")
assert(not anatomy.can_handoff_coverage(old_context, incoming_node, replacement), "Do not reuse an uncommitted mesh")
anatomy.clear_pending_handoff(old_context)
assert(staged.destroyed and not old_mesh.destroyed and released == 0)

old_mesh.fail_hide = false
assert(not anatomy.prepare(old_context, actor))
staged = old_context.pending_attachment.component
anatomy.ready(old_context); anatomy.ready(old_context); assert(anatomy.ready(old_context))
anatomy.enter(old_context)
assert(visibility[#visibility-1][1] == staged and visibility[#visibility-1][2] == false)
assert(visibility[#visibility][1] == old_mesh and visibility[#visibility][2] == true)
assert(old_mesh.destroyed and not staged.bHiddenInGame and old_context.attachment.component == staged)
assert(old_context.body_region == body and released == 0)
anatomy.restore(old_context); anatomy.restore(old_context)
assert(released == 1 and staged.destroyed, "Exit releases the shared coverage and committed component once")
print("Node mesh handoff passed: compatible coverage, hidden track warm-up, incompatible fallback, visibility rollback and cleanup.")
