local ADDON, ns = ...
local L = ns.L

--[[---------------------------------------------------------------------------
Timed.lua -- long cooldowns for known spells and carried items. Keep learned
recipes and the last readable cooldown ends per character. The hearthstone
shares the clock and the stored ends.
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
-- ItemEffect, 1.60.1.71542: category 2467 (4 h), regular devices first, then the three-charge trinkets.
local TRANSPORTERS = {
    18986, 18984, 260823,    -- Gadgetzan, Everlook, Mt. Hyjal
    260819, 260820, 260821,  -- same destinations
}
-- key: where its end is kept; art: the bar's own icon (dataBarOwnIcons).
Timed.LIST = {
    { key = "MOONCLOTH", art = "TimedMooncloth", prof = "TAILORING", spells = { 18560 } },
    { key = "TRANSMUTE", art = "TimedTransmute", prof = "ALCHEMY", spells = TRANSMUTES, label = "TIMED_TRANSMUTE" },
    { key = "GOLD", art = "TimedGold", prof = "ALCHEMY", spells = { 11479 } },             -- Iron to Gold
    { key = "TRUESILVER", art = "TimedTruesilver", prof = "ALCHEMY", spells = { 11480 } }, -- Mithril to Truesilver
    { key = "SALT", art = "TimedSalt", prof = "LEATHERWORKING", items = { 15846 }, makes = 15409 }, -- Salt Shaker
    -- Dedicated Study (SpellCooldowns: category 23 h): no profession, no recipe; cast from the bar.
    { key = "STUDY", art = "TimedStudy", spells = { 1225469 }, cast = true },
    { key = "TRANSPORTER", art = "TimedTransporter", prof = "ENGINEERING", teleport = true, items = TRANSPORTERS, label = "TIMED_TRANSPORTERS" },
    -- These two have their own item cooldowns outside category 2467.
    { key = "NEW_AVALON", art = "TimedNewAvalon", prof = "ENGINEERING", teleport = true, items = { 238781 } },
    { key = "WORMHOLE", art = "TimedWormhole", prof = "ENGINEERING", teleport = true, items = { 287960 } },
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

local function carried(id)
    return C_Item and C_Item.GetItemCount and (C_Item.GetItemCount(id) or 0) > 0
end

-- The first carried item or known spell, else nil. A second item needs a picker.
function Timed.Can(e)
    if e.items then
        local first
        for _, id in ipairs(e.items) do
            if carried(id) then
                if first then return first, true end
                first = id
            end
        end
        return first
    end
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

-- Any member may report the shared cooldown. An empty reading on another
-- device must not hide a running timer or turn a secret into "ready".
local function itemLeft(items)
    local longest, unknown = 0, false
    for _, id in ipairs(items) do
        if carried(id) then
            local start, duration = C_Container.GetItemCooldown(id)
            local left = Timed.Left(start, duration)
            if left == nil then unknown = true
            elseif left > longest then longest = left end
        end
    end
    if unknown and longest == 0 then return nil end
    return longest
end

local function read(e)
    if e.items then return itemLeft(e.items) end
    local cd = C_Spell.GetSpellCooldown(Timed.Can(e))
    if not cd then return 0 end
    return Timed.Left(cd.startTime, cd.duration)
end

-- Seconds left on a visible entry (0: ready; nil: never read).
function Timed.EntryLeft(e) return Timed.Kept(e.key, function() return read(e) end) end

-- Only recipes can open a profession window.
function Timed.Open(e)
    if e.items or not e.prof or InCombatLockdown() then return false end
    local id = Timed.Can(e)
    if not (id and C_TradeSkillUI and C_TradeSkillUI.OpenRecipe) then return false end
    if not ProfessionsFrame and ProfessionsFrame_LoadUI then ProfessionsFrame_LoadUI() end
    C_TradeSkillUI.OpenRecipe(id)
    return true
end

function Timed.ItemName(id) return C_Item.GetItemNameByID(id) or ("item:" .. id) end
function Timed.ItemIcon(id) return C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or 134400 end

local function carriedItems(e)
    local devices = {}
    for _, id in ipairs(e.items) do if carried(id) then devices[#devices + 1] = id end end
    return devices
end

-- A shared timer with multiple devices gets a heading and one tooltip row per device.
function Timed.Name(e)
    if e.items then
        local devices = carriedItems(e)
        if #devices > 1 then return L[e.label], devices end
        return Timed.ItemName(devices[1] or e.items[1])
    end
    local id = Timed.Can(e)
    return e.label and L[e.label] or C_Spell.GetSpellName(id) or ("spell:" .. id)
end

-- The icon of what it makes (the transmutes: of the first one known, Arcanite before the elements);
-- a spell that makes nothing: its own.
function Timed.Icon(e)
    local id = Timed.Can(e)
    local item = e.makes or (e.items and id) or Timed.MAKES[id]
    if item then return Timed.ItemIcon(item) end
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

-- Every available cooldown, in LIST order.
function Timed.Shown()
    local list = {}
    for _, e in ipairs(Timed.LIST) do if Timed.Can(e) then list[#list + 1] = e end end
    return list
end

-- A profession's cooldowns (its key, as ns.Data): { name, left } in LIST order.
function Timed.For(prof)
    local out = {}
    for _, e in ipairs(Timed.LIST) do
        if e.prof == prof and Timed.Can(e) then out[#out + 1] = { name = Timed.Name(e), left = Timed.EntryLeft(e) } end
    end
    return out
end

-- SecureTemplates equips a trinket from the bags instead of using it. Ask
-- for an explicit equip click even when it is the only device carried.
local TRINKET_ONE, TRINKET_TWO = 13, 14
local function needsEquip(id)
    if id == 260819 or id == 260820 or id == 260821 then
        return not GetInventoryItemID or (GetInventoryItemID("player", TRINKET_ONE) ~= id
            and GetInventoryItemID("player", TRINKET_TWO) ~= id)
    end
    return C_Item.IsEquippableItem and C_Item.IsEquippableItem(id) and not C_Item.IsEquippedItem(id)
end

function Timed.DirectItem(e)
    local id, multiple = Timed.Can(e)
    if id and not multiple and not needsEquip(id) then return id end
end

-- Keep secure children off the movable bar. Only the clicked row may use an
-- item. The visibility driver can close the picker even during lockdown.
local picker
local PAD, ROW, ICON, GAP = 7, 26, 20, 7
local ACTION_GAP = 20

function Timed.ClosePicker()
    if picker and not InCombatLockdown() then picker:Hide() end
end

local function makePicker()
    picker = CreateFrame("Frame", "ForeverDataBarTeleporters", UIParent)
    picker:Hide()
    picker:SetFrameStrata("DIALOG")
    picker:SetClampedToScreen(true)
    picker:EnableMouse(true)
    picker.rows = {}
    ns.Style.Fill(picker, "panel")
    ns.Style.Border(picker)
    RegisterStateDriver(picker, "visibility", "[combat] hide")
    picker:RegisterEvent("GLOBAL_MOUSE_DOWN")
    picker:RegisterEvent("BAG_UPDATE_DELAYED")
    picker:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    picker:SetScript("OnEvent", function(self, event)
        if not self:IsShown() then return end
        if event == "GLOBAL_MOUSE_DOWN" and (self:IsMouseOver() or
            (self.owner:IsMouseOver() and ns.DataBar.SlotAt(self.owner) == self.index)) then return end
        Timed.ClosePicker()
    end)
end

local function pickerRow(i)
    local row = CreateFrame("Button", nil, picker, "SecureActionButtonTemplate")
    row:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    row:SetAttribute("type", "item")
    row:SetPoint("TOPLEFT", picker, "TOPLEFT", PAD, -PAD - (i - 1) * ROW)
    row:SetHeight(ROW)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("LEFT", 3, 0)
    row.label = ns.Style.Text(row, 13, "text")
    row.label:SetPoint("LEFT", row.icon, "RIGHT", GAP, 0)
    row.action = ns.Style.Text(row, 12, "accent")
    row.action:SetPoint("RIGHT", -4, 0)
    row:SetScript("PostClick", function(_, _, down) if not down then Timed.ClosePicker() end end)
    picker.rows[i] = row
    return row
end

function Timed.TogglePicker(owner, index, e)
    if InCombatLockdown() then return end
    if picker and picker:IsShown() and picker.index == index then return Timed.ClosePicker() end
    local devices = carriedItems(e)
    if #devices == 0 then return end
    if not picker then makePicker() end
    picker.owner, picker.index = owner, index
    ns.Tooltip.HideFor(owner)
    local width = 0
    for i, id in ipairs(devices) do
        local row = picker.rows[i] or pickerRow(i)
        row:SetAttribute("item", "item:" .. id)
        row.icon:SetTexture(Timed.ItemIcon(id))
        row.label:SetText(Timed.ItemName(id))
        row.action:SetText(needsEquip(id) and L.TIMED_EQUIP or L.TIMED_USE)
        local textWidth = row.label:GetStringWidth() + row.action:GetStringWidth()
        width = math.max(width, PAD + ICON + GAP + textWidth + ACTION_GAP)
        row:Show()
    end
    for i = #devices + 1, #picker.rows do picker.rows[i]:Hide() end
    for i = 1, #devices do picker.rows[i]:SetWidth(width) end
    picker:SetSize(width + 2 * PAD, #devices * ROW + 2 * PAD)
    local s = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local x = (owner:GetLeft() + owner.slots[index].from) * s
    local top = ns.DataBar.BarOf(owner).atTop
    local y = (owner:GetBottom() + (top and -6 or owner:GetHeight() + 6)) * s
    picker:ClearAllPoints()
    picker:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
    picker:Show()
end
