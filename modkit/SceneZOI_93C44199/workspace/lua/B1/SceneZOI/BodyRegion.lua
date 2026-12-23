-- Optional pack-declared region replacement. Geometry/layout assumptions are data.
local M = {}
local Profiles=require("SceneZOI.Profiles")
local ClothingCoverage=require("SceneZOI.ClothingCoverage")
local Garments=require("SceneZOI.ContactGarments")
local Diagnostics=require("SceneZOI.Diagnostics")
local unavailable_sources={}
local MALE_CROTCH_PROFILE="scenezoi.male_crotch"
local underwear_mesh=ClothingCoverage.underwear_mesh
local underwear_covers=ClothingCoverage.underwear_covers
local STOCK_BODY="/Game/Characters/AvatarParts/Body/Male/Mesh/SKM_Male_Base.SKM_Male_Base"
local ZOIBITS_BODY="/NaturalSkin_B5AE5C0D/Mesh/SKM_Male_Base_NS.SKM_Male_Base_NS"
local ZOIBITS_BLEND="/SceneZOI_93C44199/Compatibility/ZoiBitsMaleSectionBlend.ZoiBitsMaleSectionBlend"
local ZOIBITS_BLEND_V5="/SceneZOI_93C44199/Compatibility/ZoiBitsMaleSectionBlendV5.ZoiBitsMaleSectionBlendV5"
local ZOIBITS_V5_CLASS="/NaturalSkin_B5AE5C0D/Anim/ABP_ZBGenital.ABP_ZBGenital_C"
local BLEND_SECTIONS={16,17,18,24}
local BLEND_SKIN="/SceneZOI_93C44199/Compatibility/ZoiBitsMaleSectionBlendSkin.ZoiBitsMaleSectionBlendSkin"
local BASE_COLOR="BaseColor MAIN"

local function load_asset(path)
    local ok, asset = pcall(UE.UObject.Load, path)
    if ok then return asset end
end

local function regions(body)
    if body.regions then return body.regions end
    body.single_region=body.single_region or {{section=body.profile.section,patch_section=body.profile.section,coverage_bit=body.profile.coverage_bit}}
    return body.single_region
end

-- The shared section convention is not an eligibility list. A pack can supply
-- fitted patches for exact body assets while retaining its default for others.
-- Preparation and both masking guards operate on the actual unmerged body.
local function section_available(mesh,profile)
    return mesh and mesh:GetSkeletalMeshAsset()~=nil and
        mesh:GetNumMaterials()>profile.section and mesh:GetNumLODs()>0
end

local function current_body(body)
    return body.mesh and body.actor.Mesh == body.mesh and body.mesh:GetSkeletalMeshAsset() == body.asset
end

local function section_status(mesh,profile)
    local asset=mesh and mesh:GetSkeletalMeshAsset()
    if not asset then return 'unavailable,section='..profile.section end
    local count=mesh:GetNumMaterials()
    return string.format('%s,materials=%d,lods=%d,section=%d,material_ready=%s',
        asset:GetName(),count,mesh:GetNumLODs(),profile.section,
        tostring(count>profile.section and mesh:GetMaterial(profile.section)~=nil))
end

local function coverage(flags, profile)
    local SECTION=profile.coverage_bit
    flags = flags & 0xffffffff
    -- Mirror the game's CombineBodyFlags skeleton-preservation exception.
    if profile.full_coverage_exception and flags == 0xffffffff then flags = flags & ~(1 << SECTION) end
    return (flags & (1 << SECTION)) ~= 0, flags
end

local function resolved_garments(actor)
    return actor.AppearanceComponent.AppearanceSetting.FinalStyle.Outfit.Garments:ToTable()
end

local function resolved_coverage(garments, profile)
    local flags = 0
    for _, garment in pairs(garments) do flags = flags | (garment.BodyFlags or 0) end
    return coverage(flags,profile)
end

-- BodyFlags govern render sections. Underwear can cover an attachment without
-- asking the renderer to remove the skin underneath it.
function M.covered(actor, profile)
    return resolved_coverage(resolved_garments(actor), Profiles.body(profile))
end

function M.attachment_covered(actor, profile_id)
    local garments = resolved_garments(actor)
    local covered, flags = resolved_coverage(garments, Profiles.body(profile_id))
    if covered or profile_id ~= MALE_CROTCH_PROFILE then return covered, flags end
    return Garments.swim_bottom_worn(garments) or underwear_covers(underwear_mesh(garments.InnerUnder)) == true, flags
end

-- Predict only from the captured starting piece and current resolved garments.
-- Unknown/mismatched metadata returns nil, retaining the conservative hidden path.
function M.after_outfit(owner, change, profile)
    local profile_id=profile
    profile=Profiles.body(profile)
    local piece = change.piece
    if not piece then return nil end
    if piece.kind ~= "garment" then return M.attachment_covered(owner.actor, profile_id) end
    local garments = resolved_garments(owner.actor)
    local replacement = 0
    local replacement_swim = false
    local underwear = piece.key ~= "InnerUnder" and underwear_mesh(garments.InnerUnder) or nil
    if change.enabled == "1" then
        local original = owner.original_outfit_metadata and owner.original_outfit_metadata[piece.key]
        if not original or original.asset ~= piece.asset or type(original.flags) ~= "number" then return nil end
        replacement = original.flags
        replacement_swim = Garments.swim_bottom(piece.key, original.asset, original.mesh_id)
        if piece.key == "InnerUnder" then
            underwear = original.mesh_id
            if not underwear or underwear == "" or underwear == "None" then underwear = original.asset end
        end
    end
    local flags = replacement
    for slot, garment in pairs(garments) do
        if tostring(slot) ~= piece.key then flags = flags | (garment.BodyFlags or 0) end
    end
    local covered, mask = coverage(flags,profile)
    if covered or profile_id ~= MALE_CROTCH_PROFILE then return covered, mask end
    if replacement_swim or Garments.swim_bottom_worn(garments, piece.key) then return true, mask end
    return underwear_covers(underwear), mask
end

local function source_name(asset)
    local ok,name=pcall(function()return asset:GetName()end)
    if ok and name then return tostring(name)end
end

local function select_patch(profile,source)
    local selected={path=profile.patch_mesh,reason="default_profile"}
    if not source then return selected end
    selected.source_name=source_name(source)
    if not next(profile.patch_mesh_overrides or {})then return selected end
    selected.reason="default_unlisted_body"
    local paths={}
    for path in pairs(profile.patch_mesh_overrides)do paths[#paths+1]=path end
    table.sort(paths)
    for _,path in ipairs(paths)do
        -- Canonical object paths end in the object's exact name. This only
        -- avoids loading unrelated large body meshes; a matching name never
        -- selects a fit without comparing the loaded asset itself below.
        local name=path:match("%.([^%.]+)$")
        local relevant=not selected.source_name or name:lower()==selected.source_name:lower()
        -- Missing optional body mods are remembered for this runtime. Successful
        -- loads are resolved again only for a new rendered body, since a cached
        -- Lua asset wrapper alone does not retain an Unreal object through GC.
        if relevant and not unavailable_sources[path]then
            local candidate=load_asset(path)
            if not candidate then unavailable_sources[path]=true
            elseif candidate==source then
                local patch=profile.patch_mesh_overrides[path]
                assert(not selected.matched_source or selected.path==patch,
                    "Conflicting body coverage patches resolve to the same body asset")
                selected.path,selected.matched_source,selected.reason=patch,path,"body_mesh_override"
            end
        end
    end
    return selected
end

-- v4 and v5 share the same mesh path. Only the v5 mesh imports this
-- post-process blueprint. Some builds expose its generated class but
-- not the mesh property. Probe only after the exact body match, once
-- per game load, without retaining any Unreal object in the cache.
local zoibits_detection
local function zoibits_fit(source)
    if zoibits_detection then return zoibits_detection end
    local ok,post=pcall(function()return source.PostProcessAnimBlueprint end)
    if ok and post and source_name(post)=="ABP_ZBGenital_C" then
        zoibits_detection="mesh_post_process"
    else
        local loaded,marker=pcall(function()return UE.UClass.Load(ZOIBITS_V5_CLASS)end)
        zoibits_detection=loaded and marker and "mounted_class" or "original"
    end
    return zoibits_detection
end

function M.load(profile,source)
    local profile_id=profile
    profile=Profiles.body(profile)
    local selected=select_patch(profile,source)
    if profile_id==MALE_CROTCH_PROFILE and selected.matched_source==ZOIBITS_BODY then
        selected.fit_detection=zoibits_fit(source)
        if selected.fit_detection~="original" then
            -- Neither earlier fit shares v5's boundary. A missing v5 patch
            -- must leave the native surface intact and skip the attachment.
            selected.path,selected.reason,selected.sections=ZOIBITS_BLEND_V5,"body_mesh_section_blend_v5",BLEND_SECTIONS
            return load_asset(selected.path),selected
        end
        local asset=load_asset(ZOIBITS_BLEND)
        if asset then
            selected.path,selected.reason,selected.sections=ZOIBITS_BLEND,"body_mesh_section_blend",BLEND_SECTIONS
            return asset,selected
        end
    end
    -- The earlier ZoiBits layout also supports the single-region fit.
    return load_asset(selected.path),selected
end

local function visibility_record(body, mesh)
    local asset = mesh:GetSkeletalMeshAsset()
    body.masked = body.masked or {}
    local record
    for _, value in ipairs(body.masked) do
        if value.mesh == mesh and value.asset == asset then record=value;break end
    end
    if not record then
        record={mesh=mesh,asset=asset,sections={}}
        body.masked[#body.masked+1]=record
    end
    local clothing = body.scene_session and body.coverage_owner and
        ClothingCoverage.original_visibility(body.scene_session,body.coverage_owner,mesh,asset)
    for _,region in ipairs(regions(body))do
        local section=region.section
        if not record.sections[section]then
            local states={};record.sections[section]=states
            local last_lod=math.min(mesh:GetNumLODs()-1,region.max_lod or math.huge)
            for lod=0,last_lod do
                local shown=mesh:IsMaterialSectionShown(section,lod)
                -- A garment and the replacement may own the same hidden region.
                -- Preserve the baseline before either owner hid it.
                local original=clothing and clothing[section]
                if original and original[lod]~=nil then shown=original[lod]end
                states[#states+1]={lod=lod,shown=shown}
            end
        end
    end
    record.visibility=record.sections[body.profile.section]
    return record
end

local function hide_section(body, mesh)
    local record = visibility_record(body, mesh)
    for section,states in pairs(record.sections)do
        for _,state in ipairs(states)do
            if mesh:IsMaterialSectionShown(section,state.lod)then mesh:ShowMaterialSection(section,section,false,state.lod)end
        end
    end
end

local function patch_visibility(body)
    if not body.patch or not body.regions and body.profile_id~=MALE_CROTCH_PROFILE then return end
    local covered,flags=M.attachment_covered(body.actor,body.profile_id)
    local crotch=1<<body.profile.coverage_bit
    if covered then flags=flags|crotch end
    -- Before a clothing rebuild, conceal newly covered geometry immediately.
    -- Uncover only from the resolved native outfit; a prediction cannot expose it.
    flags=flags | (body.outfit_flags or 0)
    if not body.regions then
        local hidden=(flags & crotch)~=0
        if body.patch.bHiddenInGame~=hidden then body.patch:SetHiddenInGame(hidden,true)end
        return covered
    end
    local record=visibility_record(body,body.mesh)
    for _,region in ipairs(regions(body))do
        for lod=0,body.patch:GetNumLODs()-1 do
            local state=record.sections[region.section][lod+1]
            local shown=state~=nil and (flags & (1<<region.coverage_bit))==0
            if region.section~=body.profile.section then shown=shown and state.shown end
            if body.patch:IsMaterialSectionShown(region.patch_section,lod)~=shown then
                body.patch:ShowMaterialSection(region.patch_section,region.patch_section,shown,lod)
            end
        end
    end
    return covered
end

function M.begin_outfit(session,owner,change)
    local body=session.body_region
    if not body or not body.regions and body.profile_id~=MALE_CROTCH_PROFILE then return end
    local covered,flags=M.after_outfit(owner,change,body.profile_id)
    -- Unknown metadata stays conservative until the actual outfit is resolved.
    body.outfit_flags=flags or 0xffffffff
    if covered then body.outfit_flags=body.outfit_flags | (1<<body.profile.coverage_bit) end
    body.cap_dirty=true
    body.patch_frames=0
    patch_visibility(body)
end

function M.enter(session)
    local body=session.body_region
    if not body then return end
    body.outfit_flags=nil
    patch_visibility(body)
end

-- Runs every B1 update after coverage is first committed, independently of outfit
-- acknowledgement, material readiness, game pause and the appearance barrier.
function M.guard(session, resolve_attachment_coverage)
    local body = session.body_region
    if body and body.native_surface then
        if not current_body(body) then return true, "native_body_changed" end
        if resolve_attachment_coverage then return M.attachment_covered(body.actor, body.profile_id) end
        return
    end
    if not body or not body.coverage_committed then return end
    local mesh = body.actor.Mesh
    if not section_available(mesh,body.profile)then return end
    local same_layout = (body.regions or resolve_attachment_coverage) and
        mesh == body.mesh and mesh:GetSkeletalMeshAsset() == body.asset
    if body.regions and not same_layout then
        -- A new body has not established this layout yet. Do not apply the old
        -- source's surrounding-region map to a replacement asset.
        body.patch:SetHiddenInGame(true,true)
        return
    end
    hide_section(body, mesh)
    local covered = patch_visibility(body)
    body.guard_ticks = (body.guard_ticks or 0) + 1
    if resolve_attachment_coverage and same_layout then
        if covered ~= nil then return covered end
        return M.attachment_covered(body.actor, body.profile_id)
    end
end

-- Clothing owns these hidden regions even when a coverage attachment is skipped.
-- Appearance rebuilds can reset the render mask after manual edits. Reassert only
-- declared, layout-validated regions currently covered by the resolved outfit.
-- Do not force exposed regions visible: replacement/other owners may mask them.
function M.guard_clothing(actor,profile_id)
    if not M.covered(actor,profile_id)then return 0 end
    local profile=Profiles.body(profile_id);local mesh=actor.Mesh
    if not section_available(mesh,profile)then return 0 end
    local repairs=0
    for lod=0,mesh:GetNumLODs()-1 do
        if mesh:IsMaterialSectionShown(profile.section,lod)then
            mesh:ShowMaterialSection(profile.section,profile.section,false,lod);repairs=repairs+1
        end
    end
    return repairs
end

local function cap_material(body,source)
    if body.cap_source~=source then
        body.cap_source,body.cap,body.cap_attempted,body.cap_texture,body.cap_failure=source,nil,false,nil,nil
    end
    if not body.cap_attempted then
        body.cap_attempted=true
        local ok,material=pcall(function()
            local texture=load_asset(BLEND_SKIN)
            if not texture then body.cap_failure="atlas_unavailable";return nil end
            if not source:K2_GetTextureParameterValue(BASE_COLOR)then return nil end
            local parent=source
            -- Unreal rejects another dynamic instance as a material parent.
            -- Use its real parent and copy the complete current uniform values.
            if source:IsA(UE.UMaterialInstanceDynamic:StaticClass())then parent=source.Parent end
            if not parent then return nil end
            local cap=assert(body.patch:CreateDynamicMaterialInstance(body.profile.section,parent,"SceneZOI_SectionBlendSkin"))
            cap:K2_CopyMaterialInstanceParameters(source,true)
            cap:SetTextureParameterValue(BASE_COLOR,texture)
            assert(cap:K2_GetTextureParameterValue(BASE_COLOR)==texture,"Coverage skin texture did not bind")
            body.cap_texture=texture
            return cap
        end)
        if ok then body.cap=material else body.cap_failure=tostring(material)end
        if not body.cap then body.patch:SetMaterial(body.profile.section,source)end
    elseif body.cap and body.cap_dirty then
        local ok=pcall(function()
            body.cap:K2_CopyMaterialInstanceParameters(source,true)
            body.cap:SetTextureParameterValue(BASE_COLOR,body.cap_texture)
        end)
        if not ok then body.cap=nil;body.cap_failure="parameter_refresh_failed";body.patch:SetMaterial(body.profile.section,source)end
    end
    body.cap_dirty=false
    -- Missing optional texture/bindings preserve the actual body material. Never
    -- set a texture or parameter on a shared native skin instance.
    return body.cap or source
end

local function configure_patch(session, body)
    local profile=body.profile;local SECTION=profile.section
    local actor, parent = body.actor, body.mesh
    local patch = actor:AddComponentByClass(UE.USkeletalMeshComponent:StaticClass(), true, UE.FTransform(), false)
    assert(patch, "Could not create body coverage patch")
    -- Retain partial creation immediately so early Exit or a failed setter still owns cleanup.
    body.patch = patch
    patch:SetHiddenInGame(true, true)
    patch:SetCollisionEnabled(0)
    patch:SetGenerateOverlapEvents(false)
    patch:SetSimulatePhysics(false)
    patch:SetSkeletalMeshAsset(body.patch_asset)
    assert(patch:GetMaterialIndex(profile.patch_material_slot) == SECTION, "Unexpected body coverage patch section layout")
    if body.regions then
        assert(patch:GetNumLODs()>=parent:GetNumLODs(),"Surrounding body coverage patch lacks required LODs")
        for _,region in ipairs(body.regions)do
            assert(parent:GetMaterialIndex(region.slot)==region.section and patch:GetMaterialIndex(region.slot)==region.patch_section,
                "Unexpected surrounding body coverage section layout")
        end
    end
    assert(patch:K2_AttachToComponent(parent, "None", 0, 0, 0, false), "Could not attach body coverage patch")
    -- Patch assets retain the full body origin. They follow the mesh root, not the pelvis;
    -- a pelvis attachment would apply the body's authored root-to-pelvis offset twice.
    patch:K2_SetRelativeTransform(UE.FTransform(), false, nil, true)
    patch:SetLeaderPoseComponent(parent, true, false)
    patch:AddTickPrerequisiteComponent(parent)
    if body.regions then
        for _,region in ipairs(body.regions)do
            local material=parent:GetMaterial(region.section)
            if material then patch:SetMaterial(region.patch_section,material)end
        end
    else
        for slot = 0, patch:GetNumMaterials() - 1 do patch:SetMaterial(slot, body.material) end
    end
    for lod = 0, patch:GetNumLODs() - 1 do
        for slot = 0, patch:GetNumMaterials() - 1 do
            patch:ShowMaterialSection(slot, slot, slot == SECTION, lod)
        end
    end
    -- Pose sharing covers final deformation bones; the declared muscle morph is separate.
    if profile.morph then patch:SetMorphTarget(profile.morph, parent:GetMorphTarget(profile.morph), true)end
    patch:PrestreamTextures(3, true, 0)
    body.patch_frames = 0
end

local function restore_visibility(body)
    for _, record in ipairs(body.masked or {}) do
        if record.mesh:GetSkeletalMeshAsset() == record.asset then
            local clothing = body.scene_session and body.coverage_owner and
                ClothingCoverage.original_visibility(body.scene_session,body.coverage_owner,record.mesh,record.asset)
            for section,states in pairs(record.sections)do
                local owned=clothing and clothing[section]
                for _,state in ipairs(states)do
                    local shown=state.shown
                    -- Releasing this replacement cannot release the clothing mask.
                    if owned and owned[state.lod]~=nil then shown=false end
                    record.mesh:ShowMaterialSection(section,section,shown,state.lod)
                end
            end
        end
    end
    body.masked, body.visibility = nil, nil
end

function M.prepare(session, actor)
    local profile=Profiles.body(session.node.attachment.body_profile);local SECTION=profile.section
    if not session.body_region then
        local setting = actor.AppearanceComponent.AppearanceSetting
        session.body_region = {actor = actor, profile=profile, base_merge = setting.Body.bUseMeshMerge,
            final_merge = setting.FinalBody.bUseMeshMerge, frames = 0,
            scene_session=session.scene_session,coverage_owner=session.coverage_owner,
            profile_id=session.node.attachment.body_profile}
        -- Runtime merging collapses all skin sections into one material slot. Ask the game's
        -- appearance builder for its unmerged body before Runtime captures the settled instance.
        setting.Body.bUseMeshMerge = false
        setting.FinalBody.bUseMeshMerge = false
        actor.AppearanceComponent:RefreshAll()
        return false
    end
    local body = session.body_region
    if body.patch_unavailable then
        M.restore(session)
        return false, "coverage_unavailable"
    end
    body.cap_dirty=true
    body.scene_session = session.scene_session or body.scene_session
    body.coverage_owner = session.coverage_owner or body.coverage_owner
    if body.mesh and not current_body(body) then
        if body.patch then body.patch:K2_DestroyComponent(actor); body.patch = nil end
        -- Keep retired geometry masked until final release. Re-enabling it here
        -- can expose the replacement geometry while the old component still draws.
        body.mesh, body.asset, body.frames = nil, nil, 0
        body.native_surface = nil
        body.patch_asset,body.patch_selection,body.coverage_committed,body.regions=nil,nil,false,nil
        body.cap_source,body.cap,body.cap_attempted,body.cap_texture,body.cap_failure=nil,nil,false,nil,nil
    end
    local setting = actor.AppearanceComponent.AppearanceSetting
    if setting.Body.bUseMeshMerge or setting.FinalBody.bUseMeshMerge then
        -- A B2 outfit refresh sends its body settings back to B1 as well. Keep the
        -- active compatibility profile unmerged after that refresh; do not replace
        -- the session-entry merge snapshot used by restore.
        setting.Body.bUseMeshMerge = false
        setting.FinalBody.bUseMeshMerge = false
        body.frames, body.patch_frames = 0, 0
        body.merge_resets = (body.merge_resets or 0) + 1
        actor.AppearanceComponent:RefreshAll()
        return false
    end
    body.frames = body.frames + 1
    if body.frames < 3 then return false end
    -- Merging can collapse sections temporarily. Wait for the declared section
    -- and its resources; mesh and material-slot names are intentionally irrelevant.
    if not section_available(actor.Mesh,profile)then return false end
    -- A newly rebuilt mesh can expose its slots before the appearance builder installs
    -- its skin MID. Wait for that actual resource instead of treating three ticks as proof.
    local material = actor.Mesh:GetMaterial(SECTION)
    if not material then return false end
    if not body.patch and not body.native_surface then
        local mesh = actor.Mesh
        body.mesh, body.asset, body.material = mesh, mesh:GetSkeletalMeshAsset(), material
        body.patch_asset,body.patch_selection=M.load(session.node.attachment.body_profile,body.asset)
        local selected=body.patch_selection
        local fields={scene_id=session.node.id,session_id=body.scene_session and body.scene_session.token,
            attachment_id=session.node.attachment_id,attachment_mesh=session.node.attachment.mesh,
            participant_role=session.node.attachment.participant,
            participant_id=body.coverage_owner and body.coverage_owner.id,
            body_profile=body.profile_id,body_mesh=selected.matched_source,body_mesh_name=selected.source_name,
            patch_mesh=selected.path,selection=selected.reason,fit_detection=selected.fit_detection}
        if not body.patch_asset then
            -- The stock body has an intact surface beneath the attachment.
            -- Layout and display name alone cannot establish that for another mesh.
            if body.profile_id==MALE_CROTCH_PROFILE and not selected.matched_source and
                body.asset==load_asset(STOCK_BODY) then
                restore_visibility(body)
                body.native_surface=true
                fields.code,fields.body_mesh="native_surface",STOCK_BODY
                Diagnostics.record("body_patch_native_fallback",fields)
                return true
            end
            body.patch_unavailable = true
            fields.code="coverage_unavailable"
            Diagnostics.record("body_patch_unavailable",fields)
            M.restore(session)
            return false, "coverage_unavailable"
        end
        if selected.sections then
            body.regions={}
            for _,section in ipairs(selected.sections)do
                -- Native import welds differently weighted source duplicates at
                -- LOD3. Keep the surrounding native regions there; only the
                -- independently validated cap replaces section17 at every LOD.
                body.regions[#body.regions+1]={section=section,patch_section=section,coverage_bit=section,
                    max_lod=section~=SECTION and 2 or nil,slot="shader_body_shader"..tostring(section+1)}
            end
        end
        Diagnostics.record("body_patch_selected",fields)
        body.visibility = visibility_record(body, mesh).visibility
        configure_patch(session, body)
    end
    return true
end

function M.ready(session)
    local profile=session.body_region and session.body_region.profile;local SECTION=profile and profile.section
    local body = session.body_region
    if not body or not body.mesh then return false end
    if body.native_surface then return current_body(body) and body.mesh:GetMaterial(SECTION)~=nil end
    if not body.patch then return false end
    assert(current_body(body),"Participant body changed during body coverage patch preparation")
    local material = body.mesh:GetMaterial(SECTION)
    if not material then body.patch_frames = 0; return false end
    if material ~= body.material then
        body.material, body.patch_frames = material, 0
        if not body.regions then
            for slot = 0, body.patch:GetNumMaterials() - 1 do body.patch:SetMaterial(slot, material) end
        end
    end
    if body.regions then
        for _,region in ipairs(body.regions)do
            local source=body.mesh:GetMaterial(region.section)
            if not source then body.patch_frames=0;return false end
            local target=region.section==SECTION and cap_material(body,source)or source
            if body.patch:GetMaterial(region.patch_section)~=target then
                body.patch:SetMaterial(region.patch_section,target);body.patch_frames=0
            end
        end
    end
    if body.patch:GetNumBones() == 0 or body.patch:GetMaterial(SECTION) ~= (body.cap or body.material) then
        body.patch_frames = 0
        return false
    end
    body.patch_frames = body.patch_frames + 1
    if body.patch_frames < 3 then return false end
    if profile.morph then body.patch:SetMorphTarget(profile.morph, body.mesh:GetMorphTarget(profile.morph), true)end
    -- Switch coverage only when the replacement is ready, preventing a temporary visible hole.
    hide_section(body, body.mesh)
    for _, state in ipairs(body.visibility) do
        assert(not body.mesh:IsMaterialSectionShown(SECTION, state.lod), "Configured region did not hide")
    end
    if body.regions or body.profile_id~=MALE_CROTCH_PROFILE then body.patch:SetHiddenInGame(false, true)end
    patch_visibility(body)
    body.coverage_committed = true
    if body.reported_patch ~= body.patch then
        body.reported_patch = body.patch
        Diagnostics.record("attachment_coverage_ready", {scene_id=session.node.id,
            session_id=body.scene_session and body.scene_session.token,
            attachment_id=session.node.attachment_id, attachment_mesh=session.node.attachment.mesh,
            participant_role=session.node.attachment.participant,
            participant_id=body.coverage_owner and body.coverage_owner.id,
            body_profile=session.node.attachment.body_profile, body_mesh_name=body.asset:GetName(),
            patch_mesh=body.patch_selection.path, section=SECTION,
            hidden_lod_count=#body.visibility, coverage_committed=true,
            replaced_sections=body.patch_selection.sections,
            cap_skin=body.cap and "atlas" or "native",cap_detail=body.cap_failure})
    end
    return true
end

function M.status(session)
    local body = session.body_region
    if not body then return "body=waiting" end
    local SECTION=body.profile.section
    if body.native_surface then
        return "body=native_surface:patch_mesh="..body.patch_selection.path..":body_mesh="..STOCK_BODY
    end
    if not body.patch then
        local setting = body.actor.AppearanceComponent.AppearanceSetting
        return string.format("body=unmerging:frames=%d:materials=%d:base_merge=%s:final_merge=%s:body_section=%s",
            body.frames, body.actor.Mesh and body.actor.Mesh:GetNumMaterials() or 0, tostring(setting.Body.bUseMeshMerge),
            tostring(setting.FinalBody.bUseMeshMerge),section_status(body.actor.Mesh,body.profile))
    end
    local mathlib, error_max = UE.UKismetMathLibrary, 0
    for _, name in ipairs({"pelvis", "spine_01", "thigh_l", "thigh_r"}) do
        local point = UE.FVector(0, 0, 0)
        local a = mathlib.TransformLocation(body.mesh:GetSocketTransform(name, 0), point)
        local b = mathlib.TransformLocation(body.patch:GetSocketTransform(name, 0), point)
        error_max = math.max(error_max, math.sqrt((a.X-b.X)^2 + (a.Y-b.Y)^2 + (a.Z-b.Z)^2))
    end
    local selected=body.patch_selection or {}
    return string.format("patch_frames=%d:patch_pose_error_cm=%.6f:region_shown=%s:merge_resets=%d:guard_ticks=%d:body_section=%s:patch_mesh=%s:patch_selection=%s:patch_body_mesh=%s", body.patch_frames,
        error_max, tostring(body.mesh:IsMaterialSectionShown(SECTION, 0)), body.merge_resets or 0, body.guard_ticks or 0,section_status(body.mesh,body.profile),
        tostring(selected.path),tostring(selected.reason),tostring(selected.matched_source or selected.source_name))
end

function M.restore(session)
    local body = session.body_region
    if not body then return end
    if body.patch then
        body.patch:K2_DestroyComponent(body.actor)
        body.patch = nil
    end
    restore_visibility(body)
    local setting = body.actor.AppearanceComponent.AppearanceSetting
    setting.Body.bUseMeshMerge = body.base_merge
    setting.FinalBody.bUseMeshMerge = body.final_merge
    -- B2 outfit removal refreshes appearance after Native.restore stops its montage. Calling
    -- RefreshAll here would replace that instance too early and break retryable cleanup.
    session.body_region = nil
end

return M
