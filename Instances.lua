local _, ns = ...
local L, S = ns.L, ns.Settings.Get
local Instances = { art = "TimedInstances", steady = true }
ns.Instances = Instances

-- Forever, November 20 hotfix. Raid saves are separate. The game does not
-- expose the rolling dungeon limit, so keep the server time of each entry.
local LIMIT, HOUR = 5, 3600
local GREEN, AMBER, RED = { .3, 1, .3 }, { 1, .68, .14 }, { 1, .32, .28 }
local function enabled() return S("dataBarTimed") and S("dataBarTimedInstances") end
local function clock(seconds)
    seconds = math.max(0, seconds)
    return ("%02d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function history()
    local db = ns.AccountDB()
    db.instanceRuns = db.instanceRuns or {}
    return db.instanceRuns
end

-- Prune on the bar's existing one-second tick, including while the bar is
-- hidden. No notification on login for a lockout that expired offline.
function Instances.Tick(silent)
    local runs, now = history(), GetServerTime()
    local full = #runs >= LIMIT
    while runs[1] and runs[1].at + HOUR <= now do table.remove(runs, 1) end
    if runs.blockedUntil and now >= runs.blockedUntil then runs.blockedUntil = nil end
    if full and #runs < LIMIT and not runs.blockedUntil and not silent and enabled() and S("dataBarInstanceReady") then
        ns.Print(L.INSTANCE_READY)
    end
end

function Instances.Visible()
    local runs = history()
    return S("dataBarTimedInstances") and (#runs > 0 or runs.blockedUntil ~= nil)
end

function Instances.Colour()
    local runs = history()
    if runs.blockedUntil or #runs >= LIMIT then return RED end
    return #runs == LIMIT - 1 and AMBER or GREEN
end

function Instances.Text()
    local runs = history()
    if runs.blockedUntil then return LIMIT .. "/" .. LIMIT .. " · ?" end
    local text = #runs .. "/" .. LIMIT
    if #runs < LIMIT then return text end
    return text .. " · " .. clock(runs[1].at + HOUR - GetServerTime())
end

function Instances.Tooltip()
    local tip, runs, now = ns.Tip, history(), GetServerTime()
    local c = Instances.Colour()
    tip:AddDoubleLine(L.INSTANCE_TITLE, Instances.Text(), 1, 1, 1, c[1], c[2], c[3])
    tip:AddDoubleLine(L.INSTANCE_HOUR, L.INSTANCE_FREE_IN, .75, .75, .75, .75, .75, .75)
    for _, run in ipairs(runs) do
        tip:AddDoubleLine(run.name, clock(run.at + HOUR - now), 1, 1, 1, 1, .82, .32)
    end
    if runs.blockedUntil then tip:AddLine(L.INSTANCE_UNKNOWN, 1, .68, .14) end
    tip:Show()
end

-- Visits belong to a character, the rolling list to the account. A map ID
-- identifies a dungeon but cannot distinguish a fresh run from a corpse run.
local current
local function visits()
    local char = ns.CharDB()
    char.instanceVisits = char.instanceVisits or {}
    return char.instanceVisits
end

local function record(visit, at, copy)
    local runs = history()
    runs.blockedUntil = nil
    -- A successful new entry is stronger evidence than an older estimate.
    while #runs >= LIMIT do table.remove(runs, 1) end
    runs[#runs + 1] = { at = at, name = visit.name }
    visit.copy = copy
    if #runs == LIMIT and enabled() and S("dataBarInstanceWarn") then
        ns.Print(L.INSTANCE_LAST, clock(runs[1].at + HOUR - GetServerTime()))
    end
end

local events = CreateFrame("Frame")
local probes = { "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_REGEN_ENABLED" }
local function watch(on)
    for _, event in ipairs(probes) do
        if on then events:RegisterEvent(event) else events:UnregisterEvent(event) end
    end
end

local function secret(v) return issecretvalue and issecretvalue(v) end

-- Only look until the first readable creature in this map. A different
-- copy catches resets made by the party leader while we were outside.
local function observe(unit)
    if not current or not UnitGUID or secret(unit) or not unit then return end
    local guid = UnitGUID(unit)
    if secret(guid) or type(guid) ~= "string" then return end
    local kind, server, map, copy = guid:match("^(%a+)%-%d+%-(%d+)%-(%d+)%-(%d+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" and kind ~= "GameObject" then return end
    if tonumber(map) ~= current.map or copy == "0" then return end
    watch(false)
    local id, visit = server .. "-" .. copy, current.visit
    if visit.copy and visit.copy ~= id and current.at + HOUR > GetServerTime() then
        record(visit, current.at, id)
        ns.DataBar.UpdateStats()
    end
    visit.copy = id
end

local function zone(login, reload)
    if not GetInstanceInfo then return end
    local now, known = GetServerTime(), visits()
    if current then current.visit.seen = now end
    current = nil
    watch(false)
    Instances.Tick(login or reload)
    for map, visit in pairs(known) do
        if now - visit.seen >= HOUR and not reload then known[map] = nil end
    end
    local name, kind, _, _, _, _, _, map = GetInstanceInfo()
    if kind ~= "party" or not map or map == 0 then return end
    local visit = known[map]
    if not visit then
        visit = { name = name }
        known[map] = visit
        if not reload then record(visit, now) end
    end
    visit.seen = now
    current = { map = map, visit = visit, at = now }
    watch(true)
    observe("target")
end

local function message(text)
    if secret(text) or type(text) ~= "string" then return end
    if text == TRANSFER_ABORT_TOO_MANY_INSTANCES or text == ERR_TOO_MANY_INSTANCES
        or text == "You have entered too many instances recently." then
        local runs = history()
        -- Unknown entries could expire at any time in the next hour.
        if #runs < LIMIT then runs.blockedUntil = GetServerTime() + HOUR end
        ns.DataBar.UpdateStats()
    else
        -- A reset request can fail. Only discard the visit on confirmation,
        -- and only count the replacement when the player actually enters it.
        local known = visits()
        local reset = INSTANCE_RESET_SUCCESS or "%s has been reset."
        for map, visit in pairs(known) do
            if text == reset:format(visit.name) then known[map] = nil end
        end
    end
end

for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, a, b)
    if event == "PLAYER_ENTERING_WORLD" then zone(a, b)
    elseif event == "PLAYER_LEAVING_WORLD" then
        if current then current.visit.seen = GetServerTime() end
        watch(false)
    elseif event == "CHAT_MSG_SYSTEM" then message(a)
    elseif event == "UI_ERROR_MESSAGE" then message(b)
    elseif event == "NAME_PLATE_UNIT_ADDED" then observe(a)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then observe("mouseover")
    else observe("target") end
end)
