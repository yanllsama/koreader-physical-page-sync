--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — i18n/init.lua
    Pure Lua GNU Gettext (.po) language loader:
    Lazy-loads only the active KOReader language from locale/<lang>.po
    (en, tr, es, fr, de, pt, it, pl, nl).
--]]--

local logger = require("logger")
local GetText = require("gettext")

local function getPluginRootDir()
    local info = debug and debug.getinfo and debug.getinfo(1, "S")
    local src = info and info.source or ""
    if src:sub(1, 1) == "@" then
        local i18n_dir = src:sub(2):match("^(.*)[/\\][^/\\]+$")
        if i18n_dir then
            return i18n_dir:match("^(.*)[/\\][^/\\]+$") or i18n_dir
        end
    end
    return nil
end

local function unescapePoString(s)
    if not s or s == "" then return "" end
    local out = {}
    local i = 1
    local n = #s
    while i <= n do
        local ch = s:sub(i, i)
        if ch == "\\" and i < n then
            local nxt = s:sub(i + 1, i + 1)
            if nxt == "n" then
                table.insert(out, "\n")
            elseif nxt == "r" then
                table.insert(out, "\r")
            elseif nxt == "t" then
                table.insert(out, "\t")
            elseif nxt == '"' then
                table.insert(out, '"')
            elseif nxt == "\\" then
                table.insert(out, "\\")
            else
                table.insert(out, nxt)
            end
            i = i + 2
        else
            table.insert(out, ch)
            i = i + 1
        end
    end
    return table.concat(out)
end

local function parsePoFile(path)
    local f = io.open(path, "r")
    if not f then return nil end

    local dict = {}
    local cur_id = nil
    local cur_str = nil
    local mode = nil

    local function commitEntry()
        if cur_id ~= nil and cur_str ~= nil and cur_id ~= "" and cur_str ~= "" then
            dict[cur_id] = cur_str
        end
        cur_id = nil
        cur_str = nil
        mode = nil
    end

    for raw_line in f:lines() do
        local line = raw_line:gsub("\r$", "")
        local trimmed = line:match("^%s*(.-)%s*$") or ""
        if trimmed == "" or trimmed:sub(1, 1) == "#" then
            if trimmed == "" then
                commitEntry()
            end
        elseif trimmed:sub(1, 5) == "msgid" then
            commitEntry()
            local q = trimmed:match('^msgid%s+"(.*)"$')
            if q ~= nil then
                cur_id = unescapePoString(q)
                mode = "id"
            end
        elseif trimmed:sub(1, 6) == "msgstr" then
            local q = trimmed:match('^msgstr%s+"(.*)"$')
            if q ~= nil then
                cur_str = unescapePoString(q)
                mode = "str"
            end
        elseif trimmed:sub(1, 1) == '"' and trimmed:sub(-1) == '"' then
            local q = unescapePoString(trimmed:sub(2, -2))
            if mode == "id" and cur_id ~= nil then
                cur_id = cur_id .. q
            elseif mode == "str" and cur_str ~= nil then
                cur_str = cur_str .. q
            end
        end
    end
    commitEntry()
    f:close()
    return dict
end

local loaded_dicts = {}

local function loadLangDict(code)
    if loaded_dicts[code] ~= nil then
        return loaded_dicts[code] or nil
    end
    local root_dir = getPluginRootDir()
    if root_dir then
        local po_path = root_dir .. "/locale/" .. code .. ".po"
        local dict = parsePoFile(po_path)
        if dict then
            loaded_dicts[code] = dict
            return dict
        end
    end
    loaded_dicts[code] = false
    return nil
end

local function detectLangCode()
    local lang = GetText and GetText.current_lang
    if type(lang) ~= "string" or lang == "" or lang == "C" then
        local gs = _G.G_reader_settings
        if gs and type(gs.readSetting) == "function" then
            lang = gs:readSetting("language")
        end
    end
    if type(lang) == "string" and lang ~= "" then
        local code = lang:match("^([a-zA-Z]+)")
        if code then
            return code:lower()
        end
    end
    return "en"
end

local function translate(key)
    local code = detectLangCode()
    local dict = loadLangDict(code)
    if dict and dict[key] then
        return dict[key]
    end
    if code ~= "en" then
        local en_dict = loadLangDict("en")
        if en_dict and en_dict[key] then
            return en_dict[key]
        end
    end
    return key
end

_G._yanllsama_pps_translate = translate
_G._yanllsama_pps_lang = {
    L = translate,
    detectLangCode = detectLangCode,
    loadLangDict = loadLangDict,
    parsePoFile = parsePoFile,
}

logger.info("PhysicalPageSyncPro: .po locale loader initialized (active lang: " .. detectLangCode() .. ")")
return _G._yanllsama_pps_lang
