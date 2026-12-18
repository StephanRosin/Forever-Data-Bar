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
    check("oldest run determines timer", slot.text:GetText(), "5/5 · 56:00")
    check("fifth run chat warning", #M.chat, messages + 1)
    GetCursorPosition = function() return (g:GetLeft() + slot.from + 1) * g:GetEffectiveScale(), 0 end
    g:GetScript("OnEnter")(g)
    tick(241)
    check("tooltip in sync", GameTooltip._lines[1], ns.L.INSTANCE_TITLE .. "|" .. slot.text:GetText())
    check("time until first free entry", GameTooltip._lines[3], "Dungeon 10|55:59")
    check("one row per visit", GameTooltip:NumLines(), 7)
    tick(3600)
    check("oldest run expires after an hour", slot.text:GetText(), "4/5")
    check("tooltip drops expired row", GameTooltip:NumLines(), 6)
    tick(3601)
    check("one ready message", #M.chat, messages + 2)
    tick(3840)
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
    messages = #M.chat
    zone(12000, nil, nil, true)
    check("no stale notification on login", #M.chat, messages)
    check("no stale runs on login", #runs, 0)
    M.Fire("CHAT_MSG_SYSTEM", TRANSFER_ABORT_TOO_MANY_INSTANCES)
    tick(15600)
    check("unknown lockout ages out", g:IsShown(), false)
    check("no guessed ready chat", #M.chat, messages)

    GetInstanceInfo, UnitGUID, issecretvalue = realInfo, realGUID, realSecret
    M.state.serverTime = realTime
    C_SpellBook.IsSpellKnown, C_Item.GetItemCount = realKnown, realCount
    INSTANCE_RESET_SUCCESS, TRANSFER_ABORT_TOO_MANY_INSTANCES = realReset, realLimit
    db.instanceRuns, char.instanceVisits, char.timed = oldRuns, oldVisits, oldTimed
    D.UpdateStats()
end
