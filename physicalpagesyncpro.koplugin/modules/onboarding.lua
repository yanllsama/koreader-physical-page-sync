--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/onboarding.lua
    Ultra-modern illustrated Welcome / Setup Wizard + Online Page Count Fetcher
    (Open Library & Google Books fallback) with automatic return on failure.
--]]--

local UIManager = require("ui/uimanager")
local InfoMessage = (_G._yanllsama_pps_alerts and _G._yanllsama_pps_alerts.InfoMessage) or require("ui/widget/infomessage")
local SpinWidget = require("ui/widget/spinwidget")
local Event = require("ui/event")
local logger = require("logger")

local function getPluginRootDir()
    local info = debug and debug.getinfo and debug.getinfo(1, "S")
    local src = info and info.source or ""
    if src:sub(1, 1) == "@" then
        local mod_dir = src:sub(2):match("^(.*)[/\\][^/\\]+$")
        if mod_dir then
            return mod_dir:match("^(.*)[/\\][^/\\]+$") or mod_dir
        end
    end
    return nil
end

local function fileExists(path)
    if not path then return false end
    local f = io.open(path, "rb")
    if f then
        f:close()
        return true
    end
    return false
end

local function attach(ReaderStatistics, deps)
    local Theme = deps.Theme
    local L = deps.L
    local getCurrentReaderUI = deps.getCurrentReaderUI
    local isFixedLayoutDocument = deps.isFixedLayoutDocument
    local getEmbeddedPageMapCount = deps.getEmbeddedPageMapCount
    local lookupBookInCatalog = deps.lookupBookInCatalog
    local detectMetadataPageCount = deps.detectMetadataPageCount
    local runFullLayoutRefreshAndThen = deps.runFullLayoutRefreshAndThen

    local function loadUiKit()
        local ok_bb, Blitbuffer = pcall(require, "ffi/blitbuffer")
        local ok_dev, Device = pcall(require, "device")
        local ok_geom, Geom = pcall(require, "ui/geometry")
        local ok_ges, GestureRange = pcall(require, "ui/gesturerange")
        local ok_font, Font = pcall(require, "ui/font")
        local ok_size, Size = pcall(require, "ui/size")
        local ok_fc, FrameContainer = pcall(require, "ui/widget/container/framecontainer")
        local ok_ic, InputContainer = pcall(require, "ui/widget/container/inputcontainer")
        local ok_cc, CenterContainer = pcall(require, "ui/widget/container/centercontainer")
        local ok_hg, HorizontalGroup = pcall(require, "ui/widget/horizontalgroup")
        local ok_hs, HorizontalSpan = pcall(require, "ui/widget/horizontalspan")
        local ok_vg, VerticalGroup = pcall(require, "ui/widget/verticalgroup")
        local ok_vs, VerticalSpan = pcall(require, "ui/widget/verticalspan")
        local ok_lw, LineWidget = pcall(require, "ui/widget/linewidget")
        local ok_tw, TextWidget = pcall(require, "ui/widget/textwidget")
        local ok_tbw, TextBoxWidget = pcall(require, "ui/widget/textboxwidget")
        local ok_img, ImageWidget = pcall(require, "ui/widget/imagewidget")

        if not (ok_bb and ok_dev and Device and Device.screen and ok_geom and ok_ges
            and ok_font and ok_size and ok_fc and ok_ic and ok_cc
            and ok_hg and ok_hs and ok_vg and ok_vs and ok_lw and ok_tw and ok_tbw) then
            return nil
        end
        return {
            Blitbuffer = Blitbuffer,
            Screen = Device.screen,
            Geom = Geom,
            GestureRange = GestureRange,
            Font = Font,
            Size = Size,
            FrameContainer = FrameContainer,
            InputContainer = InputContainer,
            CenterContainer = CenterContainer,
            HorizontalGroup = HorizontalGroup,
            HorizontalSpan = HorizontalSpan,
            VerticalGroup = VerticalGroup,
            VerticalSpan = VerticalSpan,
            LineWidget = LineWidget,
            TextWidget = TextWidget,
            TextBoxWidget = TextBoxWidget,
            ImageWidget = ok_img and ImageWidget or nil,
        }
    end

    local tap_seq = 0
    local function makeTapButton(kit, content, on_tap, enabled)
        tap_seq = tap_seq + 1
        local ev_name = "TapPpsOnb_" .. tostring(tap_seq)
        local sz = content:getSize()
        local box = kit.InputContainer:new{ content }
        box.dimen = kit.Geom:new{ x = 0, y = 0, w = sz.w, h = sz.h }
        local orig_paint = box.paintTo
        function box:paintTo(bb, x, y)
            self.dimen.x = x
            self.dimen.y = y
            return orig_paint(self, bb, x, y)
        end
        box.ges_events = {
            [ev_name] = {
                kit.GestureRange:new{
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

    local function buildActionButton(kit, pal, text, w, h, variant, on_tap)
        local Screen = kit.Screen
        local Blitbuffer = kit.Blitbuffer
        local thin_b = math.max(1, kit.Size.border.thin or 1)
        local bg, border_col, fg, is_bold

        if variant == "primary" then
            bg = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
            border_col = bg
            fg = Blitbuffer.COLOR_WHITE
            is_bold = true
        elseif variant == "secondary" then
            bg = (pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_WHITE
            border_col = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
            fg = (pal and pal.is_color and pal.accent) or Blitbuffer.COLOR_BLACK
            is_bold = true
        else
            bg = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE
            border_col = (pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY
            fg = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY
            is_bold = false
        end

        local frame = kit.FrameContainer:new{
            background = bg,
            color = border_col,
            bordersize = thin_b,
            radius = Screen:scaleBySize(11),
            padding = 0,
            kit.CenterContainer:new{
                dimen = kit.Geom:new{ w = w - 2 * thin_b, h = h - 2 * thin_b },
                kit.TextWidget:new{
                    text = text,
                    face = kit.Font:getFace(is_bold and "cfont" or "smallinfofont", is_bold and 15 or 14),
                    bold = is_bold,
                    fgcolor = fg,
                    max_width = w - Screen:scaleBySize(18),
                },
            },
        }
        return makeTapButton(kit, frame, on_tap, true)
    end

    local function showModernCardModal(kit, pal, content_vg, card_w, allow_outside_close)
        local Screen = kit.Screen
        local Blitbuffer = kit.Blitbuffer
        local pad_h = Screen:scaleBySize(20)
        local pad_v = Screen:scaleBySize(18)

        content_vg._size = nil
        content_vg._offsets = {}
        content_vg:getSize()

        local card_frame = kit.FrameContainer:new{
            background = Blitbuffer.COLOR_WHITE,
            color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
            bordersize = math.max(2, Screen:scaleBySize(2)),
            radius = Screen:scaleBySize(18),
            padding_left = pad_h,
            padding_right = pad_h,
            padding_top = pad_v,
            padding_bottom = pad_v,
            content_vg,
        }

        local Modal = kit.InputContainer:extend{
            modal = true,
            covers_fullscreen = false,
        }
        function Modal:init()
            self.dimen = Screen:getSize()
            self.card_frame = card_frame
            self[1] = kit.CenterContainer:new{
                dimen = self.dimen,
                card_frame,
            }
            if allow_outside_close then
                self.ges_events = {
                    TapOutsideOnb = {
                        kit.GestureRange:new{
                            ges = "tap",
                            range = self.dimen,
                        },
                    },
                }
            end
        end
        function Modal:onShow()
            UIManager:setDirty(self, function()
                return "ui", self.card_frame and self.card_frame.dimen or self.dimen
            end)
            return true
        end
        function Modal:onCloseWidget()
            UIManager:setDirty(nil, function()
                return "ui", self.card_frame and self.card_frame.dimen or self.dimen
            end)
        end
        function Modal:onTapOutsideOnb(_, ges)
            if ges and ges.pos and self.card_frame and self.card_frame.dimen
                and ges.pos:notIntersectWith(self.card_frame.dimen) then
                UIManager:close(self)
                return true
            end
            return false
        end
        function Modal:onClose()
            UIManager:close(self)
            return true
        end

        local modal = Modal:new{}
        UIManager:show(modal)
        return modal
    end

    -- =========================================================================
    -- 1. Online Page Count Fetcher (Open Library -> Google Books fallback)
    -- =========================================================================
    function ReaderStatistics:fetchPhysicalPagesOnline(on_return_prev)
        local function returnPrev()
            if type(on_return_prev) == "function" then
                on_return_prev()
            end
        end

        local props = (self.document and type(self.document.getProps) == "function")
            and self.document:getProps() or {}
        local book_title = (type(props.title) == "string") and props.title:match("^%s*(.-)%s*$") or ""
        local book_author = (type(props.authors) == "string") and props.authors:match("^%s*(.-)%s*$") or ""
        if book_author:find("\n") then
            book_author = book_author:match("^([^\n]+)") or book_author
        end

        if book_title == "" then
            UIManager:show(InfoMessage:new{
                text = L("Book title not found in metadata."),
                timeout = 3,
                dismiss_callback = returnPrev,
            })
            return
        end

        local ok_nm, NetworkMgr = pcall(require, "ui/network/manager")
        if ok_nm and NetworkMgr and type(NetworkMgr.isOnline) == "function" then
            local ok_on, is_on = pcall(NetworkMgr.isOnline, NetworkMgr)
            if ok_on and is_on == false then
                UIManager:show(InfoMessage:new{
                    text = L("No internet connection. Please connect to Wi-Fi and try again."),
                    timeout = 4,
                    dismiss_callback = returnPrev,
                })
                return
            end
        end

        local searching_msg = InfoMessage:new{
            text = L("Searching online for page count..."),
        }
        UIManager:show(searching_msg)

        UIManager:tickAfterNext(function()
            local fetched_results = {}
            local fetch_error = nil

            local ok_req, err_req = pcall(function()
                local https = require("ssl.https")
                local ltn12 = require("ltn12")
                local json = require("json")
                local ok_http, socket_http = pcall(require, "socket.http")
                if ok_http and socket_http then
                    socket_http.TIMEOUT = 10
                end
                if https then
                    https.TIMEOUT = 10
                end

                local function urlencode(s)
                    return string.gsub(tostring(s or ""), "([^%w%-_%.%~])", function(c)
                        return string.format("%%%02X", string.byte(c))
                    end):gsub(" ", "+")
                end

                local function doRequest(url)
                    local body = {}
                    local _, code = https.request{
                        url = url,
                        sink = ltn12.sink.table(body),
                        protocol = "any",
                    }
                    if code == 200 then
                        local ok_j, decoded = pcall(json.decode, table.concat(body))
                        if ok_j and type(decoded) == "table" then
                            return decoded
                        end
                        fetch_error = "JSON parse error"
                        return nil
                    else
                        fetch_error = "HTTP " .. tostring(code)
                        return nil
                    end
                end

                local seen_pages = {}
                local function addResult(pages, title, author)
                    local p = math.floor(tonumber(pages) or 0)
                    if p > 10 and p < 10000 then
                        local key = tostring(p) .. "|" .. tostring(title or "")
                        if not seen_pages[key] then
                            seen_pages[key] = true
                            table.insert(fetched_results, {
                                pages = p,
                                title = title or book_title,
                                author = author or "",
                            })
                        end
                    end
                end

                -- 1) Open Library
                local ol_url = "https://openlibrary.org/search.json?title=" .. urlencode(book_title)
                if book_author ~= "" then
                    ol_url = ol_url .. "&author=" .. urlencode(book_author)
                end
                ol_url = ol_url .. "&fields=title,author_name,number_of_pages_median&limit=8"
                local ol_data = doRequest(ol_url)
                if ol_data and type(ol_data.docs) == "table" then
                    for _, doc in ipairs(ol_data.docs) do
                        local author = (type(doc.author_name) == "table" and doc.author_name[1]) or ""
                        addResult(doc.number_of_pages_median, doc.title, author)
                    end
                end

                -- 2) Fallback: Google Books
                if #fetched_results == 0 then
                    fetch_error = nil
                    local gb_q = urlencode(book_title)
                    if book_author ~= "" then
                        gb_q = gb_q .. "+" .. urlencode(book_author)
                    end
                    local gb_url = "https://www.googleapis.com/books/v1/volumes?q=" .. gb_q .. "&maxResults=8"
                    local gb_data = doRequest(gb_url)
                    if gb_data and type(gb_data.items) == "table" then
                        for _, item in ipairs(gb_data.items) do
                            local vi = item and item.volumeInfo
                            if vi then
                                local pages = tonumber(vi.pageCount) or tonumber(vi.printedPageCount)
                                local author = (type(vi.authors) == "table" and vi.authors[1]) or ""
                                addResult(pages, vi.title, author)
                            end
                        end
                    end
                end
            end)

            UIManager:close(searching_msg)

            if not ok_req then
                fetch_error = tostring(err_req)
            end

            local function confirmAndApply(picked_pages)
                UIManager:show(SpinWidget:new{
                    value = picked_pages,
                    value_min = 1,
                    value_max = 9999,
                    ok_always_enabled = true,
                    ok_text = L("Confirm"),
                    title_text = L("Confirm Page Count"),
                    callback = function(spin)
                        self:applyQuickSuggestedSync(spin.value, false)
                    end,
                })
            end

            if #fetched_results == 0 then
                local err_msg
                if fetch_error then
                    err_msg = string.format(L("Could not fetch page count online: %s"), tostring(fetch_error))
                else
                    err_msg = string.format(L("No matching edition found online for \"%s\"."), book_title)
                end
                UIManager:show(InfoMessage:new{
                    text = err_msg,
                    timeout = 4,
                    dismiss_callback = returnPrev,
                })
                return
            end

            if #fetched_results == 1 then
                confirmAndApply(fetched_results[1].pages)
                return
            end

            -- Multiple editions: show sleek modern picker card
            local kit = loadUiKit()
            local pal = Theme.getPalette()
            if not kit then
                confirmAndApply(fetched_results[1].pages)
                return
            end

            local Screen = kit.Screen
            local sw = Screen:getWidth()
            local card_w = math.max(Screen:scaleBySize(310), math.min(math.floor(sw * 0.86), Screen:scaleBySize(560)))
            local inner_w = card_w - Screen:scaleBySize(44)
            local modal_ref = nil

            local vg = kit.VerticalGroup:new{ align = "center" }
            table.insert(vg, kit.TextWidget:new{
                text = L("Select Edition"),
                face = kit.Font:getFace("cfont", 18),
                bold = true,
                fgcolor = (pal and pal.text) or kit.Blitbuffer.COLOR_BLACK,
                max_width = inner_w,
            })
            table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(10) })

            local max_show = math.min(6, #fetched_results)
            local btn_h = Screen:scaleBySize(38)
            for i = 1, max_show do
                local res = fetched_results[i]
                local lbl = string.format(L("%d pages — %s"), res.pages, res.title)
                if res.author ~= "" then
                    lbl = lbl .. " (" .. res.author .. ")"
                end
                table.insert(vg, buildActionButton(kit, pal, lbl, inner_w, btn_h, i == 1 and "secondary" or "subtle", function()
                    if modal_ref then UIManager:close(modal_ref) end
                    confirmAndApply(res.pages)
                end))
                table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(7) })
            end

            table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(4) })
            table.insert(vg, buildActionButton(kit, pal, "← " .. L("Back"), inner_w, Screen:scaleBySize(36), "subtle", function()
                if modal_ref then UIManager:close(modal_ref) end
                returnPrev()
            end))

            modal_ref = showModernCardModal(kit, pal, vg, card_w, true)
        end)
    end

    -- =========================================================================
    -- 2. Modern Page Count Entry Method Step (Fetch Online vs Enter Manually)
    -- =========================================================================
    function ReaderStatistics:showPageCountMethodDialog(on_back)
        local kit = loadUiKit()
        local pal = Theme.getPalette()
        if not kit then
            self:promptEnterPhysicalPages(true)
            return
        end

        local Screen = kit.Screen
        local sw = Screen:getWidth()
        local card_w = math.max(Screen:scaleBySize(310), math.min(math.floor(sw * 0.84), Screen:scaleBySize(540)))
        local inner_w = card_w - Screen:scaleBySize(44)
        local btn_h = Screen:scaleBySize(42)
        local modal_ref = nil

        local vg = kit.VerticalGroup:new{ align = "center" }
        table.insert(vg, kit.TextWidget:new{
            text = L("Choose Page Count Method"),
            face = kit.Font:getFace("cfont", 19),
            bold = true,
            fgcolor = (pal and pal.text) or kit.Blitbuffer.COLOR_BLACK,
            max_width = inner_w,
        })
        table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(8) })
        table.insert(vg, kit.TextBoxWidget:new{
            text = L("How would you like to enter the physical page count for this book?"),
            face = kit.Font:getFace("smallinfofont", 14),
            fgcolor = (pal and pal.muted) or kit.Blitbuffer.COLOR_DARK_GRAY,
            alignment = "center",
            width = inner_w,
        })
        table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(16) })

        table.insert(vg, buildActionButton(kit, pal, L("Fetch Online"), inner_w, btn_h, "primary", function()
            if modal_ref then UIManager:close(modal_ref) end
            self:fetchPhysicalPagesOnline(function()
                self:showPageCountMethodDialog(on_back)
            end)
        end))
        table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(9) })

        table.insert(vg, buildActionButton(kit, pal, L("Enter Manually"), inner_w, btn_h, "secondary", function()
            if modal_ref then UIManager:close(modal_ref) end
            self:promptEnterPhysicalPages(true)
        end))

        if type(on_back) == "function" then
            table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(9) })
            table.insert(vg, buildActionButton(kit, pal, "← " .. L("Back"), inner_w, Screen:scaleBySize(36), "subtle", function()
                if modal_ref then UIManager:close(modal_ref) end
                on_back()
            end))
        end

        modal_ref = showModernCardModal(kit, pal, vg, card_w, true)
    end

    -- =========================================================================
    -- 3. Modern Font Step (replaces legacy ButtonDialog)
    -- =========================================================================
    function ReaderStatistics:openFontTabForWizard()
        local cur_size = (self.ui and self.ui.font and self.ui.font.configurable and self.ui.font.configurable.font_size)
            or (self.document and self.document.configurable and self.document.configurable.font_size)
            or 22

        UIManager:show(SpinWidget:new{
            value = cur_size,
            value_min = 12,
            value_max = 255,
            value_step = 0.5,
            value_hold_step = 2,
            precision = "%.1f",
            ok_always_enabled = true,
            ok_text = L("Save & Continue"),
            title_text = L("Select Font Size"),
            callback = function(spin)
                local new_size = spin.value
                if self.ui and self.ui.font and type(self.ui.font.onSetFontSize) == "function" then
                    self.ui._yanllsama_wizard_waiting_font = true
                    self.ui.font:onSetFontSize(new_size)
                    self.ui._yanllsama_wizard_waiting_font = nil
                    self.ui._yanllsama_font_changed_pending = nil
                elseif self.document and self.document.configurable then
                    self.document.configurable.font_size = new_size
                end
                runFullLayoutRefreshAndThen(self.ui, nil, nil, function()
                    self:showPageCountMethodDialog(function()
                        self:showOnboardingFontStep()
                    end)
                end)
            end,
        })
    end

    function ReaderStatistics:showOnboardingFontStep()
        local kit = loadUiKit()
        local pal = Theme.getPalette()
        if not kit then
            self:showPageCountMethodDialog()
            return
        end

        local Screen = kit.Screen
        local sw = Screen:getWidth()
        local card_w = math.max(Screen:scaleBySize(310), math.min(math.floor(sw * 0.84), Screen:scaleBySize(540)))
        local inner_w = card_w - Screen:scaleBySize(44)
        local btn_h = Screen:scaleBySize(42)
        local modal_ref = nil

        local vg = kit.VerticalGroup:new{ align = "center" }
        table.insert(vg, kit.TextWidget:new{
            text = L("Select Font Size"),
            face = kit.Font:getFace("cfont", 19),
            bold = true,
            fgcolor = (pal and pal.text) or kit.Blitbuffer.COLOR_BLACK,
            max_width = inner_w,
        })
        table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(8) })
        table.insert(vg, kit.TextBoxWidget:new{
            text = L("Have you set your preferred font size for this book?"),
            face = kit.Font:getFace("smallinfofont", 14),
            fgcolor = (pal and pal.muted) or kit.Blitbuffer.COLOR_DARK_GRAY,
            alignment = "center",
            width = inner_w,
        })
        table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(16) })

        table.insert(vg, buildActionButton(kit, pal, L("Yes, Continue"), inner_w, btn_h, "primary", function()
            if modal_ref then UIManager:close(modal_ref) end
            self:showPageCountMethodDialog(function()
                self:showOnboardingFontStep()
            end)
        end))
        table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(9) })
        table.insert(vg, buildActionButton(kit, pal, L("No, Adjust Font"), inner_w, btn_h, "secondary", function()
            if modal_ref then UIManager:close(modal_ref) end
            self:openFontTabForWizard()
        end))

        modal_ref = showModernCardModal(kit, pal, vg, card_w, true)
    end

    -- =========================================================================
    -- 4. Ultra-Modern Illustrated Welcome Card
    -- =========================================================================
    function ReaderStatistics:showModernWelcomeWizard(is_manual)
        if not self.ui or not self.ui.doc_settings or not self.document then return end
        if isFixedLayoutDocument(self.document) then return end

        local kit = loadUiKit()
        local pal = Theme.getPalette()
        if not kit then return end

        local Screen = kit.Screen
        local sw, sh = Screen:getWidth(), Screen:getHeight()
        local card_w = math.max(Screen:scaleBySize(320), math.min(math.floor(sw * 0.88), Screen:scaleBySize(580)))
        local inner_w = card_w - Screen:scaleBySize(44)
        local thin_b = math.max(1, kit.Size.border.thin or 1)
        local modal_ref = nil

        local function closeMe()
            if modal_ref then
                UIManager:close(modal_ref)
                modal_ref = nil
            end
        end

        local function dismissLater()
            closeMe()
            if not is_manual then
                local new_count = (tonumber(self.ui.doc_settings:readSetting("yanllsama_sync_prompt_later_count")) or 0) + 1
                self.ui.doc_settings:saveSetting("yanllsama_sync_prompt_later_count", new_count)
                if new_count >= 3 then
                    self.ui.doc_settings:saveSetting("yanllsama_sync_prompt_dismissed", true)
                end
            end
        end

        local function dismissForever()
            closeMe()
            self.ui.doc_settings:saveSetting("yanllsama_sync_prompt_dismissed", true)
        end

        local vg = kit.VerticalGroup:new{ align = "center" }

        -- Banner Illustration (color banner on color e-ink screens, B&W banner on monochrome screens)
        local root_dir = getPluginRootDir()
        local is_color_hw = (Theme and type(Theme.hasColorHardware) == "function" and Theme.hasColorHardware()) or false
        local color_path = root_dir and (root_dir .. "/assets/welcome_banner_color.jpg") or nil
        local bw_path = root_dir and (root_dir .. "/assets/welcome_banner.jpg") or nil
        local banner_path = (is_color_hw and fileExists(color_path)) and color_path or bw_path
        if kit.ImageWidget and banner_path and fileExists(banner_path) then
            local img_w = inner_w - 2 * thin_b
            local img_h = math.min(math.floor(sh * 0.27), math.floor(img_w * 0.56))
            local ok_img, img_wg = pcall(function()
                return kit.ImageWidget:new{
                    file = banner_path,
                    width = img_w,
                    height = img_h,
                    scale_factor = 0,
                    stretch_limit_percentage = 8,
                }
            end)
            if ok_img and img_wg then
                local img_frame = kit.FrameContainer:new{
                    background = kit.Blitbuffer.COLOR_WHITE,
                    color = (pal and pal.divider) or kit.Blitbuffer.COLOR_LIGHT_GRAY,
                    bordersize = thin_b,
                    radius = Screen:scaleBySize(12),
                    padding = Screen:scaleBySize(2),
                    img_wg,
                }
                table.insert(vg, img_frame)
                table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(12) })
            end
        end

        -- Check smart suggestions (Embedded -> Catalog -> Metadata)
        local embedded_count = getEmbeddedPageMapCount(self.ui)
        local catalog_pages = (not embedded_count) and lookupBookInCatalog(self.ui) or nil
        local meta_pages = (not embedded_count and not catalog_pages) and detectMetadataPageCount(self.ui) or nil

        local title_text = L("Welcome to Physical Page Sync Pro")
        local desc_text = L("Sync your e-reader pages with the real printed book for accurate reading speed, page numbers, and goals.")
        local primary_label = L("Yes, Set Up")
        local primary_cb = function()
            closeMe()
            self:showOnboardingFontStep()
        end
        local alt_label, alt_cb = nil, nil

        if embedded_count then
            desc_text = string.format(
                L("This EPUB already includes the publisher's real page numbers (%d pages).\nHow would you like to sync?"),
                embedded_count
            )
            primary_label = string.format(L("Use Embedded Pages (%d)"), embedded_count)
            primary_cb = function()
                closeMe()
                self:applyQuickSuggestedSync(embedded_count, true)
            end
            alt_label = L("Yes, Set Up")
            alt_cb = function()
                closeMe()
                self:showOnboardingFontStep()
            end
        elseif catalog_pages then
            desc_text = string.format(
                L("Found saved page count (%d pages) for this book in Book Memory.\nWould you like to apply it now?"),
                catalog_pages
            )
            primary_label = string.format(L("Apply %d Pages"), catalog_pages)
            primary_cb = function()
                closeMe()
                self:applyQuickSuggestedSync(catalog_pages, false)
            end
            alt_label = L("Enter Different Count")
            alt_cb = function()
                closeMe()
                self:showOnboardingFontStep()
            end
        elseif meta_pages then
            desc_text = string.format(
                L("Book metadata lists %d pages.\nWould you like to set up Physical Page Sync with this count?"),
                meta_pages
            )
            primary_label = string.format(L("Use %d Pages"), meta_pages)
            primary_cb = function()
                closeMe()
                self:applyQuickSuggestedSync(meta_pages, false)
            end
            alt_label = L("Enter Different Count")
            alt_cb = function()
                closeMe()
                self:showOnboardingFontStep()
            end
        end

        table.insert(vg, kit.TextWidget:new{
            text = title_text,
            face = kit.Font:getFace("cfont", 18),
            bold = true,
            fgcolor = (pal and pal.text) or kit.Blitbuffer.COLOR_BLACK,
            max_width = inner_w,
        })
        table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(6) })
        table.insert(vg, kit.TextBoxWidget:new{
            text = desc_text,
            face = kit.Font:getFace("smallinfofont", 13),
            fgcolor = (pal and pal.muted) or kit.Blitbuffer.COLOR_DARK_GRAY,
            alignment = "center",
            width = inner_w,
        })
        table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(14) })

        local btn_h = Screen:scaleBySize(40)
        table.insert(vg, buildActionButton(kit, pal, primary_label, inner_w, btn_h, "primary", primary_cb))

        if alt_label and alt_cb then
            table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(8) })
            table.insert(vg, buildActionButton(kit, pal, alt_label, inner_w, Screen:scaleBySize(36), "secondary", alt_cb))
        end

        table.insert(vg, kit.VerticalSpan:new{ width = Screen:scaleBySize(8) })
        local half_gap = Screen:scaleBySize(8)
        local half_w = math.floor((inner_w - half_gap) / 2)
        local sub_h = Screen:scaleBySize(36)
        local bottom_row = kit.HorizontalGroup:new{
            align = "center",
            buildActionButton(kit, pal, L("Not Now"), half_w, sub_h, "subtle", dismissLater),
            kit.HorizontalSpan:new{ width = half_gap },
            buildActionButton(kit, pal, L("Don't Ask Again"), inner_w - half_gap - half_w, sub_h, "subtle", dismissForever),
        }
        table.insert(vg, bottom_row)

        modal_ref = showModernCardModal(kit, pal, vg, card_w, false)
    end

    function ReaderStatistics:startOnboardingWizardManual()
        if not self.ui or not self.ui.doc_settings or not self.document then return end
        if isFixedLayoutDocument(self.document) then
            UIManager:show(InfoMessage:new{
                text = L("Physical Page Sync is only for reflowable books (EPUB, etc.), not fixed-layout files (PDF, CBZ, DJVU)."),
                timeout = 3,
            })
            return
        end
        self:showModernWelcomeWizard(true)
    end

    function ReaderStatistics:maybeShowOnboardingWizard()
        if not self.ui or not self.ui.doc_settings or not self.document then return end
        if isFixedLayoutDocument(self.document) then return end
        if not Theme.isWizardEnabled() then return end
        if self.ui._yanllsama_onboarding_shown then return end
        if self.ui.doc_settings:readSetting("yanllsama_sync_enabled") == false then return end

        local existing_phys = tonumber(self.ui.doc_settings:readSetting("yanllsama_physical_pages"))
        if existing_phys and existing_phys > 0 then return end
        if self.ui.doc_settings:readSetting("yanllsama_sync_prompt_dismissed") == true then return end

        local later_count = tonumber(self.ui.doc_settings:readSetting("yanllsama_sync_prompt_later_count")) or 0
        if later_count >= 3 then return end

        local min_screens = Theme.getWizardMinScreens()
        local total_screens = self.document.getPageCount and self.document:getPageCount() or 0
        if min_screens > 0 and total_screens > 0 and total_screens < min_screens then
            return
        end

        self.ui._yanllsama_onboarding_shown = true

        if self.ui._yanllsama_onboarding_task then
            UIManager:unschedule(self.ui._yanllsama_onboarding_task)
        end
        local owner_ui = self.ui
        local onboarding_task
        onboarding_task = function()
            if owner_ui then
                owner_ui._yanllsama_onboarding_task = nil
            end
            if getCurrentReaderUI() ~= owner_ui then return end
            if not self.ui or not self.ui.doc_settings or not self.document then return end
            local cur_phys = tonumber(self.ui.doc_settings:readSetting("yanllsama_physical_pages"))
            if cur_phys and cur_phys > 0 then return end
            self:showModernWelcomeWizard(false)
        end
        owner_ui._yanllsama_onboarding_task = onboarding_task
        UIManager:scheduleIn(0.6, onboarding_task)
    end
end

return {
    attach = attach,
}
