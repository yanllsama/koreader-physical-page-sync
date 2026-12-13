--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/page_preview.lua
    Original Minimalist 90% Live Page Preview Modal:
      Top    : Frameless 4-tab bar (Page View · Chapters · Bookmarks · Notes) + crisp ✕
      Middle : Live page preview (tap left/right edges to turn, tap center to jump, swipe)
               or clean paginated Chapters / Bookmarks / Notes list
      Bottom : Clean 3-layer minimalist footer (zero cluttered boxed buttons):
               1) [ |< ]   Chapter Title + "%23 · 119 / 505"   [ >| ]
               2) Full-width thin progress slider with chapter ticks & crisp hollow knob
               3) [ ‹ (-1/-10) ]   [ ↩ Origin ]  [ Page X › ]   [ › (+1/+10) ]
--]]--

local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local RightContainer = require("ui/widget/container/rightcontainer")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Widget = require("ui/widget/widget")
local _ = require("gettext")

local Screen = Device.screen

local PagePreview = {}

function PagePreview.open(opts)
    if type(opts) ~= "table" or not opts.ui then return end
    local ui = opts.ui
    local Theme = opts.Theme
    local L = opts.L or function(s) return s end
    local total_pages = math.max(1, math.floor(tonumber(opts.total_pages) or 1))
    local origin_page = math.max(1, math.min(total_pages, math.floor(tonumber(opts.origin_page) or 1)))
    local cur_page = math.max(1, math.min(total_pages, math.floor(tonumber(opts.initial_page) or origin_page)))
    local is_phys_mode = opts.is_phys_mode == true
    local to_cre_page = opts.to_cre_page
    local get_chapter_info = opts.get_chapter_info
    local on_confirm_jump = opts.on_confirm_jump
    local on_close_preview = opts.on_close_preview

    local pal = Theme and Theme.getPalette and Theme.getPalette() or nil
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local thin_b = math.max(1, Size.border.thin or 1)
    local outer_b = math.max(2, Screen:scaleBySize(2))
    local modal_w = math.floor(sw * 0.90)
    local modal_h = math.floor(sh * 0.90)
    local pad_h = Screen:scaleBySize(16)
    local pad_v = Screen:scaleBySize(12)
    local inner_w = modal_w - 2 * pad_h - 2 * outer_b
    local inner_h = modal_h - 2 * pad_v - 2 * outer_b

    local top_bar_h = Screen:scaleBySize(34)
    local meta_row_h = Screen:scaleBySize(40)
    local slider_h = Screen:scaleBySize(28)
    local bottom_nav_h = Screen:scaleBySize(36)
    local gap_v = Screen:scaleBySize(6)
    local preview_box_h = math.max(
        Screen:scaleBySize(180),
        inner_h - top_bar_h - meta_row_h - slider_h - bottom_nav_h - 4 * gap_v - Screen:scaleBySize(8)
    )
    local preview_img_w = math.max(120, inner_w - Screen:scaleBySize(12))
    local preview_img_h = math.max(120, preview_box_h - Screen:scaleBySize(12))

    local active_mode = "page" -- "page" | "chapters" | "bookmarks" | "notes"
    local list_page_idx = 1

    local ch_ticks, cur_ch = nil, nil
    if type(get_chapter_info) == "function" then
        ch_ticks, cur_ch = get_chapter_info(cur_page)
    end
    local show_ticks = (not Theme) or (type(Theme.isNavChapterTicksEnabled) ~= "function") or Theme.isNavChapterTicksEnabled()

    local modal = nil
    local request_seq = 0
    local confirmed_jump = false
    local tap_seq = 0

    local function closeModal()
        if ui.thumbnail and type(ui.thumbnail.cancelAllThumbnailsRequests) == "function" then
            pcall(ui.thumbnail.cancelAllThumbnailsRequests, ui.thumbnail)
        end
        if modal then
            UIManager:close(modal)
            modal = nil
        end
    end

    local function confirmAndJump()
        local final_page = cur_page
        confirmed_jump = true
        closeModal()
        if type(on_confirm_jump) == "function" then
            on_confirm_jump(final_page)
        end
    end

    local function makeTap(content, on_tap, on_hold, enabled)
        tap_seq = tap_seq + 1
        local ev_tap = "TapPrevBtn_" .. tostring(tap_seq)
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
            [ev_tap] = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return box.dimen end,
                },
            },
        }
        box["on" .. ev_tap] = function()
            if enabled ~= false and type(on_tap) == "function" then
                on_tap()
            end
            return true
        end
        if type(on_hold) == "function" then
            local ev_hold = "HoldPrevBtn_" .. tostring(tap_seq)
            box.ges_events[ev_hold] = {
                GestureRange:new{
                    ges = "hold",
                    range = function() return box.dimen end,
                },
            }
            box["on" .. ev_hold] = function()
                if enabled ~= false then
                    on_hold()
                end
                return true
            end
        end
        return box
    end

    -- Minimalist frameless vector icon button
    local function makeIconBtn(kind, box_w, box_h, icon_sz, color, on_tap, on_hold)
        local IconWg = Widget:extend{}
        function IconWg:getSize() return Geom:new{ w = box_w, h = box_h } end
        function IconWg:paintTo(bb, x, y)
            if Theme and Theme.paintMinimalIcon then
                Theme.paintMinimalIcon(bb, kind, x + math.floor(box_w / 2), y + math.floor(box_h / 2), icon_sz, color)
            end
        end
        return makeTap(IconWg:new{}, on_tap, on_hold, true)
    end

    local function creToDisplayPage(cre_p)
        local doc_total = ui.document and type(ui.document.getPageCount) == "function" and ui.document:getPageCount() or total_pages
        local c = math.max(1, tonumber(cre_p) or 1)
        if is_phys_mode and doc_total and doc_total > 0 then
            local frac = c / doc_total
            return math.max(1, math.min(total_pages, math.floor(frac * total_pages + 0.5)))
        end
        return math.max(1, math.min(total_pages, c))
    end

    local function getCrePage(display_p)
        local p = math.max(1, math.min(total_pages, math.floor((tonumber(display_p) or 1) + 0.5)))
        local cre_p = (type(to_cre_page) == "function") and to_cre_page(p) or p
        local doc_total = ui.document and type(ui.document.getPageCount) == "function" and ui.document:getPageCount() or total_pages
        return math.max(1, math.min(math.max(1, tonumber(doc_total) or 1), math.floor(cre_p + 0.5)))
    end

    local function collectChapters()
        local items = {}
        if ui.toc then
            if type(ui.toc.fillToc) == "function" and (type(ui.toc.toc) ~= "table" or #ui.toc.toc == 0) then
                pcall(ui.toc.fillToc, ui.toc)
            end
            if type(ui.toc.toc) == "table" then
                for _, entry in ipairs(ui.toc.toc) do
                    if entry and entry.page then
                        local dp = creToDisplayPage(entry.page)
                        local indent = string.rep("  ", math.max(0, (tonumber(entry.depth) or 1) - 1))
                        table.insert(items, {
                            page = dp,
                            title = indent .. (entry.title or string.format(L("Page %d"), dp)),
                            sub = string.format("%d", dp),
                        })
                    end
                end
            end
        end
        return items
    end

    local function collectAnnotations(notes_only)
        local items = {}
        local raw_list = nil
        if ui.annotation and type(ui.annotation.annotations) == "table" then
            raw_list = ui.annotation.annotations
        elseif ui.doc_settings then
            raw_list = ui.doc_settings:readSetting("annotations") or ui.doc_settings:readSetting("bookmarks")
        end
        if type(raw_list) == "table" then
            for _, bm in ipairs(raw_list) do
                if type(bm) == "table" then
                    local has_note = type(bm.note) == "string" and bm.note:match("%S") ~= nil
                    if (not notes_only) or has_note then
                        local cre_p = tonumber(bm.pageno) or tonumber(bm.page)
                        if not cre_p and type(bm.page) == "string" and ui.document and type(ui.document.getPageFromXPointer) == "function" then
                            local ok_xp, xp = pcall(ui.document.getPageFromXPointer, ui.document, bm.page)
                            if ok_xp and tonumber(xp) then cre_p = tonumber(xp) end
                        end
                        if cre_p then
                            local dp = creToDisplayPage(cre_p)
                            local raw_txt = notes_only and bm.note or (bm.text or bm.note or bm.chapter or string.format(L("Page %d"), dp))
                            local txt = tostring(raw_txt or ""):gsub("[%r\n]+", " "):match("^%s*(.-)%s*$") or ""
                            if #txt > 80 then txt = txt:sub(1, 77) .. "..." end
                            table.insert(items, {
                                page = dp,
                                title = txt ~= "" and txt or string.format(L("Page %d"), dp),
                                sub = string.format("%d", dp),
                            })
                        end
                    end
                end
            end
        end
        table.sort(items, function(a, b) return a.page < b.page end)
        return items
    end

    -- Full-width ultra-thin minimalist slider with chapter ticks & crisp hollow ring knob
    local MinimalSlider = InputContainer:extend{
        current_page = 1,
        total_pages = 1,
        bar_width = 300,
        bar_height = 28,
        chapter_ticks = nil,
        on_pick = nil,
    }
    function MinimalSlider:init()
        self.track_h = math.max(4, Screen:scaleBySize(5))
        self.knob_r = math.max(9, Screen:scaleBySize(11))
        self.dimen = Geom:new{ x = 0, y = 0, w = self.bar_width, h = self.bar_height }
        self.ges_events = {
            TapMinScrub = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } },
            PanMinScrub = { GestureRange:new{ ges = "pan_release", range = function() return self.dimen end } },
        }
    end
    function MinimalSlider:getSize() return self.dimen end
    function MinimalSlider:_posToPage(pos)
        if not pos or not pos.x or not self.dimen or self.dimen.w <= 0 then return nil end
        local pad = self.knob_r
        local usable_w = math.max(1, self.dimen.w - 2 * pad)
        local rel_x = pos.x - (self.dimen.x or 0) - pad
        local frac = math.max(0, math.min(1, rel_x / usable_w))
        if self.total_pages <= 1 then return 1 end
        return math.max(1, math.min(self.total_pages, math.floor(1 + frac * (self.total_pages - 1) + 0.5)))
    end
    function MinimalSlider:onTapMinScrub(_, ges)
        if type(self.on_pick) == "function" and ges and ges.pos then
            local p = self:_posToPage(ges.pos)
            if p then self.on_pick(p) end
        end
        return true
    end
    function MinimalSlider:onPanMinScrub(_, ges)
        if type(self.on_pick) == "function" and ges and ges.pos then
            local p = self:_posToPage(ges.pos)
            if p then self.on_pick(p) end
        end
        return true
    end
    function MinimalSlider:paintTo(bb, x, y)
        self.dimen.x = x
        self.dimen.y = y
        local w, h = self.bar_width, self.bar_height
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
        local track_col = (pal and pal.track_bg) or Blitbuffer.COLOR_LIGHT_GRAY
        local fill_col = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
        local tick_col_unfilled = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY

        bb:paintRect(x, y, w, h, Blitbuffer.COLOR_WHITE)
        if Theme and Theme.paintPill and Theme.paintCircle then
            Theme.paintPill(bb, x + pad, ty, usable_w, th, track_col)
            local fill_w = math.max(th, knob_x - (x + pad))
            if frac > 0 then
                Theme.paintPill(bb, x + pad, ty, math.min(usable_w, fill_w), th, fill_col)
            end
            if type(self.chapter_ticks) == "table" and #self.chapter_ticks > 0 then
                local tick_w = math.max(1, Screen:scaleBySize(2))
                local tick_h = th + Screen:scaleBySize(4)
                local tick_y = cy - math.floor(tick_h / 2)
                for _, t_frac in ipairs(self.chapter_ticks) do
                    if t_frac > 0 and t_frac < 1 then
                        local tx = x + pad + math.floor(t_frac * usable_w + 0.5)
                        if math.abs(tx - knob_x) > (kr + 3) then
                            bb:paintRect(tx, tick_y, tick_w, tick_h, (t_frac <= frac) and Blitbuffer.COLOR_WHITE or tick_col_unfilled)
                        end
                    end
                end
            end
            -- Crisp hollow ring knob (black/accent ring + clean white center)
            Theme.paintCircle(bb, knob_x, cy, kr, fill_col)
            Theme.paintCircle(bb, knob_x, cy, math.max(3, kr - math.max(2, Screen:scaleBySize(3))), Blitbuffer.COLOR_WHITE)
        end
    end

    local scrubber_widget
    local updatePreviewPage
    local renderActiveView

    -- 1. Frameless Minimalist Top Tab Bar + Crisp Close Icon
    local close_w = Screen:scaleBySize(34)
    local close_btn = makeIconBtn("close", close_w, top_bar_h, Screen:scaleBySize(16), (pal and pal.text) or Blitbuffer.COLOR_BLACK, closeModal)
    local tabs_area_w = math.max(180, inner_w - close_w - Screen:scaleBySize(8))
    local tab_bar_slot = LeftContainer:new{
        dimen = Geom:new{ w = tabs_area_w, h = top_bar_h },
        HorizontalGroup:new{},
    }

    local function rebuildTabBar()
        local tabs = {
            { id = "page", label = L("Page View") },
            { id = "chapters", label = L("Chapters") },
            { id = "bookmarks", label = _("Bookmarks") },
            { id = "notes", label = L("Notes") },
        }
        local t_w = math.floor(tabs_area_w / 4)
        local row = HorizontalGroup:new{ align = "center" }
        for _, t in ipairs(tabs) do
            local is_act = (active_mode == t.id)
            local fg = is_act and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or ((pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY)
            local bar_col = is_act and ((pal and pal.accent) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_WHITE
            local tab_cell = CenterContainer:new{
                dimen = Geom:new{ w = t_w, h = top_bar_h },
                VerticalGroup:new{
                    align = "center",
                    TextWidget:new{
                        text = t.label,
                        face = Font:getFace(is_act and "cfont" or "smallinfofont", is_act and 14 or 13),
                        bold = is_act,
                        fgcolor = fg,
                        max_width = t_w - Screen:scaleBySize(6),
                    },
                    VerticalSpan:new{ width = Screen:scaleBySize(4) },
                    LineWidget:new{
                        background = bar_col,
                        dimen = Geom:new{ w = math.max(20, math.floor(t_w * 0.55)), h = math.max(2, Screen:scaleBySize(2)) },
                    },
                },
            }
            table.insert(row, makeTap(tab_cell, function()
                if active_mode ~= t.id then
                    active_mode = t.id
                    list_page_idx = 1
                    rebuildTabBar()
                    renderActiveView(false)
                end
            end, nil, true))
        end
        tab_bar_slot[1] = row
    end

    local top_row = HorizontalGroup:new{
        align = "center",
        tab_bar_slot,
        HorizontalSpan:new{ width = Screen:scaleBySize(8) },
        close_btn,
    }

    -- 2. Main Preview / List Area
    local preview_center = CenterContainer:new{
        dimen = Geom:new{ w = inner_w, h = preview_box_h },
        TextWidget:new{
            text = L("Loading page preview..."),
            face = Font:getFace("smallinfofont", 15),
            fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
        },
    }
    local preview_frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        color = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
        bordersize = 0,
        padding = 0,
        preview_center,
    }

    local preview_touch_box = InputContainer:new{ preview_frame }
    preview_touch_box.dimen = Geom:new{ x = 0, y = 0, w = inner_w, h = preview_box_h }
    local orig_pt_paint = preview_touch_box.paintTo
    function preview_touch_box:paintTo(bb, x, y)
        self.dimen.x = x
        self.dimen.y = y
        return orig_pt_paint(self, bb, x, y)
    end
    preview_touch_box.ges_events = {
        SwipePreviewArea = { GestureRange:new{ ges = "swipe", range = function() return preview_touch_box.dimen end } },
        TapPreviewArea = { GestureRange:new{ ges = "tap", range = function() return preview_touch_box.dimen end } },
    }
    function preview_touch_box:onSwipePreviewArea(_, ges)
        if not ges or active_mode ~= "page" then return false end
        if ges.direction == "west" then
            updatePreviewPage(cur_page + 1)
            return true
        elseif ges.direction == "east" then
            updatePreviewPage(cur_page - 1)
            return true
        end
        return false
    end
    function preview_touch_box:onTapPreviewArea(_, ges)
        if active_mode == "page" and ges and ges.pos and self.dimen and self.dimen.w > 0 then
            local rel_x = ges.pos.x - (self.dimen.x or 0)
            if rel_x < self.dimen.w * 0.25 then
                updatePreviewPage(cur_page - 1)
                return true
            elseif rel_x > self.dimen.w * 0.75 then
                updatePreviewPage(cur_page + 1)
                return true
            else
                -- Tap center of preview page -> jump straight to this page!
                confirmAndJump()
                return true
            end
        end
        return false
    end

    -- 3. Minimalist 3-Layer Footer
    -- Layer 1: [ |< ]   Chapter Title / "%23 · 119 / 505"   [ >| ]
    local ch_btn_w = Screen:scaleBySize(42)
    local meta_center_w = math.max(120, inner_w - 2 * ch_btn_w)
    local meta_center_slot = CenterContainer:new{
        dimen = Geom:new{ w = meta_center_w, h = meta_row_h },
        VerticalGroup:new{},
    }
    local btn_prev_ch = makeIconBtn("skip_back", ch_btn_w, meta_row_h, Screen:scaleBySize(18), (pal and pal.text) or Blitbuffer.COLOR_BLACK, function()
        if cur_ch and cur_ch.prev_start_page then
            updatePreviewPage(cur_ch.prev_start_page)
        else
            updatePreviewPage(1)
        end
    end)
    local btn_next_ch = makeIconBtn("skip_fwd", ch_btn_w, meta_row_h, Screen:scaleBySize(18), (pal and pal.text) or Blitbuffer.COLOR_BLACK, function()
        if cur_ch and cur_ch.next_start_page then
            updatePreviewPage(cur_ch.next_start_page)
        else
            updatePreviewPage(total_pages)
        end
    end)
    local meta_row = HorizontalGroup:new{
        align = "center",
        btn_prev_ch,
        meta_center_slot,
        btn_next_ch,
    }

    -- Layer 2: Full-width thin minimalist slider
    scrubber_widget = MinimalSlider:new{
        current_page = cur_page,
        total_pages = total_pages,
        bar_width = inner_w,
        bar_height = slider_h,
        chapter_ticks = show_ticks and ch_ticks or nil,
        on_pick = function(picked_p)
            if active_mode ~= "page" then
                active_mode = "page"
                rebuildTabBar()
            end
            updatePreviewPage(picked_p)
        end,
    }

    -- Layer 3: [ ‹ ]    [ ↩ 119 ]   [ Page 391 › ]    [ › ]
    local arrow_w = Screen:scaleBySize(44)
    local bottom_center_w = math.max(140, inner_w - 2 * arrow_w)
    local bottom_center_slot = CenterContainer:new{
        dimen = Geom:new{ w = bottom_center_w, h = bottom_nav_h },
        HorizontalGroup:new{},
    }
    local btn_prev_page = makeIconBtn("prev", arrow_w, bottom_nav_h, Screen:scaleBySize(18), (pal and pal.text) or Blitbuffer.COLOR_BLACK,
        function() updatePreviewPage(cur_page - 1) end,
        function() updatePreviewPage(cur_page - 10) end
    )
    local btn_next_page = makeIconBtn("next", arrow_w, bottom_nav_h, Screen:scaleBySize(18), (pal and pal.text) or Blitbuffer.COLOR_BLACK,
        function() updatePreviewPage(cur_page + 1) end,
        function() updatePreviewPage(cur_page + 10) end
    )
    local bottom_nav_row = HorizontalGroup:new{
        align = "center",
        btn_prev_page,
        bottom_center_slot,
        btn_next_page,
    }

    local function rebuildBottomCenter()
        local row = HorizontalGroup:new{ align = "center" }
        local pill_h = Screen:scaleBySize(30)
        if cur_page ~= origin_page then
            local ret_btn = makeTap(FrameContainer:new{
                background = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE,
                color = (pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY,
                bordersize = thin_b,
                radius = Screen:scaleBySize(15),
                padding_left = Screen:scaleBySize(12),
                padding_right = Screen:scaleBySize(12),
                padding_top = Screen:scaleBySize(4),
                padding_bottom = Screen:scaleBySize(4),
                TextWidget:new{
                    text = "↩ " .. tostring(origin_page),
                    face = Font:getFace("smallinfofontbold", 13),
                    fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                },
            }, function()
                updatePreviewPage(origin_page)
            end, nil, true)
            table.insert(row, ret_btn)
            table.insert(row, HorizontalSpan:new{ width = Screen:scaleBySize(10) })
        end
        local go_btn = makeTap(FrameContainer:new{
            background = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
            color = (pal and pal.accent) or Blitbuffer.COLOR_BLACK,
            bordersize = thin_b,
            radius = Screen:scaleBySize(15),
            padding_left = Screen:scaleBySize(16),
            padding_right = Screen:scaleBySize(16),
            padding_top = Screen:scaleBySize(4),
            padding_bottom = Screen:scaleBySize(4),
            TextWidget:new{
                text = string.format(L("Page %d"), cur_page) .. "  ›",
                face = Font:getFace("smallinfofontbold", 13),
                fgcolor = Blitbuffer.COLOR_WHITE,
            },
        }, confirmAndJump, nil, true)
        table.insert(row, go_btn)
        bottom_center_slot[1] = row
    end

    rebuildTabBar()
    rebuildBottomCenter()

    local prev_vg = VerticalGroup:new{
        align = "left",
        top_row,
        LineWidget:new{
            background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
            dimen = Geom:new{ w = inner_w, h = 1 },
        },
        VerticalSpan:new{ width = gap_v },
        preview_touch_box,
        VerticalSpan:new{ width = gap_v },
        LineWidget:new{
            background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
            dimen = Geom:new{ w = inner_w, h = 1 },
        },
        VerticalSpan:new{ width = Screen:scaleBySize(4) },
        meta_row,
        VerticalSpan:new{ width = Screen:scaleBySize(2) },
        scrubber_widget,
        VerticalSpan:new{ width = Screen:scaleBySize(2) },
        bottom_nav_row,
    }
    prev_vg._size = nil
    prev_vg._offsets = {}
    prev_vg:getSize()

    local card_frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
        bordersize = outer_b,
        radius = Screen:scaleBySize(16),
        padding_left = pad_h,
        padding_right = pad_h,
        padding_top = pad_v,
        padding_bottom = pad_v,
        prev_vg,
    }

    local function setPreviewContent(widget, do_refresh)
        if preview_center[1] and type(preview_center[1].free) == "function" then
            pcall(preview_center[1].free, preview_center[1])
        end
        preview_center[1] = widget
        if do_refresh and modal then
            UIManager:setDirty(modal, function()
                return "ui", card_frame.dimen or modal.dimen
            end)
        end
    end

    local function setPreviewPlaceholder(msg, do_refresh)
        setPreviewContent(TextWidget:new{
            text = msg,
            face = Font:getFace("smallinfofont", 15),
            fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
            max_width = preview_img_w,
        }, do_refresh)
    end

    local function renderListTab(items, empty_msg, is_initial)
        local list_w = preview_img_w - Screen:scaleBySize(4)
        local list_h = preview_img_h - Screen:scaleBySize(4)
        if #items == 0 then
            setPreviewPlaceholder(empty_msg, not is_initial)
            return
        end
        local row_h = Screen:scaleBySize(38)
        local nav_h = Screen:scaleBySize(32)
        local per_page = math.max(3, math.floor((list_h - nav_h - Screen:scaleBySize(10)) / (row_h + 1)))
        local total_lp = math.max(1, math.ceil(#items / per_page))
        list_page_idx = math.max(1, math.min(total_lp, list_page_idx))

        local vg = VerticalGroup:new{ align = "left" }
        local s_i = (list_page_idx - 1) * per_page + 1
        local e_i = math.min(#items, s_i + per_page - 1)
        local badge_w = Screen:scaleBySize(56)
        for idx = s_i, e_i do
            local it = items[idx]
            local is_cur = (it.page == cur_page)
            local row_bg = is_cur and ((pal and pal.is_color and pal.track_bg) or Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY) or Blitbuffer.COLOR_WHITE
            local row_fg = is_cur and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or ((pal and pal.text) or Blitbuffer.COLOR_BLACK)
            local row_wg = FrameContainer:new{
                background = row_bg,
                bordersize = 0,
                radius = is_cur and Screen:scaleBySize(8) or 0,
                padding_left = Screen:scaleBySize(8),
                padding_right = Screen:scaleBySize(8),
                padding_top = 0,
                padding_bottom = 0,
                HorizontalGroup:new{
                    align = "center",
                    LeftContainer:new{
                        dimen = Geom:new{ w = list_w - badge_w - Screen:scaleBySize(20), h = row_h },
                        TextWidget:new{
                            text = it.title,
                            face = Font:getFace(is_cur and "smallinfofontbold" or "smallinfofont", 14),
                            fgcolor = row_fg,
                            max_width = list_w - badge_w - Screen:scaleBySize(24),
                        },
                    },
                    RightContainer:new{
                        dimen = Geom:new{ w = badge_w, h = row_h },
                        TextWidget:new{
                            text = it.sub,
                            face = Font:getFace("smallinfofontbold", 13),
                            fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                        },
                    },
                },
            }
            table.insert(vg, makeTap(row_wg, function()
                active_mode = "page"
                rebuildTabBar()
                updatePreviewPage(it.page)
            end, nil, true))
            if idx < e_i then
                table.insert(vg, LineWidget:new{
                    background = (pal and pal.divider) or Blitbuffer.COLOR_LIGHT_GRAY,
                    dimen = Geom:new{ w = list_w, h = 1 },
                })
            end
        end

        if total_lp > 1 then
            table.insert(vg, VerticalSpan:new{ width = Screen:scaleBySize(6) })
            local nav_btn_w = Screen:scaleBySize(48)
            local pager_row = HorizontalGroup:new{
                align = "center",
                makeIconBtn("prev", nav_btn_w, nav_h, Screen:scaleBySize(16),
                    (list_page_idx > 1) and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_LIGHT_GRAY,
                    function()
                        if list_page_idx > 1 then
                            list_page_idx = list_page_idx - 1
                            renderActiveView(false)
                        end
                    end),
                CenterContainer:new{
                    dimen = Geom:new{ w = math.max(60, list_w - 2 * nav_btn_w), h = nav_h },
                    TextWidget:new{
                        text = string.format("%d / %d", list_page_idx, total_lp),
                        face = Font:getFace("smallinfofont", 13),
                        fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                    },
                },
                makeIconBtn("next", nav_btn_w, nav_h, Screen:scaleBySize(16),
                    (list_page_idx < total_lp) and ((pal and pal.text) or Blitbuffer.COLOR_BLACK) or Blitbuffer.COLOR_LIGHT_GRAY,
                    function()
                        if list_page_idx < total_lp then
                            list_page_idx = list_page_idx + 1
                            renderActiveView(false)
                        end
                    end),
            }
            table.insert(vg, pager_row)
        end

        vg._size = nil
        vg._offsets = {}
        vg:getSize()
        setPreviewContent(vg, not is_initial)
    end

    renderActiveView = function(is_initial)
        if active_mode == "chapters" then
            renderListTab(collectChapters(), L("No chapters found in this book."), is_initial)
            return
        elseif active_mode == "bookmarks" then
            renderListTab(collectAnnotations(false), L("No bookmarks or highlights yet."), is_initial)
            return
        elseif active_mode == "notes" then
            renderListTab(collectAnnotations(true), L("No notes in this book yet."), is_initial)
            return
        end

        local cre_page = getCrePage(cur_page)
        request_seq = request_seq + 1
        local my_seq = request_seq
        if ui.thumbnail and type(ui.thumbnail.getPageThumbnail) == "function" then
            local delayed = ui.thumbnail:getPageThumbnail(cre_page, preview_img_w, preview_img_h, my_seq, function(tile, batch_id, async_resp)
                if batch_id ~= request_seq or not modal or active_mode ~= "page" then return end
                if tile and tile.bb then
                    setPreviewContent(FrameContainer:new{
                        bordersize = thin_b,
                        color = (pal and pal.divider) or Blitbuffer.COLOR_DARK_GRAY,
                        background = Blitbuffer.COLOR_WHITE,
                        radius = Screen:scaleBySize(8),
                        margin = 0,
                        padding = 0,
                        ImageWidget:new{
                            image = tile.bb,
                            image_disposable = false,
                            original_in_nightmode = false,
                        },
                    }, async_resp or not is_initial)
                else
                    setPreviewPlaceholder(string.format(L("Page %d / %d"), cur_page, total_pages), true)
                end
            end)
            if delayed then
                setPreviewPlaceholder(L("Loading page preview..."), not is_initial)
            end
        else
            setPreviewPlaceholder(string.format(L("Page %d / %d"), cur_page, total_pages), not is_initial)
        end
    end

    updatePreviewPage = function(target_p, is_initial)
        cur_page = math.max(1, math.min(total_pages, math.floor((tonumber(target_p) or cur_page) + 0.5)))
        scrubber_widget.current_page = cur_page
        if type(get_chapter_info) == "function" then
            local _, new_ch = get_chapter_info(cur_page)
            cur_ch = new_ch
        end

        local pct = math.floor((cur_page * 100) / math.max(1, total_pages) + 0.5)
        local ch_title = (cur_ch and cur_ch.title and cur_ch.title ~= "")
            and cur_ch.title
            or string.format(L("Page %d"), cur_page)
        local sub_info = string.format("%%%d  ·  %d / %d", pct, cur_page, total_pages)

        meta_center_slot[1] = VerticalGroup:new{
            align = "center",
            TextWidget:new{
                text = ch_title,
                face = Font:getFace("cfont", 15),
                bold = true,
                fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
                max_width = meta_center_w - Screen:scaleBySize(8),
            },
            VerticalSpan:new{ width = Screen:scaleBySize(2) },
            TextWidget:new{
                text = sub_info,
                face = Font:getFace("smallinfofont", 13),
                fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                max_width = meta_center_w - Screen:scaleBySize(8),
            },
        }

        rebuildBottomCenter()
        renderActiveView(is_initial)

        if not is_initial and modal then
            UIManager:setDirty(modal, function()
                return "ui", card_frame.dimen or modal.dimen
            end)
        end
    end

    local PreviewModal = InputContainer:extend{
        modal = true,
        covers_fullscreen = false,
    }
    function PreviewModal:init()
        self.dimen = Screen:getSize()
        self.card_frame = card_frame
        self[1] = CenterContainer:new{
            dimen = self.dimen,
            card_frame,
        }
        self.ges_events = {
            TapOutsidePreview = {
                GestureRange:new{ ges = "tap", range = self.dimen },
            },
        }
    end
    function PreviewModal:onShow()
        UIManager:setDirty(self, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
        return true
    end
    function PreviewModal:onTapOutsidePreview(_, ges)
        if ges and ges.pos and self.card_frame and self.card_frame.dimen
            and ges.pos:notIntersectWith(self.card_frame.dimen) then
            closeModal()
            return true
        end
        return false
    end
    function PreviewModal:onClose()
        closeModal()
        return true
    end
    function PreviewModal:onCloseWidget()
        if ui.thumbnail and type(ui.thumbnail.cancelAllThumbnailsRequests) == "function" then
            pcall(ui.thumbnail.cancelAllThumbnailsRequests, ui.thumbnail)
        end
        UIManager:setDirty(nil, function()
            return "ui", self.card_frame and self.card_frame.dimen or self.dimen
        end)
        if not confirmed_jump and type(on_close_preview) == "function" then
            UIManager:tickAfterNext(function()
                pcall(on_close_preview)
            end)
        end
    end

    modal = PreviewModal:new{}
    updatePreviewPage(cur_page, true)
    UIManager:show(modal)
end

return PagePreview
