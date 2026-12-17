local _, ns = ...
local A, L = ns.Auction, ns.L
local Window = {}
ns.AuctionWindow = Window

local ROWS, TIP_ROWS, GAP = 9, 18, 14
local LOAD_INTERVAL, REDRAW_INTERVAL, LOAD_TIMEOUT = 0.05, 0.25, 10
local BASE_HEIGHT, MIN_ROWS = 163, 3
local NAME = "ForeverDataBarPrices"
local MEDIA = "Interface\\AddOns\\ForeverDataBar\\Media\\"
local frame

local function Paint(fs, color, alpha)
    fs:SetTextColor(color[1], color[2], color[3], alpha or 1)
end

local function Label(parent, align)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetJustifyH(align or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function Money(price)
    if not price then return "—" end
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        return C_CurrencyInfo.GetCoinTextureString(price, 12)
    end
    local g, s, c = math.floor(price / 10000), math.floor(price / 100) % 100, price % 100
    return (g > 0 and g .. "g " or "") .. (s > 0 and s .. "s " or "") .. (c > 0 and c .. "c" or "")
end

local function Cells(parent)
    return { Label(parent), Label(parent, "RIGHT"), Label(parent, "RIGHT") }
end

local function Fill(cells, id, heading, size)
    local price, age, err
    if id then price, age, err = A.Price(id) end
    local color = id and ns.DataBar.TextColour("dataBar") or ns.Themes.Accent()
    for _, cell in ipairs(cells) do Paint(cell, color) end
    if id then
        local quality = C_Item.GetItemQualityByID(id)
        if not (issecretvalue and issecretvalue(quality)) and quality and C_Item.GetItemQualityColor then
            local r, g, b = C_Item.GetItemQualityColor(quality)
            cells[1]:SetTextColor(r, g, b)
        end
        cells[1]:SetText(("|T%s:%d|t  %s"):format(C_Item.GetItemIconByID(id) or 134400, size + 3, A.Name(id)))
        cells[2]:SetText(Money(price))
        cells[3]:SetText(age)
    else
        cells[1]:SetText(heading)
        cells[2]:SetText(L.AUCTION_PRICE)
        cells[3]:SetText(L.AUCTION_AGE)
    end
    return err
end

local function Position(cells, parent, x, y, widths)
    for i, fs in ipairs(cells) do
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        fs:SetWidth(widths[i])
        x = x + widths[i] + GAP
    end
end

-- An independent table on each tooltip, the same embedding as reputation.
local tables = {}
function Window.FavoriteTable()
    local fav = A.Favorites()
    if #fav == 0 then return end
    local tip = ns.Tooltip.Active()
    local t = tables[tip]
    if not t then
        t = CreateFrame("Frame", nil, tip)
        tables[tip] = t
        t.rows = {}
        t.measure = UIParent:CreateFontString(nil, "OVERLAY")
        t.measure:Hide()
        t:SetScript("OnHide", function() tip:SetMinimumWidth(0) end)
        tip:HookScript("OnTooltipCleared", function() t:Hide() end)
    end
    local path, size, outline = ns.DataBar.FontFor("dataBar")
    ns.DataBar.SetFont(t.measure, path, size, outline)
    local n, widths = math.min(TIP_ROWS, #fav), { 0, 0, 0 }
    for i = 1, n + 1 do
        local cells = t.rows[i] or Cells(t)
        t.rows[i] = cells
        Fill(cells, fav[i - 1], L.AUCTION_FAVORITES, size)
        for j, fs in ipairs(cells) do
            fs:Show()
            ns.DataBar.SetFont(fs, path, size, outline)
            widths[j] = math.max(widths[j], ns.Tooltip.MeasureText(t.measure, fs:GetText()) + 3)
        end
    end
    for i, cells in ipairs(t.rows) do
        if i <= n + 1 then Position(cells, t, 0, (i - 1) * (size + 8), widths)
        else for _, fs in ipairs(cells) do fs:Hide() end end
    end
    t.width, t.height = widths[1] + widths[2] + widths[3] + 2 * GAP, (n + 1) * (size + 8)
    t:SetSize(t.width, t.height)
    ns.Tooltip.Embed(tip, t)
    if #fav > n then ns.Tip:AddLine(L.AUCTION_MORE:format(#fav - n), 0.8, 0.8, 0.8) end
end

local function ItemTip(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. row.id)
    GameTooltip:Show()
end

local function Results()
    local f = frame
    local text = f.edit:GetText()
    if issecretvalue and issecretvalue(text) then return end
    local matches, favorites = A.Search(f.index, text or "")
    f.offset = math.max(0, math.min(f.offset, #matches - ROWS))
    f:SetHeight(BASE_HEIGHT + math.max(MIN_ROWS, math.min(ROWS, #matches)) * f.rowH)
    f.hint:SetShown((text or "") == "")
    Fill(f.headers, nil, favorites and L.AUCTION_FAVORITES or L.AUCTION_RESULTS:format(#matches))
    local saved, err = {}
    for _, id in ipairs(A.Favorites()) do saved[id] = true end
    local accent = ns.Themes.Accent()
    for i, row in ipairs(f.rows) do
        row.id = matches[i + f.offset]
        row:SetShown(row.id ~= nil)
        if row.id then
            err = Fill(row.cells, row.id, nil, f.size) or err
            row.star:SetVertexColor(accent[1], accent[2], accent[3], saved[row.id] and 1 or 0.28)
        end
        if GameTooltip:IsOwned(row) then
            if row.id then ItemTip(row) else GameTooltip:Hide() end
        end
    end
    local busy = #f.index.queue > 0 or next(f.index.waiting)
    local noScan = not busy and not next(f.index.words) and not f.index.missing
    f.message:SetText(err or (f.index.missing and L.AUCTION_ID_ONLY) or (noScan and L.AUCTION_SCAN)
        or (busy and not favorites and #matches == 0 and L.AUCTION_LOADING) or L.AUCTION_STAR)
    f.empty:SetText(favorites and L.AUCTION_EMPTY or L.AUCTION_NONE)
    f.empty:SetShown(#matches == 0 and (favorites or (not noScan and not busy and not f.index.missing)))
    f.source:SetText(A.SourceText())
    f.undo:SetShown(f.removed ~= nil)
    f.prev:SetShown(f.offset > 0)
    f.next:SetShown(f.offset + ROWS < #matches)
end

local function Scroll(delta)
    frame.offset = frame.offset + delta
    Results()
end

local function ToggleRow(row)
    local i = A.ToggleFavorite(row.id)
    frame.removed = i and { id = row.id, pos = i } or nil
    Results()
end

local function Undo()
    local removed = frame.removed
    if not removed then return end
    table.insert(A.Favorites(), removed.pos, removed.id)
    frame.removed = nil
    Results()
end

local function Button(parent, caption, width, fn)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 26)
    button.text = Label(button, "CENTER")
    button.text:SetPoint("CENTER")
    button.text:SetText(caption)
    local glow = button:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetColorTexture(1, 1, 1, 0.12)
    button:SetScript("OnClick", fn)
    return button
end

local function Build()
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
    f:SetScript("OnMouseWheel", function(_, delta) Scroll(-delta) end)
    if UISpecialFrames then table.insert(UISpecialFrames, NAME) end
    local bar = CreateFrame("Frame", nil, f)
    f.bar = bar
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    ns.ThemeArt.BuildWindow(f, bar)
    f.title = Label(bar)
    f.close = Button(bar, "X", 32, function() f:Hide() end)
    f.close:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
    local edit = CreateFrame("EditBox", nil, f)
    f.edit = edit
    edit:SetAutoFocus(false)
    edit:SetTextInsets(9, 9, 0, 0)
    edit:SetMaxLetters(255)
    edit:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", GAP, -10)
    edit:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", -GAP, -10)
    edit:SetHeight(30)
    edit.bg = edit:CreateTexture(nil, "BACKGROUND")
    edit.bg:SetAllPoints()
    f.hint = Label(edit)
    f.hint:SetPoint("LEFT", edit, "LEFT", 9, 0)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnTextChanged", function()
        if f.index then f.offset = 0; Results() end
    end)
    if hooksecurefunc and ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
            if not f:IsShown() or not edit:HasFocus() then return end
            local id = A.LinkID(link)
            if id then edit:SetText(tostring(id)); edit:HighlightText() end
        end)
    end

    f.headers, f.rows = Cells(f), {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, f)
        f.rows[i] = row
        row.cells = Cells(row)
        row.star = row:CreateTexture(nil, "ARTWORK")
        row.star:SetSize(15, 15)
        row.star:SetPoint("LEFT", row, "LEFT", 3, 0)
        row.star:SetTexture(MEDIA .. "AuctionStar")
        local glow = row:CreateTexture(nil, "HIGHLIGHT")
        glow:SetAllPoints()
        glow:SetColorTexture(1, 1, 1, 0.10)
        row:SetScript("OnEnter", ItemTip)
        row:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        row:SetScript("OnClick", ToggleRow)
    end
    f.empty, f.message, f.source = Label(f), Label(f), Label(f)
    f.empty:SetPoint("CENTER")
    f.message:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", GAP, 38)
    f.source:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", GAP, GAP)
    f.undo = Button(f, "", 112, Undo)
    f.undo:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -85, 8)
    f.prev = Button(f, "<", 32, function() Scroll(-ROWS) end)
    f.next = Button(f, ">", 32, function() Scroll(ROWS) end)
    f.prev:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -45, 8)
    f.next:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 8)
    f:SetScript("OnHide", function()
        edit:ClearFocus()
        f:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        f:UnregisterEvent("PLAYER_REGEN_DISABLED")
        for _, row in ipairs(f.rows) do if GameTooltip:IsOwned(row) then GameTooltip:Hide() end end
        f.index, f.removed = nil, nil
    end)
    f:SetScript("OnEvent", function(_, event, id, ok)
        if event == "PLAYER_REGEN_DISABLED" then edit:ClearFocus(); return end
        if A.Loaded(f.index, id, ok) then f.changed = true end
    end)
    f:SetScript("OnUpdate", function(_, elapsed)
        f.elapsed = f.elapsed + elapsed
        if f.elapsed < LOAD_INTERVAL then return end
        f.redraw = f.redraw + f.elapsed
        f.elapsed = 0
        if A.HasNewScan(f.index) then
            f.index, f.offset, f.changed = A.Index(), 0, true
        end
        if #f.index.queue > 0 then
            A.Advance(f.index)
            f.changed, f.deadline = true, GetTime() + LOAD_TIMEOUT
        elseif next(f.index.waiting) and GetTime() > f.deadline then
            f.index.waiting, f.changed = {}, true
        end
        if f.changed and (f.redraw >= REDRAW_INTERVAL or (#f.index.queue == 0 and not next(f.index.waiting))) then
            Results()
            f.redraw, f.changed = 0, false
        end
    end)
end

local function Style()
    local f, rim = frame, ns.ThemeArt.WindowRim()
    local path, size, outline, color = ns.DataBar.FontFor("dataBar")
    size = math.max(12, math.min(16, size))
    f.size = size
    local width, rowH = 490 + (size - 12) * 24, size + 13
    local priceW, ageW = size * 10, size * 6
    local widths = { width - 4 * GAP - 24 - priceW - ageW, priceW, ageW }
    f.rowH = rowH
    f:SetSize(width, BASE_HEIGHT + ROWS * rowH)
    f.bar:ClearAllPoints()
    f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", rim, -rim)
    f.bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -rim, -rim)
    f.bar:SetHeight(30)
    ns.ThemeArt.StyleWindow(f, f.bar)
    f.title:ClearAllPoints()
    f.title:SetPoint("LEFT", f.bar, "LEFT", ns.ThemeArt.TitleStart(30) or GAP, 0)
    f.title:SetText(L.DATABAR_PART_AUCTION)
    f.hint:SetText(L.AUCTION_SEARCH)
    f.undo.text:SetText(L.AUCTION_UNDO)
    f.edit.bg:SetColorTexture(unpack(ns.ThemeArt.CardColour()))
    f.edit:SetFont(path, size, outline)
    Paint(f.edit, color)
    for _, fs in ipairs({ f.empty, f.hint, f.message, f.source }) do
        ns.DataBar.SetFont(fs, path, size, outline)
        Paint(fs, color, fs == f.hint and 0.65 or 0.9)
    end
    for _, fs in ipairs({ f.title, f.close.text, f.undo.text, f.prev.text, f.next.text }) do
        ns.DataBar.SetFont(fs, path, size + (fs == f.title and 2 or 0), outline)
        Paint(fs, ns.Themes.Accent())
    end
    for _, fs in ipairs(f.headers) do ns.DataBar.SetFont(fs, path, size, outline) end
    Position(f.headers, f, GAP + 24, 82, widths)
    for i, row in ipairs(f.rows) do
        row:SetSize(width - 2 * GAP, rowH)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f, "TOPLEFT", GAP, -102 - (i - 1) * rowH)
        for _, fs in ipairs(row.cells) do ns.DataBar.SetFont(fs, path, size, outline) end
        Position(row.cells, row, 24, 6, widths)
    end
end

function Window.Toggle(favorites)
    if not A.Available() then return end
    if not frame then Build() end
    local f = frame
    if f:IsShown() then
        if favorites then
            f.edit:SetText("")
            f.edit:ClearFocus()
            f.offset = 0
            Results()
        else
            f:Hide()
        end
        return
    end
    f.elapsed, f.redraw, f.offset, f.index = 0, 0, 0, A.Index()
    f.deadline = GetTime() + LOAD_TIMEOUT
    f:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    A.Advance(f.index)
    Style()
    f.edit:SetText("")
    Results()
    f:Show()
    if favorites or InCombatLockdown() then f.edit:ClearFocus() else f.edit:SetFocus() end
end

ns.Settings.OnChange(function()
    if not frame or not frame:IsShown() then return end
    if not ns.Settings.Get("dataBarAuction") then frame:Hide(); return end
    Style()
    Results()
end)
