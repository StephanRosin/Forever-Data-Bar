return function(ns, M, check, near)
    local Data, Settings = ns.Data, ns.Settings
    local oldFaction, oldMap = M.state.faction, C_Map
    local function hint(key, cap, faction)
        M.state.faction = faction
        GameTooltip._lines = {}
        ns.Tip:SetOwner(ns.DataBar.frame, "ANCHOR_TOPLEFT")
        ns.Training.AddTooltip({ key = key, rank = cap, maxRank = cap })
        return table.concat(GameTooltip._lines, "\n")
    end
    local function contains(tip, text)
        return tip:find(text, 1, true) ~= nil
    end
    -- Check a known destination for each side even when the map is unavailable.
    C_Map = nil
    local expected = {
        ALCHEMY = { "Lilyssia Nightbreeze", "Yelmak", "Ainethil", "Doctor Herbert Halsey", "Kylanna Windwhisper", "Rogvar" },
        BLACKSMITHING = { "Therum Deepforge", "Snarl", "Bengus Deepforge", "Saru Steelfury", "Brikk Keencraft", "Brikk Keencraft" },
        ENCHANTING = { "Lucan Cordell", "Godan", "Kitta Firewind", "Hgarth", "Annora", "Annora" },
        ENGINEERING = { "Lilliam Sparkspindle", "Nogg", "Springspindle Fizzlegear", "Roxxik", "Buzzek Bracketswing", "Buzzek Bracketswing" },
        LEATHERWORKING = { "Simon Tanner", "Karolek", "Telonis", "Una", "Drakk Stonehand", "Hahrana Ironhide" },
        TAILORING = { "Sellandus", "Magar", "Georgio Bolero", "Josef Gregorian", "Timothy Worthington", "Daryl Stack" },
        FIRST_AID = { "Shaina Fuller", "Arnok", "Deneb Walker", "Balai Lok'Wein", "Gustaf VanHowzen", "Gregory Victor" },
        COOKING = { "Stephen Ryback", "Zamja", "Shandrina", "Wulan", "Dirge Quikcleave", "Dirge Quikcleave" },
        FISHING = { "Arnold Leland", "Lumak", "Old Man Heming", "Old Man Heming", "Nat Pagle", "Nat Pagle" },
        MINING = { "Gelman Stonehand", "Makaru" },
        HERBALISM = { "Tannysa", "Jandi" },
        SKINNING = { "Maris Granger", "Thuwd" },
    }
    for key, names in pairs(expected) do
        for i, cap in ipairs({ 75, 150, 225 }) do
            for side, faction in ipairs({ "Alliance", "Horde" }) do
                local label = key .. " " .. cap .. " " .. faction
                local tip = hint(key, cap, faction)
                local offset = #names == 2 and 0 or (i - 1) * 2
                local target, other = names[offset + side], names[offset + 3 - side]
                check(label .. " destination", contains(tip, target), true)
                if target ~= other then check(label .. " no enemy", contains(tip, other), false) end
                check(label .. " next cap", contains(tip, tostring(cap + 75)), true)
                if i > 1 and (key == "FIRST_AID" or key == "COOKING" or key == "FISHING") then
                    local title = ns.L[(i == 2 and "TIP_BOOK_" or "TIP_QUEST_") .. key]
                    check(label .. " title", contains(tip, title), true)
                end
            end
        end
        check(key .. " final cap", hint(key, 300, "Alliance"), "")
    end
    check("unknown faction does not guess", hint("FIRST_AID", 225, nil), "")
    check("Uldaman instructions", contains(hint("ENCHANTING", 225, "Horde"), "scorpids"), true)
    check("Hyjal also teaches Artisan", contains(hint("ENGINEERING", 225, "Alliance"), "Kaylaena"), true)
    check("Shurome also teaches Artisan", contains(hint("ALCHEMY", 225, "Horde"), "Shurome"), true)
    check("no pulse for an unknown profession", ns.Training.Pending({ key = "UNKNOWN", rank = 75, maxRank = 75 }), false)

    local language = ns.Locale.Setting()
    ns.Locale.Set("deDE")
    check("German book", contains(hint("COOKING", 150, "Horde"), "Expertenkochbuch"), true)
    check("German location", contains(hint("FIRST_AID", 150, "Alliance"), "Burg Stromgarde, Arathihochland"), true)
    ns.Locale.Set("esES")
    check("Spanish Alliance quest", contains(hint("FIRST_AID", 225, "Alliance"), "Atenciones médicas"), true)
    check("Spanish Horde quest", contains(hint("FIRST_AID", 225, "Horde"), "La selección"), true)
    ns.Locale.Set("frFR")
    check("French vendor", contains(hint("FISHING", 150, "Horde"), "Vieil Heming"), true)
    ns.Locale.Set(language)

    local oldRealm = M.state.realm
    M.state.realm = "TrainingTest"
    local function book(key)
        return hint(key, 150, "Alliance")
    end
    check("no AH row without a source", contains(book("FIRST_AID"), ns.L.TIP_TRAIN_AH), false)
    local scan = { at = time() - 900, items = { [16084] = 15726, [16072] = 9900, [16083] = 502 } }
    ForeverLootFinderDB = { prices = { ["TrainingTest-Alliance"] = scan } }
    for key, price in pairs({ FIRST_AID = 15726, COOKING = 9900, FISHING = 502 }) do
        local tip = book(key)
        check(key .. " AH price", contains(tip, ns.Auction.Money(price)), true)
        check(key .. " price age", contains(tip, ns.L.AUCTION_MIN:format(15)), true)
        check(key .. " other faction", contains(hint(key, 150, "Horde"), ns.L.TIP_TRAIN_AH), false)
        check(key .. " no price on quests", contains(hint(key, 225, "Alliance"), ns.L.TIP_TRAIN_AH), false)
    end
    local api = {
        GetAuctionPriceByItemID = function(_, id) if id == 16084 then return 18888 end end,
        GetAuctionAgeByItemID = function() return 0 end,
    }
    Auctionator = { API = { v1 = api } }
    check("Auctionator preferred for each book", contains(book("FIRST_AID"), ns.Auction.Money(18888)), true)
    check("today's Auctionator price", contains(book("FIRST_AID"), ns.L.AUCTION_TODAY), true)
    check("missing item falls back to local scan", contains(book("COOKING"), ns.Auction.Money(9900)), true)
    scan.items[16072] = 0
    check("hide non-positive AH price", contains(book("COOKING"), ns.L.TIP_TRAIN_AH), false)
    api.GetAuctionPriceByItemID = function() error("unavailable") end
    M.state.realm = "Other"
    check("no price on API failure and wrong realm", contains(book("FIRST_AID"), ns.L.TIP_TRAIN_AH), false)
    check("seller still visible on failure", contains(book("FIRST_AID"), "Deneb Walker"), true)
    ForeverLootFinderDB, Auctionator, M.state.realm = nil, nil, oldRealm

    C_Map = {
        GetBestMapForUnit = function() return 1429 end,
        GetPlayerMapPosition = function() return { x = 0.434, y = 0.655 } end,
        GetWorldPosFromMapPos = function(map, pos)
            if map == 1457 then return 1, { x = 0.434, y = 0.655 } end
            if map == 1416 then error("unavailable map") end
            return 0, pos
        end,
    }
    local sorted = hint("FIRST_AID", 75, "Alliance")
    check("nearby trainer first", sorted:match("\n([^|]+)|"), "Michelle Belle")
    check("never sort by distance across continents", contains(sorted, "Dannelor"), false)
    C_Map.GetPlayerMapPosition = function() error("restricted map") end
    check("map fallback keeps listed order", hint("FIRST_AID", 75, "Alliance"):match("\n([^|]+)|"), "Shaina Fuller")
    C_Map, M.state.faction = oldMap, oldFaction

    local bar = ns.DataBar
    local aid, cook = bar.frame.profs[3], bar.frame.profs[4]
    local function rank(index, value, cap)
        local skill = M.state.skills[index]
        skill[4], skill[7] = value, cap
        Data.Refresh()
    end
    local function hover(b)
        GameTooltip._lines = {}
        b:GetScript("OnEnter")(b)
        local text = table.concat(GameTooltip._lines, "\n")
        b:GetScript("OnLeave")(b)
        return text
    end
    Settings.Set("dataBarSkillUps", false)
    rank(5, 75, 150)
    check("rank 75 with room left", ns.Training.Pending(aid.data), false)
    rank(5, 150, 150)
    rank(6, 150, 150)
    local pulse = aid.outline:GetScript("OnUpdate")
    check("simultaneous pulses", pulse and cook.outline:GetScript("OnUpdate") == pulse, true)
    local alpha, time = aid.outline:GetAlpha(), M.state.time
    M.state.time = time + 0.45
    pulse(aid.outline)
    check("alpha changes with time", near(alpha, aid.outline:GetAlpha()), false)
    M.state.time = time
    local tip = hover(aid)
    check("book seller and coordinates", contains(tip, "Deneb Walker|27.0 / 58.8"), true)
    check("first hover hides the pulse", aid.outline:IsShown(), false)
    check("no running animation after hover", aid.outline:GetScript("OnUpdate"), nil)
    check("other pulse still running", cook.outline:GetScript("OnUpdate"), pulse)
    Data.Refresh()
    check("still acknowledged after refresh", aid.outline:IsShown(), false)
    check("second hover keeps guidance", hover(aid), tip)
    local saved = ForeverDataBarChar
    ForeverDataBarChar = {}
    check("another character gets a reminder", ns.Training.Pending(aid.data), true)
    ForeverDataBarChar = saved
    rank(5, 150, 225)
    check("training raises the cap and clears the book", contains(hover(aid), "Deneb Walker"), false)
    rank(5, 225, 225)
    check("new cap pulses again", aid.outline:GetScript("OnUpdate"), pulse)
    ns.Crafts.activeLine = aid.skillLine
    bar.UpdateProfOutline()
    check("quest visible on open profession", contains(hover(aid), "Triage"), true)
    check("active outline remains steady", aid.outline:IsShown() and aid.outline:GetAlpha(), 1)
    check("active animation stops", aid.outline:GetScript("OnUpdate"), nil)
    ns.Crafts.activeLine = nil
    bar.UpdateProfOutline()
    check("close after hover", aid.outline:IsShown(), false)
    rank(5, 150, 150)
    check("earlier threshold stays acknowledged", aid.outline:IsShown(), false)
    rank(6, 300, 300)
    check("final cap never pulses", cook.outline:IsShown(), false)
    rank(5, 300, 375)
    rank(6, 150, 225)
    ns.CharDB().trainingSeen = nil
    Settings.Set("dataBarSkillUps", nil)
end
