
-- Run from the SceneZOI checkout. The game's API is mocked; Plan, Catalog and Runtime are real.
package.path='modkit/SceneZOI_93C44199/workspace/lua/B1/?.lua;tests/?.lua;'..package.path
local Search = require('SceneZOI.SceneSearch')
local Catalog = require('SceneZOI.Catalog')
local TaskRoutes = require('SceneZOI.TaskRoutes')
local Binding = require('SceneZOI.Binding')
package.loaded['SceneZOI.HoverOutline'] = {tick=function() end, focus=function() end, leave=function() end}
local F = require('support.runtime-fixture').new()
require('SceneZOI.Binding').resolve = Binding.resolve
local R, P, cfg = F.Runtime, F.Protocol, F.cfg
local J = require('SceneZOI.Json')
local Sessions = require('SceneZOI.Sessions')
local fixtureCatalog = require('SceneZOI.Catalog')
local plan = require('SceneZOI.Plan')
local data = fixtureCatalog.get_snapshot()
local fixtureSearch = require('SceneZOI.SceneSearch')
fixtureSearch.matches, fixtureSearch.allowed = Search.matches, Search.allowed
Catalog.get_snapshot = function() return data end
fixtureCatalog.get_snapshot = Catalog.get_snapshot
Catalog.resolve_appearance = fixtureCatalog.resolve_appearance
fixtureCatalog.allowed = Catalog.allowed
fixtureCatalog.navigation_pass = Catalog.navigation_pass
fixtureCatalog.get = Catalog.get
fixtureCatalog.destination = Catalog.destination
fixtureCatalog.task_destination = Catalog.task_destination
fixtureCatalog.transition_destination = Catalog.transition_destination
fixtureCatalog.simulation = Catalog.simulation
local taskModule = require('SceneZOI.Tasks')
taskModule.inspect = function() return {} end
taskModule.progress = taskModule.inspect
taskModule.enter_node = function() end
local routeMock = require('SceneZOI.TaskRoutes')
routeMock.candidate, routeMock.select = TaskRoutes.candidate, TaskRoutes.select

local neutral = F.node
neutral.content_rating = 'GENERAL'
neutral.tracks = {first='a',second='b'}
neutral.participants = {first={body='female',body_age='Adult'},second={body='female',body_age='Adult'}}
local function node(id, rating, destination)
    local value = {
        id = id, content_rating = rating, destination = destination,
        kind = destination and 'transition' or 'loop', navigation = {},
        participants = neutral.participants, anchor_participant = 'first', tracks = neutral.tracks
    }
    data.nodes[id] = value
    return value
end
local general = node('test.general', 'GENERAL')
general.tags = {'alternative'}
local explicit = node('test.explicit', 'EXPLICIT')
local suggestive = node('test.suggestive', 'SUGGESTIVE')
local bridge = node('test.bridge', 'GENERAL', explicit.id)
local bridge2 = node('test.bridge2', 'GENERAL', bridge.id)
local generalBridge = node('test.general_bridge', 'GENERAL', general.id)
local stageRestricted = node('test.stage_restricted', 'GENERAL')
local stageTransition = node('test.stage_transition', 'GENERAL', stageRestricted.id)
data.nodes[neutral.id] = neutral
neutral.navigation = {
    {id='to_explicit',target=explicit.id},{id='to_general',target=general.id},
    {id='to_suggestive',target=suggestive.id},{id='to_bridge2',target=bridge2.id}
}
F.add_actor(1)
F.add_actor(2)
R.boot()

local serial = 0
local function start(autoPlan, blocked)
    serial = serial + 1
    local token = 'case.'..serial
    local ids = {'1','2'}
    local row = {
        token=token,has_household=true,lifetime={deadline_seconds=600},
        placement={max_start_distance_cm=1500,exit='restore'},restrictions={},
        req={addon_id='test.addon',client_id='test.client',request_id='p'..serial,operation='start_autonomous_scene'},
        entry={initiator=ids[1],node=neutral.id,bindings={first=ids[1],second=ids[2]}},plan=autoPlan
    }
    assert(Sessions.reserve(token,ids))
    token = assert(R.start_background(row))
    local record=P.encode(J.encode({token=token,collision=true}))
    for _, id in ipairs(ids) do R.save_reply(F.actors[tonumber(id)],P.pack(token,'snapshot',record)) end
    local journal=J.decode(P.decode(cfg.save_snapshot))
    cfg.save_ready=P.pack(journal.host,journal.revision,'ready')
    R.tick(.05)
    for i,id in ipairs(ids) do
        local ready=blocked and (i==2 and '0' or '1') or '1'
        R.reply(F.actors[tonumber(id)],P.pack(token,'ready','female:npc',1,'autonomy_entry:on',ready))
    end
    R.tick(.05)
    R.tick(.05)
    assert(R.snapshot(token).phase=='playing')
    assert((Sessions.get(token).lovable_blocked==true)==blocked)
    return token, ids
end
local function stop(token, ids)
    R.stop('ok',token)
    for _,id in ipairs(ids) do F.reply(token,tonumber(id),'released') end
    R.flush_notifications()
    for _,id in ipairs(ids) do assert(not Sessions.holder(id)) end
end
local function timedPlan()
    return {
        goals=J.array({}),end_policy={type='duration',seconds=20,clock='game'},
        task_progress_multiplier=1,stage_count=2,
        stage_priorities={{stage=2,matches={
            {allowed_content_ratings={'EXPLICIT'}},
            {required_tags={'alternative'}},
        }}},
    }
end
local failures = 0
local function check(condition, label, detail)
    if condition then print('PASS',label)
    else
        print('FAIL',label,detail or '')
        failures=failures+1
    end
end
do
    local blocked = {lovable_blocked=true}
    check(Catalog.allowed(neutral,blocked) and Catalog.allowed(generalBridge,blocked),
        'Allowed General and General-only bridge')
    check(not Catalog.allowed(explicit,blocked) and not Catalog.allowed(suggestive,blocked)
        and not Catalog.allowed(bridge2,blocked),'Blocked direct and chained restricted destinations')
    local view=Catalog.public_node(neutral,blocked)
    local roles={{id='1',role='first'},{id='2',role='second'}}
    check(Catalog.simulation(bridge2,roles[1],roles).content_rating=='EXPLICIT',
        'Direct transition start passes the destination pair rating to simulation')
    check(#view.navigation==1 and view.navigation[1].target==general.id,'Navigation omits only blocked routes')
end
do
    local token, ids = start(timedPlan(),true)
    local current = Sessions.get(token)
    current.plan.stage = 2
    local nextNode, target = plan.route(current,current.plan,true)
    check(nextNode==general.id and target==general.id,'Auto planner takes eligible General alternative',
        ('next=%s target=%s'):format(tostring(nextNode),tostring(target)))
    R.set_auto_mode(token,false)
    check(not pcall(R.navigate_to,token,bridge2.id),'Direct API navigation cannot bypass the pair filter')
    -- Rebinding the panel here must not remove routes from its long-lived catalog.
    general.navigation={{id='next',target=explicit.id},{id='other',target=generalBridge.id}}
    Catalog.publish(current)
    local published=J.decode(P.decode(cfg.catalog_state))
    check(#published.nodes[general.id].navigation==2,'Scoped panel snapshot keeps routes pending a later Ready')
    check(#Catalog.public_node(general,current).navigation==1,'Live view still excludes a denied route')
    assert(R.navigate_to(token,general.id).accepted)
    for _, id in ipairs(ids) do
        R.reply(F.actors[tonumber(id)],P.pack(token,'ready','female:npc',2,'autonomy_entry:on','1'))
    end
    R.tick(.05)
    R.tick(.05)
    check(current.lovable_blocked==false and Catalog.allowed(explicit,current),
        'Later General readiness can clear a stale pair denial')
    local options=R.api_navigation(current).navigation
    check(#options==2 and options[1].target==explicit.id,'API navigation follows the new verdict')
    check(plan.route(current,current.plan,true)==explicit.id,'Planner can reach the newly eligible destination')
    cfg.navigation=P.pack(current.client,current.sequence,'navigate',1,'next',current.revision,token)
    R.tick(.25)
    check(current.node.id==explicit.id and current.revision==3,'A panel click can follow the restored route')
    cfg.navigation=nil
    general.navigation={}
    stop(token,ids)
end
do
    local token, ids = start(timedPlan(),false)
    local current = Sessions.get(token)
    current.plan.stage = 2
    local nextNode = plan.route(current,current.plan,true)
    check(nextNode==explicit.id,'Passing pair can keep its preferred activity',nextNode)
    stop(token,ids)
end
do
    local traits = require('SceneZOI.Traits')
    local capture = traits.capture
    local reads = 0
    traits.capture = function(actor)
        reads = reads + 1
        if actor.unavailable then error('Missing appearance') end
        return require('SceneZOI.DataValidation').copy(actor.test_traits)
    end
    inzoi.EB1GrowthStep = {Youth = 1, Adult = 2}
    inzoi.EB1BodyAgeType = {Youth = 1, Adult = 2}
    local original, original_tags = neutral.navigation, general.tags
    general.tags, stageRestricted.tags = {'fallback'}, {'preferred'}
    neutral.navigation = {
        {id='stage_restricted', target=stageRestricted.id}, {id='bridge', target=stageTransition.id},
        {id='general', target=general.id},
    }
    for _, bodyAge in ipairs({'Adult','Youth'}) do
        local layout = {
            first={body='female',body_age=bodyAge}, second={body='female',body_age=bodyAge},
        }
        neutral.participants, general.participants, stageTransition.participants = layout, layout, layout
        stageRestricted.participants = {first={body='female',body_age=bodyAge,growth_steps={'Youth'}}, second=layout.second}
        for index = 1, 2 do
            F.actors[index].test_traits = {body='female',body_age=bodyAge,
                growth_step=index == 1 and 'Adult' or 'Youth'}
        end
        local token, ids = start(timedPlan(),true)
        local current = Sessions.get(token)
        current.plan.stage = 2
        current.plan.stage_priorities = {{stage=2, matches={{required_tags={'preferred'}}, {required_tags={'fallback'}}}}}
        check(plan.route(current,current.plan,true)==general.id,'Auto navigation skips the stage mismatch')
        R.set_auto_mode(token,false)
        for i=1,10 do
            local shown = P.unpack(cfg.navigation_state)
            if shown and shown[7] == token then break end
            R.tick(.2)
        end
        local packet = P.unpack(cfg.navigation_state)
        check(packet[9]=='+stage_restricted+bridge','Panel excludes direct and chained incompatible routes for ' .. bodyAge,
            cfg.navigation_state .. ' expected session ' .. token)
        reads = 0
        check(#R.api_navigation(current).navigation==1 and reads==1,
            'Add-on API reads a role once for direct and chained destinations')
        check(not pcall(R.navigate_to,token,stageRestricted.id) and not pcall(R.navigate_to,token,stageTransition.id),
            'Direct API rejects the same destinations')
        cfg.navigation=P.pack(current.client,current.sequence,'navigate',1,'bridge',1,token)
        for i=1,5 do
            R.tick(.1)
            if current.last_navigation==1 then break end
        end
        check(current.node.id==neutral.id and current.revision==1 and not current.stopping
            and current.navigation_code=='navigation_error',
            'A stale panel click is refused before leaving the current scene',
            ('node=%s revision=%d code=%s'):format(current.node.id,current.revision,tostring(current.navigation_code)))
        cfg.navigation=nil
        F.actors[1].test_traits.growth_step = 'Youth'
        for i=1,10 do R.tick(.2) end
        check(P.unpack(cfg.navigation_state)[9]=='+','Matching growth restores the options on the same revision')
        check(#R.api_navigation(current).navigation==3,'General routes remain available with a failed pair check')
        check(plan.route(current,current.plan,true)==stageRestricted.id,'Auto navigation can use the newly eligible option')
        F.actors[1].unavailable = true
        for i=1,6 do R.tick(.2) end
        check(P.unpack(cfg.navigation_state)[9]=='+stage_restricted+bridge' and not current.stopping,
            'A failed read hides only routes that need that participant')
        F.actors[1].unavailable = nil
        for i=1,6 do R.tick(.2) end
        check(P.unpack(cfg.navigation_state)[9]=='+','A failed read is retried on a later heartbeat')
        -- The old menu still says yes. Change the role before the next heartbeat.
        F.actors[1].test_traits.growth_step = 'Adult'
        current.heartbeat = 0
        cfg.navigation=P.pack(current.client,current.sequence,'navigate',2,'bridge',1,token)
        R.tick(.2)
        check(current.node.id==neutral.id and current.last_navigation==2 and not current.stopping and
            P.unpack(cfg.navigation_state)[9]=='+stage_restricted+bridge',
            'A previously eligible click gets a fresh check immediately')
        F.actors[1].test_traits.growth_step = 'Youth'
        cfg.navigation=P.pack(current.client,current.sequence,'navigate',3,'stage_restricted',1,token)
        R.tick(.2)
        check(current.node.id==stageRestricted.id and current.revision==2,'The eligible destination starts for ' .. bodyAge)
        cfg.navigation=nil
        stop(token,ids)
    end
    -- A large menu with a shared role must not multiply native reads by
    -- the number of links, or rescan the graph every second.
    local searchAllowed, searches = Search.allowed, 0
    Search.allowed = function(...)
        searches = searches + 1
        return searchAllowed(...)
    end
    for _, restricted in ipairs({false, true}) do
        neutral.navigation = {}
        for index=1,128 do
            local target = node('test.choice'..index, 'GENERAL')
            if restricted then target.participants = stageRestricted.participants end
            neutral.navigation[index] = {id='item'..index, target=target.id}
        end
        reads, searches = 0, 0
        local token, ids = start(nil,true)
        local current = Sessions.get(token)
        for i=1,3 do R.tick(.2) end
        local expected = restricted and 1 or 0
        check(P.unpack(cfg.navigation_state)[7]==token and reads==expected,
            '128 options use '..expected..' trait captures at first display', reads)
        current.heartbeat = 0
        reads, searches = 0, 0
        for i=1,20 do R.tick(.2) end
        check(searches==0 and reads==expected*4,
            'Four heartbeats reuse all 128 decisions', ('reads=%d searches=%d'):format(reads,searches))
        reads = 0
        check(#R.api_navigation(current).navigation==128 and searches==0 and reads==expected,
            'API and panel share the destination checks')
        local other = {id='test.other', navigation={{id='different',target='test.choice1'}}}
        check(#Catalog.public_node(other,current).navigation==1 and searches==0,
            'Another menu reuses a destination under a different edge ID')
        if restricted then
            local separate = {participants={{role='first',actor={test_traits={
                body='female',body_age='Youth',growth_step='Adult'}}},current.bindings.second}}
            check(#Catalog.public_node(other,separate).navigation==0 and
                #Catalog.public_node(other,current).navigation==1,
                'Two sessions sharing a catalog keep independent eligibility')
        end
        stop(token,ids)
        for index=1,128 do data.nodes['test.choice'..index] = nil end
    end
    Search.allowed = searchAllowed
    neutral.navigation, general.tags = original, original_tags
    neutral.participants = {first={body='female',body_age='Adult'},second={body='female',body_age='Adult'}}
    general.participants = neutral.participants
    traits.capture = capture
end
do
    local token, ids = start(timedPlan(),true)
    local current = Sessions.get(token)
    neutral.task_completion_routes={first={charge=bridge2.id}}
    current.node.task_completion_routes=neutral.task_completion_routes
    current.tasks={}
    local sent, effects = false, 0
    taskModule.update=function(_,session,_,emit)
        if sent then return end
        sent=true
        emit({participant_id=session.bindings.first.id,participant_role='first',
            task={id='charge',completed=true,completion_index=1}})
    end
    require('SceneZOI.CompletionEffects').trigger=function(_,payloads) effects=effects+#payloads end
    R.tick(.05)
    check(sent and effects==1 and current.node.id==neutral.id and current.navigation_code~='task_route_error',
        'Blocked completion redirect keeps ordinary effects',
        ('effects=%d node=%s navigation=%s'):format(effects,current.node.id,tostring(current.navigation_code)))
    stop(token,ids)
end
assert(failures==0,tostring(failures)..' regression checks failed')
