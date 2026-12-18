local ADDON, ns = ...
local L, Settings = ns.L, ns.Settings
local S = Settings.Get

--[[---------------------------------------------------------------------------
DataBar.lua -- one thin strip across the screen, at its top or bottom edge:
experience ("75% to level 33" over a hairline), gold, durability, bags, the
clock, up to five professions (icon, name, value, hairline) and the four
reputations if wanted, and Forever Themes' theme while that addon is loaded.
Each part sits in one of five columns, shifted by its
own X.

What it shows of professions and reputation comes from Data.lua
(Data.Professions, Data.RepData), which calls DataBar.UpdateProfessions and
DataBar.UpdateReps when something changes.

A plain frame without secure children: it may show and hide in combat.
-----------------------------------------------------------------------------]]
local DataBar = {}
ns.DataBar = DataBar

-- Fixed values: not settings.
local CFG = {
    PAD = 12,               -- from the screen edges
    PROF_GAP = 16,          -- between entries, and between parts at one place
    CLOCK_WIDTH = 40,
    TALENT_WIDTH = 48,      -- "Talents" beside the XP line
    ICON = 15,
    ICON_GAP = 6,
    TEXT_GAP = 3,           -- between a label and its line
    ADD_PLUS = 5,           -- the reputation's "+"
    CLOCK_INTERVAL = 1,     -- seconds between clock checks
    TRACK = { 0.12, 0.12, 0.12 },   -- the empty part of a line (white at 12 %)
    PROF_OUTLINE_PAD = 6,   -- horizontal room inside the selected profession's outline
    PROF_OUTLINE_INSET = 1, -- stay inside the bar's top and bottom edges
    REST_ALPHA = 0.35,
    EDGE_ALPHA = 0.7,
    SEGMENT_GAP = { 0, 0, 0, 0.85 },
    BAR_TILE = 128,         -- px one repeat of a theme's bar texture covers (the old look on the bar)
    MEDIA = "Interface\\AddOns\\ForeverDataBar\\Media\\",
    PHIAL_GLASS = { 0.09, 0.085, 0.12 },
    PHIAL_RIM = { 0.48, 0.42, 0.25, 1 },
    PHIAL_CAP_W = 4,        -- the brass caps, outside the tube's ends
    PHIAL_CAP_OVER = 2,     -- how far a cap stands above and below the tube
}
DataBar.CFG = CFG

-- The looks. track: line thickness in px; segments: XP and profession
-- line split in that many parts; glow: the fill glows; iconsOnly: the
-- professions without labels, their values in the tooltip.
DataBar.DESIGNS = {
    HAIR = { track = 1, fade = true },
    SEGMENTS = { track = 3, segments = { 20, 10 } },
    GLASS = { track = 2, glow = true },
    ICONS = { track = 2, iconsOnly = true },
    -- An alchemy phial, small: a glass tube between brass
    -- caps, the liquid in the line's colour, bubbles and a gloss.
    PHIAL = { track = 5, phial = true },
}
DataBar.DESIGN_ORDER = { "GLASS", "HAIR", "SEGMENTS", "ICONS", "PHIAL" }

-- The icon file per profession key (Media/Prof<Name>.tga, own art, white).
DataBar.ICONS = {
    ALCHEMY = "ProfAlchemy", BLACKSMITHING = "ProfBlacksmithing", ENCHANTING = "ProfEnchanting",
    ENGINEERING = "ProfEngineering", HERBALISM = "ProfHerbalism", JEWELCRAFTING = "ProfJewelcrafting",
    LEATHERWORKING = "ProfLeatherworking", MINING = "ProfMining", SKINNING = "ProfSkinning",
    TAILORING = "ProfTailoring", FIRST_AID = "ProfFirstAid", COOKING = "ProfCooking",
    FISHING = "ProfFishing",
}

-- The standing as an icon (Media/Rep<Set><1..8>.tga, own art, white) or
-- LETTER for the short word. The order is the options' list.
DataBar.STANDING_ICONS = {
    ROUND = "RepRound", COIN = "RepCoin", LINES = "RepLines", WOLF = "RepWolf",
    MONSTER = "RepMonster", WEATHER = "RepWeather", HEART = "RepHeart", GROWTH = "RepGrowth",
}
DataBar.STANDING_ICON_ORDER = { "ROUND", "COIN", "LINES", "WOLF", "MONSTER", "WEATHER", "HEART", "GROWTH", "LETTER" }

-- The icon file of a standing, nil for LETTER or a standing beyond
-- Hated (1) .. Exalted (8): those keep the word.
function DataBar.StandingIcon(standing)
    local set = DataBar.STANDING_ICONS[S("dataBarRepIcons")]
    standing = tonumber(standing)
    if not set or not standing or standing < 1 or standing > 8 then return nil end
    return CFG.MEDIA .. set .. standing .. ".tga"
end

-- Plain values in, text out, so the tests need no game.
function DataBar.XpText(level, cur, max)
    if type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then return "" end
    return L.DATABAR_XP:format(math.floor(cur / max * 100), (level or 0) + 1)
end

-- Under a theme the lines take its texture, thicker by as much as the
-- theme's track exceeds GLASS's (thick enough to show it), so the designs
-- stay apart and keep their traits; the phial keeps its own glass.
local themed = {}
function DataBar.Design()
    local id = S("dataBarDesign")
    local design = DataBar.DESIGNS[id] or DataBar.DESIGNS.GLASS
    local art = ns.Themes.Spec(S("theme")).art
    if not (art and art.bar) or design.phial then return design end
    local key = tostring(id) .. art.bar
    if not themed[key] then
        local d = {}
        for k, v in pairs(design) do d[k] = v end
        d.bar, d.track = LibForeverThemes.Texture(art.bar), design.track + math.max(0, art.track - DataBar.DESIGNS.GLASS.track)
        themed[key] = d
    end
    return themed[key]
end

local frame   -- bar 1: holds the gear and bars 2..4 (they show and hide with it)
local bars = {}
local inCombat = false

-- How many bars, and the setting with a bar's edge.
function DataBar.Count()
    local range = Settings.RANGES.dataBarCount
    return math.max(range[1], math.min(range[2], tonumber(S("dataBarCount")) or 1))
end
function DataBar.PosKey(i) return i == 1 and "dataBarPos" or "dataBarPos" .. i end

-- The bar of a part's region; a secure button on UIParent names the region it covers (`over`).
function DataBar.BarOf(region)
    while region and not region.isBar do region = region.over or region:GetParent() end
    return region or frame
end
local function TipSide(owner) return DataBar.BarOf(owner).atTop and "ANCHOR_BOTTOMLEFT" or "ANCHOR_TOPLEFT" end

local function InGroup()
    if IsInGroup then return IsInGroup() and true or false end
    return (GetNumGroupMembers and GetNumGroupMembers() or 0) > 0
end

function DataBar.Wanted()
    if S("hideInCombat") and inCombat then return false end
    if S("hideInGroup") and InGroup() then return false end
    return true
end

-- -----------------------------------------------------------------------------
-- Building
-- -----------------------------------------------------------------------------
-- The font of a part: its own, or the one for all parts.
-- Returns path, size, outline and colour.
function DataBar.FontFor(key)
    local own = S(key .. "FontOwn") and key or "dataBar"
    return ns.Media.FontPath(S(own .. "Font")), S(own .. "FontSize"), S("dataBarFontOutline"), S(own .. "FontColor")
end

-- Every text, with its part and how it takes the part's font: "text" in
-- the colour, "value" in the colour but fainter, "size" the font only
-- (its colour means something); plus: larger by this much (or a function
-- of the part's size: the clock's own size).
local texts = {}
local VALUE_ALPHA = 0.63
local function Font(fs, key, role, plus)
    texts[#texts + 1] = { fs = fs, key = key, role = role or "text", plus = plus or 0 }
    if fs.SetWordWrap then fs:SetWordWrap(false) end
end

-- Whether a text took the font asked for. A font file the client has not
-- loaded yet (the themes' own, Media.lua) can be refused on first use and
-- leave the text without a font.
local function HasFont(fs, path)
    local got = fs:GetFont()
    if type(got) ~= "string" then return false end
    local function plain(p) return (p:lower():gsub("/", "\\")) end
    return plain(got) == plain(path)
end
-- How often, and how far apart, a refused font is tried again.
local FONT_RETRIES, FONT_RETRY_DELAY = 40, 0.25
-- First use of a file can take seconds when many fonts load at once
-- (theme switch); report each file only once.
local refusedFonts = {}

-- A font file used for the first time can leave a text blank although
-- GetFont reports it (seen in game: empty texts until the theme was
-- chosen a second time). Setting it again a little later, through another
-- font, as that second choice did, draws them. Once per text and font.
local REDRAW_DELAYS = { 0.5, 2 }

-- Parts were measured while a text had another font (the client's, or none
-- drawn yet): a much wider theme font then overlapped its neighbours until
-- some later update. Once a font is there, the bar lays out anew (queued:
-- once per frame). The gold window's texts are anchored on both sides and
-- cut, they cannot overlap.
local relayoutQueued = false
local function fontArrived()
    if relayoutQueued then return end
    relayoutQueued = true
    C_Timer.After(0, function()
        relayoutQueued = false
        DataBar.Update()
    end)
end

local function redrawLater(fs, path, size, flags, wanted)
    if fs.fontDrawn == wanted then return end
    fs.fontDrawn = wanted
    for _, delay in ipairs(REDRAW_DELAYS) do
        C_Timer.After(delay, function()
            if fs.fontWanted ~= wanted then return end
            fs:SetFont("Fonts\\FRIZQT__.TTF", size, flags)
            fs:SetFont(path, size, flags)
            local text = fs:GetText()
            if text then fs:SetText(""); fs:SetText(text) end
            fontArrived()
        end)
    end
end

-- Meanwhile the text has the default font.
local function SetFont(fs, path, size, outline, retries)
    local wanted = path .. "|" .. size .. "|" .. outline
    fs.fontWanted = wanted
    if fs:SetFont(path, size, outline) and HasFont(fs, path) then
        redrawLater(fs, path, size, outline, wanted)
        -- Taken on a later try: measured with the client's font until now.
        if retries then fontArrived() end
        return
    end
    fs:SetFont(ns.Media.DEFAULT_FONT, size, outline)
    retries = retries or FONT_RETRIES
    if retries <= 0 then
        if not refusedFonts[path] then ns.Print(L.MSG_FONT_REFUSED:format(path)) end
        refusedFonts[path] = true
        return
    end
    C_Timer.After(FONT_RETRY_DELAY, function()
        -- Restyled since: that call has its own tries.
        if fs.fontWanted == wanted then SetFont(fs, path, size, outline, retries - 1) end
    end)
end

-- For the gold window: a font with the same retries and redraws.
DataBar.SetFont = function(fs, path, size, outline) SetFont(fs, path, size, outline) end

local function ApplyFonts()
    -- A theme may want values as strong as the rest (dark ink on paper).
    local valueAlpha = ns.Themes.Spec(S("theme")).valueAlpha or VALUE_ALPHA
    for _, t in ipairs(texts) do
        local path, size, outline, c = DataBar.FontFor(t.key)
        local plus = type(t.plus) == "function" and t.plus(size) or t.plus
        SetFont(t.fs, path, size + plus, outline)
        if t.role == "text" then t.fs:SetTextColor(c[1], c[2], c[3], 1)
        elseif t.role == "value" then t.fs:SetTextColor(c[1], c[2], c[3], valueAlpha) end
    end
end

-- The text colour of a part, for texts coloured later (gold, bags).
function DataBar.TextColour(key) return select(4, DataBar.FontFor(key)) end
local function TextHeight(key) return select(2, DataBar.FontFor(key)) end

-- A line: track, rested part, fill, glow, and dividers made on demand.
local function NewLine(parent, width)
    local line = CreateFrame("Frame", nil, parent)
    line:SetWidth(width)
    line.width = width
    line.track = line:CreateTexture(nil, "BACKGROUND")
    line.track:SetAllPoints(line)
    line.glow = line:CreateTexture(nil, "BORDER")
    line.rest = line:CreateTexture(nil, "ARTWORK", nil, 1)
    line.fill = line:CreateTexture(nil, "ARTWORK", nil, 2)
    line.dividers = {}
    -- The phial's parts, shown only in that design.
    line.bubbles = line:CreateTexture(nil, "ARTWORK", nil, 3)
    line.bubbles:SetTexture(CFG.MEDIA .. "PhialBubbles.tga", "REPEAT", "CLAMP")
    if line.bubbles.SetHorizTile then line.bubbles:SetHorizTile(true) end
    line.bubbles:SetAllPoints(line.fill)
    line.gloss = line:CreateTexture(nil, "OVERLAY", nil, 1)
    line.gloss:SetColorTexture(1, 1, 1, 0.18)
    line.gloss:SetPoint("TOPLEFT", line, "TOPLEFT", 0, -1)
    line.gloss:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, -1)
    line.gloss:SetHeight(1)
    line.rims = {}
    for i, edge in ipairs({ "TOP", "BOTTOM" }) do
        local r = line:CreateTexture(nil, "OVERLAY")
        r:SetColorTexture(unpack(CFG.PHIAL_RIM))
        r:SetPoint(edge .. "LEFT", line, edge .. "LEFT", 0, 0)
        r:SetPoint(edge .. "RIGHT", line, edge .. "RIGHT", 0, 0)
        r:SetHeight(1)
        line.rims[i] = r
    end
    line.caps = {}
    for i, side in ipairs({ "LEFT", "RIGHT" }) do
        local c = line:CreateTexture(nil, "OVERLAY", nil, 2)
        c:SetTexture(CFG.MEDIA .. "PhialCap.tga")
        if side == "RIGHT" then c:SetTexCoord(1, 0, 0, 1) end
        c:SetPoint(side == "LEFT" and "RIGHT" or "LEFT", line, side, 0, 0)
        line.caps[i] = c
    end
    return line
end

local function ShowPhial(line, design, shown)
    for _, t in ipairs(line.rims) do t:SetShown(shown) end
    for _, t in ipairs(line.caps) do
        t:SetSize(CFG.PHIAL_CAP_W, design.track + 2 * CFG.PHIAL_CAP_OVER)
        t:SetShown(shown)
    end
    line.gloss:SetShown(shown)
end

local function SetPart(tex, line, from, share)
    share = math.max(0, math.min(1 - from, share or 0))
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", line, "TOPLEFT", from * line.width, 0)
    tex:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", from * line.width, 0)
    tex:SetWidth(math.max(0.01, share * line.width))
    tex:SetShown(share > 0)
end

-- share: filled part (0..1), rested: the rested part after it.
local function PaintLine(line, design, colour, share, rested, segments)
    line:SetHeight(design.track)
    if design.phial then
        line.track:SetColorTexture(CFG.PHIAL_GLASS[1], CFG.PHIAL_GLASS[2], CFG.PHIAL_GLASS[3], 1)
        line.fill:SetTexture(CFG.MEDIA .. "FillShade.tga")
        line.fill:SetVertexColor(colour[1], colour[2], colour[3], 1)
    elseif design.bar then
        line.track:SetColorTexture(1, 1, 1, CFG.TRACK[1])
        line.fill:SetTexture(design.bar, "REPEAT", "CLAMP")
        line.fill:SetVertexColor(colour[1], colour[2], colour[3], 1)
    else
        line.track:SetColorTexture(1, 1, 1, CFG.TRACK[1])
        line.fill:SetColorTexture(colour[1], colour[2], colour[3], 1)
        line.fill:SetVertexColor(1, 1, 1, 1)
    end
    SetPart(line.fill, line, 0, share)
    -- A theme's bar repeats at a fixed size from the line's start: stretched
    -- over the fill, a short fill squeezed its segments together (Pitwall's
    -- gaps vanished, Console's differed from bar to bar).
    local tiled = design.bar and not design.phial
    local fillW = math.max(0, math.min(1, share)) * line.width
    line.fill:SetTexCoord(0, tiled and fillW / CFG.BAR_TILE or 1, 0, 1)
    line.bubbles:SetShown(design.phial and share > 0 or false)
    ShowPhial(line, design, design.phial or false)
    line.rest:SetColorTexture(colour[1], colour[2], colour[3], CFG.REST_ALPHA)
    SetPart(line.rest, line, share, rested or 0)
    -- The glow: the fill, wider and faint, around it.
    line.glow:SetColorTexture(colour[1], colour[2], colour[3], 0.3)
    line.glow:ClearAllPoints()
    line.glow:SetPoint("TOPLEFT", line.fill, "TOPLEFT", -1, 2)
    line.glow:SetPoint("BOTTOMRIGHT", line.fill, "BOTTOMRIGHT", 1, -2)
    line.glow:SetShown(design.glow and share > 0 or false)
    for i = 1, math.max(#line.dividers, (segments or 1) - 1) do
        local d = line.dividers[i]
        if not d then
            d = line:CreateTexture(nil, "OVERLAY")
            d:SetColorTexture(unpack(CFG.SEGMENT_GAP))
            d:SetWidth(1)
            line.dividers[i] = d
        end
        if segments and i < segments then
            d:ClearAllPoints()
            d:SetPoint("TOP", line, "TOPLEFT", line.width * i / segments, 0)
            d:SetPoint("BOTTOM", line, "BOTTOMLEFT", line.width * i / segments, 0)
            d:Show()
        else
            d:Hide()
        end
    end
end

local function ShowXpTooltip(self)
    ns.Xp.ShowTooltip(self)
end

-- Recipe colours as in the profession window: orange, yellow, green.
DataBar.DIFFICULTY_COLOURS = { [0] = { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 } }

-- The tooltip's part of Crafts.SkillUps: each recipe in its colour, how often.
function DataBar.AddSkillUps(skillLine, rank)
    if not ns.Crafts.Known(skillLine) then
        ns.Tip:AddLine(L.TIP_SKILLUPS_UNKNOWN, 0.6, 0.6, 0.6, true)
        return
    end
    local list = ns.Crafts.SkillUps(skillLine, rank)
    if #list == 0 then
        ns.Tip:AddLine(L.TIP_SKILLUPS_NONE, 0.6, 0.6, 0.6)
        return
    end
    ns.Tip:AddLine(L.TIP_SKILLUPS, 1, 0.82, 0)
    for _, r in ipairs(list) do
        local c = DataBar.DIFFICULTY_COLOURS[r.difficulty] or DataBar.DIFFICULTY_COLOURS[2]
        ns.Tip:AddDoubleLine("  " .. r.name, "x" .. r.times, c[1], c[2], c[3], 1, 1, 1)
    end
end

-- Crafts with a long cooldown (ns.Timed): ready in green, else the time left.
function DataBar.AddTimed(prof)
    local list = ns.Timed.For(prof)
    if #list == 0 then return end
    ns.Tip:AddLine(L.TIP_TIMED, 1, 0.82, 0)
    for _, t in ipairs(list) do
        if t.left == 0 then
            ns.Tip:AddDoubleLine("  " .. t.name, L.TIP_TIMED_READY, 1, 1, 1, 0.25, 1, 0.25)
        else
            ns.Tip:AddDoubleLine("  " .. t.name, t.left and ns.Xp.Duration(t.left) or "?", 1, 1, 1, 1, 1, 1)
        end
    end
end

-- A heading, each Gathering entry in its colour, then what unlocks next in
-- grey; nothing when both lists are empty.
function DataBar.AddGathering(heading, list, nextList)
    if #list == 0 and #(nextList or {}) == 0 then return end
    ns.Tip:AddLine(heading, 1, 0.82, 0)
    for _, r in ipairs(list) do
        local c = DataBar.DIFFICULTY_COLOURS[r.difficulty]
        ns.Tip:AddDoubleLine("  " .. r.icon .. r.name, tostring(r.req), c[1], c[2], c[3], 0.6, 0.6, 0.6)
    end
    for _, r in ipairs(nextList or {}) do
        ns.Tip:AddDoubleLine("  " .. r.icon .. L.TIP_GATHER_NEXT .. " " .. r.name, tostring(r.req), 0.6, 0.6, 0.6, 0.6, 0.6, 0.6)
    end
end

-- The rank, and "+3" behind it while recipes giving points can be made.
function DataBar.ProfValue(rank, skillUps)
    if skillUps > 0 then return ("%d |cff40ff40+%d|r"):format(rank, skillUps) end
    return tostring(rank)
end

-- Lower caps can still be raised by learning the next profession rank.
local function AtFinalCap(d)
    return d.maxRank >= 300 and d.rank >= d.maxRank
end

local function ShowProfTooltip(self)
    local d = self.data
    if not d then return end
    ns.Tip:SetOwner(self, TipSide(self))
    ns.Tip:AddLine(ns.Data.ProfessionLabel(d), 1, 1, 1)
    ns.Tip:AddDoubleLine(L.TIP_RANK, ("%d / %d"):format(d.rank, d.maxRank), 0.8, 0.8, 0.8, 1, 1, 1)
    local training = ns.Training.AddTooltip(d)
    if not training and not AtFinalCap(d) then
        local remaining = math.max(0, d.maxRank - d.rank)
        ns.Tip:AddDoubleLine(L.TIP_TO_CAP, tostring(remaining), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    if S("dataBarSkillUps") and not AtFinalCap(d) then
        local key = d.prof and d.prof.key
        if ns.Gathering.Has(key) then
            DataBar.AddGathering(key == "MINING" and L.TIP_GATHER_VEINS or L.TIP_GATHER_HERBS, ns.Gathering.Nodes(key, d.rank, d.maxRank))
            if key == "MINING" then DataBar.AddGathering(L.TIP_GATHER_SMELTING, ns.Gathering.Smelting(d.rank, d.maxRank)) end
        else
            DataBar.AddSkillUps(self.skillLine, d.rank)
        end
    end
    DataBar.AddTimed(d.prof and d.prof.key)
    if self.spellOffset then ns.Tip:AddLine(L.TIP_CLICK_OPEN, 0.4, 0.8, 1) end
    ns.Tip:Show()
    if training and ns.Training.Pending(d) then
        ns.Training.Acknowledge(d)
        DataBar.UpdateProfOutline()
    end
end

local function HideTooltip(self) ns.Tooltip.HideFor(self) end

local function TalentTooltip(self)
    ns.Tip:SetOwner(self, TipSide(self))
    ns.Tip:AddLine(L.TIP_UNSPENT_TALENTS, 1, 1, 1)
    ns.Tip:AddLine(L.TIP_UNSPENT_TALENTS_CLICK, 0.4, 0.8, 1)
    ns.Tip:Show()
end

-- Factions as a table in the tooltip: name, standing and value in columns,
-- under each row a line as the bar's (design, standing colour). Our own frame
-- over blank lines (Tooltip.Embed), one per tooltip, hidden with it.
local REP_COL_GAP, REP_ROW_GAP, REP_MIN_LINE = 14, 6, 160
local repTables = {}
DataBar.RepTables = repTables   -- per tooltip, for the tests

local function RepTable(tip)
    local t = repTables[tip]
    if t then return t end
    t = CreateFrame("Frame", nil, tip)
    t.rows = {}
    -- GameTooltip can make even a plain faction name's width secret in combat.
    t.measure = UIParent:CreateFontString(nil, "OVERLAY")
    t.measure:Hide()
    t:Hide()
    t:SetScript("OnHide", function() tip:SetMinimumWidth(0) end)
    tip:HookScript("OnTooltipCleared", function() t:Hide() end)
    repTables[tip] = t
    return t
end

local function RepRow(t, i)
    local r = t.rows[i]
    if r then return r end
    r = { name = t:CreateFontString(nil, "OVERLAY"), standing = t:CreateFontString(nil, "OVERLAY"),
        value = t:CreateFontString(nil, "OVERLAY"), line = NewLine(t, 1) }
    r.name:SetJustifyH("LEFT")
    r.standing:SetJustifyH("LEFT")
    r.value:SetJustifyH("RIGHT")
    t.rows[i] = r
    return r
end

function DataBar.AddRepTable(datas)
    if #datas == 0 then return end
    local tip = ns.Tooltip.Active()
    local t = RepTable(tip)
    local path, size, outline, c = DataBar.FontFor("dataBar")
    SetFont(t.measure, path, size, outline)
    local design = DataBar.Design()
    local wName, wStanding, wValue = 0, 0, 0
    for i, d in ipairs(datas) do
        local r = RepRow(t, i)
        SetFont(r.name, path, size, outline)
        SetFont(r.standing, path, size, outline)
        SetFont(r.value, path, size, outline)
        local standing = d.standingText or ""
        local value = ("%d / %d"):format(d.rank, d.maxRank)
        r.name:SetText(d.name)
        r.standing:SetText(standing)
        r.value:SetText(value)
        wName = math.max(wName, ns.Tooltip.MeasureText(t.measure, d.name))
        wStanding = math.max(wStanding, ns.Tooltip.MeasureText(t.measure, standing))
        wValue = math.max(wValue, ns.Tooltip.MeasureText(t.measure, value))
    end
    local width = math.max(REP_MIN_LINE, wName + wStanding + wValue + 2 * REP_COL_GAP)
    local rowH = size + CFG.TEXT_GAP + design.track
    local y = 0
    for i, d in ipairs(datas) do
        local r, col = t.rows[i], d.colour or { 1, 1, 1 }
        r.name:SetTextColor(c[1], c[2], c[3], 1)
        r.standing:SetTextColor(col[1], col[2], col[3], 1)
        r.value:SetTextColor(c[1], c[2], c[3], 1)
        r.name:ClearAllPoints()
        r.name:SetPoint("TOPLEFT", t, "TOPLEFT", 0, -y)
        r.standing:ClearAllPoints()
        r.standing:SetPoint("TOPLEFT", t, "TOPLEFT", wName + REP_COL_GAP, -y)
        r.value:ClearAllPoints()
        r.value:SetPoint("TOPRIGHT", t, "TOPRIGHT", 0, -y)
        r.line:ClearAllPoints()
        r.line:SetPoint("TOPLEFT", t, "TOPLEFT", 0, -(y + size + CFG.TEXT_GAP))
        r.line:SetWidth(width)
        r.line.width = width
        PaintLine(r.line, design, col, d.rank / math.max(1, d.maxRank), 0, design.segments and design.segments[2])
        for _, part in ipairs({ r.name, r.standing, r.value, r.line }) do part:Show() end
        y = y + rowH + REP_ROW_GAP
    end
    for i = #datas + 1, #t.rows do
        local r = t.rows[i]
        for _, part in ipairs({ r.name, r.standing, r.value, r.line }) do part:Hide() end
    end
    t.width, t.height = width, y   -- the last gap stays: room before the click hint
    t:SetSize(t.width, t.height)
    ns.Tooltip.Embed(tip, t)
end

-- Compact reputation (dataBarRepsCompact): every watched faction in one tooltip.
local function ShowRepsTooltip(self)
    ns.Tip:SetOwner(self, TipSide(self))
    ns.Tip:AddLine(L.DATABAR_PART_REPS, 1, 1, 1)
    local datas = {}
    for i = 1, ns.CFG.NUM_REP_SLOTS do datas[#datas + 1] = ns.Data.RepData(i) end
    DataBar.AddRepTable(datas)
    ns.Tip:AddLine(L.TIP_REPS_COMPACT_LEFT, 0.4, 0.8, 1)
    ns.Tip:AddLine(L.TIP_REPS_COMPACT_RIGHT, 0.4, 0.8, 1)
    ns.Tip:Show()
end

local function ShowRepTooltip(self)
    local d = self.data
    if not d then return end
    ns.Tip:SetOwner(self, TipSide(self))
    ns.Tip:AddLine(L.DATABAR_PART_REPS, 1, 1, 1)
    DataBar.AddRepTable({ d })
    ns.Tip:AddLine(L.TIP_REP_LEFT, 0.4, 0.8, 1)
    ns.Tip:AddLine(L.TIP_REP_RIGHT, 0.4, 0.8, 1)
    ns.Tip:Show()
end

-- shortcut: opens only through the spellbook route (Forever 1.60 has it);
-- a /cast fallback (older clients) needs a secure button, which
-- would lock the bar in combat. Upgrade if a client without it matters.
local function OpenProf(self)
    if self.spellOffset then ns.Data.OpenProfession(self.skillLine, self.spellOffset) end
end

-- As the reputation bars: left picks the faction, right opens the tab.
local function ClickRep(self, button)
    if button == "RightButton" then
        if ToggleCharacter then ToggleCharacter("ReputationFrame") end
    else
        ns.OpenFactionMenu(self.index, self)
    end
end

-- One entry of the professions or reputations: icon (professions), name,
-- value and line.
local function BuildEntry(parent, index, onClick, onEnter, key)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", onEnter)
    b:SetScript("OnLeave", HideTooltip)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(CFG.ICON, CFG.ICON)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetJustifyH("LEFT")
    Font(b.name, key)
    b.value = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.value:SetJustifyH("RIGHT")
    Font(b.value, key, "value")
    b.key = key
    b.line = NewLine(b, 1)   -- its width: FillEntry, from <part>Width
    b.index = index
    b:Hide()
    return b
end

-- A part's frame; `width` is kept on it for the layout.
local function NewGroup()
    local g = CreateFrame("Frame", nil, frame)
    g:SetSize(1, 1)
    g.width = 0
    return g
end

-- -----------------------------------------------------------------------------
-- Gold, durability, bags: an icon and a value each (as Forever Info Panel
-- reckons them). Plain values in, text out, so the tests need no game.
-- -----------------------------------------------------------------------------
local EQUIPMENT_SLOTS = 18                      -- 1..18; only some have durability
local DURABILITY_LOW, DURABILITY_WARN = 25, 50  -- percent: red, yellow below
local COLOUR_LOW, COLOUR_WARN = { 1, 0.25, 0.2 }, { 1, 0.82, 0 }
local BAGS_WARN, COLOUR_BAGS_WARN = 3, { 1, 0.5, 0 }  -- this few free: an orange icon; none: red
local WHITE, READY_COLOUR = { 1, 1, 1 }, { 0.3, 1, 0.3 }   -- game icons untinted; hearthstone ready

function DataBar.GoldText(copper)
    copper = copper or 0
    return ("%dg %ds"):format(math.floor(copper / 10000), math.floor(copper % 10000 / 100))
end

-- The worst equipped item in percent and its slot, nil without any.
function DataBar.WorstDurability()
    if not GetInventoryItemDurability then return nil end
    local worst, worstSlot = nil, nil
    for slot = 1, EQUIPMENT_SLOTS do
        local cur, maximum = GetInventoryItemDurability(slot)
        if cur and maximum and maximum > 0 and (not worst or cur / maximum * 100 < worst) then
            worst, worstSlot = cur / maximum * 100, slot
        end
    end
    return worst, worstSlot
end

-- Free slots in ordinary bags; special bags (soul pouch, quiver: family
-- ~= 0) only take their own things and count apart.
function DataBar.BagSpace()
    local free, total, special = 0, 0, 0
    if not (C_Container and C_Container.GetContainerNumSlots) then return nil end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        local empty, family = C_Container.GetContainerNumFreeSlots(bag)
        if (family or 0) == 0 then
            free, total = free + (empty or 0), total + slots
        else
            special = special + (empty or 0)
        end
    end
    return free, total, special
end

-- Whether two colours look alike (each channel within a quarter).
function DataBar.CloseColours(a, b)
    for i = 1, 3 do
        if math.abs(a[i] - b[i]) > 0.25 then return false end
    end
    return true
end

local function TipOwner(self)
    ns.Tip:SetOwner(self, TipSide(self))
end

-- Each: its icon, its value (text, text colour, icon colour; nil text:
-- nothing to show), tooltip and click.
DataBar.STATS = {
    GOLD = {
        icon = "StatGold",
        value = function() return GetMoney and DataBar.GoldText(GetMoney()) end,
        tip = function(self)
            TipOwner(self)
            ns.Gold.FillTooltip()
        end,
        click = function() ns.GoldWindow.Toggle() end,
    },
    AUCTION = {
        icon = "StatAuction",
        value = function()
            if ns.Auction.Available() then return S("dataBarAuctionIconOnly") and "" or L.DATABAR_PART_AUCTION end
        end,
        tip = function(self)
            TipOwner(self)
            ns.Tip:AddLine(L.DATABAR_PART_AUCTION, 1, 1, 1)
            ns.AuctionWindow.FavoriteTable()
            ns.Tip:AddLine(ns.Auction.SourceText(), 0.8, 0.8, 0.8)
            ns.Tip:AddLine(L.AUCTION_CLICKS, 0.4, 0.8, 1)
            ns.Tip:Show()
        end,
        anyButton = true,
        click = function(self, button)
            HideTooltip(self)
            ns.AuctionWindow.Toggle(button == "RightButton")
        end,
    },
    DURA = {
        icon = "StatDurability",
        value = function()
            local pct = DataBar.WorstDurability()
            if not pct then return nil end
            local colour = (pct < DURABILITY_LOW and COLOUR_LOW) or (pct < DURABILITY_WARN and COLOUR_WARN) or nil
            return ("%d%%"):format(math.floor(pct + 0.5)), colour
        end,
        tip = function(self)
            local _, slot = DataBar.WorstDurability()
            TipOwner(self)
            ns.Tip:AddLine(L.DATABAR_PART_DURA, 1, 1, 1)
            local link = slot and GetInventoryItemLink and GetInventoryItemLink("player", slot)
            if link then ns.Tip:AddLine(L.DATABAR_TIP_DURA_WORST:format(link), 0.8, 0.8, 0.8) end
            ns.Tip:Show()
        end,
        -- No click: the character window opened from addon code is tainted,
        -- and its health text then fails on Forever's secret values.
    },
    BAGS = {
        icon = "StatBags",
        value = function()
            local free, total = DataBar.BagSpace()
            if not free then return nil end
            local icon = (free == 0 and COLOUR_LOW) or (free <= BAGS_WARN and COLOUR_BAGS_WARN) or nil
            -- Icons already in a warm colour (Pitwall orange or red) would hide
            -- the warning: then the text takes it as well.
            local text = icon and DataBar.CloseColours(icon, ns.Themes.IconColor()) and icon or nil
            return ("%d/%d"):format(total - free, total), text, icon
        end,
        tip = function(self)
            local free, total, special = DataBar.BagSpace()
            TipOwner(self)
            ns.Tip:AddLine(L.DATABAR_PART_BAGS, 1, 1, 1)
            if free then ns.Tip:AddLine(L.DATABAR_TIP_BAGS_FREE:format(free, total), 0.8, 0.8, 0.8) end
            if (special or 0) > 0 then ns.Tip:AddLine(L.DATABAR_TIP_BAGS_SPECIAL:format(special), 0.8, 0.8, 0.8) end
            -- Only the secure button over the counter can open bags.
            if self.over then
                ns.Tip:AddLine(L.DATABAR_TIP_BAGS_CLICK, 0.4, 0.8, 1)
                local modifier = GetModifiedClick("OPENALLBAGS")
                if modifier and modifier ~= "NONE" then
                    ns.Tip:AddLine(L.DATABAR_TIP_BAGS_ALL:format(GetBindingText(modifier)), 0.4, 0.8, 1)
                end
            end
            ns.Tip:Show()
        end,
    },
    -- The chosen combat values (CharInfo.lua).
    -- No part icon: each value brings its own.
    -- Each value in a text of its own (FillChar): a secret one is shown, never joined.
    CHAR = {
        compact = { key = "dataBarCharCompact", icon = "StatChar", label = "DATABAR_COMPACT_CHAR" },
        slots = ns.CharInfo.STATS,
        slotOn = function(stat) return ns.CharInfo.Chosen(stat.id) end,
        slotIcon = ns.CharInfo.IconFile,
        slotText = ns.CharInfo.Text,
        slotSample = function(stat) return stat.pct and "00.0%" or "0000" end,
        value = function() return #ns.CharInfo.Shown() > 0 and "" or nil end,
        tip = function(self)
            TipOwner(self)
            ns.Tip:AddLine(L.DATABAR_PART_CHAR, 1, 1, 1)
            for _, stat in ipairs(ns.CharInfo.Shown()) do
                ns.Tip:AddDoubleLine(ns.CharInfo.Icon(stat) .. " " .. L["CHAR_STAT_" .. stat.id:upper()],
                    (ns.CharInfo.Text(stat, true)), 0.8, 0.8, 0.8, 1, 1, 1)
            end
            ns.Tip:Show()
        end,
    },
    -- Currencies and marks held (Currencies.lua), each with the game's icon.
    CURRENCY = {
        compact = { key = "dataBarCurrencyCompact", icon = "StatCurrency", label = "DATABAR_COMPACT_CURRENCY" },
        slots = ns.Currencies.LIST,
        slotOn = ns.Currencies.On,
        slotIcon = ns.Currencies.IconFile,
        slotText = function(entry) return ns.Currencies.Text(entry), true end,
        value = function() return #ns.Currencies.Shown() > 0 and "" or nil end,
        tip = function(self)
            TipOwner(self)
            ns.Tip:AddLine(L.DATABAR_PART_CURRENCY, 1, 1, 1)
            for _, entry in ipairs(ns.Currencies.Shown()) do
                local count, icon, name, max = entry.read()
                local text = max and ("%d / %d"):format(count, max) or tostring(count)
                ns.Tip:AddDoubleLine(("|T%s:16|t %s"):format(icon or 134400, name or ""), text, 0.8, 0.8, 0.8, 1, 1, 1)
            end
            ns.Tip:Show()
        end,
    },
    -- The hearthstone: time left or ready, in the game's icon; used by the
    -- secure button over it (DataBar.PlaceHearthClick), never from here.
    HEARTH = {
        iconFile = function() return S("dataBarOwnIcons") and CFG.MEDIA .. "StatHearth" or ns.Hearth.Icon() end,
        value = function()
            if not ns.Hearth.Owned() then return nil end
            -- The game's icon untinted; the own one in the bar's colour (nil).
            local ic = not S("dataBarOwnIcons") and WHITE or nil
            local left = ns.Hearth.Left()
            if left > 0 then return ns.Hearth.Format(left), nil, ic end
            return L.DATABAR_HEARTH_READY, READY_COLOUR, ic
        end,
        tip = function(self)
            TipOwner(self)
            ns.Tip:AddLine(ns.Hearth.Name() or L.DATABAR_PART_HEARTH, 1, 1, 1)
            local where = GetBindLocation and GetBindLocation()
            if where and where ~= "" then ns.Tip:AddLine(L.DATABAR_TIP_HEARTH_BOUND:format(where), 0.8, 0.8, 0.8) end
            local left = ns.Hearth.Left()
            if left > 0 then ns.Tip:AddLine(ns.Hearth.Format(left), 0.8, 0.8, 0.8) end
            ns.Tip:AddLine(InCombatLockdown() and L.DATABAR_TIP_HEARTH_COMBAT or L.DATABAR_TIP_HEARTH_CLICK, 0.4, 0.8, 1)
            ns.Tip:Show()
        end,
    },
    -- Known cooldowns (Timed.lua) followed by the hourly dungeon limit.
    TIMED = {
        slots = ns.Timed.SLOTS,
        slotGap = "dataBarTimedGap",
        slotOn = function(e)
            if e == ns.Instances then return e.Visible() end
            return ns.Timed.Can(e) ~= nil
        end,
        slotIcon = function(e)
            if e == ns.Instances then return "Interface\\Icons\\INV_Misc_PocketWatch_01" end
            return ns.Timed.Icon(e)
        end,
        slotText = function(e)
            if e == ns.Instances then return e.Text(), true end
            return ns.Timed.Text(ns.Timed.EntryLeft(e)), true
        end,
        slotColour = function(e)
            if e == ns.Instances then return e.Colour() end
            return ns.Timed.EntryLeft(e) == 0 and READY_COLOUR or nil
        end,
        value = function() return (ns.Instances.Visible() or #ns.Timed.Shown() > 0) and "" or nil end,
        -- One tooltip per slot under the cursor (BuildStat).
        slotTip = function(owner, e)
            TipOwner(owner)
            if e == ns.Instances then return e.Tooltip() end
            local left = ns.Timed.EntryLeft(e)
            local c = left == 0 and READY_COLOUR or WHITE
            ns.Tip:AddDoubleLine(("|T%s:16|t %s"):format(ns.Timed.Icon(e), ns.Timed.Name(e)),
                left == 0 and L.TIP_TIMED_READY or (left and ns.Xp.Duration(left) or "?"), 1, 1, 1, c[1], c[2], c[3])
            if e.cast then
                ns.Tip:AddLine(InCombatLockdown() and L.DATABAR_TIP_HEARTH_COMBAT or L.DATABAR_TIP_TIMED_CAST, 0.4, 0.8, 1)
            elseif e.prof and not e.item then
                ns.Tip:AddLine(L.DATABAR_TIP_TIMED_CLICK, 0.4, 0.8, 1)
            end
            ns.Tip:Show()
        end,
        -- The slot under the cursor opens its recipe (a spell to cast has its secure button, PlaceCastClick).
        click = function(self)
            local _, e = DataBar.SlotAt(self)
            if e and e ~= ns.Instances then return ns.Timed.Open(e) end
        end,
    },
    -- Frames per second and the home latency; the world's in the tooltip.
    PERF = {
        icon = "StatPerf",
        steady = true,
        value = function()
            if not (GetFramerate and GetNetStats) then return nil end
            local _, _, home = GetNetStats()
            return ("%d fps  %d ms"):format(math.floor(GetFramerate() + 0.5), home)
        end,
        tip = function(self)
            local _, _, home, world = GetNetStats()
            TipOwner(self)
            ns.Tip:AddLine(L.DATABAR_PART_PERF, 1, 1, 1)
            ns.Tip:AddDoubleLine(L.DATABAR_TIP_PERF_HOME, ("%d ms"):format(home), 0.8, 0.8, 0.8, 1, 1, 1)
            ns.Tip:AddDoubleLine(L.DATABAR_TIP_PERF_WORLD, ("%d ms"):format(world), 0.8, 0.8, 0.8, 1, 1, 1)
            ns.Tip:Show()
        end,
    },
    -- Forever Themes' central theme; nothing without that addon (the hub).
    THEME = {
        icon = "StatTheme",
        value = function()
            local hub = LibForeverThemes.Hub()
            if hub and S("dataBarThemeIconOnly") then return "" end
            return hub and DataBar.ThemeLabel(hub.Theme(), hub.Color())
        end,
        tip = function(self)
            local hub = LibForeverThemes.Hub()
            if not hub then return end
            TipOwner(self)
            ns.Tip:AddLine(L.DATABAR_PART_THEME, 1, 1, 1)
            ns.Tip:AddLine(DataBar.ThemeLabel(hub.Theme(), hub.Color()), 0.8, 0.8, 0.8)
            for _, addon in ipairs(DataBar.ThemedAddons()) do
                ns.Tip:AddDoubleLine(addon.title, hub.Follows(addon.folder) and L.DATABAR_TIP_THEME_FOLLOWS
                    or L.DATABAR_TIP_THEME_OWN, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
            end
            ns.Tip:AddLine(L.DATABAR_TIP_THEME_LEFT, 0.4, 0.8, 1)
            ns.Tip:AddLine(L.DATABAR_TIP_THEME_RIGHT, 0.4, 0.8, 1)
            ns.Tip:Show()
        end,
        anyButton = true,
        click = function(self, button)
            local hub = LibForeverThemes.Hub()
            if not hub then return end
            if button == "RightButton" then hub.OpenOptions() else hub.OpenMenu(self) end
        end,
    },
}

-- "Pitwall · Red" (the colour left out where the theme has none).
function DataBar.ThemeLabel(theme, color)
    -- The hub's Classic is every addon's own look, not "your bar".
    local name = theme == LibForeverThemes.CLASSIC and L.HUB_THEME_CLASSIC or L["THEME_" .. tostring(theme)]
    if not color then return name end
    return L.DATABAR_THEME_AND_COLOR:format(name, L["THEME_COLOR_" .. tostring(theme) .. "_" .. tostring(color)])
end

-- The addons in the cross-addon registry that can switch, this one too, by
-- title; the same filter as Lib.Others, which returns no folders (Follows
-- needs them).
function DataBar.ThemedAddons()
    local list = {}
    for folder, entry in pairs(_G.ForeverThemes or {}) do
        if type(entry) == "table" and type(entry.Current) == "function" and type(entry.Switch) == "function" then
            list[#list + 1] = { folder = folder, title = tostring(entry.title or folder) }
        end
    end
    table.sort(list, function(a, b) return a.title < b.title end)
    return list
end

local CHAR_ICON_GAP, CHAR_GAP = 3, 8

-- Widths are measured in a text of their own that never holds a secret:
-- Forever reports the width of one that did as secret, even for readable
-- text. keep: the width to keep (a secret value cannot be measured).
local function Measure(fs, text, keep)
    if keep then return keep end
    fs:SetText(text)
    local w = fs:GetStringWidth()
    if issecretvalue and issecretvalue(w) then return 0 end
    return math.ceil(w or 0)
end

-- A part's slots (character stats, currencies): an icon and a text each;
-- returns their width. A secret value keeps the width of the last readable
-- one (or of the sample before any). The readable texts go to g.plain.
local function FillSlots(g, def, colour)
    local own = S("dataBarOwnIcons")
    local x, size, plain = 0, own and CFG.ICON or ns.CharInfo.IconSize(), {}
    local tint = own and ns.Themes.IconColor() or WHITE
    -- Own icons sit as far from their text as the other parts' do.
    local gap = own and CFG.ICON_GAP or CHAR_ICON_GAP
    local between = def.slotGap and S(def.slotGap) or CHAR_GAP
    for i, item in ipairs(def.slots) do
        local slot, on = g.slots[i], def.slotOn(item)
        slot.icon:SetShown(on)
        slot.text:SetShown(on)
        if on then
            -- Own art where there is some; else the game's icon, untinted.
            local mine = own and item.art
            slot.icon:SetTexture(mine and CFG.MEDIA .. item.art or def.slotIcon(item))
            local t = mine and tint or WHITE
            slot.icon:SetVertexColor(t[1], t[2], t[3], 1)
            slot.icon:SetSize(size, size)
            slot.text:ClearAllPoints()
            slot.text:SetPoint("LEFT", slot.icon, "RIGHT", gap, 0)
            slot.icon:ClearAllPoints()
            slot.icon:SetPoint("LEFT", g, "LEFT", x, 0)
            local text, readable = def.slotText(item)
            if readable then plain[#plain + 1] = text end
            slot.width = Measure(g.measure, readable and text or def.slotSample(item), not readable and slot.width or nil)
            if item.steady then
                slot.width = math.max(slot.width, Measure(g.measure, (text:gsub("%d", "0"))))
            end
            slot.from, slot.to = x, x + size + gap + slot.width   -- for a click on one slot
            slot.text:SetText(text)
            local c = def.slotColour and def.slotColour(item) or colour
            slot.text:SetTextColor(c[1], c[2], c[3])
            x = x + size + gap + slot.width + between
        end
    end
    g.plain = table.concat(plain, " ")
    return math.max(0, x - between)
end

-- The shown slot under the cursor of a part with slots: its index and item, else nil.
function DataBar.SlotAt(g)
    local x = GetCursorPosition() / g:GetEffectiveScale() - (g:GetLeft() or 0)
    local def = DataBar.STATS[g.id]
    for i, item in ipairs(def.slots) do
        local slot = g.slots[i]
        if slot.icon:IsShown() and slot.from and x >= slot.from and x < slot.to then return i, item end
    end
end

-- A part whose slots have tooltips of their own: the one under the cursor, followed while hovered.
local function FollowSlotTip(g)
    local i, item = DataBar.SlotAt(g)
    if i == g.tipSlot then return end
    g.tipSlot = i
    if item then DataBar.STATS[g.id].slotTip(g, item) else ns.Tooltip.HideFor(g) end
end

local function BuildStat(id)
    local def = DataBar.STATS[id]
    local g = CreateFrame("Button", nil, frame)
    g.width = 0
    g:SetHeight(CFG.ICON)
    g:RegisterForClicks(def.anyButton and "AnyUp" or "LeftButtonUp")
    if def.click then g:SetScript("OnClick", def.click) end
    if def.slotTip then
        g:SetScript("OnEnter", function(self)
            self.tipSlot = false
            self:SetScript("OnUpdate", FollowSlotTip)
            FollowSlotTip(self)
        end)
        g:SetScript("OnLeave", function(self)
            self:SetScript("OnUpdate", nil)
            self.tipSlot = nil
            HideTooltip(self)
        end)
    else
        g:SetScript("OnEnter", def.tip)
        g:SetScript("OnLeave", HideTooltip)
    end
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetSize(CFG.ICON, CFG.ICON)
    g.icon:SetPoint("LEFT", g, "LEFT", 0, 0)
    g.icon:SetTexture(def.icon and CFG.MEDIA .. def.icon or nil)
    g.icon:SetShown((def.icon or def.iconFile) ~= nil)
    g.text = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if def.icon or def.iconFile then g.text:SetPoint("LEFT", g.icon, "RIGHT", CFG.ICON_GAP, 0) else g.text:SetPoint("LEFT", g, "LEFT", 0, 0) end
    for _, p in ipairs(DataBar.PARTS) do if p.id == id then g.key = p.key end end
    Font(g.text, g.key, "size")
    -- One icon and text per value (the character stats), a point larger: they sit between icons.
    if def.slots then
        g.measure = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        g.measure:SetAlpha(0)
        Font(g.measure, g.key, "size", 1)
        g.slots = {}
        for i in ipairs(def.slots) do
            local slot = { icon = g:CreateTexture(nil, "ARTWORK"), text = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") }
            slot.text:SetPoint("LEFT", slot.icon, "RIGHT", CHAR_ICON_GAP, 0)
            Font(slot.text, g.key, "size", 1)
            g.slots[i] = slot
        end
    end
    g.id = id
    g:Hide()
    return g
end

-- A bar's own textures: background, the edge towards the game, the theme's art.
local BAR_LEVEL_STEP = 10
local function BuildBarArt(bar)
    bar.isBar = true
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints(bar)
    bar.edge = bar:CreateTexture(nil, "BORDER")
    bar.edge:SetHeight(1)
    ns.ThemeArt.Build(bar)
end

local function Build()
    if frame then return end
    frame = CreateFrame("Frame", "ForeverDataBarFrame", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:Hide()
    BuildBarArt(frame)
    bars[1] = frame
    for i = 2, Settings.RANGES.dataBarCount[2] do
        local bar = CreateFrame("Frame", "ForeverDataBarFrame" .. i, frame)
        -- Above bar 1's parts, so a theme's shadow falls under the next bar, not over it.
        bar:SetFrameLevel(frame:GetFrameLevel() + BAR_LEVEL_STEP * (i - 1))
        bar:Hide()
        BuildBarArt(bar)
        bars[i] = bar
    end
    -- Columns 2 to 5 hang on the width: a new screen size moves them.
    frame:SetScript("OnSizeChanged", function() DataBar.Layout() end)

    -- The XP part: [texts left] [XP text over its line] [texts right]
    -- [Talents], each anchored to the one before it.
    local xp = NewGroup()
    -- Widths from dataBarXpWidth: ApplyFrame.
    local main = CreateFrame("Frame", nil, xp)
    main:EnableMouse(true)
    main:SetScript("OnEnter", ShowXpTooltip)
    main:SetScript("OnLeave", HideTooltip)
    xp.main = main
    xp.text = main:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    xp.text:SetPoint("TOPLEFT", main, "TOPLEFT", 0, 0)
    xp.text:SetJustifyH("LEFT")
    Font(xp.text, "dataBarXp")
    xp.line = NewLine(main, 1)
    xp.line:SetPoint("BOTTOMLEFT", main, "BOTTOMLEFT", 0, 0)
    frame.xp = xp

    -- Unspent talent points: "Talents" beside the line, the text pulsing
    -- between the accent colour and white.
    local t = CreateFrame("Button", nil, xp)
    t:SetWidth(CFG.TALENT_WIDTH)   -- height: ApplyFrame, from the font
    -- Out of combat the click lands on DataBar.PlaceTalentClick's secure button above; here only in combat.
    t:RegisterForClicks("LeftButtonUp")
    t:SetScript("OnClick", function() ns.Print(L.MSG_TALENTS_IN_COMBAT) end)
    t:SetScript("OnEnter", TalentTooltip)
    t:SetScript("OnLeave", HideTooltip)
    t.text = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t.text:SetPoint("CENTER", t, "CENTER", 0, 0)
    Font(t.text, "dataBarXp", "size")
    t:SetScript("OnUpdate", function(self)
        local wave = (math.sin(GetTime() * ns.Xp.TALENT_PULSE_SPEED) + 1) / 2
        self.text:SetTextColor(ns.Xp.PulseColour(ns.Themes.Accent(), wave))
    end)
    t:Hide()
    xp.talents = t

    -- XP per hour and time to the next level, left or right of the XP on
    -- the line of its text; the texts on one side side by side.
    xp.info = {}
    for _, place in ipairs(DataBar.XP_INFO_PLACES) do
        local fs = xp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        Font(fs, "dataBarXp", "value")
        fs:Hide()
        xp.info[place] = fs
    end
    xp.info.LEFT:SetPoint("TOPRIGHT", main, "TOPLEFT", -CFG.PROF_GAP, 0)
    xp.info.LEFT:SetJustifyH("RIGHT")
    xp.info.RIGHT:SetPoint("TOPLEFT", main, "TOPRIGHT", CFG.PROF_GAP, 0)

    local clock = NewGroup()
    clock.width = CFG.CLOCK_WIDTH
    clock:SetWidth(CFG.CLOCK_WIDTH)   -- grows with the font: ApplyFrame
    clock.text = clock:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    clock.text:SetPoint("CENTER", clock, "CENTER", 0, 0)
    Font(clock.text, "dataBarClock", "text", ns.Clock.Plus)
    ns.Clock.Build(clock, Font)
    frame.clock = clock

    frame.profBox, frame.repBox = NewGroup(), NewGroup()
    frame.profs, frame.reps = {}, {}
    for i = 1, ns.CFG.NUM_SLOTS do frame.profs[i] = BuildEntry(frame.profBox, i, OpenProf, ShowProfTooltip, "dataBarProfs") end
    for i = 1, ns.CFG.NUM_REP_SLOTS do frame.reps[i] = BuildEntry(frame.repBox, i, ClickRep, ShowRepTooltip, "dataBarReps") end
    -- "+": a faction for the first empty reputation slot.
    local add = CreateFrame("Button", nil, frame.repBox)
    add:SetSize(CFG.ICON, CFG.ICON)
    add:RegisterForClicks("LeftButtonUp")
    add:SetScript("OnClick", function(self) ns.OpenFactionMenu(self.slot, self) end)
    add:SetScript("OnEnter", function(self)
        ns.Tip:SetOwner(self, TipSide(self))
        ns.Tip:AddLine(L.DATABAR_ADD_REP, 1, 1, 1)
        ns.Tip:AddLine(L.TIP_REP_LEFT, 0.4, 0.8, 1)
        ns.Tip:Show()
    end)
    add:SetScript("OnLeave", HideTooltip)
    add.text = add:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    add.text:SetPoint("CENTER", add, "CENTER", 0, 0)
    add.text:SetText("+")
    Font(add.text, "dataBarReps", "size", CFG.ADD_PLUS)
    add:Hide()
    frame.addRep = add
    -- Compact: left opens the tab, right chooses factions for all slots.
    local compact = CreateFrame("Button", nil, frame.repBox)
    compact:SetHeight(CFG.ICON)
    compact:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    compact:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            ns.OpenFactionMenu(nil, self)
        elseif ToggleCharacter then
            ToggleCharacter("ReputationFrame")
        end
    end)
    compact:SetScript("OnEnter", ShowRepsTooltip)
    compact:SetScript("OnLeave", HideTooltip)
    compact.icon = compact:CreateTexture(nil, "ARTWORK")
    compact.icon:SetSize(CFG.ICON, CFG.ICON)
    compact.icon:SetPoint("LEFT", compact, "LEFT", 0, 0)
    compact.icon:SetTexture(CFG.MEDIA .. "StatRep")
    compact.text = compact:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    compact.text:SetPoint("LEFT", compact.icon, "RIGHT", CFG.ICON_GAP, 0)
    Font(compact.text, "dataBarReps")
    compact:Hide()
    frame.repCompact = compact
    frame.parts = { XP = frame.xp, CLOCK = frame.clock, PROFS = frame.profBox, REPS = frame.repBox }
    for id in pairs(DataBar.STATS) do frame.parts[id] = BuildStat(id) end

    -- The options, fixed at the right edge; the parts on the right line up
    -- left of it.
    local gear = CreateFrame("Button", nil, frame)
    gear:SetSize(CFG.ICON, CFG.ICON)
    gear:SetPoint("RIGHT", frame, "RIGHT", -CFG.PAD, 0)
    gear:RegisterForClicks("LeftButtonUp")
    gear:SetScript("OnClick", function() ns.Window.Toggle() end)
    gear:SetScript("OnEnter", function(self)
        TipOwner(self)
        ns.Tip:AddLine(L.ADDON_NAME, 1, 1, 1)
        ns.Tip:AddLine(L.DATABAR_TIP_OPTIONS, 0.4, 0.8, 1)
        ns.Tip:Show()
    end)
    gear:SetScript("OnLeave", HideTooltip)
    gear.icon = gear:CreateTexture(nil, "ARTWORK")
    gear.icon:SetAllPoints(gear)
    gear.icon:SetTexture(CFG.MEDIA .. "StatOptions")
    frame.gear = gear

    local since = CFG.CLOCK_INTERVAL
    local seenHub, seenTheme, seenColor
    frame:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < CFG.CLOCK_INTERVAL then return end
        since = 0
        if clock:IsShown() then ns.Clock.Update(clock) end
        -- The rate and the time to the level run on with the clock.
        if S("dataBarXpPerHour") or S("dataBarXpToLevel") then DataBar.UpdateXp() end
        -- The hub tells no one when its theme changes: an addon with its own
        -- theme hears nothing, so the hub's ids are checked with the clock
        -- (compared, not formatted: nothing allocated per tick).
        local hub = S("dataBarTheme") and LibForeverThemes.Hub() or nil
        local theme, color = hub and hub.Theme(), hub and hub.Color()
        if hub ~= seenHub or theme ~= seenTheme or color ~= seenColor then
            seenHub, seenTheme, seenColor = hub, theme, color
            DataBar.UpdateStats()
        end
    end)
    DataBar.frame, DataBar.bars = frame, bars
end

-- -----------------------------------------------------------------------------
-- Layout: the parts at each place
-- -----------------------------------------------------------------------------
-- In the order they line up at one place, with their settings' names.
DataBar.PARTS = {
    { id = "XP", key = "dataBarXp" },
    { id = "GOLD", key = "dataBarGold" },
    { id = "DURA", key = "dataBarDura" },
    { id = "BAGS", key = "dataBarBags" },
    { id = "CLOCK", key = "dataBarClock" },
    { id = "PROFS", key = "dataBarProfs" },
    { id = "TIMED", key = "dataBarTimed" },   -- under the professions in the options: they belong together
    { id = "REPS", key = "dataBarReps" },
    { id = "CHAR", key = "dataBarChar" },
    { id = "CURRENCY", key = "dataBarCurrency" },
    { id = "AUCTION", key = "dataBarAuction" },
    { id = "HEARTH", key = "dataBarHearth" },
    { id = "PERF", key = "dataBarPerf" },
    { id = "THEME", key = "dataBarTheme" },
}
-- Five columns: the first starts at the left edge, the last ends at the
-- right one (left of the gear), the three between are centred on 30, 50
-- and 70 % of the width.
DataBar.COLUMNS = { 1, 2, 3, 4, 5 }
DataBar.COLUMN_CENTRE = { [2] = 0.3, [3] = 0.5, [4] = 0.7 }

-- Delegate to Blizzard from a secure button. Calling ToggleAllBags from addon
-- code can taint the item buttons, blocking the next use of a bag item.
-- Opening talents from addon code also tainted the gamepad stance button.
-- Keep the bar movable: position on UIParent, never anchor to the bar.
local function PlaceBlizzardClick(button, name, region, target, tip, mouseButton)
    if button then UnregisterStateDriver(button, "visibility") end
    local left, bottom = region:GetLeft(), region:GetBottom()
    if not (target and region:IsVisible() and left and bottom) then
        if button then button:Hide() end
        return button
    end
    if not button then
        button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
        button:RegisterForClicks(mouseButton .. "Up", mouseButton .. "Down")
        button:SetAttribute("type", "click")
        button:SetScript("OnEnter", tip)
        button:SetScript("OnLeave", HideTooltip)
    end
    button:SetAttribute("clickbutton", target)
    local s = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
    button:SetFrameStrata(region:GetFrameStrata())
    button:SetFrameLevel(region:GetFrameLevel() + 5)
    button:ClearAllPoints()
    button.over = region
    button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * s, bottom * s)
    button:SetSize(region:GetWidth() * s, region:GetHeight() * s)
    button:Show()
    RegisterStateDriver(button, "visibility", "[combat] hide; " .. (S("hideInGroup") and "[group] hide; " or "") .. "show")
    return button
end

local talentClick, talentPending
function DataBar.PlaceTalentClick()
    if not frame then return end
    talentPending = InCombatLockdown()
    if talentPending then return end
    talentClick = PlaceBlizzardClick(talentClick, "ForeverDataBarTalents", frame.xp.talents,
        TalentMicroButton, TalentTooltip, "Any")
end
DataBar.TalentClick = function() return talentClick end   -- the tests

local bagClick, bagPending
local function PlaceBagClick()
    bagPending = InCombatLockdown()
    if bagPending then return end
    bagClick = PlaceBlizzardClick(bagClick, "ForeverDataBarBags", frame.parts.BAGS,
        MainMenuBarBackpackButton, DataBar.STATS.BAGS.tip, "LeftButton")
end

-- The hearthstone, used as the Info Panel does: a SecureActionButton with
-- type "item" (using items is protected), by name. Over the part like the
-- talents' button; in combat hidden (the stone cannot be used there).
local hearthClick, hearthPending
function DataBar.PlaceHearthClick()
    local g = frame and frame.parts.HEARTH
    if not g then return end
    if InCombatLockdown() then
        hearthPending = true
        return
    end
    hearthPending = false
    if not hearthClick then
        hearthClick = CreateFrame("Button", "ForeverDataBarHearth", UIParent, "SecureActionButtonTemplate")
        hearthClick:RegisterForClicks("AnyUp", "AnyDown")
        hearthClick:SetAttribute("type", "item")
        hearthClick:SetScript("OnEnter", DataBar.STATS.HEARTH.tip)
        hearthClick:SetScript("OnLeave", HideTooltip)
    end
    UnregisterStateDriver(hearthClick, "visibility")
    local name, left, bottom = ns.Hearth.Name(), g:GetLeft(), g:GetBottom()
    if not (name and g:IsVisible() and left) then
        hearthClick:Hide()
        return
    end
    hearthClick:SetAttribute("item", name)
    local s = g:GetEffectiveScale() / UIParent:GetEffectiveScale()
    hearthClick:SetFrameStrata(g:GetFrameStrata())
    hearthClick:SetFrameLevel(g:GetFrameLevel() + 5)
    hearthClick:ClearAllPoints()
    hearthClick.over = g
    hearthClick:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * s, bottom * s)
    hearthClick:SetSize(g.width * s, g:GetHeight() * s)
    hearthClick:Show()
    RegisterStateDriver(hearthClick, "visibility", "[combat] hide; " .. (S("hideInGroup") and "[group] hide; " or "") .. "show")
end
DataBar.HearthClick = function() return hearthClick end   -- the tests

-- A cooldown spell to cast from the bar (Timed.LIST, cast = true: Dedicated Study): as the
-- hearthstone, a SecureActionButton (type "spell", by ID) over its slot; hidden in combat.
-- Moved whenever the slots before it change width (UpdateStats).
local castClick, castPending
function DataBar.PlaceCastClick()
    local g = frame and frame.parts.TIMED
    if not g then return end
    if InCombatLockdown() then
        castPending = true
        return
    end
    castPending = false
    local index = ns.Timed.CAST_INDEX
    local entry = ns.Timed.LIST[index]
    local slot = index and g.slots[index]
    local id = entry and ns.Timed.Can(entry)
    if not castClick then
        castClick = CreateFrame("Button", "ForeverDataBarCast", UIParent, "SecureActionButtonTemplate")
        castClick:RegisterForClicks("AnyUp", "AnyDown")
        castClick:SetAttribute("type", "spell")
        castClick:SetScript("OnEnter", function(self) DataBar.STATS.TIMED.slotTip(self, entry) end)
        castClick:SetScript("OnLeave", HideTooltip)
    end
    UnregisterStateDriver(castClick, "visibility")
    local left, bottom = g:GetLeft(), g:GetBottom()
    if not (id and g:IsVisible() and left and slot.icon:IsShown() and slot.from) then
        castClick:Hide()
        return
    end
    castClick:SetAttribute("spell", id)
    local s = g:GetEffectiveScale() / UIParent:GetEffectiveScale()
    castClick:SetFrameStrata(g:GetFrameStrata())
    castClick:SetFrameLevel(g:GetFrameLevel() + 5)
    castClick:ClearAllPoints()
    castClick.over = g
    castClick:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (left + slot.from) * s, bottom * s)
    castClick:SetSize((slot.to - slot.from) * s, g:GetHeight() * s)
    castClick:Show()
    RegisterStateDriver(castClick, "visibility", "[combat] hide; " .. (S("hideInGroup") and "[group] hide; " or "") .. "show")
end
DataBar.CastClick = function() return castClick end   -- the tests

-- Each column lines its parts up by their Order, then in PARTS order, PROF_GAP apart.
-- X shifts only one part. Only bar 1 reserves room for the gear.
local function LayoutBar(bar, at)
    for _, list in ipairs(at) do
        table.sort(list, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return a.n < b.n
        end)
    end
    local width = frame:GetWidth()
    if not width or width <= 0 then width = UIParent:GetWidth() or 0 end
    local gear = bar == frame and frame.gear:IsShown()
    for column, list in ipairs(at) do
        local total = -CFG.PROF_GAP
        for _, e in ipairs(list) do total = total + e.g.width + CFG.PROF_GAP end
        local cursor
        if column == 1 then
            cursor = ns.ThemeArt.TextStart(bar:GetHeight()) or CFG.PAD
        elseif column == 5 then
            cursor = width - CFG.PAD - total - (gear and (CFG.ICON + CFG.PROF_GAP) or 0)
        else
            cursor = width * DataBar.COLUMN_CENTRE[column] - total / 2
        end
        for _, e in ipairs(list) do
            e.g:ClearAllPoints()
            e.g:SetPoint("LEFT", bar, "LEFT", cursor + e.x, 0)
            e.g.x = cursor + e.x
            cursor = cursor + e.g.width + CFG.PROF_GAP
        end
    end
end

function DataBar.Layout()
    if not frame then return end
    local count, at = DataBar.Count(), {}
    for b = 1, count do at[b] = { {}, {}, {}, {}, {} } end
    local function place(p)
        local g = frame.parts[p.id]
        if g and g:IsShown() and g.width > 0 then
            -- A bar beyond the count: bar 1, so no part gets lost when bars are taken away.
            local b = tonumber(S(p.key .. "Bar")) or 1
            if not at[b] then b = 1 end
            if g:GetParent() ~= bars[b] then
                -- SetParent keeps the frame level: raised by hand above the new bar's background
                -- (its children follow).
                g:SetParent(bars[b])
                g:SetFrameLevel(bars[b]:GetFrameLevel() + 1)
            end
            local list = at[b][tonumber(S(p.key .. "Column"))] or at[b][1]
            list[#list + 1] = { g = g, x = S(p.key .. "X"), order = tonumber(S(p.key .. "Order")) or 10, n = #list }
        end
    end
    for _, p in ipairs(DataBar.PARTS) do place(p) end
    -- The data broker feeds after the built-in parts of their column.
    for _, p in ipairs(ns.Broker.Parts()) do place(p) end
    for b = 1, count do LayoutBar(bars[b], at[b]) end
    local clock = frame.clock
    local clockBar = DataBar.BarOf(clock)
    if frame:IsShown() and clock:IsShown() and clock.micro then
        ns.Micro.Place(clock.x, (clockBar.offset or 0) + clockBar:GetHeight() / 2, clockBar.atTop, clock.microLeft, clock.textWidth)
    else
        ns.Micro.Hide()
    end
    DataBar.PlaceTalentClick()
    PlaceBagClick()
    DataBar.PlaceHearthClick()
    DataBar.PlaceCastClick()
end

-- -----------------------------------------------------------------------------
-- Look and values
-- -----------------------------------------------------------------------------
local function Accent()
    local c = ns.Themes.Accent()
    return { c[1], c[2], c[3] }
end

-- An entry's own colour, nil: the accent's (FillEntry).
local function ProfColour(d)
    if d.rank < d.maxRank and S("dataBarProfColours") then return ns.CFG.COLORS[d.key] end
    return nil
end

local function RepColour(d)
    if S("dataBarProfColours") then return d.colour end
    return nil
end

-- One bar at its edge, `offset` in from it (the bars before it at that edge), in the look of all bars.
local function PaintBar(bar, atTop, offset, design)
    local h, alpha = S("dataBarHeight"), S("dataBarAlpha") / 100
    bar.atTop, bar.offset = atTop, offset
    bar:ClearAllPoints()
    local edge = atTop and "TOP" or "BOTTOM"
    local y = atTop and -offset or offset
    bar:SetPoint(edge .. "LEFT", UIParent, edge .. "LEFT", 0, y)
    bar:SetPoint(edge .. "RIGHT", UIParent, edge .. "RIGHT", 0, y)
    bar:SetHeight(h)

    local bg = S("dataBarBgColor")
    bar.bg:SetColorTexture(1, 1, 1, 1)
    if design.fade and bar.bg.SetGradient and CreateColor then
        -- Solid at the screen edge, gone towards the game. VERTICAL runs
        -- from the bottom colour to the top one.
        local solid, clear = CreateColor(bg[1], bg[2], bg[3], alpha), CreateColor(bg[1], bg[2], bg[3], 0)
        if atTop then bar.bg:SetGradient("VERTICAL", clear, solid)
        else bar.bg:SetGradient("VERTICAL", solid, clear) end
    else
        bar.bg:SetColorTexture(bg[1], bg[2], bg[3], alpha)
        bar.bg:SetVertexColor(1, 1, 1, 1)
    end

    -- The edge towards the game.
    local inner = atTop and "BOTTOM" or "TOP"
    bar.edge:ClearAllPoints()
    bar.edge:SetPoint(inner .. "LEFT", bar, inner .. "LEFT", 0, 0)
    bar.edge:SetPoint(inner .. "RIGHT", bar, inner .. "RIGHT", 0, 0)
    local c = Accent()
    bar.edge:SetColorTexture(c[1], c[2], c[3], CFG.EDGE_ALPHA)
    bar.edge:SetShown(S("dataBarEdge"))
    ns.ThemeArt.Style(bar, atTop, h)
end

local function ApplyFrame(design)
    -- Bars at one edge stack in their order: bar 1 at the screen's edge.
    local count, offsets = DataBar.Count(), { TOP = 0, BOTTOM = 0 }
    for i, bar in ipairs(bars) do
        if i > 1 then bar:SetShown(i <= count) end   -- bar 1 shows by DataBar.Wanted
        if i <= count then
            local edge = S(DataBar.PosKey(i)) == "BOTTOM" and "BOTTOM" or "TOP"
            PaintBar(bar, edge == "TOP", offsets[edge], design)
            offsets[edge] = offsets[edge] + S("dataBarHeight")
        end
    end

    ApplyFonts()
    local xpWidth = S("dataBarXpWidth")
    frame.xp.main:SetWidth(xpWidth)
    frame.xp.line:SetWidth(xpWidth)
    frame.xp.line.width = xpWidth
    local xpHeight = TextHeight("dataBarXp") + CFG.TEXT_GAP + design.track
    frame.xp:SetHeight(xpHeight)
    frame.xp.main:SetHeight(xpHeight)
    frame.xp.talents:SetHeight(TextHeight("dataBarXp") + 4)
    frame.gear:SetShown(S("dataBarGear"))
    local ic = ns.Themes.IconColor()
    frame.gear.icon:SetVertexColor(ic[1], ic[2], ic[3], 1)
    -- The clock with the micro menu around it: [icons] 12:34 [icons].
    -- The icons are secure and sit elsewhere (Micro.lua); here only the room.
    local clock, clockOn = frame.clock, S("dataBarClock")
    -- Room for the widest time, so the micro menu does not move at 10 or 12 o'clock (Clock.lua).
    local bodyWidth = ns.Clock.Layout(clock)
    clock.body:SetShown(clockOn)
    clock.textWidth = clockOn and math.max(CFG.CLOCK_WIDTH, bodyWidth + 4) or 0
    local left, right = ns.Micro.Count()
    local step = CFG.ICON + CFG.ICON_GAP
    clock.microLeft, clock.micro = left * step, left + right > 0
    clock.width = clock.microLeft + clock.textWidth + right * step
    clock:SetSize(math.max(1, clock.width), ns.Clock.Size())
    clock.body:ClearAllPoints()
    clock.body:SetPoint("LEFT", clock, "LEFT", clock.microLeft + (clock.textWidth - bodyWidth) / 2, 0)
    clock:SetShown(clockOn or clock.micro)
end

-- Where XP per hour and the time to the level can sit on the XP part.
DataBar.XP_INFO_PLACES = { "LEFT", "RIGHT" }
DataBar.XP_INFOS = { { id = "PerHour", key = "dataBarXpPerHour" }, { id = "ToLevel", key = "dataBarXpToLevel" } }
local INFO_JOIN = "   "

-- The two texts, short for the bar ("--" while the session has no XP yet).
function DataBar.XpInfoText(id, rate, left)
    local none = L.XPINFO_NONE
    if id == "PerHour" then
        local big = BreakUpLargeNumbers or tostring
        return L.DATABAR_PERHOUR:format(rate and big(math.floor(rate)) or none)
    end
    return L.DATABAR_TOLEVEL:format(rate and ns.Xp.Duration(left / rate * 3600) or none)
end

-- place -> text, the shown lines joined.
local function XpInfoByPlace(cur, max)
    local rate, by = ns.Xp.Rate(), {}
    for _, info in ipairs(DataBar.XP_INFOS) do
        if S(info.key) then
            local place = S(info.key .. "Place") == "LEFT" and "LEFT" or "RIGHT"
            local text = DataBar.XpInfoText(info.id, rate, max - cur)
            by[place] = by[place] and (by[place] .. INFO_JOIN .. text) or text
        end
    end
    return by
end

-- The XP part: the line while there is experience to show, its extra
-- texts, "Talents" beside it while points are unspent (at the top level
-- too).
function DataBar.UpdateXp()
    if not frame then return end
    local xp, design = frame.xp, DataBar.Design()
    local active = ns.Xp.Active()
    local talents = ns.Xp.HasUnspentTalents()
    local shown = S("dataBarXp") and (active or talents) or false
    local before = xp.width
    xp:SetShown(shown)
    xp.main:SetShown(active)
    local infos = {}
    if active then
        local cur, max = UnitXP("player") or 0, UnitXPMax("player") or 1
        local rested = (GetXPExhaustion and GetXPExhaustion()) or 0
        xp.text:SetText(DataBar.XpText(UnitLevel("player"), cur, max))
        PaintLine(xp.line, design, Accent(), cur / max, rested / max, design.segments and design.segments[1])
        infos = XpInfoByPlace(cur, max)
    end
    for place, fs in pairs(xp.info) do
        fs:SetText(infos[place] or "")
        fs:SetShown(infos[place] ~= nil)
    end
    local function textWidth(place)
        return infos[place] and (math.ceil(xp.info[place]:GetStringWidth() or 0) + CFG.PROF_GAP) or 0
    end
    -- The texts on the left push the XP to the right.
    local left = textWidth("LEFT")
    xp.main:ClearAllPoints()
    xp.main:SetPoint("LEFT", xp, "LEFT", left, 0)
    local width = active and (left + S("dataBarXpWidth") + textWidth("RIGHT")) or 0
    xp.talents:SetShown(talents)
    xp.talents.text:SetText(L.DATABAR_TALENTS)
    xp.talents:ClearAllPoints()
    if not active then
        xp.talents:SetPoint("LEFT", xp, "LEFT", 0, 0)
    elseif infos.RIGHT then
        xp.talents:SetPoint("LEFT", xp.info.RIGHT, "RIGHT", CFG.PROF_GAP, 0)
    else
        xp.talents:SetPoint("LEFT", xp.main, "RIGHT", CFG.PROF_GAP, 0)
    end
    if talents then width = width + (width > 0 and CFG.PROF_GAP or 0) + CFG.TALENT_WIDTH end
    xp.width = width
    xp:SetWidth(math.max(1, xp.width))
    if before ~= xp.width or not shown then DataBar.Layout() else DataBar.PlaceTalentClick() end
end

-- One entry at x in its part: icon (professions), name, value, line;
-- colour its own, nil the accent.
-- Returns its width. Icons only: the icon over its line, no texts.
local function FillEntry(b, design, x, colour, name, value, share, icon)
    b.icon:ClearAllPoints()
    b.line:ClearAllPoints()
    b.name:ClearAllPoints()
    b.value:ClearAllPoints()
    b.icon:SetShown(icon ~= nil)
    if icon then
        b.icon:SetTexture(icon)
        local ic = ns.Themes.IconColor(colour)
        b.icon:SetVertexColor(ic[1], ic[2], ic[3], 1)
    end
    local lineWidth, width
    if design.iconsOnly and icon then
        lineWidth = CFG.ICON + 4
        width = lineWidth
        b:SetSize(width, CFG.ICON + CFG.TEXT_GAP + design.track)
        b.icon:SetPoint("TOP", b, "TOP", 0, 0)
        b.name:Hide()
        b.value:Hide()
    else
        lineWidth = S(b.key .. "Width")
        local left = icon and (CFG.ICON + CFG.ICON_GAP) or 0
        width = left + lineWidth
        b:SetSize(width, TextHeight(b.key) + CFG.TEXT_GAP + design.track)
        if icon then b.icon:SetPoint("LEFT", b, "LEFT", 0, 0) end
        b.value:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
        b.name:SetPoint("TOPLEFT", b, "TOPLEFT", left, 0)
        b.name:SetPoint("RIGHT", b.value, "LEFT", -4, 0)
        b.name:SetText(name)
        b.value:SetText(value)
        b.name:Show()
        b.value:Show()
    end
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b.line:SetWidth(lineWidth)
    b.line.width = lineWidth
    PaintLine(b.line, design, colour or Accent(), share, 0, design.segments and design.segments[2])
    b:ClearAllPoints()
    b:SetPoint("LEFT", b:GetParent(), "LEFT", x, 0)
    b:Show()
    return width
end

-- Fills a part's entries left to right from `datas` (nil: empty slot,
-- no gap) and sizes the part.
-- tail: a button after the entries while a slot is empty (the "+").
local function FillPart(box, entries, datas, shown, fill, tail)
    local design, x, empty = DataBar.Design(), 0, nil
    for i, b in ipairs(entries) do
        local d = shown and datas[i] or nil
        b.data = d
        if d then
            x = x + fill(b, d, design, x) + CFG.PROF_GAP
        else
            b:Hide()
            empty = empty or i
        end
    end
    if tail then
        tail.slot = shown and empty or nil
        tail:SetShown(tail.slot ~= nil)
        if tail.slot then
            tail:ClearAllPoints()
            tail:SetPoint("LEFT", box, "LEFT", x, 0)
            x = x + tail:GetWidth() + CFG.PROF_GAP
        end
    end
    box.width = math.max(0, x - CFG.PROF_GAP)
    box:SetSize(math.max(1, box.width), CFG.ICON + CFG.TEXT_GAP + design.track)
    box:SetShown(box.width > 0)
    DataBar.Layout()
end

local function FillProf(b, d, design, x)
    b.skillLine, b.spellOffset = ns.Data.ProfessionInfo(d.name)
    local file = DataBar.ICONS[d.key]
    local skillUps = S("dataBarSkillUps") and not AtFinalCap(d) and #ns.Crafts.SkillUps(b.skillLine, d.rank) or 0
    return FillEntry(b, design, x, ProfColour(d), ns.Data.ProfessionLabel(d), DataBar.ProfValue(d.rank, skillUps),
        d.rank / math.max(1, d.maxRank), file and (CFG.MEDIA .. file) or (d.prof and d.prof.icon))
end

-- The standing, short ("F" for Friendly): the faction's name gets the
-- room. The tooltip keeps the full word.
function DataBar.ShortStanding(d)
    local standing = tonumber(d.standing)
    -- Only Hated (1) .. Exalted (8) have a short word; ns.L answers an
    -- unknown key with the key itself.
    if standing and standing >= 1 and standing <= 8 then return L["DATABAR_STANDING_" .. standing] end
    return d.standingText or ""
end

-- With an icon the standing sits in front of the name, as a profession's.
local function FillRep(b, d, design, x)
    local icon = DataBar.StandingIcon(d.standing)
    return FillEntry(b, design, x, RepColour(d), d.name, icon and "" or DataBar.ShortStanding(d),
        d.rank / math.max(1, d.maxRank), icon)
end

-- Each capped entry can pulse independently. An open profession keeps
-- its steady outline when the pointer acknowledges the reminder.
local function Pulse(outline)
    outline:SetAlpha(0.6 + 0.4 * math.sin(GetTime() * 4))
end

local function ProfOutline(entry, active, pending)
    local outline = entry.outline
    if not active and not pending then
        if outline then
            outline:SetScript("OnUpdate", nil)
            outline:Hide()
        end
        return
    end
    if not outline then
        outline = CreateFrame("Frame", nil, entry)
        outline:SetPoint("CENTER", entry, "CENTER")
        entry.outline = outline
    end
    -- On a very thin bar leave the full height for the icon and the line.
    local height = S("dataBarHeight")
    local inset = height > entry:GetHeight() + 2 * CFG.PROF_OUTLINE_INSET and CFG.PROF_OUTLINE_INSET or 0
    outline:SetSize(entry:GetWidth() + 2 * CFG.PROF_OUTLINE_PAD, height - 2 * inset)
    ns.ThemeArt.PaintRims(outline, ns.Themes.IconColor(), 1)
    outline:SetScript("OnUpdate", pending and Pulse or nil)
    if pending then Pulse(outline) else outline:SetAlpha(1) end
    outline:Show()
end

function DataBar.UpdateProfOutline()
    if not frame then return end
    local active = ns.Crafts.activeLine
    for _, b in ipairs(frame.profs) do
        local visible = b:IsShown() and b.data
        ProfOutline(b, visible and active and b.skillLine == active, visible and ns.Training.Pending(b.data))
    end
end

function DataBar.UpdateProfessions()
    if not frame then return end
    local datas = {}
    local shown = ns.Data.Professions()
    for i = 1, ns.CFG.NUM_SLOTS do datas[i] = shown[i] end
    FillPart(frame.profBox, frame.profs, datas, S("dataBarProfs"), FillProf)
    DataBar.UpdateProfOutline()
end

function DataBar.UpdateReps()
    if not frame then return end
    local datas = {}
    for i = 1, ns.CFG.NUM_REP_SLOTS do datas[i] = ns.Data.RepData(i) end
    local c = Accent()
    frame.addRep.text:SetTextColor(c[1], c[2], c[3])
    local compact = frame.repCompact
    if S("dataBarReps") and S("dataBarRepsCompact") then
        for _, b in ipairs(frame.reps) do b:Hide() end
        frame.addRep:Hide()
        compact.text:SetText(L.DATABAR_COMPACT_REPS)
        local ic = ns.Themes.IconColor()
        compact.icon:SetVertexColor(ic[1], ic[2], ic[3], 1)
        local box = frame.repBox
        box.width = CFG.ICON + CFG.ICON_GAP + math.ceil(compact.text:GetStringWidth() or 0)
        compact:SetWidth(box.width)
        compact:ClearAllPoints()
        compact:SetPoint("LEFT", box, "LEFT", 0, 0)
        compact:Show()
        box:SetSize(box.width, CFG.ICON)
        box:Show()
        DataBar.Layout()
        return
    end
    compact:Hide()
    FillPart(frame.repBox, frame.reps, datas, S("dataBarReps"), FillRep, frame.addRep)
end

-- Gold, durability, bags, theme: value, colour and width; a new width moves the
-- parts beside it.
function DataBar.UpdateStats()
    if not frame then return end
    local moved = false
    for _, p in ipairs(DataBar.PARTS) do
        local def, g = DataBar.STATS[p.id], frame.parts[p.id]
        if def then
            local text, colour, ic
            if S(p.key) then text, colour, ic = def.value() end
            local before = g.width
            if text then
                ic = ic or ns.Themes.IconColor()
                g.icon:SetVertexColor(ic[1], ic[2], ic[3], 1)
                if def.iconFile then g.icon:SetTexture(def.iconFile()) end
                g.text:SetText(text)
                colour = colour or DataBar.TextColour(p.key)
                g.text:SetTextColor(colour[1], colour[2], colour[3])
                local compact = def.compact and S(def.compact.key)
                if compact then
                    g.text:SetText(L[def.compact.label])
                    g.icon:SetTexture(CFG.MEDIA .. def.compact.icon)
                end
                local icon = (def.icon or def.iconFile or compact) and true or false
                g.icon:SetShown(icon)
                g.text:ClearAllPoints()
                if icon then g.text:SetPoint("LEFT", g.icon, "RIGHT", CFG.ICON_GAP, 0) else g.text:SetPoint("LEFT", g, "LEFT", 0, 0) end
                g.text:SetShown(not g.slots or compact)
                -- An empty text (the theme as its icon alone): the icon, no gap.
                local textW = text == "" and not compact and 0 or math.ceil(g.text:GetStringWidth() or 0)
                if def.steady then
                    -- The room of as many zeros: other digits each second do not move the neighbours.
                    g.text:SetText((text:gsub("%d", "0")))
                    textW = math.max(textW, math.ceil(g.text:GetStringWidth() or 0))
                    g.text:SetText(text)
                end
                g.width = (icon and CFG.ICON + (textW > 0 and CFG.ICON_GAP or 0) or 0) + textW
                if g.slots then
                    if compact then
                        for _, slot in ipairs(g.slots) do
                            slot.icon:Hide()
                            slot.text:Hide()
                        end
                        g.plain = L[def.compact.label]
                    else
                        g.width = FillSlots(g, def, colour)
                    end
                end
                g:SetWidth(g.width)
            else
                g.width = 0
            end
            g:SetShown(text ~= nil)
            g.value = text
            moved = moved or before ~= g.width
        end
    end
    if moved then DataBar.Layout() end
    -- The cast slot moves with the times before it, the part's width not always.
    local timed = frame.parts.TIMED
    local from = timed and timed:IsShown() and timed.slots and timed.slots[ns.Timed.CAST_INDEX].from
    if not moved and from ~= frame.castFrom then DataBar.PlaceCastClick() end
    frame.castFrom = from
    -- Refresh the open countdown together with the bar, keeping its anchor.
    if timed and ns.Timed.SLOTS[timed.tipSlot] == ns.Instances and ns.Tooltip.Active():IsOwned(timed) then
        if timed:IsShown() and ns.Instances.Visible() then
            ns.Tip:ClearLines()
            ns.Instances.Tooltip()
        else
            timed.tipSlot = nil
            ns.Tooltip.HideFor(timed)
        end
    end
end

-- -----------------------------------------------------------------------------
-- Data broker feeds (Broker.lua): the feed's icon in its own colours and its
-- text in the bar's font (colour codes in it win); tooltip and click are the
-- feed's.
-- -----------------------------------------------------------------------------
local FEED_FONT = "dataBarFeeds"   -- no font of its own: FontFor gives the bar's

local function FeedTooltip(self)
    local obj = ns.Broker.Object(self.feed)
    if not obj then return end
    -- As LibDataBroker's displays do: the feed's own frame, its OnEnter, or
    -- our GameTooltip for it to fill.
    if obj.tooltip then
        obj.tooltip:ClearAllPoints()
        if DataBar.BarOf(self).atTop then obj.tooltip:SetPoint("TOP", self, "BOTTOM", 0, -4)
        else obj.tooltip:SetPoint("BOTTOM", self, "TOP", 0, 4) end
        obj.tooltip:Show()
    elseif obj.OnEnter then
        obj.OnEnter(self)
    elseif obj.OnTooltipShow then
        -- Blizzard's, whatever the theme: a feed may call any of its methods.
        GameTooltip:SetOwner(self, TipSide(self))
        obj.OnTooltipShow(GameTooltip)
        GameTooltip:Show()
    end
end

local function FeedLeave(self)
    local obj = ns.Broker.Object(self.feed)
    if obj and obj.tooltip then obj.tooltip:Hide() end
    if obj and obj.OnLeave then obj.OnLeave(self) end
    HideTooltip(self)
end

local function FeedClick(self, button)
    local obj = ns.Broker.Object(self.feed)
    if obj and obj.OnClick then obj.OnClick(self, button) end
end

local function BuildFeed(part)
    local g = CreateFrame("Button", nil, frame)
    g.width, g.feed, g.key = 0, part.name, part.key
    g:SetHeight(CFG.ICON)
    g:RegisterForClicks("AnyUp")
    g:SetScript("OnClick", FeedClick)
    g:SetScript("OnEnter", FeedTooltip)
    g:SetScript("OnLeave", FeedLeave)
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetSize(CFG.ICON, CFG.ICON)
    g.icon:SetPoint("LEFT", g, "LEFT", 0, 0)
    g.text = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Font(g.text, FEED_FONT)
    g:Hide()
    frame.parts[part.id] = g
    return g
end

-- Icon and text of one feed; returns whether its width changed.
local function FillFeed(g)
    local obj = S(g.key) and ns.Broker.Object(g.feed) or nil
    local icon = obj and obj.icon
    local text = obj and ns.Broker.Text(g.feed, obj)
    local before = g.width
    g.icon:SetShown(icon ~= nil)
    if icon then
        g.icon:SetTexture(icon)
        local c = obj.iconCoords
        if type(c) == "table" then g.icon:SetTexCoord(c[1], c[2], c[3], c[4]) else g.icon:SetTexCoord(0, 1, 0, 1) end
        g.icon:SetVertexColor(obj.iconR or 1, obj.iconG or 1, obj.iconB or 1, 1)
    end
    g.text:ClearAllPoints()
    g.text:SetPoint("LEFT", g, "LEFT", icon and (CFG.ICON + CFG.ICON_GAP) or 0, 0)
    g.text:SetText(text or "")
    g.text:SetShown(text ~= nil)
    local width = (icon and CFG.ICON or 0) + (icon and text and CFG.ICON_GAP or 0)
        + (text and math.ceil(g.text:GetStringWidth() or 0) or 0)
    g.width = obj and width or 0
    g:SetWidth(math.max(1, g.width))
    g:SetShown(g.width > 0)
    return before ~= g.width
end

-- One feed's attribute changed (Broker.lua): a new width moves its neighbours.
function DataBar.UpdateFeed(part)
    local g = frame and frame.parts[part.id]
    if g and FillFeed(g) then DataBar.Layout() end
end

-- Every feed, built the first time it is seen.
function DataBar.UpdateFeeds()
    if not frame then return end
    local built, moved = false, false
    for _, part in ipairs(ns.Broker.Parts()) do
        if not frame.parts[part.id] then
            BuildFeed(part)
            built = true
        end
    end
    -- A new text needs its font before it is measured.
    if built then ApplyFonts() end
    for _, part in ipairs(ns.Broker.Parts()) do moved = FillFeed(frame.parts[part.id]) or moved end
    if moved then DataBar.Layout() end
end

function DataBar.Update()
    if not frame then return end
    DataBar.UpdateFeeds()
    DataBar.UpdateStats()
    DataBar.UpdateXp()
    DataBar.UpdateProfessions()
    DataBar.UpdateReps()
    DataBar.Layout()
end

function DataBar.UpdateVisibility()
    if not frame then return end
    local was = frame:IsShown()
    frame:SetShown(DataBar.Wanted())
    -- Shown again (out of combat, the group left): the icons come back.
    if frame:IsShown() and not was then DataBar.Layout() end
    if talentPending or frame:IsShown() ~= was then DataBar.PlaceTalentClick() end
    if bagPending or frame:IsShown() ~= was then PlaceBagClick() end
    if hearthPending or frame:IsShown() ~= was then DataBar.PlaceHearthClick() end
    if castPending or frame:IsShown() ~= was then DataBar.PlaceCastClick() end
end

function DataBar.Apply()
    Build()
    -- Blizzard's XP bar only while ours is off.
    ns.Xp.BlizzardBars(not S("dataBarXp"))
    ApplyFrame(DataBar.Design())
    DataBar.Update()
    DataBar.UpdateVisibility()
end

local KEYS = { hideInCombat = true, hideInGroup = true }
Settings.OnChange(function(key)
    if not frame then return end
    if key == nil or KEYS[key] or (type(key) == "string" and key:sub(1, 7) == "dataBar") then DataBar.Apply() end
end)

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP",
    "ENABLE_XP_GAIN", "DISABLE_XP_GAIN", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE",
    "TRAIT_CONFIG_UPDATED", "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_REGEN_DISABLED",
    "PLAYER_MONEY", "UPDATE_INVENTORY_DURABILITY", "BAG_UPDATE_DELAYED", "BAG_UPDATE", "PLAYER_REGEN_ENABLED",
    "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "CURRENCY_DISPLAY_UPDATE", "HEARTHSTONE_BOUND" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        ns.Instances.Tick(true)
        DataBar.Apply()
        -- Buffs, gear and talents all move the combat values: read them each second, as the character window does.
        -- The hearthstone's time left, the frame rate and the latency tick as well.
        C_Timer.NewTicker(1, function()
            ns.Instances.Tick()
            if S("dataBarChar") or S("dataBarHearth") or S("dataBarTimed") or S("dataBarPerf") then DataBar.UpdateStats() end
        end)
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        inCombat = event == "PLAYER_REGEN_DISABLED"
        DataBar.UpdateVisibility()
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        if event == "PLAYER_ENTERING_WORLD" then
            inCombat = UnitAffectingCombat and UnitAffectingCombat("player") and true or false
        end
        DataBar.UpdateVisibility()
        DataBar.UpdateXp()
        DataBar.UpdateStats()
    elseif event == "PLAYER_MONEY" or event == "UPDATE_INVENTORY_DURABILITY" or event:sub(1, 10) == "BAG_UPDATE"
        or event == "CURRENCY_DISPLAY_UPDATE" or event == "HEARTHSTONE_BOUND" then
        DataBar.UpdateStats()
    else
        DataBar.UpdateXp()
    end
end)
