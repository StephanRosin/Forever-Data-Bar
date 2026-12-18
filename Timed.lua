local ADDON, ns = ...
local L = ns.L

--[[---------------------------------------------------------------------------
Timed.lua -- crafts with a long cooldown (WoW: Forever 1.60.1 spell tables):
mooncloth, the transmutes (one shared cooldown), iron to gold, mithril to
truesilver, the salt shaker and the legacy talent Dedicated Study (a skill
point a day in the lowest profession). Only those this character can make: a recipe
it knows (the spell book, or seen learned in its profession window), the salt
shaker in the bags. Keep known recipes and the last readable cooldown ends
per character. The hearthstone shares the clock and the stored ends.
-----------------------------------------------------------------------------]]
local Timed = {}
ns.Timed = Timed

local GCD = 1.5   -- a shorter cooldown is the global one, not the craft's
-- A cooldown started before the computer's last boot comes with its start 2^32 ms
-- (49.7 days) too late: GetTime() counts from the boot and the client wraps.
local WRAP = 2 ^ 32 / 1000
-- What each spell makes (SpellEffect.EffectItemType, build 1.60.1.71037): its icon is the entry's.
Timed.MAKES = { [18560] = 14342, [17187] = 12360, [1317279] = 251290, [17559] = 7078, [17560] = 7076,
    [17561] = 7080, [17562] = 7082, [17563] = 7080, [17564] = 12808, [17565] = 7076, [17566] = 12803,
    [22430] = 17967, [11479] = 3577, [11480] = 6037 }
local TRANSMUTES = { 17187, 1317279, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, 22430 }
-- key: where its end is kept; art: the bar's own icon (dataBarOwnIcons).
Timed.LIST = {
    { key = "MOONCLOTH", art = "TimedMooncloth", prof = "TAILORING", spells = { 18560 } },
    { key = "TRANSMUTE", art = "TimedTransmute", prof = "ALCHEMY", spells = TRANSMUTES, label = "TIMED_TRANSMUTE" },
    { key = "GOLD", art = "TimedGold", prof = "ALCHEMY", spells = { 11479 } },             -- Iron to Gold
    { key = "TRUESILVER", art = "TimedTruesilver", prof = "ALCHEMY", spells = { 11480 } }, -- Mithril to Truesilver
    { key = "SALT", art = "TimedSalt", prof = "LEATHERWORKING", item = 15846, makes = 15409 }, -- Salt Shaker
    -- Dedicated Study (SpellCooldowns: category 23 h): no profession, no recipe; cast from the bar.
    { key = "STUDY", art = "TimedStudy", spells = { 1225469 }, cast = true },
}
-- The last slot belongs only to the bar, never to a profession or spell.
Timed.SLOTS = { unpack(Timed.LIST) }
Timed.SLOTS[#Timed.SLOTS + 1] = ns.Instances
Timed.IDS = {}
for i, e in ipairs(Timed.LIST) do
    if e.cast then Timed.CAST_INDEX = i end
    for _, id in ipairs(e.spells or {}) do Timed.IDS[id] = true end
end

local function seen()
    local char = ns.CharDB()
    char.timed = char.timed or {}
    return char.timed
end

function Timed.Learn(id) if Timed.IDS[id] then seen()[id] = true end end

local function knows(id)
    return seen()[id] or (C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id)) or false
end

-- Seconds left, 0 when ready; nil while the game keeps it secret.
function Timed.Left(start, duration, gcd)
    if issecretvalue and (issecretvalue(start) or issecretvalue(duration)) then return nil end
    if not start or start == 0 or not duration or duration <= (gcd or GCD) then return 0 end
    local now = GetTime()
    if start > now then start = start - WRAP end
    return math.max(0, start + duration - now)
end

-- The spell of an entry this character knows (true for the salt shaker in the bags), else nil.
function Timed.Can(e)
    -- Guarded as Currencies.lua: early in a session (and in the tests) some C_ tables are partial.
    if e.item then return C_Item and C_Item.GetItemCount and (C_Item.GetItemCount(e.item) or 0) > 0 or nil end
    if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
    for _, id in ipairs(e.spells) do if knows(id) then return id end end
end

-- When each entry is ready again (server time), from the last reading the game answered:
-- in combat and in a battleground cooldowns come secret or empty, which read as "ready".
local function ends()
    local char = ns.CharDB()
    char.timedUntil = char.timedUntil or {}
    return char.timedUntil
end

-- Seconds left by read() out of combat, kept under key; else the kept end counting down (nil: none).
-- "Ready" never cuts a running end short: these cooldowns do not end early, an empty answer is a lie.
function Timed.Kept(key, read, maxDuration)
    local now = GetServerTime()
    local left = not InCombatLockdown() and read() or nil
    local saved = ends()
    local t = saved[key]
    -- Older versions saved wrapped hearthstone ends. Even weeks later, an end
    -- beyond the full cooldown is impossible. Repair it before the combat fallback.
    if maxDuration and t and t - now > maxDuration then
        t = t - WRAP
        saved[key] = t
    end
    if left == 0 and t and t > now then left = nil end
    if left then
        saved[key] = now + left
        return left
    end
    return t and math.max(0, t - now) or nil
end

local function read(e)
    if e.item then
        local start, duration = C_Container.GetItemCooldown(e.item)
        return Timed.Left(start, duration)
    end
    local cd = C_Spell.GetSpellCooldown(Timed.Can(e))
    if not cd then return 0 end
    return Timed.Left(cd.startTime, cd.duration)
end

-- Seconds left on an entry it can make (0: ready; nil: never read).
function Timed.EntryLeft(e) return Timed.Kept(e.key, function() return read(e) end) end

-- Opens its profession on the recipe (as Blizzard's recipe tracker does); not the salt shaker, not in combat.
function Timed.Open(e)
    if e.item or not e.prof or InCombatLockdown() then return false end
    local id = Timed.Can(e)
    if not (id and C_TradeSkillUI and C_TradeSkillUI.OpenRecipe) then return false end
    if not ProfessionsFrame and ProfessionsFrame_LoadUI then ProfessionsFrame_LoadUI() end
    C_TradeSkillUI.OpenRecipe(id)
    return true
end

function Timed.Name(e)
    if e.item then return C_Item.GetItemNameByID(e.item) or ("item:" .. e.item) end
    local id = Timed.Can(e)
    return e.label and L[e.label] or C_Spell.GetSpellName(id) or ("spell:" .. id)
end

-- The icon of what it makes (the transmutes: of the first one known, Arcanite before the elements);
-- a spell that makes nothing: its own.
function Timed.Icon(e)
    local id = Timed.Can(e)
    local item = e.makes or Timed.MAKES[id]
    if item then return C_Item.GetItemIconByID and C_Item.GetItemIconByID(item) or 134400 end   -- the question mark
    return C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) or 134400
end

-- "Ready", "2d 23h", "5h 12m", "40m": short, for the bar.
function Timed.Text(left)
    if left == nil then return "?" end
    if left <= 0 then return L.DATABAR_HEARTH_READY end
    local d, h, m = math.floor(left / 86400), math.floor(left % 86400 / 3600), math.floor(left % 3600 / 60)
    if d > 0 then return L.DUR_D:format(d) .. " " .. L.DUR_H:format(h) end
    if h > 0 then return L.DUR_H:format(h) .. " " .. L.DUR_M:format(m) end
    return m > 0 and L.DUR_M:format(m) or L.DUR_LESS
end

-- Every entry this character can make, in LIST order.
function Timed.Shown()
    local list = {}
    for _, e in ipairs(Timed.LIST) do if Timed.Can(e) then list[#list + 1] = e end end
    return list
end

-- This character's crafts of a profession (its key, as ns.Data): { name, left } in LIST order.
function Timed.For(prof)
    local out = {}
    for _, e in ipairs(Timed.Shown()) do
        if e.prof == prof then out[#out + 1] = { name = Timed.Name(e), left = Timed.EntryLeft(e) } end
    end
    return out
end
