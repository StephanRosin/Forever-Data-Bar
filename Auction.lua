local ADDON, ns = ...
local L = ns.L
local Auction = {}
ns.Auction = Auction
local MAX_ITEM_ID = 2147483647

local function Secret(value)
    return issecretvalue and issecretvalue(value)
end

local function API()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if api and type(api.GetAuctionPriceByItemID) == "function" then return api end
end

function Auction.Available()
    return API() ~= nil or type(ForeverLootFinderDB) == "table"
end

-- Auctionator v1 exposes prices and age, but no list of items. Only enumerate
-- numeric keys in its active database. A missing index still permits ID lookups.
local function Source()
    local api = API()
    local keys = api and Auctionator.Database and Auctionator.Database.db
    if type(keys) ~= "table" then keys = nil end
    if api and keys and next(keys) then return keys, api end
    local prices = ForeverLootFinderDB and ForeverLootFinderDB.prices
    local scan = type(prices) == "table" and prices[(GetRealmName() or "?") .. "-" .. (UnitFactionGroup("player") or "?")]
    if type(scan) == "table" and type(scan.items) == "table" then return scan.items, nil, scan.at end
    return keys, api
end

local function Age(at)
    if type(at) ~= "number" then return "—" end
    local seconds = math.max(0, time() - at)
    if seconds < 3600 then return L.AUCTION_MIN:format(math.floor(seconds / 60)) end
    if seconds < 86400 then return L.AUCTION_HOURS:format(math.floor(seconds / 3600)) end
    return L.AUCTION_DAYS:format(math.floor(seconds / 86400))
end

function Auction.SourceText()
    local _, api, at = Source()
    if api then return "Auctionator" end
    return "Forever Loot Finder" .. (at and "  ·  " .. Age(at) or "")
end

function Auction.Price(id)
    local keys, api, at = Source()
    local price, age
    if api then
        local ok, value = pcall(api.GetAuctionPriceByItemID, ADDON, id)
        if not ok or Secret(value) then return nil, "!", L.AUCTION_FAILED end
        price = value
        if price and api.GetAuctionAgeByItemID then
            local read, days = pcall(api.GetAuctionAgeByItemID, ADDON, id)
            if read and not Secret(days) and type(days) == "number" then
                age = days == 0 and L.AUCTION_TODAY or L.AUCTION_DAYS:format(days)
            end
        end
    else
        price, age = keys and keys[id], Age(at)
    end
    if type(price) ~= "number" or price <= 0 then return nil, "—" end
    return price, age or "—"
end

function Auction.Favorites()
    local db = ns.AccountDB()
    db.auctionFavorites = db.auctionFavorites or {}
    return db.auctionFavorites
end

function Auction.ToggleFavorite(id)
    local fav = Auction.Favorites()
    for i, saved in ipairs(fav) do
        if id == saved then table.remove(fav, i); return i end
    end
    fav[#fav + 1] = id
end

-- Cache names in the client's language. Only IDs in the current scan are
-- searchable. Neither prices nor the other addon's database are copied.
local function Names()
    local db, locale = ns.AccountDB(), GetLocale()
    if not db.auctionNames or db.auctionNames.locale ~= locale then db.auctionNames = { locale = locale } end
    return db.auctionNames
end

-- Build the active locale's table on first use. Keep it out of SavedVariables.
local catalog
local function Catalog()
    if not catalog then
        catalog = ns.LoadAuctionNames and ns.LoadAuctionNames() or {}
        ns.LoadAuctionNames = nil
    end
    return catalog
end

function Auction.Name(id)
    local names = Names()
    local name = names[id] or Catalog()[id]
    if name then return name end
    name = C_Item.GetItemNameByID(id)
    if not Secret(name) and name then names[id] = name; return name end
    return "item:" .. id
end

local lower = strlower or string.lower
local function Remember(index, id, name)
    index.names[id] = name
    index.words[id] = lower(name)
end

function Auction.Index()
    local keys, api = Source()
    local known = Catalog()
    local index = { keys = keys, names = Names(), words = {}, queue = {}, waiting = {}, missing = api and not keys }
    for key in pairs(keys or {}) do
        local id = tonumber(key)
        if id and id > 0 and id <= MAX_ITEM_ID and id == math.floor(id) then
            local name = index.names[id] or known[id]
            if name then index.words[id] = lower(name) else index.queue[#index.queue + 1] = id end
        end
    end
    return index
end

-- Small batches for names outside the bundled catalog. Never query the item API in the text search.
local BATCH, REQUESTS = 250, 12
function Auction.Advance(index)
    local requests = 0
    for _ = 1, math.min(BATCH, #index.queue) do
        local id = table.remove(index.queue)
        local name = C_Item.GetItemNameByID(id)
        if not Secret(name) and name then
            Remember(index, id, name)
        else
            index.waiting[id] = true
            C_Item.RequestLoadItemDataByID(id)
            requests = requests + 1
            if requests >= REQUESTS then break end
        end
    end
end

function Auction.Loaded(index, id, ok)
    if Secret(id) or Secret(ok) or not index.waiting[id] then return end
    index.waiting[id] = nil
    local name = ok and C_Item.GetItemNameByID(id)
    if not Secret(name) and name then Remember(index, id, name) end
    return true
end

function Auction.HasNewScan(index)
    return index.keys ~= Source()
end

function Auction.LinkID(text)
    if Secret(text) or type(text) ~= "string" then return end
    local id = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$") or "")
    if id and id > 0 and id <= MAX_ITEM_ID then return id end
end

function Auction.Search(index, text)
    local id = Auction.LinkID(text)
    if id then
        if C_Item.DoesItemExistByID and not C_Item.DoesItemExistByID(id) then return {} end
        return { id }
    end
    local query = lower(text:match("^%s*(.-)%s*$"))
    -- Two UTF-8 characters, even when the first one has several bytes.
    if not query:find("^[^\128-\191][\128-\191]*[^\128-\191]") then return Auction.Favorites(), true end
    local results = {}
    for item, word in pairs(index.words) do
        if word:find(query, 1, true) then results[#results + 1] = item end
    end
    table.sort(results, function(a, b)
        local x, y = index.words[a], index.words[b]
        if x == y then return a < b end
        if x == query or y == query then return x == query end
        return x < y
    end)
    return results
end
