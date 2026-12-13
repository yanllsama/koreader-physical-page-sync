--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/core_engine.lua
    Core Ninja Engine v4, smart sleep/menu timer pause, Book Map & Page Browser alignment,
    Status Summary modal card, iOS Advanced Settings card, and lifecycle hooks.
--]]--

local function loadLocalSubModule(rel_path)
    local info = debug and debug.getinfo and debug.getinfo(1, "S")
    local src = info and info.source or ""
    if src:sub(1, 1) == "@" then
        local dir = src:sub(2):match("^(.*)[/\\][^/\\]+$")
        if dir then
            -- dir is .../modules; resolve relative to plugin root or modules dir
            local root_dir = dir:match("^(.*)[/\\]modules$") or dir
            local full = root_dir .. "/" .. rel_path
            local chunk, err = loadfile(full)
            if chunk then
                return chunk()
            end
            error("Failed to load " .. full .. ": " .. tostring(err))
        end
    end
    return require(rel_path:gsub("%.lua$", ""))
end

local Theme = loadLocalSubModule("modules/theme.lua")
_G._yanllsama_pps_theme = Theme
local ModernAlerts = loadLocalSubModule("modules/modern_alerts.lua")
local PagePreview = loadLocalSubModule("modules/page_preview.lua")
local UiBottom = loadLocalSubModule("modules/ui_bottom.lua")
local UiModals = loadLocalSubModule("modules/ui_modals.lua")
local Onboarding = loadLocalSubModule("modules/onboarding.lua")
local LibraryMenu = loadLocalSubModule("modules/library_menu.lua")
local ProfilesMod = loadLocalSubModule("modules/profiles.lua")
local logger = require("logger")
logger.info("PhysicalPageSync: Initializing patch...")

local BD = require("ui/bidi")
local DataStorage = require("datastorage")
local ok_sq3, SQ3 = pcall(require, "lua-ljsqlite3/init")
if not ok_sq3 or not SQ3 then
    SQ3 = require("sq3")
end
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local InfoMessage = (ModernAlerts and ModernAlerts.InfoMessage) or require("ui/widget/infomessage")
local KeyValuePage = require("ui/widget/keyvaluepage")
local Math = require("optmath")
local datetime = require("datetime")
local ffiUtil = require("ffi/util")
local _ = require("gettext")
local T = ffiUtil.template
local N_ = _.ngettext

local function L(msgid)
    local tr_fn = _G._yanllsama_pps_translate
    if type(tr_fn) == "function" then
        local translated = tr_fn(msgid)
        if translated then
            return translated
        end
    end
    return _(msgid)
end

local function getCurrentReaderUI()
    local ok_rui, ReaderUI = pcall(require, "apps/reader/readerui")
    if ok_rui and ReaderUI and ReaderUI.instance then
        return ReaderUI.instance
    end
    return nil
end

local db_location = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
-- Flush every 5 physical page turns instead of 1 to reduce e-reader flash wear & SQLite fsync stalls.
-- onCloseDocument, onSuspend, and statistics views still flush immediately.
local MAX_PAGETURNS_BEFORE_FLUSH = 5

local function getDbPath(stats)
    return (stats and stats.settings and stats.settings.db_file) or db_location
end

local function withDb(stats, fn)
    local path = getDbPath(stats)
    if not path then return false, nil end
    local conn = SQ3.open(path)
    if not conn then return false, nil end
    local ok, r1, r2, r3, r4, r5, r6 = pcall(fn, conn)
    pcall(conn.close, conn)
    if not ok then
        logger.warn("PhysicalPageSync: SQLite operation failed:", r1)
        return false, nil
    end
    return true, r1, r2, r3, r4, r5, r6
end

local function updateBookPagesInDB(stats, new_pages)
    if not stats or not stats.id_curr_book or not new_pages or new_pages <= 0 then
        return
    end
    withDb(stats, function(conn)
        local stmt = conn:prepare("UPDATE book SET pages = ? WHERE id = ? AND pages != ?;")
        if stmt then
            stmt:reset():bind(new_pages, stats.id_curr_book, new_pages):step()
            stmt:close()
        end
    end)
end

local STATISTICS_SQL_BOOK_CAPPED_TOTALS_QUERY = [[
    SELECT count(*),
           sum(durations)
    FROM (
        SELECT min(sum(duration), %d) AS durations
        FROM page_stat
        WHERE id_book = %d
        GROUP BY page
    );
]]

local STATISTICS_SQL_BOOK_TOTALS_QUERY = [[
    SELECT count(DISTINCT page),
           sum(duration)
    FROM   page_stat
    WHERE  id_book = %d;
]]

-- =============================================================================
-- 1. Shared Sync Helpers & Font Size Protection
-- =============================================================================

local FIXED_LAYOUT_EXTS = {
    pdf = true, djvu = true, cbz = true, cbr = true, cb7 = true, cbt = true,
    xps = true, oxps = true, tif = true, tiff = true, png = true,
    jpg = true, jpeg = true, bmp = true, webp = true,
}

local function isFixedLayoutDocument(doc)
    if not doc then return false end
    if type(doc.buildSyntheticPageMap) == "function" then
        return false
    end
    if doc.info and doc.info.has_pages == true then
        return true
    end
    if doc.is_pdf then
        return true
    end
    if doc.file then
        local ext = string.match(string.lower(doc.file), "%.([%w]+)$")
        if ext and FIXED_LAYOUT_EXTS[ext] then
            return true
        end
    end
    return false
end

local function getActivePhysicalPages(doc_settings)
    if not doc_settings then return nil end
    if doc_settings:readSetting("yanllsama_sync_enabled") == false then
        return nil
    end
    local p = tonumber(doc_settings:readSetting("yanllsama_physical_pages"))
    if p and p > 0 then
        return p
    end
    return nil
end

-- =============================================================================
-- Global Preferences (Universal across all devices & screen sizes)
-- =============================================================================
local function getActivePageOffset(doc_settings)
    if not doc_settings or not Theme.isCalibrationEnabled() then
        return 0
    end
    return math.floor(tonumber(doc_settings:readSetting("yanllsama_page_offset")) or 0)
end


local Catalog = loadLocalSubModule("modules/catalog.lua").create(Theme)
local getCatalogKey = Catalog.getCatalogKey
local lookupBookInCatalog = Catalog.lookupBookInCatalog
local saveBookToCatalog = Catalog.saveBookToCatalog

-- =============================================================================
-- Publisher Embedded PageMap & Calibre/EPUB Metadata Page Count Detection
-- =============================================================================
local function getEmbeddedPageMapCount(ui)
    if not ui or not ui.document then return nil end
    local pm = (ui.view and ui.view.pagemap) or ui.pagemap
    local has_embedded = (pm and pm.has_pagemap_document_provided)
        or (type(ui.document.hasPageMapDocumentProvided) == "function" and ui.document:hasPageMapDocumentProvided())
    if not has_embedded then
        return nil
    end
    local pmap = nil
    if type(ui.document.getPageMap) == "function" then
        pcall(function() pmap = ui.document:getPageMap() end)
    end
    if type(pmap) ~= "table" or #pmap == 0 then
        return nil
    end
    local max_num = 0
    for i = #pmap, 1, -1 do
        local lbl = pmap[i] and pmap[i].label
        local n = tonumber(lbl and lbl:match("%d+"))
        if n and n > max_num then
            max_num = n
            break
        end
    end
    local count = (max_num > 0) and max_num or #pmap
    if count >= 2 then
        return count
    end
    return nil
end

local function detectMetadataPageCount(ui)
    if not ui then return nil end
    local function validPageNum(v)
        local n = tonumber(v)
        if n and n >= 10 and n <= 15000 then
            return math.floor(n)
        end
        return nil
    end
    -- 1. Check doc_props fields (Calibre/KOReader metadata)
    local props = ui.doc_props
    if type(props) == "table" then
        local direct = validPageNum(props.pages) or validPageNum(props.page_count) or validPageNum(props.custom_pages)
        if direct then return direct end
        for _, field in ipairs({ props.keywords, props.description }) do
            if type(field) == "string" and field ~= "" then
                local m = string.match(field, "[Pp]ages?%s*[:=]%s*(%d+)")
                    or string.match(field, "\"#pages\"[^}]-#value#\"%s*:%s*(%d+)")
                local parsed = validPageNum(m)
                if parsed then return parsed end
            end
        end
    end
    -- 2. Check doc_settings for any saved Calibre/metadata page hint
    if ui.doc_settings and type(ui.doc_settings.readSetting) == "function" then
        local ds_pages = validPageNum(ui.doc_settings:readSetting("calibre_pages"))
            or validPageNum(ui.doc_settings:readSetting("metadata_pages"))
        if ds_pages then return ds_pages end
    end
    -- 3. Check document getProps if available
    if ui.document and type(ui.document.getProps) == "function" then
        local ok_p, dprops = pcall(function() return ui.document:getProps() end)
        if ok_p and type(dprops) == "table" then
            local dp = validPageNum(dprops.pages) or validPageNum(dprops.page_count)
            if dp then return dp end
        end
    end
    return nil
end

local function getEffectiveMaxSec(stats)
    local base_max = (stats and stats.settings and tonumber(stats.settings.max_sec)) or 120
    if not stats or not stats.ui or not stats.ui.doc_settings then
        return base_max
    end
    local phys = getActivePhysicalPages(stats.ui.doc_settings)
    if not phys or isFixedLayoutDocument(stats.document) then
        return base_max
    end
    local ratio = tonumber(stats.ui.doc_settings:readSetting("yanllsama_screen_ratio")) or 1.0
    if ratio > 1.0 then
        return math.ceil(base_max * math.min(ratio, 4.0))
    end
    return base_max
end

local function creToPhysRatio(cre_pageno, ratio, max_phys)
    if type(cre_pageno) ~= "number" then return 1 end
    ratio = (ratio and ratio > 0) and ratio or 1.0
    max_phys = (max_phys and max_phys > 0) and max_phys or 9999
    if ratio < 1.0 then
        return math.max(1, math.min(max_phys, math.floor((cre_pageno - 1) / ratio + 1.5)))
    end
    return math.max(1, math.min(max_phys, math.ceil(cre_pageno / ratio)))
end

local function getPagemapPhysicalPage(pagemap, max_phys, doc_settings, raw_only)
    if not pagemap or not pagemap.has_pagemap or not pagemap.use_page_labels then
        return nil
    end
    local lbl, idx
    if pagemap._yanllsama_orig_getCurrentPageLabel then
        lbl, idx = pagemap:_yanllsama_orig_getCurrentPageLabel(true)
    else
        lbl, idx = pagemap:getCurrentPageLabel(true)
    end
    local phys = (lbl and tonumber(lbl)) or idx
    if phys and not raw_only then
        local offset = getActivePageOffset(doc_settings or (pagemap.ui and pagemap.ui.doc_settings))
        if offset ~= 0 then
            phys = phys + offset
        end
    end
    if phys and max_phys and max_phys > 0 then
        phys = math.max(1, math.min(max_phys, phys))
    end
    return phys
end

local function resolveStatPageKey(stats, pageno_override)
    local target_page = pageno_override or stats.curr_page
    if not stats.ui or not stats.ui.doc_settings or type(target_page) ~= "number" then
        return target_page
    end
    local se = stats.ui.doc_settings:readSetting("yanllsama_sync_enabled")
    if se == nil then se = true end
    if not se then
        return target_page
    end
    if not pageno_override then
        if stats._phys_next then
            return stats._phys_next
        elseif stats._phys_curr then
            return stats._phys_curr
        end
    end
    local max_phys = getActivePhysicalPages(stats.ui.doc_settings)
                     or (stats.data and stats.data.pages) or 9999
    local pm_phys = getPagemapPhysicalPage(stats.ui.pagemap, max_phys)
    if pm_phys then
        return pm_phys
    end
    local ratio = stats.ui.doc_settings:readSetting("yanllsama_screen_ratio") or 1.0
    return creToPhysRatio(target_page, ratio, max_phys)
end

local function getScreenDimensions(dimen)
    if dimen and dimen.w and dimen.h then
        return dimen.w, dimen.h
    end
    local ok_dev, Device = pcall(require, "device")
    if ok_dev and Device and Device.screen then
        local w = Device.screen.getWidth and Device.screen:getWidth()
        local h = Device.screen.getHeight and Device.screen:getHeight()
        if w and h then
            return w, h
        end
    end
    return nil, nil
end

local function getComfortDialogWidth()
    local sw = getScreenDimensions()
    if sw and sw > 0 then
        return math.floor(sw * 0.82)
    end
    return nil
end

local function styleModernDialog(dlg)
    if type(dlg) ~= "table" then return dlg end
    pcall(function()
        local Device = require("device")
        local r = (Device and Device.screen and Device.screen.scaleBySize)
            and Device.screen:scaleBySize(12) or 12
        local function applyRadius(w, depth)
            if type(w) ~= "table" or depth > 3 then return end
            if w.bordersize ~= nil or w.background ~= nil then
                w.radius = r
            end
            if w[1] then
                applyRadius(w[1], depth + 1)
            end
        end
        if dlg.frame then
            dlg.frame.radius = r
        end
        applyRadius(dlg, 0)
    end)
    return dlg
end

local last_font_lock_notify_time = 0
local function showFontLockedNotification()
    local now = os.time()
    if (now - last_font_lock_notify_time) >= 2 then
        last_font_lock_notify_time = now
        UIManager:show(styleModernDialog(InfoMessage:new{
            text = L("🔒 Font size locked! (Physical page sync active)\nUnlock Font Size to change."),
            width = getComfortDialogWidth(),
            timeout = 3,
        }))
    end
end

local function showLayoutLockedNotification()
    local now = os.time()
    if (now - last_font_lock_notify_time) >= 2 then
        last_font_lock_notify_time = now
        UIManager:show(styleModernDialog(InfoMessage:new{
            text = L("🔒 Page layout is locked! (Full Layout Lock active)\nUnlock Font Size or disable Full Layout Lock to change."),
            width = getComfortDialogWidth(),
            timeout = 3,
        }))
    end
end

local function isFontLocked(ui)
    if not ui or not ui.doc_settings then return false end
    if ui._yanllsama_profile_bypass_lock then return false end
    local sync_enabled = ui.doc_settings:readSetting("yanllsama_sync_enabled")
    if sync_enabled == false then return false end
    local font_locked = ui.doc_settings:readSetting("yanllsama_font_locked")
    if font_locked == true then return true end
    if font_locked == false then return false end
    local phys_pages = tonumber(ui.doc_settings:readSetting("yanllsama_physical_pages"))
    if phys_pages and phys_pages > 0 then
        return true
    end
    return false
end

local function isFullLayoutLocked(ui)
    return Theme.isFullLayoutLockEnabled() and isFontLocked(ui)
end

local function runFullLayoutRefreshAndThen(ui, work_fn, wait_text, after_close_fn)
    if not ui or not ui.document then
        if type(work_fn) == "function" then work_fn() end
        if type(after_close_fn) == "function" then after_close_fn() end
        return
    end

    ui._yanllsama_recalc_in_progress = true
    local wait_msg = InfoMessage:new{
        text = wait_text or L("Updating font size for physical page count. Please wait..."),
        width = getComfortDialogWidth(),
        dismissable = false,
        modal = true,
        unmovable = true,
        flush_events_on_show = true,
    }
    UIManager:show(wait_msg)
    pcall(function() UIManager:forceRePaint() end)

    UIManager:scheduleIn(0.05, function()
        pcall(function()
            local doc = ui.document
            local rolling = ui.rolling
            if rolling and type(rolling.tearDownRerenderingAutomation) == "function" then
                rolling:tearDownRerenderingAutomation()
            end
            local had_partial = false
            if doc and type(doc.isPartialRerenderingEnabled) == "function" then
                had_partial = doc:isPartialRerenderingEnabled()
            end
            if had_partial and type(doc.enablePartialRerendering) == "function" then
                doc:enablePartialRerendering(false)
            end
            if doc and doc._document and type(doc._document.renderDocument) == "function" then
                doc._document:renderDocument()
            elseif doc and type(doc.render) == "function" then
                doc:render()
            end
            if had_partial and type(doc.enablePartialRerendering) == "function" then
                doc:enablePartialRerendering(true)
            end
            if rolling then
                rolling.rendering_state = nil
                if type(rolling.onUpdatePos) == "function" then
                    rolling:onUpdatePos(true)
                end
            end
            -- Ensure KOReader's partial-rerender stub never stays attached to statistics instance
            if ui.statistics then
                rawset(ui.statistics, "onPageUpdate", nil)
            end
            if type(work_fn) == "function" then
                work_fn()
            end
        end)

        ui._yanllsama_recalc_in_progress = nil
        UIManager:close(wait_msg)
        pcall(function() UIManager:forceRePaint() end)

        if type(after_close_fn) == "function" then
            after_close_fn()
        end
    end)
end

local function performDynamicRatioRecalc(ui, reason)
    if not ui or not ui.doc_settings or not ui.statistics then return end
    if ui._yanllsama_recalc_in_progress then return end
    local effective_reason = reason or ui._yanllsama_recalc_reason or "font"
    ui._yanllsama_font_changed_pending = nil
    ui._yanllsama_recalc_reason = nil
    if ui._yanllsama_dynamic_recalc_task then
        UIManager:unschedule(ui._yanllsama_dynamic_recalc_task)
        ui._yanllsama_dynamic_recalc_task = nil
    end
    if isFixedLayoutDocument(ui.document) then return end
    local phys_pages = getActivePhysicalPages(ui.doc_settings)
    if not phys_pages or phys_pages <= 0 then return end

    local wait_text = (effective_reason == "orientation" or effective_reason == "layout")
        and L("Updating screen layout for physical page count. Please wait...")
        or L("Updating font size for physical page count. Please wait...")

    -- Flush accumulated reading time on the current physical page before layout changes
    pcall(function()
        if ui.statistics then
            if type(ui.statistics.onPageUpdate) == "function" then
                ui.statistics:onPageUpdate(false)
            end
            if type(ui.statistics.insertDB) == "function" then
                ui.statistics:insertDB()
            end
        end
    end)

    local calculated_ratio = nil
    runFullLayoutRefreshAndThen(ui, function()
        local stats = ui.statistics
        if not stats or not stats.applyPerfectSync then return end
        calculated_ratio = stats:applyPerfectSync(phys_pages, true, true)
        if type(stats.resetLayout) == "function" then stats:resetLayout() end
        if stats.view and type(stats.view.refresh) == "function" then stats.view:refresh() end
        UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
    end, wait_text, function()
        if calculated_ratio then
            UIManager:show(InfoMessage:new{
                text = string.format(
                    L("Physical page ratio updated: %.2f screens/page"),
                    calculated_ratio
                ),
                width = getComfortDialogWidth(),
                timeout = 3,
            })
        end
    end)
end

local function scheduleDynamicRatioRecalc(ui, reason)
    if not ui or not ui.doc_settings then return end
    if isFixedLayoutDocument(ui.document) then return end
    if ui._yanllsama_wizard_waiting_font then
        ui._yanllsama_font_changed_pending = true
        return
    end
    local phys_pages = getActivePhysicalPages(ui.doc_settings)
    if not phys_pages or phys_pages <= 0 then return end

    ui._yanllsama_font_changed_pending = true
    if reason == "orientation" or reason == "layout" or not ui._yanllsama_recalc_reason then
        ui._yanllsama_recalc_reason = reason or "font"
    end
    -- If bottom config dialog is open, wait until user closes it so every tap doesn't stall
    if ui.config and ui.config.config_dialog then
        return
    end
    if ui._yanllsama_dynamic_recalc_task then
        UIManager:unschedule(ui._yanllsama_dynamic_recalc_task)
    end
    local delay = (ui._yanllsama_recalc_reason == "orientation") and 1.0 or 1.2
    ui._yanllsama_dynamic_recalc_task = function()
        ui._yanllsama_dynamic_recalc_task = nil
        if ui._yanllsama_font_changed_pending then
            performDynamicRatioRecalc(ui, ui._yanllsama_recalc_reason)
        end
    end
    UIManager:scheduleIn(delay, ui._yanllsama_dynamic_recalc_task)
end

local function installBottomMenuTab()
    local ok_cre, CreOptions = pcall(require, "ui/data/creoptions")
    if not ok_cre or type(CreOptions) ~= "table" then return end

    for _, tab in ipairs(CreOptions) do
        if type(tab) == "table" and tab._is_yanllsama_pps_tab then
            return
        end
    end

    local pps_tab = {
        icon = "book.opened",
        _is_yanllsama_pps_tab = true,
        options = {
            {
                name = "yanllsama_pps_header",
                item_align_center = 1.0,
                item_text = { L("Physical Page Sync Settings") },
                item_font_size = 20,
                height = 24,
            },
            {
                name = "yanllsama_pps_active",
                name_text_func = function()
                    return L("Active")
                end,
                toggle = { L("Off"), L("On") },
                values = { 0, 1 },
                args = { false, true },
                current_func = function()
                    local ui = getCurrentReaderUI()
                    if not ui or not ui.doc_settings then return 0 end
                    local state = ui.doc_settings:readSetting("yanllsama_sync_enabled")
                    if state == nil then return 1 end
                    return state and 1 or 0
                end,
                event = "YanllsamaSetActive",
            },
            {
                name = "yanllsama_pps_font_lock",
                name_text_func = function()
                    return L("Lock Font Size")
                end,
                toggle = { L("Off"), L("On") },
                values = { 0, 1 },
                args = { false, true },
                current_func = function()
                    local ui = getCurrentReaderUI()
                    return isFontLocked(ui) and 1 or 0
                end,
                enabled_func = function()
                    local ui = getCurrentReaderUI()
                    if not ui or not ui.doc_settings or isFixedLayoutDocument(ui.document) then return false end
                    return ui.doc_settings:readSetting("yanllsama_sync_enabled") ~= false
                end,
                event = "YanllsamaSetFontLock",
            },
            {
                name = "yanllsama_pps_enter_pages",
                name_text_func = function()
                    local ui = getCurrentReaderUI()
                    local phys = ui and ui.doc_settings and tonumber(ui.doc_settings:readSetting("yanllsama_physical_pages"))
                    if phys and phys > 0 then
                        return string.format(L("Enter Page Count (%d)"), phys)
                    end
                    return L("Enter Page Count")
                end,
                toggle = { L("Enter") },
                alternate = false,
                values = {},
                args = { true },
                current_func = function() return nil end,
                enabled_func = function()
                    local ui = getCurrentReaderUI()
                    if not ui or not ui.doc_settings or isFixedLayoutDocument(ui.document) then return false end
                    return ui.doc_settings:readSetting("yanllsama_sync_enabled") ~= false
                end,
                event = "YanllsamaPromptEnterPages",
            },
            {
                name = "yanllsama_pps_goto_page",
                name_text_func = function()
                    return L("Go to Physical Page")
                end,
                toggle = { L("Go") },
                alternate = false,
                values = {},
                args = { true },
                current_func = function() return nil end,
                enabled_func = function()
                    local ui = getCurrentReaderUI()
                    if not ui or not ui.doc_settings or isFixedLayoutDocument(ui.document) then return false end
                    return getActivePhysicalPages(ui.doc_settings) ~= nil
                end,
                event = "YanllsamaPpsGotoPage",
            },
            {
                name = "yanllsama_pps_status_summary",
                name_text_func = function()
                    return L("Status Summary")
                end,
                toggle = { L("Show") },
                alternate = false,
                values = {},
                args = { true },
                current_func = function() return nil end,
                enabled_func = function()
                    local ui = getCurrentReaderUI()
                    if not ui or not ui.doc_settings or isFixedLayoutDocument(ui.document) then return false end
                    return true
                end,
                event = "YanllsamaPpsStatusSummary",
            },
            {
                name = "yanllsama_pps_reset",
                name_text_func = function()
                    return L("Reset Settings")
                end,
                toggle = { L("Reset") },
                alternate = false,
                values = {},
                args = { true },
                current_func = function() return nil end,
                event = "YanllsamaResetSettings",
            },
        },
    }

    -- Insert between Contrast/Font Weight (appbar.contrast) and Settings gear (appbar.settings)
    local insert_pos = #CreOptions + 1
    for idx, tab in ipairs(CreOptions) do
        if type(tab) == "table" and tab.icon == "appbar.settings" then
            insert_pos = idx
            break
        end
    end
    table.insert(CreOptions, insert_pos, pps_tab)
    logger.info("PhysicalPageSync: Bottom menu tab installed at position", insert_pos)
end

-- =============================================================================
-- Modern Bottom Menu Panel (iOS-style toggles + Gear shortcut + Pill cards)
-- =============================================================================

local getBookMapPageConverters

local function installConfigCloseHook()
    local ok_cfg, ReaderConfig = pcall(require, "apps/reader/modules/readerconfig")
    if not ok_cfg or not ReaderConfig then
        return
    end
    if not ReaderConfig._yanllsama_orig_onShowConfigMenu and type(ReaderConfig.onShowConfigMenu) == "function" then
        ReaderConfig._yanllsama_orig_onShowConfigMenu = ReaderConfig.onShowConfigMenu
        ReaderConfig.onShowConfigMenu = function(self_cfg, ...)
            local ui = self_cfg.ui
            if ui and ui.document and type(ui.document.getPageCount) == "function" then
                ui._yanllsama_screens_before_config = ui.document:getPageCount()
            end
            if ui and ui.statistics and type(ui.statistics.onReadingPaused) == "function" then
                ui.statistics:onReadingPaused("bottom_menu")
            end
            return ReaderConfig._yanllsama_orig_onShowConfigMenu(self_cfg, ...)
        end
    end
    if not ReaderConfig._yanllsama_orig_onCloseCallback then
        ReaderConfig._yanllsama_orig_onCloseCallback = ReaderConfig.onCloseCallback
        ReaderConfig.onCloseCallback = function(self_cfg)
            ReaderConfig._yanllsama_orig_onCloseCallback(self_cfg)
            local ui = self_cfg.ui
            if not ui then return end

            if ui.statistics and type(ui.statistics.onReadingResumed) == "function" then
                ui.statistics:onReadingResumed("bottom_menu")
            end

            local before_screens = ui._yanllsama_screens_before_config
            ui._yanllsama_screens_before_config = nil
            local cur_screens = ui.document and type(ui.document.getPageCount) == "function" and ui.document:getPageCount() or nil

            if ui._yanllsama_wizard_waiting_font then
                ui._yanllsama_wizard_waiting_font = nil
                ui._yanllsama_font_changed_pending = nil
                runFullLayoutRefreshAndThen(ui, nil, nil, function()
                    if ui.statistics and type(ui.statistics.promptEnterPhysicalPages) == "function" then
                        ui.statistics:promptEnterPhysicalPages(true)
                    end
                end)
            elseif ui._yanllsama_font_changed_pending then
                performDynamicRatioRecalc(ui)
            elseif before_screens and cur_screens and before_screens ~= cur_screens
                and getActivePhysicalPages(ui.doc_settings) and not isFixedLayoutDocument(ui.document) then
                -- Safety net: any bottom-menu change (margins, line spacing, style, columns) that altered page count
                performDynamicRatioRecalc(ui, "layout")
            end
        end
    end
end

local function installTopMenuTimerHook()
    local ok_rm, ReaderMenu = pcall(require, "apps/reader/modules/readermenu")
    if not ok_rm or not ReaderMenu then
        return
    end
    if not ReaderMenu._yanllsama_orig_onShowMenu and type(ReaderMenu.onShowMenu) == "function" then
        ReaderMenu._yanllsama_orig_onShowMenu = ReaderMenu.onShowMenu
        ReaderMenu.onShowMenu = function(self_rm, tab_index, do_not_show, ...)
            local res = ReaderMenu._yanllsama_orig_onShowMenu(self_rm, tab_index, do_not_show, ...)
            if not do_not_show and self_rm.menu_container then
                local ui = self_rm.ui
                if ui and ui.statistics and type(ui.statistics.onReadingPaused) == "function" then
                    ui.statistics:onReadingPaused("top_menu")
                end
            end
            return res
        end
    end
    if not ReaderMenu._yanllsama_orig_onCloseReaderMenu and type(ReaderMenu.onCloseReaderMenu) == "function" then
        ReaderMenu._yanllsama_orig_onCloseReaderMenu = ReaderMenu.onCloseReaderMenu
        ReaderMenu.onCloseReaderMenu = function(self_rm, ...)
            local res = ReaderMenu._yanllsama_orig_onCloseReaderMenu(self_rm, ...)
            local ui = self_rm.ui
            if ui and ui.statistics and type(ui.statistics.onReadingResumed) == "function" then
                ui.statistics:onReadingResumed("top_menu")
            end
            return res
        end
    end
end

local function installFontProtection(statistics_instance)
    local ui = statistics_instance and statistics_instance.ui

    -- 1. Hook ReaderFont (onSetFontSize, onChangeSize, onIncreaseFontSize, onDecreaseFontSize)
    local ok_font, ReaderFont = pcall(require, "apps/reader/modules/readerfont")
    if ok_font and ReaderFont then
        if not ReaderFont._yanllsama_orig_onSetFontSize then
            ReaderFont._yanllsama_orig_onSetFontSize = ReaderFont.onSetFontSize
            ReaderFont.onSetFontSize = function(self_font, size)
                local font_ui = self_font.ui or (self_font.view and self_font.view.ui)
                if isFontLocked(font_ui) then
                    local locked_size = font_ui and font_ui.doc_settings and font_ui.doc_settings:readSetting("yanllsama_locked_font_size")
                    if locked_size and self_font.configurable then
                        self_font.configurable.font_size = locked_size
                    elseif self_font.configurable and self_font.configurable.font_size then
                        if font_ui and font_ui.doc_settings then
                            font_ui.doc_settings:saveSetting("yanllsama_locked_font_size", self_font.configurable.font_size)
                        end
                    end
                    showFontLockedNotification()
                    return true
                end
                local res = ReaderFont._yanllsama_orig_onSetFontSize(self_font, size)
                scheduleDynamicRatioRecalc(font_ui, "font")
                return res
            end
        end

        if not ReaderFont._yanllsama_orig_onChangeSize then
            ReaderFont._yanllsama_orig_onChangeSize = ReaderFont.onChangeSize
            ReaderFont.onChangeSize = function(self_font, delta)
                local font_ui = self_font.ui or (self_font.view and self_font.view.ui)
                if isFontLocked(font_ui) then
                    showFontLockedNotification()
                    return true
                end
                return ReaderFont._yanllsama_orig_onChangeSize(self_font, delta)
            end
        end

        if not ReaderFont._yanllsama_orig_onIncreaseFontSize then
            ReaderFont._yanllsama_orig_onIncreaseFontSize = ReaderFont.onIncreaseFontSize
            ReaderFont.onIncreaseFontSize = function(self_font, ges)
                local font_ui = self_font.ui or (self_font.view and self_font.view.ui)
                if isFontLocked(font_ui) then
                    showFontLockedNotification()
                    return true
                end
                return ReaderFont._yanllsama_orig_onIncreaseFontSize(self_font, ges)
            end
        end

        if not ReaderFont._yanllsama_orig_onDecreaseFontSize then
            ReaderFont._yanllsama_orig_onDecreaseFontSize = ReaderFont.onDecreaseFontSize
            ReaderFont.onDecreaseFontSize = function(self_font, ges)
                local font_ui = self_font.ui or (self_font.view and self_font.view.ui)
                if isFontLocked(font_ui) then
                    showFontLockedNotification()
                    return true
                end
                return ReaderFont._yanllsama_orig_onDecreaseFontSize(self_font, ges)
            end
        end

        if ui and ui.font then
            ui.font.onSetFontSize = ReaderFont.onSetFontSize
            ui.font.onChangeSize = ReaderFont.onChangeSize
            ui.font.onIncreaseFontSize = ReaderFont.onIncreaseFontSize
            ui.font.onDecreaseFontSize = ReaderFont.onDecreaseFontSize
        end

        -- 1b. Hook layout-affecting ReaderFont methods (Line Spacing, Font Face, Weight, Word Spacing/Expansion, CJK)
        local font_layout_methods = {
            { name = "onSetLineSpace", lockable = true },
            { name = "onSetFont", lockable = true },
            { name = "onSetFontBaseWeight", lockable = false },
            { name = "onSetWordSpacing", lockable = true },
            { name = "onSetWordExpansion", lockable = true },
            { name = "onSetCJKWidthScaling", lockable = false },
        }
        for _, spec in ipairs(font_layout_methods) do
            local mname = spec.name
            local orig_key = "_yanllsama_orig_" .. mname
            if type(ReaderFont[mname]) == "function" and not ReaderFont[orig_key] then
                ReaderFont[orig_key] = ReaderFont[mname]
                ReaderFont[mname] = function(self_font, ...)
                    local font_ui = self_font.ui or (self_font.view and self_font.view.ui)
                    if spec.lockable and isFullLayoutLocked(font_ui) then
                        if font_ui and font_ui.config and font_ui.config.config_dialog then
                            pcall(function() font_ui.config.config_dialog:update() end)
                        end
                        showLayoutLockedNotification()
                        return true
                    end
                    local res = ReaderFont[orig_key](self_font, ...)
                    if font_ui and font_ui._yanllsama_ready then
                        scheduleDynamicRatioRecalc(font_ui, "layout")
                    end
                    return res
                end
            end
            if ui and ui.font and ReaderFont[orig_key] then
                ui.font[mname] = ReaderFont[mname]
            end
        end
    end

    -- 2. Hook ReaderTypeset (Margins: L/R, Top, Bottom, Sync T/B, Render DPI, Block Rendering Mode, Stylesheet)
    local ok_ts, ReaderTypeset = pcall(require, "apps/reader/modules/readertypeset")
    if ok_ts and ReaderTypeset then
        local typeset_methods = {
            { name = "onSetPageHorizMargins", lockable = true },
            { name = "onSetPageTopMargin", lockable = true },
            { name = "onSetPageBottomMargin", lockable = true },
            { name = "onSetPageTopAndBottomMargin", lockable = true },
            { name = "onSyncPageTopBottomMargins", lockable = true },
            { name = "onSetRenderDPI", lockable = false },
            { name = "onSetBlockRenderingMode", lockable = false },
            { name = "setStyleSheet", lockable = false },
        }
        for _, spec in ipairs(typeset_methods) do
            local mname = spec.name
            local orig_key = "_yanllsama_orig_" .. mname
            if type(ReaderTypeset[mname]) == "function" and not ReaderTypeset[orig_key] then
                ReaderTypeset[orig_key] = ReaderTypeset[mname]
                ReaderTypeset[mname] = function(self_ts, ...)
                    local ts_ui = self_ts.ui or (self_ts.view and self_ts.view.ui)
                    if spec.lockable and isFullLayoutLocked(ts_ui) then
                        if ts_ui and ts_ui.config and ts_ui.config.config_dialog then
                            pcall(function() ts_ui.config.config_dialog:update() end)
                        end
                        showLayoutLockedNotification()
                        return true
                    end
                    local res = ReaderTypeset[orig_key](self_ts, ...)
                    if ts_ui and ts_ui._yanllsama_ready then
                        scheduleDynamicRatioRecalc(ts_ui, "layout")
                    end
                    return res
                end
            end
            if ui and ui.typeset and ReaderTypeset[orig_key] then
                ui.typeset[mname] = ReaderTypeset[mname]
            end
        end
    end

    -- 3. Hook ReaderRolling (Two Columns / visible_pages)
    local ok_rol, ReaderRolling = pcall(require, "apps/reader/modules/readerrolling")
    if ok_rol and ReaderRolling then
        if type(ReaderRolling.onSetVisiblePages) == "function" and not ReaderRolling._yanllsama_orig_onSetVisiblePages then
            ReaderRolling._yanllsama_orig_onSetVisiblePages = ReaderRolling.onSetVisiblePages
            ReaderRolling.onSetVisiblePages = function(self_rol, ...)
                local rol_ui = self_rol.ui or (self_rol.view and self_rol.view.ui)
                if isFullLayoutLocked(rol_ui) then
                    showLayoutLockedNotification()
                    return true
                end
                local res = ReaderRolling._yanllsama_orig_onSetVisiblePages(self_rol, ...)
                if rol_ui and rol_ui._yanllsama_ready then
                    scheduleDynamicRatioRecalc(rol_ui, "layout")
                end
                return res
            end
        end
        if ui and ui.rolling and ReaderRolling._yanllsama_orig_onSetVisiblePages then
            ui.rolling.onSetVisiblePages = ReaderRolling.onSetVisiblePages
        end
    end

    -- 4. Hook ReaderCoptListener (prevents ConfigDialog ConfigChange event from altering document.configurable.font_size
    --    and triggers dynamic ratio recalculation when layout-affecting options change)
    local LAYOUT_AFFECTING_OPTIONS = {
        font_size = true,
        line_spacing = true,
        h_page_margins = true,
        t_page_margin = true,
        b_page_margin = true,
        font_face = true,
        visible_pages = true,
        font_base_weight = true,
        word_spacing = true,
        word_expansion = true,
        render_dpi = true,
        view_mode = true,
    }
    local ok_copt, ReaderCoptListener = pcall(require, "apps/reader/modules/readercoptlistener")
    if ok_copt and ReaderCoptListener then
        if not ReaderCoptListener._yanllsama_orig_onConfigChange then
            ReaderCoptListener._yanllsama_orig_onConfigChange = ReaderCoptListener.onConfigChange
            ReaderCoptListener.onConfigChange = function(self_copt, option_name, option_value)
                local copt_ui = self_copt.ui or (self_copt.view and self_copt.view.ui)
                if option_name == "font_size" and isFontLocked(copt_ui) then
                    local locked_size = copt_ui and copt_ui.doc_settings and copt_ui.doc_settings:readSetting("yanllsama_locked_font_size")
                    if locked_size and self_copt.document and self_copt.document.configurable then
                        self_copt.document.configurable.font_size = locked_size
                    end
                    if copt_ui and copt_ui.config and copt_ui.config.config_dialog then
                        pcall(function() copt_ui.config.config_dialog:update() end)
                    end
                    showFontLockedNotification()
                    return true
                elseif LAYOUT_AFFECTING_OPTIONS[option_name] and option_name ~= "font_size" and isFullLayoutLocked(copt_ui) then
                    if copt_ui and copt_ui.config and copt_ui.config.config_dialog then
                        pcall(function() copt_ui.config.config_dialog:update() end)
                    end
                    showLayoutLockedNotification()
                    return true
                end
                local res = ReaderCoptListener._yanllsama_orig_onConfigChange(self_copt, option_name, option_value)
                if option_name == "font_size" then
                    scheduleDynamicRatioRecalc(copt_ui, "font")
                elseif LAYOUT_AFFECTING_OPTIONS[option_name] then
                    scheduleDynamicRatioRecalc(copt_ui, "layout")
                end
                return res
            end
        end

        if ui and ui.crelistener then
            ui.crelistener.onConfigChange = ReaderCoptListener.onConfigChange
        end
    end
end
-- ==========================================


-- =============================================================================
-- 2. ReaderStatistics Method Extensions (Ninja Engine v4)
-- =============================================================================
getBookMapPageConverters = function(ui, physical_pages)
    local doc = ui and ui.document
    local native_count = doc and doc.getPageCount and doc:getPageCount() or physical_pages
    local pmap = nil
    if doc and doc.getPageMap then
        pcall(function() pmap = doc:getPageMap() end)
    end
    local pmap_valid = pmap and #pmap > 0

    local function cre_to_phys(cre_p)
        if not cre_p or cre_p <= 0 then return 1 end
        if cre_p > native_count then return physical_pages end
        if pmap_valid then
            local lo, hi = 1, #pmap
            local ans = 1
            while lo <= hi do
                local mid = math.floor((lo + hi) / 2)
                if pmap[mid].page <= cre_p then
                    ans = mid
                    lo = mid + 1
                else
                    hi = mid - 1
                end
            end
            local lbl = tonumber(pmap[ans].label and pmap[ans].label:match("%d+"))
            return math.max(1, math.min(physical_pages, lbl or ans))
        end
        local ratio = native_count / physical_pages
        return math.max(1, math.min(physical_pages, math.floor((cre_p - 1) / ratio) + 1))
    end

    local function phys_to_cre(phys_p)
        if not phys_p or phys_p <= 0 then return 1 end
        if phys_p >= physical_pages then
            if pmap_valid and pmap[#pmap] and pmap[#pmap].page then
                return pmap[#pmap].page
            end
            return native_count
        end
        if pmap_valid then
            if pmap[phys_p] and pmap[phys_p].page then
                local direct_lbl = tonumber(pmap[phys_p].label and pmap[phys_p].label:match("%d+"))
                if direct_lbl == phys_p then
                    return pmap[phys_p].page
                end
            end
            for i = 1, #pmap do
                local lbl = tonumber(pmap[i].label and pmap[i].label:match("%d+"))
                if lbl == phys_p then
                    return pmap[i].page
                end
            end
            if pmap[phys_p] and pmap[phys_p].page then
                return pmap[phys_p].page
            end
        end
        local ratio = native_count / physical_pages
        return math.max(1, math.min(native_count, math.floor((phys_p - 1) * ratio) + 1))
    end

    return cre_to_phys, phys_to_cre
end

local function mapBookMapTableKeys(tbl, cre_to_phys, is_count)
    if not tbl then return nil end
    local mapped = {}
    for cre_p, v in pairs(tbl) do
        local phys_p = cre_to_phys(cre_p)
        if is_count and type(v) == "number" then
            mapped[phys_p] = (mapped[phys_p] or 0) + v
        elseif type(v) == "table" and type(mapped[phys_p]) == "table" then
            local merged = {}
            for _, item in ipairs(mapped[phys_p]) do table.insert(merged, item) end
            for _, item in ipairs(v) do table.insert(merged, item) end
            mapped[phys_p] = merged
        else
            mapped[phys_p] = v
        end
    end
    return mapped
end

local _bookmap_hooks_installed = false
local function installBookMapHooks()
    if _bookmap_hooks_installed then return end
    _bookmap_hooks_installed = true
    local BookMapWidget = require("ui/widget/bookmapwidget")
    if not BookMapWidget._yanllsama_orig_update then
        BookMapWidget._yanllsama_orig_update = BookMapWidget.update
        BookMapWidget.update = function(self_bm, ...)
            local doc_settings = self_bm.ui and self_bm.ui.doc_settings
            local phys_pages = getActivePhysicalPages(doc_settings)

            if phys_pages and self_bm.ui and self_bm.ui.document then
                local cre_to_phys, phys_to_cre = getBookMapPageConverters(self_bm.ui, phys_pages)
                self_bm._yanllsama_active = true
                self_bm._yanllsama_phys_to_cre = phys_to_cre
                self_bm._yanllsama_cre_to_phys = cre_to_phys

                -- Save original fields so repeated update() calls remain idempotent
                local orig_nb_pages = self_bm.nb_pages
                local orig_cur_page = self_bm.cur_page
                local orig_focus_page = self_bm.focus_page
                local orig_toc = self_bm.ui.toc and self_bm.ui.toc.toc
                local orig_bookmarks = self_bm.bookmarked_pages
                local orig_prev_loc = self_bm.previous_locations
                local orig_next_loc = self_bm.next_locations
                local orig_pinned = self_bm.pinned_page
                local orig_page_labels = self_bm.page_labels

                -- 1. Match total tick count to physical page count
                self_bm.nb_pages = phys_pages

                -- 2. Map current reading location (▲ pointer) & focus to physical tick
                local phys_cur_page = cre_to_phys(orig_cur_page or (self_bm.ui.toc and self_bm.ui.toc.pageno))
                self_bm.cur_page = phys_cur_page
                if not orig_focus_page or orig_focus_page == orig_cur_page then
                    self_bm.focus_page = phys_cur_page
                else
                    self_bm.focus_page = cre_to_phys(orig_focus_page)
                end

                -- 3. Scale Table of Contents (TOC) to physical page range
                if orig_toc then
                    local mapped_toc = {}
                    for idx, item in ipairs(orig_toc) do
                        local cloned = {}
                        for k, v in pairs(item) do cloned[k] = v end
                        cloned.page = cre_to_phys(item.page)
                        mapped_toc[idx] = cloned
                    end
                    self_bm.ui.toc.toc = mapped_toc
                end

                -- 4. Map bookmarks, link history, and pinned page to physical pages
                if orig_bookmarks then
                    self_bm.bookmarked_pages = mapBookMapTableKeys(orig_bookmarks, cre_to_phys, false)
                end
                if orig_prev_loc then
                    self_bm.previous_locations = mapBookMapTableKeys(orig_prev_loc, cre_to_phys, true)
                end
                if orig_next_loc then
                    self_bm.next_locations = mapBookMapTableKeys(orig_next_loc, cre_to_phys, true)
                end
                if orig_pinned then
                    self_bm.pinned_page = cre_to_phys(orig_pinned)
                end

                -- 5. Clear page labels so row headers display physical page numbers
                self_bm.page_labels = nil

                -- 6. Render BookMap rows with mapped values (protected so originals are always restored)
                local ok_upd, res = pcall(self_bm._yanllsama_orig_update, self_bm, ...)

                -- Restore all original references so subsequent update() calls don't double-convert
                self_bm.nb_pages = orig_nb_pages
                self_bm.cur_page = orig_cur_page
                self_bm.focus_page = orig_focus_page
                if orig_toc then self_bm.ui.toc.toc = orig_toc end
                self_bm.bookmarked_pages = orig_bookmarks
                self_bm.previous_locations = orig_prev_loc
                self_bm.next_locations = orig_next_loc
                self_bm.pinned_page = orig_pinned
                self_bm.page_labels = orig_page_labels
                if not ok_upd then
                    error(res)
                end
                return res
            else
                self_bm._yanllsama_active = false
                return self_bm:_yanllsama_orig_update(...)
            end
        end
    end

    if not BookMapWidget._yanllsama_orig_onTap then
        BookMapWidget._yanllsama_orig_onTap = BookMapWidget.onTap
        BookMapWidget.onTap = function(self_bm, arg, ges)
            if not self_bm._yanllsama_active or not self_bm._yanllsama_phys_to_cre then
                return BookMapWidget._yanllsama_orig_onTap(self_bm, arg, ges)
            end

            if ges.pos:notIntersectWith(self_bm.cropping_widget.dimen) then
                return true
            end
            local x, y = ges.pos.x, ges.pos.y
            local row = self_bm:getVGroupRowAtY(y - self_bm.title_bar_h)
            if not row then
                return true
            end
            local page = row.toc_item_page
            if not page and row.start_page then
                if BD.mirroredUILayout() then
                    x = x - self_bm.scrollbar_width
                end
                page = row:getPageAtX(x, true)
            end
            if page then
                local cre_page = self_bm._yanllsama_phys_to_cre(page)
                local G_reader_settings = _G.G_reader_settings
                if (self_bm.overview_mode and G_reader_settings and G_reader_settings:isFalse("book_map_overview_tap_to_page_browser"))
                    or (not self_bm.overview_mode and G_reader_settings and G_reader_settings:isFalse("book_map_tap_to_page_browser")) then
                    self_bm:onClose(true)
                    if self_bm.ui.link then
                        self_bm.ui.link:addCurrentLocationToStack()
                    end
                    self_bm.ui:handleEvent(Event:new("GotoPage", cre_page))
                    return true
                end
                local PageBrowserWidget = require("ui/widget/pagebrowserwidget")
                UIManager:show(PageBrowserWidget:new{
                    launcher = self_bm,
                    ui = self_bm.ui,
                    focus_page = cre_page,
                })
            end
            return true
        end
    end

    if not BookMapWidget._yanllsama_orig_onGoToFocusedPage then
        BookMapWidget._yanllsama_orig_onGoToFocusedPage = BookMapWidget.onGoToFocusedPage
        BookMapWidget.onGoToFocusedPage = function(self_bm)
            if not self_bm._yanllsama_active or not self_bm._yanllsama_phys_to_cre then
                return BookMapWidget._yanllsama_orig_onGoToFocusedPage(self_bm)
            end
            if not self_bm.enable_focus_navigation or not self_bm.cur_focused_widget then
                return true
            end
            local target_page = nil
            local row = self_bm:getVGroupRowAtY(self_bm.cur_focused_widget.dimen.y - self_bm.title_bar_h)
            if row and row.start_page and row.focus_layout then
                local invisible_page_slots = row.focus_layout[#row.focus_layout]
                if type(invisible_page_slots) == "table" then
                    for i, widget in ipairs(invisible_page_slots) do
                        if widget == self_bm.cur_focused_widget then
                            target_page = row.start_page + i - 1
                            break
                        end
                    end
                end
                if not target_page then
                    for _, sub_layout in ipairs(row.focus_layout) do
                        if type(sub_layout) == "table" then
                            for i, widget in ipairs(sub_layout) do
                                if widget == self_bm.cur_focused_widget then
                                    target_page = row.start_page + i - 1
                                    break
                                end
                            end
                        end
                    end
                end
            end
            if target_page then
                local cre_page = self_bm._yanllsama_phys_to_cre(target_page)
                local G_reader_settings = _G.G_reader_settings
                local go_direct = false
                if G_reader_settings then
                    if self_bm.overview_mode then
                        go_direct = G_reader_settings:isFalse("book_map_overview_tap_to_page_browser")
                    else
                        go_direct = G_reader_settings:isFalse("book_map_tap_to_page_browser")
                    end
                end
                if go_direct then
                    self_bm:onClose(true)
                    if self_bm.ui.link then
                        self_bm.ui.link:addCurrentLocationToStack()
                    end
                    self_bm.ui:handleEvent(Event:new("GotoPage", cre_page))
                else
                    local PageBrowserWidget = require("ui/widget/pagebrowserwidget")
                    UIManager:show(PageBrowserWidget:new{
                        launcher = self_bm,
                        ui = self_bm.ui,
                        focus_page = cre_page,
                    })
                end
                return true
            end
            return true
        end
    end
end

local _pagebrowser_hooks_installed = false
local function installPageBrowserHooks()
    if _pagebrowser_hooks_installed then return end
    local ok_pb, PageBrowserWidget = pcall(require, "ui/widget/pagebrowserwidget")
    if not ok_pb or not PageBrowserWidget or type(PageBrowserWidget.update) ~= "function" then
        return
    end
    _pagebrowser_hooks_installed = true
    if not PageBrowserWidget._yanllsama_orig_update then
        PageBrowserWidget._yanllsama_orig_update = PageBrowserWidget.update
        PageBrowserWidget.update = function(self_pb, ...)
            local doc_settings = self_pb.ui and self_pb.ui.doc_settings
            local phys_pages = getActivePhysicalPages(doc_settings)
            if phys_pages and self_pb.read_pages and self_pb._yanllsama_read_pages_mapped ~= self_pb.read_pages
                and self_pb.nb_pages and self_pb.nb_pages > 0 and self_pb.ui and self_pb.ui.document then
                local cre_to_phys = getBookMapPageConverters(self_pb.ui, phys_pages)
                local offset = getActivePageOffset(doc_settings)
                local src_read = self_pb.read_pages
                local mapped = {}
                for cre_p = 1, self_pb.nb_pages do
                    local phys_p = cre_to_phys(cre_p)
                    if offset ~= 0 then
                        phys_p = math.max(1, math.min(phys_pages, phys_p + offset))
                    end
                    local info = src_read[phys_p]
                    if info then
                        mapped[cre_p] = info
                    end
                end
                self_pb.read_pages = mapped
                self_pb._yanllsama_read_pages_mapped = mapped
            end
            return PageBrowserWidget._yanllsama_orig_update(self_pb, ...)
        end
    end
end

local _pagemap_hooks_installed = false
local function installPageMapHooks()
    if _pagemap_hooks_installed then return end
    _pagemap_hooks_installed = true
    local ok_pm, ReaderPageMap = pcall(require, "apps/reader/modules/readerpagemap")
    if ok_pm and ReaderPageMap then
        if not ReaderPageMap._yanllsama_orig_getLastPageLabel then
            ReaderPageMap._yanllsama_orig_getLastPageLabel = ReaderPageMap.getLastPageLabel
            ReaderPageMap.getLastPageLabel = function(self_pm, clean_label)
                local phys = self_pm.ui and getActivePhysicalPages(self_pm.ui.doc_settings)
                if phys and self_pm:wantsPageLabels() then
                    return tostring(phys)
                end
                return ReaderPageMap._yanllsama_orig_getLastPageLabel(self_pm, clean_label)
            end
        end
        if not ReaderPageMap._yanllsama_orig_getCurrentPageLabel and type(ReaderPageMap.getCurrentPageLabel) == "function" then
            ReaderPageMap._yanllsama_orig_getCurrentPageLabel = ReaderPageMap.getCurrentPageLabel
            ReaderPageMap.getCurrentPageLabel = function(self_pm, clean_label)
                local lbl, idx, total = ReaderPageMap._yanllsama_orig_getCurrentPageLabel(self_pm, clean_label)
                local doc_settings = self_pm.ui and self_pm.ui.doc_settings
                local phys = getActivePhysicalPages(doc_settings)
                if phys and self_pm:wantsPageLabels() then
                    local offset = getActivePageOffset(doc_settings)
                    if offset ~= 0 then
                        local num = (lbl and tonumber(lbl)) or idx
                        if num then
                            local adj = math.max(1, math.min(phys, num + offset))
                            return tostring(adj), adj, phys
                        end
                    end
                end
                return lbl, idx, total
            end
        end
    end
end

local _dispatcher_actions_installed = false
local function installDispatcherActions()
    if _dispatcher_actions_installed then return end
    local ok_disp, Dispatcher = pcall(require, "dispatcher")
    if not ok_disp or not Dispatcher or type(Dispatcher.registerAction) ~= "function" then
        return
    end
    _dispatcher_actions_installed = true
    local actions = {
        {
            id = "yanllsama_pps_enter_pages",
            event = "YanllsamaPromptEnterPages",
            title = L("Physical Page Sync: Enter Page Count"),
        },
        {
            id = "yanllsama_pps_toggle_font_lock",
            event = "YanllsamaPpsToggleFontLock",
            title = L("Physical Page Sync: Toggle Font Lock"),
        },
        {
            id = "yanllsama_pps_goto_page",
            event = "YanllsamaPpsGotoPage",
            title = L("Physical Page Sync: Go to Physical Page"),
        },
        {
            id = "yanllsama_pps_status_summary",
            event = "YanllsamaPpsStatusSummary",
            title = L("Physical Page Sync: Status Summary"),
        },
    }
    for _, act in ipairs(actions) do
        pcall(function()
            Dispatcher:registerAction(act.id, {
                category = "none",
                event = act.event,
                title = act.title,
                reader = true,
            })
        end)
    end
end

local _toc_hooks_installed = false
local function installTocHooks()
    if _toc_hooks_installed then return end
    _toc_hooks_installed = true
    local ok_toc, ReaderToc = pcall(require, "apps/reader/modules/readertoc")
    if not (ok_toc and ReaderToc) then return end

    local function getCurrentScreenPage(ui)
        return (ui and ui.document and ui.document.getCurrentPage and ui.document:getCurrentPage())
            or (ui and ui.getCurrentPage and ui:getCurrentPage())
            or (ui and ui.view and ui.view.footer and ui.view.footer.pageno)
            or (ui and ui.view and ui.view.state and ui.view.state.page)
    end

    if not ReaderToc._yanllsama_orig_getChapterPagesLeft then
        ReaderToc._yanllsama_orig_getChapterPagesLeft = ReaderToc.getChapterPagesLeft
        ReaderToc.getChapterPagesLeft = function(self_toc, pageno, screen_pages)
            local ui = self_toc.ui
            local phys_total = ui and getActivePhysicalPages(ui.doc_settings)
            if not screen_pages and phys_total and ui.pagemap and ui.pagemap:wantsPageLabels() then
                local cur_screen = getCurrentScreenPage(ui)
                if pageno and cur_screen and pageno == cur_screen then
                    local cur_phys = getPagemapPhysicalPage(ui.pagemap, phys_total)
                    if cur_phys then
                        local next_ch = self_toc:getNextChapter(pageno)
                        if not next_ch then
                            return math.max(0, phys_total - cur_phys)
                        end
                        if pageno >= next_ch - 1 then
                            return 0
                        end
                        local next_idx, starts_new = self_toc:getPagePagemapIndex(next_ch)
                        if next_idx then
                            local last_ch_phys = starts_new and (next_idx - 1) or next_idx
                            last_ch_phys = math.max(1, math.min(phys_total, last_ch_phys))
                            return math.max(0, last_ch_phys - cur_phys)
                        end
                    end
                end
            end
            return ReaderToc._yanllsama_orig_getChapterPagesLeft(self_toc, pageno, screen_pages)
        end
    end

    if not ReaderToc._yanllsama_orig_getChapterPagesDone then
        ReaderToc._yanllsama_orig_getChapterPagesDone = ReaderToc.getChapterPagesDone
        ReaderToc.getChapterPagesDone = function(self_toc, pageno)
            local ui = self_toc.ui
            local phys_total = ui and getActivePhysicalPages(ui.doc_settings)
            if phys_total and ui.pagemap and ui.pagemap:wantsPageLabels() then
                if self_toc:isChapterStart(pageno) then
                    return 0
                end
                local cur_screen = getCurrentScreenPage(ui)
                if pageno and cur_screen and pageno == cur_screen then
                    local cur_phys = getPagemapPhysicalPage(ui.pagemap, phys_total)
                    if cur_phys then
                        local prev_ch_idx = self_toc:getPreviousChapterPagemapIndex(pageno)
                        if prev_ch_idx then
                            return math.max(0, cur_phys - prev_ch_idx)
                        end
                    end
                end
            end
            return ReaderToc._yanllsama_orig_getChapterPagesDone(self_toc, pageno)
        end
    end
end

local cancelReturnToPpsTab
local function patchReaderStatistics(ReaderStatistics)
    if not ReaderStatistics or rawget(ReaderStatistics, "_ninja_patch_applied") then
        return
    end
    rawset(ReaderStatistics, "_ninja_patch_applied", true)
    logger.info("PhysicalPageSync: Patching ReaderStatistics methods with Ninja Engine v4...")


-- === FLAWLESS SYNC ENGINE ===
function ReaderStatistics:applyPerfectSync(physical_pages, force_recalc, preserve_lock_state)
    if not physical_pages or physical_pages <= 0 then
        return 1.0
    end
    local document = self.document
    local doc_settings = self.ui.doc_settings
    local pagemap = (self.view and self.view.pagemap) or (self.ui and self.ui.pagemap)

    local cpp = 1500
    local saved_cpp = tonumber(doc_settings:readSetting("pagemap_chars_per_synthetic_page"))
    local saved_phys = tonumber(doc_settings:readSetting("pagemap_doc_pages"))
    local cached_cpp = tonumber(doc_settings:readSetting("yanllsama_cached_cpp"))
    local cached_phys = tonumber(doc_settings:readSetting("yanllsama_cached_phys"))

    local cache_hit_cpp = nil
    if not force_recalc then
        if cached_cpp and cached_phys == physical_pages then
            cache_hit_cpp = cached_cpp
        elseif saved_cpp and saved_phys == physical_pages then
            cache_hit_cpp = saved_cpp
        end
    end

    local use_embedded = doc_settings:readSetting("yanllsama_use_embedded_pagemap") == true
        and pagemap and pagemap.has_pagemap_document_provided

    if use_embedded then
        -- Preserve publisher's real embedded page-list without overwriting with synthetic map
        cpp = saved_cpp or 1500
    elseif cache_hit_cpp then
        -- Load instantly without binary search on book open (reduces wait time to 0s)
        cpp = cache_hit_cpp
        local already_built = document and document.hasPageMap and document:hasPageMap()
            and pagemap and pagemap.chars_per_synthetic_page == cpp
        if document and document.buildSyntheticPageMap and not already_built then
            document:buildSyntheticPageMap(cpp)
        end
    elseif document and document.buildSyntheticPageMap then
        -- Quick estimate at 1500 cpp
        document:buildSyntheticPageMap(1500)
        local est = document.getPageMap and #document:getPageMap() or physical_pages
        local last_built_cpp = 1500

        if est ~= physical_pages then
            local lo, hi = 50, 30000
            local best_diff = math.abs(est - physical_pages)
            if est > 0 then
                local ratio_guess = math.max(50, math.floor(1500 * est / physical_pages))
                -- Narrow bracket (~25% around proportional estimate) for fast convergence
                local margin = math.max(100, math.floor(ratio_guess * 0.25))
                lo = math.max(50, ratio_guess - margin)
                hi = math.min(30000, ratio_guess + margin)
            end

            local function binary_search(search_lo, search_hi, max_steps)
                local steps = 0
                while search_lo <= search_hi and steps < max_steps do
                    steps = steps + 1
                    local mid = math.floor((search_lo + search_hi) / 2)
                    document:buildSyntheticPageMap(mid)
                    last_built_cpp = mid
                    local result_pages = document.getPageMap and #document:getPageMap() or physical_pages
                    local diff = math.abs(result_pages - physical_pages)
                    if diff < best_diff then
                        best_diff = diff
                        cpp = mid
                    end
                    if result_pages == physical_pages then
                        return true
                    elseif result_pages < physical_pages then
                        search_hi = mid - 1
                    else
                        search_lo = mid + 1
                    end
                end
                return best_diff == 0
            end

            if not binary_search(lo, hi, 10) and (lo > 50 or hi < 30000) then
                -- Fallback to full range (16 steps covers 50..30000 completely)
                binary_search(50, 30000, 16)
            end

            if last_built_cpp ~= cpp then
                document:buildSyntheticPageMap(cpp)
            end
        end
    end

    -- Save to KOReader settings + dedicated cache keys so _postInit never invalidates 0s open
    if not use_embedded then
        doc_settings:saveSetting("pagemap_chars_per_synthetic_page", cpp)
        doc_settings:saveSetting("yanllsama_cached_cpp", cpp)
        doc_settings:saveSetting("yanllsama_cached_phys", physical_pages)
    else
        doc_settings:delSetting("pagemap_chars_per_synthetic_page")
        doc_settings:delSetting("yanllsama_cached_cpp")
        doc_settings:delSetting("yanllsama_cached_phys")
    end
    doc_settings:saveSetting("pagemap_use_page_labels", true)
    doc_settings:saveSetting("show_page_overlap_marker", Theme.isOverlapMarkerEnabled())

    if pagemap then
        if not use_embedded then
            pagemap.chars_per_synthetic_page = cpp
        else
            pagemap.chars_per_synthetic_page = nil
        end
        pagemap.use_page_labels = true
        pagemap.page_labels_cache = nil
        if not pagemap.has_pagemap then
            pagemap.has_pagemap = true
            if self.view and self.view.registerViewModule then
                pcall(function()
                    self.view:registerViewModule("pagemap", pagemap)
                end)
            end
        end
    end

    doc_settings:saveSetting("pagemap_doc_pages", physical_pages)
    if self.data then self.data.pages = physical_pages end
    updateBookPagesInDB(self, physical_pages)

    local total_screens = document and document:getPageCount() or physical_pages
    local calculated_ratio = math.floor((total_screens / physical_pages) * 100 + 0.5) / 100
    doc_settings:saveSetting("yanllsama_screen_ratio", calculated_ratio)
    local sw, sh = getScreenDimensions()
    if sw and sh then
        doc_settings:saveSetting("yanllsama_synced_screen_w", sw)
        doc_settings:saveSetting("yanllsama_synced_screen_h", sh)
    end
    doc_settings:saveSetting("yanllsama_synced_total_screens", total_screens)
    saveBookToCatalog(self.ui, physical_pages)
    -- Automatically lock font size after sync unless caller explicitly preserves unlocked state
    local existing_lock = doc_settings:readSetting("yanllsama_font_locked")
    if not preserve_lock_state or existing_lock == nil then
        doc_settings:saveSetting("yanllsama_font_locked", true)
        local cur_size = (self.ui and self.ui.font and self.ui.font.configurable and self.ui.font.configurable.font_size)
            or (document and document.configurable and document.configurable.font_size)
        if cur_size then
            doc_settings:saveSetting("yanllsama_locked_font_size", cur_size)
        end
    end
    self._yanllsama_phys_label_prev = getPagemapPhysicalPage(pagemap, physical_pages)
    self._phys_curr = nil
    self._phys_next = nil
    local synced_screen_page = (document and document.getCurrentPage and document:getCurrentPage())
        or (self.ui and self.ui.getCurrentPage and self.ui:getCurrentPage())
    if type(synced_screen_page) == "number" and synced_screen_page > 0 then
        self.curr_page = synced_screen_page
    end
    -- Clear any partial-rerender onPageUpdate blocker and seed current physical page timestamp
    rawset(self, "onPageUpdate", nil)
    if self._yanllsama_phys_label_prev and self.page_stat then
        local now_ts = os.time()
        if not self.page_stat[self._yanllsama_phys_label_prev] then
            self.page_stat[self._yanllsama_phys_label_prev] = { { now_ts, 0 } }
        end
        self._yanllsama_screen_last_ts = now_ts
        self._yanllsama_phys_curr_acc_dur = 0
    end

    return calculated_ratio
end

function ReaderStatistics:setPhysicalSyncActive(new_state)
    if isFixedLayoutDocument(self.document) then
        UIManager:show(InfoMessage:new{
            text = L("Physical Page Sync is only for reflowable books (EPUB, etc.), not fixed-layout files (PDF, CBZ, DJVU)."),
            timeout = 3,
        })
        return
    end
    local current = self.ui.doc_settings:readSetting("yanllsama_sync_enabled")
    if current == nil then current = true end
    if new_state == nil then
        new_state = not current
    end
    if new_state == current then return end

    self.ui.doc_settings:saveSetting("yanllsama_sync_enabled", new_state)

    if not new_state then
        self.ui.doc_settings:saveSetting("yanllsama_font_locked", false)
        self.ui.doc_settings:saveSetting("yanllsama_locked_font_size", nil)
        self.ui.doc_settings:saveSetting("yanllsama_screen_ratio", 1)
        self.ui.doc_settings:delSetting("yanllsama_cached_cpp")
        self.ui.doc_settings:delSetting("yanllsama_cached_phys")
        local pagemap = (self.view and self.view.pagemap) or (self.ui and self.ui.pagemap)
        if pagemap then
            pagemap.use_page_labels = false
            pagemap.show_page_labels = false
            pagemap.page_labels_cache = nil
            pagemap.chars_per_synthetic_page = nil
            if not pagemap.has_pagemap_document_provided then
                pagemap.has_pagemap = false
            end
            if type(pagemap.resetLayout) == "function" then pcall(pagemap.resetLayout, pagemap) end
            if type(pagemap.updateVisibleLabels) == "function" then pcall(pagemap.updateVisibleLabels, pagemap) end
        end
        self.ui.doc_settings:saveSetting("pagemap_use_page_labels", false)
        self.ui.doc_settings:saveSetting("show_page_overlap_marker", false)
        self.ui.doc_settings:delSetting("pagemap_chars_per_synthetic_page")
        self.ui.doc_settings:delSetting("pagemap_doc_pages")

        if self.data and self.document then
            self.data.pages = self.document:getPageCount()
            updateBookPagesInDB(self, self.data.pages)
        end

        self._yanllsama_phys_label_prev = nil
        self._phys_curr = nil
        self._phys_next = nil
        self._phys_curr_anchored = nil
        _G.yanllsama_current_physical_pages = nil

        if type(self.resetLayout) == "function" then self:resetLayout() end
        if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
        UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
        UIManager:show(InfoMessage:new{
            text = L("Module Disabled.\nReverted to original settings."),
            timeout = 3,
        })
    else
        local phys = tonumber(self.ui.doc_settings:readSetting("yanllsama_physical_pages"))
        if phys and phys > 0 then
            self:applyPerfectSync(phys, false, false)
            if type(self.resetLayout) == "function" then self:resetLayout() end
            if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
            UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
            UIManager:show(InfoMessage:new{
                text = L("Module Enabled.\nPhysical page sync restored."),
                timeout = 3,
            })
        else
            UIManager:show(InfoMessage:new{
                text = L("Module Enabled.\nEnter physical page count to sync."),
                timeout = 3,
            })
        end
    end
end

function ReaderStatistics:setFontLockState(new_state)
    if isFixedLayoutDocument(self.document) then
        UIManager:show(InfoMessage:new{
            text = L("Physical Page Sync is only for reflowable books (EPUB, etc.), not fixed-layout files (PDF, CBZ, DJVU)."),
            timeout = 3,
        })
        return
    end
    local current = isFontLocked(self.ui)
    if new_state == nil then
        new_state = not current
    end
    if new_state == current then return end

    self.ui.doc_settings:saveSetting("yanllsama_font_locked", new_state)
    if new_state then
        local cur_size = (self.ui.font and self.ui.font.configurable and self.ui.font.configurable.font_size)
            or (self.document and self.document.configurable and self.document.configurable.font_size)
        if cur_size then
            self.ui.doc_settings:saveSetting("yanllsama_locked_font_size", cur_size)
        end
        UIManager:show(InfoMessage:new{
            text = L("Font Size Locked!\nPhysical page layout protected against accidental changes."),
            timeout = 3,
        })
    else
        UIManager:show(InfoMessage:new{
            text = L("Font Size Unlocked.\nYou can now change font size or enter a new page count."),
            timeout = 3,
        })
    end
end

function ReaderStatistics:promptResetPhysicalSettings()
    if isFontLocked(self.ui) then
        UIManager:show(styleModernDialog(InfoMessage:new{
            text = L("🔒 Disable Lock Layout first before resetting settings."),
            width = getComfortDialogWidth(),
            timeout = 3,
        }))
        return
    end
    local ConfirmBox = (ModernAlerts and ModernAlerts.ConfirmBox) or require("ui/widget/confirmbox")

    UIManager:show(styleModernDialog(ConfirmBox:new{
        text = L("All physical page settings for this book will be cleared and KOReader defaults restored.\n\nAre you sure?"),
        ok_text = L("Yes, Reset"),
        cancel_text = L("Cancel"),
        ok_callback = function()
            self.ui.doc_settings:saveSetting("yanllsama_physical_pages", nil)
            self.ui.doc_settings:saveSetting("yanllsama_sync_prompt_dismissed", nil)
            self.ui.doc_settings:saveSetting("yanllsama_sync_prompt_later_count", nil)
            self.ui.doc_settings:saveSetting("yanllsama_font_locked", nil)
            self.ui.doc_settings:saveSetting("yanllsama_locked_font_size", nil)
            self.ui.doc_settings:saveSetting("yanllsama_screen_ratio", 1)
            self.ui.doc_settings:delSetting("yanllsama_cached_cpp")
            self.ui.doc_settings:delSetting("yanllsama_cached_phys")
            self.ui.doc_settings:delSetting("yanllsama_page_offset")
            self.ui.doc_settings:delSetting("yanllsama_use_embedded_pagemap")
            self.ui.doc_settings:delSetting("yanllsama_synced_screen_w")
            self.ui.doc_settings:delSetting("yanllsama_synced_screen_h")
            self.ui.doc_settings:delSetting("yanllsama_synced_total_screens")

            self.ui.doc_settings:saveSetting("pagemap_use_page_labels", false)
            self.ui.doc_settings:saveSetting("show_page_overlap_marker", false)
            self.ui.doc_settings:delSetting("pagemap_chars_per_synthetic_page")
            self.ui.doc_settings:delSetting("pagemap_doc_pages")

            local pagemap = (self.view and self.view.pagemap) or (self.ui and self.ui.pagemap)
            if pagemap then
                pagemap.use_page_labels = false
                pagemap.show_page_labels = false
                pagemap.page_labels_cache = nil
                pagemap.chars_per_synthetic_page = nil
                if not pagemap.has_pagemap_document_provided then
                    pagemap.has_pagemap = false
                end
                if type(pagemap.resetLayout) == "function" then pcall(pagemap.resetLayout, pagemap) end
                if type(pagemap.updateVisibleLabels) == "function" then pcall(pagemap.updateVisibleLabels, pagemap) end
            end

            if self.data and self.document then
                self.data.pages = self.document:getPageCount()
                updateBookPagesInDB(self, self.data.pages)
            end

            self._yanllsama_phys_label_prev = nil
            self._phys_curr = nil
            self._phys_next = nil
            self._phys_curr_anchored = nil
            _G.yanllsama_current_physical_pages = nil

            if type(self.resetLayout) == "function" then self:resetLayout() end
            if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
            UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))

            UIManager:show(styleModernDialog(InfoMessage:new{
                text = L("Everything reset!"),
                width = getComfortDialogWidth(),
                timeout = 3,
            }))
        end,
    }))
end

function ReaderStatistics:convertLegacyBookStats(old_total_pages, new_phys_pages)
    if not self.id_curr_book or not old_total_pages or old_total_pages <= 0
        or not new_phys_pages or new_phys_pages <= 0 then
        return false, 0
    end
    self:insertDB()
    local conn = SQ3.open(getDbPath(self))
    if not conn then return false, 0 end

    local converted_rows = 0
    local ok_tx, tx_err = pcall(function()
        conn:exec("BEGIN;")
        local stmt_sel = conn:prepare("SELECT page, start_time, duration FROM page_stat_data WHERE id_book = ? ORDER BY start_time ASC, page ASC;")
        local res, nb = stmt_sel:reset():bind(self.id_curr_book):resultset("i")
        stmt_sel:close()

        -- Aggregate mapped rows by (new_page, start_time) to avoid PK collisions with zero data loss
        local merged_map = {}
        local ordered_keys = {}
        for i = 1, (nb or 0) do
            local old_p = tonumber(res[1][i]) or 1
            local ts = tonumber(res[2][i]) or os.time()
            local dur = tonumber(res[3][i]) or 0
            local new_p = math.max(1, math.min(new_phys_pages, math.floor((old_p * new_phys_pages / old_total_pages) + 0.5)))
            local k = tostring(new_p) .. ":" .. tostring(ts)
            if merged_map[k] then
                merged_map[k].duration = merged_map[k].duration + dur
            else
                merged_map[k] = { page = new_p, ts = ts, duration = dur }
                table.insert(ordered_keys, k)
            end
        end

        local stmt_del = conn:prepare("DELETE FROM page_stat_data WHERE id_book = ?;")
        stmt_del:reset():bind(self.id_curr_book):step()
        stmt_del:close()

        local stmt_ins = conn:prepare("INSERT OR REPLACE INTO page_stat_data VALUES(?, ?, ?, ?, ?);")
        for _, k in ipairs(ordered_keys) do
            local item = merged_map[k]
            if item.duration > 0 then
                stmt_ins:reset():bind(self.id_curr_book, item.page, item.ts, item.duration, new_phys_pages):step()
                converted_rows = converted_rows + 1
            end
        end
        stmt_ins:close()

        local total_read_pages, total_read_time = conn:rowexec(string.format(STATISTICS_SQL_BOOK_TOTALS_QUERY, self.id_curr_book))
        local clamped_rp = math.min(tonumber(total_read_pages) or 0, new_phys_pages)
        local stmt_upd = conn:prepare("UPDATE book SET pages = ?, total_read_pages = ?, total_read_time = ? WHERE id = ?;")
        stmt_upd:reset():bind(new_phys_pages, clamped_rp, tonumber(total_read_time) or 0, self.id_curr_book):step()
        stmt_upd:close()
        conn:exec("COMMIT;")
    end)

    if not ok_tx then
        logger.warn("PhysicalPageSync: convertLegacyBookStats failed:", tx_err)
        pcall(conn.exec, conn, "ROLLBACK;")
        pcall(conn.close, conn)
        return false, 0
    end
    pcall(conn.close, conn)

    self.book_read_pages, self.book_read_time = self:getPageTimeTotalStats(self.id_curr_book)
    if self.book_read_pages > 0 then
        self.avg_time = self.book_read_time / self.book_read_pages
    end
    return true, converted_rows
end

function ReaderStatistics:maybePromptConvertLegacyStats(new_phys_pages, prev_total_pages)
    if not self.id_curr_book or not new_phys_pages or new_phys_pages <= 0 then
        return
    end
    local ok_q, distinct_pages, max_page, db_max_total = withDb(self, function(conn)
        return conn:rowexec(string.format(
            "SELECT count(DISTINCT page), max(page), max(total_pages) FROM page_stat_data WHERE id_book = %d;",
            self.id_curr_book
        ))
    end)
    if not ok_q then return end
    distinct_pages = tonumber(distinct_pages) or 0
    max_page = tonumber(max_page) or 0
    db_max_total = tonumber(db_max_total) or 0

    if distinct_pages <= 0 then return end
    local old_total = (db_max_total > 0 and db_max_total)
        or (prev_total_pages and prev_total_pages > 0 and prev_total_pages)
        or (self.document and self.document.getPageCount and self.document:getPageCount())
        or 0
    if old_total <= 0 then return end
    if old_total == new_phys_pages and max_page <= new_phys_pages then
        return
    end

    local ConfirmBox = (ModernAlerts and ModernAlerts.ConfirmBox) or require("ui/widget/confirmbox")
    UIManager:show(styleModernDialog(ConfirmBox:new{
        text = string.format(
            L("Found %d previously recorded pages for this book (from %d total pages).\n\nWould you like to proportionally convert old statistics to the new %d physical page layout?"),
            distinct_pages, old_total, new_phys_pages
        ),
        ok_text = L("Yes, Convert"),
        cancel_text = L("Keep As Is"),
        ok_callback = function()
            local ok_conv = self:convertLegacyBookStats(old_total, new_phys_pages)
            if ok_conv then
                UIManager:show(styleModernDialog(InfoMessage:new{
                    text = L("Old statistics converted to physical page layout!"),
                    width = getComfortDialogWidth(),
                    timeout = 3,
                }))
            end
        end,
    }))
end

function ReaderStatistics:promptEnterPhysicalPages(bypass_lock_check)
    local SpinWidget = require("ui/widget/spinwidget")

    if isFixedLayoutDocument(self.document) then
        UIManager:show(InfoMessage:new{
            text = L("Physical Page Sync is only for reflowable books (EPUB, etc.), not fixed-layout files (PDF, CBZ, DJVU)."),
            timeout = 3,
        })
        return
    end

    if self.ui.doc_settings:readSetting("yanllsama_sync_enabled") == false then
        UIManager:show(InfoMessage:new{
            text = L("Please set the module to 'Active' first."),
            timeout = 3,
        })
        return
    end

    if not bypass_lock_check and isFontLocked(self.ui) then
        UIManager:show(InfoMessage:new{
            text = L("🔒 Font size is locked!\nUnlock 'Lock Font Size' first to enter or refresh page count."),
            timeout = 4,
        })
        return
    end

    local prev_total = (self.data and self.data.pages) or (self.document and self.document.getPageCount and self.document:getPageCount())
    local default_val = self.ui.doc_settings:readSetting("yanllsama_physical_pages")
        or lookupBookInCatalog(self.ui)
        or detectMetadataPageCount(self.ui)
        or (self.data and self.data.pages) or 1
    UIManager:show(SpinWidget:new{
        value = default_val, value_min = 1, value_max = 15000,
        ok_always_enabled = true,
        ok_text = L("Calculate & Save"),
        title_text = L("Physical Page Count"),
        callback = function(spin)
            local physical_pages = spin.value
            self.ui.doc_settings:saveSetting("yanllsama_physical_pages", physical_pages)
            self.ui.doc_settings:delSetting("yanllsama_use_embedded_pagemap")
            self.ui.doc_settings:saveSetting("yanllsama_sync_prompt_dismissed", true)
            self.ui.doc_settings:saveSetting("yanllsama_sync_prompt_later_count", 0)

            local calculated_ratio = self:applyPerfectSync(physical_pages, true, false)

            if type(self.resetLayout) == "function" then self:resetLayout() end
            if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
            UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))

            UIManager:show(InfoMessage:new{
                text = string.format(
                    L("Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."),
                    calculated_ratio
                ),
                timeout = 4,
                dismiss_callback = function()
                    self:maybePromptConvertLegacyStats(physical_pages, prev_total)
                end,
            })
        end,
    })
end

function ReaderStatistics:promptGoToPhysicalPage()
    if isFixedLayoutDocument(self.document) then
        UIManager:show(InfoMessage:new{
            text = L("Physical Page Sync is only for reflowable books (EPUB, etc.), not fixed-layout files (PDF, CBZ, DJVU)."),
            timeout = 3,
        })
        return
    end
    local phys_pages = getActivePhysicalPages(self.ui and self.ui.doc_settings)
    if not phys_pages or phys_pages <= 0 then
        UIManager:show(InfoMessage:new{
            text = L("Enter a physical page count first to use this feature."),
            timeout = 3,
        })
        return
    end
    local SpinWidget = require("ui/widget/spinwidget")
    local cur_phys = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, self.ui.doc_settings)
        or creToPhysRatio(self.ui:getCurrentPage(), self.ui.doc_settings:readSetting("yanllsama_screen_ratio") or 1.0, phys_pages)
    UIManager:show(SpinWidget:new{
        value = cur_phys,
        value_min = 1,
        value_max = phys_pages,
        ok_always_enabled = true,
        ok_text = L("Go"),
        title_text = L("Go to Physical Page"),
        callback = function(spin)
            -- User confirmed jumping to a page: do NOT reopen bottom menu tab
            if type(cancelReturnToPpsTab) == "function" then
                cancelReturnToPpsTab()
            end
            local target_phys = spin.value
            local offset = getActivePageOffset(self.ui.doc_settings)
            local raw_target = math.max(1, math.min(phys_pages, target_phys - offset))
            local _, phys_to_cre = getBookMapPageConverters(self.ui, phys_pages)
            local cre_page = phys_to_cre(raw_target)
            if self.ui.link and type(self.ui.link.addCurrentLocationToStack) == "function" then
                self.ui.link:addCurrentLocationToStack()
            end
            self.ui:handleEvent(Event:new("GotoPage", cre_page))
        end,
    })
end

function ReaderStatistics:getTodayPhysicalPagesRead()
    local now_tbl = os.date("*t", os.time())
    local today_str = string.format("%04d-%02d-%02d", now_tbl.year, now_tbl.month, now_tbl.day)
    local midnight_ts = os.time({ year = now_tbl.year, month = now_tbl.month, day = now_tbl.day, hour = 0, min = 0, sec = 0 })
    local ok_db, db_pages = withDb(self, function(conn)
        return conn:rowexec(string.format(
            "SELECT count(*) FROM (SELECT id_book, page FROM page_stat WHERE start_time >= %d GROUP BY id_book, page);",
            midnight_ts
        ))
    end)
    local total = (ok_db and tonumber(db_pages)) or 0
    total = total + (self.mem_read_pages or 0)
    return total, today_str
end

function ReaderStatistics:checkDailyPhysicalGoal()
    if not Theme.isDailyGoalEnabled() then return end
    local goal = Theme.getDailyGoalPages()
    if not goal or goal <= 0 then return end
    local now_tbl = os.date("*t", os.time())
    local today_str = string.format("%04d-%02d-%02d", now_tbl.year, now_tbl.month, now_tbl.day)
    if Theme.readGlobalSetting("yanllsama_pps_daily_goal_notified_day", "") == today_str then
        return
    end
    local read_today = self:getTodayPhysicalPagesRead()
    if read_today >= goal then
        Theme.saveGlobalSetting("yanllsama_pps_daily_goal_notified_day", today_str)
        UIManager:show(InfoMessage:new{
            text = string.format(L("🎉 Daily goal reached! You have read %d / %d physical pages today."), read_today, goal),
            width = getComfortDialogWidth(),
            timeout = 4,
        })
    end
end

-- Modern minimalist Chapter Lengths modal is attached from modules/ui_modals.lua

function ReaderStatistics:getReadingForecastAndComparison(remaining_pages, book_avg_sec)
    local forecast_str = nil
    local speed_cmp_str = nil
    local now_ts = os.time()
    local since_ts = now_ts - (14 * 86400)

    local ok_db, daily_pace, lib_avg = withDb(self, function(conn)
        local pace = nil
        local recent_pages, active_days = conn:rowexec(string.format(
            [[SELECT count(*), count(DISTINCT strftime('%%Y-%%m-%%d', start_time, 'unixepoch', 'localtime'))
              FROM (SELECT id_book, page, min(start_time) AS start_time
                    FROM page_stat WHERE start_time >= %d
                    GROUP BY id_book, page);]],
            since_ts
        ))
        recent_pages = tonumber(recent_pages) or 0
        active_days = tonumber(active_days) or 0
        if recent_pages > 0 and active_days > 0 then
            pace = recent_pages / active_days
        end

        local total_p, total_d = conn:rowexec(
            "SELECT count(*), sum(duration) FROM page_stat WHERE duration > 0;"
        )
        total_p = tonumber(total_p) or 0
        total_d = tonumber(total_d) or 0
        local avg_lib = (total_p >= 10 and total_d > 0) and (total_d / total_p) or nil
        return pace, avg_lib
    end)

    if ok_db then
        if daily_pace and daily_pace >= 1 and remaining_pages and remaining_pages > 0 then
            local est_days = math.max(1, math.ceil(remaining_pages / daily_pace))
            local target_date = os.date("%Y-%m-%d", now_ts + est_days * 86400)
            forecast_str = string.format(L("~%d days (%s)"), est_days, target_date)
        end
        if lib_avg and lib_avg > 0 and book_avg_sec and book_avg_sec > 0 then
            local diff_pct = Math.round(((lib_avg - book_avg_sec) / lib_avg) * 100)
            if diff_pct >= 5 then
                speed_cmp_str = string.format(L("%d%% faster than your average"), diff_pct)
            elseif diff_pct <= -5 then
                speed_cmp_str = string.format(L("%d%% slower than your average"), math.abs(diff_pct))
            else
                speed_cmp_str = L("Same as your library average")
            end
        end
    end
    return forecast_str, speed_cmp_str
end

function ReaderStatistics:promptSetBookFinishGoal()
    if isFixedLayoutDocument(self.document) then return end
    local ds = self.ui and self.ui.doc_settings
    if not ds then return end
    local phys_pages = getActivePhysicalPages(ds)
    if not phys_pages or phys_pages <= 0 then
        UIManager:show(styleModernDialog(InfoMessage:new{
            text = L("Enter a physical page count first to use this feature."),
            width = getComfortDialogWidth(),
            timeout = 3,
        }))
        return
    end
    local SpinWidget = require("ui/widget/spinwidget")
    local cur_days = tonumber(ds:readSetting("yanllsama_book_goal_days")) or 0
    UIManager:show(SpinWidget:new{
        value = cur_days,
        value_min = 0,
        value_max = 365,
        ok_always_enabled = true,
        title_text = L("Book Finish Goal (Days, 0 = Off)"),
        callback = function(spin)
            local days = math.floor(tonumber(spin.value) or 0)
            if days <= 0 then
                ds:delSetting("yanllsama_book_goal_days")
                ds:delSetting("yanllsama_book_goal_target_ts")
                UIManager:show(styleModernDialog(InfoMessage:new{
                    text = L("Book finish goal disabled."),
                    width = getComfortDialogWidth(),
                    timeout = 2,
                }))
            else
                local target_ts = os.time() + days * 86400
                ds:saveSetting("yanllsama_book_goal_days", days)
                ds:saveSetting("yanllsama_book_goal_target_ts", target_ts)
                local cur_phys = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, ds)
                    or creToPhysRatio(self.ui:getCurrentPage(), ds:readSetting("yanllsama_screen_ratio") or 1.0, phys_pages)
                local rem = math.max(1, phys_pages - cur_phys)
                local per_day = math.max(1, math.ceil(rem / days))
                UIManager:show(styleModernDialog(InfoMessage:new{
                    text = string.format(L("Book goal set: %d days (~%d p./day)."), days, per_day),
                    width = getComfortDialogWidth(),
                    timeout = 3,
                }))
            end
        end,
    })
end


-- Status Summary & iOS Advanced Settings modals are attached via modules/ui_modals.lua

function ReaderStatistics:promptCalibrateCurrentPage()
    local phys_pages = getActivePhysicalPages(self.ui and self.ui.doc_settings)
    if not phys_pages or phys_pages <= 0 then
        UIManager:show(InfoMessage:new{
            text = L("Enter a physical page count first to use this feature."),
            timeout = 3,
        })
        return
    end
    local SpinWidget = require("ui/widget/spinwidget")
    local raw_phys = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, self.ui.doc_settings, true)
        or creToPhysRatio(self.ui:getCurrentPage(), self.ui.doc_settings:readSetting("yanllsama_screen_ratio") or 1.0, phys_pages)
    local cur_adj = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, self.ui.doc_settings, false) or raw_phys
    UIManager:show(SpinWidget:new{
        value = cur_adj,
        value_min = 1,
        value_max = phys_pages,
        ok_always_enabled = true,
        ok_text = L("Calibrate"),
        title_text = L("Current Page in Print Book"),
        callback = function(spin)
            local new_offset = spin.value - raw_phys
            self.ui.doc_settings:saveSetting("yanllsama_page_offset", new_offset)
            self._yanllsama_phys_label_prev = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, self.ui.doc_settings)
            if self.ui.pagemap then
                self.ui.pagemap.page_labels_cache = nil
                if type(self.ui.pagemap.updateVisibleLabels) == "function" then
                    pcall(self.ui.pagemap.updateVisibleLabels, self.ui.pagemap)
                end
            end
            if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
            UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
            UIManager:show(InfoMessage:new{
                text = string.format(L("Calibration saved! Offset: %+d pages."), new_offset),
                width = getComfortDialogWidth(),
                timeout = 3,
            })
        end,
    })
end

function ReaderStatistics:promptManualPageOffset()
    local phys_pages = getActivePhysicalPages(self.ui and self.ui.doc_settings)
    if not phys_pages or phys_pages <= 0 then
        UIManager:show(InfoMessage:new{
            text = L("Enter a physical page count first to use this feature."),
            timeout = 3,
        })
        return
    end
    local SpinWidget = require("ui/widget/spinwidget")
    local cur_off = getActivePageOffset(self.ui.doc_settings)
    UIManager:show(SpinWidget:new{
        value = cur_off,
        value_min = -500,
        value_max = 500,
        ok_always_enabled = true,
        ok_text = L("Save"),
        title_text = L("Manual Page Offset (+/-)"),
        callback = function(spin)
            self.ui.doc_settings:saveSetting("yanllsama_page_offset", spin.value)
            self._yanllsama_phys_label_prev = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, self.ui.doc_settings)
            if self.ui.pagemap then
                self.ui.pagemap.page_labels_cache = nil
                if type(self.ui.pagemap.updateVisibleLabels) == "function" then
                    pcall(self.ui.pagemap.updateVisibleLabels, self.ui.pagemap)
                end
            end
            if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
            UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
            UIManager:show(InfoMessage:new{
                text = string.format(L("Calibration saved! Offset: %+d pages."), spin.value),
                width = getComfortDialogWidth(),
                timeout = 3,
            })
        end,
    })
end

function ReaderStatistics:resetPageOffset()
    if not self.ui or not self.ui.doc_settings then return end
    self.ui.doc_settings:delSetting("yanllsama_page_offset")
    local phys_pages = getActivePhysicalPages(self.ui.doc_settings)
    if phys_pages then
        self._yanllsama_phys_label_prev = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, self.ui.doc_settings)
    end
    if self.ui.pagemap then
        self.ui.pagemap.page_labels_cache = nil
        if type(self.ui.pagemap.updateVisibleLabels) == "function" then
            pcall(self.ui.pagemap.updateVisibleLabels, self.ui.pagemap)
        end
    end
    if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
    UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
    UIManager:show(InfoMessage:new{
        text = L("Calibration offset reset to 0."),
        timeout = 2,
    })
end

function ReaderStatistics:promptSetWizardMinScreens()
    local SpinWidget = require("ui/widget/spinwidget")
    UIManager:show(SpinWidget:new{
        value = Theme.getWizardMinScreens(),
        value_min = 0,
        value_max = 500,
        value_step = 5,
        value_hold_step = 20,
        ok_always_enabled = true,
        ok_text = L("Save"),
        title_text = L("Skip Short Books Under (Screens)"),
        callback = function(spin)
            Theme.saveGlobalSetting("yanllsama_pps_wizard_min_screens", spin.value)
        end,
    })
end

function ReaderStatistics:promptSetDailyGoalPages()
    local SpinWidget = require("ui/widget/spinwidget")
    UIManager:show(SpinWidget:new{
        value = Theme.getDailyGoalPages(),
        value_min = 1,
        value_max = 1000,
        value_step = 5,
        value_hold_step = 25,
        ok_always_enabled = true,
        ok_text = L("Save"),
        title_text = L("Daily Physical Page Goal"),
        callback = function(spin)
            Theme.saveGlobalSetting("yanllsama_pps_daily_goal_pages", spin.value)
        end,
    })
end

function ReaderStatistics:applyOverlapMarkerPreference(enabled)
    Theme.saveGlobalSetting("yanllsama_pps_overlap_marker", enabled)
    if self.ui and self.ui.doc_settings and getActivePhysicalPages(self.ui.doc_settings) then
        self.ui.doc_settings:saveSetting("show_page_overlap_marker", enabled)
        if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
        UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
    end
end

-- Onboarding wizard (illustrated modern welcome, font step, online fetch) is attached from modules/onboarding.lua

function ReaderStatistics:applyQuickSuggestedSync(physical_pages, use_embedded)
    if not physical_pages or physical_pages <= 0 then return end
    local prev_total = (self.data and self.data.pages) or (self.document and self.document.getPageCount and self.document:getPageCount())
    self.ui.doc_settings:saveSetting("yanllsama_physical_pages", physical_pages)
    if use_embedded then
        self.ui.doc_settings:saveSetting("yanllsama_use_embedded_pagemap", true)
    else
        self.ui.doc_settings:delSetting("yanllsama_use_embedded_pagemap")
    end
    self.ui.doc_settings:saveSetting("yanllsama_sync_prompt_dismissed", true)
    self.ui.doc_settings:saveSetting("yanllsama_sync_prompt_later_count", 0)

    local calculated_ratio = self:applyPerfectSync(physical_pages, not use_embedded, false)
    if type(self.resetLayout) == "function" then self:resetLayout() end
    if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
    UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))

    UIManager:show(InfoMessage:new{
        text = string.format(
            L("Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."),
            calculated_ratio
        ),
        timeout = 4,
        dismiss_callback = function()
            self:maybePromptConvertLegacyStats(physical_pages, prev_total)
        end,
    })
end

-- Event handlers for the bottom ConfigDialog tab & Dispatcher gestures
function ReaderStatistics:onYanllsamaSetStatsPause(paused)
    self:setManualStatsPaused(paused)
    return true
end

function ReaderStatistics:showResumeStatsPrompt()
    local ConfirmBox = (ModernAlerts and ModernAlerts.ConfirmBox) or require("ui/widget/confirmbox")
    UIManager:show(styleModernDialog(ConfirmBox:new{
        text = L("Statistics have been paused for 1 minute.\nWould you like to resume recording statistics?"),
        ok_text = L("Yes, Resume"),
        cancel_text = L("No, Keep Paused"),
        ok_callback = function()
            self:setManualStatsPaused(false)
            UIManager:show(InfoMessage:new{
                text = L("Statistics recording resumed."),
                timeout = 2,
            })
            if self.ui and self.ui.config and self.ui.config.config_dialog
                and type(self.ui.config.config_dialog.update) == "function" then
                pcall(self.ui.config.config_dialog.update, self.ui.config.config_dialog)
            end
        end,
        cancel_callback = function()
            -- Keep paused until user manually resumes
        end,
    }))
end

function ReaderStatistics:setManualStatsPaused(paused)
    local want_pause = (paused == true)
    if self._yanllsama_manual_pause_timer then
        UIManager:unschedule(self._yanllsama_manual_pause_timer)
        self._yanllsama_manual_pause_timer = nil
    end
    self._yanllsama_manual_stats_paused = want_pause
    if want_pause then
        self:onReadingPaused("manual_freeze")
        local owner_ui = self.ui
        local timer_fn
        timer_fn = function()
            self._yanllsama_manual_pause_timer = nil
            if getCurrentReaderUI() ~= owner_ui then return end
            if not self._yanllsama_manual_stats_paused then return end
            self:showResumeStatsPrompt()
        end
        self._yanllsama_manual_pause_timer = timer_fn
        UIManager:scheduleIn(60, timer_fn)
    else
        self:onReadingResumed("manual_freeze")
    end
end

function ReaderStatistics:onYanllsamaSetActive(new_state)
    self:setPhysicalSyncActive(new_state)
    return true
end

function ReaderStatistics:onYanllsamaSetFontLock(new_state)
    self:setFontLockState(new_state)
    return true
end

function ReaderStatistics:onYanllsamaPpsToggleFontLock()
    self:setFontLockState(nil)
    return true
end

local function reopenPpsBottomTab(ui)
    if not ui or not ui.config then return end
    local cfg = ui.config
    local function findPpsTabIdx(opts)
        if type(opts) ~= "table" then return nil end
        for i, tab in ipairs(opts) do
            if type(tab) == "table" and tab._is_yanllsama_pps_tab then
                return i
            end
        end
        return nil
    end
    if cfg.config_dialog then
        local idx = findPpsTabIdx(cfg.config_dialog.config_options)
        if idx and type(cfg.config_dialog.onShowConfigPanel) == "function" then
            pcall(cfg.config_dialog.onShowConfigPanel, cfg.config_dialog, idx)
        elseif type(cfg.config_dialog.update) == "function" then
            pcall(cfg.config_dialog.update, cfg.config_dialog)
            UIManager:setDirty(cfg.config_dialog, "ui")
        end
        return
    end
    if type(cfg.onShowConfigMenu) == "function" then
        pcall(cfg.onShowConfigMenu, cfg)
        if cfg.config_dialog then
            local idx = findPpsTabIdx(cfg.config_dialog.config_options)
            if idx and cfg.config_dialog.panel_index ~= idx and type(cfg.config_dialog.onShowConfigPanel) == "function" then
                pcall(cfg.config_dialog.onShowConfigPanel, cfg.config_dialog, idx)
            end
        end
    end
end

local pps_return_state = nil

local function ensureReturnWatcherInstalled()
    if UIManager._yanllsama_return_watcher then return end
    UIManager._yanllsama_return_watcher = true

    local orig_show = UIManager.show
    UIManager.show = function(self_um, widget, ...)
        local st = pps_return_state
        if st and st.active and type(widget) == "table" then
            local wname = tostring(widget.name or "")
            -- Track real dialogs/views opened from our tab, ignore transient toasts/notifications and ConfigDialog itself
            local is_toast = widget.is_toast or widget.toast or wname == "Notification" or wname == "ConfigDialog"
            if not is_toast then
                if (os.time() - st.armed_at) <= 600 then
                    st.tracked[widget] = true
                    st.saw_any = true
                else
                    pps_return_state = nil
                end
            end
        end
        return orig_show(self_um, widget, ...)
    end

    local orig_close = UIManager.close
    UIManager.close = function(self_um, widget, ...)
        local res = orig_close(self_um, widget, ...)
        local st = pps_return_state
        if st and st.active and widget and st.tracked[widget] then
            st.tracked[widget] = nil
            local target_ui = st.ui
            local check_token = (st.token or 0) + 1
            st.token = check_token
            UIManager:scheduleIn(0.15, function()
                local cur = pps_return_state
                if not cur or not cur.active or cur.token ~= check_token then return end
                if next(cur.tracked) == nil then
                    pps_return_state = nil
                    if target_ui and target_ui.config and not target_ui.config.config_dialog then
                        reopenPpsBottomTab(target_ui)
                    end
                end
            end)
        end
        return res
    end
end

cancelReturnToPpsTab = function()
    pps_return_state = nil
end

local function armReturnToPpsTab(ui)
    if not ui then return end
    ensureReturnWatcherInstalled()
    pps_return_state = {
        active = true,
        ui = ui,
        armed_at = os.time(),
        tracked = {},
        saw_any = false,
        token = 0,
    }
end

function ReaderStatistics:onYanllsamaPromptEnterPages()
    if self.ui and self.ui.config and self.ui.config.config_dialog then
        self.ui.config:onCloseConfigMenu()
    end
    armReturnToPpsTab(self.ui)
    UIManager:tickAfterNext(function()
        self:promptEnterPhysicalPages(false)
    end)
    return true
end

function ReaderStatistics:onYanllsamaPpsGotoPage()
    if self.ui and self.ui.config and self.ui.config.config_dialog then
        self.ui.config:onCloseConfigMenu()
    end
    armReturnToPpsTab(self.ui)
    UIManager:tickAfterNext(function()
        self:promptGoToPhysicalPage()
    end)
    return true
end

function ReaderStatistics:onYanllsamaPpsStatusSummary()
    if self.ui and self.ui.config and self.ui.config.config_dialog then
        self.ui.config:onCloseConfigMenu()
    end
    armReturnToPpsTab(self.ui)
    UIManager:tickAfterNext(function()
        self:showStatusSummary()
    end)
    return true
end

function ReaderStatistics:onYanllsamaResetSettings()
    if self.ui and self.ui.config and self.ui.config.config_dialog then
        self.ui.config:onCloseConfigMenu()
    end
    armReturnToPpsTab(self.ui)
    UIManager:tickAfterNext(function()
        self:promptResetPhysicalSettings()
    end)
    return true
end

function ReaderStatistics:openTopPhysicalPageSyncMenu()
    local ui = self.ui
    if not ui then return false end

    -- Close bottom config menu if currently open
    if ui.config and ui.config.config_dialog then
        ui.config:onCloseConfigMenu()
    end

    local rm = ui.menu
    if rm and type(rm.onShowMenu) == "function" then
        if rm.tab_item_table == nil and type(rm.setUpdateItemTable) == "function" then
            pcall(rm.setUpdateItemTable, rm)
        end

        -- Locate the statistics item and our Physical Page Sync submenu in tab_item_table
        local target_tab_idx, target_stats_item, target_sync_item
        if type(rm.tab_item_table) == "table" then
            for tab_idx, tab_items in ipairs(rm.tab_item_table) do
                if type(tab_items) == "table" then
                    for _, item in ipairs(tab_items) do
                        if type(item) == "table" and type(item.sub_item_table) == "table" then
                            for _, sub in ipairs(item.sub_item_table) do
                                if type(sub) == "table" and sub._is_yanllsama_sync then
                                    target_tab_idx = tab_idx
                                    target_stats_item = item
                                    target_sync_item = sub
                                    break
                                end
                            end
                        end
                        if target_sync_item then break end
                    end
                end
                if target_sync_item then break end
            end
        end

        rm:onShowMenu(target_tab_idx)
        local main_menu = rm.menu_container and rm.menu_container[1]
        if main_menu and target_stats_item and target_sync_item
            and type(main_menu.onMenuSelect) == "function" then
            if target_tab_idx and type(main_menu.switchMenuTab) == "function" then
                pcall(main_menu.switchMenuTab, main_menu, target_tab_idx)
            end
            pcall(main_menu.onMenuSelect, main_menu, target_stats_item)
            pcall(main_menu.onMenuSelect, main_menu, target_sync_item)
            return true
        end
        return true
    end
    return false
end

function ReaderStatistics:onYanllsamaOpenTopMenu()
    if self.ui and self.ui.config and self.ui.config.config_dialog then
        self.ui.config:onCloseConfigMenu()
    end
    UIManager:tickAfterNext(function()
        self:showAdvancedSettingsDialog(1)
    end)
    return true
end

function ReaderStatistics:onYanllsamaOpenBookMap()
    if self.ui and self.ui.config and self.ui.config.config_dialog then
        self.ui.config:onCloseConfigMenu()
    end
    armReturnToPpsTab(self.ui)
    UIManager:tickAfterNext(function()
        if self.ui then
            if self.ui.thumbnail and type(self.ui.thumbnail.onShowBookMap) == "function" then
                self.ui.thumbnail:onShowBookMap()
            else
                self.ui:handleEvent(Event:new("ShowBookMap"))
            end
        end
    end)
    return true
end

function ReaderStatistics:onYanllsamaOpenPageBrowser()
    if self.ui and self.ui.config and self.ui.config.config_dialog then
        self.ui.config:onCloseConfigMenu()
    end
    armReturnToPpsTab(self.ui)
    UIManager:tickAfterNext(function()
        if self.ui then
            if self.ui.thumbnail and type(self.ui.thumbnail.onShowPageBrowser) == "function" then
                self.ui.thumbnail:onShowPageBrowser()
            else
                self.ui:handleEvent(Event:new("ShowPageBrowser"))
            end
        end
    end)
    return true
end

function ReaderStatistics:onYanllsamaOpenChapterLengths()
    if self.ui and self.ui.config and self.ui.config.config_dialog then
        self.ui.config:onCloseConfigMenu()
    end
    armReturnToPpsTab(self.ui)
    UIManager:tickAfterNext(function()
        if self.ui then
            self:showChapterLengths()
        end
    end)
    return true
end

function ReaderStatistics:onYanllsamaOpenBookmarks()
    if self.ui and self.ui.config and self.ui.config.config_dialog then
        self.ui.config:onCloseConfigMenu()
    end
    armReturnToPpsTab(self.ui)
    UIManager:tickAfterNext(function()
        if self.ui then
            if self.ui.bookmark and type(self.ui.bookmark.onShowBookmark) == "function" then
                self.ui.bookmark:onShowBookmark()
            else
                self.ui:handleEvent(Event:new("ShowBookmark"))
            end
        end
    end)
    return true
end

function ReaderStatistics:initData()
    self.is_doc = true
    self._yanllsama_is_pdf = isFixedLayoutDocument(self.document)
    if self.ui then
        local sw, sh = getScreenDimensions()
        self.ui._yanllsama_last_screen_w = sw
        self.ui._yanllsama_last_screen_h = sh
    end

    -- If book was marked complete at e.g. 265 pages,
    -- setting physical pages to 384 keeps it complete and stats freeze without this check!
    local summary = self.ui.doc_settings:readSetting("summary") or {}
    local physical_pages = getActivePhysicalPages(self.ui.doc_settings)
    if physical_pages and summary.status == "complete" then
        local cur_p = (self.ui.paging and self.ui.paging.current_page)
            or (self.ui.rolling and self.ui.rolling.current_page)
            or (self.ui.getCurrentPage and self.ui:getCurrentPage())
        local doc_pages = self.ui.document and self.ui.document.getPageCount and self.ui.document:getPageCount()
        if cur_p and doc_pages and cur_p < doc_pages then
            summary.status = "reading"
            self.ui.doc_settings:saveSetting("summary", summary)
        end
    end

    self.is_doc_not_finished = summary.status ~= "complete"
    self.is_doc_not_frozen = self.is_doc_not_finished or not self.settings.freeze_finished_books

    local book_properties = self.ui.doc_props
    self.data.title = book_properties.display_title
    self.data.authors = book_properties.authors or "N/A"
    self.data.language = book_properties.language or "N/A"
    local series
    if book_properties.series then
        series = book_properties.series
        if book_properties.series_index then
            series = series .. " #" .. book_properties.series_index
        end
    end
    self.data.series = series or "N/A"

    -- Ensure locked font size matches the actual rendered font size before sync ratio is calculated
    local font_size_drifted = false
    if physical_pages and not self._yanllsama_is_pdf and isFontLocked(self.ui) then
        local locked_size = self.ui.doc_settings:readSetting("yanllsama_locked_font_size")
        local cur_size = (self.ui.font and self.ui.font.configurable and self.ui.font.configurable.font_size)
            or (self.document and self.document.configurable and self.document.configurable.font_size)
        if cur_size then
            if not locked_size then
                self.ui.doc_settings:saveSetting("yanllsama_locked_font_size", cur_size)
            elseif cur_size ~= locked_size then
                -- Keep rendered font truthful (e.g., cross-device sync) and align lock + ratio to it
                self.ui.doc_settings:saveSetting("yanllsama_locked_font_size", cur_size)
                font_size_drifted = true
            end
        end
    end

    -- Detect universal display/device dimension or total screen count changes across devices
    local display_layout_changed = false
    if physical_pages and not self._yanllsama_is_pdf then
        local cur_sw, cur_sh = getScreenDimensions()
        local saved_sw = tonumber(self.ui.doc_settings:readSetting("yanllsama_synced_screen_w"))
        local saved_sh = tonumber(self.ui.doc_settings:readSetting("yanllsama_synced_screen_h"))
        local saved_screens = tonumber(self.ui.doc_settings:readSetting("yanllsama_synced_total_screens"))
        local cur_screens = self.document and self.document.getPageCount and self.document:getPageCount()
        if (saved_sw and saved_sh and cur_sw and cur_sh and (saved_sw ~= cur_sw or saved_sh ~= cur_sh))
            or (saved_screens and cur_screens and saved_screens > 0 and cur_screens > 0 and saved_screens ~= cur_screens) then
            display_layout_changed = true
        end
    end

    if physical_pages and not self._yanllsama_is_pdf then
        self.data.pages = physical_pages
        _G.yanllsama_current_physical_pages = physical_pages
        if self.document and self.document.getPageCount then
            local pending_lib = self.ui and self.ui.doc_settings and self.ui.doc_settings:readSetting("yanllsama_pending_library_sync") == true
            if pending_lib then
                self.ui.doc_settings:delSetting("yanllsama_pending_library_sync")
            end
            local updated_ratio = self:applyPerfectSync(physical_pages, font_size_drifted or pending_lib, true)
            if display_layout_changed and updated_ratio then
                UIManager:scheduleIn(0.8, function()
                    if getCurrentReaderUI() ~= self.ui then return end
                    UIManager:show(InfoMessage:new{
                        text = string.format(
                            L("Display layout changed. Physical page ratio automatically updated: %.2f screens/page"),
                            updated_ratio
                        ),
                        width = getComfortDialogWidth(),
                        timeout = 3,
                    })
                end)
            end
        end
    else
        self.data.pages = self.document:getPageCount()
        _G.yanllsama_current_physical_pages = nil
        if not self._yanllsama_is_pdf then
            self:maybeShowOnboardingWizard()
        end
    end

    if self.ui then
        self.ui._yanllsama_ready = true
    end

    local BookStatusWidget = require("ui/widget/bookstatuswidget")
    if not BookStatusWidget._yanllsama_orig_getStatReadPages then
        BookStatusWidget._yanllsama_orig_getStatReadPages = BookStatusWidget.getStatReadPages
        BookStatusWidget.getStatReadPages = function(this)
            local p = getActivePhysicalPages(this.ui and this.ui.doc_settings)
            if p then
                local stats_book = this.ui and this.ui.statistics and this.ui.statistics:getStatsBookStatus() or {}
                if stats_book.pages then
                    return string.format("%s/%s", stats_book.pages, p)
                end
            end
            return this:_yanllsama_orig_getStatReadPages()
        end
    end

    installBookMapHooks()
    installPageBrowserHooks()
    installPageMapHooks()
    installTocHooks()

    -- ==========================================
    -- Font Size Locking Protection
    -- ==========================================
    installFontProtection(self)
    -- ==========================================
    self.data.highlights, self.data.notes = self.ui.annotation:getNumberOfHighlightsAndNotes()
    self.id_curr_book = self:getIdBookDB()
    if not self.id_curr_book then return end

    -- ==========================================
    -- Database Update (Persist physical pages in DB only if changed)
    -- ==========================================
    if physical_pages and not self._yanllsama_is_pdf then
        updateBookPagesInDB(self, physical_pages)
    end
    -- ==========================================

    self.book_read_pages, self.book_read_time = self:getPageTimeTotalStats(self.id_curr_book)
    if self.book_read_pages > 0 then
        self.avg_time = self.book_read_time / self.book_read_pages
    else
        self.avg_time = math.floor(0.50 * self.settings.max_sec)
        logger.dbg("ReaderStatistics: Initializing average time per page at 50% of the max value, i.e.,", self.avg_time)
    end
end

function ReaderStatistics:onDocumentRerendered()
    local new_pagecount = self.document:getPageCount()

    -- ==========================================
    -- Physical Page Lock (2)
    -- ==========================================
    local physical_pages = getActivePhysicalPages(self.ui.doc_settings)
    if physical_pages then
        new_pagecount = physical_pages
    end
    -- ==========================================

    if new_pagecount ~= self.data.pages then
        logger.dbg("ReaderStatistics: Pagecount change, flushing volatile book statistics")
        self:insertDB(new_pagecount)
    end

    self.data.pages = new_pagecount
end

function ReaderStatistics:onDocumentPartiallyRerendered(first_partial_rerender)
    local se = self.ui and self.ui.doc_settings and self.ui.doc_settings:readSetting("yanllsama_sync_enabled")
    if se == false then
        if not first_partial_rerender then return end
        self.onPageUpdate = function(this, pageno)
            if pageno == false then
                return ReaderStatistics.onPageUpdate(this, false)
            end
            return
        end
    else
        -- Keep Ninja Engine v4 onPageUpdate active even after partial rerender
        rawset(self, "onPageUpdate", nil)
    end
end

local function handleScreenOrientationChange(stats, dimen)
    if not stats or not stats.ui or not stats.ui.doc_settings then return end
    if isFixedLayoutDocument(stats.document) then return end
    local w, h = getScreenDimensions(dimen)
    if not w or not h then return end

    local prev_w = stats.ui._yanllsama_last_screen_w
    local prev_h = stats.ui._yanllsama_last_screen_h
    stats.ui._yanllsama_last_screen_w = w
    stats.ui._yanllsama_last_screen_h = h
    if prev_w and prev_h and (prev_w ~= w or prev_h ~= h) then
        local phys_pages = getActivePhysicalPages(stats.ui.doc_settings)
        if phys_pages and phys_pages > 0 then
            scheduleDynamicRatioRecalc(stats.ui, "orientation")
        end
    end
end

local orig_onSetDimensions = ReaderStatistics.onSetDimensions
function ReaderStatistics:onSetDimensions(dimen)
    local res
    if orig_onSetDimensions then
        res = orig_onSetDimensions(self, dimen)
    end
    handleScreenOrientationChange(self, dimen)
    return res
end

local orig_onScreenResize = ReaderStatistics.onScreenResize
function ReaderStatistics:onScreenResize(dimen)
    local res
    if orig_onScreenResize then
        res = orig_onScreenResize(self, dimen)
    end
    handleScreenOrientationChange(self, dimen)
    return res
end

function ReaderStatistics:resetVolatileStats(now_ts)
    -- Computed by onPageUpdate
    self.pageturn_count = 0
    self.mem_read_time = 0
    self.mem_read_pages = 0

    -- Volatile storage pending flush to db
    self.page_stat = {}

    -- Re-seed the volatile stats with minimal data about the current page.
    -- If a timestamp is passed, it's the caller's responsibility to ensure that self.curr_page is accurate.
    if now_ts then
        local stat_key = self._yanllsama_paused_stat_key or resolveStatPageKey(self)
        self.page_stat[stat_key] = { { now_ts, 0 } }
        if not self._yanllsama_screen_last_ts then
            self._yanllsama_screen_last_ts = now_ts
        end
    else
        self._yanllsama_screen_last_ts = nil
        self._yanllsama_phys_curr_acc_dur = nil
    end
end

function ReaderStatistics:getPageTimeTotalStats(id_book)
    if not id_book then return 0, 0 end
    local cap_sec = (self.id_curr_book and id_book == self.id_curr_book)
        and getEffectiveMaxSec(self)
        or ((self.settings and tonumber(self.settings.max_sec)) or 120)
    local ok, total_pages, total_time = withDb(self, function(conn)
        return conn:rowexec(string.format(STATISTICS_SQL_BOOK_CAPPED_TOTALS_QUERY, cap_sec, id_book))
    end)
    if not ok then
        return 0, 0
    end
    return tonumber(total_pages) or 0, tonumber(total_time) or 0
end

function ReaderStatistics:getStatsBookStatus()
    if not (self.settings.is_enabled and self.id_curr_book) then return end
    self:insertDB()
    local sql_stmt = [[
        SELECT count(*)
        FROM   (
                    SELECT strftime('%%Y-%%m-%%d', start_time, 'unixepoch', 'localtime') AS dates
                    FROM   page_stat
                    WHERE  id_book = %d
                    GROUP  BY dates
               );
    ]]
    local ok, total_days, total_read_pages, total_time_book = withDb(self, function(conn)
        local d = conn:rowexec(string.format(sql_stmt, self.id_curr_book))
        local rp, tb = conn:rowexec(string.format(STATISTICS_SQL_BOOK_TOTALS_QUERY, self.id_curr_book))
        return d, rp, tb
    end)
    if not ok then return end

    total_read_pages = tonumber(total_read_pages) or 0
    local p = getActivePhysicalPages(self.ui and self.ui.doc_settings)
    if p and total_read_pages > p then
        total_read_pages = p
    end

    return {
        days = tonumber(total_days) or 0,
        time = tonumber(total_time_book) or 0,
        pages = total_read_pages,
    }
end

function ReaderStatistics:insertDB(updated_pagecount)
    self._yanllsama_flush_scheduled = nil
    if not (self.id_curr_book and self.is_doc_not_frozen) then
        return
    end

    -- Check if there is any actual data to flush before opening SQLite
    local has_pending_data = false
    if self.page_stat then
        for _, data_list in pairs(self.page_stat) do
            for _, data_tuple in ipairs(data_list) do
                if data_tuple[2] > 0 then
                    has_pending_data = true
                    break
                end
            end
            if has_pending_data then break end
        end
    end
    if not has_pending_data and not updated_pagecount then
        return
    end

    local id_book = self.id_curr_book
    local now_ts = os.time()

    -- The current page stat, having yet no duration, will be ignored
    -- in the insertion, and its start ts would be lost. We'll give it
    -- to resetVolatileStats() so it can restore it
    local cur_page_start_ts = now_ts
    local _stat_curr_key = self._yanllsama_paused_stat_key or resolveStatPageKey(self)
    local cur_page_data = self.page_stat[_stat_curr_key]
    local cur_page_data_tuple = cur_page_data and cur_page_data[#cur_page_data]
    if cur_page_data_tuple and cur_page_data_tuple[2] == 0 then -- should always be true
        cur_page_start_ts = cur_page_data_tuple[1]
    end

    local physical_pages_lock = getActivePhysicalPages(self.ui and self.ui.doc_settings)
    local effective_pagecount = physical_pages_lock or (updated_pagecount and updated_pagecount or self.data.pages)
    local effective_max_sec = getEffectiveMaxSec(self)

    local conn = SQ3.open(getDbPath(self))
    if not conn then return end

    local book_read_pages, book_read_time
    local ok_tx, tx_err = pcall(function()
        -- Single atomic transaction for all writes (1 fsync instead of 3)
        conn:exec('BEGIN;')
        if has_pending_data then
            local stmt = conn:prepare("INSERT OR IGNORE INTO page_stat_data VALUES(?, ?, ?, ?, ?);")
            for page, data_list in pairs(self.page_stat) do
                for _, data_tuple in ipairs(data_list) do
                    -- See self.page_stat declaration above about the tuple's layout
                    local ts = data_tuple[1]
                    local duration = data_tuple[2]
                    -- Skip placeholder durations
                    if duration > 0 then
                        stmt:reset():bind(id_book, page, ts, duration, effective_pagecount):step()
                    end
                end
            end
            stmt:close()
        end

        -- Update the new pagecount now, so that subsequent queries against the view are accurate
        -- If physical page lock is active, ignore updated_pagecount and preserve lock
        local stmt_pages = conn:prepare([[
            UPDATE book
            SET    pages = ?
            WHERE  id = ? AND pages != ?;
        ]])
        stmt_pages:reset():bind(effective_pagecount, id_book, effective_pagecount):step()
        stmt_pages:close()

        book_read_pages, book_read_time = conn:rowexec(string.format(STATISTICS_SQL_BOOK_CAPPED_TOTALS_QUERY, effective_max_sec, id_book))
        local total_read_pages, total_read_time = conn:rowexec(string.format(STATISTICS_SQL_BOOK_TOTALS_QUERY, id_book))
        local clamped_read_pages = tonumber(total_read_pages) or 0
        if physical_pages_lock and clamped_read_pages > physical_pages_lock then
            clamped_read_pages = physical_pages_lock
        end

        -- And now update the rest of the book table...
        local stmt_book = conn:prepare([[
            UPDATE book
            SET    last_open = ?,
                   notes = ?,
                   highlights = ?,
                   total_read_time = ?,
                   total_read_pages = ?
            WHERE  id = ?;
        ]])
        stmt_book:reset():bind(now_ts, self.data.notes, self.data.highlights, total_read_time, clamped_read_pages, id_book):step()
        stmt_book:close()
        conn:exec('COMMIT;')
    end)

    if not ok_tx then
        logger.warn("PhysicalPageSync: insertDB transaction failed:", tx_err)
        pcall(conn.exec, conn, 'ROLLBACK;')
        pcall(conn.close, conn)
        return
    end
    pcall(conn.close, conn)

    self.book_read_pages = tonumber(book_read_pages) or 0
    self.book_read_time = tonumber(book_read_time) or 0
    if self.book_read_pages > 0 then
        self.avg_time = self.book_read_time / self.book_read_pages
    else
        self.avg_time = math.floor(0.50 * self.settings.max_sec)
    end

    self:resetVolatileStats(cur_page_start_ts)
end

function ReaderStatistics:getCurrentStat()
    self:insertDB()
    local id_book = self.id_curr_book
    local today_duration, today_pages = self:getTodayBookStats()
    local current_duration, current_pages = self:getCurrentBookStats()

    local ok_db, highlights, notes, total_days, total_time_book, total_read_pages, first_open = withDb(self, function(conn)
        local hl, nt = conn:rowexec(string.format("SELECT highlights, notes FROM book WHERE id = %d;", id_book))
        local sql_days = [[
            SELECT count(*)
            FROM   (
                        SELECT strftime('%%Y-%%m-%%d', start_time, 'unixepoch', 'localtime') AS dates
                        FROM   page_stat
                        WHERE  id_book = %d
                        GROUP  BY dates
                   );
        ]]
        local td = conn:rowexec(string.format(sql_days, id_book))

        local sql_tot = [[
            SELECT sum(duration),
                   count(DISTINCT page),
                   min(start_time)
            FROM   page_stat
            WHERE  id_book = %d;
        ]]
        local ttb, trp, fo = conn:rowexec(string.format(sql_tot, id_book))
        return hl, nt, td, ttb, trp, fo
    end)
    if not ok_db then return {} end

    local __, book_read_time = self:getPageTimeTotalStats(id_book)
    local now_ts = os.time()

    total_time_book = tonumber(total_time_book) or 0
    total_read_pages = tonumber(total_read_pages) or 0
    first_open = first_open or now_ts
    
    local physical_pages = getActivePhysicalPages(self.ui.doc_settings)
    if physical_pages then
        self.data.pages = physical_pages
        if total_read_pages > physical_pages then total_read_pages = physical_pages end
    else
        self.data.pages = self.document:getPageCount()
    end

    local current_page
    local total_pages
    local page_progress_string
    local percent_read
    if self.ui.pagemap and self.ui.pagemap:wantsPageLabels() then
        total_pages = self.data.pages
        local current_page_label, current_page_idx, total_pages_idx = self.ui.pagemap:getCurrentPageLabel()
        local last_page_label = self.ui.pagemap:getLastPageLabel()
        local numeric_lbl = current_page_label and tonumber(current_page_label)
        current_page = numeric_lbl or current_page_idx or self.ui:getCurrentPage()
        if total_pages and total_pages > 0 then
            current_page = math.max(1, math.min(total_pages, current_page))
        end
        if physical_pages and total_pages and total_pages > 0 then
            percent_read = Math.round(100 * current_page / total_pages)
        else
            percent_read = (total_pages_idx and total_pages_idx > 0) and Math.round(100 * current_page_idx / total_pages_idx) or 0
        end
        page_progress_string = ("%s / %s (%d%%)"):format(tostring(current_page_label or current_page), tostring(last_page_label or total_pages), percent_read)
    elseif self.document:hasHiddenFlows() then
        current_page = self.ui:getCurrentPage()
        local flow = self.document:getPageFlow(current_page)
        current_page = self.document:getPageNumberInFlow(current_page)
        total_pages = self.document:getTotalPagesInFlow(flow)
        percent_read = (total_pages > 0) and Math.round(100*current_page/total_pages) or 0
        if flow == 0 then
            page_progress_string = ("%d // %d (%d%%)"):format(current_page, total_pages, percent_read)
        else
            page_progress_string = ("[%d / %d]%d (%d%%)"):format(current_page, total_pages, flow, percent_read)
        end
    else
        current_page = self.ui:getCurrentPage()

        if physical_pages then
            local ratio = self.ui.doc_settings:readSetting("yanllsama_screen_ratio") or 1
            current_page = creToPhysRatio(current_page, ratio, physical_pages)
        end

        total_pages = self.data.pages
        percent_read = (total_pages > 0) and Math.round(100*current_page/total_pages) or 0
        page_progress_string = ("%d / %d (%d%%)"):format(current_page, total_pages, percent_read)
    end

    local first_open_days_ago = math.floor(tonumber(now_ts - first_open)/86400)
    local time_to_read = current_page and math.max(0, (total_pages - current_page) * self.avg_time) or 0
    local total_days_num = math.max(1, tonumber(total_days) or 0)
    local avg_day_time = book_read_time / total_days_num
    local estimate_days_to_read = (avg_day_time > 0) and math.ceil(time_to_read / avg_day_time) or 0
    local estimate_end_of_read_date = datetime.secondsToDate(tonumber(now_ts + estimate_days_to_read * 86400), true)
    local estimates_valid = time_to_read > 0 and avg_day_time > 0
    local g_settings = _G.G_reader_settings
    local user_duration_format = (g_settings and g_settings:readSetting("duration_format", "classic")) or "classic"
    local avg_page_time_string = datetime.secondsToClockDuration(user_duration_format, self.avg_time, false)
    local avg_day_time_string = datetime.secondsToClockDuration(user_duration_format, avg_day_time, false)
    local time_to_read_string = (time_to_read > 0) and datetime.secondsToClockDuration(user_duration_format, time_to_read, false) or _("N/A")

    local more_arrow = BD.mirroredUILayout() and "◂" or "▸"

    local estimated_popup = function()
        UIManager:show(InfoMessage:new{
            text = T(N_("There is 1 page (%2%) left to read.", "There are %1 pages (%2%) left to read.", total_pages - current_page), total_pages - current_page, 100 - percent_read) ..
                "\n\n" .. T(_("At the current rate of %1 per page, that will take %2 of reading time."), avg_page_time_string, time_to_read_string) ..
                "\n\n" .. T(N_("At the current rate of %1 per day, that will take 1 day.", "At the current rate of %1 per day, that will take %2 days.", estimate_days_to_read), avg_day_time_string, estimate_days_to_read),
            icon = "book.opened"
        })
    end

    local estimated_time_left, estimated_finish_date
    if self.is_doc_not_frozen then
        estimated_time_left = { _("Estimated reading time left") .. " ⓘ", time_to_read_string, callback = estimated_popup }
        estimated_finish_date = { _("Estimated finish date") .. " ⓘ", estimates_valid and T(N_("(in 1 day) %2", "(in %1 days) %2", estimate_days_to_read), estimate_days_to_read, estimate_end_of_read_date) or _("N/A"), callback = estimated_popup }
    else
        estimated_time_left = { _("Estimated reading time left"), _("finished") }
        local summary_tbl = self.ui.doc_settings:readSetting("summary")
        local mark_date = summary_tbl and summary_tbl.modified
        estimated_finish_date = { _("Book marked as finished"), mark_date and datetime.secondsToDate(datetime.stringToSeconds(mark_date), true) or _("N/A") }
    end
    estimated_time_left.separator = true
    estimated_finish_date.separator = true

    return {
        { _("Time spent reading this session"), datetime.secondsToClockDuration(user_duration_format, current_duration, false) },
        { _("Pages read this session"), tonumber(current_pages), separator = true },

        { _("Time spent reading today") .. " " .. more_arrow, datetime.secondsToClockDuration(user_duration_format, today_duration, false),
            callback = function()
                local CalendarView = require("calendarview")
                local title_callback = function(this)
                    return T(_("Today (%1)"), datetime.secondsToDate(now_ts, true))
                end
                CalendarView:showCalendarDayView(self, title_callback)
            end,
        },
        { _("Pages read today"), tonumber(today_pages), separator = true },

        { _("Total time spent on this book"), datetime.secondsToClockDuration(user_duration_format, total_time_book, false) },
        { _("Time spent reading"), datetime.secondsToClockDuration(user_duration_format, book_read_time, false) },
        estimated_time_left,

        { _("Days reading this book") .. " " .. more_arrow, tonumber(total_days),
            callback = function()
                local kv = self.kv
                UIManager:close(self.kv)
                self.kv = KeyValuePage:new{
                    title = T(_("Days reading %1"), self.data.title),
                    value_overflow_align = "right",
                    kv_pairs = self:getDatesForBook(id_book),
                    callback_return = function()
                        UIManager:show(kv)
                        self.kv = kv
                    end,
                    close_callback = function() self.kv = nil end,
                }
                UIManager:show(self.kv)
            end,
        },
        { _("Average time per day"), avg_day_time_string, separator = true },

        { _("Book start date"), T(N_("(1 day ago) %2", "(%1 days ago) %2", first_open_days_ago), first_open_days_ago, datetime.secondsToDate(tonumber(first_open), true)) },
        estimated_finish_date,

        { _("Current page/Total pages"), page_progress_string },
        { _("Pages read"), string.format("%d (%d%%)", total_read_pages, (self.data.pages > 0) and Math.round(100*total_read_pages/self.data.pages) or 0) },
        { _("Average time per page"), avg_page_time_string, separator = true },

        { _("Book highlights"), tonumber(highlights) },
        { _("Book notes"), tonumber(notes) },
    }
end

function ReaderStatistics:getBookStat(id_book)
    if id_book == nil then return end
    if self.id_curr_book and id_book == self.id_curr_book then
        self:insertDB()
    end
    local ok_db, book_row, stat_row = withDb(self, function(conn)
        local sql_book = [[
            SELECT title, authors, pages, last_open, highlights, notes
            FROM book
            WHERE id = %d;
        ]]
        local t, a, pg, lo, hl, nt = conn:rowexec(string.format(sql_book, id_book))

        local sql_days = [[
            SELECT count(*)
            FROM   (
                        SELECT strftime('%%Y-%%m-%%d', start_time, 'unixepoch', 'localtime') AS dates
                        FROM   page_stat
                        WHERE  id_book = %d
                        GROUP  BY dates
                   );
        ]]
        local td = conn:rowexec(string.format(sql_days, id_book))

        local sql_tot = [[
            SELECT sum(duration),
                   count(DISTINCT page),
                   min(start_time),
                   (select max(ps2.page) from page_stat as ps2 where ps2.id_book = %d and ps2.start_time = max(page_stat.start_time))
            FROM   page_stat
            WHERE  id_book = %d;
        ]]
        local ttb, trp, fo, lp = conn:rowexec(string.format(sql_tot, id_book, id_book))
        return { t, a, pg, lo, hl, nt }, { td, ttb, trp, fo, lp }
    end)
    if not ok_db or not book_row then return {} end

    local title, authors, pages, last_open, highlights, notes = unpack(book_row)
    local total_days, total_time_book, total_read_pages, first_open, last_page = unpack(stat_row)

    highlights = highlights and tonumber(highlights) or "?"
    notes = notes and tonumber(notes) or "?"

    local book_read_pages, book_read_time = self:getPageTimeTotalStats(id_book)
    local now_ts = os.time()

    if total_time_book == nil then total_time_book = 0 end
    if total_read_pages == nil then total_read_pages = 0 end
    if first_open == nil then first_open = now_ts end
    last_open = tonumber(last_open) or now_ts
    total_time_book = tonumber(total_time_book) or 0
    total_read_pages = tonumber(total_read_pages) or 0
    last_page = tonumber(last_page) or 0
    pages = tonumber(pages) or 1
    if pages <= 0 then pages = 1 end

    -- ==========================================
    -- Physical Page Lock for Past Books
    -- ==========================================
    local physical_pages = nil

    if self.id_curr_book and id_book == self.id_curr_book and self.ui and self.ui.doc_settings then
        physical_pages = getActivePhysicalPages(self.ui.doc_settings)
    end

    if physical_pages then
        pages = physical_pages
        -- page_stat already stores physical page numbers when sync is active; just clamp to [1, pages]
        if last_page > pages then last_page = pages end
        if total_read_pages > pages then total_read_pages = pages end
    end
    -- ==========================================

    local first_open_days_ago = math.floor(tonumber(now_ts - first_open)/86400)
    local last_open_days_ago = math.floor(tonumber(now_ts - last_open)/86400)
    local avg_time_per_page = (book_read_pages and book_read_pages > 0) and (book_read_time / book_read_pages) or 0
    local total_days_num = math.max(1, tonumber(total_days) or 0)
    local g_settings = _G.G_reader_settings
    local user_duration_format = (g_settings and g_settings:readSetting("duration_format", "classic")) or "classic"
    local more_arrow = BD.mirroredUILayout() and "◂" or "▸"
    return {
        { _("Title"), title},
        { _("Author(s)"), authors, separator = true },
        { _("Total time spent on this book"), datetime.secondsToClockDuration(user_duration_format, total_time_book, false) },
        { _("Time spent reading"), datetime.secondsToClockDuration(user_duration_format, book_read_time, false), separator = true },
        { _("Days reading this book") .. " " .. more_arrow, tonumber(total_days) or 0,
            callback = function()
                local kv = self.kv
                UIManager:close(self.kv)
                self.kv = KeyValuePage:new{
                    title = T(_("Days reading %1"), title),
                    value_overflow_align = "right",
                    kv_pairs = self:getDatesForBook(id_book),
                    callback_return = function()
                        UIManager:show(kv)
                        self.kv = kv
                    end,
                    close_callback = function() self.kv = nil end,
                }
                UIManager:show(self.kv)
            end,
        },
        { _("Average time per day"), datetime.secondsToClockDuration(user_duration_format, book_read_time/total_days_num, false), separator = true },
        { _("Book start date"), T(N_("(1 day ago) %2", "(%1 days ago) %2", first_open_days_ago), first_open_days_ago, datetime.secondsToDate(tonumber(first_open), true)) },
        { _("Last read date"), T(N_("(1 day ago) %2", "(%1 days ago) %2", last_open_days_ago), last_open_days_ago, datetime.secondsToDate(tonumber(last_open), true)), separator = true },
        { _("Last read page/Total pages"), string.format("%d / %d (%d%%)", last_page, pages, Math.round(100*last_page/pages)) },
        { _("Pages read"), string.format("%d (%d%%)", total_read_pages, Math.round(100*total_read_pages/pages)) },
        { _("Average time per page"), datetime.secondsToClockDuration(user_duration_format, avg_time_per_page, false), separator = true },
        { _("Book highlights"), highlights },
        { _("Book notes"), notes },
    }
end

function ReaderStatistics:onPageUpdate(pageno)
    if not self:isEnabledAndNotFrozen() then
        return
    end

    if self._reading_paused_ts then
        self._reading_paused_curr_page = pageno
        return
    end

    if self.curr_page == pageno then
        return
    end

    local closing = false
    if pageno == false then
        closing = true
        pageno = self.curr_page
    end

    local is_pdf = self._yanllsama_is_pdf
    if is_pdf == nil then
        is_pdf = isFixedLayoutDocument(self.document)
        self._yanllsama_is_pdf = is_pdf
    end

    -- ==========================================
    -- Ninja Engine v4: Physical Page Synchronization
    --
    -- CORE PRINCIPLE:
    --   When pagemap mode (synthetic or real) is active:
    --     Read the physical page number directly shown by KOReader
    --     via getCurrentPageLabel(). This is much more accurate
    --     than binary search or global ratio estimates.
    --   When pagemap is absent: estimate via ratio (legacy behavior).
    --
    -- CACHE LOGIC:
    --   Read label on each call and cache as _yanllsama_phys_label_prev
    --   for the next invocation to serve as the previous physical page
    --   (phys_prev).
    -- ==========================================

    -- ---- Read Ninja Engine v4 settings ----
    local SCREENS_PER_PAGE = 1.0
    local sync_enabled = false
    local physical_pages_locked = nil
    local use_pagemap_mode = false
    if not is_pdf then
        local se = self.ui.doc_settings:readSetting("yanllsama_sync_enabled")
        if se == nil then se = true end
        sync_enabled = se
        if sync_enabled then
            SCREENS_PER_PAGE = self.ui.doc_settings:readSetting("yanllsama_screen_ratio") or 1.0
            physical_pages_locked = getActivePhysicalPages(self.ui.doc_settings)
            -- If pagemap is active (synthetic or real), run in pagemap mode
            if self.ui.pagemap and self.ui.pagemap.has_pagemap and self.ui.pagemap.use_page_labels then
                use_pagemap_mode = true
            end
        end
    end

    local max_phys_pages = physical_pages_locked or (self.data and self.data.pages) or 9999

    -- ---- Interim Screen Time Accumulation Helper ----
    -- NOTE: data_tuple[1] (start_time) is NEVER modified! It marks true page start.
    -- Intermediate screen reading times are accumulated in _yanllsama_phys_curr_acc_dur
    -- and recorded accurately in one pass when page completes or book closes.
    local function accumulate_screen_time(phys_page)
        local now_ts = os.time()
        local last_ts = self._yanllsama_screen_last_ts
        if not last_ts then
            local page_data = self.page_stat[phys_page]
            local data_tuple = page_data and page_data[#page_data]
            last_ts = data_tuple and data_tuple[1] or now_ts
        end
        local diff_time = now_ts - last_ts
        local valid_time = 0
        local max_sec = self.settings.max_sec or 120
        -- Balanced 3-screen idle protection: normal reading screens keep 100% of their duration
        -- up to max_sec, while an abandoned screen (> 2x max_sec) is excluded without losing other screens.
        if Theme.isIdleScreenFilterEnabled() and diff_time > (max_sec * 2) then
            valid_time = 0
        elseif diff_time > max_sec then
            valid_time = max_sec
        elseif diff_time > 0 then
            valid_time = diff_time
        end
        if valid_time > 0 then
            self._yanllsama_phys_curr_acc_dur = (self._yanllsama_phys_curr_acc_dur or 0) + valid_time
        end
        self._yanllsama_screen_last_ts = now_ts
    end

    -- ---- Ninja Engine v4: Pagemap mode ----
    if not is_pdf and not closing and sync_enabled and use_pagemap_mode then
        if type(self.curr_page) == "number" and self.curr_page > 0 then
            local phys_now = getPagemapPhysicalPage(self.ui.pagemap, max_phys_pages)
            local phys_prev = self._yanllsama_phys_label_prev

            if phys_now and phys_prev then
                if phys_now == phys_prev then
                    -- Same physical page: only CRE screen changed. Accumulate time.
                    accumulate_screen_time(phys_prev)
                    self.curr_page = pageno
                    self._yanllsama_phys_label_prev = phys_now
                    return
                end
                -- Physical page changed: mark for persistence
                self._phys_curr = phys_prev
                self._phys_next = phys_now
            elseif phys_now and not phys_prev then
                -- Anchor physical label cleanly without misattributing prior time to the new page
                local now_ts = os.time()
                self._yanllsama_phys_label_prev = phys_now
                self.curr_page = pageno
                self._yanllsama_screen_last_ts = now_ts
                self._yanllsama_phys_curr_acc_dur = 0
                if not self.page_stat[phys_now] then
                    self.page_stat[phys_now] = { { now_ts, 0 } }
                end
                return
            end
        end
    -- ---- Ninja Engine v4: Ratio mode (when pagemap absent) ----
    elseif not is_pdf and not closing and sync_enabled and not use_pagemap_mode then
        if type(self.curr_page) == "number" and self.curr_page > 0 then
            if SCREENS_PER_PAGE >= 1.0 then
                local phys_prev = creToPhysRatio(self.curr_page, SCREENS_PER_PAGE, max_phys_pages)
                local phys_now  = creToPhysRatio(pageno, SCREENS_PER_PAGE, max_phys_pages)
                if phys_now == phys_prev then
                    accumulate_screen_time(phys_prev)
                    self.curr_page = pageno
                    return
                end
                self._phys_curr = phys_prev
                self._phys_next = phys_now
            else
                -- Multiplier mode (ratio < 1): multiple physical pages per screen
                local target_phys = creToPhysRatio(pageno, SCREENS_PER_PAGE, max_phys_pages)
                if not self._phys_curr_anchored then
                    self._phys_curr_anchored = creToPhysRatio(self.curr_page, SCREENS_PER_PAGE, max_phys_pages)
                end
                local curr_phys = self._phys_curr_anchored
                local next_phys
                if target_phys ~= curr_phys then
                    next_phys = target_phys
                else
                    next_phys = math.min(max_phys_pages, curr_phys + 1)
                end
                self._phys_curr_anchored = target_phys
                self._phys_curr = curr_phys
                self._phys_next = next_phys
            end
        end
    end

    local now_ts = os.time()

    -- ---- Determine page keys for recording ----
    local stat_curr_page = self.curr_page
    local stat_next_page = pageno
    if sync_enabled then
        if self._phys_curr then
            stat_curr_page = self._phys_curr
            stat_next_page = self._phys_next
        elseif use_pagemap_mode and self.ui.pagemap then
            local phys_fb = getPagemapPhysicalPage(self.ui.pagemap, max_phys_pages) or self._yanllsama_phys_label_prev
            if phys_fb then
                stat_curr_page = phys_fb
                stat_next_page = phys_fb
            end
        else
            stat_curr_page = self._phys_curr_anchored or creToPhysRatio(self.curr_page, SCREENS_PER_PAGE, max_phys_pages)
            stat_next_page = creToPhysRatio(pageno, SCREENS_PER_PAGE, max_phys_pages)
        end
    end

    local page_data  = self.page_stat[stat_curr_page]
    local data_tuple = page_data and page_data[#page_data]
    local then_ts    = data_tuple and data_tuple[1]

    if not then_ts then
        logger.dbg("ReaderStatistics: No timestamp for previous page", stat_curr_page)
        -- Initial page opening: create timestamp for stat_next_page
        self.page_stat[stat_next_page] = { { now_ts, 0 } }
        self.curr_page = pageno
        self._yanllsama_screen_last_ts = now_ts
        self._yanllsama_phys_curr_acc_dur = 0
        if use_pagemap_mode and self.ui.pagemap then
            self._yanllsama_phys_label_prev = getPagemapPhysicalPage(self.ui.pagemap, max_phys_pages)
        end
        self._phys_curr = nil
        self._phys_next = nil
        self._phys_curr_anchored = nil
        return
    end

    self.pageturn_count = self.pageturn_count + 1

    -- Calculate elapsed time on the physical page's last screen
    local last_screen_ts = self._yanllsama_screen_last_ts or then_ts
    local last_screen_diff = now_ts - last_screen_ts
    local last_screen_valid = 0
    local max_sec = self.settings.max_sec or 120
    if Theme.isIdleScreenFilterEnabled() and last_screen_diff > (max_sec * 2) then
        last_screen_valid = 0
    elseif last_screen_diff > max_sec then
        last_screen_valid = max_sec
    elseif last_screen_diff > 0 then
        last_screen_valid = last_screen_diff
    end

    -- Accumulated interim times + final screen time = Total physical page duration (capped consistently)
    local total_page_time = (self._yanllsama_phys_curr_acc_dur or 0) + last_screen_valid
    local effective_max_sec = getEffectiveMaxSec(self)
    if total_page_time > effective_max_sec then
        total_page_time = effective_max_sec
    end
    local valid_time = 0
    if total_page_time >= self.settings.min_sec then
        valid_time = total_page_time
    end

    if valid_time > 0 then
        -- Distribute duration across physical page range (only for small multi-page turns, not large TOC/GoTo jumps)
        local start_p, end_p
        if sync_enabled and self._phys_curr then
            start_p = self._phys_curr
            if self._phys_next and self._phys_next > self._phys_curr and (self._phys_next - self._phys_curr) <= 5 then
                end_p = self._phys_next - 1
            else
                end_p = self._phys_curr
            end
        else
            start_p = stat_curr_page
            end_p   = stat_curr_page
        end
        local pages_in_range = end_p - start_p + 1
        local time_per_page  = math.floor(valid_time / pages_in_range)
        local remainder      = valid_time - time_per_page * pages_in_range

        for p = start_p, end_p do
            local p_data = self.page_stat[p]
            if not p_data then
                p_data = { { then_ts, 0 } }
                self.page_stat[p] = p_data
            end
            local d_tuple = p_data[#p_data]
            local c_dur   = d_tuple[2]
            local allocated = time_per_page + (p == start_p and remainder or 0)
            if allocated > 0 then
                self.mem_read_time = self.mem_read_time + allocated
                self._yanllsama_session_time = (self._yanllsama_session_time or 0) + allocated
                if #p_data == 1 and c_dur == 0 then
                    self.mem_read_pages = self.mem_read_pages + 1
                    self._yanllsama_session_pages = (self._yanllsama_session_pages or 0) + 1
                end
                d_tuple[2] = c_dur + allocated
            end
        end
    end

    if closing then
        self._phys_curr = nil
        self._phys_next = nil
        self._phys_curr_anchored = nil
        self._yanllsama_screen_last_ts = now_ts
        self._yanllsama_phys_curr_acc_dur = 0
        return
    end

    if self.pageturn_count >= MAX_PAGETURNS_BEFORE_FLUSH then
        self.pageturn_count = 0
        if not self._yanllsama_flush_scheduled then
            self._yanllsama_flush_scheduled = true
            UIManager:tickAfterNext(function()
                self:insertDB()
            end)
        end
    end

    if self.book_read_pages > 0 or self.mem_read_pages > 0 then
        self.avg_time = (self.book_read_time + self.mem_read_time) / (self.book_read_pages + self.mem_read_pages)
    end

    -- Update curr_page (always store CRE screen number)
    self.curr_page = pageno

    -- Pagemap mode: cache new page's physical label
    if use_pagemap_mode and self.ui.pagemap then
        self._yanllsama_phys_label_prev = getPagemapPhysicalPage(self.ui.pagemap, max_phys_pages)
    end

    -- New entry timestamp for next page
    local new_page_data = self.page_stat[stat_next_page]
    if new_page_data then
        table.insert(new_page_data, { now_ts, 0 })
    else
        self.page_stat[stat_next_page] = { { now_ts, 0 } }
    end
    self._yanllsama_screen_last_ts = now_ts
    self._yanllsama_phys_curr_acc_dur = 0

    -- Clear temporary physical page variables
    self._phys_curr = nil
    self._phys_next = nil

    if valid_time > 0 and Theme.isDailyGoalEnabled() then
        self:checkDailyPhysicalGoal()
    end
end

function ReaderStatistics:onCloseDocument()
    -- If closing while paused (e.g. from top menu or sleep), shift pause time out first
    -- so pre-menu reading time is preserved and menu/sleep time is never counted.
    if self._reading_paused_ts then
        local pause_duration = os.time() - self._reading_paused_ts
        if pause_duration < 0 then pause_duration = 0 end
        local _pause_stat_key = self._yanllsama_paused_stat_key or resolveStatPageKey(self)
        local page_data = self.page_stat and self.page_stat[_pause_stat_key]
        local data_tuple = page_data and page_data[#page_data]
        if data_tuple then
            data_tuple[1] = data_tuple[1] + pause_duration
        end
        if self._yanllsama_screen_last_ts then
            self._yanllsama_screen_last_ts = self._yanllsama_screen_last_ts + pause_duration
        end
        self._reading_paused_ts = nil
        self._reading_paused_curr_page = nil
        self._yanllsama_paused_stat_key = nil
        self._yanllsama_pause_reasons = nil
    end
    self:onPageUpdate(false) -- update current page duration
    self:insertDB()
    -- Cancel any pending manual pause 1-minute reminder timer
    if self._yanllsama_manual_pause_timer then
        UIManager:unschedule(self._yanllsama_manual_pause_timer)
        self._yanllsama_manual_pause_timer = nil
    end
    self._yanllsama_manual_stats_paused = nil

    -- Capture book title and physical progress before cleanup for Modern End-of-Session Summary Card
    local sess_book_title = (self.data and self.data.title)
        or (self.document and type(self.document.getProps) == "function" and (self.document:getProps() or {}).title)
        or ""
    local sess_ds = self.ui and self.ui.doc_settings
    local sess_phys_pages = sess_ds and getActivePhysicalPages(sess_ds) or nil
    local sess_cur_phys = nil
    if sess_phys_pages and sess_phys_pages > 0 and self.ui then
        local total_s = (self.document and self.document.getPageCount and self.document:getPageCount()) or 0
        local r = (total_s > 0) and (total_s / sess_phys_pages) or (sess_ds:readSetting("yanllsama_screen_ratio") or 1.0)
        sess_cur_phys = getPagemapPhysicalPage(self.ui.pagemap, sess_phys_pages, sess_ds)
            or creToPhysRatio((type(self.ui.getCurrentPage) == "function" and self.ui:getCurrentPage()) or self.curr_page or 1, r, sess_phys_pages)
    end

    -- Optional Modern End-of-Session Summary Card (stays open until user taps Close)
    local sess_pages = self._yanllsama_session_pages or 0
    local sess_time = self._yanllsama_session_time or 0
    self._yanllsama_session_pages = 0
    self._yanllsama_session_time = 0
    if Theme.isSessionSummaryEnabled() and sess_pages >= 1 and sess_time >= 10 then
        self:showSessionSummaryModal(sess_pages, sess_time, sess_book_title, sess_cur_phys, sess_phys_pages)
    end
    -- Clear Ninja Engine v4 caches (reloaded on next book open)
    self._yanllsama_phys_label_prev = nil
    self._yanllsama_screen_last_ts = nil
    self._yanllsama_phys_curr_acc_dur = nil
    self._yanllsama_flush_scheduled = nil
    self._yanllsama_is_pdf = nil
    self._yanllsama_paused_stat_key = nil
    self._yanllsama_pause_reasons = nil
    _G.yanllsama_current_physical_pages = nil
    if self.ui then
        if self.ui._yanllsama_dynamic_recalc_task then
            UIManager:unschedule(self.ui._yanllsama_dynamic_recalc_task)
            self.ui._yanllsama_dynamic_recalc_task = nil
        end
        if self.ui._yanllsama_onboarding_task then
            UIManager:unschedule(self.ui._yanllsama_onboarding_task)
            self.ui._yanllsama_onboarding_task = nil
        end
        self.ui._yanllsama_ready = nil
        self.ui._yanllsama_screens_before_config = nil
        self.ui._yanllsama_font_changed_pending = nil
        self.ui._yanllsama_recalc_reason = nil
        self.ui._yanllsama_recalc_in_progress = nil
        self.ui._yanllsama_wizard_waiting_font = nil
        self.ui._yanllsama_onboarding_shown = nil
        self.ui._yanllsama_last_screen_w = nil
        self.ui._yanllsama_last_screen_h = nil
        self.ui._yanllsama_nav_return_page = nil
        self.ui._yanllsama_nav_chapter_mode = nil
    end
end

function ReaderStatistics:onSuspend()
    self:insertDB()
    self:onReadingPaused("suspend")
end

function ReaderStatistics:onResume()
    self.start_current_period = os.time()
    self:onReadingResumed("suspend")
end

function ReaderStatistics:onReadingPaused(reason)
    if not self:isEnabledAndNotFrozen() then
        return
    end
    local pause_key = (type(reason) == "string" and reason ~= "") and reason or "external"
    if not self._yanllsama_pause_reasons then
        self._yanllsama_pause_reasons = {}
    end
    self._yanllsama_pause_reasons[pause_key] = true
    if not self._reading_paused_ts then
        self._reading_paused_ts = os.time()
        self._yanllsama_paused_stat_key = resolveStatPageKey(self)
    end
end

function ReaderStatistics:onReadingResumed(reason)
    local pause_key = (type(reason) == "string" and reason ~= "") and reason or "external"
    if self._yanllsama_pause_reasons then
        self._yanllsama_pause_reasons[pause_key] = nil
        if next(self._yanllsama_pause_reasons) ~= nil then
            -- Another pause source (e.g. menu still open after device wake) is still active
            return
        end
    end
    if self:isEnabledAndNotFrozen() then
        if self._reading_paused_ts then
            -- Just add the pause duration to the current page start_time
            local pause_duration = os.time() - self._reading_paused_ts
            if pause_duration < 0 then pause_duration = 0 end
            local _pause_stat_key = self._yanllsama_paused_stat_key or resolveStatPageKey(self)
            local page_data = self.page_stat and self.page_stat[_pause_stat_key]
            local data_tuple = page_data and page_data[#page_data]
            if data_tuple then
                data_tuple[1] = data_tuple[1] + pause_duration
            end
            -- Shift screen timer by pause duration (prevents ghost blocks)
            if self._yanllsama_screen_last_ts then
                self._yanllsama_screen_last_ts = self._yanllsama_screen_last_ts + pause_duration
            end
            local pending_page = self._reading_paused_curr_page
            self._reading_paused_ts = nil
            self._reading_paused_curr_page = nil
            self._yanllsama_paused_stat_key = nil
            if pending_page and pending_page ~= self.curr_page then
                self:onPageUpdate(pending_page)
            end
            return
        end
    end
    self._reading_paused_ts = nil
    self._reading_paused_curr_page = nil
    self._yanllsama_paused_stat_key = nil
end

function ReaderStatistics:getCurrentBookReadPages()
    if not self:isEnabled() then return end
    self:insertDB()
    local sql_stmt = [[
        SELECT
          page,
          min(sum(duration), ?) AS durations,
          max(start_time) AS last_time
        FROM page_stat
        WHERE id_book = ?
        GROUP BY page
        ORDER BY page;
    ]]
    local effective_max_sec = getEffectiveMaxSec(self)
    local ok_db, res, nb = withDb(self, function(conn)
        local stmt = conn:prepare(sql_stmt)
        local r, n = stmt:reset():bind(effective_max_sec, self.id_curr_book):resultset("i")
        stmt:close()
        return r, n
    end)
    if not ok_db or not res or not nb then return {} end

    local phys_limit = getActivePhysicalPages(self.ui and self.ui.doc_settings)
    local read_pages = {}
    local max_duration = 0
    local now_ts = os.time()
    for i=1, nb do
        local page, duration, last_time = res[1][i], res[2][i], res[3][i]
        page = tonumber(page)
        duration = tonumber(duration) or 0
        if page and (not phys_limit or (page >= 1 and page <= phys_limit)) then
            local delay = now_ts - (tonumber(last_time) or now_ts)
            read_pages[page] = {duration, delay}
            if duration > max_duration then
                max_duration = duration
            end
        end
    end
    if max_duration > 0 then
        for page, info in pairs(read_pages) do
            -- Make the value a duration ratio (vs capped or max duration)
            read_pages[page][1] = info[1] / max_duration
        end
    end

    return read_pages
end

-- Accurate footer time-to-read (converts screen pages from ReaderFooter to physical pages)
function ReaderStatistics:getTimeForPages(pages)
    if self.settings.is_enabled and self.avg_time and self.avg_time == self.avg_time then
        local effective_pages = pages or 0
        local phys_pages = self.ui and getActivePhysicalPages(self.ui.doc_settings)
        if phys_pages and not isFixedLayoutDocument(self.document) then
            local total_screens = self.document and self.document.getPageCount and self.document:getPageCount()
            local ratio = (total_screens and total_screens > 0) and (total_screens / phys_pages)
                or (self.ui.doc_settings and self.ui.doc_settings:readSetting("yanllsama_screen_ratio"))
                or 1.0
            if ratio and ratio > 0 then
                effective_pages = effective_pages / ratio
            end
        end
        local g_settings = _G.G_reader_settings
        local duration_format = (g_settings and g_settings:readSetting("duration_format", "classic")) or "classic"
        return datetime.secondsToClockDuration(duration_format, effective_pages * self.avg_time, true)
    end
end

-- Reconnect toggle statistics switch
function ReaderStatistics:onToggleStatistics(enable)
    if enable ~= nil and enable == self.settings.is_enabled then return end
    
    self.settings.is_enabled = enable == nil and not self.settings.is_enabled or enable
    local g_settings = _G.G_reader_settings
    if g_settings then
        g_settings:saveSetting("statistics", self.settings)
    end
    
    if self.settings.is_enabled then
        if self.document then
            self:initData()
        end
        UIManager:show(InfoMessage:new{
            text = L("Reading statistics enabled."),
            timeout = 2,
        })
    else
        UIManager:show(InfoMessage:new{
            text = L("Reading statistics disabled."),
            timeout = 2,
        })
    end
    
    if self.ui.menu then
        self.ui.menu:updateConfig("statistics")
    end
end


    -- Attach modern modal cards (Status Summary, Session Summary & iOS Advanced Settings) from modules/ui_modals.lua
    UiModals.attach(ReaderStatistics, {
        Theme = Theme,
        L = L,
        isFixedLayoutDocument = isFixedLayoutDocument,
        getActivePhysicalPages = getActivePhysicalPages,
        getPagemapPhysicalPage = getPagemapPhysicalPage,
        creToPhysRatio = creToPhysRatio,
        isFontLocked = isFontLocked,
        isFullLayoutLocked = isFullLayoutLocked,
        getActivePageOffset = getActivePageOffset,
        getBookMapPageConverters = getBookMapPageConverters,
        reopenPpsBottomTab = reopenPpsBottomTab,
        armReturnToPpsTab = armReturnToPpsTab,
    })

    -- Attach illustrated modern onboarding wizard & online page fetcher from modules/onboarding.lua
    Onboarding.attach(ReaderStatistics, {
        Theme = Theme,
        L = L,
        getCurrentReaderUI = getCurrentReaderUI,
        isFixedLayoutDocument = isFixedLayoutDocument,
        getEmbeddedPageMapCount = getEmbeddedPageMapCount,
        lookupBookInCatalog = lookupBookInCatalog,
        detectMetadataPageCount = detectMetadataPageCount,
        runFullLayoutRefreshAndThen = runFullLayoutRefreshAndThen,
    })

    -- ---- addToMainMenu Hook ----
    if not ReaderStatistics._yanllsama_orig_addToMainMenu then
        ReaderStatistics._yanllsama_orig_addToMainMenu = ReaderStatistics.addToMainMenu
        ReaderStatistics.addToMainMenu = function(self, menu_items)
            self:_yanllsama_orig_addToMainMenu(menu_items)
            if menu_items and menu_items.statistics and menu_items.statistics.sub_item_table then
                local advanced_settings_items = {
                    {
                        text = L("Full Layout Lock (Margins & Line Spacing)"),
                        checked_func = function()
                            return Theme.isFullLayoutLockEnabled()
                        end,
                        callback = function()
                            Theme.saveGlobalSetting("yanllsama_pps_full_layout_lock", not Theme.isFullLayoutLockEnabled())
                        end,
                    },
                    {
                        text = L("Page Edge Marker (Overlap Indicator)"),
                        checked_func = function()
                            return Theme.isOverlapMarkerEnabled()
                        end,
                        callback = function()
                            self:applyOverlapMarkerPreference(not Theme.isOverlapMarkerEnabled())
                        end,
                        separator = true,
                    },
                    {
                        text = L("Setup Wizard on New Books"),
                        checked_func = function()
                            return Theme.isWizardEnabled()
                        end,
                        callback = function()
                            Theme.saveGlobalSetting("yanllsama_pps_wizard_enabled", not Theme.isWizardEnabled())
                        end,
                    },
                    {
                        text_func = function()
                            local ms = Theme.getWizardMinScreens()
                            if ms <= 0 then
                                return L("Skip Short Books Under (Off)")
                            end
                            return string.format(L("Skip Short Books Under (%d screens)"), ms)
                        end,
                        enabled_func = function()
                            return Theme.isWizardEnabled()
                        end,
                        callback = function()
                            self:promptSetWizardMinScreens()
                        end,
                    },
                    {
                        text = L("Shared Book Page Memory"),
                        checked_func = function()
                            return Theme.isCatalogEnabled()
                        end,
                        callback = function()
                            Theme.saveGlobalSetting("yanllsama_pps_catalog_enabled", not Theme.isCatalogEnabled())
                        end,
                        separator = true,
                    },
                    {
                        text = L("Enable Calibration / Page Offset"),
                        checked_func = function()
                            return Theme.isCalibrationEnabled()
                        end,
                        callback = function()
                            Theme.saveGlobalSetting("yanllsama_pps_enable_calibration", not Theme.isCalibrationEnabled())
                            if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
                            UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
                        end,
                        separator = true,
                    },
                    {
                        text = L("Daily Physical Page Goal"),
                        checked_func = function()
                            return Theme.isDailyGoalEnabled()
                        end,
                        callback = function()
                            Theme.saveGlobalSetting("yanllsama_pps_daily_goal_enabled", not Theme.isDailyGoalEnabled())
                        end,
                    },
                    {
                        text_func = function()
                            return string.format(L("Daily Goal Target (%d pages)"), Theme.getDailyGoalPages())
                        end,
                        enabled_func = function()
                            return Theme.isDailyGoalEnabled()
                        end,
                        callback = function()
                            self:promptSetDailyGoalPages()
                        end,
                        separator = true,
                    },
                    {
                        text = L("Smart Idle Screen Filter"),
                        checked_func = function()
                            return Theme.isIdleScreenFilterEnabled()
                        end,
                        callback = function()
                            Theme.saveGlobalSetting("yanllsama_pps_idle_screen_filter", not Theme.isIdleScreenFilterEnabled())
                        end,
                    },
                    {
                        text = L("End-of-Session Summary Card"),
                        checked_func = function()
                            return Theme.isSessionSummaryEnabled()
                        end,
                        callback = function()
                            Theme.saveGlobalSetting("yanllsama_pps_session_summary_enabled", not Theme.isSessionSummaryEnabled())
                        end,
                        separator = true,
                    },
                    {
                        text = L("Modern Bottom Menu Style"),
                        checked_func = function()
                            return Theme.isModernBottomTabsEnabled()
                        end,
                        callback = function()
                            Theme.saveGlobalSetting("yanllsama_pps_modern_bottom_tabs", not Theme.isModernBottomTabsEnabled())
                        end,
                    },
                    {
                        text = L("Soft Color Accents (Color Screens)"),
                        checked_func = function()
                            return Theme.isSoftColorThemeEnabled()
                        end,
                        callback = function()
                            Theme.saveGlobalSetting("yanllsama_pps_soft_color_theme", not Theme.isSoftColorThemeEnabled())
                        end,
                    },
                }

                local sync_sub_items
                if self.document and self.ui and self.ui.doc_settings then
                    sync_sub_items = {
                        {
                            text = L("Active (On / Off)"),
                            checked_func = function()
                                local state = self.ui.doc_settings:readSetting("yanllsama_sync_enabled")
                                if state == nil then return true else return state end
                            end,
                            callback = function()
                                self:setPhysicalSyncActive(nil)
                            end,
                        },
                        {
                            text = L("🔒 Lock Font Size"),
                            checked_func = function()
                                return isFontLocked(self.ui)
                            end,
                            callback = function()
                                self:setFontLockState(nil)
                            end,
                            separator = true,
                        },
                        {
                            text = L("Enter Page Count"),
                            callback = function()
                                self:promptEnterPhysicalPages(false)
                            end,
                        },
                        {
                            text = L("Go to Physical Page"),
                            enabled_func = function()
                                return getActivePhysicalPages(self.ui and self.ui.doc_settings) ~= nil
                            end,
                            callback = function()
                                self:promptGoToPhysicalPage()
                            end,
                        },
                        {
                            text = L("Status Summary"),
                            callback = function()
                                self:showStatusSummary()
                            end,
                        },
                        {
                            text = L("Chapter Lengths (Physical Pages)"),
                            enabled_func = function()
                                return getActivePhysicalPages(self.ui and self.ui.doc_settings) ~= nil
                            end,
                            callback = function()
                                self:showChapterLengths()
                            end,
                        },
                        {
                            text_func = function()
                                local d = self.ui and self.ui.doc_settings and tonumber(self.ui.doc_settings:readSetting("yanllsama_book_goal_days"))
                                if d and d > 0 then
                                    return string.format(L("Book Finish Goal (%d days)"), d)
                                end
                                return L("Book Finish Goal")
                            end,
                            enabled_func = function()
                                return getActivePhysicalPages(self.ui and self.ui.doc_settings) ~= nil
                            end,
                            callback = function()
                                self:promptSetBookFinishGoal()
                            end,
                            separator = true,
                        },
                        {
                            text_func = function()
                                local off = getActivePageOffset(self.ui and self.ui.doc_settings)
                                if off ~= 0 then
                                    return string.format(L("Calibration / Offset (%+d)"), off)
                                end
                                return L("Calibration / Offset")
                            end,
                            enabled_func = function()
                                return Theme.isCalibrationEnabled() and getActivePhysicalPages(self.ui and self.ui.doc_settings) ~= nil
                            end,
                            sub_item_table = {
                                {
                                    text = L("Calibrate to Current Print Page"),
                                    callback = function()
                                        self:promptCalibrateCurrentPage()
                                    end,
                                },
                                {
                                    text = L("Manual Page Offset (+/-)"),
                                    callback = function()
                                        self:promptManualPageOffset()
                                    end,
                                },
                                {
                                    text = L("Reset Offset (0)"),
                                    callback = function()
                                        self:resetPageOffset()
                                    end,
                                },
                            },
                        },
                        {
                            text = L("Advanced Settings"),
                            callback = function()
                                self:showAdvancedSettingsDialog(1)
                            end,
                            separator = true,
                        },
                        {
                            text = L("Reset Settings"),
                            callback = function()
                                self:promptResetPhysicalSettings()
                            end,
                        },
                    }
                else
                    sync_sub_items = {
                        {
                            text = L("⚠️ Only available while reading a book."),
                            callback = function() end,
                            separator = true,
                        },
                        {
                            text = L("Advanced Settings"),
                            callback = function()
                                self:showAdvancedSettingsDialog(1)
                            end,
                        },
                    }
                end

                local sync_menu_item = {
                    text = L("⚙️ Physical Page Sync"),
                    sub_item_table = sync_sub_items,
                    separator = true,
                }

                local already_has_sync = false
                for _, it in ipairs(menu_items.statistics.sub_item_table) do
                    if it._is_yanllsama_sync then
                        already_has_sync = true
                        break
                    end
                end
                if not already_has_sync then
                    sync_menu_item._is_yanllsama_sync = true
                    table.insert(menu_items.statistics.sub_item_table, 1, sync_menu_item)
                end
            end
        end
    end
end




-- =============================================================================
-- 4. Activation & Lifecycle Hooks
-- =============================================================================
local function initPatch()
    installFontProtection()
    installTocHooks()
    installBottomMenuTab()
    UiBottom.install({
        Theme = Theme,
        PagePreview = PagePreview,
        L = L,
        Event = Event,
        UIManager = UIManager,
        datetime = datetime,
        logger = logger,
        _ = _,
        getCurrentReaderUI = getCurrentReaderUI,
        isFixedLayoutDocument = isFixedLayoutDocument,
        isFontLocked = isFontLocked,
        getActivePageOffset = getActivePageOffset,
        getPagemapPhysicalPage = getPagemapPhysicalPage,
        creToPhysRatio = creToPhysRatio,
        getBookMapPageConverters = function(...) return getBookMapPageConverters(...) end,
    })
    installConfigCloseHook()
    installTopMenuTimerHook()
    installDispatcherActions()
    local ok_fmp, fmp_err = pcall(ProfilesMod.install, Theme)
    if not ok_fmp then
        _G._yanllsama_fonts_menu_profile_loaded = nil
        logger.warn("PhysicalPageSync: Embedded font/profile module skipped:", fmp_err)
    end
    local ok_lib, lib_err = pcall(LibraryMenu.install, { Theme = Theme, L = L })
    if not ok_lib then
        logger.warn("PhysicalPageSync: Library long-press hook skipped:", lib_err)
    end

    -- 1. Check package.loaded
    local loaded_stats = package.loaded["plugins/statistics.koplugin/main"]
        or package.loaded["statistics.koplugin/main"]
        or package.loaded["plugins/statistics.koplugin"]
    if loaded_stats and type(loaded_stats) == "table" then
        patchReaderStatistics(loaded_stats)
    end

    -- 2. Official userpatch hook (register if available)
    local ok_up, userpatch = pcall(require, "userpatch")
    if ok_up and userpatch and userpatch.registerPatchPluginFunc then
        userpatch.registerPatchPluginFunc("statistics", function(plugin)
            patchReaderStatistics(plugin)
        end)
    end

    -- 3. PluginLoader hook
    local ok_pl, PluginLoader = pcall(require, "pluginloader")
    if ok_pl and PluginLoader then
        if PluginLoader.enabled_plugins then
            for _, p in ipairs(PluginLoader.enabled_plugins) do
                if p.name == "statistics" then
                    patchReaderStatistics(p)
                end
            end
        end

        if not PluginLoader._yanllsama_orig_loadPlugins then
            PluginLoader._yanllsama_orig_loadPlugins = PluginLoader.loadPlugins
            PluginLoader.loadPlugins = function(self_pl, ...)
                local enabled, disabled = self_pl:_yanllsama_orig_loadPlugins(...)
                if enabled then
                    for _, p in ipairs(enabled) do
                        if p.name == "statistics" then
                            patchReaderStatistics(p)
                        end
                    end
                end
                return enabled, disabled
            end
        end

        if not PluginLoader._yanllsama_orig_createPluginInstance then
            PluginLoader._yanllsama_orig_createPluginInstance = PluginLoader.createPluginInstance
            PluginLoader.createPluginInstance = function(self_pl, plugin, attr)
                local ok, inst = self_pl:_yanllsama_orig_createPluginInstance(plugin, attr)
                if ok and plugin and plugin.name == "statistics" and inst then
                    patchReaderStatistics(plugin)
                    patchReaderStatistics(getmetatable(inst) or inst)
                    patchReaderStatistics(inst)
                end
                return ok, inst
            end
        end
    end

    -- 4. ReaderUI hook
    local ok_rui, ReaderUI = pcall(require, "apps/reader/readerui")
    if ok_rui and ReaderUI and not ReaderUI._yanllsama_orig_registerModule then
        ReaderUI._yanllsama_orig_registerModule = ReaderUI.registerModule
        ReaderUI.registerModule = function(self_rui, name, mod)
            if name == "statistics" and mod then
                patchReaderStatistics(getmetatable(mod) or mod)
            end
            return self_rui:_yanllsama_orig_registerModule(name, mod)
        end
    end

    -- 5. Global require hook (self-disables immediately once ReaderStatistics is patched)
    local stats_already_patched = loaded_stats and rawget(loaded_stats, "_ninja_patch_applied")
    if not stats_already_patched then
        local orig_require = _G.require
        local require_wrapper
        require_wrapper = function(modname)
            local loaded = orig_require(modname)
            if (modname == "plugins/statistics.koplugin/main" or modname == "statistics.koplugin/main") and type(loaded) == "table" then
                patchReaderStatistics(loaded)
                if _G.require == require_wrapper then
                    _G.require = orig_require
                end
            end
            return loaded
        end
        _G.require = require_wrapper
    end

    logger.info("PhysicalPageSync: Patch loaded successfully!")
end

initPatch()
