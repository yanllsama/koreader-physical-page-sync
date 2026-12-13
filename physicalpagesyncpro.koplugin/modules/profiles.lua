--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/profiles.lua
    Embedded Modern Font Strip & Visual Card Reading Layout Profiles.
--]]--

local function installEmbeddedFontsMenuProfile(Theme)
    if _G._yanllsama_fonts_menu_profile_loaded then
        return
    end
    _G._yanllsama_fonts_menu_profile_loaded = true
    -- =============================================================================
    -- 2-fonts-menu-profile.lua
    -- Modern Font Strip + Full Reading Layout Profiles for KOReader Bottom Menu
    -- =============================================================================
    -- Features:
    --   * Modern pill-style Font Selector Strip & high-contrast Profiles Button
    --     inside the bottom menu (Font Size tab, CRE documents only).
    --   * Instant Font List modal (bottom-anchored or floating; long-press font
    --     strip to switch mode).
    --   * One-tap Reading Layout Profiles: save the current book's bottom-menu
    --     layout (font face, optional font size, line spacing, L/R & T/B margins,
    --     word spacing/expansion, contrast, weight, hinting, kerning, embedded
    --     style/fonts, columns) with a single tap and switch anytime.
    --   * Optional "Include font size" checkbox when saving (auto-unchecked if
    --     Physical Page Sync font lock is active on the current book).
    --   * One-tap Undo (restores the exact layout from before the last profile).
    --   * Long-press any saved reading profile to Update, Rename, Inspect, or Delete.
    --   * Long-press the Profiles button to jump straight to "Save Current Layout".
    --   * Full compatibility with existing built-in KOReader profiles (profiles.lua).
    -- =============================================================================

    local CreOptions = require("ui/data/creoptions")
    local ReaderFont = require("apps/reader/modules/readerfont")
    local UIManager = require("ui/uimanager")
    local ConfigDialog = require("ui/widget/configdialog")
    local ButtonDialog = require("ui/widget/buttondialog")
    local Button = require("ui/widget/button")
    local InputDialog = require("ui/widget/inputdialog")
    local ConfirmBox = (_G._yanllsama_pps_alerts and _G._yanllsama_pps_alerts.ConfirmBox) or require("ui/widget/confirmbox")
    local InfoMessage = (_G._yanllsama_pps_alerts and _G._yanllsama_pps_alerts.InfoMessage) or require("ui/widget/infomessage")
    local CheckButton = require("ui/widget/checkbutton")
    local Blitbuffer = require("ffi/blitbuffer")
    local OverlapGroup = require("ui/widget/overlapgroup")
    local TextWidget = require("ui/widget/textwidget")
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local Font = require("ui/font")
    local Utf8Proc = require("ffi/utf8proc")
    local Geom = require("ui/geometry")
    local LeftContainer = require("ui/widget/container/leftcontainer")
    local RightContainer = require("ui/widget/container/rightcontainer")
    local CenterContainer = require("ui/widget/container/centercontainer")
    local InputContainer = require("ui/widget/container/inputcontainer")
    local FrameContainer = require("ui/widget/container/framecontainer")
    local GestureRange = require("ui/gesturerange")
    local HorizontalGroup = require("ui/widget/horizontalgroup")
    local HorizontalSpan = require("ui/widget/horizontalspan")
    local VerticalGroup = require("ui/widget/verticalgroup")
    local VerticalSpan = require("ui/widget/verticalspan")
    local LineWidget = require("ui/widget/linewidget")
    local ImageWidget = require("ui/widget/imagewidget")
    local RenderImage = require("ui/renderimage")
    local Device = require("device")
    local Screen = Device.screen
    local BottomContainer = require("ui/widget/container/bottomcontainer")
    local ScrollableContainer = require("ui/widget/container/scrollablecontainer")
    local Size = require("ui/size")
    local logger = require("logger")
    local gettext = require("gettext")
    local _ = gettext
    local DataStorage = require("datastorage")
    local LuaSettings = require("luasettings")
    local Dispatcher = require("dispatcher")
    local Event = require("ui/event")
    local Notification = require("ui/widget/notification")
    local ffiUtil = require("ffi/util")

    -- ─── Constants & State ───────────────────────────────────────────────────────

    local SHORTCUT_NAME = "font_face_shortcut"
    local SHORTCUT_PREVIEW_SIZE = 20
    local MODE_SETTING = "fonts_menu_mode"
    local MODE_BOTTOM = "bottom"
    local MODE_FLOATING = "floating"
    local MODE_CHECKMARK = "  ✓"
    local CHEVRON_DOWN = "▾"

    local PROFILES_FILE = DataStorage:getSettingsDir() .. "/reading_layout_profiles.lua"
    local KOREADER_PROFILES_FILE = DataStorage:getSettingsDir() .. "/profiles.lua"

    -- Gamma table from creoptions.lua (0-indexed in crengine, +1 for Lua)
    local GAMMA_TABLE = {
        0.3, 0.35, 0.4, 0.45, 0.5, 0.55, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 0.9,
        0.95, 0.98, 1, 1.02, 1.05, 1.1, 1.15, 1.2, 1.25, 1.3, 1.35, 1.4, 1.45,
        1.5, 1.6, 1.7, 1.8, 1.9, 2, 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 2.8, 2.9,
        3, 3.5, 4, 4.5, 5, 5.5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
    }

    local shortcut_option = nil
    local active_font_dialog = nil
    local active_mode_dialog = nil
    local active_profiles_dialog = nil
    local active_profile_name = nil
    local last_undo_snapshot = nil

    -- Forward declarations
    local showModeChooser
    local showProfilesList
    local promptSaveCurrentProfile

    -- ─── Localization (Turkish, Italian, English fallback) ───────────────────────

    local STRINGS = {
        tr = {
            profiles = "Profiller",
            font_prefix = "Font",
            mode_floating = "Yüzen pencere",
            mode_bottom = "Alt pencere",
            save_current = "+ Şu Anki Düzeni Kaydet",
            undo_btn = "Geri Al",
            save_title = "Okuma Profili Kaydet",
            save_hint = "Profil adı (ör. Roman, Gece, Sıkı)",
            include_font_size = "Yazı boyutunu (puntoyu) da kaydet",
            save_ok = "Kaydet",
            cancel = "İptal",
            overwrite_confirm = "'%s' adında bir profil zaten var. Üzerine yazılsın mı?",
            overwrite = "Üzerine Yaz",
            empty_name = "Lütfen bir profil adı girin.",
            profile_saved = "Profil kaydedildi: %s",
            profile_applied = "Profil uygulandı: %s",
            profile_updated = "Profil güncellendi: %s",
            profile_renamed = "Profil adı değiştirildi: %s",
            profile_deleted = "Profil silindi: %s",
            undo_done = "Önceki okuma düzenine dönüldü.",
            undo_empty = "Geri alınacak önceki düzen yok.",
            no_profiles = "Henüz kayıtlı profil yok.\n'+ Şu Anki Düzeni Kaydet' ile ilk profilini oluşturabilirsin.",
            manage_title = "Profil: %s",
            act_update = "Şu anki ayarlarla güncelle",
            act_rename = "Yeniden adlandır",
            act_details = "Ayar detaylarını gör",
            act_delete = "Profili sil",
            rename_title = "Profili Yeniden Adlandır",
            delete_confirm = "'%s' profili silinsin mi?",
            delete = "Sil",
            koreader_tag = "[KOReader] ",
            summary_no_size = "punto hariç",
            details_title = "Profil Detayları: %s",
            d_font = "Yazı Tipi",
            d_size = "Yazı Boyutu",
            d_size_skipped = "Değiştirilmez (punto hariç)",
            d_line = "Satır Aralığı",
            d_hmargins = "Sağ/Sol Kenar",
            d_tmargins = "Üst/Alt Kenar",
            d_wordsp = "Sözcük Aralığı",
            d_wordexp = "Sözcük Genişletme",
            d_contrast = "Karşıtlık",
            d_weight = "Yazı Kalınlığı",
            d_hinting = "Netleştirme",
            d_kerning = "Harf Aralığı",
            d_emb_css = "Gömülü Biçem",
            d_emb_fonts = "Gömülü Fontlar",
            d_columns = "Sütun",
            on = "Açık",
            off = "Kapalı",
        },
        it = {
            profiles = "Profili",
            font_prefix = "Carattere",
            mode_floating = "Finestra libera",
            mode_bottom = "Finestra in basso",
            save_current = "+ Salva layout attuale",
            undo_btn = "Annulla",
            save_title = "Salva profilo di lettura",
            save_hint = "Nome profilo (es. Romanzo, Notte)",
            include_font_size = "Includi dimensione carattere",
            save_ok = "Salva",
            cancel = "Annulla",
            overwrite_confirm = "Il profilo '%s' esiste già. Sovrascrivere?",
            overwrite = "Sovrascrivi",
            empty_name = "Inserisci un nome per il profilo.",
            profile_saved = "Profilo salvato: %s",
            profile_applied = "Profilo applicato: %s",
            profile_updated = "Profilo aggiornato: %s",
            profile_renamed = "Profilo rinominato: %s",
            profile_deleted = "Profilo eliminato: %s",
            undo_done = "Ripristinato il layout precedente.",
            undo_empty = "Nessun layout precedente da ripristinare.",
            no_profiles = "Nessun profilo salvato.\nUsa '+ Salva layout attuale' per crearne uno.",
            manage_title = "Profilo: %s",
            act_update = "Aggiorna con impostazioni attuali",
            act_rename = "Rinomina",
            act_details = "Mostra dettagli",
            act_delete = "Elimina profilo",
            rename_title = "Rinomina profilo",
            delete_confirm = "Eliminare il profilo '%s'?",
            delete = "Elimina",
            koreader_tag = "[KOReader] ",
            summary_no_size = "no dim.",
            details_title = "Dettagli profilo: %s",
            d_font = "Carattere",
            d_size = "Dimensione",
            d_size_skipped = "Non modificata",
            d_line = "Interlinea",
            d_hmargins = "Margini Sx/Dx",
            d_tmargins = "Margini Sup/Inf",
            d_wordsp = "Spaziatura parole",
            d_wordexp = "Espansione parole",
            d_contrast = "Contrasto",
            d_weight = "Spessore",
            d_hinting = "Hinting",
            d_kerning = "Kerning",
            d_emb_css = "Stile incorporato",
            d_emb_fonts = "Font incorporati",
            d_columns = "Colonne",
            on = "Attivo",
            off = "Disattivo",
        },
        en = {
            profiles = "Profiles",
            font_prefix = "Font",
            mode_floating = "Floating window",
            mode_bottom = "Bottom window",
            save_current = "+ Save Current Layout",
            undo_btn = "Undo",
            save_title = "Save Reading Profile",
            save_hint = "Profile name (e.g. Novel, Night, Compact)",
            include_font_size = "Include font size",
            save_ok = "Save",
            cancel = "Cancel",
            overwrite_confirm = "Profile '%s' already exists. Overwrite it?",
            overwrite = "Overwrite",
            empty_name = "Please enter a profile name.",
            profile_saved = "Profile saved: %s",
            profile_applied = "Profile applied: %s",
            profile_updated = "Profile updated: %s",
            profile_renamed = "Profile renamed: %s",
            profile_deleted = "Profile deleted: %s",
            undo_done = "Previous reading layout restored.",
            undo_empty = "No previous layout to restore.",
            no_profiles = "No saved profiles yet.\nTap '+ Save Current Layout' to create your first profile.",
            manage_title = "Profile: %s",
            act_update = "Update with current settings",
            act_rename = "Rename",
            act_details = "View details",
            act_delete = "Delete profile",
            rename_title = "Rename Profile",
            delete_confirm = "Delete profile '%s'?",
            delete = "Delete",
            koreader_tag = "[KOReader] ",
            summary_no_size = "keep size",
            details_title = "Profile Details: %s",
            d_font = "Font",
            d_size = "Font Size",
            d_size_skipped = "Unchanged (keep size)",
            d_line = "Line Spacing",
            d_hmargins = "L/R Margins",
            d_tmargins = "Top/Bottom Margins",
            d_wordsp = "Word Spacing",
            d_wordexp = "Word Expansion",
            d_contrast = "Contrast",
            d_weight = "Font Weight",
            d_hinting = "Hinting",
            d_kerning = "Kerning",
            d_emb_css = "Embedded Style",
            d_emb_fonts = "Embedded Fonts",
            d_columns = "Columns",
            on = "On",
            off = "Off",
        },
    }

    local function currentLangCode()
        local lang = gettext.current_lang
        if type(lang) ~= "string" or lang == "" or lang == "C" then
            lang = G_reader_settings and G_reader_settings:readSetting("language")
        end
        if type(lang) == "string" then
            local code = lang:match("^([a-zA-Z]+)")
            if code then
                return code:lower()
            end
        end
        return "en"
    end

    local function L(key)
        local lang = currentLangCode()
        local tbl = STRINGS[lang] or STRINGS.en
        return tbl[key] or STRINGS.en[key] or key
    end

    local function trimString(s)
        if type(s) ~= "string" then return "" end
        return (s:gsub("^%s+", ""):gsub("%s+$", ""))
    end

    local function deepCopy(val)
        if type(val) ~= "table" then
            return val
        end
        local copy = {}
        for k, v in pairs(val) do
            copy[k] = deepCopy(v)
        end
        return copy
    end

    -- ─── 0. Font List Display Mode (Persistent) ──────────────────────────────────

    local function getFontMenuMode()
        local mode = G_reader_settings and G_reader_settings:readSetting(MODE_SETTING)
        if mode == MODE_FLOATING or mode == MODE_BOTTOM then
            return mode
        end
        return MODE_BOTTOM
    end

    local function setFontMenuMode(mode)
        if not G_reader_settings then return end
        G_reader_settings:saveSetting(MODE_SETTING, mode)
        G_reader_settings:flush()
    end

    local function modeLabel(mode)
        return mode == MODE_FLOATING and L("mode_floating") or L("mode_bottom")
    end

    -- ─── 1. Reading Layout Profiles Storage & Capture/Apply Engine ───────────────

    local function openReadingProfiles()
        return LuaSettings:open(PROFILES_FILE)
    end

    local function loadReadingProfilesMap()
        local settings = openReadingProfiles()
        local profiles = settings:readSetting("profiles")
        if type(profiles) ~= "table" then
            profiles = {}
        end
        return settings, profiles
    end

    local function isPhysicalPageFontLocked(ui)
        if not ui or not ui.doc_settings then return false end
        return ui.doc_settings:readSetting("yanllsama_font_locked") == true
    end

    local function captureCurrentLayout(reader_font, include_font_size)
        local ui = reader_font and reader_font.ui
        local doc = ui and ui.document
        local cfg = doc and doc.configurable
        if not cfg then return nil end

        local snap = {
            include_font_size = include_font_size and true or false,
            font_face = reader_font.font_face or (doc.getFontFace and doc:getFontFace()) or nil,
            line_spacing = cfg.line_spacing,
            h_page_margins = deepCopy(cfg.h_page_margins),
            sync_t_b_page_margins = cfg.sync_t_b_page_margins,
            t_page_margin = cfg.t_page_margin,
            b_page_margin = cfg.b_page_margin,
            word_spacing = deepCopy(cfg.word_spacing),
            word_expansion = cfg.word_expansion,
            font_gamma = cfg.font_gamma,
            font_base_weight = cfg.font_base_weight,
            font_hinting = cfg.font_hinting,
            font_kerning = cfg.font_kerning,
            embedded_css = cfg.embedded_css,
            embedded_fonts = cfg.embedded_fonts,
            visible_pages = cfg.visible_pages,
        }
        if include_font_size then
            snap.font_size = cfg.font_size
        end
        return snap
    end

    local function gammaIndexToLabel(idx)
        if type(idx) ~= "number" then return nil end
        local v = GAMMA_TABLE[idx + 1]
        if v then
            return tostring(v)
        end
        return tostring(idx)
    end

    local function formatMarginsPair(m)
        if type(m) == "table" then
            local a = m[1] or 0
            local b = m[2] or a
            if a == b then
                return tostring(a)
            end
            return tostring(a) .. "/" .. tostring(b)
        elseif type(m) == "number" then
            return tostring(m)
        end
        return "-"
    end

    local function buildProfileSummary(profile)
        if type(profile) ~= "table" then return "" end
        local parts = {}
        if profile.font_face and profile.font_face ~= "" then
            table.insert(parts, profile.font_face)
        end
        if profile.include_font_size and profile.font_size then
            table.insert(parts, tostring(profile.font_size) .. "pt")
        elseif profile.include_font_size == false then
            table.insert(parts, L("summary_no_size"))
        end
        if profile.line_spacing then
            table.insert(parts, "%" .. tostring(profile.line_spacing))
        end
        if profile.h_page_margins then
            table.insert(parts, "K:" .. formatMarginsPair(profile.h_page_margins))
        end
        if profile.font_gamma then
            local g = gammaIndexToLabel(profile.font_gamma)
            if g then
                table.insert(parts, "G:" .. g)
            end
        end
        return table.concat(parts, " · ")
    end

    local function buildProfileDetailsText(name, profile)
        local lines = {}
        local function add(label, val)
            if val ~= nil and val ~= "" then
                table.insert(lines, label .. ": " .. tostring(val))
            end
        end
        add(L("d_font"), profile.font_face or "-")
        if profile.include_font_size and profile.font_size then
            add(L("d_size"), tostring(profile.font_size) .. " pt")
        else
            add(L("d_size"), L("d_size_skipped"))
        end
        if profile.line_spacing then
            add(L("d_line"), "%" .. tostring(profile.line_spacing))
        end
        if profile.h_page_margins then
            add(L("d_hmargins"), formatMarginsPair(profile.h_page_margins))
        end
        if profile.t_page_margin ~= nil or profile.b_page_margin ~= nil then
            add(L("d_tmargins"), tostring(profile.t_page_margin or "-") .. " / " .. tostring(profile.b_page_margin or "-"))
        end
        if profile.word_spacing then
            add(L("d_wordsp"), formatMarginsPair(profile.word_spacing))
        end
        if profile.word_expansion ~= nil then
            add(L("d_wordexp"), tostring(profile.word_expansion))
        end
        if profile.font_gamma ~= nil then
            add(L("d_contrast"), gammaIndexToLabel(profile.font_gamma) or tostring(profile.font_gamma))
        end
        if profile.font_base_weight ~= nil then
            add(L("d_weight"), tostring(profile.font_base_weight))
        end
        if profile.font_hinting ~= nil then
            add(L("d_hinting"), tostring(profile.font_hinting))
        end
        if profile.font_kerning ~= nil then
            add(L("d_kerning"), tostring(profile.font_kerning))
        end
        if profile.embedded_css ~= nil then
            add(L("d_emb_css"), profile.embedded_css == 1 and L("on") or L("off"))
        end
        if profile.embedded_fonts ~= nil then
            add(L("d_emb_fonts"), profile.embedded_fonts == 1 and L("on") or L("off"))
        end
        if profile.visible_pages ~= nil then
            add(L("d_columns"), tostring(profile.visible_pages))
        end
        return string.format(L("details_title"), name) .. "\n\n" .. table.concat(lines, "\n")
    end

    local function refreshShortcutFontRow(reader_font)
        local reader_config = reader_font and reader_font.ui and reader_font.ui.config
        local config_dialog = reader_config and reader_config.config_dialog
        if not config_dialog or not config_dialog.dialog_frame then return end
        if not UIManager:isSubwidgetShown(config_dialog) then return end
        config_dialog:update()
        UIManager:setDirty(config_dialog, function()
            return "ui", config_dialog.dialog_frame.dimen
        end)
    end

    -- Apply a reading layout profile in a single BatchedUpdate pass so crengine
    -- only re-renders once and Physical Page Sync does not trigger per-setting stalls.
    local function applyReadingProfile(profile, reader_font, save_undo)
        local ui = reader_font and reader_font.ui
        local doc = ui and ui.document
        local cfg = doc and doc.configurable
        if not ui or not doc or not cfg or type(profile) ~= "table" then
            return false
        end

        if save_undo then
            -- Capture full snapshot (including font_size only if profile will change font_size)
            last_undo_snapshot = captureCurrentLayout(reader_font, profile.include_font_size == true)
        end

        local function applyOption(opt_name, opt_val, event_name, event_arg)
            if opt_val == nil then return end
            local val_copy = deepCopy(opt_val)
            ui:handleEvent(Event:new("ConfigChange", opt_name, val_copy))
            if event_name then
                local arg = event_arg
                if arg == nil then arg = val_copy end
                ui:handleEvent(Event:new(event_name, arg))
            end
        end

        local was_always_active = ui.is_always_active
        local prev_bypass = ui._yanllsama_profile_bypass_lock
        ui.is_always_active = true
        ui._yanllsama_profile_bypass_lock = true
        ui:handleEvent(Event:new("BatchedUpdate"))
        UIManager:broadcastEvent(Event:new("BatchedUpdate"))

        local ok, err = pcall(function()
            -- 1. Embedded style & fonts first (so font_face takes effect cleanly)
            if profile.embedded_css ~= nil then
                applyOption("embedded_css", profile.embedded_css,
                    "ToggleEmbeddedStyleSheet", profile.embedded_css == 1)
            end
            if profile.embedded_fonts ~= nil then
                applyOption("embedded_fonts", profile.embedded_fonts,
                    "ToggleEmbeddedFonts", profile.embedded_fonts == 1)
            end

            -- 2. Font face
            if profile.font_face and profile.font_face ~= "" then
                ui:handleEvent(Event:new("SetFont", profile.font_face))
            end

            -- 3. Font size (only if included in profile)
            if profile.include_font_size and profile.font_size ~= nil then
                applyOption("font_size", profile.font_size, "SetFontSize", profile.font_size)
            end

            -- 4. Line spacing & word spacing / expansion
            if profile.line_spacing ~= nil then
                applyOption("line_spacing", profile.line_spacing, "SetLineSpace", profile.line_spacing)
            end
            if profile.word_spacing ~= nil then
                applyOption("word_spacing", profile.word_spacing, "SetWordSpacing", deepCopy(profile.word_spacing))
            end
            if profile.word_expansion ~= nil then
                applyOption("word_expansion", profile.word_expansion, "SetWordExpansion", profile.word_expansion)
            end

            -- 5. Margins (sync flag first, then L/R and T/B)
            if profile.sync_t_b_page_margins ~= nil then
                applyOption("sync_t_b_page_margins", profile.sync_t_b_page_margins,
                    "SyncPageTopBottomMargins", profile.sync_t_b_page_margins == 1)
            end
            if profile.h_page_margins ~= nil then
                applyOption("h_page_margins", profile.h_page_margins,
                    "SetPageHorizMargins", deepCopy(profile.h_page_margins))
            end
            if profile.t_page_margin ~= nil and profile.b_page_margin ~= nil then
                ui:handleEvent(Event:new("ConfigChange", "t_page_margin", profile.t_page_margin))
                ui:handleEvent(Event:new("ConfigChange", "b_page_margin", profile.b_page_margin))
                ui:handleEvent(Event:new("SetPageTopAndBottomMargin", { profile.t_page_margin, profile.b_page_margin }))
            else
                if profile.t_page_margin ~= nil then
                    applyOption("t_page_margin", profile.t_page_margin, "SetPageTopMargin", profile.t_page_margin)
                end
                if profile.b_page_margin ~= nil then
                    applyOption("b_page_margin", profile.b_page_margin, "SetPageBottomMargin", profile.b_page_margin)
                end
            end

            -- 6. Contrast, weight, hinting, kerning
            if profile.font_gamma ~= nil then
                applyOption("font_gamma", profile.font_gamma, "SetFontGamma", profile.font_gamma)
            end
            if profile.font_base_weight ~= nil then
                applyOption("font_base_weight", profile.font_base_weight, "SetFontBaseWeight", profile.font_base_weight)
            end
            if profile.font_hinting ~= nil then
                applyOption("font_hinting", profile.font_hinting, "SetFontHinting", profile.font_hinting)
            end
            if profile.font_kerning ~= nil then
                applyOption("font_kerning", profile.font_kerning, "SetFontKerning", profile.font_kerning)
            end

            -- 7. Columns
            if profile.visible_pages ~= nil then
                applyOption("visible_pages", profile.visible_pages, "SetVisiblePages", profile.visible_pages)
            end
        end)

        ui:handleEvent(Event:new("BatchedUpdateDone"))
        UIManager:broadcastEvent(Event:new("BatchedUpdateDone"))
        ui._yanllsama_profile_bypass_lock = prev_bypass
        ui.is_always_active = was_always_active

        if not ok then
            logger.err("fonts-menu-patch: error applying reading profile:", err)
            return false
        end

        refreshShortcutFontRow(reader_font)
        return true
    end

    -- ─── 2. Inject Shortcut Option in CreOptions (Font Size Panel) ───────────────

    local function injectShortcutOption()
        for _, panel in ipairs(CreOptions) do
            if panel.icon == "appbar.textsize" and type(panel.options) == "table" then
                for _, opt in ipairs(panel.options) do
                    if opt.name == SHORTCUT_NAME then
                        shortcut_option = opt
                        return true
                    end
                end

                local shortcut = {
                    name = SHORTCUT_NAME,
                    item_text = { L("font_prefix") },
                    item_align_center = 1.0,
                    item_font_size = SHORTCUT_PREVIEW_SIZE,
                    height = 46,
                    spacing = 12,
                    args = { 0 },
                    current_func = function() return 0 end,
                    event = "ShowFontFaceMenu",
                }
                shortcut_option = shortcut
                table.insert(panel.options, shortcut)
                logger.info("fonts-menu-patch: modern font & profiles strip injected at bottom")
                return true
            end
        end
        logger.warn("fonts-menu-patch: appbar.textsize panel not found in CreOptions")
        return false
    end
    injectShortcutOption()

    -- ─── 2b. Active Document Font Preview Helper ─────────────────────────────────

    local function activeDocFontFace(reader_font, size)
        if not reader_font or not reader_font.font_face then
            return nil
        end
        local face_name = reader_font.font_face

        local face_table = reader_font.face_table
        if face_table then
            for _, item in ipairs(face_table) do
                if item.menu_item_id == face_name then
                    local face = item.font_func and item.font_func(size)
                    if face then return face end
                    break
                end
            end
        end

        local ok, cre = pcall(function()
            return require("document/credocument"):engineInit()
        end)
        if ok and cre then
            local font_filename, font_faceindex = cre.getFontFaceFilenameAndFaceIndex(face_name)
            if not font_filename then
                font_filename, font_faceindex = cre.getFontFaceFilenameAndFaceIndex(face_name, nil, true)
            end
            if font_filename then
                return Font:getFace(font_filename, size, font_faceindex)
            end
        end
        return nil
    end

    local function shortcutLabelText(reader_font)
        local face_name = reader_font and reader_font.font_face
        if face_name and face_name ~= "" then
            return L("font_prefix") .. " · " .. face_name
        end
        return L("font_prefix")
    end

    -- ─── 2c. Modern Pill Styling for Font Strip + Profiles Button ────────────────

    local function measureVisibleText(label)
        local size = label:getSize()
        if size.w <= 0 or size.h <= 0 then return end
        local baseline = label.forced_baseline or label:getBaseline()
        local margin = math.ceil(math.max(size.h, Screen:scaleBySize(10)))
        local width = math.ceil(size.w + 2 * margin)
        local height = math.ceil(size.h + 2 * margin)
        local bb = Blitbuffer.new(width, height, Blitbuffer.TYPE_BB8)
        local ok, top, bottom = pcall(function()
            bb:fill(Blitbuffer.COLOR_WHITE)
            label:paintTo(bb, margin, margin)
            local function rowHasInk(y)
                for x = 0, width - 1 do
                    if bb:getPixel(x, y):getColor8().a < 240 then return true end
                end
                return false
            end
            local first, last
            for y = 0, height - 1 do
                if rowHasInk(y) then first = y; break end
            end
            if not first then return end
            for y = height - 1, first, -1 do
                if rowHasInk(y) then last = y; break end
            end
            return first - margin - baseline, last + 1 - margin - baseline
        end)
        bb:free()
        if ok then return top, bottom end
    end

    local function alignButtonLabels(labels, inner_height)
        local top_min, bottom_max
        for _, lbl in ipairs(labels) do
            local t, b = measureVisibleText(lbl)
            if t and b then
                top_min = top_min and math.min(top_min, t) or t
                bottom_max = bottom_max and math.max(bottom_max, b) or b
            end
        end
        local baseline
        if top_min and bottom_max then
            baseline = math.floor((inner_height - (bottom_max - top_min)) / 2 - top_min + 0.5)
        else
            local ref = labels[1]
            baseline = math.floor((inner_height - ref:getSize().h) / 2) + ref:getBaseline()
        end
        for _, lbl in ipairs(labels) do
            lbl.forced_height = inner_height
            lbl.forced_baseline = baseline
            lbl._baseline_h = baseline
        end
    end

    local function findShortcutWidget(w)
        if type(w) ~= "table" then return nil end
        if w.name == SHORTCUT_NAME then
            return w
        end
        for _, child in ipairs(w) do
            local found = findShortcutWidget(child)
            if found then return found end
        end
        return nil
    end

    local function postProcessShortcutRow(config_panel, reader_font)
        local config_option = config_panel and config_panel[1]
        local vertical_group = config_option and config_option[1]
        if not vertical_group then return end

        for _, horizontal_group in ipairs(vertical_group) do
            local found_widget = findShortcutWidget(horizontal_group)
            local center = found_widget and horizontal_group[1]
            if found_widget and center and center.dimen and not center.__fonts_menu_left then
                -- Long-press on font strip -> switch list display mode (Bottom / Floating)
                if not found_widget.__fonts_menu_hold then
                    found_widget.onHoldSelect = function()
                        showModeChooser()
                        return true
                    end
                    found_widget.__fonts_menu_hold = true
                end

                local underline = found_widget.underline_container
                if underline then
                    underline.padding = 0
                    underline.linesize = 0
                end

                local h, w = center.dimen.h, center.dimen.w
                local inset = Size.padding.fullscreen
                local gap = Size.padding.default
                local border = Size.border.thin
                local vertical_inset = Size.padding.small
                local control_h = math.max(1, h - 2 * vertical_inset)
                local inner_h = math.max(1, control_h - 2 * border)
                local radius = math.min(Screen:scaleBySize(14), math.floor(control_h / 2))
                local available = math.max(1, w - 2 * inset - gap)
                local profiles_width = math.floor(available * 0.33)
                local font_width = available - profiles_width
                local font_padding = Size.padding.large

                -- Modern chevron on the right side of the white Font Selector Pill
                local chevron_widget = TextWidget:new{
                    text = CHEVRON_DOWN,
                    face = Font:getFace("cfont", SHORTCUT_PREVIEW_SIZE),
                    fgcolor = Blitbuffer.COLOR_DARK_GRAY,
                }
                local chevron_w = chevron_widget:getSize().w + font_padding

                local label = found_widget.underline_container[1]
                label:setMaxWidth(math.max(1, font_width - 2 * border - font_padding - chevron_w - Size.padding.small))

                -- Modern high-contrast dark pill for Profiles button
                local profiles_btn_text = L("profiles") .. " " .. CHEVRON_DOWN
                if active_profile_name and active_profile_name ~= "" and #active_profile_name <= 11 then
                    profiles_btn_text = active_profile_name .. " " .. CHEVRON_DOWN
                end

                local profiles_btn = Button:new{
                    text = profiles_btn_text,
                    width = profiles_width,
                    height = inner_h,
                    bordersize = border,
                    radius = radius,
                    margin = 0,
                    padding = 0,
                    padding_h = Size.padding.button,
                    padding_v = 0,
                    background = Blitbuffer.COLOR_GRAY_2,
                    text_font_face = "cfont",
                    text_font_size = SHORTCUT_PREVIEW_SIZE - 1,
                    text_font_bold = true,
                    avoid_text_truncation = false,
                    callback = function()
                        showProfilesList(reader_font)
                    end,
                    hold_callback = function()
                        promptSaveCurrentProfile(reader_font)
                    end,
                }

                -- Crisp white bold text on dark modern pill
                if profiles_btn.label_widget then
                    profiles_btn.label_widget.fgcolor = Blitbuffer.COLOR_WHITE
                    profiles_btn.label_widget.bgcolor = Blitbuffer.COLOR_GRAY_2
                end
                profiles_btn.frame.color = Blitbuffer.COLOR_BLACK
                profiles_btn.frame.background = Blitbuffer.COLOR_GRAY_2

                alignButtonLabels({ label, profiles_btn.label_widget, chevron_widget }, inner_h)

                local item_size = found_widget[1]:getSize()
                found_widget.dimen.w = math.max(item_size.w, font_width - 2 * border - font_padding)
                found_widget.dimen.h = item_size.h
                if center[1].resetLayout then center[1]:resetLayout() end

                local font_inner_w = math.max(1, font_width - 2 * border)
                local font_pill_content = OverlapGroup:new{
                    dimen = Geom:new{ w = font_inner_w, h = inner_h },
                    LeftContainer:new{
                        dimen = Geom:new{ w = font_inner_w, h = inner_h },
                        FrameContainer:new{
                            bordersize = 0,
                            padding = 0,
                            padding_left = font_padding,
                            center[1],
                        },
                    },
                    RightContainer:new{
                        dimen = Geom:new{ w = font_inner_w, h = inner_h },
                        FrameContainer:new{
                            bordersize = 0,
                            padding = 0,
                            padding_right = font_padding,
                            chevron_widget,
                        },
                    },
                }

                -- Clean white card with crisp black border for the Font Selector Strip
                local font_box = FrameContainer:new{
                    bordersize = border,
                    radius = radius,
                    color = Blitbuffer.COLOR_BLACK,
                    background = Blitbuffer.COLOR_WHITE,
                    padding = 0,
                    font_pill_content,
                }
                font_box.overlap_offset = { inset, vertical_inset }
                profiles_btn.overlap_offset = { inset + font_width + gap, vertical_inset }

                horizontal_group[1] = OverlapGroup:new{
                    dimen = Geom:new{ w = w, h = h },
                    font_box,
                    profiles_btn,
                }
                horizontal_group[1].__fonts_menu_left = true
            end
        end
    end

    -- Hook ConfigDialog:update
    if not ConfigDialog._fonts_menu_unified_patch then
        local raw_update = ConfigDialog.update
        function ConfigDialog:update()
            if shortcut_option and self.config_options == CreOptions then
                local reader_font = self.ui and self.ui.font
                shortcut_option.item_font_face = activeDocFontFace(reader_font, SHORTCUT_PREVIEW_SIZE)
                shortcut_option.item_text = { shortcutLabelText(reader_font) }
            end
            raw_update(self)
            if self.config_panel then
                postProcessShortcutRow(self.config_panel, self.ui and self.ui.font)
            end
        end
        ConfigDialog._fonts_menu_unified_patch = true
        ConfigDialog._fonts_menu_patch = true
    end

    -- ─── 3. Font:getFace Pass-Through for FontFaceObj ────────────────────────────

    if not Font._fonts_menu_getface_patch then
        local raw_getFace = Font.getFace
        function Font:getFace(font, size, faceindex)
            if type(font) == "table" and font.ftsize then
                if not size or size == font.orig_size then
                    return font
                end
                if faceindex == nil then
                    local fi = font.hash and font.hash:match("/(%d+)$")
                    if fi then faceindex = tonumber(fi) end
                end
                return raw_getFace(self, font.orig_font, size, faceindex)
            end
            return raw_getFace(self, font, size, faceindex)
        end
        Font._fonts_menu_getface_patch = true
    end

    -- ─── 4. Bottom-Anchored ButtonDialog & Floating Header ───────────────────────

    local BottomButtonDialog = ButtonDialog:extend{}

    function BottomButtonDialog:init()
        ButtonDialog.init(self)
        local movable = self[1] and self[1][1]
        if movable then
            self[1] = BottomContainer:new{
                dimen = Screen:getSize(),
                movable,
            }
        end
    end

    local function applyFontsHeader(dialog)
        if not dialog or not dialog.title_group or not dialog.title_group_width then
            return
        end
        local width = dialog.title_group_width
        local content = dialog.title_group[1]
        if not content then return end

        local target_h
        if content[1] and content[1].getSize then
            target_h = content[1]:getSize().h
        end

        local fonts_label = TextWidget:new{
            text = _("Font"),
            face = Font:getFace("infofont"),
        }
        local natural_h = fonts_label:getSize().h
        local h = target_h or natural_h

        local close_btn = Button:new{
            text = _("Close"),
            bordersize = 0,
            margin = 0,
            padding = 0,
            padding_v = 0,
            padding_h = Size.padding.button,
            height = h,
            text_font_face = "infofont",
            text_font_size = 20,
            text_font_bold = false,
            show_parent = dialog,
            callback = function()
                if dialog.movable then
                    dialog.movable:resetEventState()
                end
                dialog:onClose()
            end,
        }
        close_btn.overlap_align = "right"

        local label_max_width = width - close_btn:getSize().w - Size.padding.default
        if label_max_width > 0 then
            fonts_label:setMaxWidth(label_max_width)
        end

        local label_widget = fonts_label
        if h > natural_h then
            label_widget = LeftContainer:new{
                dimen = Geom:new{ w = width, h = h },
                fonts_label,
            }
        end

        local header = OverlapGroup:new{
            dimen = Geom:new{ w = width, h = h },
            label_widget,
            close_btn,
        }

        content:clear()
        table.insert(content, header)
    end

    -- ─── 5. Font List Modal ──────────────────────────────────────────────────────

    local function showFontList(reader_font)
        if active_font_dialog then
            local old = active_font_dialog
            active_font_dialog = nil
            old:onClose()
        end

        if not reader_font.face_table then
            reader_font:setupFaceMenuTable()
        end

        local floating = getFontMenuMode() == MODE_FLOATING
        local dialog
        local buttons = {}

        if not reader_font._fonts_menu_order then
            reader_font._fonts_menu_order = {}
            for i = 3, #reader_font.face_table do
                local item = reader_font.face_table[i]
                if item.menu_item_id then
                    table.insert(reader_font._fonts_menu_order, item.menu_item_id)
                end
            end
        end

        local ordered_items = {}
        local by_id = {}
        for i = 3, #reader_font.face_table do
            local item = reader_font.face_table[i]
            if item.menu_item_id then
                by_id[item.menu_item_id] = item
            end
        end
        local seen = {}
        for _, id in ipairs(reader_font._fonts_menu_order) do
            if by_id[id] then
                table.insert(ordered_items, by_id[id])
                seen[id] = true
            end
        end
        for i = 3, #reader_font.face_table do
            local item = reader_font.face_table[i]
            if item.menu_item_id and not seen[item.menu_item_id] then
                table.insert(ordered_items, item)
            end
        end

        local PREVIEW_SIZE = 20
        local ref_probe = TextWidget:new{
            text = "Ag",
            face = Font:getFace("infofont", PREVIEW_SIZE),
        }
        local row_height = ref_probe:getSize().h + Size.padding.default
        ref_probe:free()

        for _, item in ipairs(ordered_items) do
            local text = item.text_func and item.text_func() or item.text
            local preview_face = item.font_func and item.font_func(PREVIEW_SIZE) or nil
            table.insert(buttons, {{
                text = text,
                font_face = preview_face,
                font_size = PREVIEW_SIZE,
                font_bold = false,
                height = row_height,
                align = "left",
                avoid_text_truncation = false,
                checked_func = item.checked_func,
                callback = function()
                    if item.callback then
                        item.callback()
                    end
                    if dialog then
                        local offset = dialog:getScrolledOffset()
                        dialog:reinit()
                        if floating then
                            applyFontsHeader(dialog)
                        end
                        if offset then
                            dialog:setScrolledOffset(offset)
                        end
                        UIManager:setDirty(dialog, "ui")
                    end
                    refreshShortcutFontRow(reader_font)
                end,
                hold_callback = item.hold_callback and function()
                    item.hold_callback(nil)
                end or nil,
            }})
        end

        if floating then
            dialog = ButtonDialog:new{
                title = _("Font"),
                buttons = buttons,
                rows_per_page = 6,
                width_factor = 0.8,
                dismissable = true,
            }
        else
            dialog = BottomButtonDialog:new{
                buttons = buttons,
                rows_per_page = 6,
                width = math.floor(Screen:getWidth() - ScrollableContainer:getScrollbarWidth()),
                dismissable = true,
            }
        end
        active_font_dialog = dialog
        local raw_onCloseWidget = dialog.onCloseWidget
        function dialog:onCloseWidget(...)
            if active_font_dialog == dialog then
                active_font_dialog = nil
            end
            if raw_onCloseWidget then
                return raw_onCloseWidget(self, ...)
            end
        end
        if floating then
            applyFontsHeader(dialog)
        end
        UIManager:show(dialog)
    end

    -- ─── 6. Built-in KOReader Profile Execution ──────────────────────────────────

    local function executeKOReaderProfile(profile, reader_font)
        Dispatcher:init()
        local ui = reader_font and reader_font.ui
        local was_always_active = ui and ui.is_always_active
        if ui then ui.is_always_active = true end
        local ok, err = pcall(Dispatcher.execute, Dispatcher, profile, { qm_show = false })
        if ui then ui.is_always_active = was_always_active end
        if not ok then
            Notification:resetNotifySource()
            UIManager:setSilentMode(false)
            UIManager:broadcastEvent(Event:new("BatchedUpdateDone"))
            logger.err("fonts-menu-patch: error executing KOReader profile:", err)
        end
        return ok
    end

    -- ─── 7. Reading Profile Management Dialogs ───────────────────────────────────

    local function closeActiveProfilesDialog()
        if active_profiles_dialog then
            local old = active_profiles_dialog
            active_profiles_dialog = nil
            old:onClose()
        end
    end

    local function saveProfileToDisk(name, profile_data)
        local settings, profiles = loadReadingProfilesMap()
        profiles[name] = profile_data
        settings:saveSetting("profiles", profiles)
        settings:flush()
    end

    promptSaveCurrentProfile = function(reader_font)
        closeActiveProfilesDialog()
        local ui = reader_font and reader_font.ui
        local default_include_size = true

        local save_dlg
        local size_check

        local function doSave(name)
            local include_size = size_check and size_check.checked or false
            local snap = captureCurrentLayout(reader_font, include_size)
            if not snap then return end
            saveProfileToDisk(name, snap)
            active_profile_name = name
            refreshShortcutFontRow(reader_font)
            Notification:notify(string.format(L("profile_saved"), name))
        end

        save_dlg = InputDialog:new{
            title = L("save_title"),
            input = "",
            input_hint = L("save_hint"),
            buttons = {{
                {
                    text = L("cancel"),
                    id = "close",
                    callback = function()
                        UIManager:close(save_dlg)
                    end,
                },
                {
                    text = L("save_ok"),
                    is_enter_default = true,
                    callback = function()
                        local name = trimString(save_dlg:getInputText())
                        if name == "" then
                            UIManager:show(InfoMessage:new{
                                text = L("empty_name"),
                                timeout = 2,
                            })
                            return
                        end
                        local _, existing = loadReadingProfilesMap()
                        UIManager:close(save_dlg)
                        if existing[name] then
                            UIManager:show(ConfirmBox:new{
                                text = string.format(L("overwrite_confirm"), name),
                                ok_text = L("overwrite"),
                                cancel_text = L("cancel"),
                                ok_callback = function()
                                    doSave(name)
                                end,
                            })
                        else
                            doSave(name)
                        end
                    end,
                },
            }},
        }

        size_check = CheckButton:new{
            text = L("include_font_size"),
            checked = default_include_size,
            parent = save_dlg,
        }
        save_dlg:addWidget(size_check)

        UIManager:show(save_dlg)
        save_dlg:onShowKeyboard()
    end

    local function showManageProfileDialog(name, profile, reader_font)
        closeActiveProfilesDialog()
        local mgr_dlg
        mgr_dlg = ButtonDialog:new{
            title = string.format(L("manage_title"), name),
            buttons = {
                {{
                    text = (profile.pinned and "☆ " or "★ ") .. (currentLangCode() == "tr"
                        and (profile.pinned and "Sabitlemeyi Kaldır" or "En Üste Sabitle")
                        or (profile.pinned and "Unpin from Top" or "Pin to Top")),
                    align = "left",
                    callback = function()
                        UIManager:close(mgr_dlg)
                        local settings, profiles = loadReadingProfilesMap()
                        if type(profiles[name]) == "table" then
                            profiles[name].pinned = not profiles[name].pinned
                            settings:saveSetting("profiles", profiles)
                            settings:flush()
                        end
                        showProfilesList(reader_font, 1)
                    end,
                }},
                {{
                    text = L("act_update"),
                    align = "left",
                    callback = function()
                        UIManager:close(mgr_dlg)
                        local snap = captureCurrentLayout(reader_font, profile.include_font_size == true)
                        if snap then
                            saveProfileToDisk(name, snap)
                            Notification:notify(string.format(L("profile_updated"), name))
                        end
                    end,
                }},
                {{
                    text = L("act_rename"),
                    align = "left",
                    callback = function()
                        UIManager:close(mgr_dlg)
                        local ren_dlg
                        ren_dlg = InputDialog:new{
                            title = L("rename_title"),
                            input = name,
                            buttons = {{
                                {
                                    text = L("cancel"),
                                    id = "close",
                                    callback = function()
                                        UIManager:close(ren_dlg)
                                    end,
                                },
                                {
                                    text = L("save_ok"),
                                    is_enter_default = true,
                                    callback = function()
                                        local new_name = trimString(ren_dlg:getInputText())
                                        if new_name == "" then
                                            UIManager:show(InfoMessage:new{
                                                text = L("empty_name"),
                                                timeout = 2,
                                            })
                                            return
                                        end
                                        UIManager:close(ren_dlg)
                                        if new_name ~= name then
                                            local settings, profiles = loadReadingProfilesMap()
                                            profiles[new_name] = profiles[name]
                                            profiles[name] = nil
                                            settings:saveSetting("profiles", profiles)
                                            settings:flush()
                                            if active_profile_name == name then
                                                active_profile_name = new_name
                                                refreshShortcutFontRow(reader_font)
                                            end
                                            Notification:notify(string.format(L("profile_renamed"), new_name))
                                        end
                                    end,
                                },
                            }},
                        }
                        UIManager:show(ren_dlg)
                        ren_dlg:onShowKeyboard()
                    end,
                }},
                {{
                    text = L("act_details"),
                    align = "left",
                    callback = function()
                        UIManager:close(mgr_dlg)
                        UIManager:show(InfoMessage:new{
                            text = buildProfileDetailsText(name, profile),
                        })
                    end,
                }},
                {{
                    text = L("act_delete"),
                    align = "left",
                    callback = function()
                        UIManager:close(mgr_dlg)
                        UIManager:show(ConfirmBox:new{
                            text = string.format(L("delete_confirm"), name),
                            ok_text = L("delete"),
                            cancel_text = L("cancel"),
                            ok_callback = function()
                                local settings, profiles = loadReadingProfilesMap()
                                profiles[name] = nil
                                settings:saveSetting("profiles", profiles)
                                settings:flush()
                                if active_profile_name == name then
                                    active_profile_name = nil
                                    refreshShortcutFontRow(reader_font)
                                end
                                Notification:notify(string.format(L("profile_deleted"), name))
                            end,
                        })
                    end,
                }},
            },
            width_factor = 0.8,
            dismissable = true,
        }
        UIManager:show(mgr_dlg)
    end

    -- ─── 8. Visual Card Profiles Modal (Live Font & Size Preview Cards) ──────────

    local function resolveProfilePreviewFace(profile, reader_font)
        local doc_size = reader_font and reader_font.ui and reader_font.ui.document
            and reader_font.ui.document.configurable and reader_font.ui.document.configurable.font_size
        local raw_pt = (profile and profile.include_font_size ~= false and tonumber(profile.font_size))
            or tonumber(doc_size)
            or 20
        local preview_pt = math.max(11, math.min(34, math.floor(raw_pt + 0.5)))

        local face_name = profile and profile.font_face
        if type(face_name) == "string" and face_name ~= "" then
            -- Try crengine font file lookup first for exact font preview
            local ok_cre, cre = pcall(function()
                return require("document/credocument"):engineInit()
            end)
            if ok_cre and cre and type(cre.getFontFaceFilenameAndFaceIndex) == "function" then
                local fn, fi = cre.getFontFaceFilenameAndFaceIndex(face_name)
                if not fn then
                    fn, fi = cre.getFontFaceFilenameAndFaceIndex(face_name, nil, true)
                end
                if fn then
                    local ok_f, fobj = pcall(Font.getFace, Font, fn, preview_pt, fi)
                    if ok_f and fobj then
                        return fobj, preview_pt
                    end
                end
            end
        end

        local fallback_active = activeDocFontFace(reader_font, preview_pt)
        if fallback_active then
            return fallback_active, preview_pt
        end
        return Font:getFace("cfont", preview_pt), preview_pt
    end

    local live_initial_snapshot = nil
    local live_preview_name = nil
    local live_preview_changed = false
    local preview_req_seq = 0

    showProfilesList = function(reader_font, page_idx, keep_live_session)
        local switching_pages = (keep_live_session == true)
        -- Safely close any existing dialog directly via UIManager (never recursive!)
        if active_profiles_dialog then
            local prev_dlg = active_profiles_dialog
            active_profiles_dialog = nil
            UIManager:close(prev_dlg)
        end

        local ui_ref = reader_font and reader_font.ui
        if not switching_pages then
            live_initial_snapshot = captureCurrentLayout(reader_font, true)
            live_preview_name = active_profile_name
            live_preview_changed = false
        end

        local _, reading_profiles = loadReadingProfilesMap()
        local kr_settings = LuaSettings:open(KOREADER_PROFILES_FILE)
        local kr_data = kr_settings and kr_settings.data or {}

        local pinned_entries = {}
        local normal_entries = {}
        for name, profile in ffiUtil.orderedPairs(reading_profiles) do
            if type(profile) == "table" then
                local ent = {
                    kind = "reading",
                    name = name,
                    profile = profile,
                    pinned = profile.pinned == true,
                }
                if ent.pinned then
                    table.insert(pinned_entries, ent)
                else
                    table.insert(normal_entries, ent)
                end
            end
        end
        local entries = {}
        for _, ent in ipairs(pinned_entries) do table.insert(entries, ent) end
        for _, ent in ipairs(normal_entries) do table.insert(entries, ent) end
        if type(kr_data) == "table" and next(kr_data) then
            for name, profile in pairs(kr_data) do
                if type(profile) == "table" and profile.settings and profile.settings.name == nil then
                    profile.settings.name = name
                end
            end
            for name, profile in ffiUtil.orderedPairs(kr_data) do
                if type(profile) == "table" then
                    table.insert(entries, {
                        kind = "koreader",
                        name = name,
                        profile = profile,
                    })
                end
            end
        end

        local pal = Theme.getPalette()
        local sw, sh = Screen:getWidth(), Screen:getHeight()
        local thin_b = math.max(1, Size.border.thin or 1)
        local outer_b = math.max(2, Screen:scaleBySize(2))
        local modal_w = math.floor(sw * 0.90)
        local modal_h = math.floor(sh * 0.90)
        local pad_h = Screen:scaleBySize(14)
        local pad_v = Screen:scaleBySize(12)
        local inner_w = math.max(240, modal_w - 2 * pad_h - 2 * outer_b)
        local inner_h = math.max(300, modal_h - 2 * pad_v - 2 * outer_b)

        local is_tr = (currentLangCode() == "tr")
        local active_badge_txt = is_tr and "✓ Seçili" or "✓ Active"
        local apply_txt = is_tr and "Uygula" or "Apply"
        local cancel_txt = is_tr and "İptal" or "Cancel"
        local save_short_txt = is_tr and "+ Kaydet" or "+ Save"
        local loading_txt = is_tr and "Sayfa önizlemesi yükleniyor..." or "Loading page preview..."

        local per_page = (modal_w >= Screen:scaleBySize(460)) and 3 or 2
        local total_pages = math.max(1, math.ceil(math.max(1, #entries) / per_page))
        local cur_page = math.max(1, math.min(total_pages, tonumber(page_idx) or 1))

        local dialog = nil

        local prof_tap_seq = 0
        local function makeProfTap(content, on_tap, on_hold, enabled)
            prof_tap_seq = prof_tap_seq + 1
            local tap_ev = "TapProfItem_" .. tostring(prof_tap_seq)
            local hold_ev = "HoldProfItem_" .. tostring(prof_tap_seq)
            local sz = content:getSize()
            local box = InputContainer:new{ content }
            box.dimen = Geom:new{ x = 0, y = 0, w = sz.w, h = sz.h }
            local orig_paint = box.paintTo
            function box:paintTo(bb, x, y)
                self.dimen.x = x
                self.dimen.y = y
                return orig_paint(self, bb, x, y)
            end
            box.ges_events = {
                [tap_ev] = {
                    GestureRange:new{
                        ges = "tap",
                        range = function() return box.dimen end,
                    },
                },
            }
            box["on" .. tap_ev] = function()
                if enabled ~= false and type(on_tap) == "function" then
                    on_tap()
                end
                return true
            end
            if type(on_hold) == "function" then
                box.ges_events[hold_ev] = {
                    GestureRange:new{
                        ges = "hold",
                        range = function() return box.dimen end,
                    },
                }
                box["on" .. hold_ev] = function()
                    if enabled ~= false then
                        on_hold()
                    end
                    return true
                end
            end
            return box
        end

        local function closeModalSafely()
            preview_req_seq = preview_req_seq + 1
            local d = dialog or active_profiles_dialog
            dialog = nil
            active_profiles_dialog = nil
            if d then
                UIManager:close(d)
            end
        end

        local function revertAndClose()
            local need_revert = live_preview_changed and live_initial_snapshot ~= nil
            local snap = live_initial_snapshot
            live_initial_snapshot = nil
            live_preview_name = nil
            live_preview_changed = false
            closeModalSafely()
            if need_revert and snap then
                pcall(applyReadingProfile, snap, reader_font, false)
            end
            UIManager:setDirty("all", "ui")
        end

        local function confirmAndClose()
            if live_preview_changed and live_initial_snapshot then
                last_undo_snapshot = live_initial_snapshot
            end
            if live_preview_name then
                active_profile_name = live_preview_name
            end
            -- Sync locked font size & physical page ratio if layout lock is active on this book
            if live_preview_changed and ui_ref and ui_ref.doc_settings then
                local cur_sz = ui_ref.document and ui_ref.document.configurable and ui_ref.document.configurable.font_size
                if cur_sz and ui_ref.doc_settings:readSetting("yanllsama_font_locked") == true then
                    ui_ref.doc_settings:saveSetting("yanllsama_locked_font_size", cur_sz)
                end
                local phys_p = tonumber(ui_ref.doc_settings:readSetting("yanllsama_physical_pages"))
                if phys_p and phys_p > 0 and ui_ref.statistics and type(ui_ref.statistics.applyPerfectSync) == "function" then
                    pcall(ui_ref.statistics.applyPerfectSync, ui_ref.statistics, phys_p, false, true)
                end
            end
            live_initial_snapshot = nil
            live_preview_changed = false
            closeModalSafely()
            if ui_ref and ui_ref.config and ui_ref.config.config_dialog then
                pcall(ui_ref.config.onCloseConfigMenu, ui_ref.config)
            end
            UIManager:setDirty("all", "ui")
        end

        -- 1. Top Header Row: Title  |  [+ Save] [✕]
        local hdr_h = Screen:scaleBySize(30)
        local close_sz = Screen:scaleBySize(30)
        local close_x = makeProfTap(FrameContainer:new{
            background = Blitbuffer.COLOR_WHITE,
            bordersize = 0,
            padding = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = close_sz, h = close_sz },
                TextWidget:new{
                    text = "✕",
                    face = Font:getFace("cfont", 16),
                    fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
                },
            },
        }, revertAndClose, nil, true)

        local save_pill = makeProfTap(FrameContainer:new{
            background = (pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_WHITE,
            color = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
            bordersize = thin_b,
            radius = Screen:scaleBySize(8),
            padding_left = Screen:scaleBySize(10),
            padding_right = Screen:scaleBySize(10),
            padding_top = Screen:scaleBySize(5),
            padding_bottom = Screen:scaleBySize(5),
            TextWidget:new{
                text = save_short_txt,
                face = Font:getFace("smallinfofontbold", 12),
                fgcolor = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
            },
        }, function()
            closeModalSafely()
            promptSaveCurrentProfile(reader_font)
        end, nil, true)

        local right_hdr = HorizontalGroup:new{
            align = "center",
            save_pill,
            HorizontalSpan:new{ width = Screen:scaleBySize(6) },
            close_x,
        }
        local hdr_right_w = right_hdr:getSize().w
        local title_txt = L("profiles")
        if live_preview_name and live_preview_name ~= "" then
            title_txt = title_txt .. "  ·  " .. live_preview_name
        end
        local title_wg = TextWidget:new{
            text = title_txt,
            face = Font:getFace("cfont", 17),
            bold = true,
            fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
            max_width = math.max(90, inner_w - hdr_right_w - Screen:scaleBySize(10)),
        }
        hdr_h = math.max(hdr_h, title_wg:getSize().h, right_hdr:getSize().h)
        local header_row = HorizontalGroup:new{
            align = "center",
            LeftContainer:new{
                dimen = Geom:new{ w = inner_w - hdr_right_w, h = hdr_h },
                title_wg,
            },
            RightContainer:new{
                dimen = Geom:new{ w = hdr_right_w, h = hdr_h },
                right_hdr,
            },
        }

        -- Compute balanced vertical heights inside the 90% modal
        local gap_v = Screen:scaleBySize(8)
        local card_h = Screen:scaleBySize(108)
        local nav_row_h = Screen:scaleBySize(36)
        local preview_box_h = math.max(
            Screen:scaleBySize(180),
            inner_h - hdr_h - card_h - nav_row_h - 3 * gap_v - Screen:scaleBySize(6)
        )
        local preview_img_w = math.max(120, inner_w - Screen:scaleBySize(16))
        local preview_img_h = math.max(120, preview_box_h - Screen:scaleBySize(14))

        -- 2. Upper Section: Live Book Page Preview Frame
        local preview_center = CenterContainer:new{
            dimen = Geom:new{ w = inner_w - 2 * thin_b, h = preview_box_h - 2 * thin_b },
            TextWidget:new{
                text = loading_txt,
                face = Font:getFace("smallinfofont", 14),
                fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
            },
        }
        local preview_frame = FrameContainer:new{
            background = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE,
            color = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
            bordersize = thin_b,
            radius = Screen:scaleBySize(12),
            padding = 0,
            preview_center,
        }

        local function refreshLivePageThumbnail()
            preview_req_seq = preview_req_seq + 1
            local my_seq = preview_req_seq
            -- Wait briefly after any layout/font change so CREngine finishes synchronously before painting snapshot
            UIManager:scheduleIn(0.15, function()
                if my_seq ~= preview_req_seq or not dialog then return end
                local view = ui_ref and ui_ref.view
                local doc = ui_ref and ui_ref.document
                if not view or type(view.paintTo) ~= "function" then return end

                -- Force CREngine & ReaderRolling to commit the newly applied profile font/size/margins before painting
                if doc and type(doc.render) == "function" then
                    pcall(doc.render, doc)
                end
                if ui_ref and ui_ref.rolling and type(ui_ref.rolling.onUpdatePos) == "function" then
                    pcall(ui_ref.rolling.onUpdatePos, ui_ref.rolling)
                end
                if type(view.recalculate) == "function" then
                    pcall(view.recalculate, view)
                end

                local ok_snap, scaled_bb = pcall(function()
                    local bb_type = (Screen.bb and type(Screen.bb.getType) == "function" and Screen.bb:getType())
                        or Blitbuffer.TYPE_BB8
                    local full_bb = Blitbuffer.new(sw, sh, bb_type)
                    full_bb:fill(Blitbuffer.COLOR_WHITE)
                    view:paintTo(full_bb, 0, 0)

                    local scale = math.min(preview_img_w / math.max(1, sw), preview_img_h / math.max(1, sh))
                    local dst_w = math.max(40, math.floor(sw * scale + 0.5))
                    local dst_h = math.max(40, math.floor(sh * scale + 0.5))
                    local res_bb = RenderImage:scaleBlitBuffer(full_bb, dst_w, dst_h, true)
                    full_bb:free()
                    return res_bb
                end)

                if my_seq ~= preview_req_seq or not dialog then
                    if ok_snap and scaled_bb and type(scaled_bb.free) == "function" then
                        pcall(scaled_bb.free, scaled_bb)
                    end
                    return
                end

                if ok_snap and scaled_bb then
                    if preview_center[1] and type(preview_center[1].free) == "function" then
                        pcall(preview_center[1].free, preview_center[1])
                    end
                    preview_center[1] = FrameContainer:new{
                        bordersize = thin_b,
                        color = (pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY,
                        background = Blitbuffer.COLOR_WHITE,
                        margin = 0,
                        padding = 0,
                        ImageWidget:new{
                            image = scaled_bb,
                            image_disposable = true,
                            original_in_nightmode = false,
                        },
                    }
                    UIManager:setDirty(dialog, function()
                        return "ui", preview_frame.dimen or dialog.dimen
                    end)
                end
            end)
        end

        -- 3. Lower Section: Horizontal Profile Cards Strip (2 or 3 cards side-by-side)
        local strip_widget
        if #entries == 0 then
            strip_widget = FrameContainer:new{
                background = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE,
                color = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
                bordersize = thin_b,
                radius = Screen:scaleBySize(11),
                padding = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = inner_w - 2 * thin_b, h = card_h - 2 * thin_b },
                    TextWidget:new{
                        text = L("no_profiles"),
                        face = Font:getFace("smallinfofont", 14),
                        fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                        max_width = inner_w - Screen:scaleBySize(24),
                    },
                },
            }
        else
            local start_i = (cur_page - 1) * per_page + 1
            local end_i = math.min(#entries, start_i + per_page - 1)
            local card_gap = Screen:scaleBySize(8)
            local col_w = math.floor((inner_w - (per_page - 1) * card_gap) / per_page)
            local card_pad = Screen:scaleBySize(8)

            local cards_row = HorizontalGroup:new{ align = "center" }
            for idx = start_i, end_i do
                local ent = entries[idx]
                local name = ent.name
                local profile = ent.profile
                local is_sel = (live_preview_name == name)
                local b_sz = is_sel and math.max(2, Screen:scaleBySize(2)) or thin_b
                local c_inner_w = math.max(80, col_w - 2 * card_pad - 2 * b_sz)

                local sel_gray = Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
                local card_bg = is_sel
                    and ((pal and pal.is_color and pal.track_bg) or sel_gray)
                    or Blitbuffer.COLOR_WHITE
                local card_border = is_sel
                    and ((pal and pal.accent) or Blitbuffer.COLOR_BLACK)
                    or ((pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY)

                local card_vg = VerticalGroup:new{ align = "left" }
                if ent.kind == "reading" then
                    local is_pinned = ent.pinned == true
                    local title_display = (is_pinned and "★ " or "") .. name

                    local more_sz = Screen:scaleBySize(22)
                    local more_btn = makeProfTap(FrameContainer:new{
                        background = Blitbuffer.COLOR_WHITE,
                        color = (pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY,
                        bordersize = thin_b,
                        radius = Screen:scaleBySize(6),
                        padding = 0,
                        CenterContainer:new{
                            dimen = Geom:new{ w = more_sz + Screen:scaleBySize(4), h = more_sz },
                            TextWidget:new{
                                text = "⋯",
                                face = Font:getFace("smallinfofontbold", 13),
                                fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
                            },
                        },
                    }, function()
                        closeModalSafely()
                        showManageProfileDialog(name, profile, reader_font)
                    end, nil, true)

                    local mrw = more_btn:getSize().w
                    local th = math.max(Screen:scaleBySize(22), more_btn:getSize().h)
                    table.insert(card_vg, HorizontalGroup:new{
                        align = "center",
                        LeftContainer:new{
                            dimen = Geom:new{ w = c_inner_w - mrw, h = th },
                            TextWidget:new{
                                text = title_display,
                                face = Font:getFace("cfont", 13),
                                bold = true,
                                fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
                                max_width = c_inner_w - mrw - Screen:scaleBySize(4),
                            },
                        },
                        RightContainer:new{
                            dimen = Geom:new{ w = mrw, h = th },
                            more_btn,
                        },
                    })
                    table.insert(card_vg, VerticalSpan:new{ width = Screen:scaleBySize(4) })

                    local safe_w = math.max(60, c_inner_w - Screen:scaleBySize(4))
                    local font_lbl_face = Font:getFace("smallinfofont", 12)
                    if profile.font_face and profile.font_face ~= "" then
                        local ok_ff, ff = pcall(Font.getFace, Font, profile.font_face, 12)
                        if ok_ff and ff then font_lbl_face = ff end
                    end
                    table.insert(card_vg, TextWidget:new{
                        text = (profile.font_face and profile.font_face ~= "") and profile.font_face or "Aa Bb Cc",
                        face = font_lbl_face,
                        fgcolor = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
                        max_width = safe_w,
                    })
                    table.insert(card_vg, VerticalSpan:new{ width = Screen:scaleBySize(3) })

                    local meta_parts = {}
                    if profile.include_font_size and profile.font_size then
                        table.insert(meta_parts, tostring(profile.font_size) .. "pt")
                    end
                    if profile.line_spacing then
                        table.insert(meta_parts, "%" .. tostring(profile.line_spacing))
                    end
                    if profile.h_page_margins then
                        table.insert(meta_parts, "K:" .. formatMarginsPair(profile.h_page_margins))
                    end
                    table.insert(card_vg, TextWidget:new{
                        text = table.concat(meta_parts, " · "),
                        face = Font:getFace("smallinfofont", 11),
                        fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                        max_width = safe_w,
                    })

                    if is_sel then
                        table.insert(card_vg, VerticalSpan:new{ width = Screen:scaleBySize(3) })
                        table.insert(card_vg, TextWidget:new{
                            text = active_badge_txt,
                            face = Font:getFace("smallinfofontbold", 11),
                            fgcolor = (pal and pal.success) or Blitbuffer.COLOR_BLACK,
                            max_width = safe_w,
                        })
                    end
                else
                    table.insert(card_vg, TextWidget:new{
                        text = name,
                        face = Font:getFace("cfont", 13),
                        bold = true,
                        fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
                        max_width = c_inner_w,
                    })
                    table.insert(card_vg, VerticalSpan:new{ width = Screen:scaleBySize(4) })
                    table.insert(card_vg, TextWidget:new{
                        text = L("koreader_tag") .. "KOReader",
                        face = Font:getFace("smallinfofont", 11),
                        fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                        max_width = c_inner_w,
                    })
                end

                card_vg._size = nil
                card_vg._offsets = {}
                card_vg:getSize()

                local card_frame = FrameContainer:new{
                    background = card_bg,
                    color = card_border,
                    bordersize = b_sz,
                    radius = Screen:scaleBySize(11),
                    padding_left = card_pad,
                    padding_right = card_pad,
                    padding_top = card_pad,
                    padding_bottom = card_pad,
                    LeftContainer:new{
                        dimen = Geom:new{ w = c_inner_w, h = card_h - 2 * card_pad - 2 * b_sz },
                        card_vg,
                    },
                }

                local is_switching_profile = false
                local on_card_tap = function()
                    if is_switching_profile then return end
                    is_switching_profile = true
                    if ent.kind == "reading" then
                        if applyReadingProfile(profile, reader_font, false) then
                            live_preview_name = name
                            live_preview_changed = true
                            UIManager:nextTick(function()
                                showProfilesList(reader_font, cur_page, true)
                            end)
                        else
                            is_switching_profile = false
                        end
                    else
                        executeKOReaderProfile(profile, reader_font)
                        live_preview_name = name
                        live_preview_changed = true
                        UIManager:nextTick(function()
                            showProfilesList(reader_font, cur_page, true)
                        end)
                    end
                end
                local on_card_hold = (ent.kind == "reading") and function()
                    closeModalSafely()
                    showManageProfileDialog(name, profile, reader_font)
                end or nil

                table.insert(cards_row, makeProfTap(card_frame, on_card_tap, on_card_hold, true))
                if idx < end_i then
                    table.insert(cards_row, HorizontalSpan:new{ width = card_gap })
                end
            end
            strip_widget = cards_row
        end

        -- 4. Bottom Navigation & Action Row: [ ‹ ]  1 / 2  [ › ]   [ Cancel ] [ Apply ]
        local gap = Screen:scaleBySize(6)
        local function makeFootBtn(txt, w, variant, enabled, cb)
            local bg = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE
            local bc = enabled and ((pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY) or Blitbuffer.COLOR_LIGHT_GRAY
            local fg = enabled and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_GRAY
            local is_b = false
            if variant == "primary" then
                bg = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
                bc = bg
                fg = Blitbuffer.COLOR_WHITE
                is_b = true
            elseif variant == "secondary" then
                is_b = true
            end
            return makeProfTap(FrameContainer:new{
                background = bg,
                color = bc,
                bordersize = thin_b,
                radius = Screen:scaleBySize(9),
                padding = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = w - 2 * thin_b, h = nav_row_h - 2 * thin_b },
                    TextWidget:new{
                        text = txt,
                        face = Font:getFace(is_b and "smallinfofontbold" or "smallinfofont", 14),
                        fgcolor = fg,
                        max_width = w - Screen:scaleBySize(8),
                    },
                },
            }, cb, nil, enabled)
        end

        local foot_row = HorizontalGroup:new{ align = "center" }
        local nav_used_w = 0
        if total_pages > 1 then
            local nav_w = Screen:scaleBySize(38)
            local pg_lbl_w = Screen:scaleBySize(46)
            table.insert(foot_row, makeFootBtn("‹", nav_w, "nav", cur_page > 1, function()
                showProfilesList(reader_font, cur_page - 1, true)
            end))
            table.insert(foot_row, HorizontalSpan:new{ width = gap })
            table.insert(foot_row, CenterContainer:new{
                dimen = Geom:new{ w = pg_lbl_w, h = nav_row_h },
                TextWidget:new{
                    text = string.format("%d/%d", cur_page, total_pages),
                    face = Font:getFace("smallinfofont", 13),
                    fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                },
            })
            table.insert(foot_row, HorizontalSpan:new{ width = gap })
            table.insert(foot_row, makeFootBtn("›", nav_w, "nav", cur_page < total_pages, function()
                showProfilesList(reader_font, cur_page + 1, true)
            end))
            table.insert(foot_row, HorizontalSpan:new{ width = gap })
            nav_used_w = 2 * nav_w + pg_lbl_w + 3 * gap
        end

        local rem_w = math.max(140, inner_w - nav_used_w - gap)
        local cancel_w = math.floor(rem_w * 0.44)
        local apply_w = rem_w - cancel_w
        table.insert(foot_row, makeFootBtn(cancel_txt, cancel_w, "secondary", true, revertAndClose))
        table.insert(foot_row, HorizontalSpan:new{ width = gap })
        table.insert(foot_row, makeFootBtn(apply_txt, apply_w, "primary", true, confirmAndClose))

        local modal_vg = VerticalGroup:new{
            align = "left",
            header_row,
            VerticalSpan:new{ width = gap_v },
            preview_frame,
            VerticalSpan:new{ width = gap_v },
            strip_widget,
            VerticalSpan:new{ width = gap_v },
            foot_row,
        }
        modal_vg._size = nil
        modal_vg._offsets = {}
        modal_vg:getSize()

        local modal_card = FrameContainer:new{
            background = Blitbuffer.COLOR_WHITE,
            color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
            bordersize = outer_b,
            radius = Screen:scaleBySize(16),
            padding_left = pad_h,
            padding_right = pad_h,
            padding_top = pad_v,
            padding_bottom = pad_v,
            modal_vg,
        }

        local ProfilesModal = InputContainer:extend{
            modal = true,
            covers_fullscreen = false,
        }
        function ProfilesModal:init()
            self.dimen = Screen:getSize()
            self.modal_card = modal_card
            self[1] = CenterContainer:new{
                dimen = self.dimen,
                modal_card,
            }
            self.ges_events = {
                TapOutsideProfiles = {
                    GestureRange:new{
                        ges = "tap",
                        range = self.dimen,
                    },
                },
                SwipeProfilesDeck = {
                    GestureRange:new{
                        ges = "swipe",
                        range = function() return self.modal_card and self.modal_card.dimen or self.dimen end,
                    },
                },
            }
        end
        function ProfilesModal:onShow()
            UIManager:setDirty(self, function()
                return "ui", self.modal_card and self.modal_card.dimen or self.dimen
            end)
            refreshLivePageThumbnail()
            return true
        end
        function ProfilesModal:onSwipeProfilesDeck(_, ges)
            if not ges or total_pages <= 1 then return false end
            if ges.direction == "west" and cur_page < total_pages then
                showProfilesList(reader_font, cur_page + 1, true)
                return true
            elseif ges.direction == "east" and cur_page > 1 then
                showProfilesList(reader_font, cur_page - 1, true)
                return true
            end
            return false
        end
        function ProfilesModal:onTapOutsideProfiles(_, ges)
            if ges and ges.pos and self.modal_card and self.modal_card.dimen
                and ges.pos:notIntersectWith(self.modal_card.dimen) then
                revertAndClose()
                return true
            end
            return false
        end
        function ProfilesModal:onClose()
            -- Direct close: NEVER calls closeActiveProfilesDialog() back (prevents modal freeze!)
            if active_profiles_dialog == self then
                active_profiles_dialog = nil
            end
            UIManager:close(self)
            return true
        end
        function ProfilesModal:onCloseWidget()
            if active_profiles_dialog == self then
                active_profiles_dialog = nil
            end
            UIManager:setDirty(nil, function()
                return "ui", self.modal_card and self.modal_card.dimen or self.dimen
            end)
        end

        dialog = ProfilesModal:new{}
        active_profiles_dialog = dialog
        UIManager:show(dialog)
    end

    -- ─── 9. ReaderFont Event Handler & Mode Chooser ──────────────────────────────

    if not ReaderFont._fonts_menu_unified_handler then
        function ReaderFont:onShowFontFaceMenu()
            local reader_font = self
            UIManager:nextTick(function()
                showFontList(reader_font)
            end)
            return true
        end
        ReaderFont._fonts_menu_unified_handler = true
    end

    showModeChooser = function()
        if active_mode_dialog then
            local old = active_mode_dialog
            active_mode_dialog = nil
            old:onClose()
        end

        local current = getFontMenuMode()
        local chooser

        local function makeButton(mode)
            local label = modeLabel(mode)
            if current == mode then
                label = label .. MODE_CHECKMARK
            end
            return {
                text = label,
                callback = function()
                    local dlg = chooser
                    if dlg then
                        chooser = nil
                        if active_mode_dialog == dlg then
                            active_mode_dialog = nil
                        end
                        dlg:onClose()
                    end
                    setFontMenuMode(mode)
                end,
            }
        end

        chooser = ButtonDialog:new{
            buttons = {
                { makeButton(MODE_FLOATING) },
                { makeButton(MODE_BOTTOM) },
            },
            rows_per_page = 2,
            width_factor = 0.7,
            dismissable = true,
        }
        active_mode_dialog = chooser
        local raw_onCloseWidget = chooser.onCloseWidget
        function chooser:onCloseWidget(...)
            if active_mode_dialog == chooser then
                active_mode_dialog = nil
            end
            if raw_onCloseWidget then
                return raw_onCloseWidget(self, ...)
            end
        end
        UIManager:show(chooser)
    end

    logger.info("fonts-menu-patch: modern font strip & reading layout profiles loaded (mode: " .. getFontMenuMode() .. ")")
end


return {
    install = installEmbeddedFontsMenuProfile,
}
