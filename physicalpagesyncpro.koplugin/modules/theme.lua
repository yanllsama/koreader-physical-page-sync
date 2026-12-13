--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/theme.lua
    Global settings helpers, soft color-screen theme palette, and crisp e-ink pill/circle painters.
--]]--

local Theme = {}

function Theme.readGlobalSetting(key, default_val)
    local gs = _G.G_reader_settings
    if gs and type(gs.readSetting) == "function" then
        local v = gs:readSetting(key)
        if v ~= nil then
            return v
        end
    end
    return default_val
end

function Theme.saveGlobalSetting(key, val)
    local gs = _G.G_reader_settings
    if gs and type(gs.saveSetting) == "function" then
        gs:saveSetting(key, val)
    end
end

function Theme.isCalibrationEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_enable_calibration", false) == true
end

function Theme.isFullLayoutLockEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_full_layout_lock", false) == true
end

function Theme.isOverlapMarkerEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_overlap_marker", true) ~= false
end

function Theme.isWizardEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_wizard_enabled", true) ~= false
end

function Theme.getWizardMinScreens()
    local v = tonumber(Theme.readGlobalSetting("yanllsama_pps_wizard_min_screens", 30))
    if not v or v < 0 then return 0 end
    return math.floor(v)
end

function Theme.isCatalogEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_catalog_enabled", true) ~= false
end

function Theme.isDailyGoalEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_daily_goal_enabled", false) == true
end

function Theme.getDailyGoalPages()
    local v = tonumber(Theme.readGlobalSetting("yanllsama_pps_daily_goal_pages", 30))
    if not v or v < 1 then return 30 end
    return math.floor(v)
end

function Theme.isIdleScreenFilterEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_idle_screen_filter", false) == true
end

function Theme.isSessionSummaryEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_session_summary_enabled", false) == true
end

function Theme.isModernBottomTabsEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_modern_bottom_tabs", true) ~= false
end

function Theme.hasColorHardware()
    local ok_dev, Device = pcall(require, "device")
    if not ok_dev or not Device then return false end
    if type(Device.hasColorScreen) == "function" then
        local ok_c, res = pcall(Device.hasColorScreen, Device)
        if ok_c and res then return true end
    end
    if Device.screen and type(Device.screen.isColorScreen) == "function" then
        local ok_c, res = pcall(Device.screen.isColorScreen, Device.screen)
        if ok_c and res then return true end
    end
    return false
end

function Theme.isSoftColorThemeEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_soft_color_theme", true) ~= false
end

Theme.COLOR_PRESETS = {
    {
        id = "slate",
        accent = "#3B6E8C",
        accent_soft_bg = "#EBF2F6",
        accent_border = "#9AB6C7",
        success = "#477A6C",
        success_soft_bg = "#E8F3EF",
        pill_bg = "#F3F6F8",
        track_bg = "#DCE5EC",
        divider = "#D5DFE7",
    },
    {
        id = "sage",
        accent = "#3F7665",
        accent_soft_bg = "#E8F3EF",
        accent_border = "#94BBAE",
        success = "#3F7665",
        success_soft_bg = "#E8F3EF",
        pill_bg = "#F2F7F5",
        track_bg = "#D8E8E2",
        divider = "#CFE0DA",
    },
    {
        id = "terracotta",
        accent = "#A65642",
        accent_soft_bg = "#F8EEEB",
        accent_border = "#CFA094",
        success = "#477A6C",
        success_soft_bg = "#E8F3EF",
        pill_bg = "#FAF5F3",
        track_bg = "#ECDDD8",
        divider = "#E4D3CD",
    },
    {
        id = "plum",
        accent = "#6D5486",
        accent_soft_bg = "#F2EEF7",
        accent_border = "#B3A1C7",
        success = "#477A6C",
        success_soft_bg = "#E8F3EF",
        pill_bg = "#F7F5FA",
        track_bg = "#E4DCEE",
        divider = "#DCD3E6",
    },
    {
        id = "amber",
        accent = "#9A6E2F",
        accent_soft_bg = "#F8F2E7",
        accent_border = "#CEB58E",
        success = "#477A6C",
        success_soft_bg = "#E8F3EF",
        pill_bg = "#FAF7F2",
        track_bg = "#EDE3D2",
        divider = "#E5DAC7",
    },
    {
        id = "rose",
        accent = "#9A546A",
        accent_soft_bg = "#F8EEF1",
        accent_border = "#CCA1AE",
        success = "#477A6C",
        success_soft_bg = "#E8F3EF",
        pill_bg = "#FAF4F6",
        track_bg = "#ECDCE1",
        divider = "#E4D2D8",
    },
}

function Theme.getSoftColorPresetId()
    local id = Theme.readGlobalSetting("yanllsama_pps_soft_color_preset", "slate")
    for _, p in ipairs(Theme.COLOR_PRESETS) do
        if p.id == id then return id end
    end
    return "slate"
end

function Theme.setSoftColorPresetId(id)
    Theme.saveGlobalSetting("yanllsama_pps_soft_color_preset", id or "slate")
end

function Theme.isNavChapterTicksEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_nav_chapter_ticks", true) ~= false
end

function Theme.isNavStripEnabled()
    return Theme.readGlobalSetting("yanllsama_pps_nav_strip_enabled", true) ~= false
end

function Theme.isAdvancedGridOpen()
    return Theme.readGlobalSetting("yanllsama_pps_show_advanced_grid", false) == true
end

function Theme.getPalette()
    local ok_bb, Blitbuffer = pcall(require, "ffi/blitbuffer")
    local ok_dev, Device = pcall(require, "device")
    if not ok_bb or not Blitbuffer then return nil end

    local is_color = false
    if ok_dev and Device and Theme.isSoftColorThemeEnabled() then
        if type(Device.hasColorScreen) == "function" then
            local ok_c, res = pcall(Device.hasColorScreen, Device)
            if ok_c and res then is_color = true end
        end
        if not is_color and Device.screen and type(Device.screen.isColorScreen) == "function" then
            local ok_c, res = pcall(Device.screen.isColorScreen, Device.screen)
            if ok_c and res then is_color = true end
        end
    end

    local function hex(s, fallback)
        if is_color and type(Blitbuffer.colorFromString) == "function" then
            local ok_h, c = pcall(Blitbuffer.colorFromString, s)
            if ok_h and c then return c end
        end
        return fallback
    end

    local preset_id = Theme.getSoftColorPresetId()
    local pr = Theme.COLOR_PRESETS[1]
    for _, item in ipairs(Theme.COLOR_PRESETS) do
        if item.id == preset_id then
            pr = item
            break
        end
    end

    return {
        is_color = is_color,
        preset_id = preset_id,
        surface = Blitbuffer.COLOR_WHITE,
        text = hex("#1F2933", Blitbuffer.COLOR_BLACK),
        muted = hex("#5A6875", Blitbuffer.COLOR_DARK_GRAY),
        accent = hex(pr.accent, Blitbuffer.COLOR_BLACK),
        accent_soft_bg = hex(pr.accent_soft_bg, Blitbuffer.COLOR_WHITE),
        accent_border = hex(pr.accent_border, Blitbuffer.COLOR_DARK_GRAY),
        success = hex(pr.success, Blitbuffer.COLOR_BLACK),
        success_soft_bg = hex(pr.success_soft_bg, Blitbuffer.COLOR_WHITE),
        pill_bg = hex(pr.pill_bg, Blitbuffer.COLOR_WHITE),
        track_bg = hex(pr.track_bg, Blitbuffer.COLOR_LIGHT_GRAY),
        divider = hex(pr.divider, Blitbuffer.COLOR_LIGHT_GRAY),
        disabled_border = hex("#DCE2E8", Blitbuffer.COLOR_LIGHT_GRAY),
        disabled_text = Blitbuffer.COLOR_GRAY,
        white = Blitbuffer.COLOR_WHITE,
        black = Blitbuffer.COLOR_BLACK,
    }
end

function Theme.paintPill(bb, px, py, pw, ph, color)
    if pw <= 0 or ph <= 0 then return end
    local r = math.min(pw, ph) / 2.0
    for row = 0, ph - 1 do
        local dy = (row + 0.5) - ph * 0.5
        local inset = 0
        if math.abs(dy) < r then
            inset = math.ceil(r - math.sqrt(r * r - dy * dy))
        end
        local rw = pw - 2 * inset
        if rw > 0 then
            bb:paintRect(px + inset, py + row, rw, 1, color)
        end
    end
end

function Theme.paintCircle(bb, cx, cy, r, color)
    for row = -r, r do
        local half = math.floor(math.sqrt(r * r - row * row) + 0.5)
        if half > 0 then
            bb:paintRect(cx - half, cy + row, half * 2, 1, color)
        end
    end
end

-- Crisp e-ink minimalist vector icon painter (skip_back, skip_fwd, prev, next, close, undo)
function Theme.paintMinimalIcon(bb, kind, cx, cy, sz, color)
    local s = math.max(10, math.floor(sz or 16))
    local half = math.floor(s / 2)
    local stroke = math.max(2, math.floor(s / 8))

    if kind == "prev" or kind == "next" then
        local dir = (kind == "prev") and -1 or 1
        local arm = math.max(4, math.floor(s * 0.34))
        for i = 0, arm do
            local px = cx + dir * (math.floor(arm / 2) - i)
            bb:paintRect(px, cy - i, stroke, stroke, color)
            bb:paintRect(px, cy + i - stroke + 1, stroke, stroke, color)
        end
    elseif kind == "skip_back" or kind == "skip_fwd" then
        local dir = (kind == "skip_back") and -1 or 1
        local h = math.max(8, math.floor(s * 0.58))
        local hh = math.floor(h / 2)
        local bar_x = cx + dir * math.floor(s * 0.30)
        bb:paintRect(bar_x - math.floor(stroke / 2), cy - hh, stroke, h, color)
        -- Filled sleek triangle pointing toward the bar
        local tri_w = math.max(5, math.floor(s * 0.36))
        local tip_x = bar_x - dir * (stroke + 1)
        for dx = 0, tri_w do
            local t = dx / math.max(1, tri_w)
            local span = math.floor(t * hh + 0.5)
            local px = tip_x - dir * dx
            bb:paintRect(px, cy - span, 1, span * 2 + 1, color)
        end
    elseif kind == "close" then
        local arm = math.max(4, math.floor(s * 0.32))
        for i = -arm, arm do
            bb:paintRect(cx + i, cy + i, stroke, stroke, color)
            bb:paintRect(cx + i, cy - i, stroke, stroke, color)
        end
    end
end

return Theme
