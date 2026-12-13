--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/ui_bottom.lua
    Modern Bottom Menu UI, KOReader standard tab styling + iOS binary switches,
    modern tab bar, and super page navigation strip.
--]]--

local function installModernBottomMenuUI(deps)
    local Theme = deps.Theme
    local PagePreview = deps.PagePreview
    local L = deps.L
    local Event = deps.Event
    local UIManager = deps.UIManager
    local datetime = deps.datetime
    local logger = deps.logger
    local _ = deps._
    local getCurrentReaderUI = deps.getCurrentReaderUI
    local isFixedLayoutDocument = deps.isFixedLayoutDocument
    local isFontLocked = deps.isFontLocked
    local getActivePageOffset = deps.getActivePageOffset
    local getPagemapPhysicalPage = deps.getPagemapPhysicalPage
    local creToPhysRatio = deps.creToPhysRatio
    local getBookMapPageConverters = deps.getBookMapPageConverters

    local ok_cd, ConfigDialog = pcall(require, "ui/widget/configdialog")
    if not ok_cd or not ConfigDialog or ConfigDialog._yanllsama_orig_update then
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
    local ok_bc, BottomContainer = pcall(require, "ui/widget/container/bottomcontainer")
    local ok_hg, HorizontalGroup = pcall(require, "ui/widget/horizontalgroup")
    local ok_hs, HorizontalSpan = pcall(require, "ui/widget/horizontalspan")
    local ok_vg, VerticalGroup = pcall(require, "ui/widget/verticalgroup")
    local ok_vs, VerticalSpan = pcall(require, "ui/widget/verticalspan")
    local ok_lw, LineWidget = pcall(require, "ui/widget/linewidget")
    local ok_tw, TextWidget = pcall(require, "ui/widget/textwidget")
    local ok_iw, IconWidget = pcall(require, "ui/widget/iconwidget")
    local ok_w, Widget = pcall(require, "ui/widget/widget")

    if not (ok_bb and ok_dev and Device and Device.screen and ok_geom and ok_ges
        and ok_font and ok_size and ok_fc and ok_ic and ok_cc and ok_lc and ok_rc
        and ok_bc and ok_hg and ok_hs and ok_vg and ok_vs and ok_lw and ok_tw and ok_iw and ok_w) then
        return
    end

    local Screen = Device.screen

    -- iOS-style e-ink crisp pill switch (supports soft color accents on color screens)
    local PpsIosToggle = Widget:extend{
        is_on = false,
        enabled = true,
        theme = nil,
    }

    function PpsIosToggle:init()
        self.height = self.height or Screen:scaleBySize(28)
        self.width = self.width or Screen:scaleBySize(54)
        self._border = math.max(1, Screen:scaleBySize(2))
        self._pad = math.max(2, Screen:scaleBySize(3))
        self._knob_r = math.max(4, math.floor(self.height / 2) - self._pad)
        self.dimen = Geom:new{ w = self.width, h = self.height }
    end

    function PpsIosToggle:getSize()
        return self.dimen
    end

    function PpsIosToggle:paintTo(bb, x, y)
        self.dimen.x = x
        self.dimen.y = y
        local w = self.width
        local h = self.height
        local kr = self._knob_r
        local pad = self._pad
        local bw = self._border
        local cy = y + math.floor(h / 2)
        local pal = self.theme or Theme.getPalette()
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

    local function makeTapBox(content_widget, on_tap, enabled, on_hold)
        local sz = content_widget:getSize()
        local box = InputContainer:new{
            content_widget,
        }
        box.dimen = Geom:new{ x = 0, y = 0, w = sz.w, h = sz.h }
        local orig_paint = box.paintTo
        function box:paintTo(bb, x, y)
            self.dimen.x = x
            self.dimen.y = y
            return orig_paint(self, bb, x, y)
        end
        box.ges_events = {
            TapPpsItem = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return box.dimen end,
                },
            },
        }
        function box:onTapPpsItem()
            if enabled ~= false and type(on_tap) == "function" then
                on_tap()
            end
            return true
        end
        if type(on_hold) == "function" then
            box.ges_events.HoldPpsItem = {
                GestureRange:new{
                    ges = "hold",
                    range = function() return box.dimen end,
                },
            }
            function box:onHoldPpsItem()
                if enabled ~= false then
                    on_hold()
                end
                return true
            end
        end
        return box
    end

    local function getNavChapterInfo(ui, is_phys_mode, total_pages, cur_page)
        if not ui or not ui.toc then return nil, nil end
        local toc_mod = ui.toc
        if type(toc_mod.fillToc) == "function" and (type(toc_mod.toc) ~= "table" or #toc_mod.toc == 0) then
            pcall(toc_mod.fillToc, toc_mod)
        end
        local toc = toc_mod.toc
        if type(toc) ~= "table" or #toc == 0 then return nil, nil end

        local cre_to_phys = nil
        local offset = 0
        if is_phys_mode and ui.doc_settings then
            cre_to_phys = getBookMapPageConverters(ui, total_pages)
            offset = getActivePageOffset(ui.doc_settings)
        end

        local starts = {}
        local seen = {}
        for _, item in ipairs(toc) do
            if item and item.page then
                local p = is_phys_mode
                    and math.max(1, math.min(total_pages, cre_to_phys(item.page) + offset))
                    or math.max(1, math.min(total_pages, tonumber(item.page) or 1))
                if not seen[p] then
                    seen[p] = true
                    table.insert(starts, { page = p, title = item.title or "" })
                end
            end
        end
        if #starts == 0 then return nil, nil end
        table.sort(starts, function(a, b) return a.page < b.page end)

        local ticks = {}
        if total_pages > 1 then
            for _, st in ipairs(starts) do
                if st.page > 1 and st.page < total_pages then
                    table.insert(ticks, (st.page - 1) / (total_pages - 1))
                end
            end
        end

        local cur_idx = 1
        for i, st in ipairs(starts) do
            if st.page <= cur_page then
                cur_idx = i
            else
                break
            end
        end
        local start_p = starts[cur_idx].page
        local end_p = (starts[cur_idx + 1] and math.max(start_p, starts[cur_idx + 1].page - 1)) or total_pages
        local prev_p = (cur_idx > 1) and starts[cur_idx - 1].page or 1
        if cur_page > start_p then
            -- If deep inside a chapter, holding -10 jumps to the start of current chapter first
            prev_p = start_p
        end
        local next_p = starts[cur_idx + 1] and starts[cur_idx + 1].page or nil

        return ticks, {
            start_page = start_p,
            end_page = end_p,
            prev_start_page = prev_p,
            next_start_page = next_p,
            title = starts[cur_idx].title,
        }
    end

    local function jumpToNavPage(ui, target_page, is_phys_mode, total_pages)
        if not ui or not total_pages or total_pages <= 0 then return end
        local clamped = math.max(1, math.min(total_pages, math.floor(target_page + 0.5)))
        local cre_page = clamped
        if is_phys_mode and ui.doc_settings then
            local offset = getActivePageOffset(ui.doc_settings)
            local raw_target = math.max(1, math.min(total_pages, clamped - offset))
            local _, phys_to_cre = getBookMapPageConverters(ui, total_pages)
            cre_page = phys_to_cre(raw_target)
        end
        if ui.link and type(ui.link.addCurrentLocationToStack) == "function" then
            pcall(ui.link.addCurrentLocationToStack, ui.link)
        end
        ui:handleEvent(Event:new("GotoPage", cre_page))
    end

    -- Modern e-ink touchable navigation progress bar (scrubber) with chapter tick marks
    local PpsNavScrubber = InputContainer:extend{
        current_page = 1,
        total_pages = 1,
        bar_width = 400,
        bar_height = 30,
        chapter_ticks = nil,
        on_jump = nil,
    }

    function PpsNavScrubber:init()
        self.bar_height = self.bar_height or Screen:scaleBySize(28)
        self.track_h = math.max(4, Screen:scaleBySize(5))
        self.knob_r = math.max(8, Screen:scaleBySize(10))
        self.dimen = Geom:new{ w = self.bar_width, h = self.bar_height }
        self.ges_events = {
            TapNavBar = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return self.dimen end,
                },
            },
            PanReleaseNavBar = {
                GestureRange:new{
                    ges = "pan_release",
                    range = function() return self.dimen end,
                },
            },
        }
    end

    function PpsNavScrubber:getSize()
        return self.dimen
    end

    function PpsNavScrubber:_posToPage(pos)
        if not pos or not pos.x or not self.dimen or self.dimen.w <= 0 then return nil end
        local pad = self.knob_r
        local usable_w = math.max(1, self.dimen.w - 2 * pad)
        local rel_x = pos.x - (self.dimen.x or 0) - pad
        local frac = math.max(0, math.min(1, rel_x / usable_w))
        if self.total_pages <= 1 then return 1 end
        return math.max(1, math.min(self.total_pages, math.floor(1 + frac * (self.total_pages - 1) + 0.5)))
    end

    function PpsNavScrubber:onTapNavBar(_, ges)
        -- Single tap on the bottom nav strip opens Live Page Preview at the CURRENT reading page
        -- (prevents accidental jumps to random pages like 549 when tapping the bar to open preview!)
        if type(self.on_open_current) == "function" then
            self.on_open_current()
        elseif type(self.on_jump) == "function" and ges and ges.pos then
            local target = self:_posToPage(ges.pos)
            if target then self.on_jump(target) end
        end
        return true
    end

    function PpsNavScrubber:onPanReleaseNavBar(_, ges)
        if type(self.on_jump) == "function" and ges and ges.pos then
            local target = self:_posToPage(ges.pos)
            if target then self.on_jump(target) end
        end
        return true
    end

    function PpsNavScrubber:paintTo(bb, x, y)
        self.dimen.x = x
        self.dimen.y = y
        local w = self.bar_width
        local h = self.bar_height
        local kr = self.knob_r
        local th = self.track_h
        local cy = y + math.floor(h / 2)
        local ty = cy - math.floor(th / 2)
        local pad = kr
        local usable_w = math.max(1, w - 2 * pad)
        local frac = (self.total_pages > 1)
            and math.max(0, math.min(1, (self.current_page - 1) / (self.total_pages - 1)))
            or 0
        local knob_x = x + pad + math.floor(frac * usable_w + 0.5)

        local pal = self.theme or Theme.getPalette()
        local track_col = (pal and pal.track_bg) or Blitbuffer.COLOR_LIGHT_GRAY
        local fill_col = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
        local tick_unfilled = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY

        -- Full track (soft pill)
        Theme.paintPill(bb, x + pad, ty, usable_w, th, track_col)
        -- Filled track (accent pill)
        local fill_w = math.max(th, knob_x - (x + pad))
        if frac > 0 then
            Theme.paintPill(bb, x + pad, ty, math.min(usable_w, fill_w), th, fill_col)
        end
        -- Chapter tick marks along the navigation track
        if type(self.chapter_ticks) == "table" and #self.chapter_ticks > 0 then
            local tick_w = math.max(1, Screen:scaleBySize(2))
            local tick_ext = math.max(2, Screen:scaleBySize(3))
            local tick_h = th + 2 * tick_ext
            local tick_y = ty - tick_ext
            for _, t_frac in ipairs(self.chapter_ticks) do
                if t_frac > 0 and t_frac < 1 then
                    local tx = x + pad + math.floor(t_frac * usable_w + 0.5)
                    if math.abs(tx - knob_x) > (kr + 2) then
                        local tick_col = (t_frac <= frac) and Blitbuffer.COLOR_WHITE or tick_unfilled
                        bb:paintRect(tx, tick_y, tick_w, tick_h, tick_col)
                    end
                end
            end
        end
        -- Crisp circular knob (accent ring + white center)
        Theme.paintCircle(bb, knob_x, cy, kr, fill_col)
        Theme.paintCircle(bb, knob_x, cy, math.max(2, kr - math.max(2, Screen:scaleBySize(3))), Blitbuffer.COLOR_WHITE)
    end

    -- Crisp vector eye icon painted directly onto Blitbuffer (for Page Preview button)
    local PpsEyeIcon = Widget:extend{
        size = 18,
        fgcolor = Blitbuffer.COLOR_BLACK,
    }
    function PpsEyeIcon:init()
        self.dimen = Geom:new{ w = self.size, h = self.size }
    end
    function PpsEyeIcon:getSize()
        return self.dimen
    end
    function PpsEyeIcon:paintTo(bb, x, y)
        local s = self.size
        local cx = x + math.floor(s / 2)
        local cy = y + math.floor(s / 2)
        local col = self.fgcolor or Blitbuffer.COLOR_BLACK
        local half_w = math.max(5, math.floor(s * 0.44))
        local half_h = math.max(3, math.floor(s * 0.26))
        local stroke = math.max(1, math.floor(s / 10))
        -- Almond eye contour (upper & lower parabolic arcs)
        for dx = -half_w, half_w do
            local t = dx / half_w
            local dy = math.floor(half_h * (1 - t * t) + 0.5)
            bb:paintRect(cx + dx, cy - dy, 1, stroke, col)
            bb:paintRect(cx + dx, cy + dy - stroke + 1, 1, stroke, col)
        end
        -- Pupil circle in the center
        local pupil_r = math.max(2, math.floor(s * 0.16))
        Theme.paintCircle(bb, cx, cy, pupil_r, col)
    end

    local function buildModernPpsPanel(config_dialog)
        local ui = (config_dialog and config_dialog.ui) or getCurrentReaderUI()
        local doc_settings = ui and ui.doc_settings
        local is_fixed = ui and isFixedLayoutDocument(ui.document) or false
        local sync_setting = doc_settings and doc_settings:readSetting("yanllsama_sync_enabled")
        local sync_on = (not is_fixed) and (sync_setting ~= false)
        local phys_pages = doc_settings and tonumber(doc_settings:readSetting("yanllsama_physical_pages"))
        local has_phys = sync_on and phys_pages and phys_pages > 0
        local font_locked = sync_on and isFontLocked(ui) or false
        local ratio = doc_settings and tonumber(doc_settings:readSetting("yanllsama_screen_ratio"))
        local use_embedded = doc_settings and doc_settings:readSetting("yanllsama_use_embedded_pagemap") == true
        local locked_font_sz = doc_settings and tonumber(doc_settings:readSetting("yanllsama_locked_font_size"))

        local pal = Theme.getPalette()
        local screen_w = Screen:getWidth()
        local h_pad = Screen:scaleBySize(18)
        local inner_w = math.max(200, screen_w - 2 * h_pad)
        local corner_r = Screen:scaleBySize(10)
        local row_gap = Screen:scaleBySize(8)
        local thin_border = math.max(1, Size.border.thin or 1)

        local function refreshDialog()
            if config_dialog and type(config_dialog.update) == "function" then
                local screen_w = Screen:getWidth()
                local screen_h = Screen:getHeight()
                local old_h = 0
                if config_dialog.dialog_frame then
                    local od = config_dialog.dialog_frame.dimen
                    local osz = type(config_dialog.dialog_frame.getSize) == "function" and config_dialog.dialog_frame:getSize()
                    old_h = math.max((od and od.h) or 0, (osz and osz.h) or 0)
                end
                config_dialog:update()
                local new_h = 0
                if config_dialog.dialog_frame then
                    local nsz = type(config_dialog.dialog_frame.getSize) == "function" and config_dialog.dialog_frame:getSize()
                    local nd = config_dialog.dialog_frame.dimen
                    new_h = math.max((nd and nd.h) or 0, (nsz and nsz.h) or 0)
                end
                local max_h = math.max(old_h, new_h)
                local dirty_rect = (max_h > 0)
                    and Geom:new{
                        x = 0,
                        y = math.max(0, screen_h - max_h),
                        w = screen_w,
                        h = math.min(screen_h, max_h),
                    }
                    or nil
                -- Refresh through "all" over exact screen-bottom union of old & new heights:
                -- guarantees header + nav bar paint immediately when expanding, and leaves zero ghosting when collapsing.
                UIManager:setDirty("all", function()
                    return "partial", dirty_rect
                end)
            end
        end

        local function getAaTabHeight(cd)
            if cd and cd._pps_aa_panel_h and cd._pps_aa_panel_h > 0 then
                return cd._pps_aa_panel_h
            end
            if _G._yanllsama_aa_panel_h and _G._yanllsama_aa_panel_h > 0 then
                return _G._yanllsama_aa_panel_h
            end
            -- Compute exact KOReader ConfigOption height for the "Aa" (appbar.textsize) tab
            if cd and type(cd.config_options) == "table" then
                for _, tab in ipairs(cd.config_options) do
                    if type(tab) == "table" and tab.icon == "appbar.textsize" and type(tab.options) == "table" then
                        local total_h = 2 * (Size.padding.large or Screen:scaleBySize(10))
                        for _, opt in ipairs(tab.options) do
                            local show = opt.show
                            if type(opt.show_func) == "function" then
                                local ok_s, res_s = pcall(opt.show_func, cd.configurable, cd.document)
                                if ok_s then show = res_s end
                            end
                            if show ~= false then
                                local oh = Screen:scaleBySize(opt.height or (50 + 30 * ((opt.row_count or 1) - 1)))
                                total_h = total_h + oh
                            end
                        end
                        if total_h > Screen:scaleBySize(120) then
                            return total_h
                        end
                    end
                end
            end
            return Screen:scaleBySize(270)
        end

        local target_h = math.max(getAaTabHeight(config_dialog) + Screen:scaleBySize(36), Screen:scaleBySize(310))
        -- Comfortable metrics that keep all 6 action buttons cleanly visible inside target_h
        local toggle_row_min_h = Screen:scaleBySize(28)
        local toggle_h = Screen:scaleBySize(22)
        local toggle_w_sz = Screen:scaleBySize(44)
        local scrubber_h = Screen:scaleBySize(19)
        local step_btn_h_cfg = Screen:scaleBySize(27)

        -- 1. Header Row: Title + Status Pill Badge + Top-Menu Gear Button
        local badge_text
        local badge_solid = false
        if is_fixed then
            badge_text = "PDF"
        elseif has_phys then
            badge_text = tostring(math.floor(phys_pages))
            badge_solid = true
        elseif sync_on then
            badge_text = L("On")
        else
            badge_text = L("Off")
        end

        local badge_bg = badge_solid
            and ((pal and pal.is_color and pal.success_soft_bg) or Blitbuffer.COLOR_BLACK)
            or ((pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE)
        local badge_border = badge_solid
            and ((pal and pal.success) or Blitbuffer.COLOR_BLACK)
            or ((pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY)
        local badge_fg = badge_solid
            and ((pal and pal.is_color and pal.success) or Blitbuffer.COLOR_WHITE)
            or ((pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY)

        local badge_widget = FrameContainer:new{
            background = badge_bg,
            color = badge_border,
            bordersize = thin_border,
            radius = Screen:scaleBySize(9),
            padding_left = Screen:scaleBySize(8),
            padding_right = Screen:scaleBySize(8),
            padding_top = Screen:scaleBySize(2),
            padding_bottom = Screen:scaleBySize(2),
            TextWidget:new{
                text = badge_text,
                face = Font:getFace("smallinfofontbold", 13),
                fgcolor = badge_fg,
            },
        }

        local nav_strip_on = Theme.isNavStripEnabled()
        local gear_size = Screen:scaleBySize(18)
        local gear_btn_frame = FrameContainer:new{
            background = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE,
            color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
            bordersize = thin_border,
            radius = Screen:scaleBySize(8),
            padding = Screen:scaleBySize(3),
            IconWidget:new{
                icon = "appbar.settings",
                width = gear_size,
                height = gear_size,
                alpha = true,
            },
        }
        local gear_btn = makeTapBox(gear_btn_frame, function()
            if ui then
                ui:handleEvent(Event:new("YanllsamaOpenTopMenu"))
            end
        end, true)

        -- Pre-calculate current navigation state so both the eye preview button and optional nav strip can use it
        local nav_total = 1
        local nav_cur = 1
        local nav_is_phys = false
        local doc_total_screens = ui and ui.document and type(ui.document.getPageCount) == "function" and tonumber(ui.document:getPageCount()) or 0
        if has_phys then
            nav_is_phys = true
            nav_total = math.max(1, math.floor(phys_pages))
            local cre_cur = (ui and type(ui.getCurrentPage) == "function" and ui:getCurrentPage())
                or (ui and ui.statistics and ui.statistics.curr_page) or 1
            local live_ratio = (doc_total_screens > 0) and (doc_total_screens / nav_total) or ratio or 1.0
            nav_cur = getPagemapPhysicalPage(ui and ui.pagemap, nav_total, doc_settings)
                or creToPhysRatio(cre_cur, live_ratio, nav_total)
        else
            nav_total = math.max(1, doc_total_screens > 0 and doc_total_screens or 1)
            local cre_cur = (ui and type(ui.getCurrentPage) == "function" and ui:getCurrentPage())
                or (ui and ui.statistics and ui.statistics.curr_page) or 1
            nav_cur = math.max(1, math.min(nav_total, tonumber(cre_cur) or 1))
        end

        local function toCrePage(target_page)
            local clamped = math.max(1, math.min(nav_total, math.floor(target_page + 0.5)))
            if nav_is_phys and ui and ui.doc_settings then
                local offset = getActivePageOffset(ui.doc_settings)
                local raw_target = math.max(1, math.min(nav_total, clamped - offset))
                local _, phys_to_cre = getBookMapPageConverters(ui, nav_total)
                return phys_to_cre(raw_target)
            end
            return clamped
        end

        local function openPreviewAt(target_p)
            if PagePreview and type(PagePreview.open) == "function" then
                PagePreview.open({
                    ui = ui,
                    Theme = Theme,
                    L = L,
                    total_pages = nav_total,
                    origin_page = nav_cur,
                    initial_page = target_p or nav_cur,
                    is_phys_mode = nav_is_phys,
                    to_cre_page = toCrePage,
                    get_chapter_info = function(p)
                        return getNavChapterInfo(ui, nav_is_phys, nav_total, p)
                    end,
                    on_confirm_jump = function(final_p)
                        if ui and final_p ~= nav_cur and not ui._yanllsama_nav_return_page then
                            ui._yanllsama_nav_return_page = nav_cur
                        end
                        if ui and ui.config and ui.config.config_dialog then
                            ui.config:onCloseConfigMenu()
                        end
                        jumpToNavPage(ui, final_p, nav_is_phys, nav_total)
                    end,
                    on_close_preview = function()
                        refreshDialog()
                    end,
                })
                return true
            end
            return false
        end

        local eye_btn = nil
        if not nav_strip_on then
            local eye_btn_frame = FrameContainer:new{
                background = (pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_WHITE,
                color = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
                bordersize = thin_border,
                radius = Screen:scaleBySize(8),
                padding = Screen:scaleBySize(3),
                PpsEyeIcon:new{
                    size = gear_size,
                    fgcolor = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
                },
            }
            eye_btn = makeTapBox(eye_btn_frame, function()
                openPreviewAt(nav_cur)
            end, true)
        end

        local right_items = HorizontalGroup:new{ align = "center" }
        local return_page = ui and ui._yanllsama_nav_return_page
        local return_btn = nil
        if return_page and return_page > 0 then
            local ret_bg = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
            local ret_frame = FrameContainer:new{
                background = ret_bg,
                color = ret_bg,
                bordersize = thin_border,
                radius = corner_r,
                padding_left = Screen:scaleBySize(10),
                padding_right = Screen:scaleBySize(10),
                padding_top = Screen:scaleBySize(6),
                padding_bottom = Screen:scaleBySize(6),
                TextWidget:new{
                    text = "↩ " .. tostring(return_page),
                    face = Font:getFace("smallinfofontbold", 14),
                    fgcolor = Blitbuffer.COLOR_WHITE,
                },
            }
            return_btn = makeTapBox(ret_frame, function()
                if ui and ui._yanllsama_nav_return_page then
                    local back_target = ui._yanllsama_nav_return_page
                    ui._yanllsama_nav_return_page = nil
                    local total_p = has_phys and math.max(1, math.floor(phys_pages))
                        or math.max(1, (ui.document and ui.document.getPageCount and ui.document:getPageCount()) or 1)
                    jumpToNavPage(ui, back_target, has_phys, total_p)
                    refreshDialog()
                end
            end, true)
            table.insert(right_items, return_btn)
            table.insert(right_items, HorizontalSpan:new{ width = Screen:scaleBySize(6) })
        end
        if eye_btn then
            table.insert(right_items, eye_btn)
            table.insert(right_items, HorizontalSpan:new{ width = Screen:scaleBySize(6) })
        end
        table.insert(right_items, gear_btn)
        local header_right_group = right_items

        local right_w = header_right_group:getSize().w
        local badge_w = badge_widget:getSize().w
        local title_max_w = math.max(90, inner_w - right_w - badge_w - Screen:scaleBySize(24))

        local title_widget = TextWidget:new{
            text = L("Physical Page Sync Settings"),
            face = Font:getFace("cfont", 17),
            bold = true,
            fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
            max_width = title_max_w,
        }

        local header_left = HorizontalGroup:new{
            align = "center",
            title_widget,
            HorizontalSpan:new{ width = Screen:scaleBySize(10) },
            badge_widget,
        }
        local header_h = math.max(header_right_group:getSize().h, header_left:getSize().h)
        local header_row = HorizontalGroup:new{
            align = "center",
            LeftContainer:new{
                dimen = Geom:new{ w = inner_w - right_w, h = header_h },
                header_left,
            },
            RightContainer:new{
                dimen = Geom:new{ w = right_w, h = header_h },
                header_right_group,
            },
        }

        -- 2. Optional Compact Single-Row Page Navigation Strip ([ Scrubber ] [ 17 / 472 · %4 ])
        local nav_scrubber, nav_btn_center, nav_card
        if nav_strip_on then
            local ch_ticks, cur_ch = getNavChapterInfo(ui, nav_is_phys, nav_total, nav_cur)
            local is_ch_mode = (ui and ui._yanllsama_nav_chapter_mode == true) and (cur_ch ~= nil)

            local scrubber_cur = nav_cur
            local scrubber_total = nav_total
            local nav_center_lbl
            if is_ch_mode then
                local ch_len = math.max(1, cur_ch.end_page - cur_ch.start_page + 1)
                local ch_pos = math.max(1, math.min(ch_len, nav_cur - cur_ch.start_page + 1))
                local ch_rem = math.max(0, ch_len - ch_pos)
                scrubber_cur = ch_pos
                scrubber_total = ch_len
                local avg_s = (ui and ui.statistics and ui.statistics.avg_time and ui.statistics.avg_time > 0) and ui.statistics.avg_time or 0
                if avg_s > 0 and ch_rem > 0 then
                    local g_s = _G.G_reader_settings
                    local d_fmt = (g_s and g_s:readSetting("duration_format", "classic")) or "classic"
                    local rem_str = datetime.secondsToClockDuration(d_fmt, ch_rem * avg_s, true)
                    nav_center_lbl = string.format(L("Ch. %d/%d · %s"), ch_pos, ch_len, rem_str)
                else
                    local ch_pct = math.floor((ch_pos * 100) / ch_len + 0.5)
                    nav_center_lbl = string.format(L("Ch. %d/%d · %d%%"), ch_pos, ch_len, ch_pct)
                end
            else
                local nav_pct = math.floor((nav_cur * 100) / math.max(1, nav_total) + 0.5)
                nav_center_lbl = string.format("%d / %d · %%%d", nav_cur, nav_total, nav_pct)
            end

            local nav_pad_h = Screen:scaleBySize(10)
            local nav_inner_w = math.max(180, inner_w - 2 * nav_pad_h - 2 * thin_border)

            local function doNavJump(target_p, record_return)
                local clamped_t = math.max(1, math.min(nav_total, math.floor(target_p + 0.5)))
                if clamped_t == nav_cur then return end
                if openPreviewAt(clamped_t) then
                    return
                end
                if record_return and ui and clamped_t ~= nav_cur and not ui._yanllsama_nav_return_page then
                    ui._yanllsama_nav_return_page = nav_cur
                end
                jumpToNavPage(ui, clamped_t, nav_is_phys, nav_total)
                refreshDialog()
            end

            local nav_gap = Screen:scaleBySize(8)
            local pill_h = math.max(Screen:scaleBySize(26), scrubber_h + Screen:scaleBySize(6))
            local pill_txt = TextWidget:new{
                text = nav_center_lbl,
                face = Font:getFace("smallinfofontbold", 13),
                fgcolor = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
            }
            local center_pill_w = math.max(Screen:scaleBySize(102), math.min(math.floor(nav_inner_w * 0.42), pill_txt:getSize().w + Screen:scaleBySize(18)))
            local scrubber_w = math.max(Screen:scaleBySize(100), nav_inner_w - center_pill_w - nav_gap)

            nav_scrubber = PpsNavScrubber:new{
                current_page = scrubber_cur,
                total_pages = scrubber_total,
                bar_width = scrubber_w,
                bar_height = pill_h,
                chapter_ticks = (Theme.isNavChapterTicksEnabled() and not is_ch_mode) and ch_ticks or nil,
                theme = pal,
                on_open_current = function()
                    openPreviewAt(nav_cur)
                end,
                on_jump = function(picked_idx)
                    if is_ch_mode and cur_ch then
                        doNavJump(cur_ch.start_page + picked_idx - 1, true)
                    else
                        doNavJump(picked_idx, true)
                    end
                end,
            }

            local pill_frame = FrameContainer:new{
                background = (pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_WHITE,
                color = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
                bordersize = thin_border,
                radius = Screen:scaleBySize(8),
                padding = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = center_pill_w - 2 * thin_border, h = pill_h - 2 * thin_border },
                    TextWidget:new{
                        text = nav_center_lbl,
                        face = Font:getFace("smallinfofontbold", 13),
                        fgcolor = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
                        max_width = center_pill_w - Screen:scaleBySize(10),
                    },
                },
            }
            pill_txt:free()

            nav_btn_center = makeTapBox(pill_frame,
                function()
                    if ui then
                        if has_phys and not is_fixed then
                            ui:handleEvent(Event:new("YanllsamaPpsGotoPage", true))
                        else
                            if ui.config and ui.config.config_dialog then
                                ui.config:onCloseConfigMenu()
                            end
                            ui:handleEvent(Event:new("ShowGotoDialog"))
                        end
                    end
                end,
                true,
                function()
                    if ui and cur_ch then
                        ui._yanllsama_nav_chapter_mode = not ui._yanllsama_nav_chapter_mode
                        refreshDialog()
                    end
                end
            )

            nav_card = FrameContainer:new{
                background = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE,
                color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_LIGHT_GRAY,
                bordersize = thin_border,
                radius = Screen:scaleBySize(10),
                padding_left = nav_pad_h,
                padding_right = nav_pad_h,
                padding_top = Screen:scaleBySize(4),
                padding_bottom = Screen:scaleBySize(4),
                HorizontalGroup:new{
                    align = "center",
                    nav_scrubber,
                    HorizontalSpan:new{ width = nav_gap },
                    nav_btn_center,
                },
            }
        end

        -- Helper for ultra-compact single-line iOS Toggle Rows (matches KOReader Aa tab height)
        local function buildToggleRow(label_text, sub_text, is_on, enabled, on_toggle)
            local toggle = PpsIosToggle:new{
                width = toggle_w_sz,
                height = toggle_h,
                is_on = is_on,
                enabled = enabled,
                theme = pal,
            }
            local toggle_w = toggle:getSize().w
            local text_w = math.max(120, inner_w - toggle_w - Screen:scaleBySize(12))

            local label_wg = TextWidget:new{
                text = label_text,
                face = Font:getFace("cfont", 15),
                fgcolor = enabled and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_GRAY,
                max_width = math.floor(text_w * 0.62),
            }
            local label_row
            if sub_text and sub_text ~= "" then
                local sub_max_w = math.max(40, text_w - label_wg:getSize().w - Screen:scaleBySize(10))
                label_row = HorizontalGroup:new{
                    align = "center",
                    label_wg,
                    HorizontalSpan:new{ width = Screen:scaleBySize(6) },
                    TextWidget:new{
                        text = "· " .. sub_text,
                        face = Font:getFace("smallinfofont", 12),
                        fgcolor = enabled and ((pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY) or Blitbuffer.COLOR_GRAY,
                        max_width = sub_max_w,
                    },
                }
            else
                label_row = label_wg
            end
            local row_h = math.max(toggle_row_min_h, toggle:getSize().h + Screen:scaleBySize(2))
            local row_content = FrameContainer:new{
                bordersize = 0,
                padding = 0,
                padding_top = Screen:scaleBySize(1),
                padding_bottom = Screen:scaleBySize(1),
                HorizontalGroup:new{
                    align = "center",
                    LeftContainer:new{
                        dimen = Geom:new{ w = inner_w - toggle_w, h = row_h },
                        label_row,
                    },
                    RightContainer:new{
                        dimen = Geom:new{ w = toggle_w, h = row_h },
                        toggle,
                    },
                },
            }
            return makeTapBox(row_content, function()
                if on_toggle then on_toggle() end
                refreshDialog()
            end, enabled)
        end

        -- Active row subtitle
        local active_sub
        if is_fixed then
            active_sub = L("Off")
        elseif not sync_on then
            active_sub = L("Off")
        elseif has_phys then
            if use_embedded then
                active_sub = L("On (Publisher Page Map)")
            elseif ratio and ratio > 0 then
                active_sub = L("On (Synced)") .. " · " .. string.format(L("%.2f screens/page"), ratio)
            else
                active_sub = L("On (Synced)")
            end
        else
            active_sub = L("On (Not configured)")
        end

        local active_row = buildToggleRow(
            L("Active"),
            active_sub,
            sync_on,
            not is_fixed,
            function()
                if ui then
                    ui:handleEvent(Event:new("YanllsamaSetActive", not sync_on))
                end
            end
        )

        -- Font lock row subtitle
        local lock_sub
        if font_locked then
            if locked_font_sz then
                lock_sub = string.format(L("Locked (%.1f pt)"), locked_font_sz)
            else
                lock_sub = L("Locked")
            end
            if Theme.isFullLayoutLockEnabled() then
                lock_sub = lock_sub .. " + " .. L("Full Layout")
            end
        else
            lock_sub = L("Unlocked")
        end

        local font_lock_row = buildToggleRow(
            L("Lock Font Size"),
            lock_sub,
            font_locked,
            sync_on and (not is_fixed),
            function()
                if ui then
                    ui:handleEvent(Event:new("YanllsamaSetFontLock", not font_locked))
                end
            end
        )

        local stats_paused = (ui and ui.statistics and ui.statistics._yanllsama_manual_stats_paused == true) or false
        local stats_pause_row = buildToggleRow(
            L("Pause Statistics"),
            stats_paused and L("Paused") or L("Recording"),
            stats_paused,
            true,
            function()
                if ui then
                    ui:handleEvent(Event:new("YanllsamaSetStatsPause", not stats_paused))
                end
            end
        )

        local span_after_header = VerticalSpan:new{ width = Screen:scaleBySize(4) }
        local span_after_nav = VerticalSpan:new{ width = Screen:scaleBySize(4) }
        local panel_body = VerticalGroup:new{
            align = "left",
            header_row,
            span_after_header,
        }
        if nav_card then
            table.insert(panel_body, nav_card)
            table.insert(panel_body, span_after_nav)
        end
        table.insert(panel_body, active_row)
        table.insert(panel_body, font_lock_row)
        table.insert(panel_body, stats_pause_row)

        local function resetVerticalGroupCache(vg)
            if type(vg) == "table" then
                if type(vg.resetLayout) == "function" then
                    pcall(vg.resetLayout, vg)
                end
                vg._size = nil
                vg._offsets = {}
            end
        end

        -- 2x3 Compact Modern Pill Action Grid (2 rows x 3 columns, tight & balanced)
        local btn_gap = Screen:scaleBySize(7)
        local btn_w = math.floor((inner_w - 2 * btn_gap) / 3)
        local btn_h = Screen:scaleBySize(32)

        local function buildPillButton(text, variant, enabled, on_tap)
            local bg = Blitbuffer.COLOR_WHITE
            local border_col = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK
            local fg = (pal and pal.text) or Blitbuffer.COLOR_BLACK
            local is_bold = false

            if not enabled then
                border_col = (pal and pal.disabled_border) or Blitbuffer.COLOR_LIGHT_GRAY
                fg = (pal and pal.disabled_text) or Blitbuffer.COLOR_GRAY
            elseif variant == "primary" then
                bg = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
                border_col = bg
                fg = Blitbuffer.COLOR_WHITE
                is_bold = true
            elseif variant == "strong" then
                bg = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE
                border_col = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK
                fg = (pal and pal.text) or Blitbuffer.COLOR_BLACK
                is_bold = true
            elseif variant == "secondary" then
                bg = (pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_WHITE
                border_col = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK
                fg = (pal and pal.is_color and pal.accent) or Blitbuffer.COLOR_BLACK
                is_bold = true
            elseif variant == "subtle" then
                bg = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE
                border_col = (pal and pal.divider) or Blitbuffer.COLOR_DARK_GRAY
                fg = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY
            end

            local txt = TextWidget:new{
                text = text,
                face = Font:getFace("cfont", 13),
                bold = is_bold,
                fgcolor = fg,
                max_width = btn_w - Screen:scaleBySize(10),
            }
            local frame = FrameContainer:new{
                background = bg,
                color = border_col,
                bordersize = thin_border,
                radius = Screen:scaleBySize(7),
                padding = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = btn_w - 2 * thin_border, h = btn_h - 2 * thin_border },
                    txt,
                },
            }
            return makeTapBox(frame, on_tap, enabled)
        end

        local enter_label = (phys_pages and phys_pages > 0)
            and string.format(L("Enter Page Count (%d)"), phys_pages)
            or L("Enter Page Count")
        local enter_variant = (sync_on and not has_phys) and "primary" or "strong"

        local btn_bookmap = buildPillButton(_("Book map"), "strong", true, function()
            if ui then ui:handleEvent(Event:new("YanllsamaOpenBookMap", true)) end
        end)
        local btn_pagebrowser = buildPillButton(_("Page browser"), "strong", true, function()
            if ui then ui:handleEvent(Event:new("YanllsamaOpenPageBrowser", true)) end
        end)
        local btn_chapters = buildPillButton(L("Chapter Lengths"), "strong", has_phys and (not is_fixed), function()
            if ui then ui:handleEvent(Event:new("YanllsamaOpenChapterLengths", true)) end
        end)
        local btn_enter = buildPillButton(enter_label, enter_variant, sync_on and (not is_fixed), function()
            if ui then ui:handleEvent(Event:new("YanllsamaPromptEnterPages", true)) end
        end)
        local btn_summary = buildPillButton(L("Status Summary"), "secondary", not is_fixed, function()
            if ui then ui:handleEvent(Event:new("YanllsamaPpsStatusSummary", true)) end
        end)
        local btn_reset = buildPillButton(L("Reset Settings"), "subtle", true, function()
            if ui then ui:handleEvent(Event:new("YanllsamaResetSettings", true)) end
        end)

        local grid_row_0 = HorizontalGroup:new{
            btn_bookmap,
            HorizontalSpan:new{ width = btn_gap },
            btn_pagebrowser,
            HorizontalSpan:new{ width = btn_gap },
            btn_chapters,
        }
        local grid_row_1 = HorizontalGroup:new{
            btn_enter,
            HorizontalSpan:new{ width = btn_gap },
            btn_summary,
            HorizontalSpan:new{ width = btn_gap },
            btn_reset,
        }

        local sep_line = LineWidget:new{
            background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
            dimen = Geom:new{ w = inner_w, h = math.max(1, Size.line.thin or 1) },
        }

        table.insert(panel_body, VerticalSpan:new{ width = Screen:scaleBySize(4) })
        table.insert(panel_body, sep_line)
        table.insert(panel_body, VerticalSpan:new{ width = Screen:scaleBySize(5) })
        table.insert(panel_body, grid_row_0)
        table.insert(panel_body, VerticalSpan:new{ width = Screen:scaleBySize(5) })
        table.insert(panel_body, grid_row_1)
        -- CRITICAL: invalidate cached _size/_offsets after inserting children into VerticalGroup
        resetVerticalGroupCache(panel_body)

        -- Compact natural height: zero excess gaps above toggles or below action buttons
        local pad_top = Screen:scaleBySize(6)
        local pad_bot = Screen:scaleBySize(4)
        -- Force fresh _offsets computation before paintTo
        resetVerticalGroupCache(panel_body)
        panel_body:getSize()

        local panel = FrameContainer:new{
            bordersize = 0,
            background = Blitbuffer.COLOR_WHITE,
            padding_left = h_pad,
            padding_right = h_pad,
            padding_top = pad_top,
            padding_bottom = pad_bot,
            panel_body,
        }
        panel.dimen = panel:getSize()
        panel._is_yanllsama_modern_panel = true
        panel._pps_gear_btn = gear_btn
        panel._pps_active_row = active_row
        panel._pps_font_lock_row = font_lock_row
        panel._pps_bookmap_btn = btn_bookmap
        panel._pps_pagebrowser_btn = btn_pagebrowser
        panel._pps_chapters_btn = btn_chapters
        panel._pps_return_btn = return_btn
        panel._pps_nav_scrubber = nav_scrubber
        panel._pps_nav_center = nav_btn_center
        return panel
    end

    -- Apply a genuinely modern card-based iOS/e-ink bottom sheet design to KOReader's standard ConfigDialog tabs
    local function styleStandardConfigPanel(panel, pal)
        if not panel or not pal then return end
        local thin_b = math.max(1, Size.border.thin or 1)
        local screen_w = Screen:getWidth()
        local card_bg = pal.is_color and pal.pill_bg or Blitbuffer.COLOR_WHITE
        local card_border = pal.is_color and pal.accent_border or Blitbuffer.COLOR_DARK_GRAY
        local track_bg = pal.is_color and pal.track_bg or Blitbuffer.COLOR_LIGHT_GRAY
        local visited = {}

        local function walk(w)
            if type(w) ~= "table" or visited[w] then return end
            visited[w] = true

            -- 1. ToggleSwitch -> iOS Segmented Control (outer soft capsule + rounded active pill)
            if type(w.toggle_frame) == "table" and type(w.toggle_content) == "table" and type(w.update) == "function" then
                w.fgcolor = pal.accent
                w.bgcolor = track_bg
                w.toggle_frame.background = track_bg
                w.toggle_frame.color = card_border
                w.toggle_frame.radius = Screen:scaleBySize(12)
                w.toggle_frame.bordersize = thin_b
                w.toggle_frame.padding = Screen:scaleBySize(2)
                for i = 1, #w.toggle_content do
                    local row = w.toggle_content[i]
                    if type(row) == "table" then
                        for j = 1, #row do
                            local cell = row[j]
                            if type(cell) == "table" then
                                cell.radius = Screen:scaleBySize(9)
                                cell.bordersize = 0
                            end
                        end
                    end
                end
                pcall(w.update, w)
                return
            end

            -- 2. ButtonProgressWidget (- [][][][] + ⋮) -> Rounded capsule step buttons & pill progress bars
            if type(w.buttonprogress_frame) == "table" and type(w.buttonprogress_content) == "table" then
                w.buttonprogress_frame.radius = Screen:scaleBySize(12)
                w.buttonprogress_frame.background = card_bg
                w.buttonprogress_frame.padding = Screen:scaleBySize(2)
                for i = 1, #w.buttonprogress_content do
                    local item = w.buttonprogress_content[i]
                    local btn = item
                    if type(item) == "table" and not item.frame and type(item[1]) == "table" and item[1].frame then
                        btn = item[1]
                    end
                    if type(btn) == "table" and type(btn.frame) == "table" then
                        local is_step = (btn.text == "−" or btn.text == "+" or btn.text == "⋮")
                        if is_step then
                            btn.frame.radius = Screen:scaleBySize(10)
                            btn.frame.bordersize = thin_b
                            btn.frame.color = pal.accent
                            btn.frame.background = pal.is_color and pal.accent_soft_bg or Blitbuffer.COLOR_WHITE
                        else
                            btn.frame.radius = Screen:scaleBySize(6)
                            if btn.preselect then
                                btn.frame.color = pal.accent
                                if pal.is_color and type(pal.accent.invert) == "function" then
                                    btn.frame.background = pal.accent:invert()
                                end
                            else
                                btn.frame.color = card_border
                                btn.frame.background = track_bg
                            end
                        end
                    end
                end
                return
            end

            -- 3. UnderlineContainer (OptionTextItem / OptionIconItem) -> Modern pill highlight + thick accent bar
            if w.underline_container and type(w.underline_container) == "table" then
                local uc = w.underline_container
                local function applyActivePill(container, cur_pal)
                    if not container or not cur_pal then return end
                    local is_sel = (container.color == Blitbuffer.COLOR_BLACK or container.color == cur_pal.accent)
                    if is_sel then
                        container.color = cur_pal.accent
                        container.linesize = math.max(3, Screen:scaleBySize(3))
                        container.background = cur_pal.is_color and cur_pal.accent_soft_bg or Blitbuffer.COLOR_WHITE
                    else
                        container.linesize = math.max(1, Screen:scaleBySize(1))
                        container.background = Blitbuffer.COLOR_WHITE
                    end
                end
                applyActivePill(uc, pal)
                if not w._pps_styled_tap and type(w.onTapSelect) == "function" then
                    local orig_tap = w.onTapSelect
                    w.onTapSelect = function(self_item, ...)
                        local res = orig_tap(self_item, ...)
                        applyActivePill(self_item.underline_container, Theme.getPalette())
                        return res
                    end
                    w._pps_styled_tap = true
                end
            end

            -- 4. Embedded Font Strip dark Profiles pill & Font Selector pill (soft color harmony)
            if pal.is_color and w.radius and w.radius > 0 and w.bordersize then
                if w.background == Blitbuffer.COLOR_BLACK then
                    w.background = pal.accent
                    w.color = pal.accent
                elseif w.background == Blitbuffer.COLOR_WHITE and w.color == Blitbuffer.COLOR_BLACK then
                    w.background = pal.pill_bg
                    w.color = pal.accent_border
                end
            end

            for i = 1, #w do
                walk(w[i])
            end
        end
        walk(panel)

        -- 5. Wrap each option row inside ConfigOption's real VerticalGroup (panel[1][1]) in a compact modern rounded card
        -- Hierarchy in KOReader ConfigDialog:
        --   panel (ConfigPanel / FrameContainer) -> panel[1] (ConfigOption / CenterContainer) -> panel[1][1] (VerticalGroup)
        local config_opt = panel[1]
        local real_vg = (type(config_opt) == "table") and config_opt[1] or nil
        if type(real_vg) == "table" and not real_vg._pps_cards_applied and #real_vg >= 1 then
            local pad_h = Screen:scaleBySize(10)
            local card_inner_pad = Screen:scaleBySize(6)
            local row_gap = Screen:scaleBySize(4)
            local card_outer_w = math.max(200, screen_w - 2 * pad_h)
            local card_inner_w = math.max(180, card_outer_w - 2 * card_inner_pad - 2 * thin_b)
            local new_children = {}

            -- Compact iOS-style top sheet grabber handle
            local handle_w = Screen:scaleBySize(38)
            local handle_h = math.max(3, Screen:scaleBySize(3))
            local HandleWidget = Widget:extend{}
            function HandleWidget:getSize() return Geom:new{ w = handle_w, h = handle_h } end
            function HandleWidget:paintTo(bb, x, y)
                Theme.paintPill(bb, x, y, handle_w, handle_h, pal.is_color and pal.accent_border or Blitbuffer.COLOR_GRAY)
            end
            table.insert(new_children, VerticalSpan:new{ width = Screen:scaleBySize(4) })
            table.insert(new_children, CenterContainer:new{
                dimen = Geom:new{ w = screen_w, h = handle_h + Screen:scaleBySize(2) },
                HandleWidget:new{},
            })
            table.insert(new_children, VerticalSpan:new{ width = Screen:scaleBySize(4) })

            local function hasFontShortcut(w)
                if type(w) ~= "table" then return false end
                if w.name == "font_face_shortcut" or w.name == "fonts_menu_shortcut" then return true end
                for k = 1, #w do
                    if hasFontShortcut(w[k]) then return true end
                end
                return false
            end

            local min_row_h = Screen:scaleBySize(36)
            local trim_h = Screen:scaleBySize(8)

            for i = 1, #real_vg do
                local child = real_vg[i]
                if type(child) == "table" then
                    -- Skip KOReader's top/bottom VerticalSpan padding & bare LineWidget separators
                    local mt = getmetatable(child)
                    local is_vspan = (mt == VerticalSpan)
                    local is_bare_line = (mt == LineWidget)
                    if not is_vspan and not is_bare_line then
                        if hasFontShortcut(child) then
                            -- Keep embedded Font + Profiles pill strip unwrapped so profiles.lua postProcessShortcutRow works seamlessly
                            table.insert(new_children, child)
                            table.insert(new_children, VerticalSpan:new{ width = Screen:scaleBySize(2) })
                        else
                            -- Fit sub-container widths inside rounded card & tighten excess native row height so total tab height stays optimal
                            local c_sz = type(child.getSize) == "function" and child:getSize() or nil
                            if #child >= 1 then
                                local containers = {}
                                for k = 1, #child do
                                    local sub = child[k]
                                    if type(sub) == "table" and type(sub.dimen) == "table" and sub.dimen.w and sub.dimen.w > 40 then
                                        table.insert(containers, sub)
                                    end
                                end
                                if #containers > 0 then
                                    if c_sz and c_sz.w and c_sz.w > card_inner_w then
                                        local excess = c_sz.w - card_inner_w
                                        local shrink_each = math.ceil(excess / #containers)
                                        for _, sub in ipairs(containers) do
                                            sub.dimen.w = math.max(40, sub.dimen.w - shrink_each)
                                        end
                                    end
                                    for _, sub in ipairs(containers) do
                                        if sub.dimen.h and sub.dimen.h > min_row_h + trim_h then
                                            -- Only trim single-row native height, never multi-row (>70px scaled) controls
                                            if sub.dimen.h <= Screen:scaleBySize(64) then
                                                sub.dimen.h = math.max(min_row_h, sub.dimen.h - trim_h)
                                            end
                                        end
                                    end
                                    if type(child.resetLayout) == "function" then
                                        pcall(child.resetLayout, child)
                                    end
                                    child._size = nil
                                    child._offsets = {}
                                    c_sz = type(child.getSize) == "function" and child:getSize() or c_sz
                                end
                            end

                            local row_h = (c_sz and c_sz.h and c_sz.h > 0) and c_sz.h or Screen:scaleBySize(38)
                            local card = FrameContainer:new{
                                background = card_bg,
                                color = pal.is_color and pal.accent_border or Blitbuffer.COLOR_DARK_GRAY,
                                bordersize = thin_b,
                                radius = Screen:scaleBySize(11),
                                padding_left = card_inner_pad,
                                padding_right = card_inner_pad,
                                padding_top = Screen:scaleBySize(1),
                                padding_bottom = Screen:scaleBySize(1),
                                CenterContainer:new{
                                    dimen = Geom:new{ w = card_inner_w, h = row_h },
                                    child,
                                },
                            }
                            table.insert(new_children, CenterContainer:new{
                                dimen = Geom:new{ w = screen_w, h = card:getSize().h },
                                card,
                            })
                            table.insert(new_children, VerticalSpan:new{ width = row_gap })
                        end
                    end
                end
            end

            for i = #real_vg, 1, -1 do
                real_vg[i] = nil
            end
            for i = 1, #new_children do
                real_vg[i] = new_children[i]
            end
            real_vg.align = "center"
            if type(real_vg.resetLayout) == "function" then
                pcall(real_vg.resetLayout, real_vg)
            end
            real_vg._size = nil
            real_vg._offsets = {}
            real_vg._pps_cards_applied = true

            local new_vg_sz = real_vg:getSize()
            if new_vg_sz then
                config_opt.dimen = Geom:new{ w = screen_w, h = new_vg_sz.h }
                panel.dimen = Geom:new{ w = screen_w, h = new_vg_sz.h }
            end
            panel.background = Blitbuffer.COLOR_WHITE
            panel.padding = 0
            panel.padding_left = 0
            panel.padding_right = 0
            panel.padding_top = 0
            panel.padding_bottom = 0
        end
    end

    -- Build a modern floating pill dock bottom tab bar preserving KOReader's exact menu_items & callbacks
    local function buildModernMenuBar(config_dialog, pal)
        local orig_mb = config_dialog and config_dialog.config_menubar
        if not orig_mb or type(orig_mb.menu_items) ~= "table" or #orig_mb.menu_items == 0 then
            return orig_mb
        end
        local items = orig_mb.menu_items
        local n = #items
        local screen_w = Screen:getWidth()
        local thin_b = math.max(1, Size.border.thin or 1)
        local dock_margin = Screen:scaleBySize(12)
        local dock_pad = Screen:scaleBySize(5)
        local dock_w = math.max(180, screen_w - 2 * dock_margin)
        local usable_w = math.max(160, dock_w - 2 * dock_pad - 2 * thin_b)
        local slot_w = math.floor(usable_w / n)
        local active_idx = config_dialog.panel_index or 1
        local ind_h = math.max(2, Screen:scaleBySize(2))

        -- Reset per-icon horizontal padding so each tab fits cleanly inside its pill slot
        local max_icon_h = 0
        for c = 1, n do
            local it = items[c]
            it.padding_left = Screen:scaleBySize(4)
            it.padding_right = Screen:scaleBySize(4)
            it.padding_top = Screen:scaleBySize(2)
            it.padding_bottom = Screen:scaleBySize(2)
            if type(it.update) == "function" then
                pcall(it.update, it)
            end
            local sz = it:getSize()
            if sz and sz.h and sz.h > max_icon_h then
                max_icon_h = sz.h
            end
        end

        local pill_h = max_icon_h + Screen:scaleBySize(2)
        local dock_bg = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE
        local bar_row = HorizontalGroup:new{ align = "center" }
        for c = 1, n do
            local is_active = (c == active_idx)
            local it = items[c]
            local it_w = math.min(slot_w - Screen:scaleBySize(4), math.max(it:getSize().w + Screen:scaleBySize(14), math.floor(slot_w * 0.84)))
            local pill_bg = is_active
                and ((pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_WHITE)
                or dock_bg
            local pill_border = is_active
                and ((pal and pal.accent) or Blitbuffer.COLOR_BLACK)
                or dock_bg
            local pill_frame = FrameContainer:new{
                background = pill_bg,
                color = pill_border,
                bordersize = is_active and math.max(2, thin_b) or 0,
                radius = Screen:scaleBySize(10),
                padding = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = it_w, h = pill_h },
                    it,
                },
            }
            local ind_w = math.max(18, math.floor(it_w * 0.45))
            local indicator = LineWidget:new{
                background = is_active and ((pal and pal.accent) or Blitbuffer.COLOR_BLACK) or dock_bg,
                dimen = Geom:new{ w = ind_w, h = ind_h },
            }
            local tab_cell = CenterContainer:new{
                dimen = Geom:new{ w = slot_w, h = pill_h + ind_h + Screen:scaleBySize(4) },
                VerticalGroup:new{
                    align = "center",
                    pill_frame,
                    VerticalSpan:new{ width = Screen:scaleBySize(2) },
                    indicator,
                },
            }
            table.insert(bar_row, tab_cell)
        end

        local dock_capsule = FrameContainer:new{
            background = dock_bg,
            color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY,
            bordersize = thin_b,
            radius = Screen:scaleBySize(13),
            padding_left = dock_pad,
            padding_right = dock_pad,
            padding_top = Screen:scaleBySize(2),
            padding_bottom = Screen:scaleBySize(2),
            bar_row,
        }

        local modern_bar_content = VerticalGroup:new{
            align = "center",
            VerticalSpan:new{ width = Screen:scaleBySize(2) },
            CenterContainer:new{
                dimen = Geom:new{ w = screen_w, h = dock_capsule:getSize().h },
                dock_capsule,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(3) },
        }
        if type(orig_mb.clear) == "function" then
            orig_mb:clear()
        else
            for i = #orig_mb, 1, -1 do
                orig_mb[i] = nil
            end
        end
        orig_mb.bordersize = 0
        orig_mb.padding = 0
        orig_mb.background = Blitbuffer.COLOR_WHITE
        orig_mb[1] = modern_bar_content
        orig_mb.dimen = modern_bar_content:getSize()
        return orig_mb
    end

    ConfigDialog._yanllsama_orig_update = ConfigDialog.update
    ConfigDialog.update = function(self_cd, ...)
        ConfigDialog._yanllsama_orig_update(self_cd, ...)
        local active_tab = self_cd.config_options and self_cd.config_options[self_cd.panel_index]
        local is_pps_tab = type(active_tab) == "table" and active_tab._is_yanllsama_pps_tab
        local style_all = Theme.isModernBottomTabsEnabled()
        local pal = Theme.getPalette()
        local rebuilt = false

        if is_pps_tab then
            local ok_p, modern_panel = pcall(buildModernPpsPanel, self_cd)
            if ok_p and modern_panel then
                if self_cd.config_panel and type(self_cd.config_panel.free) == "function" then
                    pcall(self_cd.config_panel.free, self_cd.config_panel)
                end
                self_cd.config_panel = modern_panel
                rebuilt = true
            end
        elseif style_all and self_cd.config_panel and pal then
            pcall(styleStandardConfigPanel, self_cd.config_panel, pal)
        end
        if type(active_tab) == "table" and active_tab.icon == "appbar.textsize"
            and self_cd.config_panel and type(self_cd.config_panel.getSize) == "function" then
            local psz = self_cd.config_panel:getSize()
            if psz and psz.h and psz.h > 0 then
                self_cd._pps_aa_panel_h = psz.h
                _G._yanllsama_aa_panel_h = psz.h
            end
        end

        if style_all and self_cd.config_menubar and pal then
            local ok_mb = pcall(buildModernMenuBar, self_cd, pal)
            if ok_mb then
                rebuilt = true
            end
        end

        if rebuilt then
            local frame_border = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK
            self_cd.dialog_frame = FrameContainer:new{
                background = Blitbuffer.COLOR_WHITE,
                color = frame_border,
                bordersize = math.max(2, Size.border.thin or 1),
                radius = Screen:scaleBySize(16),
                padding = 0,
                padding_bottom = 0,
                VerticalGroup:new{
                    self_cd.config_panel,
                    self_cd.config_menubar,
                },
            }
            local df_sz = self_cd.dialog_frame:getSize()
            if df_sz then
                self_cd.dialog_frame.dimen = Geom:new{
                    x = 0,
                    y = math.max(0, Screen:getHeight() - df_sz.h),
                    w = df_sz.w,
                    h = df_sz.h,
                }
            end
            self_cd[1] = BottomContainer:new{
                dimen = Screen:getSize(),
                self_cd.dialog_frame,
            }
        end
    end

    -- Hook onShowConfigPanel so switching between tabs of different pixel heights
    -- always repaints the underlying book page when shrinking (zero ghosting/residue)
    if not ConfigDialog._yanllsama_orig_onShowConfigPanel and type(ConfigDialog.onShowConfigPanel) == "function" then
        ConfigDialog._yanllsama_orig_onShowConfigPanel = ConfigDialog.onShowConfigPanel
        ConfigDialog.onShowConfigPanel = function(self_cd, index)
            local sw, sh = Screen:getWidth(), Screen:getHeight()
            local old_h = 0
            if self_cd.dialog_frame then
                local od = self_cd.dialog_frame.dimen
                local osz = type(self_cd.dialog_frame.getSize) == "function" and self_cd.dialog_frame:getSize()
                old_h = math.max((od and od.h) or 0, (osz and osz.h) or 0)
            end
            self_cd.panel_index = index
            self_cd:update()
            local new_h = 0
            if self_cd.dialog_frame then
                local nsz = type(self_cd.dialog_frame.getSize) == "function" and self_cd.dialog_frame:getSize()
                local nd = self_cd.dialog_frame.dimen
                new_h = math.max((nd and nd.h) or 0, (nsz and nsz.h) or 0)
            end
            local max_h = math.max(old_h, new_h)
            local refresh_rect = (max_h > 0)
                and Geom:new{
                    x = 0,
                    y = math.max(0, sh - max_h),
                    w = sw,
                    h = math.min(sh, max_h),
                }
                or (self_cd.dialog_frame and self_cd.dialog_frame.dimen)
            -- Always repaint through "all" when panel height shrinks or changes so previous tab leaves no ghosting
            local target = (self_cd.is_fresh or (old_h > 0 and new_h >= old_h)) and self_cd or "all"
            UIManager:setDirty(target, function()
                self_cd.is_fresh = false
                return "ui", refresh_rect
            end)
            return true
        end
    end
    logger.info("PhysicalPageSync: Modern bottom menu UI installed.")
end



return {
    install = installModernBottomMenuUI,
}
