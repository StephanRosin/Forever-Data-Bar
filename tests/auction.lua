return function(ns, M, check)
    local A, D, S = ns.Auction, ns.DataBar, ns.Settings
    local oldDB, oldItem, oldRealm, oldFaction = ForeverDataBarDB, C_Item, M.state.realm, M.state.faction
    local function layout()
        return { dataBarRepsCompact = true, dataBarCurrencyCompact = true, dataBarRepsColumn = 1, dataBarCurrencyColumn = 1 }
    end
    ForeverDataBarDB = layout()
    ForeverDataBarDB.themeSets = { FROST = layout() }
    S.KeepForExisting()
    S.PlacePricesOnce()
    check("prices join compact parts", S.Get("dataBarAuctionColumn"), 1)
    check("prices join stored themes", ForeverDataBarDB.themeSets.FROST.dataBarAuctionColumn, 1)
    S.Set("dataBarAuctionColumn", 4)
    S.PlacePricesOnce()
    check("player placement survives reload", S.Get("dataBarAuctionColumn"), 4)
    M.state.realm, M.state.faction = "Test", "Alliance"
    local part = D.frame.parts.AUCTION
    check("hidden without source", part:IsShown(), false)
    ForeverLootFinderDB = {}
    D.UpdateStats()
    check("enabled without configuration", part:IsShown(), true)
    check("short label", part.text:GetText(), ns.L.DATABAR_PART_AUCTION)
    S.Set("dataBarAuctionIconOnly", true)
    check("icon alone", part.text:GetText(), "")
    local names = { [1] = "Mooncloth Bag", [2] = "Mooncloth", [3] = "Rune.thread" }
    local requested = {}
    C_Item = setmetatable({
        GetItemNameByID = function(id) return names[id] end,
        GetItemIconByID = function() return 134400 end,
        GetItemQualityByID = function() return 1 end,
        RequestLoadItemDataByID = function(id) requested[id] = true end,
    }, { __index = oldItem })
    local click = part:GetScript("OnClick")
    click(part, "LeftButton")
    local f = ForeverDataBarPrices
    check("scan hint", f.message:GetText(), ns.L.AUCTION_SCAN)
    f:Hide()
    local focused
    function f.edit:SetFocus() focused = true end
    function f.edit:ClearFocus() focused = false end
    ForeverLootFinderDB.prices = { ["Test-Alliance"] = { items = { [14342] = 55000, [14155] = 78000 } } }
    local cold = A.Index()
    check("cold search before first load", A.Search(cold, "mooncloth")[1], 14342)
    check("partial names only from active scan", #A.Search(cold, "mooncl"), 2)
    check("no requests for catalog items", #cold.queue, 0)
    check("catalog display without client cache", A.Name(14342), "Mooncloth")
    check("no catalog copy in saved variables", ns.AccountDB().auctionNames[14342], nil)
    check("no matching price outside scan", A.Price(14138), nil)
    local scan = { at = time() - 900, items = { [1] = 9900, [2] = 11122, [3] = 1, [4] = 1000 } }
    ForeverLootFinderDB.prices = { ["Test-Alliance"] = scan, ["Test-Horde"] = { items = { [2] = 800 } } }
    local money, age = A.Price(2)
    check("correct faction and price", money, 11122)
    check("scan age", age, ns.L.AUCTION_MIN:format(15))
    click(part, "LeftButton")
    check("focus outside combat", focused, true)
    M.state.combat = true
    M.Fire("PLAYER_REGEN_DISABLED")
    check("combat releases keyboard", focused, false)
    f:Hide()
    click(part, "LeftButton")
    check("opens in combat", f:IsShown(), true)
    check("no automatic focus in combat", focused, false)
    local oldSecret = issecretvalue
    issecretvalue = function(v) return v == "item:123" end
    check("secret link ignored", A.LinkID("item:123"), nil)
    issecretvalue = oldSecret
    local function search(text)
        f.edit:SetText(text)
        f.edit:GetScript("OnTextChanged")(f.edit, true)
    end
    search(" MOONcloth ")
    check("exact match first", f.rows[1].id, 2)
    check("partial match", f.rows[2].id, 1)
    search("e.")
    check("plain substring", f.rows[1].id, 3)
    search("ü")
    check("one UTF-8 character does not search", f.rows[1].id, nil)
    search("|cff0070dd|Hitem:2:0:0|h[Mooncloth]|h|r")
    check("link", f.rows[1].id, 2)
    check("uncached requested", requested[4], true)
    names[4] = "Moonstone"
    M.Fire("ITEM_DATA_LOAD_RESULT", 4, true)
    search("moon")
    check("late name", f.rows[3].id, 4)
    local function toggle(i)
        local row = f.rows[i]
        row:GetScript("OnClick")(row)
    end
    toggle(1)
    toggle(2)
    check("two favorites", #A.Favorites(), 2)
    scan.items[2] = nil
    click(part, "RightButton")
    check("favorite missing from scan kept", f.rows[1].id, 2)
    check("no stale price", f.rows[1].cells[2]:GetText(), "—")
    toggle(1)
    check("one-click removal", A.Favorites()[1], 1)
    check("undo available", f.undo:IsShown(), true)
    f.undo:GetScript("OnClick")()
    check("undo restores position", A.Favorites()[1], 2)
    scan.items = { [3] = 501 }
    f:GetScript("OnUpdate")(f, 0.3)
    search("moon")
    check("replacement scan drops old names", f.rows[1].id, nil)
    f:Hide()
    part:GetScript("OnEnter")(part)
    check("favorites reserve tooltip rows", GameTooltip:NumLines() > 4, true)
    part:GetScript("OnLeave")(part)
    M.state.combat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    ForeverLootFinderDB = nil
    local api = { GetAuctionPriceByItemID = function(_, id) if id == 2 then return 222 end end,
        GetAuctionAgeByItemID = function() return 3 end }
    Auctionator = { API = { v1 = api }, Database = { db = { ["2"] = {}, ["i:2:10"] = {} } } }
    local index = A.Index()
    check("auctionator index", #A.Search(index, "moon"), 1)
    money, age = A.Price(2)
    check("auctionator price", money, 222)
    check("auctionator age", age, ns.L.AUCTION_DAYS:format(3))
    Auctionator.Database = nil
    check("ID works without access to index", A.Search(A.Index(), "2")[1], 2)
    api.GetAuctionPriceByItemID = function() error("unavailable") end
    check("API error signaled", select(3, A.Price(2)), ns.L.AUCTION_FAILED)
    S.Set("dataBarAuction", false)
    check("can be disabled", part:IsShown(), false)
    S.Reset()
    check("favorites preserved on reset", #A.Favorites(), 2)
    Auctionator, ForeverDataBarDB, C_Item, M.state.realm, M.state.faction = nil, oldDB, oldItem, oldRealm, oldFaction
    S.Changed(nil)
end
