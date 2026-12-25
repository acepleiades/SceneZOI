-- The game pools thought icons separately from speech. An icon's portrait is
-- the subject of the thought, and the widget doesn't expose the thinking Zoi.
local M = {}
local owner, handler, pool_size, last_error
local hidden = {}

local function report(err)
    local message = tostring(err)
    if last_error ~= message then print("[SceneZOI] Thought icons: " .. message) end
    last_error = message
end

local function restore(widget, opacity)
    if widget:IsValid() and widget:GetRenderOpacity() == 0 then
        widget:SetRenderOpacity(opacity)
    end
end

local function release()
    for widget, opacity in pairs(hidden) do
        local ok, err = pcall(restore, widget, opacity)
        if ok then hidden[widget] = nil else report(err) end
    end
end

local function hide(item, active)
    local bubble = item
    if active then bubble = item.InnerThoughtIconWidget end
    if not bubble or not bubble:IsValid() then return end
    -- The game continually animates the outer bubble's opacity. This inner
    -- switcher contains the background, portrait and sub-icon together.
    local widget = bubble.BW_WidgetSwitcher_Type
    if not widget or not widget:IsValid() then return end
    local opacity = widget:GetRenderOpacity()
    if opacity ~= 0 then
        hidden[widget] = opacity
        widget:SetRenderOpacity(0)
    end
end

local function hide_all(items, active)
    local complete = true
    for _, item in ipairs(items:ToTable()) do
        local ok, err = pcall(hide, item, active)
        if not ok then
            complete = false
            report(err)
        end
    end
    return complete
end

local function find_handler()
    local system = inzoi.UB1System.Get()
    if not system or not system.ManagerMap or not inzoi.UB1SpeechBubbleUIHandler then return end
    local ui = system.ManagerMap:Find(inzoi.EB1ManagerType.UI)
    if not ui or not ui.UIHandlerMap then return end
    local class = inzoi.UB1SpeechBubbleUIHandler:StaticClass()
    for _, candidate in pairs(ui.UIHandlerMap:ToTable()) do
        if candidate:IsA(class) then return candidate end
    end
end

local function suppress()
    if not handler or not handler:IsValid() then
        local current = find_handler()
        if not current or not current.InnerThoughtIconWidgetPool or not current.ActiveInnerThoughtIconObjects then return end
        handler, pool_size = current, nil
    end
    -- Cover newly pooled icons before use. Skip the spare list while stable,
    -- and retry a failed write without looking up the UI handler again.
    local pool = handler.InnerThoughtIconWidgetPool
    local count = pool:Num()
    if count > 0 and (not pool_size or count > pool_size) then
        if not hide_all(pool, false) then count = nil end
    end
    pool_size = count
    -- WidgetPool and ActiveObjects carry the queued dialogue. Leave both alone.
    local active = handler.ActiveInnerThoughtIconObjects
    if active:Num() > 0 then hide_all(active, true) end
end

function M.leave(session)
    if session and session ~= owner then return end
    owner, handler = nil, nil
    if next(hidden) then release() end
end

function M.focus(session)
    if not session or session.stopping then return M.leave() end
    owner = session
    local ok, err = pcall(suppress)
    if not ok then handler = nil; report(err) end
end

return M
