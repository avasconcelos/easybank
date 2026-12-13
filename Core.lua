local ADDON, ns = ...
local L = ns.L

local function Print(msg)
    print("|cff33ff99EasyBank|r: " .. msg)
end
ns.Print = Print
--------------------------------------------------------------------------------
-- The key binding (Bindings.xml): in the game's Key Bindings, under AddOns.
-- Ctrl+B is set for it once, on the first login with it, when the key is free;
-- changed or cleared there afterwards, it stays so.
--------------------------------------------------------------------------------

BINDING_HEADER_EASYBANK = "EasyBank"
BINDING_NAME_EASYBANK_TOGGLE = L.BINDING_TOGGLE
function EasyBank_Toggle() ns.Try(ns.ToggleWindow) end

local DEFAULT_KEY = "CTRL-B"

function ns.SetDefaultBinding()
    if ns.db.keySet or not (SetBinding and GetBindingAction and GetBindingKey) then return end
    -- Bindings can't change in combat: the next login tries again.
    if InCombatLockdown and InCombatLockdown() then return end
    ns.db.keySet = true
    if GetBindingKey("EASYBANK_TOGGLE") then return end
    local taken = GetBindingAction(DEFAULT_KEY)
    if taken and taken ~= "" then
        Print(L.KEY_TAKEN:format("Ctrl+B", _G["BINDING_NAME_" .. taken] or taken))
        return
    end
    if SetBinding(DEFAULT_KEY, "EASYBANK_TOGGLE") and SaveBindings and GetCurrentBindingSet then
        SaveBindings(GetCurrentBindingSet())
    end
end

-- The window, minimap button and tooltip are extras: one of them failing must
-- not take the others down with it.
function ns.Try(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then Print(L.ERROR:format(tostring(err))) end
end

function ns.IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

--------------------------------------------------------------------------------
-- Saved data, account-wide:
--   chars: "Name-Realm" -> { name, realm, class, bags, bank, bagsAt, bankAt }
--          bags and bank: itemID -> how many; *At: time() they were last read
--   items: itemID -> { name, icon, quality }, as the bags showed them, so the
--          window needs nothing from the game's item cache
--   minimap: LibDBIcon's place and visibility for the button
--   windowPos: { point, relativePoint, x, y }
--------------------------------------------------------------------------------

local function Counts(t)
    if type(t) ~= "table" then return {} end
    for itemID, count in pairs(t) do
        if type(itemID) ~= "number" or type(count) ~= "number" then t[itemID] = nil end
    end
    return t
end

local function InitDB()
    if type(EasyBankDB) ~= "table" then EasyBankDB = {} end
    local db = EasyBankDB
    if type(db.chars) ~= "table" then db.chars = {} end
    if type(db.items) ~= "table" then db.items = {} end
    if type(db.minimap) ~= "table" then db.minimap = {} end
    for key, char in pairs(db.chars) do
        if type(key) ~= "string" or type(char) ~= "table" then
            db.chars[key] = nil
        else
            char.bags, char.bank = Counts(char.bags), Counts(char.bank)
            if type(char.bagList) ~= "table" then char.bagList = {} end
            if type(char.bankList) ~= "table" then char.bankList = {} end
            if type(char.name) ~= "string" then char.name = key:match("^[^-]+") or key end
        end
    end
    for itemID, info in pairs(db.items) do
        if type(itemID) ~= "number" or type(info) ~= "table" then db.items[itemID] = nil end
    end
    ns.db = db
end

-- The character playing, made the current one in the saved data.
-- Each character is kept under the game's own id for it: on this client
-- the realm's name comes back empty, so two characters of the same name
-- would otherwise share one entry, each login writing over the other's.
local function RealmName()
    local realm = GetRealmName and GetRealmName()
    return type(realm) == "string" and realm or ""
end

-- The character's whole name, as the game gives it: "Coxinha Podre".
local function FullName(name)
    local rest
    if UnitFullName then rest = select(2, UnitFullName("player")) end
    if type(rest) == "string" and rest ~= "" and rest ~= RealmName() then return name .. " " .. rest end
    return name
end

local function InitCharacter()
    local name = UnitName("player")
    local realm = RealmName()
    local _, class = UnitClass("player")
    local guid = UnitGUID and UnitGUID("player")
    local key = (type(guid) == "string" and guid ~= "") and guid or (name .. "-" .. realm)
    local char = ns.db.chars[key]
    if key ~= name .. "-" .. realm then
        -- Kept by name before. Taken over when surely this character's: the
        -- same name, realm and class. Kept without a realm, it may be any
        -- character of that name, a mix of them: it goes, and fills again
        -- as each of them plays and opens the bank.
        for oldKey, old in pairs(ns.db.chars) do
            if oldKey ~= key and not oldKey:find("^Player%-") and old.name == name then
                if not char and realm ~= "" and old.realm == realm and old.class == class then char = old end
                ns.db.chars[oldKey] = nil
                if type(ns.db.view) == "table" and ns.db.view.char == oldKey then ns.db.view.char = key end
            end
        end
    end
    char = char or { bags = {}, bank = {}, bagList = {}, bankList = {} }
    char.name, char.realm, char.fullName = name, realm, FullName(name)
    if type(class) == "string" then char.class = class end
    ns.db.chars[key] = char
    ns.char, ns.charKey = char, key
    -- Each login opens on the character playing: the one picked in the
    -- window lasts until then.
    if type(ns.db.view) == "table" then ns.db.view.char = key end
end

--------------------------------------------------------------------------------
-- What the window lists
--------------------------------------------------------------------------------

-- Keys of every character known, the one playing first, then by name.
function ns.Characters()
    local keys = {}
    for key in pairs(ns.db.chars) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        if a == ns.charKey then return true end
        if b == ns.charKey then return false end
        local ca, cb = ns.db.chars[a], ns.db.chars[b]
        return (ca.fullName or ca.name) < (cb.fullName or cb.name)
    end)
    return keys
end

-- Name, icon and quality of an item: the game's own when it has them,
-- otherwise as the bags last showed them.
local GetItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
function ns.ItemDisplay(itemID)
    local saved = ns.db.items[itemID] or {}
    local name, quality, icon
    if GetItemInfo then
        local n, _, q, _, _, _, _, _, _, i = GetItemInfo(itemID)
        if type(n) == "string" and n ~= "" then name, quality, icon = n, q, i end
    end
    return name or saved.name or ("#" .. itemID), icon or saved.icon, quality or saved.quality or 1
end

local function Matches(itemID, search)
    if not search then return true end
    local name = ns.ItemDisplay(itemID)
    return name:lower():find(search, 1, true) ~= nil
end

-- The items of these characters in these places ("bank", "bags" or "all"),
-- each once with its total and how many each character has where:
--   { itemID, count, name, icon, quality, by = { [key] = { bags, bank } } }
-- best quality first, then by name. `search` is lowercase text, or nil.
function ns.Items(keys, where, search)
    local found = {}
    local function Add(key, place, counts)
        for itemID, count in pairs(counts) do
            if count > 0 and Matches(itemID, search) then
                local entry = found[itemID]
                if not entry then
                    entry = { itemID = itemID, count = 0, by = {} }
                    found[itemID] = entry
                end
                entry.count = entry.count + count
                local by = entry.by[key] or { bags = 0, bank = 0 }
                by[place] = by[place] + count
                entry.by[key] = by
            end
        end
    end
    for _, key in ipairs(keys) do
        local char = ns.db.chars[key]
        if char then
            if where ~= "bank" then Add(key, "bags", char.bags) end
            if where ~= "bags" then Add(key, "bank", char.bank) end
        end
    end
    local list = {}
    for _, entry in pairs(found) do
        entry.name, entry.icon, entry.quality = ns.ItemDisplay(entry.itemID)
        list[#list + 1] = entry
    end
    table.sort(list, function(a, b)
        if a.quality ~= b.quality then return a.quality > b.quality end
        if a.name ~= b.name then return a.name < b.name end
        return a.itemID < b.itemID
    end)
    return list
end

-- Who has an item, and where: { [key] = { bags, bank } }.
function ns.Holders(itemID)
    local by = {}
    for key, char in pairs(ns.db.chars) do
        local bags, bank = char.bags[itemID] or 0, char.bank[itemID] or 0
        if bags + bank > 0 then by[key] = { bags = bags, bank = bank } end
    end
    return by
end

-- One character's slots in a place ("bags" or "bank"), as the game has them:
-- an entry like ns.Items' for each stack, false for each empty slot. Nil
-- when they were never read slot by slot.
function ns.Slots(key, place)
    local char = ns.db.chars[key]
    local list = char and char[place == "bank" and "bankList" or "bagList"]
    if not (list and #list > 0) then return nil end
    local cells = {}
    for i, slot in ipairs(list) do
        if slot and slot[1] then
            local name, icon, quality = ns.ItemDisplay(slot[1])
            cells[i] = { itemID = slot[1], count = slot[2], name = name, icon = icon, quality = quality }
        elseif slot then
            -- Something the game keeps secret: taken, but nothing to show.
            cells[i] = { itemID = 0, count = 0, name = "?", quality = 1 }
        else
            cells[i] = false
        end
    end
    return cells
end

-- "3 h", "2 d": how long ago a time() was.
function ns.Ago(at)
    local seconds = math.max(0, time() - at)
    if seconds < 60 then return L.MOMENTS end
    if seconds < 3600 then return L.MINUTES:format(math.floor(seconds / 60)) end
    if seconds < 86400 then return L.HOURS:format(math.floor(seconds / 3600)) end
    return L.DAYS:format(math.floor(seconds / 86400))
end

-- The window and anything else showing the data redraw.
function ns.Changed()
    if ns.Refresh then ns.Try(ns.Refresh) end
end

--------------------------------------------------------------------------------
-- Events and command
--------------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        InitDB()
        self:RegisterEvent("PLAYER_LOGIN")
    elseif event == "PLAYER_LOGIN" then
        InitCharacter()
        ns.StartScanner()
        ns.Try(ns.SetupMinimap)
        ns.Try(ns.SetDefaultBinding)
    end
end)

SLASH_EASYBANK1 = "/easybank"
SLASH_EASYBANK2 = "/eb"
SlashCmdList.EASYBANK = function(msg)
    if not ns.char then return end
    local cmd = (msg or ""):lower():match("^%s*(%S*)")
    if cmd == "" then
        ns.Try(ns.ToggleWindow)
    elseif cmd == "minimap" then
        ns.Try(ns.SetMinimapShown, ns.db.minimap.hide)
    else
        for _, line in ipairs(L.HELP) do Print(line) end
    end
end
