--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/ui_modals.lua
    Modern centered modal cards:
      - Status Summary Card (~60% centered modal with progress bar & metrics)
      - iOS Advanced Settings Card (centered paginated modal with iOS toggle switches)
--]]--

local UIManager = require("ui/uimanager")
local InfoMessage = (_G._yanllsama_pps_alerts and _G._yanllsama_pps_alerts.InfoMessage) or require("ui/widget/infomessage")
local KeyValuePage = require("ui/widget/keyvaluepage")
local Event = require("ui/event")
local BD = require("ui/bidi")
local Math = require("optmath")
local datetime = require("datetime")
local _ = require("gettext")

local function attach(ReaderStatistics, deps)
    local Theme = deps.Theme
    local L = deps.L
    local isFixedLayoutDocument = deps.isFixedLayoutDocument
    local getActivePhysicalPages = deps.getActivePhysicalPages
    local getPagemapPhysicalPage = deps.getPagemapPhysicalPage
    local creToPhysRatio = deps.creToPhysRatio
    local isFontLocked = deps.isFontLocked
    local isFullLayoutLocked = deps.isFullLayoutLocked
    local getActivePageOffset = deps.getActivePageOffset
    local getBookMapPageConverters = deps.getBookMapPageConverters
    local reopenPpsBottomTab = deps.reopenPpsBottomTab
    local armReturnToPpsTab = deps.armReturnToPpsTab

function ReaderStatistics:showStatusSummary()
    if isFixedLayoutDocument(self.document) then
        UIManager:show(InfoMessage:new{
            text = L("Physical Page Sync is only for reflowable books (EPUB, etc.), not fixed-layout files (PDF, CBZ, DJVU)."),
            timeout = 3,
        })
        return
    end
    local ds = self.ui and self.ui.doc_settings
    if not ds then return end

    local sync_enabled = ds:readSetting("yanllsama_sync_enabled") ~= false
    local phys_pages = getActivePhysicalPages(ds)
    local total_screens = (self.document and self.document.getPageCount and self.document:getPageCount()) or 0
    local g_settings = _G.G_reader_settings
    local dur_fmt = (g_settings and g_settings:readSetting("duration_format", "classic")) or "classic"
    local more_arrow = BD.mirroredUILayout() and "◂" or "▸"

    local kv_pairs = {}
    local mode_text
    if not sync_enabled then
        mode_text = L("Off")
    elseif phys_pages then
        if ds:readSetting("yanllsama_use_embedded_pagemap") == true then
            mode_text = L("On (Publisher Page Map)")
        else
            mode_text = L("On (Synced)")
        end
    else
        mode_text = L("On (Not configured)")
    end
    table.insert(kv_pairs, { L("Sync Status"), mode_text })

    if phys_pages then
        local ratio = (total_screens > 0) and (total_screens / phys_pages)
            or (ds:readSetting("yanllsama_screen_ratio") or 1.0)
        local cur_phys = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, ds)
            or creToPhysRatio(self.ui:getCurrentPage(), ratio, phys_pages)
        local pct = Math.round(100 * cur_phys / phys_pages)
        local remaining = math.max(0, phys_pages - cur_phys)
        local avg_sec = (self.avg_time and self.avg_time > 0) and self.avg_time or 0
        local pages_per_hour = (avg_sec > 0) and math.floor((3600 / avg_sec) + 0.5) or 0
        local est_left_str = (avg_sec > 0 and remaining > 0)
            and datetime.secondsToClockDuration(dur_fmt, remaining * avg_sec, false)
            or _("N/A")
        local avg_str = (avg_sec > 0)
            and datetime.secondsToClockDuration(dur_fmt, avg_sec, false)
            or _("N/A")

        table.insert(kv_pairs, { L("Physical / Screen Pages"), string.format("%d / %d", phys_pages, total_screens) })
        table.insert(kv_pairs, { L("Screen Ratio"), string.format(L("%.2f screens/page"), ratio), separator = true })
        table.insert(kv_pairs, { L("Current Physical Page"), string.format("%d / %d (%d%%)", cur_phys, phys_pages, pct) })
        table.insert(kv_pairs, { L("Remaining Pages & Time"), string.format(L("%d p. · %s"), remaining, est_left_str) })
        if pages_per_hour > 0 then
            table.insert(kv_pairs, { L("Reading Speed"), string.format(L("%s/page · %d p./hr"), avg_str, pages_per_hour) })
        else
            table.insert(kv_pairs, { L("Reading Speed"), avg_str })
        end
        local forecast_str, speed_cmp_str = self:getReadingForecastAndComparison(remaining, avg_sec)
        if forecast_str then
            table.insert(kv_pairs, { L("Estimated Finish Date"), forecast_str })
        end
        if speed_cmp_str then
            table.insert(kv_pairs, { L("Speed vs. Library"), speed_cmp_str })
        end
        local goal_target_ts = tonumber(ds:readSetting("yanllsama_book_goal_target_ts"))
        if goal_target_ts and goal_target_ts > 0 and remaining > 0 then
            local days_left = math.max(1, math.ceil((goal_target_ts - os.time()) / 86400))
            local p_per_day = math.max(1, math.ceil(remaining / days_left))
            table.insert(kv_pairs, {
                L("Book Finish Goal"),
                string.format(L("%d p./day · %d d left"), p_per_day, days_left),
            })
        end
        if #kv_pairs > 0 then
            kv_pairs[#kv_pairs].separator = true
        end
    else
        table.insert(kv_pairs, { L("Physical / Screen Pages"), string.format("- / %d", total_screens), separator = true })
    end

    local locked = isFontLocked(self.ui)
    local locked_sz = ds:readSetting("yanllsama_locked_font_size")
    local lock_txt = locked
        and (locked_sz and string.format(L("Locked (%.1f pt)"), tonumber(locked_sz)) or L("Locked"))
        or L("Unlocked")
    if isFullLayoutLocked(self.ui) then
        lock_txt = lock_txt .. " + " .. L("Full Layout")
    end
    table.insert(kv_pairs, { L("Font Size Lock"), lock_txt })

    if Theme.isCalibrationEnabled() then
        local off = getActivePageOffset(ds)
        table.insert(kv_pairs, { L("Calibration Offset"), string.format("%+d", off) })
    end

    if Theme.isDailyGoalEnabled() then
        local goal = Theme.getDailyGoalPages()
        local read_today = self:getTodayPhysicalPagesRead()
        local g_pct = math.min(999, Math.round(100 * read_today / goal))
        table.insert(kv_pairs, { L("Daily Physical Page Goal"), string.format(L("%d / %d p. (%d%%)"), read_today, goal, g_pct), separator = true })
    end

    if phys_pages then
        table.insert(kv_pairs, {
            L("Chapter Lengths (Physical Pages)") .. " " .. more_arrow,
            L("Open"),
            callback = function()
                self:showChapterLengths()
            end,
        })
    end

    local ok_bb, Blitbuffer = pcall(require, "ffi/blitbuffer")
    local ok_dev, Device = pcall(require, "device")
    local ok_geom, Geom = pcall(require, "ui/geometry")
    local ok_ges, GestureRange = pcall(require, "ui/gesturerange")
    local ok_font, Font = pcall(require, "ui/font")
    local ok_size, Size = pcall(require, "ui/size")
    local ok_fc, FrameContainer = pcall(require, "ui/widget/container/framecontainer")
    local ok_ic, InputContainer = pcall(require, "ui/widget/container/inputcontainer")
    local ok_cc, CenterContainer = pcall(require, "ui/widget/container/centercontainer")
    local ok_lc, LeftContainer = pcall(require, "ui/widget/container/leftcontainer")
    local ok_rc, RightContainer = pcall(require, "ui/widget/container/rightcontainer")
    local ok_hg, HorizontalGroup = pcall(require, "ui/widget/horizontalgroup")
    local ok_hs, HorizontalSpan = pcall(require, "ui/widget/horizontalspan")
    local ok_vg, VerticalGroup = pcall(require, "ui/widget/verticalgroup")
    local ok_vs, VerticalSpan = pcall(require, "ui/widget/verticalspan")
    local ok_lw, LineWidget = pcall(require, "ui/widget/linewidget")
    local ok_tw, TextWidget = pcall(require, "ui/widget/textwidget")
    local ok_w, Widget = pcall(require, "ui/widget/widget")

    if not (ok_bb and ok_dev and Device and Device.screen and ok_geom and ok_ges
        and ok_font and ok_size and ok_fc and ok_ic and ok_cc and ok_lc and ok_rc
        and ok_hg and ok_hs and ok_vg and ok_vs and ok_lw and ok_tw and ok_w) then
        UIManager:show(KeyValuePage:new{
            title = L("Physical Page Sync Summary"),
            value_overflow_align = "right",
            kv_pairs = kv_pairs,
        })
        return
    end

    local Screen = Device.screen
    local pal = Theme.getPalette()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local thin_b = math.max(1, Size.border.thin or 1)
    local card_w = math.max(Screen:scaleBySize(300), math.min(math.floor(sw * 0.78), Screen:scaleBySize(560)))
    local card_max_h = math.floor(sh * 0.62)
    local pad_h = Screen:scaleBySize(18)
    local pad_v = Screen:scaleBySize(14)
    local inner_w = card_w - 2 * pad_h - 2 * math.max(2, thin_b)

    local modal = nil
    local function closeModal()
        if modal then
            UIManager:close(modal)
            modal = nil
        end
    end

    local function makeCardTap(content, on_tap)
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
            TapSummaryBtn = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return box.dimen end,
                },
            },
        }
        function box:onTapSummaryBtn()
            if type(on_tap) == "function" then on_tap() end
            return true
        end
        return box
    end

    -- 1. Header: Title + Status Badge + Close (✕) pill
    local is_synced = sync_enabled and phys_pages and phys_pages > 0
    local badge_bg = is_synced
        and ((pal and pal.is_color and pal.success_soft_bg) or Blitbuffer.COLOR_BLACK)
        or ((pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE)
    local badge_border = is_synced
        and ((pal and pal.success) or Blitbuffer.COLOR_BLACK)
        or ((pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY)
    local badge_fg = is_synced
        and ((pal and pal.is_color and pal.success) or Blitbuffer.COLOR_WHITE)
        or ((pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY)

    local status_badge = FrameContainer:new{
        background = badge_bg,
        color = badge_border,
        bordersize = thin_b,
        radius = Screen:scaleBySize(9),
        padding_left = Screen:scaleBySize(9),
        padding_right = Screen:scaleBySize(9),
        padding_top = Screen:scaleBySize(2),
        padding_bottom = Screen:scaleBySize(2),
        TextWidget:new{
            text = mode_text,
            face = Font:getFace("smallinfofontbold", 12),
            fgcolor = badge_fg,
            max_width = math.floor(inner_w * 0.45),
        },
    }

    local close_btn_sz = Screen:scaleBySize(28)
    local close_x_btn = makeCardTap(FrameContainer:new{
        background = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE,
        color = (pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY,
        bordersize = thin_b,
        radius = Screen:scaleBySize(9),
        padding = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = close_btn_sz, h = close_btn_sz },
            TextWidget:new{
                text = "✕",
                face = Font:getFace("smallinfofontbold", 14),
                fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
            },
        },
    }, closeModal)

    local header_title_w = math.max(100, inner_w - close_x_btn:getSize().w - Screen:scaleBySize(10))
    local header_left = VerticalGroup:new{
        align = "left",
        TextWidget:new{
            text = L("Physical Page Sync Summary"),
            face = Font:getFace("cfont", 18),
            bold = true,
            fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
            max_width = header_title_w,
        },
        VerticalSpan:new{ width = Screen:scaleBySize(4) },
        status_badge,
    }
    local hdr_h = math.max(header_left:getSize().h, close_x_btn:getSize().h)
    local header_row = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = inner_w - close_x_btn:getSize().w, h = hdr_h },
            header_left,
        },
        RightContainer:new{
            dimen = Geom:new{ w = close_x_btn:getSize().w, h = hdr_h },
            close_x_btn,
        },
    }

    local body_vg = VerticalGroup:new{
        align = "left",
        header_row,
        VerticalSpan:new{ width = Screen:scaleBySize(10) },
    }

    -- 2. Hero Progress Card (when physical page count is configured)
    if phys_pages and phys_pages > 0 then
        local ratio = (total_screens > 0) and (total_screens / phys_pages)
            or (ds:readSetting("yanllsama_screen_ratio") or 1.0)
        local cur_phys = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, ds)
            or creToPhysRatio(self.ui:getCurrentPage(), ratio, phys_pages)
        local pct = math.max(0, math.min(100, Math.round(100 * cur_phys / phys_pages)))
        local remaining = math.max(0, phys_pages - cur_phys)
        local avg_sec = (self.avg_time and self.avg_time > 0) and self.avg_time or 0
        local pages_per_hour = (avg_sec > 0) and math.floor((3600 / avg_sec) + 0.5) or 0
        local est_left_str = (avg_sec > 0 and remaining > 0)
            and datetime.secondsToClockDuration(dur_fmt, remaining * avg_sec, false)
            or _("N/A")

        local hero_pad = Screen:scaleBySize(12)
        local hero_inner_w = inner_w - 2 * hero_pad - 2 * thin_b
        local bar_h = math.max(8, Screen:scaleBySize(9))
        local frac = math.max(0, math.min(1, cur_phys / math.max(1, phys_pages)))

        local MiniProgressBar = Widget:extend{}
        function MiniProgressBar:getSize()
            return Geom:new{ w = hero_inner_w, h = bar_h }
        end
        function MiniProgressBar:paintTo(bb, x, y)
            local track_c = (pal and pal.track_bg) or Blitbuffer.COLOR_LIGHT_GRAY
            local fill_c = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
            Theme.paintPill(bb, x, y, hero_inner_w, bar_h, track_c)
            local fw = math.floor(hero_inner_w * frac + 0.5)
            if fw > 0 then
                Theme.paintPill(bb, x, y, math.max(bar_h, math.min(hero_inner_w, fw)), bar_h, fill_c)
            end
        end

        local hero_left_txt = TextWidget:new{
            text = string.format("%d / %d", cur_phys, phys_pages),
            face = Font:getFace("cfont", 20),
            bold = true,
            fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
        }
        local hero_right_txt = TextWidget:new{
            text = string.format("%d%%", pct),
            face = Font:getFace("cfont", 19),
            bold = true,
            fgcolor = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
        }
        local top_h = math.max(hero_left_txt:getSize().h, hero_right_txt:getSize().h)
        local hero_top = HorizontalGroup:new{
            align = "center",
            LeftContainer:new{
                dimen = Geom:new{ w = hero_inner_w - hero_right_txt:getSize().w, h = top_h },
                hero_left_txt,
            },
            RightContainer:new{
                dimen = Geom:new{ w = hero_right_txt:getSize().w, h = top_h },
                hero_right_txt,
            },
        }

        local sub_parts = { string.format(L("%d p. · %s"), remaining, est_left_str) }
        if pages_per_hour > 0 then
            table.insert(sub_parts, string.format("%d %s", pages_per_hour, L("p./hr") or "p./hr"))
        end
        local hero_sub = TextWidget:new{
            text = table.concat(sub_parts, "   |   "),
            face = Font:getFace("smallinfofont", 13),
            fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
            max_width = hero_inner_w,
        }

        local hero_card = FrameContainer:new{
            background = (pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_WHITE,
            color = (pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY,
            bordersize = thin_b,
            radius = Screen:scaleBySize(12),
            padding_left = hero_pad,
            padding_right = hero_pad,
            padding_top = Screen:scaleBySize(9),
            padding_bottom = Screen:scaleBySize(9),
            VerticalGroup:new{
                align = "left",
                hero_top,
                VerticalSpan:new{ width = Screen:scaleBySize(6) },
                MiniProgressBar:new{},
                VerticalSpan:new{ width = Screen:scaleBySize(6) },
                hero_sub,
            },
        }
        table.insert(body_vg, hero_card)
        table.insert(body_vg, VerticalSpan:new{ width = Screen:scaleBySize(8) })
    end

    -- 3. Clean Two-Column Metric Rows (skip rows already shown in Header/Hero or action row)
    local skip_keys = {
        [L("Sync Status")] = true,
        [L("Current Physical Page")] = true,
        [L("Remaining Pages & Time")] = true,
    }
    local display_rows = {}
    for _, kv in ipairs(kv_pairs) do
        if type(kv) == "table" and not kv.callback and not skip_keys[kv[1]] then
            table.insert(display_rows, kv)
        end
    end

    local row_h = Screen:scaleBySize(26)
    local left_col_w = math.floor(inner_w * 0.48)
    local right_col_w = inner_w - left_col_w
    local used_h = body_vg:getSize().h + Screen:scaleBySize(64) -- reserve for footer + padding
    local max_rows_h = math.max(row_h * 2, card_max_h - used_h)
    local shown_h = 0

    for idx, kv in ipairs(display_rows) do
        if shown_h + row_h > max_rows_h then
            break
        end
        local row_wg = HorizontalGroup:new{
            align = "center",
            LeftContainer:new{
                dimen = Geom:new{ w = left_col_w, h = row_h },
                TextWidget:new{
                    text = tostring(kv[1] or ""),
                    face = Font:getFace("smallinfofont", 14),
                    fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                    max_width = left_col_w - Screen:scaleBySize(8),
                },
            },
            RightContainer:new{
                dimen = Geom:new{ w = right_col_w, h = row_h },
                TextWidget:new{
                    text = tostring(kv[2] or ""),
                    face = Font:getFace("smallinfofontbold", 14),
                    fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
                    max_width = right_col_w,
                },
            },
        }
        table.insert(body_vg, row_wg)
        shown_h = shown_h + row_h
        if idx < #display_rows and (shown_h + row_h <= max_rows_h) then
            table.insert(body_vg, LineWidget:new{
                background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
                dimen = Geom:new{ w = inner_w, h = 1 },
            })
            shown_h = shown_h + 1
        end
    end

    -- 4. Footer Action Row (Clean full-width Close button; Chapter Lengths moved to bottom tab)
    table.insert(body_vg, VerticalSpan:new{ width = Screen:scaleBySize(10) })
    local footer_h = Screen:scaleBySize(38)
    local footer_row = makeCardTap(FrameContainer:new{
        background = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
        color = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
        bordersize = thin_b,
        radius = Screen:scaleBySize(10),
        padding = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = inner_w - 2 * thin_b, h = footer_h - 2 * thin_b },
            TextWidget:new{
                text = _("Close"),
                face = Font:getFace("smallinfofontbold", 14),
                fgcolor = Blitbuffer.COLOR_WHITE,
                max_width = inner_w - Screen:scaleBySize(16),
            },
        },
    }, closeModal)
    table.insert(body_vg, footer_row)
    -- CRITICAL: reset cached _size/_offsets after dynamically inserting rows & footer into VerticalGroup
    if type(body_vg.resetLayout) == "function" then
        pcall(body_vg.resetLayout, body_vg)
    end
    body_vg._size = nil
    body_vg._offsets = {}
    body_vg:getSize()

    local card_frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
        bordersize = math.max(2, Screen:scaleBySize(2)),
        radius = Screen:scaleBySize(16),
        padding_left = pad_h,
        padding_right = pad_h,
        padding_top = pad_v,
        padding_bottom = pad_v,
        body_vg,
    }

    local SummaryModal = InputContainer:extend{
        modal = true,
        covers_fullscreen = false,
    }
    function SummaryModal:init()
        self.dimen = Screen:getSize()
        self.card_frame = card_frame
        self[1] = CenterContainer:new{
            dimen = self.dimen,
            card_frame,
        }
        self.ges_events = {
            TapOutsideSummary = {
                GestureRange:new{
                    ges = "tap",
                    range = self.dimen,
                },
            },
        }
    end
    function SummaryModal:onShow()
        UIManager:setDirty(self, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
        return true
    end
    function SummaryModal:onCloseWidget()
        UIManager:setDirty(nil, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
    end
    function SummaryModal:onTapOutsideSummary(_, ges)
        if ges and ges.pos and self.card_frame and self.card_frame.dimen
            and ges.pos:notIntersectWith(self.card_frame.dimen) then
            UIManager:close(self)
            return true
        end
        return false
    end
    function SummaryModal:onClose()
        UIManager:close(self)
        return true
    end

    modal = SummaryModal:new{}
    UIManager:show(modal)
end


function ReaderStatistics:showAdvancedSettingsDialog(page_idx)
    local ok_bb, Blitbuffer = pcall(require, "ffi/blitbuffer")
    local ok_dev, Device = pcall(require, "device")
    local ok_geom, Geom = pcall(require, "ui/geometry")
    local ok_ges, GestureRange = pcall(require, "ui/gesturerange")
    local ok_font, Font = pcall(require, "ui/font")
    local ok_size, Size = pcall(require, "ui/size")
    local ok_fc, FrameContainer = pcall(require, "ui/widget/container/framecontainer")
    local ok_ic, InputContainer = pcall(require, "ui/widget/container/inputcontainer")
    local ok_cc, CenterContainer = pcall(require, "ui/widget/container/centercontainer")
    local ok_lc, LeftContainer = pcall(require, "ui/widget/container/leftcontainer")
    local ok_rc, RightContainer = pcall(require, "ui/widget/container/rightcontainer")
    local ok_hg, HorizontalGroup = pcall(require, "ui/widget/horizontalgroup")
    local ok_hs, HorizontalSpan = pcall(require, "ui/widget/horizontalspan")
    local ok_vg, VerticalGroup = pcall(require, "ui/widget/verticalgroup")
    local ok_vs, VerticalSpan = pcall(require, "ui/widget/verticalspan")
    local ok_lw, LineWidget = pcall(require, "ui/widget/linewidget")
    local ok_tw, TextWidget = pcall(require, "ui/widget/textwidget")
    local ok_w, Widget = pcall(require, "ui/widget/widget")
    if not (ok_bb and ok_dev and Device and Device.screen and ok_geom and ok_ges
        and ok_font and ok_size and ok_fc and ok_ic and ok_cc and ok_lc and ok_rc
        and ok_hg and ok_hs and ok_vg and ok_vs and ok_lw and ok_tw and ok_w) then
        return
    end

    local Screen = Device.screen
    local pal = Theme.getPalette()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local thin_b = math.max(1, Size.border.thin or 1)
    local card_w = math.max(Screen:scaleBySize(320), math.min(math.floor(sw * 0.84), Screen:scaleBySize(580)))
    local pad_h = Screen:scaleBySize(18)
    local pad_v = Screen:scaleBySize(14)
    local inner_w = card_w - 2 * pad_h - 2 * math.max(2, thin_b)

    local all_items = {}
    local ds_cur = self.ui and self.ui.doc_settings
    local doc_cur = self.document
    local has_setup_done = (ds_cur and getActivePhysicalPages(ds_cur) ~= nil) or false
    if ds_cur and doc_cur and (not isFixedLayoutDocument(doc_cur)) and (not has_setup_done) then
        table.insert(all_items, {
            kind = "action",
            label = L("Start Setup Wizard"),
            value_func = function() return L("Start") end,
            callback = function()
                self:startOnboardingWizardManual()
            end,
        })
    end

    local default_items = {
        {
            kind = "toggle",
            label = L("Page Navigation Strip"),
            get = function() return Theme.isNavStripEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_nav_strip_enabled", not Theme.isNavStripEnabled())
            end,
        },
        {
            kind = "toggle",
            label = L("Chapter Ticks on Navigation Bar"),
            get = function() return Theme.isNavChapterTicksEnabled() end,
            enabled_func = function() return Theme.isNavStripEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_nav_chapter_ticks", not Theme.isNavChapterTicksEnabled())
            end,
        },
        {
            kind = "toggle",
            label = L("Modern Bottom Menu Style"),
            get = function() return Theme.isModernBottomTabsEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_modern_bottom_tabs", not Theme.isModernBottomTabsEnabled())
            end,
        },
        {
            kind = "toggle",
            color_only = true,
            label = L("Soft Color Accents (Color Screens)"),
            get = function() return Theme.isSoftColorThemeEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_soft_color_theme", not Theme.isSoftColorThemeEnabled())
            end,
        },
        {
            kind = "color_swatches",
            color_only = true,
            label = L("Accent Color"),
            enabled_func = function() return Theme.isSoftColorThemeEnabled() end,
        },
        {
            kind = "toggle",
            label = L("Full Layout Lock (Margins & Line Spacing)"),
            get = function() return Theme.isFullLayoutLockEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_full_layout_lock", not Theme.isFullLayoutLockEnabled())
            end,
        },
        {
            kind = "toggle",
            label = L("Page Edge Marker (Overlap Indicator)"),
            get = function() return Theme.isOverlapMarkerEnabled() end,
            toggle = function()
                self:applyOverlapMarkerPreference(not Theme.isOverlapMarkerEnabled())
            end,
        },
        {
            kind = "toggle",
            label = L("Setup Wizard on New Books"),
            get = function() return Theme.isWizardEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_wizard_enabled", not Theme.isWizardEnabled())
            end,
        },
        {
            kind = "action",
            label = L("Skip Short Books Under"),
            value_func = function()
                local ms = Theme.getWizardMinScreens()
                return (ms <= 0) and L("Off") or string.format("%d", ms)
            end,
            enabled_func = function() return Theme.isWizardEnabled() end,
            callback = function() self:promptSetWizardMinScreens() end,
        },
        {
            kind = "toggle",
            label = L("Shared Book Page Memory"),
            get = function() return Theme.isCatalogEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_catalog_enabled", not Theme.isCatalogEnabled())
            end,
        },
        {
            kind = "toggle",
            label = L("Enable Calibration / Page Offset"),
            get = function() return Theme.isCalibrationEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_enable_calibration", not Theme.isCalibrationEnabled())
                if self.view and type(self.view.refresh) == "function" then self.view:refresh() end
                UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
            end,
        },
        {
            kind = "toggle",
            label = L("Daily Physical Page Goal"),
            get = function() return Theme.isDailyGoalEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_daily_goal_enabled", not Theme.isDailyGoalEnabled())
            end,
        },
        {
            kind = "action",
            label = L("Daily Goal Target"),
            value_func = function() return string.format("%d", Theme.getDailyGoalPages()) end,
            enabled_func = function() return Theme.isDailyGoalEnabled() end,
            callback = function() self:promptSetDailyGoalPages() end,
        },
        {
            kind = "toggle",
            label = L("Book Finish Goal"),
            get = function()
                local ds = self.ui and self.ui.doc_settings
                local d = ds and tonumber(ds:readSetting("yanllsama_book_goal_days"))
                return d ~= nil and d > 0
            end,
            enabled_func = function()
                return self.ui and self.ui.doc_settings and getActivePhysicalPages(self.ui.doc_settings) ~= nil
            end,
            toggle = function()
                local ds = self.ui and self.ui.doc_settings
                if not ds then return end
                local cur_d = tonumber(ds:readSetting("yanllsama_book_goal_days"))
                if cur_d and cur_d > 0 then
                    ds:delSetting("yanllsama_book_goal_days")
                    ds:delSetting("yanllsama_book_goal_target_ts")
                else
                    ds:saveSetting("yanllsama_book_goal_days", 7)
                    ds:saveSetting("yanllsama_book_goal_target_ts", os.time() + (7 * 86400))
                end
            end,
        },
        {
            kind = "action",
            label = L("Book Finish Goal Days"),
            value_func = function()
                local ds = self.ui and self.ui.doc_settings
                local d = ds and tonumber(ds:readSetting("yanllsama_book_goal_days"))
                return (d and d > 0) and tostring(math.floor(d)) or "-"
            end,
            enabled_func = function()
                local ds = self.ui and self.ui.doc_settings
                local d = ds and tonumber(ds:readSetting("yanllsama_book_goal_days"))
                return ds ~= nil and getActivePhysicalPages(ds) ~= nil and d ~= nil and d > 0
            end,
            callback = function()
                armReturnToPpsTab(self.ui)
                self:promptSetBookFinishGoal()
            end,
        },
        {
            kind = "toggle",
            label = L("Smart Idle Screen Filter"),
            get = function() return Theme.isIdleScreenFilterEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_idle_screen_filter", not Theme.isIdleScreenFilterEnabled())
            end,
        },
        {
            kind = "toggle",
            label = L("End-of-Session Summary Card"),
            get = function() return Theme.isSessionSummaryEnabled() end,
            toggle = function()
                Theme.saveGlobalSetting("yanllsama_pps_session_summary_enabled", not Theme.isSessionSummaryEnabled())
            end,
        },
    }
    local has_color_hw = (type(Theme.hasColorHardware) == "function" and Theme.hasColorHardware()) or false
    for _, item in ipairs(default_items) do
        if (not item.color_only) or has_color_hw then
            table.insert(all_items, item)
        end
    end

    local row_h = Screen:scaleBySize(38)
    local max_list_h = math.max(row_h * 5, math.floor(sh * 0.62) - Screen:scaleBySize(110))
    local per_page = math.max(5, math.floor(max_list_h / (row_h + 1)))
    local total_pages = math.max(1, math.ceil(#all_items / per_page))
    local cur_page = math.max(1, math.min(total_pages, tonumber(page_idx) or 1))

    local stats_ui = self.ui
    local modal = nil
    local switching_adv_page = false
    local function closeModal()
        if modal then
            UIManager:close(modal)
            modal = nil
        end
    end
    local function reopenPage(p)
        switching_adv_page = true
        closeModal()
        self:showAdvancedSettingsDialog(p)
    end

    local adv_tap_seq = 0
    local function makeTap(content, on_tap, enabled)
        adv_tap_seq = adv_tap_seq + 1
        local ev_name = "TapAdvItem_" .. tostring(adv_tap_seq)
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
            [ev_name] = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return box.dimen end,
                },
            },
        }
        box["on" .. ev_name] = function()
            if enabled ~= false and type(on_tap) == "function" then
                on_tap()
            end
            return true
        end
        return box
    end

    local AdvIosSwitch = Widget:extend{ is_on = false, enabled = true }
    function AdvIosSwitch:init()
        self.width = Screen:scaleBySize(46)
        self.height = Screen:scaleBySize(24)
        self.dimen = Geom:new{ w = self.width, h = self.height }
    end
    function AdvIosSwitch:getSize() return self.dimen end
    function AdvIosSwitch:paintTo(bb, x, y)
        local w, h = self.width, self.height
        local bw = math.max(1, Screen:scaleBySize(2))
        local pad = math.max(2, Screen:scaleBySize(3))
        local kr = math.max(4, math.floor(h / 2) - pad)
        local cy = y + math.floor(h / 2)
        local on_col = (pal and pal.success) or Blitbuffer.COLOR_BLACK
        local off_border = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK
        local off_bg = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE
        local off_knob = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY
        local dis_col = (pal and pal.disabled_text) or Blitbuffer.COLOR_GRAY
        if not self.enabled then
            Theme.paintPill(bb, x, y, w, h, dis_col)
            Theme.paintPill(bb, x + bw, y + bw, w - 2 * bw, h - 2 * bw, Blitbuffer.COLOR_WHITE)
            local cx = self.is_on and (x + w - pad - kr) or (x + bw + pad + kr)
            Theme.paintCircle(bb, cx, cy, kr, dis_col)
        elseif self.is_on then
            Theme.paintPill(bb, x, y, w, h, on_col)
            Theme.paintCircle(bb, x + w - pad - kr, cy, kr, Blitbuffer.COLOR_WHITE)
        else
            Theme.paintPill(bb, x, y, w, h, off_border)
            Theme.paintPill(bb, x + bw, y + bw, w - 2 * bw, h - 2 * bw, off_bg)
            Theme.paintCircle(bb, x + bw + pad + kr, cy, kr, off_knob)
        end
    end

    -- Header
    local close_sz = Screen:scaleBySize(28)
    local close_x = makeTap(FrameContainer:new{
        background = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE,
        color = (pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY,
        bordersize = thin_b,
        radius = Screen:scaleBySize(9),
        padding = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = close_sz, h = close_sz },
            TextWidget:new{
                text = "✕",
                face = Font:getFace("smallinfofontbold", 14),
                fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
            },
        },
    }, closeModal, true)

    local title_wg = TextWidget:new{
        text = L("Advanced Settings"),
        face = Font:getFace("cfont", 18),
        bold = true,
        fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
        max_width = inner_w - close_x:getSize().w - Screen:scaleBySize(10),
    }
    local hdr_h = math.max(title_wg:getSize().h, close_x:getSize().h)
    local header_row = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = inner_w - close_x:getSize().w, h = hdr_h },
            title_wg,
        },
        RightContainer:new{
            dimen = Geom:new{ w = close_x:getSize().w, h = hdr_h },
            close_x,
        },
    }

    local adv_vg = VerticalGroup:new{
        align = "left",
        header_row,
        VerticalSpan:new{ width = Screen:scaleBySize(8) },
        LineWidget:new{
            background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
            dimen = Geom:new{ w = inner_w, h = 1 },
        },
    }

    local start_i = (cur_page - 1) * per_page + 1
    local end_i = math.min(#all_items, start_i + per_page - 1)
    for idx = start_i, end_i do
        local it = all_items[idx]
        local is_en = (type(it.enabled_func) ~= "function") or it.enabled_func()
        local right_wg
        if it.kind == "toggle" then
            right_wg = AdvIosSwitch:new{ is_on = it.get(), enabled = is_en }
        elseif it.kind == "color_swatches" then
            local active_id = Theme.getSoftColorPresetId()
            local sw_sz = Screen:scaleBySize(22)
            local sw_gap = Screen:scaleBySize(7)
            local sw_row = HorizontalGroup:new{ align = "center" }
            for p_i, preset in ipairs(Theme.COLOR_PRESETS or {}) do
                local is_sel = (preset.id == active_id)
                local col = Blitbuffer.COLOR_DARK_GRAY
                if type(Blitbuffer.colorFromString) == "function" then
                    local ok_c, c = pcall(Blitbuffer.colorFromString, preset.accent)
                    if ok_c and c then col = c end
                end
                local SwatchDot = Widget:extend{}
                function SwatchDot:getSize() return Geom:new{ w = sw_sz, h = sw_sz } end
                function SwatchDot:paintTo(bb, x, y)
                    local r = math.floor(sw_sz / 2)
                    local cx, cy = x + r, y + r
                    local draw_col = is_en and col or Blitbuffer.COLOR_LIGHT_GRAY
                    if is_sel then
                        Theme.paintCircle(bb, cx, cy, r, is_en and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_GRAY)
                        Theme.paintCircle(bb, cx, cy, math.max(3, r - 2), Blitbuffer.COLOR_WHITE)
                        Theme.paintCircle(bb, cx, cy, math.max(3, r - 4), draw_col)
                    else
                        Theme.paintCircle(bb, cx, cy, math.max(3, r - 1), draw_col)
                    end
                end
                table.insert(sw_row, makeTap(SwatchDot:new{}, function()
                    Theme.setSoftColorPresetId(preset.id)
                    reopenPage(cur_page)
                end, is_en))
                if p_i < #(Theme.COLOR_PRESETS or {}) then
                    table.insert(sw_row, HorizontalSpan:new{ width = sw_gap })
                end
            end
            right_wg = sw_row
        else
            local v_txt = it.value_func() .. " ▸"
            right_wg = FrameContainer:new{
                background = (pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_WHITE,
                color = is_en and ((pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY) or Blitbuffer.COLOR_LIGHT_GRAY,
                bordersize = thin_b,
                radius = Screen:scaleBySize(8),
                padding_left = Screen:scaleBySize(9),
                padding_right = Screen:scaleBySize(9),
                padding_top = Screen:scaleBySize(3),
                padding_bottom = Screen:scaleBySize(3),
                TextWidget:new{
                    text = v_txt,
                    face = Font:getFace("smallinfofontbold", 13),
                    fgcolor = is_en and ((pal and pal.accent) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_GRAY,
                },
            }
        end
        local rw = right_wg:getSize().w
        local row_wg = HorizontalGroup:new{
            align = "center",
            LeftContainer:new{
                dimen = Geom:new{ w = inner_w - rw, h = row_h },
                TextWidget:new{
                    text = it.label,
                    face = Font:getFace("smallinfofont", 15),
                    fgcolor = is_en and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_GRAY,
                    max_width = inner_w - rw - Screen:scaleBySize(10),
                },
            },
            RightContainer:new{
                dimen = Geom:new{ w = rw, h = row_h },
                right_wg,
            },
        }
        local tap_row
        if it.kind == "color_swatches" then
            tap_row = row_wg
        else
            tap_row = makeTap(row_wg, function()
                if it.kind == "toggle" then
                    it.toggle()
                    reopenPage(cur_page)
                elseif type(it.callback) == "function" then
                    switching_adv_page = true
                    closeModal()
                    it.callback()
                end
            end, is_en)
        end
        table.insert(adv_vg, tap_row)
        if idx < end_i then
            table.insert(adv_vg, LineWidget:new{
                background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
                dimen = Geom:new{ w = inner_w, h = 1 },
            })
        end
    end

    -- Footer (Pagination + Close)
    table.insert(adv_vg, VerticalSpan:new{ width = Screen:scaleBySize(10) })
    local foot_h = Screen:scaleBySize(34)
    local function makeFootBtn(txt, w, is_primary, enabled, cb)
        local bg = is_primary and ((pal and pal.accent) or Blitbuffer.COLOR_BLACK)
            or ((pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE)
        local bc = is_primary and bg
            or (enabled and ((pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY) or Blitbuffer.COLOR_LIGHT_GRAY)
        local fg = is_primary and Blitbuffer.COLOR_WHITE
            or (enabled and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_GRAY)
        return makeTap(FrameContainer:new{
            background = bg,
            color = bc,
            bordersize = thin_b,
            radius = Screen:scaleBySize(9),
            padding = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = w - 2 * thin_b, h = foot_h - 2 * thin_b },
                TextWidget:new{
                    text = txt,
                    face = Font:getFace("smallinfofontbold", 14),
                    fgcolor = fg,
                },
            },
        }, cb, enabled)
    end

    if total_pages > 1 then
        local gap = Screen:scaleBySize(8)
        local nav_w = Screen:scaleBySize(44)
        local close_w = math.floor(inner_w * 0.34)
        local page_lbl_w = math.max(50, inner_w - 2 * nav_w - close_w - 3 * gap)
        local footer_row = HorizontalGroup:new{
            align = "center",
            makeFootBtn("‹", nav_w, false, cur_page > 1, function() reopenPage(cur_page - 1) end),
            HorizontalSpan:new{ width = gap },
            CenterContainer:new{
                dimen = Geom:new{ w = page_lbl_w, h = foot_h },
                TextWidget:new{
                    text = string.format("%d / %d", cur_page, total_pages),
                    face = Font:getFace("smallinfofont", 14),
                    fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                },
            },
            HorizontalSpan:new{ width = gap },
            makeFootBtn("›", nav_w, false, cur_page < total_pages, function() reopenPage(cur_page + 1) end),
            HorizontalSpan:new{ width = gap },
            makeFootBtn(_("Close"), close_w, true, true, closeModal),
        }
        table.insert(adv_vg, footer_row)
    else
        table.insert(adv_vg, makeFootBtn(_("Close"), inner_w, true, true, closeModal))
    end

    adv_vg._size = nil
    adv_vg._offsets = {}
    adv_vg:getSize()

    local card_frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
        bordersize = math.max(2, Screen:scaleBySize(2)),
        radius = Screen:scaleBySize(16),
        padding_left = pad_h,
        padding_right = pad_h,
        padding_top = pad_v,
        padding_bottom = pad_v,
        adv_vg,
    }

    local AdvModal = InputContainer:extend{ modal = true, covers_fullscreen = false }
    function AdvModal:init()
        self.dimen = Screen:getSize()
        self.card_frame = card_frame
        self[1] = CenterContainer:new{ dimen = self.dimen, card_frame }
        self.ges_events = {
            TapOutsideAdv = { GestureRange:new{ ges = "tap", range = self.dimen } },
        }
    end
    function AdvModal:onShow()
        UIManager:setDirty(self, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
        return true
    end
    function AdvModal:onCloseWidget()
        UIManager:setDirty(nil, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
        if not switching_adv_page and stats_ui then
            UIManager:tickAfterNext(function()
                reopenPpsBottomTab(stats_ui)
            end)
        end
    end
    function AdvModal:onTapOutsideAdv(_, ges)
        if ges and ges.pos and self.card_frame and self.card_frame.dimen
            and ges.pos:notIntersectWith(self.card_frame.dimen) then
            UIManager:close(self)
            return true
        end
        return false
    end
    function AdvModal:onClose()
        UIManager:close(self)
        return true
    end

    modal = AdvModal:new{}
    UIManager:show(modal)
end

function ReaderStatistics:showSessionSummaryModal(sess_pages, sess_time, book_title, cur_phys, phys_pages)
    local ok_bb, Blitbuffer = pcall(require, "ffi/blitbuffer")
    local ok_dev, Device = pcall(require, "device")
    local ok_geom, Geom = pcall(require, "ui/geometry")
    local ok_ges, GestureRange = pcall(require, "ui/gesturerange")
    local ok_font, Font = pcall(require, "ui/font")
    local ok_size, Size = pcall(require, "ui/size")
    local ok_fc, FrameContainer = pcall(require, "ui/widget/container/framecontainer")
    local ok_ic, InputContainer = pcall(require, "ui/widget/container/inputcontainer")
    local ok_cc, CenterContainer = pcall(require, "ui/widget/container/centercontainer")
    local ok_lc, LeftContainer = pcall(require, "ui/widget/container/leftcontainer")
    local ok_rc, RightContainer = pcall(require, "ui/widget/container/rightcontainer")
    local ok_hg, HorizontalGroup = pcall(require, "ui/widget/horizontalgroup")
    local ok_hs, HorizontalSpan = pcall(require, "ui/widget/horizontalspan")
    local ok_vg, VerticalGroup = pcall(require, "ui/widget/verticalgroup")
    local ok_vs, VerticalSpan = pcall(require, "ui/widget/verticalspan")
    local ok_lw, LineWidget = pcall(require, "ui/widget/linewidget")
    local ok_tw, TextWidget = pcall(require, "ui/widget/textwidget")
    local ok_w, Widget = pcall(require, "ui/widget/widget")

    local g_settings = _G.G_reader_settings
    local dur_fmt = (g_settings and g_settings:readSetting("duration_format", "classic")) or "classic"
    local dur_str = datetime.secondsToClockDuration(dur_fmt, sess_time, true)
    local avg_sec = math.floor(sess_time / math.max(1, sess_pages) + 0.5)
    local avg_str = datetime.secondsToClockDuration(dur_fmt, avg_sec, true)

    if not (ok_bb and ok_dev and Device and Device.screen and ok_geom and ok_ges
        and ok_font and ok_size and ok_fc and ok_ic and ok_cc and ok_lc and ok_rc
        and ok_hg and ok_hs and ok_vg and ok_vs and ok_lw and ok_tw and ok_w) then
        UIManager:show(InfoMessage:new{
            text = string.format(L("Session Summary\n%d pages · %s · Avg %s/page"), sess_pages, dur_str, avg_str),
        })
        return
    end

    local Screen = Device.screen
    local pal = Theme.getPalette()
    local sw = Screen:getWidth()
    local thin_b = math.max(1, Size.border.thin or 1)
    local card_w = math.max(Screen:scaleBySize(310), math.min(math.floor(sw * 0.84), Screen:scaleBySize(540)))
    local pad_h = Screen:scaleBySize(20)
    local pad_v = Screen:scaleBySize(18)
    local inner_w = card_w - 2 * pad_h - 2 * math.max(2, thin_b)

    local modal = nil
    local function closeModal()
        if modal then
            UIManager:close(modal)
            modal = nil
        end
    end

    local vg = VerticalGroup:new{ align = "center" }

    -- 1. Top Pill Badge
    local badge_bg = (pal and pal.is_color and pal.success_soft_bg) or Blitbuffer.COLOR_BLACK
    local badge_border = (pal and pal.success) or Blitbuffer.COLOR_BLACK
    local badge_fg = (pal and pal.is_color and pal.success) or Blitbuffer.COLOR_WHITE
    local top_badge = FrameContainer:new{
        background = badge_bg,
        color = badge_border,
        bordersize = thin_b,
        radius = Screen:scaleBySize(10),
        padding_left = Screen:scaleBySize(12),
        padding_right = Screen:scaleBySize(12),
        padding_top = Screen:scaleBySize(4),
        padding_bottom = Screen:scaleBySize(4),
        TextWidget:new{
            text = L("Reading Session Complete"),
            face = Font:getFace("smallinfofontbold", 12),
            fgcolor = badge_fg,
            max_width = inner_w - Screen:scaleBySize(24),
        },
    }
    table.insert(vg, top_badge)
    table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(10) })

    -- 2. Book Title
    if type(book_title) == "string" and book_title ~= "" then
        table.insert(vg, TextWidget:new{
            text = book_title,
            face = Font:getFace("cfont", 18),
            bold = true,
            fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
            max_width = inner_w,
        })
        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(14) })
    end

    -- 3. Three Modern Stat Metric Boxes
    local gap = Screen:scaleBySize(8)
    local box_w = math.floor((inner_w - 2 * gap) / 3)
    local box_h = Screen:scaleBySize(64)

    local function buildStatBox(value_txt, label_txt, is_accent)
        local bg = is_accent
            and ((pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_WHITE)
            or ((pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE)
        local bc = is_accent
            and ((pal and pal.accent) or Blitbuffer.COLOR_BLACK)
            or ((pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY)
        local val_col = is_accent
            and ((pal and pal.accent) or Blitbuffer.COLOR_BLACK)
            or ((pal and pal.text) or Blitbuffer.COLOR_BLACK)
        return FrameContainer:new{
            background = bg,
            color = bc,
            bordersize = thin_b,
            radius = Screen:scaleBySize(12),
            padding = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = box_w - 2 * thin_b, h = box_h - 2 * thin_b },
                VerticalGroup:new{
                    align = "center",
                    TextWidget:new{
                        text = value_txt,
                        face = Font:getFace("cfont", 17),
                        bold = true,
                        fgcolor = val_col,
                        max_width = box_w - Screen:scaleBySize(10),
                    },
                    VerticalSpan:new{ width = Screen:scaleBySize(3) },
                    TextWidget:new{
                        text = label_txt,
                        face = Font:getFace("smallinfofont", 11),
                        fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                        max_width = box_w - Screen:scaleBySize(10),
                    },
                },
            },
        }
    end

    local metrics_row = HorizontalGroup:new{
        align = "center",
        buildStatBox(tostring(sess_pages), L("Pages Read"), true),
        HorizontalSpan:new{ width = gap },
        buildStatBox(dur_str, L("Duration"), false),
        HorizontalSpan:new{ width = gap },
        buildStatBox(avg_str, L("Avg. Pace"), false),
    }
    table.insert(vg, metrics_row)

    -- 4. Optional Book Progress Strip
    if phys_pages and phys_pages > 0 and cur_phys and cur_phys > 0 then
        local pct = math.max(0, math.min(100, Math.round(100 * cur_phys / phys_pages)))
        local frac = math.max(0, math.min(1, cur_phys / phys_pages))
        local bar_h = math.max(7, Screen:scaleBySize(8))
        local prog_pad = Screen:scaleBySize(12)
        local prog_inner_w = inner_w - 2 * prog_pad - 2 * thin_b

        local SessProgBar = Widget:extend{}
        function SessProgBar:getSize() return Geom:new{ w = prog_inner_w, h = bar_h } end
        function SessProgBar:paintTo(bb, x, y)
            local track_c = (pal and pal.track_bg) or Blitbuffer.COLOR_LIGHT_GRAY
            local fill_c = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
            Theme.paintPill(bb, x, y, prog_inner_w, bar_h, track_c)
            local fw = math.floor(prog_inner_w * frac + 0.5)
            if fw > 0 then
                Theme.paintPill(bb, x, y, math.max(bar_h, math.min(prog_inner_w, fw)), bar_h, fill_c)
            end
        end

        local left_lbl = TextWidget:new{
            text = L("Book Progress"),
            face = Font:getFace("smallinfofont", 12),
            fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
        }
        local right_lbl = TextWidget:new{
            text = string.format("%d / %d · %%%d", cur_phys, phys_pages, pct),
            face = Font:getFace("smallinfofontbold", 12),
            fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
        }
        local lbl_h = math.max(left_lbl:getSize().h, right_lbl:getSize().h)

        table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(12) })
        table.insert(vg, FrameContainer:new{
            background = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE,
            color = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
            bordersize = thin_b,
            radius = Screen:scaleBySize(11),
            padding_left = prog_pad,
            padding_right = prog_pad,
            padding_top = Screen:scaleBySize(8),
            padding_bottom = Screen:scaleBySize(9),
            VerticalGroup:new{
                align = "left",
                HorizontalGroup:new{
                    align = "center",
                    LeftContainer:new{
                        dimen = Geom:new{ w = prog_inner_w - right_lbl:getSize().w, h = lbl_h },
                        left_lbl,
                    },
                    RightContainer:new{
                        dimen = Geom:new{ w = right_lbl:getSize().w, h = lbl_h },
                        right_lbl,
                    },
                },
                VerticalSpan:new{ width = Screen:scaleBySize(6) },
                SessProgBar:new{},
            },
        })
    end

    -- 5. Prominent Close Button (does NOT auto-close!)
    table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(16) })
    local close_h = Screen:scaleBySize(42)
    local close_frame = FrameContainer:new{
        background = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
        color = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
        bordersize = thin_b,
        radius = Screen:scaleBySize(11),
        padding = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = inner_w - 2 * thin_b, h = close_h - 2 * thin_b },
            TextWidget:new{
                text = _("Close"),
                face = Font:getFace("cfont", 15),
                bold = true,
                fgcolor = Blitbuffer.COLOR_WHITE,
            },
        },
    }
    local close_box = InputContainer:new{ close_frame }
    local csz = close_frame:getSize()
    close_box.dimen = Geom:new{ x = 0, y = 0, w = csz.w, h = csz.h }
    local orig_cp = close_box.paintTo
    function close_box:paintTo(bb, x, y)
        self.dimen.x = x
        self.dimen.y = y
        return orig_cp(self, bb, x, y)
    end
    close_box.ges_events = {
        TapSessClose = {
            GestureRange:new{
                ges = "tap",
                range = function() return close_box.dimen end,
            },
        },
    }
    function close_box:onTapSessClose()
        closeModal()
        return true
    end
    table.insert(vg, close_box)

    vg._size = nil
    vg._offsets = {}
    vg:getSize()

    local card_frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
        bordersize = math.max(2, Screen:scaleBySize(2)),
        radius = Screen:scaleBySize(18),
        padding_left = pad_h,
        padding_right = pad_h,
        padding_top = pad_v,
        padding_bottom = pad_v,
        vg,
    }

    local SessModal = InputContainer:extend{ modal = true, covers_fullscreen = false }
    function SessModal:init()
        self.dimen = Screen:getSize()
        self.card_frame = card_frame
        self[1] = CenterContainer:new{ dimen = self.dimen, card_frame }
    end
    function SessModal:onShow()
        UIManager:setDirty(self, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
        return true
    end
    function SessModal:onCloseWidget()
        UIManager:setDirty(nil, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
    end
    function SessModal:onClose()
        UIManager:close(self)
        return true
    end

    modal = SessModal:new{}
    UIManager:show(modal)
end

-- =============================================================================
-- Modern Minimalist Chapter Lengths Card (Scrubber-Index aesthetic, centered)
-- =============================================================================
function ReaderStatistics:showChapterLengths(page_idx)
    if isFixedLayoutDocument(self.document) then return end
    local phys_pages = getActivePhysicalPages(self.ui and self.ui.doc_settings)
    if not phys_pages or phys_pages <= 0 then
        UIManager:show(InfoMessage:new{
            text = L("Enter a physical page count first to use this feature."),
            timeout = 3,
        })
        return
    end
    local toc_mod = self.ui and self.ui.toc
    if toc_mod and type(toc_mod.fillToc) == "function" then
        pcall(function() toc_mod:fillToc() end)
    end
    local toc = toc_mod and toc_mod.toc
    if type(toc) ~= "table" or #toc == 0 then
        UIManager:show(InfoMessage:new{
            text = L("No Table of Contents found for this book."),
            timeout = 3,
        })
        return
    end

    local ok_bb, Blitbuffer = pcall(require, "ffi/blitbuffer")
    local ok_dev, Device = pcall(require, "device")
    local ok_geom, Geom = pcall(require, "ui/geometry")
    local ok_ges, GestureRange = pcall(require, "ui/gesturerange")
    local ok_font, Font = pcall(require, "ui/font")
    local ok_size, Size = pcall(require, "ui/size")
    local ok_fc, FrameContainer = pcall(require, "ui/widget/container/framecontainer")
    local ok_ic, InputContainer = pcall(require, "ui/widget/container/inputcontainer")
    local ok_cc, CenterContainer = pcall(require, "ui/widget/container/centercontainer")
    local ok_lc, LeftContainer = pcall(require, "ui/widget/container/leftcontainer")
    local ok_rc, RightContainer = pcall(require, "ui/widget/container/rightcontainer")
    local ok_hg, HorizontalGroup = pcall(require, "ui/widget/horizontalgroup")
    local ok_hs, HorizontalSpan = pcall(require, "ui/widget/horizontalspan")
    local ok_vg, VerticalGroup = pcall(require, "ui/widget/verticalgroup")
    local ok_vs, VerticalSpan = pcall(require, "ui/widget/verticalspan")
    local ok_lw, LineWidget = pcall(require, "ui/widget/linewidget")
    local ok_tw, TextWidget = pcall(require, "ui/widget/textwidget")
    local ok_w, Widget = pcall(require, "ui/widget/widget")
    if not (ok_bb and ok_dev and Device and Device.screen and ok_geom and ok_ges
        and ok_font and ok_size and ok_fc and ok_ic and ok_cc and ok_lc and ok_rc
        and ok_hg and ok_hs and ok_vg and ok_vs and ok_lw and ok_tw and ok_w) then
        return
    end

    local cre_to_phys = getBookMapPageConverters(self.ui, phys_pages)
    local offset = getActivePageOffset(self.ui.doc_settings)
    local cur_phys = getPagemapPhysicalPage(self.ui.pagemap, phys_pages, self.ui.doc_settings)
        or creToPhysRatio(self.ui:getCurrentPage(), self.ui.doc_settings:readSetting("yanllsama_screen_ratio") or 1.0, phys_pages)
    local avg_sec = (self.avg_time and self.avg_time > 0) and self.avg_time or 60
    local g_settings = _G.G_reader_settings
    local dur_fmt = (g_settings and g_settings:readSetting("duration_format", "classic")) or "classic"

    local chapters = {}
    local active_ch_idx = 1
    for i, item in ipairs(toc) do
        local start_cre = item.page or 1
        local start_phys = math.max(1, math.min(phys_pages, cre_to_phys(start_cre) + offset))
        local next_item = toc[i + 1]
        local end_phys
        if next_item and next_item.page then
            local next_phys = math.max(1, math.min(phys_pages, cre_to_phys(next_item.page) + offset))
            end_phys = math.max(start_phys, next_phys - 1)
        else
            end_phys = phys_pages
        end
        local ch_len = math.max(1, end_phys - start_phys + 1)
        local est_str = datetime.secondsToClockDuration(dur_fmt, ch_len * avg_sec, true)
        local is_done = (cur_phys > end_phys)
        local is_cur = (cur_phys >= start_phys and cur_phys <= end_phys)
        if is_cur then active_ch_idx = i end
        local indent = string.rep("  ", math.max(0, (item.depth or 1) - 1))
        local prefix = is_done and "✓ " or (is_cur and "▸ " or "")
        table.insert(chapters, {
            title = indent .. prefix .. (item.title or ("#" .. i)),
            meta = string.format(L("%d p. (%d–%d) · %s"), ch_len, start_phys, end_phys, est_str),
            start_cre = start_cre,
            is_cur = is_cur,
            is_done = is_done,
        })
    end

    local Screen = Device.screen
    local pal = Theme.getPalette()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local outer_b = math.max(2, Screen:scaleBySize(2))
    local card_w = math.max(Screen:scaleBySize(320), math.min(math.floor(sw * 0.86), Screen:scaleBySize(600)))
    local card_max_h = math.floor(sh * 0.78)
    local pad_h = Screen:scaleBySize(18)
    local pad_v = Screen:scaleBySize(14)
    local inner_w = card_w - 2 * pad_h - 2 * outer_b

    local row_h = Screen:scaleBySize(40)
    local hdr_reserve = Screen:scaleBySize(56)
    local foot_reserve = Screen:scaleBySize(40)
    local per_page = math.max(5, math.floor((card_max_h - 2 * pad_v - hdr_reserve - foot_reserve) / (row_h + 1)))
    local total_pages = math.max(1, math.ceil(#chapters / per_page))
    local default_page = math.max(1, math.min(total_pages, math.ceil(active_ch_idx / per_page)))
    local cur_page = math.max(1, math.min(total_pages, tonumber(page_idx) or default_page))

    local modal = nil
    local tap_seq = 0
    local function closeModal()
        if modal then
            UIManager:close(modal)
            modal = nil
        end
    end

    local function makeTap(content, on_tap, enabled)
        tap_seq = tap_seq + 1
        local ev = "TapChLen_" .. tostring(tap_seq)
        local sz = content:getSize()
        local box = InputContainer:new{ content }
        box.dimen = Geom:new{ x = 0, y = 0, w = sz.w, h = sz.h }
        local orig_p = box.paintTo
        function box:paintTo(bb, x, y)
            self.dimen.x = x
            self.dimen.y = y
            return orig_p(self, bb, x, y)
        end
        box.ges_events = {
            [ev] = { GestureRange:new{ ges = "tap", range = function() return box.dimen end } },
        }
        box["on" .. ev] = function()
            if enabled ~= false and type(on_tap) == "function" then on_tap() end
            return true
        end
        return box
    end

    local function makeMinimalIconBtn(kind, w, h, sz, col, cb, enabled)
        local Ic = Widget:extend{}
        function Ic:getSize() return Geom:new{ w = w, h = h } end
        function Ic:paintTo(bb, x, y)
            if Theme and Theme.paintMinimalIcon then
                Theme.paintMinimalIcon(bb, kind, x + math.floor(w / 2), y + math.floor(h / 2), sz, col)
            end
        end
        return makeTap(Ic:new{}, cb, enabled)
    end

    -- 1. Header (Book Title + Subtitle on left, frameless crisp ✕ on right)
    local props = (self.document and type(self.document.getProps) == "function") and self.document:getProps() or {}
    local book_title = (type(props.title) == "string" and props.title ~= "") and props.title or L("Chapter Lengths")
    local book_author = (type(props.authors) == "string" and props.authors ~= "")
        and (props.authors:match("^([^\n]+)") or props.authors)
        or L("Chapter Lengths (Physical Pages)")

    local close_w = Screen:scaleBySize(34)
    local close_h = Screen:scaleBySize(34)
    local close_btn = makeMinimalIconBtn("close", close_w, close_h, Screen:scaleBySize(16), (pal and pal.text) or Blitbuffer.COLOR_BLACK, closeModal, true)
    local title_w = math.max(120, inner_w - close_w - Screen:scaleBySize(8))

    local hdr_left = VerticalGroup:new{
        align = "left",
        TextWidget:new{
            text = book_title,
            face = Font:getFace("cfont", 18),
            bold = true,
            fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
            max_width = title_w,
        },
        VerticalSpan:new{ width = Screen:scaleBySize(2) },
        TextWidget:new{
            text = string.format("%s  ·  %d %s", book_author, phys_pages, L("p.") or "p."),
            face = Font:getFace("smallinfofont", 12),
            fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
            max_width = title_w,
        },
    }
    local hdr_h = math.max(hdr_left:getSize().h, close_h)
    local header_row = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{ dimen = Geom:new{ w = inner_w - close_w, h = hdr_h }, hdr_left },
        RightContainer:new{ dimen = Geom:new{ w = close_w, h = hdr_h }, close_btn },
    }

    local vg = VerticalGroup:new{
        align = "left",
        header_row,
        VerticalSpan:new{ width = Screen:scaleBySize(8) },
        LineWidget:new{
            background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
            dimen = Geom:new{ w = inner_w, h = 1 },
        },
        VerticalSpan:new{ width = Screen:scaleBySize(4) },
    }

    -- 2. Chapter Rows (Active chapter highlighted in crisp high-contrast dark/accent pill like Scrubber Index!)
    local s_i = (cur_page - 1) * per_page + 1
    local e_i = math.min(#chapters, s_i + per_page - 1)
    local meta_w = math.floor(inner_w * 0.42)
    local name_w = inner_w - meta_w - Screen:scaleBySize(20)

    for idx = s_i, e_i do
        local ch = chapters[idx]
        local row_bg = ch.is_cur and ((pal and pal.accent) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_WHITE
        local name_fg = ch.is_cur and Blitbuffer.COLOR_WHITE
            or (ch.is_done and ((pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY) or ((pal and pal.text) or Blitbuffer.COLOR_BLACK))
        local meta_fg = ch.is_cur and Blitbuffer.COLOR_WHITE or ((pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY)

        local row_frame = FrameContainer:new{
            background = row_bg,
            bordersize = 0,
            radius = ch.is_cur and Screen:scaleBySize(9) or 0,
            padding_left = Screen:scaleBySize(8),
            padding_right = Screen:scaleBySize(8),
            padding_top = 0,
            padding_bottom = 0,
            HorizontalGroup:new{
                align = "center",
                LeftContainer:new{
                    dimen = Geom:new{ w = name_w, h = row_h },
                    TextWidget:new{
                        text = ch.title,
                        face = Font:getFace(ch.is_cur and "smallinfofontbold" or "smallinfofont", 14),
                        fgcolor = name_fg,
                        max_width = name_w - Screen:scaleBySize(6),
                    },
                },
                RightContainer:new{
                    dimen = Geom:new{ w = meta_w, h = row_h },
                    TextWidget:new{
                        text = ch.meta,
                        face = Font:getFace(ch.is_cur and "smallinfofontbold" or "smallinfofont", 12),
                        fgcolor = meta_fg,
                        max_width = meta_w,
                    },
                },
            },
        }
        table.insert(vg, makeTap(row_frame, function()
            closeModal()
            if self.ui and self.ui.link and type(self.ui.link.addCurrentLocationToStack) == "function" then
                self.ui.link:addCurrentLocationToStack()
            end
            if self.ui then
                self.ui:handleEvent(Event:new("GotoPage", ch.start_cre))
            end
        end, true))

        if idx < e_i and not ch.is_cur then
            table.insert(vg, LineWidget:new{
                background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
                dimen = Geom:new{ w = inner_w, h = 1 },
            })
        end
    end

    -- 3. Minimalist Dot-Pagination Footer (‹   • • ● • •  2/5   ›)
    table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(8) })
    table.insert(vg, LineWidget:new{
        background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
        dimen = Geom:new{ w = inner_w, h = 1 },
    })
    table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })

    local foot_h = Screen:scaleBySize(32)
    local nav_w = Screen:scaleBySize(44)
    local dots_w = math.max(80, inner_w - 2 * nav_w)

    local dots_str = ""
    if total_pages <= 11 then
        local d = {}
        for p = 1, total_pages do
            table.insert(d, (p == cur_page) and "●" or "•")
        end
        dots_str = table.concat(d, " ")
    else
        dots_str = string.format("%d / %d", cur_page, total_pages)
    end

    local prev_col = (cur_page > 1) and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_LIGHT_GRAY
    local next_col = (cur_page < total_pages) and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_LIGHT_GRAY
    local foot_row = HorizontalGroup:new{
        align = "center",
        makeMinimalIconBtn("prev", nav_w, foot_h, Screen:scaleBySize(16), prev_col, function()
            if cur_page > 1 then
                closeModal()
                self:showChapterLengths(cur_page - 1)
            end
        end, cur_page > 1),
        CenterContainer:new{
            dimen = Geom:new{ w = dots_w, h = foot_h },
            TextWidget:new{
                text = dots_str,
                face = Font:getFace("smallinfofontbold", 13),
                fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
            },
        },
        makeMinimalIconBtn("next", nav_w, foot_h, Screen:scaleBySize(16), next_col, function()
            if cur_page < total_pages then
                closeModal()
                self:showChapterLengths(cur_page + 1)
            end
        end, cur_page < total_pages),
    }
    table.insert(vg, foot_row)

    vg._size = nil
    vg._offsets = {}
    vg:getSize()

    local card_frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
        bordersize = outer_b,
        radius = Screen:scaleBySize(16),
        padding_left = pad_h,
        padding_right = pad_h,
        padding_top = pad_v,
        padding_bottom = pad_v,
        vg,
    }

    local ChModal = InputContainer:extend{ modal = true, covers_fullscreen = false }
    function ChModal:init()
        self.dimen = Screen:getSize()
        self.card_frame = card_frame
        self[1] = CenterContainer:new{ dimen = self.dimen, card_frame }
        self.ges_events = {
            TapOutsideCh = { GestureRange:new{ ges = "tap", range = self.dimen } },
            SwipeCh = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
    function ChModal:onShow()
        UIManager:setDirty(self, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
        return true
    end
    function ChModal:onSwipeCh(_, ges)
        if not ges or total_pages <= 1 then return false end
        if ges.direction == "west" and cur_page < total_pages then
            closeModal()
            self:showChapterLengths(cur_page + 1)
            return true
        elseif ges.direction == "east" and cur_page > 1 then
            closeModal()
            self:showChapterLengths(cur_page - 1)
            return true
        end
        return false
    end
    function ChModal:onTapOutsideCh(_, ges)
        if ges and ges.pos and self.card_frame and self.card_frame.dimen
            and ges.pos:notIntersectWith(self.card_frame.dimen) then
            closeModal()
            return true
        end
        return false
    end
    function ChModal:onClose()
        UIManager:close(self)
        return true
    end
    function ChModal:onCloseWidget()
        UIManager:setDirty(nil, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
    end

    modal = ChModal:new{}
    UIManager:show(modal)
end


end

return {
    attach = attach,
}
