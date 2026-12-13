--[[--
    Physical Page Sync Pro (physicalpagesyncpro.koplugin) — modules/catalog.lua
    Device-independent Shared Book Page Memory catalog (physical_page_sync_catalog.lua).
--]]--

local DataStorage = require("datastorage")
local logger = require("logger")

local function createCatalog(Theme)
    local M = {}
    -- =============================================================================
    -- Shared Book Page Catalog (Device-independent memory of physical page counts)
    -- =============================================================================
    local CATALOG_PATH = DataStorage:getSettingsDir() .. "/physical_page_sync_catalog.lua"
    
    local function normalizeCatalogText(s)
        if type(s) ~= "string" then return "" end
        local lowered = string.lower(s)
        lowered = string.gsub(lowered, "%s+", " ")
        lowered = string.gsub(lowered, "^%s+", "")
        lowered = string.gsub(lowered, "%s+$", "")
        return lowered
    end
    
    local function getCatalogKey(ui)
        if not ui then return nil end
        local props = ui.doc_props
        local title = props and (props.display_title or props.title)
        local authors = props and props.authors
        local nt = normalizeCatalogText(title)
        local na = normalizeCatalogText(authors)
        if nt ~= "" then
            return nt .. "||" .. na
        end
        local doc_file = ui.document and ui.document.file
        if type(doc_file) == "string" and doc_file ~= "" then
            local basename = string.match(doc_file, "([^/\\]+)$") or doc_file
            return "file||" .. normalizeCatalogText(basename)
        end
        return nil
    end
    
    local function openCatalog()
        local ok_ls, LuaSettings = pcall(require, "luasettings")
        if not ok_ls or not LuaSettings or type(LuaSettings.open) ~= "function" then
            return nil
        end
        local ok_open, cat = pcall(LuaSettings.open, LuaSettings, CATALOG_PATH)
        if ok_open and cat then
            return cat
        end
        return nil
    end
    
    local function lookupBookInCatalog(ui)
        if not Theme.isCatalogEnabled() then return nil end
        local key = getCatalogKey(ui)
        if not key then return nil end
        local cat = openCatalog()
        if not cat then return nil end
        local books = cat:readSetting("books")
        if type(books) == "table" and type(books[key]) == "table" then
            local p = tonumber(books[key].pages)
            if p and p > 0 then
                return math.floor(p)
            end
        end
        return nil
    end
    
    local function saveBookToCatalog(ui, physical_pages)
        if not Theme.isCatalogEnabled() then return end
        local p = tonumber(physical_pages)
        if not p or p <= 0 then return end
        local key = getCatalogKey(ui)
        if not key then return end
        local cat = openCatalog()
        if not cat then return end
        local books = cat:readSetting("books")
        if type(books) ~= "table" then books = {} end
        books[key] = {
            pages = math.floor(p),
            title = ui.doc_props and (ui.doc_props.display_title or ui.doc_props.title) or "",
            authors = ui.doc_props and ui.doc_props.authors or "",
            updated = os.time(),
        }
        cat:saveSetting("books", books)
        pcall(function() cat:flush() end)
    end
    

    M.getCatalogKey = getCatalogKey
    M.lookupBookInCatalog = lookupBookInCatalog
    M.saveBookToCatalog = saveBookToCatalog
    return M
end

return {
    create = createCatalog,
}
