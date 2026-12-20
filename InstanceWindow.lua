local _, ns = ...
local I, L = ns.Instances, ns.L
local Window = {}
ns.InstanceWindow = Window

local NAME = "ForeverDataBarDungeons"
local PAGE, PAD, GAP, TITLE = 8, 16, 18, 32
local ICON_GAP, LIVE_HEIGHT, FOOTER = 7, 62, 34
local COLUMNS, LIVE_FIELDS, MIN_WIDTH = 7, 5, 540
local GOLD = { 1, .82, .32 }
local frame

local function duration(seconds)
    local hours = math.floor(seconds / 3600)
    local time = ("%02d:%02d"):format(math.floor(seconds / 60) % 60, seconds % 60)
    return hours > 0 and hours .. ":" .. time or time
end

local function label(parent, align)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetJustifyH(align or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function button(parent, text, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(30, 26)
    b.text = label(b, "CENTER")
    b.text:SetPoint("CENTER")
    b.text:SetText(text)
    b:SetScript("OnClick", fn)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, .12)
    return b
end

local function turn(delta)
    frame.page = frame.page + delta
    Window.Update()
end

local function build()
    local f = CreateFrame("Frame", NAME, UIParent)
    frame = f
    f:Hide()
    f:SetFrameStrata("HIGH")
    f:SetPoint("TOP", UIParent, "CENTER", 0, 190)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d) turn(-d) end)
    if UISpecialFrames then table.insert(UISpecialFrames, NAME) end
    local bar = CreateFrame("Frame", nil, f)
    f.bar = bar
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    ns.ThemeArt.BuildWindow(f, bar)
    f.title = label(bar)
    f.close = button(bar, "X", function() f:Hide() end)
    f.close:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
    f.prev = button(f, "<", function() turn(-1) end)
    f.next = button(f, ">", function() turn(1) end)
    f.pages = label(f, "CENTER")
    f.pages:SetPoint("BOTTOM", f, "BOTTOM", 0, 13)
    f.prev:SetPoint("RIGHT", f.pages, "LEFT", -8, 0)
    f.next:SetPoint("LEFT", f.pages, "RIGHT", 8, 0)
    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.measure = f:CreateFontString(nil, "OVERLAY")
    f.measure:Hide()
    f.empty = label(f, "CENTER")
    f.rows = {}
    for i = 1, PAGE + 1 do
        local row = CreateFrame("Frame", nil, f)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints()
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.cells = {}
        for j = 1, COLUMNS do row.cells[j] = label(row, j == 1 and "LEFT" or "RIGHT") end
        f.rows[i] = row
    end
    f.live = CreateFrame("Frame", nil, f)
    f.live.bg = f.live:CreateTexture(nil, "BACKGROUND")
    f.live.bg:SetAllPoints()
    f.live.icon = f.live:CreateTexture(nil, "ARTWORK")
    f.live.fields = {}
    for i = 1, LIVE_FIELDS do
        local align = i == 1 and "LEFT" or "RIGHT"
        f.live.fields[i] = { label(f.live, align), label(f.live, align) }
    end
end

local function paint(fs, colour, size)
    ns.DataBar.SetFont(fs, frame.path, size or frame.size, frame.outline)
    fs:SetTextColor(colour[1], colour[2], colour[3], 1)
end

local function style()
    local f, rim = frame, ns.ThemeArt.WindowRim()
    f.path, f.size, f.outline, f.colour = ns.DataBar.FontFor("dataBar")
    f.size = math.max(12, math.min(16, f.size))
    f.accent = ns.Themes.Accent()
    f.full = nil
    f.bar:ClearAllPoints()
    f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", rim, -rim)
    f.bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -rim, -rim)
    f.bar:SetHeight(TITLE)
    f.title:ClearAllPoints()
    f.title:SetPoint("LEFT", f.bar, "LEFT", ns.ThemeArt.TitleStart(TITLE) or PAD, 0)
    f.title:SetText(L.INSTANCE_STATS)
    paint(f.title, f.accent, f.size + 2)
    for _, fs in ipairs({ f.close.text, f.prev.text, f.next.text, f.pages }) do paint(fs, f.accent) end
    paint(f.measure, f.colour)
    paint(f.empty, f.colour)
    f.empty:SetText(L.INSTANCE_EMPTY)
    f.rule:SetColorTexture(f.accent[1], f.accent[2], f.accent[3], .6)
    f.live.bg:SetColorTexture(unpack(ns.ThemeArt.CardColour()))
end

local function liveFields(live)
    return { { L.INSTANCE_LIVE, live.name }, { L.INSTANCE_FREE_IN, live.remaining or "—" },
        { L.INSTANCE_TIME, duration(live.seconds) },
        { L.INSTANCE_LOOT, I.Money(live.value) }, { L.INSTANCE_RATE, I.Money(live.rate) } }
end

local function cells(d)
    if not d then
        return { L.INSTANCE_DUNGEON, L.INSTANCE_FREE_IN, L.INSTANCE_RUNS, L.INSTANCE_AVG_TIME,
            L.INSTANCE_AVG_LOOT, L.INSTANCE_RATE, L.INSTANCE_BEST }
    end
    return { d.name, d.remaining or "—", tostring(d.count), duration(d.duration), I.Money(d.average), I.Money(d.rate), I.Money(d.best) }
end

-- Measure every page, including the coin textures. Switching pages must
-- not move either the columns or the paging buttons.
local function layout(data, fields)
    local f, widths, liveWidths = frame, {}, {}
    local function width(text) return ns.Tooltip.MeasureText(f.measure, text) + 3 end
    for i = 0, #data do
        for j, text in ipairs(cells(data[i])) do
            widths[j] = math.max(widths[j] or 0, width(text))
        end
    end
    widths[1] = widths[1] + f.icon + ICON_GAP
    local w, liveW = 2 * PAD + (#widths - 1) * GAP, 2 * PAD
    for _, column in ipairs(widths) do w = w + column end
    if fields then
        local coinWidth = width(I.Money(I.LOOT_WIDTH_SAMPLE))
        liveW = liveW + f.icon + ICON_GAP + (#fields - 1) * GAP
        for j, pair in ipairs(fields) do
            liveWidths[j] = math.max(width(pair[1]), width(pair[2]), j > 3 and coinWidth or 0)
            liveW = liveW + liveWidths[j]
        end
    end
    local full = math.max(w, liveW, width(L.INSTANCE_EMPTY) + 2 * PAD, MIN_WIDTH)
    widths[1] = widths[1] + full - w
    return full, widths, liveWidths
end

local function showLive(fields, widths, full, map)
    local f, panel = frame, frame.live
    panel:SetShown(fields ~= nil)
    if not fields then return end
    panel:SetPoint("TOPLEFT", f, "TOPLEFT", PAD / 2, -TITLE - 8)
    panel:SetSize(full - PAD, LIVE_HEIGHT - 6)
    panel.icon:SetSize(f.icon, f.icon)
    panel.icon:SetTexture(I.Icon(map))
    panel.icon:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD / 2, 9)
    local x = -PAD / 2
    for i = #fields, 1, -1 do
        local side = i == 1 and "TOPLEFT" or "TOPRIGHT"
        for j, fs in ipairs(panel.fields[i]) do
            paint(fs, j == 1 and f.accent or (i > 3 and GOLD or f.colour))
            fs:SetText(fields[i][j])
            fs:ClearAllPoints()
            fs:SetPoint(side, panel, side, i == 1 and PAD / 2 + f.icon + ICON_GAP or x,
                j == 1 and -9 or -31)
        end
        x = x - widths[i] - GAP
    end
end

local function showRow(row, d, widths, y, liveMap)
    local f = frame
    local current = d and liveMap == d.map
    local tint = current and f.accent or f.colour
    row:SetPoint("TOPLEFT", f, "TOPLEFT", PAD / 2, -y)
    row:SetSize(f.full - PAD, f.rowH)
    row.bg:SetColorTexture(tint[1], tint[2], tint[3], current and .12 or .045)
    row.bg:SetShown(d ~= nil)
    row.icon:SetShown(d ~= nil)
    if d then
        row.icon:SetSize(f.icon, f.icon)
        row.icon:SetPoint("LEFT", row, "LEFT", PAD / 2, 0)
        row.icon:SetTexture(I.Icon(d.map))
    end
    local x = PAD / 2
    for j, text in ipairs(cells(d)) do
        local fs = row.cells[j]
        paint(fs, not d and f.accent or (j == 2 and d.remaining and f.accent or tint))
        fs:SetText(text)
        fs:ClearAllPoints()
        if j == 1 then fs:SetPoint("LEFT", row, "LEFT", x + f.icon + ICON_GAP, 0)
        else fs:SetPoint("RIGHT", row, "LEFT", x + widths[j], 0) end
        x = x + widths[j] + GAP
    end
    row:Show()
end

function Window.Update()
    local f = frame
    if not f or not f:IsShown() then return end
    local data, live = I.Statistics()
    local pages = math.max(1, math.ceil(#data / PAGE))
    f.page = math.max(1, math.min(pages, f.page))
    local fields = live and liveFields(live)
    f.icon, f.rowH = f.size + 6, f.size + 14
    local full, widths, liveWidths = layout(data, fields)
    local y = TITLE + 10 + (live and LIVE_HEIGHT or 0)
    local height = y + (1 + math.min(PAGE, math.max(2, #data))) * f.rowH + PAD
    local outer = height + (pages > 1 and FOOTER or 0)
    if f.full ~= full or f.outer ~= outer then
        f.full, f.outer = full, outer
        f:SetSize(full, outer)
        ns.ThemeArt.StyleWindow(f, f.bar)
    end
    showLive(fields, liveWidths, full, live and live.map)
    showRow(f.rows[1], nil, widths, y)
    y = y + f.rowH
    f.rule:SetPoint("TOPLEFT", f, "TOPLEFT", PAD / 2, -y)
    f.rule:SetSize(full - PAD, 1)
    for i = 1, PAGE do
        local d = data[(f.page - 1) * PAGE + i]
        if d then showRow(f.rows[i + 1], d, widths, y + 3, live and live.map)
        else f.rows[i + 1]:Hide() end
        y = y + f.rowH
    end
    f.empty:SetShown(#data == 0)
    f.empty:SetPoint("TOP", f, "TOP", 0, -height + PAD + f.rowH * 1.25)
    f.prev:SetShown(f.page > 1)
    f.next:SetShown(f.page < pages)
    f.pages:SetShown(pages > 1)
    f.pages:SetText(f.page .. " / " .. pages)
end

function Window.Toggle()
    if not frame then build() end
    if frame:IsShown() then frame:Hide(); return end
    frame.page = 1
    style()
    frame:Show()
    Window.Update()
end

ns.Settings.OnChange(function()
    if frame and frame:IsShown() then
        style()
        Window.Update()
    end
end)
