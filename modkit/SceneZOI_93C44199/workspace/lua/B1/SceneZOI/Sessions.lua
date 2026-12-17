-- Which scene sessions exist and which one the controls show. Sessions are addressed by ID.
local M = {}
local by_token, order, current, view = {}, {}, nil, nil
-- Who holds what, by session ID or pending-start key. Held until cleanup finishes.
local zois, furniture, spots = {}, {}, {}

function M.reset()
    by_token, order, current, view = {}, {}, nil, nil
    zois, furniture, spots = {}, {}, {}
end

-- Standing scenes keep their distance from each other, including pending ones.
function M.spot_free(key, point, spacing)
    for holder, spot in pairs(spots) do
        if holder ~= key and math.abs(spot.Z - point.Z) < 200 then
            local dx, dy = spot.X - point.X, spot.Y - point.Y
            if dx * dx + dy * dy < spacing * spacing then return false end
        end
    end
    return true
end

function M.claim_spot(key, point) spots[key] = {X = point.X, Y = point.Y, Z = point.Z} end

function M.spots(except)
    local rows = {}
    for holder, spot in pairs(spots) do
        if holder ~= except then rows[#rows + 1] = spot end
    end
    return rows
end

-- All or nothing: a start owns its whole roster and furniture, or none of it.
function M.reserve(key, ids, furniture_id, spot_ids)
    for _, id in ipairs(ids) do
        if zois[id] and zois[id] ~= key then return false, "participant_busy" end
    end
    for holder, held in pairs(furniture_id and furniture[furniture_id] or {}) do
        if holder ~= key and require('SceneZOI.FurniturePairs').overlap(spot_ids, held or nil) then return false, "furniture_unavailable" end
    end
    for _, id in ipairs(ids) do zois[id] = key end
    if furniture_id then furniture[furniture_id] = furniture[furniture_id] or {};furniture[furniture_id][key] = spot_ids or false end
    return true
end

function M.transfer(from, to)
    for id, key in pairs(zois) do if key == from then zois[id] = to end end
    for _, holders in pairs(furniture) do if holders[from] ~= nil then holders[to],holders[from] = holders[from],nil end end
    if spots[from] then spots[to], spots[from] = spots[from], nil end
end

function M.release(key)
    for id, holder in pairs(zois) do if holder == key then zois[id] = nil end end
    for id, holders in pairs(furniture) do holders[key] = nil;if not next(holders) then furniture[id] = nil end end
    spots[key] = nil
end

function M.holder(id) return zois[id] end
function M.furniture_holder(id,spot_ids)
    for holder,held in pairs(furniture[id] or {}) do
        if require('SceneZOI.FurniturePairs').overlap(spot_ids,held or nil) then return holder end
    end
end

function M.add(session)
    assert(not by_token[session.token], "Duplicate scene session")
    by_token[session.token] = session
    order[#order + 1] = session
    view = nil
end

function M.remove(session)
    if by_token[session.token] ~= session then return false end
    by_token[session.token] = nil
    view = nil
    M.release(session.token)
    for index, candidate in ipairs(order) do
        if candidate == session then table.remove(order, index); break end
    end
    if current == session then current = nil end
    return true
end

function M.get(token) return token and by_token[token] or nil end
function M.has(session) return session ~= nil and by_token[session.token] == session end
function M.count() return #order end

-- A copy, so a session can end while callers walk the list.
function M.list()
    local copy = {}
    for index, session in ipairs(order) do copy[index] = session end
    return copy
end

-- Read-only iteration within the host. A mutation invalidates the next view,
-- without changing the list currently being traversed by a callback.
function M.view()
    if not view then view = M.list() end
    return view
end

function M.focused() return current end
function M.focus(session) current = session end

return M
