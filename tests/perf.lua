-- The "FPS and latency" part. Run from run.lua; turns it off again.
return function(ns, M, check)
    local D, Settings = ns.DataBar, ns.Settings
    local g = D.frame.parts.PERF
    local fps = 59.6
    GetFramerate = function() return fps end
    GetNetStats = function() return 1, 2, 32, 80 end
    D.UpdateStats()
    check("perf: off by default", g:IsShown(), false)

    Settings.Set("dataBarPerf", true)
    check("perf: rounded fps, home latency", g.text:GetText(), "60 fps  32 ms")
    check("perf: icon drawn", io.open(ADDONDIR .. "/Media/StatPerf.tga") ~= nil, true)

    -- A narrow 1, as in the game's fonts: the part keeps its width.
    local plain = g.text.GetStringWidth
    g.text.GetStringWidth = function(self) return 6 * #self:GetText() - 3 * select(2, self:GetText():gsub("1", "")) end
    D.UpdateStats()
    local width = g.width
    fps = 11
    local others = {}
    for _, key in ipairs({ "dataBarChar", "dataBarHearth", "dataBarTimed" }) do
        others[key] = Settings.Get(key)
        Settings.Set(key, false)
    end
    M.ticker()
    check("perf: ticks with the other ticking parts off", g.text:GetText(), "11 fps  32 ms")
    check("perf: narrower digits keep the width", g.width, width)
    for key, v in pairs(others) do Settings.Set(key, v) end
    g.text.GetStringWidth = plain

    GameTooltip._lines = nil
    D.STATS.PERF.tip(g)
    local tip = table.concat(GameTooltip._lines, "\n")
    check("perf: tooltip has home and world", tip:find("32 ms", 1, true) ~= nil and tip:find("80 ms", 1, true) ~= nil, true)
    ns.Tooltip.HideFor(g)

    GetFramerate, GetNetStats = nil, nil
    D.UpdateStats()
    check("perf: nothing without the game's numbers", g:IsShown(), false)
    Settings.Set("dataBarPerf", false)
end
