local _, ns = ...
local L, S = ns.L, ns.Settings.Get
local Instances = { art = "TimedInstances", steady = true }
ns.Instances = Instances

-- Forever, November 20 hotfix. Raid saves are separate. The game does not
-- expose the rolling dungeon limit, so keep the server time of each entry.
local LIMIT, HOUR = 5, 3600
local AUCTION_PREMIUM = 15
local GREEN, AMBER, RED = { .3, 1, .3 }, { 1, .68, .14 }, { 1, .32, .28 }
local current
local function secret(v) return issecretvalue and issecretvalue(v) end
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

-- Personal loot only. Use the game client's messages even when the bar is
-- configured in another language. A group roll announcement is not a drop.
local function escape(s)
    return (s:gsub("(%W)", "%%%1"))
end

local function lootPattern(fmt)
    local text = fmt:gsub("%%[12]%$", "%%"):gsub("%.$", "")
    local pattern = escape(text):gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    return "^" .. pattern .. "$", text:find("%%d.*%%s") ~= nil
end

local function personalItem(message)
    -- Forever can omit the final period, including after a stack count.
    message = message:gsub("%.$", "")
    local multi, reversed = lootPattern(LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d")
    local link, count = message:match(multi)
    if reversed then link, count = count, link end
    if not link then
        local single = lootPattern(LOOT_ITEM_SELF or "You receive loot: %s")
        link, count = message:match(single), 1
    end
    return link and tonumber(link:match("|Hitem:(%d+)")), tonumber(count)
end

-- CHAT_MSG_MONEY already contains just our share, unlike the amount in the
-- loot window. Match the client's singular and plural coin denominations.
local function coins(message, unit, format)
    for n = 1, 2 do
        local sample = C_CurrencyInfo and C_CurrencyInfo.GetCoinText and C_CurrencyInfo.GetCoinText(unit * n)
            or format:format(n)
        local pattern = escape(sample):gsub(tostring(n), "(%%d+)", 1)
        local amount = tonumber(message:match(pattern))
        if amount then return amount * unit end
    end
    return 0
end

local function money(message)
    return coins(message, 10000, GOLD_AMOUNT or "%d Gold")
        + coins(message, 100, SILVER_AMOUNT or "%d Silver")
        + coins(message, 1, COPPER_AMOUNT or "%d Copper")
end

-- Keep the auction quote from the first drop of each item in this run.
-- Compare in whole copper, including exactly 15% above the vendor price.
local function price(item, id)
    if item.price then return end
    local get = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not get then return end
    local vendor, _, _, bind = select(11, get(id))
    if secret(vendor) or type(vendor) ~= "number" or secret(bind) then return end
    -- Unbound, bind on equip and bind on use items may be auctioned.
    local tradable = not bind or bind == 0 or bind == 2 or bind == 3
    local ah = item.auction
    local useAuction = tradable and ah and ah * 100 >= vendor * (100 + AUCTION_PREMIUM)
    item.price = useAuction and ah or vendor
end

-- Only pending prices need item events. A weak key lets the last reference
-- disappear when a lockout expires, even if the server never replies.
local waiting = {}
local function loadPrice(item, id)
    price(item, id)
    if item.price then return end
    waiting[id] = waiting[id] or setmetatable({}, { __mode = "k" })
    waiting[id][item] = true
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
end

local function received(id)
    if secret(id) or not waiting[id] then return end
    local pending = waiting[id]
    for item in pairs(pending) do
        price(item, id)
        if item.price then pending[item] = nil end
    end
    if not next(pending) then waiting[id] = nil end
end

local function resumePrices()
    for _, run in ipairs(history()) do
        if run.loot then
            for id, item in pairs(run.loot.items) do
                if not item.price then loadPrice(item, id) end
            end
        end
    end
end

local function newLoot()
    return { money = 0, items = {} }
end

-- A group leader may have reset this map. Hold early drops separately
-- until a creature reveals which copy we entered, or we leave the map.
local function collect(event, message)
    if not current or secret(message) or type(message) ~= "string" then return end
    local id, count, copper
    if event == "CHAT_MSG_MONEY" then
        copper = money(message)
        if copper == 0 then return end
    else
        id, count = personalItem(message)
        if not id or not count or count < 1 then return end
    end
    local loot = current.pending or (current.run and current.run.loot)
    if not loot then return end
    if copper then
        loot.money = loot.money + copper
    else
        local item = loot.items[id]
        if not item then
            item = { count = 0, auction = ns.Auction.LookupPrice(id) }
            loot.items[id] = item
            loadPrice(item, id)
        end
        item.count = item.count + count
    end
end

local function settle()
    local extra = current.pending
    current.pending = nil
    if not extra or not current.run then return end
    local loot = current.run.loot
    loot.money = loot.money + extra.money
    for id, item in pairs(extra.items) do
        local prior = loot.items[id]
        if prior then prior.count = prior.count + item.count else loot.items[id] = item end
    end
end

local function total(loot)
    if not loot then return 0 end
    local amount = loot.money
    for _, item in pairs(loot.items) do
        amount = amount + item.count * (item.price or 0)
    end
    return amount
end

local function lootValue(run)
    if not run.loot then return "—" end
    local value = total(run.loot)
    if current and current.run == run then value = value + total(current.pending) end
    local amount = ns.Auction.Money(value):gsub("%s+$", "")
    return amount ~= "" and amount or "0g"
end

-- GetInstanceInfo returns an instance map ID, independent of client language.
-- Blizzard spells the Zul'Farrak texture with one r.
local LFG_ICONS = {
    [33] = "ShadowfangKeep", [34] = "StormwindStockades", [36] = "Deadmines",
    [43] = "WailingCaverns", [47] = "RazorfenKraul", [48] = "BlackfathomDeeps",
    [70] = "Uldaman", [90] = "Gnomeregan", [109] = "SunkenTemple", [129] = "RazorfenDowns",
    [189] = "ScarletMonastery", [209] = "ZulFarak", [229] = "BlackrockSpire",
    [230] = "BlackrockDepths", [289] = "Scholomance", [329] = "Stratholme",
    [349] = "Maraudon", [389] = "RagefireChasm", [429] = "DireMaul", [2999] = "RuinsOfLordaeron",
}
-- Forever dungeons without dedicated LFG art use icons from the client.
local FOREVER_ICONS = {
    [2959] = "Spell_Arcane_Arcane01", [2970] = "Spell_Frost_SummonWaterElemental",
    [2974] = "INV_Misc_MonsterClaw_04", [2994] = "INV_Misc_Key_03", [2998] = "INV_Pick_02",
    [3001] = "INV_Misc_PlatnumDisks", [3039] = "INV_Misc_Key_13", [3065] = "INV_Hammer_04",
}

local function icon(map)
    if FOREVER_ICONS[map] then return "Interface\\Icons\\" .. FOREVER_ICONS[map] end
    return "Interface\\LFGFrame\\LFGIcon-" .. (LFG_ICONS[map] or "Dungeon")
end

local GOLD = { 1, .82, .32 }
local ROW_GAP, ICON_GAP, TOP_GAP = 8, 6, 4
local ICON_PAD = 1
local LOOT_WIDTH_SAMPLE = 9999999   -- 999 gold, 99 silver and 99 copper
Instances.Tables = {}

local function runTable(runs, now)
    if #runs == 0 then return end
    local ui = ns.Tooltip
    local t = ui.BeginTable(Instances.Tables, "RIGHT")
    local accent = ns.Themes.Accent()
    local iconSize, stride = t.size + 2 * ICON_PAD, t.size + ROW_GAP
    t.inset = iconSize + ICON_GAP
    -- Leave room for all three coins. Wider drops still grow the column.
    t.wMiddle = ui.MeasureText(t.measure, ns.Auction.Money(LOOT_WIDTH_SAMPLE))
    ui.TableRow(t, L.INSTANCE_DUNGEON, L.INSTANCE_LOOT, L.INSTANCE_FREE_IN, accent)
    for _, run in ipairs(runs) do
        local row = ui.TableRow(t, run.name, lootValue(run), clock(run.at + HOUR - now), nil, GOLD)
        if not row.icon then
            row.icon = t:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("RIGHT", row.name, "LEFT", -ICON_GAP, 0)
        end
        row.icon:SetSize(iconSize, iconSize)
        row.icon:SetTexture(icon(run.map))
        row.icon:Show()
    end
    ui.LayoutTable(t, stride, TOP_GAP)
    t.rule = t.rule or t:CreateTexture(nil, "ARTWORK")
    t.rule:SetColorTexture(accent[1], accent[2], accent[3], .55)
    t.rule:SetPoint("TOPLEFT", t, "TOPLEFT", 0, -(TOP_GAP + t.size + ROW_GAP / 2 - 1))
    t.rule:SetSize(t.width, 1)
    t.height = TOP_GAP + #runs * stride + t.size + ICON_PAD
    t:SetSize(t.width, t.height)
    ui.Embed(ui.Active(), t)
end

function Instances.Tooltip()
    local tip, runs = ns.Tip, history()
    local c = Instances.Colour()
    tip:AddDoubleLine(L.INSTANCE_TITLE, Instances.Text(), 1, 1, 1, c[1], c[2], c[3])
    runTable(runs, GetServerTime())
    if runs.blockedUntil then tip:AddLine(L.INSTANCE_UNKNOWN, 1, .68, .14) end
    tip:Show()
end

-- Visits belong to a character, the rolling list to the account. A map ID
-- identifies a dungeon but cannot distinguish a fresh run from a corpse run.
local function visits()
    local char = ns.CharDB()
    char.instanceVisits = char.instanceVisits or {}
    return char.instanceVisits
end

-- SavedVariables do not preserve shared tables across character and
-- account files. A stable ID also distinguishes same-second entries.
local function attach(runs, visit, run)
    runs.serial = (runs.serial or 0) + 1
    visit.id, run.id, run.loot = runs.serial, runs.serial, newLoot()
    return run
end

local function record(visit, map, at, copy)
    local runs = history()
    runs.blockedUntil = nil
    -- A successful new entry is stronger evidence than an older estimate.
    while #runs >= LIMIT do table.remove(runs, 1) end
    local run = attach(runs, visit, { at = at, name = visit.name, map = map })
    runs[#runs + 1] = run
    visit.copy = copy
    if #runs == LIMIT and enabled() and S("dataBarInstanceWarn") then
        ns.Print(L.INSTANCE_LAST, clock(runs[1].at + HOUR - GetServerTime()))
    end
    return run
end

local function findRun(visit, reload)
    local runs = history()
    for i = #runs, 1, -1 do
        local run = runs[i]
        if visit.id and run.id == visit.id then return run end
        -- A reload inside a 1.34.0 run can update "seen" on leaving the
        -- world. Resume the latest matching entry without counting it again.
        if reload and not visit.id and not run.id and run.name == visit.name and run.at <= visit.seen then
            return attach(runs, visit, run)
        end
    end
end

local events = CreateFrame("Frame")
local probes = { "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_REGEN_ENABLED" }
local function watch(on)
    for _, event in ipairs(probes) do
        if on then events:RegisterEvent(event) else events:UnregisterEvent(event) end
    end
end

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
        current.run = record(visit, current.map, current.at, id)
        ns.DataBar.UpdateStats()
    end
    settle()
    visit.copy = id
end

local function leave()
    if not current then return end
    settle()
    current.visit.seen = GetServerTime()
    current = nil
    watch(false)
end

local function zone(login, reload)
    if not GetInstanceInfo then return end
    leave()
    local now, known = GetServerTime(), visits()
    Instances.Tick(login or reload)
    if login or reload then resumePrices() end
    for map, visit in pairs(known) do
        if now - visit.seen >= HOUR and not reload then known[map] = nil end
    end
    local name, kind, _, _, _, _, _, map = GetInstanceInfo()
    if kind ~= "party" or not map or map == 0 then return end
    local visit, run = known[map]
    if not visit then
        visit = { name = name }
        known[map] = visit
        if not reload then run = record(visit, map, now) end
    else
        run = findRun(visit, reload)
        if run then run.map = map end
    end
    visit.seen = now
    current = { map = map, visit = visit, at = now, run = run }
    if visit.copy then current.pending = newLoot() end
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

for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT",
    "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, a, b)
    if event == "PLAYER_ENTERING_WORLD" then zone(a, b)
    elseif event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then leave()
    elseif event == "CHAT_MSG_LOOT" or event == "CHAT_MSG_MONEY" then collect(event, a)
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        if not secret(b) and b ~= false then received(a) end
    elseif event == "CHAT_MSG_SYSTEM" then message(a)
    elseif event == "UI_ERROR_MESSAGE" then message(b)
    elseif event == "NAME_PLATE_UNIT_ADDED" then observe(a)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then observe("mouseover")
    else observe("target") end
end)
