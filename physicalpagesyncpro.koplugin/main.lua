--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — v4.0
    Full-featured KOReader plugin evolved from Physical Page Sync (Ninja Engine v4).

    Architecture:
      - _meta.lua               : Plugin metadata for KOReader Plugin Manager
      - assets/                 : Illustrated welcome banner (welcome_banner.jpg)
      - locale/                 : GNU Gettext .po translations (en, tr, es, fr, de, pt, it, pl, nl)
      - i18n/init.lua           : Pure Lua .po lazy loader (loads only active KOReader language)
      - modules/theme.lua       : Global settings, soft color theme palette, pill/circle painters
      - modules/catalog.lua     : Shared book physical page memory catalog
      - modules/onboarding.lua  : Illustrated modern setup wizard & online page count fetcher
      - modules/ui_bottom.lua   : Modern bottom menu, single-row nav strip, Pause Stats toggle, card-based standard tabs
      - modules/page_preview.lua: Centered 90% live page preview modal with inline scrubber & controls
      - modules/ui_modals.lua   : Centered Status Summary, Modern Session Summary (with Close button) & iOS Advanced Settings
      - modules/profiles.lua    : Embedded modern font strip & 2-3 line visual card reading profiles
      - modules/core_engine.lua : Core physical page sync engine, sleep/menu/manual pause timer, Book Map & stats
--]]--

local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local function getPluginDir()
    local info = debug and debug.getinfo and debug.getinfo(1, "S")
    local src = info and info.source or ""
    if src:sub(1, 1) == "@" then
        local path = src:sub(2)
        return path:match("^(.*)[/\\][^/\\]+$")
    end
    return nil
end

local function loadModuleFile(mod_name, filename)
    local ok_req, res = pcall(require, mod_name)
    if ok_req and res ~= nil then
        return true, res
    end
    local dir = getPluginDir()
    if dir then
        local full_path = dir .. "/" .. filename
        local chunk, load_err = loadfile(full_path)
        if chunk then
            local ok_run, run_res = pcall(chunk)
            if ok_run then
                return true, run_res
            end
            return false, run_res
        end
        return false, load_err
    end
    return false, res
end

local legacy_prompt_shown = false
local pending_disabled_patches = nil

local function L(msgid)
    local tr_fn = _G._yanllsama_pps_translate
    if type(tr_fn) == "function" then
        local translated = tr_fn(msgid)
        if translated then
            return translated
        end
    end
    local ok_gt, gettext = pcall(require, "gettext")
    if ok_gt and gettext then
        return gettext(msgid)
    end
    return msgid
end

local function deactivateLegacyPatches()
    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok_lfs or not lfs then return {} end

    local candidate_dirs = {}
    local seen_dirs = {}
    local function addDir(d)
        if type(d) == "string" and d ~= "" and not seen_dirs[d] then
            seen_dirs[d] = true
            table.insert(candidate_dirs, d)
        end
    end

    local ok_ds, DataStorage = pcall(require, "datastorage")
    if ok_ds and DataStorage and DataStorage.getDataDir then
        local data_dir = DataStorage:getDataDir()
        if data_dir then
            addDir(data_dir .. "/patches")
        end
    end

    local pdir = getPluginDir()
    if pdir then
        local root = pdir:match("^(.*)[/\\]plugins[/\\][^/\\]+$")
        if root and root ~= "" then
            addDir(root .. "/patches")
        end
    end

    local disabled_files = {}
    local seen_files = {}
    for _, dir in ipairs(candidate_dirs) do
        local attr = lfs.attributes(dir)
        if attr and attr.mode == "directory" then
            local ok_iter, iter, state, var = pcall(lfs.dir, dir)
            if ok_iter and iter then
                for entry in iter, state, var do
                    if type(entry) == "string" then
                        local lower = entry:lower()
                        local is_legacy = (
                            lower:match("^2%-physical%-page%-sync.*%.lua$") ~= nil
                            or lower:match("^1%-physical%-page%-sync%-lang.*%.lua$") ~= nil
                        )
                        if is_legacy then
                            local src_path = dir .. "/" .. entry
                            if not seen_files[src_path] then
                                seen_files[src_path] = true
                                local dst_path = src_path .. ".disabled"
                                if lfs.attributes(dst_path) then
                                    pcall(os.remove, dst_path)
                                end
                                local ok_ren, ren_err = os.rename(src_path, dst_path)
                                if ok_ren then
                                    table.insert(disabled_files, entry)
                                    logger.info("PhysicalPageSyncPro: Deactivated legacy user patch:", src_path, "->", dst_path)
                                else
                                    logger.warn("PhysicalPageSyncPro: Failed to deactivate legacy patch:", src_path, ren_err)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return disabled_files
end

local function scheduleLegacyPatchRestartPrompt()
    if legacy_prompt_shown or not pending_disabled_patches or #pending_disabled_patches == 0 then
        return
    end
    legacy_prompt_shown = true
    local files = pending_disabled_patches
    pending_disabled_patches = nil

    local ok_ui, UIManager = pcall(require, "ui/uimanager")
    if not ok_ui or not UIManager then return end

    UIManager:scheduleIn(1.0, function()
        local ok_ma, ModernAlerts = loadModuleFile("modules/modern_alerts", "modules/modern_alerts.lua")
        local ConfirmBox = (ok_ma and ModernAlerts and ModernAlerts.ConfirmBox) or require("ui/widget/confirmbox")
        local file_list = table.concat(files, "\n• ")
        local msg = string.format(
            L("Legacy Physical Page Sync patch detected and automatically deactivated:\n\n• %s\n\nRestart KOReader now to apply Physical Page Sync Pro cleanly?"),
            file_list
        )
        UIManager:show(ConfirmBox:new{
            text = msg,
            ok_text = L("Restart KOReader"),
            cancel_text = L("Later"),
            ok_callback = function()
                if UIManager.restartKOReader then
                    UIManager:restartKOReader()
                end
            end,
        })
    end)
end

local function bootstrapPhysicalPageSyncPro()
    if _G._yanllsama_physicalpagesyncpro_active or _G._yanllsama_pagesyncpro_active then
        return true
    end
    _G._yanllsama_physicalpagesyncpro_active = true
    _G._yanllsama_pagesyncpro_active = true -- backward-compatible guard for older patches

    -- 0. Automatically deactivate any legacy Physical Page Sync user patches in patches/
    local disabled = deactivateLegacyPatches()
    if disabled and #disabled > 0 then
        pending_disabled_patches = disabled
    end

    -- 1. Load modular language pack (lazy-loads only active language from locale/<lang>.po)
    local ok_i18n, err_i18n = loadModuleFile("i18n/init", "i18n/init.lua")
    if not ok_i18n then
        logger.warn("PhysicalPageSyncPro: i18n load warning:", err_i18n)
    end

    -- 2. Load modular core engine (which loads theme, catalog, ui_modals, page_preview, ui_bottom, and profiles)
    local ok_eng, err_eng = loadModuleFile("modules/core_engine", "modules/core_engine.lua")
    if not ok_eng then
        _G._yanllsama_physicalpagesyncpro_active = nil
        _G._yanllsama_pagesyncpro_active = nil
        logger.err("PhysicalPageSyncPro: engine load failed:", err_eng)
        return false
    end

    logger.info("PhysicalPageSyncPro: v4.0 initialized successfully.")
    return true
end

-- Bootstrap immediately on plugin load so hooks attach before ReaderStatistics initializes
bootstrapPhysicalPageSyncPro()

local PhysicalPageSyncPro = WidgetContainer:extend{
    name = "physicalpagesyncpro",
    is_doc_only = false,
}

function PhysicalPageSyncPro:init()
    bootstrapPhysicalPageSyncPro()
    scheduleLegacyPatchRestartPrompt()
end

return PhysicalPageSyncPro
