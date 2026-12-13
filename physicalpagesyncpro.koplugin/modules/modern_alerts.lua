--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/modern_alerts.lua
    Drop-in modern card replacements for InfoMessage & ConfirmBox used exclusively
    inside Physical Page Sync Pro:
      - Clean rounded card layout with comfortable multi-line typography (TextBoxWidget)
      - Automatic title + body separation (never crams long text on one line)
      - Contextual crisp vector badge icons (success, lock, warn, pause, search, info)
      - Full compatibility with timeout, dismiss_callback, ok_callback, cancel_callback,
        and UIManager:close(widget).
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
local InputContainer = require("ui/widget/container/inputcontainer")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Widget = require("ui/widget/widget")
local _ = require("gettext")

local Screen = Device.screen

local ModernAlerts = {}

local function getTheme()
    return _G._yanllsama_pps_theme
end

local function getPalette()
    local th = getTheme()
    if th and type(th.getPalette) == "function" then
        return th.getPalette()
    end
    return nil
end

local function isTurkish()
    local lang_mod = _G._yanllsama_pps_lang
    if lang_mod and type(lang_mod.detectLangCode) == "function" then
        return lang_mod.detectLangCode() == "tr"
    end
    return false
end

local function classifyMessage(text, is_confirm)
    local low = tostring(text or ""):lower()
    if low:find("duraklat") or low:find("pause") or low:find("1 dakika") or low:find("1 minute") then
        return "pause", isTurkish() and "İstatistikler Duraklatıldı" or "Statistics Paused"
    end
    if low:find("kilit") or low:find("lock") or low:find("🔒") then
        return "lock", isTurkish() and "Düzen Kilidi" or "Layout Lock"
    end
    if low:find("aranıyor") or low:find("searching") or low:find("internet") or low:find("wi%-fi") or low:find("online") then
        return "search", isTurkish() and "Çevrimiçi Arama" or "Online Search"
    end
    if low:find("hata") or low:find("error") or low:find("sıfırla") or low:find("reset")
        or low:find("bulunamad") or low:find("not found") or low:find("çekilemedi")
        or low:find("could not") or low:find("failed") or low:find("yalnızca") or low:find("only for") then
        return "warn", is_confirm and (isTurkish() and "Onay Gerekli" or "Confirmation") or (isTurkish() and "Uyarı" or "Notice")
    end
    if low:find("kaydedildi") or low:find("saved") or low:find("uygulandı") or low:find("applied")
        or low:find("başlatıldı") or low:find("resumed") or low:find("tamam") or low:find("dönüştürüldü")
        or low:find("converted") or low:find("güncellendi") or low:find("updated") then
        return "success", isTurkish() and "Tamamlandı" or "Done"
    end
    if is_confirm then
        return "info", isTurkish() and "Onay" or "Confirm"
    end
    return "info", isTurkish() and "Bilgi" or "Info"
end

local function splitTitleAndBody(raw_text, default_title)
    local txt = tostring(raw_text or ""):gsub("\r\n", "\n"):match("^%s*(.-)%s*$") or ""
    -- Strip leading emoji if present since we draw a crisp vector badge icon
    txt = txt:gsub("^🔒%s*", ""):gsub("^⚙️%s*", ""):gsub("^✓%s*", "")
    local nl = txt:find("\n", 1, true)
    if nl then
        local first = txt:sub(1, nl - 1):match("^%s*(.-)%s*$") or ""
        local rest = txt:sub(nl + 1):match("^%s*(.-)%s*$") or ""
        if first ~= "" and rest ~= "" and #first <= 46 then
            return first, rest
        end
    end
    return default_title, txt
end

-- Crisp vector icon badge painted directly onto Blitbuffer (e-ink & color friendly)
local AlertIconBadge = Widget:extend{
    kind = "info",
    size = 38,
    pal = nil,
}
function AlertIconBadge:init()
    self.size = self.size or Screen:scaleBySize(38)
    self.dimen = Geom:new{ w = self.size, h = self.size }
end
function AlertIconBadge:getSize()
    return self.dimen
end
function AlertIconBadge:paintTo(bb, x, y)
    local s = self.size
    local r = math.floor(s / 2)
    local cx = x + r
    local cy = y + r
    local pal = self.pal
    local th = getTheme()

    local bg = (pal and pal.is_color and pal.accent_soft_bg) or Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
    local fg = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
    if self.kind == "success" then
        bg = (pal and pal.is_color and pal.success_soft_bg) or Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
        fg = (pal and pal.success) or Blitbuffer.COLOR_BLACK
    elseif self.kind == "warn" then
        bg = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_LIGHT_GRAY
        fg = Blitbuffer.COLOR_BLACK
    end

    if th and th.paintCircle then
        th.paintCircle(bb, cx, cy, r, fg)
        th.paintCircle(bb, cx, cy, math.max(4, r - math.max(2, Screen:scaleBySize(2))), bg)
    else
        bb:paintRect(x, y, s, s, bg)
    end

    local stroke = math.max(2, Screen:scaleBySize(2))
    if self.kind == "success" then
        -- Vector checkmark ✓
        local len1 = math.floor(s * 0.16)
        local len2 = math.floor(s * 0.28)
        local sx = cx - math.floor(s * 0.20)
        local sy = cy
        for i = 0, len1 do
            bb:paintRect(sx + i, sy + i, stroke, stroke, fg)
        end
        local mx = sx + len1
        local my = sy + len1
        for i = 0, len2 do
            bb:paintRect(mx + i, my - i, stroke, stroke, fg)
        end
    elseif self.kind == "lock" then
        -- Vector padlock
        local bw = math.floor(s * 0.36)
        local bh = math.floor(s * 0.28)
        local bx = cx - math.floor(bw / 2)
        local by = cy - math.floor(bh * 0.1)
        bb:paintRect(bx, by, bw, bh, fg)
        local sw = math.floor(bw * 0.56)
        local sh = math.floor(bh * 0.7)
        local shx = cx - math.floor(sw / 2)
        local shy = by - sh + stroke
        bb:paintRect(shx, shy, sw, stroke, fg)
        bb:paintRect(shx, shy, stroke, sh, fg)
        bb:paintRect(shx + sw - stroke, shy, stroke, sh, fg)
    elseif self.kind == "pause" then
        -- Vector pause bars ⏸
        local bar_w = math.max(3, math.floor(s * 0.12))
        local bar_h = math.floor(s * 0.38)
        local gap = math.max(3, math.floor(s * 0.12))
        bb:paintRect(cx - gap - bar_w + 1, cy - math.floor(bar_h / 2), bar_w, bar_h, fg)
        bb:paintRect(cx + gap - 1, cy - math.floor(bar_h / 2), bar_w, bar_h, fg)
    elseif self.kind == "search" then
        -- Vector magnifier
        local mr = math.max(4, math.floor(s * 0.17))
        local mcx = cx - math.floor(s * 0.05)
        local mcy = cy - math.floor(s * 0.05)
        if th and th.paintCircle then
            th.paintCircle(bb, mcx, mcy, mr, fg)
            th.paintCircle(bb, mcx, mcy, math.max(2, mr - stroke), bg)
        end
        local hlen = math.floor(s * 0.18)
        for i = 0, hlen do
            bb:paintRect(mcx + mr - 1 + i, mcy + mr - 1 + i, stroke, stroke, fg)
        end
    elseif self.kind == "warn" then
        -- Vector exclamation !
        local bar_h = math.floor(s * 0.28)
        bb:paintRect(cx - math.floor(stroke / 2), cy - math.floor(s * 0.22), stroke + 1, bar_h, fg)
        bb:paintRect(cx - math.floor(stroke / 2), cy + math.floor(s * 0.13), stroke + 1, stroke + 1, fg)
    else
        -- Vector info i
        bb:paintRect(cx - math.floor(stroke / 2), cy - math.floor(s * 0.22), stroke + 1, stroke + 1, fg)
        bb:paintRect(cx - math.floor(stroke / 2), cy - math.floor(s * 0.06), stroke + 1, math.floor(s * 0.28), fg)
    end
end

local tap_seq = 0
local function makeBtn(label, w, h, variant, pal, on_tap)
    tap_seq = tap_seq + 1
    local ev = "TapAlertBtn_" .. tostring(tap_seq)
    local thin_b = math.max(1, Size.border.thin or 1)
    local bg = (pal and pal.is_color and pal.pill_bg) or Blitbuffer.COLOR_WHITE
    local bc = (pal and pal.accent_border) or Blitbuffer.COLOR_DARK_GRAY
    local fg = (pal and pal.text) or Blitbuffer.COLOR_BLACK
    local is_b = false
    if variant == "primary" then
        bg = (pal and pal.accent) or Blitbuffer.COLOR_BLACK
        bc = bg
        fg = Blitbuffer.COLOR_WHITE
        is_b = true
    end
    local frame = FrameContainer:new{
        background = bg,
        color = bc,
        bordersize = thin_b,
        radius = Screen:scaleBySize(10),
        padding = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = w - 2 * thin_b, h = h - 2 * thin_b },
            TextWidget:new{
                text = label,
                face = Font:getFace(is_b and "smallinfofontbold" or "smallinfofont", 14),
                fgcolor = fg,
                max_width = w - Screen:scaleBySize(12),
            },
        },
    }
    local sz = frame:getSize()
    local box = InputContainer:new{ frame }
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
        if type(on_tap) == "function" then on_tap() end
        return true
    end
    return box
end

-- =============================================================================
-- 1. Modern InfoMessage Drop-in Replacement
-- =============================================================================
local ModernInfoMessage = InputContainer:extend{
    modal = false,
    covers_fullscreen = false,
    text = "",
    timeout = nil,
    dismiss_callback = nil,
    icon_kind = nil,
    title = nil,
}

function ModernInfoMessage:init()
    self.dimen = Screen:getSize()
    local pal = getPalette()
    local sw = Screen:getWidth()
    local outer_b = math.max(2, Screen:scaleBySize(2))
    local pad_h = Screen:scaleBySize(18)
    local pad_v = Screen:scaleBySize(16)
    local card_w = math.max(Screen:scaleBySize(300), math.min(math.floor(sw * 0.82), Screen:scaleBySize(520)))
    local inner_w = card_w - 2 * pad_h - 2 * outer_b

    local kind, auto_title = classifyMessage(self.text, false)
    if self.icon_kind then kind = self.icon_kind end
    local title_txt, body_txt = splitTitleAndBody(self.text, self.title or auto_title)

    local icon_sz = Screen:scaleBySize(38)
    local icon_gap = Screen:scaleBySize(14)
    local text_w = math.max(140, inner_w - icon_sz - icon_gap)

    local text_col = VerticalGroup:new{
        align = "left",
        TextWidget:new{
            text = title_txt,
            face = Font:getFace("cfont", 16),
            bold = true,
            fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
            max_width = text_w,
        },
        VerticalSpan:new{ width = Screen:scaleBySize(5) },
        TextBoxWidget:new{
            text = body_txt,
            face = Font:getFace("smallinfofont", 14),
            fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
            width = text_w,
            alignment = "left",
        },
    }

    local row = HorizontalGroup:new{
        align = "center",
        AlertIconBadge:new{ kind = kind, size = icon_sz, pal = pal },
        HorizontalSpan:new{ width = icon_gap },
        text_col,
    }

    self.card_frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
        bordersize = outer_b,
        radius = Screen:scaleBySize(16),
        padding_left = pad_h,
        padding_right = pad_h,
        padding_top = pad_v,
        padding_bottom = pad_v,
        row,
    }
    self[1] = CenterContainer:new{
        dimen = self.dimen,
        self.card_frame,
    }

    self.ges_events = {
        TapDismissAlert = {
            GestureRange:new{ ges = "tap", range = self.dimen },
        },
    }
end

function ModernInfoMessage:onShow()
    UIManager:setDirty(self, function()
        return "ui", self.card_frame and self.card_frame.dimen or self.dimen
    end)
    if self.timeout and self.timeout > 0 then
        self._timeout_fn = function()
            self._timeout_fn = nil
            UIManager:close(self)
        end
        UIManager:scheduleIn(self.timeout, self._timeout_fn)
    end
    return true
end

function ModernInfoMessage:onTapDismissAlert()
    UIManager:close(self)
    return true
end

function ModernInfoMessage:onClose()
    UIManager:close(self)
    return true
end

function ModernInfoMessage:onCloseWidget()
    if self._timeout_fn then
        UIManager:unschedule(self._timeout_fn)
        self._timeout_fn = nil
    end
    UIManager:setDirty(nil, function()
        return "ui", self.card_frame and self.card_frame.dimen or self.dimen
    end)
    if not self._dismissed and type(self.dismiss_callback) == "function" then
        self._dismissed = true
        self.dismiss_callback()
    end
end

-- =============================================================================
-- 2. Modern ConfirmBox Drop-in Replacement
-- =============================================================================
local ModernConfirmBox = InputContainer:extend{
    modal = true,
    covers_fullscreen = false,
    text = "",
    ok_text = nil,
    cancel_text = nil,
    ok_callback = nil,
    cancel_callback = nil,
    icon_kind = nil,
    title = nil,
}

function ModernConfirmBox:init()
    self.dimen = Screen:getSize()
    local pal = getPalette()
    local sw = Screen:getWidth()
    local outer_b = math.max(2, Screen:scaleBySize(2))
    local pad_h = Screen:scaleBySize(18)
    local pad_v = Screen:scaleBySize(16)
    local card_w = math.max(Screen:scaleBySize(310), math.min(math.floor(sw * 0.84), Screen:scaleBySize(540)))
    local inner_w = card_w - 2 * pad_h - 2 * outer_b

    local kind, auto_title = classifyMessage(self.text, true)
    if self.icon_kind then kind = self.icon_kind end
    local title_txt, body_txt = splitTitleAndBody(self.text, self.title or auto_title)

    local icon_sz = Screen:scaleBySize(38)
    local icon_gap = Screen:scaleBySize(14)
    local text_w = math.max(140, inner_w - icon_sz - icon_gap)

    local top_row = HorizontalGroup:new{
        align = "center",
        AlertIconBadge:new{ kind = kind, size = icon_sz, pal = pal },
        HorizontalSpan:new{ width = icon_gap },
        VerticalGroup:new{
            align = "left",
            TextWidget:new{
                text = title_txt,
                face = Font:getFace("cfont", 17),
                bold = true,
                fgcolor = (pal and pal.text) or Blitbuffer.COLOR_BLACK,
                max_width = text_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            TextBoxWidget:new{
                text = body_txt,
                face = Font:getFace("smallinfofont", 14),
                fgcolor = (pal and pal.muted) or Blitbuffer.COLOR_DARK_GRAY,
                width = text_w,
                alignment = "left",
            },
        },
    }

    local btn_h = Screen:scaleBySize(38)
    local btn_gap = Screen:scaleBySize(10)
    local half_w = math.floor((inner_w - btn_gap) / 2)
    local cancel_lbl = self.cancel_text or _("Cancel")
    local ok_lbl = self.ok_text or _("OK")

    local btn_cancel = makeBtn(cancel_lbl, half_w, btn_h, "subtle", pal, function()
        UIManager:close(self)
        if type(self.cancel_callback) == "function" then
            self.cancel_callback()
        end
    end)
    local btn_ok = makeBtn(ok_lbl, inner_w - btn_gap - half_w, btn_h, "primary", pal, function()
        UIManager:close(self)
        if type(self.ok_callback) == "function" then
            self.ok_callback()
        end
    end)

    local body_vg = VerticalGroup:new{
        align = "left",
        top_row,
        VerticalSpan:new{ width = Screen:scaleBySize(16) },
        HorizontalGroup:new{
            align = "center",
            btn_cancel,
            HorizontalSpan:new{ width = btn_gap },
            btn_ok,
        },
    }

    self.card_frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        color = (pal and pal.is_color and pal.accent_border) or Blitbuffer.COLOR_BLACK,
        bordersize = outer_b,
        radius = Screen:scaleBySize(16),
        padding_left = pad_h,
        padding_right = pad_h,
        padding_top = pad_v,
        padding_bottom = pad_v,
        body_vg,
    }
    self[1] = CenterContainer:new{
        dimen = self.dimen,
        self.card_frame,
    }
end

function ModernConfirmBox:onShow()
    UIManager:setDirty(self, function()
        return "ui", self.card_frame and self.card_frame.dimen or self.dimen
    end)
    return true
end

function ModernConfirmBox:onClose()
    UIManager:close(self)
    return true
end

function ModernConfirmBox:onCloseWidget()
    UIManager:setDirty(nil, function()
        return "ui", self.card_frame and self.card_frame.dimen or self.dimen
    end)
end

ModernAlerts.InfoMessage = ModernInfoMessage
ModernAlerts.ConfirmBox = ModernConfirmBox

_G._yanllsama_pps_alerts = ModernAlerts
return ModernAlerts
