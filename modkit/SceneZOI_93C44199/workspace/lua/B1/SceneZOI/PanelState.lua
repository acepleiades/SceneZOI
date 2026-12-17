-- The panel follows one session at a time. A focus change clears session[key]
-- in bind_panel, forcing another write even if all values are unchanged.
local Config = require("SceneZOI.Config")
local Protocol = require("SceneZOI.Protocol")
local V = require("SceneZOI.DataValidation")
local M = {}

-- Compare only the scalar fields and small profile tables used by a publisher.
-- Don't retain actors, mesh handles or mutable source tables in the snapshots.
local function unchanged(rows, participants, fields)
    if #rows ~= #participants then return false end
    for i, person in ipairs(participants) do
        local row = rows[i]
        for _, key in ipairs(fields) do
            local v = person[key]
            if row[key] ~= v and (type(v) ~= "table" or not V.equal(row[key], v)) then return false end
        end
    end
    return true
end

-- Compiling a different pack set replaces the library snapshot. Labels can
-- change independently on a culture switch or a localization refresh.
function M.rows(session, key, fields, render, library)
    local locale = library and require("SceneZOI.Localization")
    local cache = session.panel_rows
    if not cache then cache = {}; session.panel_rows = cache end
    local data = cache[key]
    if data and data.library == library and
        (not locale or (data.culture == locale.culture and data.labels == locale.label_revision)) and
        unchanged(data.rows, session.participants, fields) then
        return data.first, data.second
    end
    local rows = {}
    for i, person in ipairs(session.participants) do
        local row = {}
        for _, field in ipairs(fields) do row[field] = V.copy(person[field]) end
        rows[i] = row
    end
    local first, second = render(rows, library, locale)
    cache[key] = {rows=rows, library=library, culture=locale and locale.culture,
        labels=locale and locale.label_revision, first=first, second=second}
    return first, second
end

-- Bodies are encoded strings or immutable settings arrays. Acknowledgements,
-- errors and preparation status can change without any change to the body.
function M.publish(session, key, ack, code, first, second)
    ack = ack or 0
    code = session.preparing and "busy" or code or "ok"
    local sent = session.panel_sent
    if not sent then sent = {}; session.panel_sent = sent end
    local last = sent[key]
    if session[key] and last and last.client == session.client and last.sequence == session.sequence and
        last.revision == session.revision and last.ack == ack and last.code == code and
        last.first == first and last.second == second then return end
    local packet
    if type(first) == "table" then
        packet = Protocol.pack(session.client, session.sequence, session.revision, ack, code, table.unpack(first))
    else
        packet = Protocol.pack(session.client, session.sequence, session.revision, ack, code, first, second)
    end
    if packet ~= session[key] then
        local ok = inzoi.cli.execute("uimod.cfg_save mod_id=" .. Config.mod_id ..
            " section=" .. Config.section .. " key=" .. key .. " value=" .. packet)
        if not ok then return end
        session[key] = packet
    end
    sent[key] = {client=session.client, sequence=session.sequence, revision=session.revision,
        ack=ack, code=code, first=first, second=second}
end

return M
