--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/library_menu.lua
    Adds "Set Physical Page Count" to KOReader's FileManager / History / Collections
    long-press book menu so users can configure physical pages before opening a book
    (Fetch Online or Enter Manually). On first book open, core_engine auto-calculates
    and locks the screen ratio seamlessly with zero onboarding popup.
--]]--

local DocSettings = require("docsettings")
local InfoMessage = (_G._yanllsama_pps_alerts and _G._yanllsama_pps_alerts.InfoMessage) or require("ui/widget/infomessage")
local SpinWidget = require("ui/widget/spinwidget")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local logger = require("logger")

local FIXED_EXTS = {
    pdf = true, djvu = true, djv = true,
    cbz = true, cbr = true, cb7 = true, cbt = true,
    xps = true, oxps = true,
    jpg = true, jpeg = true, png = true, gif = true, webp = true, tif = true, tiff = true, bmp = true,
}

local function isReflowableFile(filepath)
    if type(filepath) ~= "string" or filepath == "" then return false end
    local ext = filepath:match("%.([^%.\\/]+)$")
    if not ext then return false end
    return not FIXED_EXTS[ext:lower()]
end

local function extractTitleAuthorFromFile(filepath)
    local title, author = "", ""
    local ok_bm, BookInfoManager = pcall(require, "bookinfomanager")
    if ok_bm and BookInfoManager and type(BookInfoManager.getBookInfo) == "function" then
        local ok_bi, info = pcall(BookInfoManager.getBookInfo, BookInfoManager, filepath, true)
        if ok_bi and type(info) == "table" then
            if type(info.title) == "string" and info.title ~= "" then
                title = info.title
            end
            if type(info.authors) == "string" and info.authors ~= "" then
                author = info.authors:match("^([^\n]+)") or info.authors
            end
        end
    end
    if title == "" then
        local base = ffiUtil.basename(filepath) or filepath
        title = base:gsub("%.[^%.]+$", ""):gsub("[_%-]+", " "):match("^%s*(.-)%s*$") or ""
    end
    return title, author
end

local function install(deps)
    local Theme = deps.Theme
    local L = deps.L

    local ok_fm, FileManager = pcall(require, "apps/filemanager/filemanager")
    if not ok_fm or not FileManager or FileManager._yanllsama_pps_lib_installed then
        return
    end
    FileManager._yanllsama_pps_lib_installed = true

    local function saveLibraryPhysicalPages(filepath, pages)
        local p = math.floor(tonumber(pages) or 0)
        if p < 1 then return false end
        local ok_ds, ds = pcall(DocSettings.open, DocSettings, filepath)
        if not ok_ds or not ds then return false end
        ds:saveSetting("yanllsama_physical_pages", p)
        ds:saveSetting("yanllsama_sync_enabled", true)
        ds:saveSetting("yanllsama_sync_prompt_dismissed", true)
        ds:saveSetting("yanllsama_sync_prompt_later_count", 0)
        ds:saveSetting("yanllsama_pending_library_sync", true)
        ds:delSetting("yanllsama_use_embedded_pagemap")
        pcall(ds.flush, ds)
        return true
    end

    local function readLibraryPhysicalPages(filepath)
        if not DocSettings:hasSidecarFile(filepath) then return nil end
        local ok_ds, ds = pcall(DocSettings.open, DocSettings, filepath)
        if not ok_ds or not ds then return nil end
        local p = tonumber(ds:readSetting("yanllsama_physical_pages"))
        if p and p > 0 then return math.floor(p) end
        return nil
    end

    local function promptManualCount(filepath, current_val, on_done)
        UIManager:show(SpinWidget:new{
            value = current_val or 300,
            value_min = 1,
            value_max = 9999,
            ok_always_enabled = true,
            ok_text = L("Confirm"),
            title_text = L("Physical Page Count"),
            callback = function(spin)
                if saveLibraryPhysicalPages(filepath, spin.value) then
                    UIManager:show(InfoMessage:new{
                        text = string.format(L("Saved %d physical pages. Ratio will auto-sync when you open the book."), spin.value),
                        timeout = 3,
                    })
                    if type(on_done) == "function" then on_done() end
                end
            end,
        })
    end

    local function fetchOnlineForFile(filepath, on_return_prev, on_done)
        local function returnPrev()
            if type(on_return_prev) == "function" then on_return_prev() end
        end

        local book_title, book_author = extractTitleAuthorFromFile(filepath)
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
                if ok_http and socket_http then socket_http.TIMEOUT = 10 end
                if https then https.TIMEOUT = 10 end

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
                        if ok_j and type(decoded) == "table" then return decoded end
                        fetch_error = "JSON parse error"
                        return nil
                    else
                        fetch_error = "HTTP " .. tostring(code)
                        return nil
                    end
                end

                local seen = {}
                local function addResult(pages, title, author)
                    local p = math.floor(tonumber(pages) or 0)
                    if p > 10 and p < 10000 then
                        local key = tostring(p) .. "|" .. tostring(title or "")
                        if not seen[key] then
                            seen[key] = true
                            table.insert(fetched_results, { pages = p, title = title or book_title, author = author or "" })
                        end
                    end
                end

                local ol_url = "https://openlibrary.org/search.json?title=" .. urlencode(book_title)
                if book_author ~= "" then
                    ol_url = ol_url .. "&author=" .. urlencode(book_author)
                end
                ol_url = ol_url .. "&fields=title,author_name,number_of_pages_median&limit=8"
                local ol_data = doRequest(ol_url)
                if ol_data and type(ol_data.docs) == "table" then
                    for _, doc in ipairs(ol_data.docs) do
                        local a = (type(doc.author_name) == "table" and doc.author_name[1]) or ""
                        addResult(doc.number_of_pages_median, doc.title, a)
                    end
                end

                if #fetched_results == 0 then
                    fetch_error = nil
                    local gb_q = urlencode(book_title)
                    if book_author ~= "" then gb_q = gb_q .. "+" .. urlencode(book_author) end
                    local gb_url = "https://www.googleapis.com/books/v1/volumes?q=" .. gb_q .. "&maxResults=8"
                    local gb_data = doRequest(gb_url)
                    if gb_data and type(gb_data.items) == "table" then
                        for _, item in ipairs(gb_data.items) do
                            local vi = item and item.volumeInfo
                            if vi then
                                local pages = tonumber(vi.pageCount) or tonumber(vi.printedPageCount)
                                local a = (type(vi.authors) == "table" and vi.authors[1]) or ""
                                addResult(pages, vi.title, a)
                            end
                        end
                    end
                end
            end)

            UIManager:close(searching_msg)
            if not ok_req then fetch_error = tostring(err_req) end

            if #fetched_results == 0 then
                local msg = fetch_error
                    and string.format(L("Could not fetch page count online: %s"), tostring(fetch_error))
                    or string.format(L("No matching edition found online for \"%s\"."), book_title)
                UIManager:show(InfoMessage:new{
                    text = msg,
                    timeout = 4,
                    dismiss_callback = returnPrev,
                })
                return
            end

            if #fetched_results == 1 then
                promptManualCount(filepath, fetched_results[1].pages, on_done)
                return
            end

            local ButtonDialog = require("ui/widget/buttondialog")
            local dlg
            local buttons = {}
            for i = 1, math.min(6, #fetched_results) do
                local res = fetched_results[i]
                local lbl = string.format(L("%d pages — %s"), res.pages, res.title)
                if res.author ~= "" then lbl = lbl .. " (" .. res.author .. ")" end
                table.insert(buttons, {
                    {
                        text = lbl,
                        callback = function()
                            UIManager:close(dlg)
                            promptManualCount(filepath, res.pages, on_done)
                        end,
                    },
                })
            end
            table.insert(buttons, {
                {
                    text = "← " .. L("Back"),
                    callback = function()
                        UIManager:close(dlg)
                        returnPrev()
                    end,
                },
            })
            dlg = ButtonDialog:new{
                title = L("Select Edition"),
                title_align = "center",
                buttons = buttons,
            }
            UIManager:show(dlg)
        end)
    end

    local function showLibraryMethodDialog(filepath, existing_pages)
        local ButtonDialog = require("ui/widget/buttondialog")
        local title_txt = existing_pages
            and string.format(L("Physical Page Count (%d)"), existing_pages)
            or L("Choose Page Count Method")
        local dlg
        dlg = ButtonDialog:new{
            title = title_txt,
            title_align = "center",
            buttons = {
                {
                    {
                        text = L("Fetch Online"),
                        text_font_bold = true,
                        callback = function()
                            UIManager:close(dlg)
                            fetchOnlineForFile(filepath, function()
                                showLibraryMethodDialog(filepath, existing_pages)
                            end)
                        end,
                    },
                },
                {
                    {
                        text = L("Enter Manually"),
                        callback = function()
                            UIManager:close(dlg)
                            promptManualCount(filepath, existing_pages)
                        end,
                    },
                },
                {
                    {
                        text = L("Cancel"),
                        callback = function()
                            UIManager:close(dlg)
                        end,
                    },
                },
            },
        }
        UIManager:show(dlg)
    end

    local function registerOnFileManager(fm_inst)
        if not fm_inst or type(fm_inst.addFileDialogButtons) ~= "function" then return end
        fm_inst:addFileDialogButtons("physical_page_sync_pro", function(file, is_file, book_props)
            if not is_file or not isReflowableFile(file) then return nil end
            local existing = readLibraryPhysicalPages(file)
            local lbl = existing
                and string.format(L("Physical Page Count (%d)"), existing)
                or L("Set Physical Page Count")
            return {
                {
                    text = lbl,
                    callback = function()
                        if fm_inst.file_dialog then
                            UIManager:close(fm_inst.file_dialog)
                        end
                        showLibraryMethodDialog(file, existing)
                    end,
                },
            }
        end)
    end

    -- Attach to already-running FileManager instance if present
    if FileManager.instance then
        registerOnFileManager(FileManager.instance)
    end

    -- Hook future FileManager instances
    local orig_setup = FileManager.setupLayout
    if type(orig_setup) == "function" then
        FileManager.setupLayout = function(self_fm, ...)
            local r = orig_setup(self_fm, ...)
            pcall(registerOnFileManager, self_fm)
            return r
        end
    end

    logger.info("PhysicalPageSyncPro: Library long-press menu hook installed.")
end

return {
    install = install,
}
