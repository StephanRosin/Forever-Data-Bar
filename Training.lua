local _, ns = ...
local L = ns.L
local Training = {}
ns.Training = Training

local function Step(d)
    local routes = d and ns.TrainingRoutes[d.key]
    if routes and d.rank >= d.maxRank then return routes[d.maxRank] end
end

local function Reminder(d)
    return d.key .. ":" .. d.maxRank
end

function Training.Pending(d)
    if not Step(d) then return false end
    local seen = ns.CharDB().trainingSeen
    return not (seen and seen[Reminder(d)])
end

function Training.Acknowledge(d)
    local char = ns.CharDB()
    char.trainingSeen = char.trainingSeen or {}
    char.trainingSeen[Reminder(d)] = true
end

local function Label(name)
    if type(name) == "table" then return name[ns.Locale.Current()] or name.enUS end
    return name
end

-- Map positions may be unavailable in instances. Only compare world
-- coordinates on the player's continent. Keep the listed order elsewhere.
local function PlayerPosition()
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if pos then return C_Map.GetWorldPosFromMapPos(map, pos) end
end

local function Distance(npc, continent, player)
    local world, p = C_Map.GetWorldPosFromMapPos(npc.map, { x = npc.x / 100, y = npc.y / 100 })
    if world ~= continent or not p then return end
    local dx, dy = p.x - player.x, p.y - player.y
    local squared = dx * dx + dy * dy
    if squared < math.huge then return squared end
end

local function Nearby(choices)
    if #choices < 2 or not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition
        and C_Map.GetWorldPosFromMapPos) then return end
    local ok, continent, player = pcall(PlayerPosition)
    if not ok or not continent or not player then return end
    for _, choice in ipairs(choices) do
        local valid, distance = pcall(Distance, choice.npc, continent, player)
        choice.distance = valid and distance or math.huge
    end
    table.sort(choices, function(a, b)
        if a.distance == b.distance then return a.order < b.order end
        return a.distance < b.distance
    end)
end

local function AddLocation(npc)
    local place, zone = Label(npc.place), Label(npc.zone)
    local where = place and (place .. ", " .. zone) or zone
    local coords = npc.map and ("%.1f / %.1f"):format(npc.x, npc.y) or ""
    ns.Tip:AddDoubleLine(Label(npc.name), coords, 1, 1, 1, 0.8, 0.8, 0.8)
    ns.Tip:AddLine(where, 0.8, 0.8, 0.8)
end

local function AddBookPrice(id)
    local price, age = ns.Auction.LookupPrice(id)
    if not price then return end
    local label = L.TIP_TRAIN_AH
    if age then label = label .. "  ·  " .. age end
    ns.Tip:AddDoubleLine(label, ns.Auction.Money(price), 0.8, 0.8, 0.8, 1, 1, 1)
end

function Training.AddTooltip(d)
    local step = Step(d)
    if not step then return false end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local choices = {}
    for i, npc in ipairs(step) do
        if not npc.side or npc.side == faction then
            choices[#choices + 1] = { npc = npc, order = i }
        end
    end
    if #choices == 0 then return false end
    Nearby(choices)

    local heading = step.book and L.TIP_TRAIN_BOOK or step.title and L.TIP_TRAIN_QUEST or L.TIP_TRAIN_NPC
    local level = step.level and L.XP_LEVEL:format(step.level) or ""
    ns.Tip:AddDoubleLine(heading:format(d.maxRank + 75), level, 0.4, 0.8, 1, 0.8, 0.8, 0.8)
    if step.title then
        local key = type(step.title) == "table" and step.title[faction] or step.title
        ns.Tip:AddLine(L[key], 1, 0.82, 0)
    end
    if step.book then AddBookPrice(step.book) end
    for i = 1, math.min(3, #choices) do AddLocation(choices[i].npc) end
    if step.hint then ns.Tip:AddLine(L[step.hint], 0.8, 0.8, 0.8) end
    return true
end
