local ADDON, ns = ...

--[[---------------------------------------------------------------------------
Crafts.lua -- recipes that still give skill points and whose materials are in
the bags, per profession (dataBarSkillUps, on by default).

The game tells a recipe's difficulty and materials only for the profession
whose window is open, so each one is read when its window shows and kept per
character (ForeverDataBarChar.crafts[skillLine][recipeID] = { n = name,
d = difficulty, t = maxTrivialLevel, r = { itemID, count, itemID, count, ... } }).
Only recipes that still give points are kept; one seen grey is dropped, and
one is left out once the rank reaches its maxTrivialLevel. Seen recipes are
merged, never cleared: the window's filters may hide some.
The bar never opens a profession itself (that would taint Blizzard's window).
-----------------------------------------------------------------------------]]
local Crafts = {}
ns.Crafts = Crafts

Crafts.TRIVIAL = 3          -- Enum.TradeskillRelativeDifficulty.Trivial: no more points
local BASIC = 1             -- Enum.CraftingReagentType.Basic: the materials
local SCAN_DELAY = 0.3      -- TRADE_SKILL_LIST_UPDATE comes in bursts

-- The skill line of the open window, as GetProfessionInfo names it. Forever
-- answers GetBaseProfessionInfo with professionID 0, so the child and the
-- first recipe's profession are asked too, by id and else by name.
local function knownLine(id)
    if type(id) ~= "number" or id == 0 or type(GetProfessions) ~= "function" then return nil end
    for _, index in pairs({ GetProfessions() }) do
        if select(7, GetProfessionInfo(index)) == id then return id end
    end
end

function Crafts.OpenLine(firstRecipe)
    local api = C_TradeSkillUI
    local infos = {}
    local function read(fn, ...)
        if not fn then return end
        local ok, info = pcall(fn, ...)
        if ok and type(info) == "table" then infos[#infos + 1] = info end
    end
    read(api.GetBaseProfessionInfo)
    read(api.GetChildProfessionInfo)
    if firstRecipe then read(api.GetProfessionInfoByRecipeID, firstRecipe) end
    for _, info in ipairs(infos) do
        local line = knownLine(info.parentProfessionID) or knownLine(info.professionID)
        if line then return line end
    end
    for _, info in ipairs(infos) do
        for _, name in ipairs({ info.parentProfessionName or "", info.professionName or "" }) do
            local line = name ~= "" and ns.Data.ProfessionInfo(name)
            if line then return line end
        end
    end
end

local function store()
    local char = ns.CharDB()
    char.crafts = char.crafts or {}
    return char.crafts
end

-- Whether this profession was ever read.
function Crafts.Known(skillLine) return skillLine ~= nil and store()[skillLine] ~= nil end

local function ownProfession(api)
    return api and not (api.IsNPCCrafting and api.IsNPCCrafting())
        and not (api.IsTradeSkillLinked and api.IsTradeSkillLinked())
        and not (api.IsTradeSkillGuild and api.IsTradeSkillGuild())
        and not (api.IsTradeSkillGuildMember and api.IsTradeSkillGuildMember())
end

-- Reads the open profession window into the store; true when it did.
function Crafts.Scan()
    local api = C_TradeSkillUI
    if not (ownProfession(api) and api.GetFilteredRecipeIDs and api.GetRecipeInfo) then return false end
    local ids = api.GetFilteredRecipeIDs() or {}
    if #ids == 0 then return false end
    local skillLine = Crafts.OpenLine(ids[1])
    if not skillLine then return false end
    local list = store()[skillLine] or {}
    for _, id in ipairs(ids) do
        local okInfo, info = pcall(api.GetRecipeInfo, id)
        if okInfo and type(info) == "table" and info.learned then ns.Timed.Learn(id) end
        if okInfo and type(info) == "table" and info.learned and info.relativeDifficulty then
            if info.relativeDifficulty >= Crafts.TRIVIAL then
                list[id] = nil
            else
                local reagents = {}
                local okSchematic, schematic = pcall(api.GetRecipeSchematic, id, false)
                for _, slot in ipairs(okSchematic and type(schematic) == "table" and schematic.reagentSlotSchematics or {}) do
                    local first = slot.reagents and slot.reagents[1]
                    if slot.reagentType == BASIC and first and first.itemID then
                        reagents[#reagents + 1] = first.itemID
                        reagents[#reagents + 1] = slot.quantityRequired or 1
                    end
                end
                list[id] = { n = info.name, d = info.relativeDifficulty, t = info.maxTrivialLevel, r = reagents }
            end
        end
    end
    store()[skillLine] = list
    return true
end

local function count(itemID)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    return fn and fn(itemID) or 0
end

-- How often the bags hold the materials for one recipe.
function Crafts.Times(reagents)
    local times
    for i = 1, #reagents, 2 do
        local n = math.floor(count(reagents[i]) / math.max(1, reagents[i + 1]))
        times = times and math.min(times, n) or n
    end
    return times or 0
end

-- The recipes of a profession that give points at this rank and can be made
-- now: { name, difficulty, times }, hardest first.
function Crafts.SkillUps(skillLine, rank)
    local list = {}
    for _, r in pairs(skillLine and store()[skillLine] or {}) do
        local times = (r.t and rank and rank >= r.t) and 0 or Crafts.Times(r.r)
        if times > 0 then list[#list + 1] = { name = r.n or "?", difficulty = r.d, times = times } end
    end
    table.sort(list, function(a, b)
        if a.difficulty ~= b.difficulty then return a.difficulty < b.difficulty end
        return a.name < b.name
    end)
    return list
end

-- Selection follows the actual crafting page, not the last bar click. Switching
-- to the overview can hide this page without closing the trade skill.
local watchedPage, queued

local function setActive(line)
    if Crafts.activeLine == line then return end
    Crafts.activeLine = line
    ns.DataBar.UpdateProfOutline()
end

local function clearActive()
    queued = false
    setActive(nil)
end

local function refreshActive()
    if not queued then return end
    queued = false
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    if page and page ~= watchedPage then
        page:HookScript("OnHide", clearActive)
        page:HookScript("OnShow", Crafts.QueueSelection)
        watchedPage = page
    end
    local api = C_TradeSkillUI
    if not (page and page:IsVisible() and ownProfession(api)) then return setActive(nil) end
    local line = Crafts.OpenLine()
    if not line and api.GetFilteredRecipeIDs then
        local ids = api.GetFilteredRecipeIDs()
        if ids and ids[1] then line = Crafts.OpenLine(ids[1]) end
    end
    setActive(line)
end

-- Blizzard may still be loading its frame when TRADE_SKILL_SHOW arrives.
function Crafts.QueueSelection()
    if queued then return end
    queued = true
    C_Timer.After(0, refreshActive)
end

local pending
local events = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "TRADE_SKILL_CLOSE", "BAG_UPDATE_DELAYED" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event)
    if event == "TRADE_SKILL_CLOSE" then return clearActive() end
    if event ~= "BAG_UPDATE_DELAYED" then Crafts.QueueSelection() end
    if not ns.Settings.Get("dataBarSkillUps") then return end
    if event == "BAG_UPDATE_DELAYED" then
        if ns.DataBar then ns.DataBar.UpdateProfessions() end
    elseif not pending then
        pending = true
        C_Timer.After(SCAN_DELAY, function()
            pending = false
            if Crafts.Scan() and ns.DataBar then ns.DataBar.UpdateProfessions() end
        end)
    end
end)
