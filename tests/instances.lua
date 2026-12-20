-- Simulate transitions between the world and dungeon copies on two characters.
return function(ns, M, check)
    local realInfo, realGUID, realSecret = GetInstanceInfo, UnitGUID, issecretvalue
    local realCursor, realTime = GetCursorPosition, M.state.serverTime
    local realKnown, realCount = C_SpellBook.IsSpellKnown, C_Item.GetItemCount
    local realReset, realLimit = INSTANCE_RESET_SUCCESS, TRANSFER_ABORT_TOO_MANY_INSTANCES
    local db, char = ns.AccountDB(), ns.CharDB()
    local oldRuns, oldVisits, oldTimed = db.instanceRuns, char.instanceVisits, char.timed
    local runs, base, guid = {}, GetServerTime()
    db.instanceRuns, char.instanceVisits, char.timed = runs, {}, {}
    INSTANCE_RESET_SUCCESS = "%s has been reset."
    TRANSFER_ABORT_TOO_MANY_INSTANCES = "Too many instances."
    UnitGUID = function(unit) if unit ~= "player" then return guid end end
    issecretvalue = function(v) return v == "secret" end
    C_SpellBook.IsSpellKnown = function() return false end
    C_Item.GetItemCount = function() return 0 end

    local D, set = ns.DataBar, ns.Settings.Set
    local g = D.frame.parts.TIMED
    local slot = g.slots[#ns.Timed.SLOTS]
    local function zone(time, map, kind, login, reload)
        M.state.serverTime = base + time
        M.Fire("PLAYER_LEAVING_WORLD")
        guid = nil
        GetInstanceInfo = function()
            return "Dungeon " .. (map or 0), kind or (map and "party" or "none"), nil, nil, nil, nil, nil, map
        end
        M.Fire("PLAYER_ENTERING_WORLD", login, reload)
    end
    local function creature(time, map, copy)
        M.state.serverTime = base + time
        guid = ("Creature-0-42-%d-%d-1234-0001"):format(map, copy)
        M.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    end
    local function tick(time)
        M.state.serverTime = base + time
        M.ticker()
    end
    zone(0, 1, "raid")
    zone(0, 2, "pvp")
    zone(0, 3, "party", false, true)
    check("raid, PvP and reload do not count", #runs, 0)
    check("no empty counter", g:IsShown(), false)
    zone(0, 10)
    check("shown without professions", g:IsShown() and slot.icon:IsShown(), true)
    check("first entry", slot.text:GetText(), "1/5")
    check("green", slot.text._textColor[2], 1)
    guid = "secret"
    M.Fire("PLAYER_TARGET_CHANGED")
    creature(1, 11, 1)
    check("ignore secrets and creatures from other maps", char.instanceVisits[10].copy, nil)
    creature(2, 10, 1)
    zone(3, 10, "party", false, true)
    creature(4, 10, 1)
    zone(5)
    M.Fire("CHAT_MSG_SYSTEM", "Dungeon 10 cannot be reset.")
    zone(6, 10)
    creature(7, 10, 1)
    check("same copy after reload or wipe", #runs, 1)
    zone(8)
    zone(60, 10)
    creature(80, 10, 2)
    check("leader reset detected via creature", #runs, 2)
    check("entry time, not first NPC time", runs[2] and runs[2].at, base + 60)
    zone(90)
    M.Fire("CHAT_MSG_SYSTEM", "Dungeon 10 has been reset.")
    check("reset alone is not a run", #runs, 2)
    zone(120, 10)
    check("confirmed reset on next entry", #runs, 3)
    zone(121)
    ForeverDataBarChar = {}
    zone(180, 10, "party", true)
    check("different character, shared counter", slot.text:GetText(), "4/5")
    check("amber", slot.text._textColor[2], .68)
    check("switching themes preserves runs", ns.Themes.META.instanceRuns, true)
    zone(181)
    ForeverDataBarChar = char
    local messages = #M.chat
    zone(240, 20)
    check("red at five", slot.text._textColor[2], .32)
    check("first last exit determines timer", slot.text:GetText(), "5/5 · 56:08")
    check("fifth run chat warning", #M.chat, messages + 1)
    GetCursorPosition = function() return (g:GetLeft() + slot.from + 1) * g:GetEffectiveScale(), 0 end
    g:GetScript("OnEnter")(g)
    tick(241)
    check("tooltip in sync", GameTooltip._lines[1], ns.L.INSTANCE_TITLE .. "|" .. slot.text:GetText())
    local grid = ns.Instances.Tables[GameTooltip]
    local header, first = grid.rows[1], grid.rows[2]
    check("heading, visits and total", grid.count, 7)
    check("dungeon header", header.name:GetText(), ns.L.INSTANCE_DUNGEON)
    check("loot header", header.middle:GetText(), ns.L.INSTANCE_LOOT)
    check("time header", header.value:GetText(), ns.L.INSTANCE_FREE_IN)
    check("first dungeon", first.name:GetText(), "Dungeon 10")
    check("no loot yet", first.middle:GetText(), "0g")
    check("time until first free entry", first.value:GetText(), "56:07")
    check("dungeon names align with heading", first.name._points.TOPLEFT[3], header.name._points.TOPLEFT[3])
    check("room for icon", first.name._points.TOPLEFT[3] > first.icon:GetWidth(), true)
    check("loot values align right with heading", first.middle._points.TOPRIGHT[3], header.middle._points.TOPRIGHT[3])
    check("countdowns align right with heading", first.value._points.TOPRIGHT[3], header.value._points.TOPRIGHT[3])
    check("timer has separate column", header.middle._points.TOPRIGHT[3] <= -header.value:GetStringWidth(), true)
    check("unknown dungeon uses generic icon", first.icon._texture, "Interface\\LFGFrame\\LFGIcon-Dungeon")
    local width = grid.width
    runs[5].loot.money = 9999999
    tick(242)
    check("room for gold, silver and copper without shifting columns", grid.width, width)
    runs[5].loot.money = 123459999
    tick(243)
    local last = grid.rows[6]
    check("five digit gold visible", last.middle:GetText(), "12345g 99s 99c")
    check("table grows with large amounts", grid.width > width, true)
    local amountLeft = grid.width + last.middle._points.TOPRIGHT[3] - last.middle:GetStringWidth()
    check("amount stays clear of longest name", amountLeft > grid.inset + grid.wName, true)
    check("large amount aligned with heading", last.middle._points.TOPRIGHT[3], header.middle._points.TOPRIGHT[3])
    check("active copy has no countdown", last.value:GetText(), ns.L.INSTANCE_ACTIVE)
    zone(244)
    tick(245)
    check("countdown begins on exit", last.value:GetText(), "59:59")
    tick(3600)
    check("entry anniversary does not free slot", slot.text:GetText(), "5/5 · 00:08")
    check("no early announcement", #M.chat, messages + 1)
    tick(3608)
    check("slot expires one hour after last exit", slot.text:GetText(), "4/5")
    check("tooltip drops expired row", grid.count, 6)
    check("expired icon hidden", grid.rows[6].icon:IsShown(), false)
    tick(3609)
    check("one ready message", #M.chat, messages + 2)
    tick(3844)
    check("last entry hides cooldown", g:IsShown(), false)
    check("last entry hides tooltip", GameTooltip:IsShown(), false)
    g:GetScript("OnLeave")(g)
    GetCursorPosition = realCursor

    zone(3850)
    M.Fire("UI_ERROR_MESSAGE", 1, TRANSFER_ABORT_TOO_MANY_INSTANCES)
    check("missing visits mean unknown time", slot.text:GetText(), "5/5 · ?")
    check("no invented entries", #runs, 0)
    zone(3900, 30)
    check("admitted to a new instance", slot.text:GetText(), "1/5")
    set("dataBarTimedInstances", false)
    check("option hides counter", g:IsShown(), false)
    zone(3950, 31)
    check("keeps tracking while hidden", #runs, 2)
    set("dataBarTimedInstances", true)
    set("dataBarInstanceWarn", false)
    set("dataBarInstanceReady", false)
    messages = #M.chat
    for i = 32, 34 do zone(4000 + i, i) end
    check("warning disabled", #M.chat, messages)
    tick(7500)
    check("ready disabled", #M.chat, messages)
    set("dataBarInstanceWarn", nil)
    set("dataBarInstanceReady", nil)
    zone(7510, 35)
    M.state.serverTime = base + 7515
    M.Fire("PLAYER_LOGOUT")
    messages = #M.chat
    zone(12000, nil, nil, true)
    check("no stale notification on login", #M.chat, messages)
    check("no stale runs on login", #runs, 0)
    M.Fire("CHAT_MSG_SYSTEM", TRANSFER_ABORT_TOO_MANY_INSTANCES)
    tick(15600)
    check("unknown lockout ages out", g:IsShown(), false)
    check("no guessed ready chat", #M.chat, messages)

    -- The only extra text per row is our estimated loot value. No party
    -- member's drops, craft results, trades or general money changes.
    local oldItem, oldAuctions, oldFinder = C_Item, Auctionator, ForeverLootFinderDB
    local single, multi = LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE
    local oldCurrency = C_CurrencyInfo
    local vendors = { [11] = 100, [12] = 100, [13] = 100, [14] = 0, [15] = 50, [16] = 300 }
    local prices = { [11] = 114, [12] = 115, [13] = 180, [14] = 40, [16] = 10000, [17] = 400 }
    local requested = {}
    C_Item = setmetatable({
        GetItemInfo = function(id)
            if not vendors[id] then return end
            return "Item", nil, nil, nil, nil, nil, nil, nil, nil, nil, vendors[id], nil, nil, id == 16 and 1 or 0
        end,
        RequestLoadItemDataByID = function(id) requested[id] = true end,
    }, { __index = oldItem })
    Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return prices[id] end } } }
    local function drop(id, qty)
        local link = "|cnIQ1:|Hitem:" .. id .. ":0:0:0|h[Example]|h|r"
        M.Fire("CHAT_MSG_LOOT", "You receive loot: " .. link .. (qty and "x" .. qty or "") .. ".")
    end
    local function row(i)
        GameTooltip:ClearLines()
        ns.Instances.Tooltip()
        return grid.rows[1 + i].middle:GetText()
    end
    zone(16000, 40)
    creature(16001, 40, 7)
    local run = runs[1]
    M.Fire("CHAT_MSG_LOOT", "Friend receives loot: |Hitem:11|h[Item]|h.")
    M.Fire("CHAT_MSG_LOOT", "You create: |Hitem:11|h[Item]|h.")
    M.Fire("CHAT_MSG_LOOT", "secret")
    M.Fire("CHAT_MSG_MONEY", "secret")
    M.Fire("PLAYER_MONEY")
    check("other loot ignored", next(run.loot.items), nil)
    check("no non-loot gold", run.loot.money, 0)
    M.Fire("CHAT_MSG_MONEY", "Your share of the loot is 1 Gold, 2 Silver, 3 Copper.")
    M.Fire("CHAT_MSG_MONEY", "You loot 5 Copper")
    check("own share plus solo coins", run.loot.money, 10208)
    drop(11)
    drop(12, 3)
    drop(12)
    drop(13)
    drop(14)
    drop(15)
    drop(16)
    local items = run.loot.items
    check("14%: vendor", items[11].price, 100)
    check("15% exactly: auction", items[12].price, 115)
    check("stack and another drop", items[12].count, 4)
    check("over 15%: auction", items[13].price, 180)
    check("zero vendor with an auction quote", items[14].price, 40)
    check("no auction data", items[15].price, 50)
    check("bind on pickup sells to vendor", items[16].price, 300)
    check("only the sum in the loot column", row(1), "1g 13s 38c")
    check("time beside the value", first.value:GetText(), ns.L.INSTANCE_ACTIVE)
    check("only heading, one run and total", grid.count, 3)
    zone(16002, 40, "party", false, true)
    M.Fire("CHAT_MSG_MONEY", "You loot 1 Silver")
    check("reload before probing: still visible", row(1), "1g 14s 38c")
    creature(16003, 40, 7)
    check("reload continues same copy", run.loot.money, 10308)
    zone(16004)
    drop(11)
    M.Fire("CHAT_MSG_MONEY", "You loot 1 Gold")
    check("outside money ignored", run.loot.money, 10308)
    check("outside items ignored", items[11].count, 1)
    zone(16005, 40)
    drop(17, 2)
    check("requests missing vendor data", requested[17], true)
    creature(16006, 40, 8)
    check("leader reset: early drops belong to new run", runs[2].loot.items[17].count, 2)
    check("previous run intact", items[17], nil)
    prices[17] = 99999
    zone(16007)
    vendors[17] = 200
    M.Fire("ITEM_DATA_LOAD_RESULT", 17, true)
    M.Fire("GET_ITEM_INFO_RECEIVED", 17, true)
    check("late vendor data uses original quote only once", runs[2].loot.items[17].price, 400)
    check("history shows delayed valuation", row(2), "8s")
    M.Fire("CHAT_MSG_SYSTEM", "Dungeon 40 has been reset.")
    zone(16008, 40)
    set("dataBarTimedInstances", false)
    LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Ihr erbeutet: %s.", "Ihr erbeutet: %2$dx %1$s."
    C_CurrencyInfo = { GetCoinText = function(copper)
        if copper >= 10000 then return copper / 10000 .. " Gold" end
        if copper >= 100 then return copper / 100 .. " Silber" end
        return copper .. " Kupfer"
    end }
    M.Fire("CHAT_MSG_LOOT", "Ihr erbeutet: 2x |Hitem:15|h[Beute]|h.")
    M.Fire("CHAT_MSG_MONEY", "Ihr erbeutet 12 Silber, 4 Kupfer.")
    check("localized drops, reversed placeholders", runs[3].loot.items[15].count, 2)
    check("localized money and hidden counter", runs[3].loot.money, 1204)
    set("dataBarTimedInstances", nil)
    LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
    M.Fire("CHAT_MSG_LOOT", "You receive loot: |cnIQ1:|Hitem:15|h[Cloth]|h|rx3")
    M.Fire("CHAT_MSG_LOOT", "You receive loot: |cnIQ1:|Hitem:15|h[Cloth]|h|r")
    check("Forever messages without punctuation", runs[3].loot.items[15].count, 6)
    local legacy = { at = base + 16009, name = "Dungeon 41" }
    runs[4] = legacy
    char.instanceVisits[41] = { name = legacy.name, seen = legacy.at + 1 }
    zone(16010, 41, "party", false, true)
    drop(18)
    check("upgrade in a dungeon resumes the existing row", #runs, 4)
    check("upgrade keeps old countdown", legacy.loot.items[18].count, 1)
    vendors[18] = 99
    zone(16011, 41, "party", false, true)
    check("uncached price resumes on reload", legacy.loot.items[18].price, 99)
    C_CurrencyInfo, LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = oldCurrency, single, multi
    C_Item, Auctionator, ForeverLootFinderDB = oldItem, oldAuctions, oldFinder
    zone(16012, 209)
    runs[1] = { at = runs[1].at, name = "Earlier visit" }
    check("older rows without loot remain distinct from zero", row(1), "—")
    check("record instance ID for the icon", runs[5].map, 209)
    check("Zul'Farrak uses the client spelling", grid.rows[6].icon._texture, "Interface\\LFGFrame\\LFGIcon-ZulFarak")
    zone(16013, 3065)
    row(5)
    check("Hall of Thanes uses a Forever icon", grid.rows[6].icon._texture, "Interface\\Icons\\INV_Hammer_04")
    GameTooltip:ClearLines()
    check("table hidden on clear", grid:IsShown(), false)
    zone(16014)
    GameTooltip:Hide()

    -- Fresh account. The hour counter and the lifetime statistics have
    -- different lifetimes, but share one identity for each dungeon copy.
    runs = {}
    db.instanceRuns, char.instanceVisits = runs, {}
    zone(20000, 230)
    creature(20000, 230, 1)
    M.Fire("CHAT_MSG_MONEY", "You loot 1 Gold")
    local rows, live = ns.Instances.Statistics()
    check("no history during first visit", #rows, 0)
    check("no hourly rate at zero seconds", live.rate, nil)
    GetCursorPosition = function() return (g:GetLeft() + slot.from + 1) * g:GetEffectiveScale(), 0 end
    g:GetScript("OnClick")(g, "LeftButton")
    local window = M.byName.ForeverDataBarDungeons
    check("left click opens dungeon statistics", window:IsShown(), true)
    check("first run has live panel", window.live:IsShown(), true)
    check("no completed runs yet", window.empty:IsShown(), true)
    tick(20300)
    check("live lockout timer", window.live.fields[2][2]:GetText(), ns.L.INSTANCE_ACTIVE)
    check("open window counts time inside", window.live.fields[3][2]:GetText(), "05:00")
    check("current hourly rate", window.live.fields[5][2]:GetText(), "12g")
    g:GetScript("OnClick")(g, "LeftButton")
    check("click again closes window", window:IsShown(), false)
    local module, messagesBefore = ns.InstanceWindow, #M.chat
    ns.InstanceWindow = nil
    tick(20300)
    SlashCmdList.FOREVERDATABAR("dungeons")
    check("old cached TOC gives restart hint", #M.chat, messagesBefore + 1)
    ns.InstanceWindow = module
    GetCursorPosition = realCursor
    zone(20300)
    zone(20420, 230)
    creature(20421, 230, 1)
    zone(20520, 230, "party", false, true)
    creature(20521, 230, 1)
    tick(20720)
    rows, live = ns.Instances.Statistics()
    check("wipe and reload still one active run", #rows, 0)
    check("outside time excluded", live.seconds, 600)
    check("hourly rate based on time in instance", live.rate, 60000)
    zone(20720)
    M.Fire("CHAT_MSG_SYSTEM", "Dungeon 230 has been reset.")
    zone(20730, 230)
    M.Fire("CHAT_MSG_MONEY", "You loot 5 Gold")
    row(1)
    check("active run highlighted, not previous copy", grid.rows[3].name._textColor[1], ns.Themes.Accent()[1])
    check("previous run in normal text colour", first.name._textColor[1], D.TextColour("dataBar")[1])
    check("footer is last", grid.rows[4].name:GetText(), ns.L.GOLD_TOTAL)
    check("sum counts both copies once", grid.rows[4].middle:GetText(), "6g")
    rows, live = ns.Instances.Statistics()
    check("current run does not alter past record", rows[1].best, 10000)
    check("reset starts fresh clock", live.seconds, 0)
    zone(22530)
    rows = ns.Instances.Statistics()
    check("one row per dungeon", #rows, 1)
    check("reset yields two separate runs", rows[1].count, 2)
    check("mean time per visit", rows[1].duration, 1200)
    check("mean value per visit", rows[1].average, 30000)
    check("rate weighted by time", rows[1].rate, 90000)
    check("most valuable run", rows[1].best, 50000)
    zone(22540, 36)
    M.Fire("CHAT_MSG_MONEY", "You loot 100 Gold")
    zone(22600)
    rows = ns.Instances.Statistics()
    check("earliest lockout before more profitable dungeon", rows[1].map, 230)
    check("earliest of two lockouts", rows[1].remaining, "28:40")
    check("second dungeon is more profitable", rows[2].rate > rows[1].rate, true)
    SlashCmdList.FOREVERDATABAR("dungeons")
    check("window orders by timer before profit", window.rows[2].cells[1]:GetText(), "Dungeon 230")
    check("window displays next slot", window.rows[2].cells[2]:GetText(), "28:40")
    SlashCmdList.FOREVERDATABAR("dungeons")
    row(1)
    check("tooltip starts with earliest timer", first.value:GetText(), "28:40")
    check("tooltip keeps later higher value last", grid.rows[4].name:GetText(), "Dungeon 36")
    check("all visible drops", grid.rows[5].middle:GetText(), "106g")
    tick(24320)
    row(1)
    check("total drops expired run", grid.rows[4].middle:GetText(), "105g")
    rows = ns.Instances.Statistics()
    check("next slot of same map", rows[1].remaining, "30:10")
    check("expired run still in stats", rows[1].count, 2)
    tick(26130)
    rows = ns.Instances.Statistics()
    check("active lockout ahead of historical dungeon", rows[1].map, 36)
    check("no invented lockout in archive", rows[2].remaining, nil)
    tick(26200)
    check("lockouts expired", #runs, 0)
    check("no item lists in archive", runs.recent, nil)
    check("archived once", runs.totals[230].count, 2)
    check("record survives expiry", runs.totals[230].best, 50000)
    SlashCmdList.FOREVERDATABAR("dungeons")
    check("statistics accessible without a lockout", window:IsShown(), true)
    check("live strip hidden outside dungeon", window.live:IsShown(), false)
    check("archive sorted by name", window.rows[2].cells[1]:GetText(), "Dungeon 230")
    check("archive record shown", window.rows[2].cells[7]:GetText(), "5g")
    zone(27000, 209)
    creature(27001, 209, 12)
    tick(30610)
    check("active run over an hour still holds a slot", #runs, 1)
    M.Fire("CHAT_MSG_MONEY", "You loot 2 Gold")
    zone(30620)
    zone(30700, 209)
    creature(30700, 209, 12)
    M.Fire("CHAT_MSG_MONEY", "You loot 1 Gold")
    tick(30800)
    rows, live = ns.Instances.Statistics()
    check("long run resumes without a new slot", #runs, 1)
    check("still tracking after one hour", live.value, 30000)
    check("duration over one hour", window.live.fields[3][2]:GetText(), "1:02:00")
    zone(30800)
    tick(34220)
    check("earlier exit no longer releases slot", #runs, 1)
    tick(34400)
    check("last exit releases long run", #runs, 0)
    tick(34500)
    check("long run archived once", runs.totals[209].count, 1)
    check("long run excludes corpse run", runs.totals[209].seconds, 3720)
    for map = 100, 107 do
        runs.totals[map] = { name = "Dungeon " .. map, count = 1, seconds = 20, value = 45, best = 45 }
    end
    tick(34501)
    check("pagination available", window.next:IsShown(), true)
    window.next:GetScript("OnClick")()
    check("page two", window.pages:GetText(), "2 / 2")
    check("page two hides spare rows", window.rows[5]:IsShown(), false)
    window:GetScript("OnMouseWheel")(window, 1)
    check("scroll back", window.page, 1)
    window.close:GetScript("OnClick")()
    check("close statistics", window:IsShown(), false)
    GameTooltip:ClearLines()
    GameTooltip:Hide()

    -- Five consecutive Zul'Farrak visits with quick resets. Run one
    -- lasted 10:18, so the old estimate was early by exactly 10:18.
    runs = {}
    db.instanceRuns, char.instanceVisits = runs, {}
    local start = 40000
    for i, times in ipairs({ { 0, 618 }, { 626, 1298 }, { 1305, 1828 }, { 1836, 2354 }, { 2361, 2864 } }) do
        zone(start + times[1], 209)
        M.Fire("CHAT_MSG_MONEY", "You loot 1 Gold")
        zone(start + times[2])
        M.Fire("CHAT_MSG_SYSTEM", "Dungeon 209 has been reset.")
    end
    messages = #M.chat
    tick(start + 3600)
    check("ZF still full an hour after entering", slot.text:GetText(), "5/5 · 10:18")
    M.Fire("SYSMSG", TRANSFER_ABORT_TOO_MANY_INSTANCES)
    check("known denial keeps countdown", slot.text:GetText(), "5/5 · 10:18")
    check("no premature free-slot message", #M.chat, messages)
    -- Upgrade from 1.35.0 after the premature expiry and an entry refusal.
    local old = table.remove(runs, 1)
    runs.recent = { [old.id] = old }
    runs.blockedUntil = base + start + 7200
    zone(start + 3841, nil, nil, true)
    tick(start + 3841)
    check("restored slot explains old refusal", slot.text:GetText(), "5/5 · 06:17")
    check("slot restored in expiry order", runs[1], old)
    check("no duplicate after upgrade", runs.recent, nil)
    row(1)
    check("restored loot counted once", grid.rows[7].middle:GetText(), "5g")
    tick(start + 4217)
    check("one second before first exit anniversary", slot.text:GetText(), "5/5 · 00:01")
    tick(start + 4218)
    check("first ZF slot opens", slot.text:GetText(), "4/5")
    check("one ready message on actual boundary", #M.chat, messages + 1)
    rows = ns.Instances.Statistics()
    check("next timer based on second exit", rows[1].remaining, "11:20")
    check("restored run not duplicated in stats", rows[1].count, 5)
    M.Fire("SYSMSG", TRANSFER_ABORT_TOO_MANY_INSTANCES)
    check("screen message overrides incomplete local count", slot.text:GetText(), "5/5 · ?")
    zone(47000)
    M.Fire("UI_ERROR_POPUP", 1, TRANSFER_ABORT_TOO_MANY_INSTANCES)
    check("popup denial recognised", slot.text:GetText(), "5/5 · ?")

    -- Resuming the earliest copy changes the order. A later GUID can
    -- still reveal a leader reset instead of a re-entry.
    zone(48000, 230)
    creature(48001, 230, 1)
    zone(48010)
    zone(48020, 36)
    zone(48040)
    zone(48060, 230)
    creature(48061, 230, 1)
    row(1)
    check("other copy frees first on re-entry", first.name:GetText(), "Dungeon 36")
    check("re-entered copy goes last", grid.rows[3].value:GetText(), ns.L.INSTANCE_ACTIVE)
    zone(48100)
    rows = ns.Instances.Statistics()
    check("new exit reorders stats", rows[1].map, 36)
    check("re-entered dungeon has full hour", rows[2].remaining, "60:00")
    zone(48120, 230)
    creature(48121, 230, 2)
    check("leader reset keeps previous exit", runs[2].left, base + 48100)
    check("leader reset takes a third slot", #runs, 3)
    zone(48130)
    tick(51640)
    check("oldest exit is retired first", runs[1].map, 230)
    check("previous copy still occupies a slot", #runs, 2)
    GameTooltip:ClearLines()
    GameTooltip:Hide()

    GetInstanceInfo, UnitGUID, issecretvalue = realInfo, realGUID, realSecret
    M.state.serverTime = realTime
    C_SpellBook.IsSpellKnown, C_Item.GetItemCount = realKnown, realCount
    INSTANCE_RESET_SUCCESS, TRANSFER_ABORT_TOO_MANY_INSTANCES = realReset, realLimit
    db.instanceRuns, char.instanceVisits, char.timed = oldRuns, oldVisits, oldTimed
    D.UpdateStats()
end
