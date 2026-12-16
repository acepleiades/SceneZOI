-- Immutable per-open request. Browsing is local, confirmation is authoritative here.
local V=require("SceneZOI.DataValidation")
local J=require("SceneZOI.Json")
local M={}

local function idSet(list,domain,limit)
    local seen={}
    for _,id in ipairs(V.array(list,limit or 1024)) do
        assert(type(id)=="string" and id:match("^[1-9]%d*$") and #id<=19,"Invalid participant ID")
        assert(not seen[id] and (not domain or domain[id]),"Duplicate or excluded participant")
        seen[id]=true
    end
    return seen
end

function M.request(args,viewer)
    V.fields(args,{"mode","title","confirm","candidate_ids","disabled","self","min","max","initial_ids","slots","scene_id","nearby"},
        {"mode","candidate_ids"})
    local a=V.copy(args)
    local domain=idSet(a.candidate_ids)
    if a.title then V.name(a.title) end
    if a.confirm then V.name(a.confirm) end
    assert(a.disabled==nil or V.object(a.disabled),"Invalid disabled list")
    a.disabled=a.disabled or {}
    for id,reason in pairs(a.disabled) do assert(domain[id],"Unknown disabled participant");V.name(reason) end
    if a.nearby~=nil then V.boolean(a.nearby) end
    if a.mode=="roster" then
        assert(not a.slots and not a.scene_id,"Role fields require roles mode")
        V.number(a.min,1,32,true);V.number(a.max,a.min,32,true)
        assert(a.self=="optional" or a.self=="required" or a.self=="excluded","Invalid self policy")
        if a.self=="excluded" then assert(not domain[viewer],"Excluded viewer in roster") end
        a.initial_ids=a.initial_ids or J.array(a.self=="required" and {viewer} or {})
        local seeded=idSet(a.initial_ids,domain,a.max)
        if a.self=="required" then assert(a.initial_ids[1]==viewer,"Required viewer must be first") end
        for id in pairs(seeded) do assert(not a.disabled[id],"Disabled initial selection") end
    else
        assert(a.mode=="roles" and not (a.self or a.min or a.max or a.initial_ids or a.nearby),"Invalid roles mode")
        assert(#V.array(a.slots,32)>0,"Expected at least one role")
        local roles,locked={},{}
        local node
        if a.scene_id then
            node=assert(require("SceneZOI.Catalog").get_snapshot().nodes[V.id(a.scene_id)],"no_matching_scenes")
        end
        for _,slot in ipairs(a.slots) do
            V.fields(slot,{"role","label","locked_id","candidate_ids"},{"role","label"})
            V.id(slot.role);V.name(slot.label)
            assert(not roles[slot.role] and (not node or node.participants[slot.role]),"Duplicate or unknown role")
            roles[slot.role]=true
            local pool=slot.candidate_ids and idSet(slot.candidate_ids,domain) or domain
            local id=slot.locked_id
            if id~=nil then
                assert(pool[id] and not a.disabled[id] and not locked[id],"Invalid fixed participant")
                locked[id]=true
            end
        end
        if node then for role in pairs(node.participants)do assert(roles[role],"Missing role")end end
    end
    return a
end

-- Narrow the UI snapshot, including slot lists. Missing characters never become
-- implicit substitutes, even when the caller deliberately supplies an empty list.
function M.prepare(request,viewer,people,actors)
    local a=V.copy(request)
    local rows,present={},{}
    local ids=J.array()
    for _,p in ipairs(people) do
        if actors[p.id] and not rows[p.id] then
            rows[p.id]=p
            ids[#ids+1]=p.id
        end
    end
    local manual=a.debug
    a.people=J.array()
    local requested=a.candidate_ids or ids
    a.candidate_ids=J.array()
    for _,id in ipairs(requested)do
        if rows[id] then
            present[id]=true
            a.people[#a.people+1]=rows[id]
            a.candidate_ids[#a.candidate_ids+1]=id
        end
    end
    if manual then
        a.disabled={}
        for _,row in ipairs(a.people) do
            if row.ghost then
                a.disabled[row.id]=require("SceneZOI.Localization").text("Ghosts cannot join a debug scene.")
                if row.id==viewer then a.initial_ids=J.array() end
            end
        end
    end
    if a.nearby then
        local selectable=0
        for _,id in ipairs(a.candidate_ids)do
            if not a.disabled[id] then selectable=selectable+1 end
        end
        if selectable<a.min then return nil,"no_candidates" end
    end
    for _,id in ipairs(a.initial_ids or {})do assert(present[id],"participant_not_found") end
    local node=a.scene_id and assert(require("SceneZOI.Catalog").get_snapshot().nodes[a.scene_id],"no_matching_scenes")
    local traits,pools={},{}
    for i,slot in ipairs(a.slots or {}) do
        local pool,available={},J.array()
        for _,id in ipairs(slot.candidate_ids or a.candidate_ids) do
            if present[id] then
                if node and not traits[id] then traits[id]=require("SceneZOI.Traits").capture(actors[id]) end
                if not node or require("SceneZOI.Traits").matches(node.participants[slot.role],traits[id]) then
                    pool[id]=true
                    available[#available+1]=id
                end
            end
        end
        assert(not slot.locked_id or pool[slot.locked_id],"Fixed participant unavailable")
        slot.candidate_ids=available
        pools[i]=pool
    end
    a.viewer_id=viewer
    return {model=a,present=present,pools=pools,manual=manual}
end

function M.confirm(state,ids)
    local a=state.model
    local seen=idSet(ids,state.present,32)
    for id in pairs(seen)do assert(not (a.disabled and a.disabled[id]),"Disabled participant")end
    local result={outcome="confirmed",participants=J.array(ids)}
    if a.mode=="roles" then
        assert(#ids==#a.slots,"Incomplete role selection")
        result.bindings={}
        for i,slot in ipairs(a.slots) do
            assert(state.pools[i][ids[i]] and (not slot.locked_id or slot.locked_id==ids[i]),"Invalid role assignment")
            result.bindings[slot.role]=ids[i]
        end
    else
        assert(#ids>=a.min and #ids<=a.max,"Invalid selection size")
        assert(a.self~="required" or ids[1]==a.viewer_id,"Required viewer missing")
        assert(a.self~="excluded" or not seen[a.viewer_id],"Excluded viewer selected")
    end
    return result
end
return M
