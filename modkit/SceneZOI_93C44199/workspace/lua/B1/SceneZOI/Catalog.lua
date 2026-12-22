-- A snapshot assembled from the declarations of enabled native data mods.
local Files=require('SceneZOI.DataFiles')
local Data=require('SceneZOI.SceneData')
local ProfileData=require('SceneZOI.ProfileData')
local VariantData=require('SceneZOI.VariantData')
local VariantSelection=require('SceneZOI.VariantSelection')
local Profiles=require('SceneZOI.Profiles')
local V=require('SceneZOI.DataValidation')
local Json=require('SceneZOI.Json')
local Protocol=require('SceneZOI.Protocol')
local Config=require('SceneZOI.Config')
local M = {}
local Localization=require('SceneZOI.Localization')
local Meta=require('SceneZOI.Metadata')
local Search=require('SceneZOI.SceneSearch')
local Binding=require('SceneZOI.Binding')
local Policies=require('SceneZOI.ParticipantPolicies')
local function panel_icons(source, warnings)
 local icons, conflicts = {}, {}
 for _,doc in ipairs(source.by_kind.panel_icon or {}) do
  local icon = doc.data
  local ok, err = pcall(function()
   V.fields(icon, {"schema_version","id","path","rotation"}, {"schema_version","id","path"})
   assert(icon.schema_version == 1 and V.id(icon.id):sub(1,#doc.owner+1) == doc.owner..".", "Invalid panel icon ID or version")
   assert(type(icon.path) == "string" and #icon.path <= 1024 and icon.path:match("^[Mm][MmZzLlHhVvCcSsQqTtAaEe0-9., +%-]+$"), "Invalid panel icon path")
   if icon.rotation ~= nil then V.number(icon.rotation,-180,180) end
   local glyph = {path=icon.path, rotation=icon.rotation}
   if icons[icon.id] and not V.equal(icons[icon.id], glyph) then conflicts[icon.id] = true end
   assert(not conflicts[icon.id], "Conflicting panel icon: "..icon.id)
   icons[icon.id] = glyph
  end)
  if not ok then warnings[#warnings+1] = doc.source..": "..tostring(err) end
 end
 for id in pairs(conflicts) do icons[id] = nil end
 return icons
end
local function load_track(path,duration)
 local asset=assert(UE.UObject.Load(path),"Scene animation is unavailable: "..path)
 local length=asset:GetPlayLength()
 assert(length>0 and math.abs(length-duration)<=Config.max_duration_difference,
  "Imported animation has unexpected duration: "..path)
 return asset,length
end

local function check_tracks(node)
 M.load(node)
 for _,spec in pairs(node.attachments or {})do
  assert(UE.UObject.Load(spec.mesh),"Scene attachment mesh is unavailable: "..spec.mesh)
  if spec.animation then load_track(spec.animation,node.duration)end
 end
end

function M.refresh(force)
 local source=Files.get()
 if not force and M.source==source and M.value then return M.value end
 local profiles=ProfileData.compile(source)
 local data=Data.compile(source.by_kind.scene_pack or {},check_tracks)
 data.metadata=Meta.compile(source)
 for _,warning in ipairs(data.metadata.warnings)do data.warnings[#data.warnings+1]=warning end
 data.unknown_actions={};data.unknown_tags={}
 for id,node in pairs(data.nodes)do
  local ok,value,unknown,missing_tags=pcall(Meta.resolve_scene,data.metadata,node)
  if ok then
   data.nodes[id]=value
   for name in pairs(missing_tags)do
    data.unknown_tags[#data.unknown_tags+1]=id..': '..name
   end
   for name in pairs(unknown)do
    data.unknown_actions[#data.unknown_actions+1]=id..': '..name
   end
  else
   data.nodes[id]=nil;data.excluded[id]={code='metadata_invalid'}
   data.warnings[#data.warnings+1]=id..': '..tostring(value)
  end
 end
 table.sort(data.unknown_tags)
 for _,entry in ipairs(data.unknown_tags)do
  data.warnings[#data.warnings+1]='Ignoring unknown scene tag in '..entry
 end
 table.sort(data.unknown_actions)
 for _,entry in ipairs(data.unknown_actions)do
  data.warnings[#data.warnings+1]='Ignoring unknown scene action in '..entry
 end
 local TaskData=require('SceneZOI.TaskData')
 data.tasks=TaskData.compile(source)
 local policy_warnings
 data.participant_policies,policy_warnings=Policies.compile(source,data.metadata)
 data.panel_icons=panel_icons(source,data.warnings)
 for _,warning in ipairs(policy_warnings)do data.warnings[#data.warnings+1]=warning end
 for _,warning in ipairs(data.tasks.warnings)do data.warnings[#data.warnings+1]=warning end
 for _,node in pairs(data.nodes)do
  node._task_keys={}
  local unavailable={}
  for _,field in ipairs({'tasks','task_completion_routes','completion_responses','task_completion_voices','task_completion_sounds'})do
   for role,tasks in pairs(node[field] or {})do
    for id,value in pairs(tasks)do
     local key,reason=TaskData.resolve(data.tasks,node,id)
     if key then node._task_keys[id]=key
     else
      if not unavailable[id] then
       data.warnings[#data.warnings+1]=reason..': '..node.id..' uses '..id
       unavailable[id]=true
      end
      if field~='tasks'then tasks[id]=nil end
     end
     if key and field=='task_completion_sounds'then
      for _,action in ipairs(value)do if action.sound_set then
       local set=data.sound_sets[action.sound_set]
       action._clips=set and set.default and set.default.clips
       if not action._clips then data.warnings[#data.warnings+1]='Unavailable completion sound set '..action.sound_set..' in '..node.id..' for '..role end
      end end
     end
    end
   end
  end
 end
 data.furniture=require('SceneZOI.FurnitureData').compile(source)
 for _,warning in ipairs(data.furniture.warnings)do data.warnings[#data.warnings+1]=warning end
 data.profiles=profiles
 for _,warning in ipairs(data.profiles.warnings)do data.warnings[#data.warnings+1]=warning end
 data.variants=VariantData.compile(source)
 for id,rule in pairs(profiles.rules)do
  if data.variants.attachments[id]then
   data.variants.warnings[#data.variants.warnings+1]='Attachment variant '..id..' shadows the selectable coverage declaration with the same ID; use distinct namespaced IDs'
  else
   local variant=V.copy(rule)
   variant.automatic_fallback=true
   for _,document in ipairs(source.by_kind.coverage_attachment or {})do
    if V.equal(document.data,rule)then variant._owner=document.owner;break end
   end
   data.variants.attachments[id]=variant
  end
 end
 table.sort(data.variants.warnings)
 for _,warning in ipairs(data.variants.warnings)do data.warnings[#data.warnings+1]=warning end
 for _,warning in ipairs(data.warnings)do print('[SceneZOI] Catalog warning: '..warning)end
 M.source,M.value=source,data;Profiles.set(data.profiles)
 require('SceneZOI.Diagnostics').catalog_changed()
 M.publish()
 local count=0;for _ in pairs(data.nodes)do count=count+1 end
 pcall(inzoi.cli.execute,'uimod.cfg_save mod_id='..Config.mod_id..' section='..Config.section..' key=catalog_discovery value=nodes:'..count..'+warnings:'..#data.warnings)
 return data
end
local function pair_rating(node, nodes)
    local seen = {}
    while node and not seen[node.id] do
        if node.content_rating == "SUGGESTIVE" or node.content_rating == "EXPLICIT" then
            return node.content_rating
        end
        if node.kind ~= "transition" then break end
        seen[node.id] = true
        node = nodes[node.destination]
    end
end

-- The session's metadata query and the catalog are fixed across visits.
-- A hub can have many incoming links, all subject to the same query.
local function cached_scope(current, nodes)
    local scope = current.navigation_scope
    if not scope or scope.nodes ~= nodes or scope.query ~= current.session_restrictions then
        scope = {nodes=nodes, query=current.session_restrictions, allowed={}}
        current.navigation_scope = scope
    end
    return scope
end

local function in_scope(scope, node)
    if not node then return false end
    if scope.allowed[node.id] == nil then
        scope.allowed[node.id] = Search.allowed(scope.nodes, node, scope.query)
    end
    return scope.allowed[node.id]
end

-- One pass covers a panel, an add-on query or a walk of the navigation graph.
-- Keep both positive and negative answers for the fixed roster. Only the
-- participants actually consulted by a growth rule need to be sampled again.
function M.navigation_pass(current)
    local scope = cached_scope(current, M.get_snapshot().nodes)
    local cache = current.navigation_cache
    local samples
    if cache and cache.scope == scope and cache.pair_blocked == current.lovable_blocked then
        if not next(cache.samples) then return cache end
        samples = {}
        local unchanged = true
        for participant, prior in pairs(cache.samples) do
            if not V.equal(prior, Binding.capture_traits(participant, samples)) then
                unchanged = false
                break
            end
        end
        if unchanged then return cache end
    end
    cache = {scope=scope, pair_blocked=current.lovable_blocked, samples=samples or {}, targets={}, menus={}}
    current.navigation_cache = cache
    return cache
end

local function roster_allowed(nodes, node, current, samples)
    if not current then return true end
    if current.lovable_blocked and pair_rating(node, nodes) then return false end
    if current.participants then
        -- Search.allowed already proved that this transition chain terminates.
        while node do
            for _, participant in ipairs(current.participants) do
                local spec = node.participants and node.participants[participant.role]
                if spec and spec.growth_steps and not Binding.matches_growth_requirements(participant, spec, samples) then
                    return false
                end
            end
            if node.kind ~= "transition" then break end
            node = nodes[node.destination]
        end
    end
    return true
end

function M.allowed(node, current, pass)
    if not node then return false end
    if pass then
        if pass.targets[node.id] == nil then
            pass.targets[node.id] = in_scope(pass.scope, node) and
                roster_allowed(pass.scope.nodes, node, current, pass.samples)
        end
        return pass.targets[node.id]
    end
    -- An actual navigation request always gets a fresh verdict.
    local nodes = M.get_snapshot().nodes
    return Search.allowed(nodes, node, current and current.session_restrictions)
        and roster_allowed(nodes, node, current)
end

function M.public_node(node,current,scope)
 local navigation={}
 local pass=current and M.navigation_pass(current)
 for _,edge in ipairs(node.navigation)do
  if (not scope or in_scope(scope,scope.nodes[edge.target])) and
     (not pass or M.allowed(pass.scope.nodes[edge.target],current,pass)) then
   local view=V.copy(edge)
   view.label=edge._label_from_target and Localization.label('scene',edge.target,edge.label)or Localization.label('navigation',node.id..'.'..edge.id,edge.label)
   view._label_from_target=nil;navigation[#navigation+1]=view end
 end
 return {id=node.id,label=Localization.label('scene',node.id,node.label),kind=node.kind,destination=node.destination,starting_hub=node.starting_hub==true,
  addon_data=V.copy(node.addon_data or {}),participant_addon_data=V.copy(node.participant_addon_data or {}),
  appearance=V.copy(node.appearance or {}),
  navigation=Json.array(navigation),participants=V.copy(node.participants),furniture=V.copy(node.furniture),
  tags=Json.array(V.copy(node.tags or {})),participant_tags=V.copy(node.participant_tags or {}),actions=Json.array(V.copy(node.actions or {})),content_rating=node.content_rating}
end
function M.publish(current)
 local nodes=M.get_snapshot().nodes
 -- Public catalogs include localized metadata and the session query only.
 -- Live roster checks still run separately when building a menu or navigating.
 local scope=current and current.session_restrictions and cached_scope(current,nodes)
 local prev=M.public_source
 if M.public_json and prev and prev.nodes==nodes and prev.scope==scope and
    prev.culture==Localization.culture and prev.labels==Localization.label_revision then return end
 local public={nodes={}}
 for id,node in pairs(nodes)do public.nodes[id]=M.public_node(node,nil,scope)end
 local payload=Json.encode(public)
 if M.public_json~=payload then
  local ok=inzoi.cli.execute('uimod.cfg_save mod_id='..Config.mod_id..' section='..Config.section..' key=catalog_state value='..Protocol.encode(payload))
  if not ok then return end
  M.public_json=payload
 end
 M.public_source={nodes=nodes,scope=scope,culture=Localization.culture,labels=Localization.label_revision}
end

function M.get_snapshot()return M.value or M.refresh()end

function M.resolve_appearance(node,participants,explicit,overrides,current,policy_modes)
    local data=M.get_snapshot()
    overrides = Policies.resolve(node,participants,data.participant_policies,overrides,current,policy_modes)
    return VariantSelection.resolve(node,participants,explicit,data.profiles,data.variants,overrides)
end

function M.variants(body)
    assert(body==nil or body=='male' or body=='female','Unsupported appearance body')
    local registry=M.get_snapshot().variants or {bodies={},attachments={}}
    local result={bodies=Json.array({}),attachments=Json.array({})}
    for _,kind in ipairs({'bodies','attachments'})do
        local ids={};for id in pairs(registry[kind])do ids[#ids+1]=id end;table.sort(ids)
        for _,id in ipairs(ids)do
            local definition=registry[kind][id]
            if not body or not definition.body or definition.body==body then
                local view=V.copy(definition)
                view.provider,view._owner=view._owner,nil
                result[kind][#result[kind]+1]=view
            end
        end
    end
    return result
end

function M.get(id,current,skip_appearance,pass)
    local nodes=pass and pass.scope.nodes or M.get_snapshot().nodes
    local source=assert(nodes[id], "Unknown scene node: " .. tostring(id))
    if current then assert(M.allowed(source,current,pass),'Scene is restricted for this session')end
    local node=V.copy(source)
    if not skip_appearance then
        local overrides = current and require('SceneZOI.AddonControl').attachment_candidates(current,nil,nil,id)
        M.resolve_appearance(node,current and current.participants,current and current.appearance_selections,overrides,current)
    end
    local scope = current and current.session_restrictions and (pass and pass.scope or cached_scope(current, nodes))
    for index = #node.navigation, 1, -1 do
        local target = nodes[node.navigation[index].target]
        if not target or not V.equal(node.furniture, target.furniture) or (scope and not in_scope(scope, target)) then
            table.remove(node.navigation, index)
        end
    end
    return node
end
function M.simulation(node,participant,participants)
 local layers,seen={},{}
 for _,spec in pairs(node.attachments or {})do
  if spec.participant==participant.role then for _,name in ipairs(spec._cleanup_layers or {})do if not seen[name]then layers[#layers+1]=name;seen[name]=true end end end
 end
 local roster
 if #participants > 1 then
  roster = {}
  for _, person in ipairs(participants) do roster[person.role] = person.id end
 end
 -- A direct start can name a transition. Apply the same pair rule as
 -- navigation before simulation prepares a transition to a restricted scene.
 local rating = node.content_rating
 if roster and node.kind == "transition" then
  rating = pair_rating(node, M.get_snapshot().nodes) or rating
 end
 local directive = node.outfits and node.outfits[participant.role]
 local swimwear
 if directive and directive.preserve_swimwear then
  swimwear = require('SceneZOI.ContactGarments').swimwear(participant.actor, directive.remove_slots)
 end
 return {id=node.id,participants=node.participants,outfits=node.outfits,swimwear=swimwear,cleanup_layers=Json.array(layers),
  roster=roster,content_rating=rating}
end

function M.destination(node, option,current)
    assert(node.kind~="transition", "Navigation is locked during a transition")
    for _, edge in ipairs(node.navigation) do
        if edge.id == option then return M.get(edge.target,current) end
    end
    error("Navigation option is unavailable from this node")
end

function M.task_destination(node,route,current)
    assert(node.id==route.source_node_id and
        ((node.task_completion_routes or {})[route.participant_role]or {})[route.task_id]==route.target,
        "Task completion route is no longer available")
    local target=M.get(route.target,current)
    assert(V.same_layout(target.participants,node.participants), "Task destination has an incompatible roster")
    assert(V.equal(target.furniture,node.furniture), 'Destination has incompatible furniture context')
    return target
end

function M.transition_destination(node,current)
    assert(node.kind=="transition", "Scene is not a transition")
    local target=M.get(node.destination,current)
    assert(V.same_layout(target.participants,node.participants), "Transition destination has an incompatible roster")
    assert(V.equal(target.furniture,node.furniture), 'Destination has incompatible furniture context')
    return target
end

function M.load(node)
    local assets, duration = {}, nil
    for role, path in pairs(node.tracks) do
        local asset, length = load_track(path, node.duration)
        if duration then assert(math.abs(length - duration) <= Config.max_duration_difference,
            "Participant animation durations differ") end
        assets[role], duration = asset, length
    end
    return assets, duration
end

return M
