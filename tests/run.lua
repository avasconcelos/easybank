-- Runs the addon against a stand-in for the WoW API.
-- From the repository root, with Lua 5.1: lua tests/run.lua

local ADDON = "EasyBank"

local failures, checks = 0, 0
local function check(condition, label)
    checks = checks + 1
    if not condition then
        failures = failures + 1
        io.write("FAIL: ", label, "\n")
    end
end
local function equal(actual, expected, label)
    check(actual == expected, ("%s (expected %s, got %s)"):format(label, tostring(expected), tostring(actual)))
end

---------------------------------------------------------------------------
-- The game
---------------------------------------------------------------------------
local LINEN, COPPER, SWORD, POTION = 2589, 2770, 2488, 118

local game = {}
local function ResetGame()
    game.locale = "enUS"
    game.player = "Coxinha"
    game.class = "WARLOCK"
    game.now = 1000000
    game.timers = {}
    game.frames = {}
    game.printed = {}
    game.secret = {}
    -- bag -> slot -> { itemID, stack, quality }
    game.containers = { [0] = {}, [1] = {}, [-1] = {}, [5] = {} }
    game.slots = { [0] = 16, [1] = 6, [-1] = 24, [5] = 6 }
    game.names = { [LINEN] = "Linen Cloth", [COPPER] = "Copper Ore", [SWORD] = "Broadsword", [POTION] = "Minor Healing Potion" }
    game.cached = {}
end

local function NewWidget(name)
    local widget = { name = name, events = {}, scripts = {}, shown = true }
    function widget:RegisterEvent(event) self.events[event] = true end
    function widget:UnregisterEvent(event) self.events[event] = nil end
    function widget:SetScript(script, fn) self.scripts[script] = fn end
    function widget:HookScript(script, fn)
        local old = self.scripts[script]
        self.scripts[script] = function(...)
            if old then old(...) end
            fn(...)
        end
    end
    function widget:GetScript(script) return self.scripts[script] end
    function widget:Show()
        local was = self.shown
        self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function widget:Hide() self.shown = false end
    function widget:SetShown(shown) if shown then self:Show() else self:Hide() end end
    function widget:IsShown() return self.shown end
    function widget:SetText(text) self.text = text end
    function widget:GetText() return self.text end
    function widget:SetTexture(texture) self.texture = texture end
    function widget:GetFrameLevel() return 1 end
    function widget:GetNumPoints() return 0 end
    function widget:GetRegions() end
    function widget:GetStringWidth() return 50 end
    function widget:GetFontString() return nil end
    function widget:HasFocus() return false end
    function widget:CreateFontString()
        local text = NewWidget()
        game.frames[#game.frames + 1] = text
        return text
    end
    function widget:CreateTexture() return NewWidget() end
    return setmetatable(widget, { __index = function() return function() end end })
end

local function InstallGame()
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        game.printed[#game.printed + 1] = table.concat(parts, " ")
    end
    GetLocale = function() return game.locale end
    issecretvalue = function(v) return game.secret[v] == true end
    time = function() return game.now end
    SlashCmdList = {}
    UnitName = function() return game.player end
    UnitClass = function() return "Warlock", game.class end
    GetRealmName = function() return "Forever" end
    RAID_CLASS_COLORS = { WARLOCK = { colorStr = "ff8788ee" }, MAGE = { colorStr = "ff3fc7eb" } }
    ITEM_QUALITY_COLORS = { [2] = { r = 0, g = 1, b = 0 } }
    C_Timer = { After = function(_, fn) game.timers[#game.timers + 1] = fn end }
    Enum = { BagIndex = { Backpack = 0, Bag_1 = 1, Bank = -1, BankBag_1 = 5 } }
    NUM_BAG_SLOTS = 1
    C_Container = {
        GetContainerNumSlots = function(bag) return game.slots[bag] or 0 end,
        GetContainerItemInfo = function(bag, slot)
            local s = game.containers[bag] and game.containers[bag][slot]
            if not s then return nil end
            return {
                itemID = s[1], stackCount = s[2], quality = s[3] or 1, iconFileID = 1000 + s[1],
                hyperlink = ("|cffffffff|Hitem:%d|h[%s]|h|r"):format(s[1], game.names[s[1]]),
            }
        end,
    }
    -- The game's item cache: only what was cached answers.
    C_Item = {
        GetItemInfo = function(itemID)
            if game.cached[itemID] then
                return game.names[itemID], "link", 1, 1, 1, "T", "S", 20, "", 2000 + itemID
            end
        end,
    }
    GameTooltip = NewWidget("GameTooltip")
    GameTooltip.lines = {}
    function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
    function GameTooltip:AddDoubleLine(left, right) self.lines[#self.lines + 1] = left .. " = " .. right end
    function GameTooltip:SetOwner() self.lines = {} end
    function GameTooltip:SetItemByID() end
    UIParent = NewWidget("UIParent")
    UISpecialFrames = {}
    CreateFrame = function(_, name)
        local frame = NewWidget(name)
        game.frames[#game.frames + 1] = frame
        return frame
    end
    PanelTemplates_SetTab = function(frame, i) frame.selectedTab = i end
    PanelTemplates_SetNumTabs = function() end
    LibStub = nil
end

local function LoadAddon()
    local ns = {}
    local toc = assert(io.open(ADDON .. ".toc", "r"), "TOC not found; run from the repository root")
    for line in toc:lines() do
        line = line:gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" and line:sub(1, 1) ~= "#" and line:sub(1, 5) ~= "Libs\\" then
            local chunk = assert(loadfile((line:gsub("\\", "/"))))
            chunk(ADDON, ns)
        end
    end
    toc:close()
    return ns
end

local function Fire(event, ...)
    for _, frame in ipairs(game.frames) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end

local function RunTimers()
    for _ = 1, 5 do
        local timers = game.timers
        game.timers = {}
        for _, fn in ipairs(timers) do fn() end
        if #game.timers == 0 then return end
    end
end

local function Put(bag, slot, itemID, stack, quality)
    game.containers[bag][slot] = { itemID, stack, quality }
end

-- Loads the addon and logs in, with saved data from an earlier session.
local function Start(saved, player)
    ResetGame()
    InstallGame()
    game.player = player or game.player
    EasyBankDB = saved
    local ns = LoadAddon()
    Fire("ADDON_LOADED", ADDON)
    Fire("PLAYER_LOGIN")
    return ns
end

local function Changed(event)
    Fire(event or "BAG_UPDATE_DELAYED")
    RunTimers()
end

local function Names(list)
    local names = {}
    for i, entry in ipairs(list) do names[i] = entry.name .. " x" .. entry.count end
    return table.concat(names, ", ")
end

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------
do
    ResetGame()
    InstallGame()
    EasyBankDB = nil
    local ns = LoadAddon()
    Put(0, 1, LINEN, 10)
    Put(1, 3, LINEN, 5)
    Put(0, 2, SWORD, 1, 2)
    Fire("ADDON_LOADED", ADDON)
    Fire("PLAYER_LOGIN")
    local char = EasyBankDB.chars["Coxinha-Forever"]
    check(char ~= nil, "the character is saved by name and realm")
    equal(char.bags[LINEN], 15, "bags are read at login, adding up stacks across bags")
    equal(char.bags[SWORD], 1, "single items are counted")
    equal(char.class, "WARLOCK", "the class is saved for its color")
    equal(char.bagsAt, game.now, "when the bags were read")
    equal(EasyBankDB.items[LINEN].name, "Linen Cloth", "the item's name is kept from its link")
    equal(EasyBankDB.items[SWORD].quality, 2, "its quality too")

    Put(0, 1, nil, nil)
    game.containers[0][1] = nil
    Put(0, 5, COPPER, 3)
    Changed()
    equal(char.bags[LINEN], 5, "bags are read again when they change")
    equal(char.bags[COPPER], 3, "new items show up")

    game.secret[POTION] = true
    Put(0, 6, POTION, 2)
    Changed()
    equal(char.bags[POTION], nil, "secret values are left alone")
end

---------------------------------------------------------------------------
-- Bank
---------------------------------------------------------------------------
do
    local ns = Start(nil)
    local char = ns.char
    Put(-1, 1, LINEN, 20)
    Put(5, 2, COPPER, 7)
    Changed()
    equal(next(char.bank), nil, "the bank is not read while it is closed")
    equal(char.bankAt, nil, "nor said to be seen")

    Changed("BANKFRAME_OPENED")
    equal(char.bank[LINEN], 20, "the bank's main slots are read when it opens")
    equal(char.bank[COPPER], 7, "and its bags")
    equal(char.bags[LINEN], nil, "bank items are not taken for bags")
    equal(char.bankAt, game.now, "when the bank was seen")
    equal(char.bankSlots.total, 30, "the bank's slots: its main slots and its bags")
    equal(char.bankSlots.free, 28, "and how many are free")
    equal(char.bagSlots.free, 22, "the bags' free slots")
    equal(char.bagSlots.total, 22, "of all their slots")

    game.containers[-1][1] = nil
    Changed("PLAYERBANKSLOTS_CHANGED")
    equal(char.bank[LINEN], nil, "taking from the bank is seen while it is open")

    Fire("BANKFRAME_CLOSED")
    game.containers[5][2] = nil
    Changed("PLAYERBANKSLOTS_CHANGED")
    equal(char.bank[COPPER], 7, "after closing, the bank is kept as last seen")
end

---------------------------------------------------------------------------
-- Several characters
---------------------------------------------------------------------------
local function Saved()
    return {
        chars = {
            ["Pastel-Forever"] = { name = "Pastel", realm = "Forever", class = "MAGE",
                bags = { [LINEN] = 4 }, bank = { [LINEN] = 30, [POTION] = 5 }, bankAt = 900000 },
            ["Broken"] = "not a table",
        },
        items = { [POTION] = { name = "Minor Healing Potion", icon = 7, quality = 1 }, bad = 1 },
    }
end

do
    local ns = Start(Saved())
    Put(0, 1, LINEN, 10)
    Put(0, 2, SWORD, 1, 2)
    Changed()
    check(EasyBankDB.chars.Broken == nil, "broken saved characters are dropped")
    check(EasyBankDB.items.bad == nil, "broken saved items are dropped")

    local keys = ns.Characters()
    equal(keys[1], "Coxinha-Forever", "the character playing comes first")
    equal(keys[2], "Pastel-Forever", "then the others")

    local all = ns.Items(keys, "all")
    equal(Names(all), "Broadsword x1, Linen Cloth x44, Minor Healing Potion x5",
        "everything of everyone, best quality first, then by name")
    local linen = all[2]
    equal(linen.by["Coxinha-Forever"].bags, 10, "who has it where: this character's bags")
    equal(linen.by["Pastel-Forever"].bank, 30, "another's bank")
    equal(linen.by["Pastel-Forever"].bags, 4, "another's bags")

    equal(Names(ns.Items(keys, "bank")), "Linen Cloth x30, Minor Healing Potion x5", "only banks")
    equal(Names(ns.Items({ "Coxinha-Forever" }, "bags")), "Broadsword x1, Linen Cloth x10", "one character's bags")
    equal(Names(ns.Items(keys, "all", "potion")), "Minor Healing Potion x5", "search by name, lowercase")
    equal(Names(ns.Items(keys, "all", "nothing like it")), "", "a search with no match")

    local _, icon = ns.ItemDisplay(POTION)
    equal(icon, 7, "an item the game hasn't cached shows as the bags last showed it")
    game.cached[POTION] = true
    _, icon = ns.ItemDisplay(POTION)
    equal(icon, 2000 + POTION, "the game's own once cached")
    equal(ns.ItemDisplay(99999), "#99999", "an item known nowhere still has a name")

    game.now = 900000 + 3 * 3600 + 10
    equal(ns.Ago(900000), "3 h", "how long ago, in hours")
    equal(ns.Ago(game.now - 30), "moments", "or moments")
    equal(ns.Ago(game.now - 2 * 86400), "2 d", "or days")
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- The frame last made with this global name: a tab tries templates in turn.
local function Frame(name)
    local found
    for _, frame in ipairs(game.frames) do
        if frame.name == name then found = frame end
    end
    return found
end

-- How many empty slots the window shows.
local function EmptySlots()
    local n = 0
    for _, frame in ipairs(game.frames) do
        local icon = rawget(frame, "icon")
        if frame.shown and type(icon) == "table" and icon.texture == [[Interface\PaperDoll\UI-Backpack-EmptySlot]] then n = n + 1 end
    end
    return n
end

-- The grey strip's line.
local function Strip()
    for _, frame in ipairs(game.frames) do
        local text = rawget(frame, "text")
        if type(text) == "string" and (text:find("free of", 1, true) or text:find("^Bank not") or text:find("^Open the bank")) then return text end
    end
    return ""
end

local function ShownSlots()
    local shown = {}
    for _, frame in ipairs(game.frames) do
        local entry = rawget(frame, "entry")
        if entry and frame.shown then shown[#shown + 1] = entry.name .. " x" .. entry.count end
    end
    table.sort(shown)
    return table.concat(shown, ", ")
end

do
    local ns = Start(Saved())
    Put(0, 1, LINEN, 10)
    Changed()

    SlashCmdList.EASYBANK("")
    local window = Frame("EasyBankFrame")
    check(window and window:IsShown(), "/eb opens the window")
    equal(window.selectedTab, 1, "on the bank tab")
    equal(ShownSlots(), "", "this character's bank, never opened, is empty")
    equal(EasyBankDB.view.char, "Coxinha-Forever", "showing the character playing")
    equal(Strip(), "Bank not opened yet with this character", "the strip says the bank is still unknown")

    Frame("EasyBankFrameTab2").scripts.OnClick()
    equal(window.selectedTab, 2, "the bags tab")
    equal(ShownSlots(), "Linen Cloth x10", "shows the bags")
    equal(Strip(), "Bags: |cff33dd3321|r free of 22", "with the bags' free slots")
    equal(EmptySlots(), 21, "and a square for each empty slot")

    for slot = 2, 22 do Put(slot <= 16 and 0 or 1, slot <= 16 and slot or slot - 16, COPPER, 1) end
    Changed()
    equal(Strip(), "Bags: |cffff55550|r free of 22", "red when they are full")
    for slot = 2, 22 do game.containers[slot <= 16 and 0 or 1][slot <= 16 and slot or slot - 16] = nil end
    Changed()

    ns.char.bankAt, ns.char.bankSlots = game.now - 7200, { free = 3, total = 30 }
    ns.char.bankList = { { LINEN, 20 }, false, false }
    ns.char.bank = { [LINEN] = 20 }
    Frame("EasyBankFrameTab1").scripts.OnClick()
    equal(Strip(), "Bank: |cffff99333|r free of 30  ·  seen 2 h ago", "the bank's, orange when nearly full, and when it was seen")
    equal(ShownSlots(), "Linen Cloth x20", "the bank slot by slot")
    equal(EmptySlots(), 2, "with its empty slots")
    Frame("EasyBankFrameTab3").scripts.OnClick()
    equal(Strip(), "Bags: |cff33dd3321|r free of 22  ·  Bank: |cffff99333|r free of 30  ·  seen 2 h ago", "both on the All tab")
    equal(ShownSlots(), "Linen Cloth x10, Linen Cloth x20", "the bags' stacks and the bank's apart")
    equal(EmptySlots(), 23, "with both their empty slots")
    ns.char.bankList = {}
    ns.Refresh()
    equal(ShownSlots(), "Linen Cloth x30", "a bank read before slots were kept: items only, stacks added up")
    equal(EmptySlots(), 0, "and no empty squares")
    ns.char.bank, ns.char.bankList = {}, {}
    ns.char.bankAt, ns.char.bankSlots = nil, nil

    Frame("EasyBankFrameTab3").scripts.OnClick()

    -- The character button opens a list: All characters, then each one.
    local charButton
    for _, frame in ipairs(game.frames) do
        if rawget(frame, "text") == "|cff8788eeCoxinha|r" and frame.scripts.OnClick then charButton = frame end
    end
    check(charButton ~= nil, "the character button names the character shown, in class color")
    charButton.scripts.OnClick(charButton)
    local menu = Frame("EasyBankCharacterMenu")
    check(menu and menu:IsShown(), "and opens the list of characters")
    local rows = {}
    for _, frame in ipairs(game.frames) do
        if rawget(frame, "key") and frame.shown and rawget(frame, "label") then rows[#rows + 1] = frame end
    end
    equal(#rows, 3, "all characters, then each one")
    equal(rows[1].label.text, "All characters", "first, all of them")
    equal(rows[2].label.text, "|cff8788eeCoxinha|r", "then the one playing")
    equal(rows[3].label.text, "|cff3fc7ebPastel|r", "then the others")
    check(rows[2].check.shown and not rows[3].check.shown, "the one shown is ticked")

    rows[3].scripts.OnClick(rows[3])
    check(not menu:IsShown(), "picking one closes the list")
    equal(EasyBankDB.view.char, "Pastel-Forever", "and shows that character")
    equal(ShownSlots(), "Linen Cloth x34, Minor Healing Potion x5", "with its bags and bank (saved before slots were kept: added up)")

    charButton = nil
    for _, frame in ipairs(game.frames) do
        if rawget(frame, "text") == "|cff3fc7ebPastel|r" and frame.scripts.OnClick then charButton = frame end
    end
    check(charButton ~= nil, "the button now names that character")
    charButton.scripts.OnClick(charButton)
    rows[1].scripts.OnClick(rows[1])
    equal(EasyBankDB.view.char, "all", "All characters")
    equal(ShownSlots(), "Linen Cloth x44, Minor Healing Potion x5", "everything of every character")

    -- The tooltip says who has it, and where.
    local slot
    for _, frame in ipairs(game.frames) do
        local entry = rawget(frame, "entry")
        if entry and entry.name == "Linen Cloth" then slot = frame end
    end
    slot.scripts.OnEnter(slot)
    local lines = table.concat(GameTooltip.lines, "\n")
    check(lines:find("|cff8788eeCoxinha|r = 10 bags", 1, true), "the tooltip has this character's bags, in class color")
    check(lines:find("|cff3fc7ebPastel|r = 4 bags, 30 bank", 1, true), "and the other's bags and bank")

    SlashCmdList.EASYBANK("")
    check(not window:IsShown(), "/eb closes it again")
    SlashCmdList.EASYBANK("")
    equal(window.selectedTab, 3, "the tab chosen is kept")

    -- Another character logs in: the window opens on them, not on the one
    -- picked before.
    EasyBankDB.view.char = "Pastel-Forever"
    local saved = EasyBankDB
    ns = Start(saved, "Pastel")
    equal(EasyBankDB.view.char, "Pastel-Forever", "the character logging in is shown")
    saved.view.char = "all"
    ns = Start(saved, "Coxinha")
    equal(EasyBankDB.view.char, "Coxinha-Forever", "each login opens on the character playing")
    equal(EasyBankDB.view.tab, "all", "the tab chosen stays")

    SlashCmdList.EASYBANK("minimap")
    equal(EasyBankDB.minimap.hide, true, "/eb minimap hides the minimap button")
    SlashCmdList.EASYBANK("minimap")
    equal(EasyBankDB.minimap.hide, false, "and shows it again")
end

---------------------------------------------------------------------------
-- The key binding
---------------------------------------------------------------------------
do
    local bindings, saved
    local function Install(start)
        bindings, saved = start, 0
        GetBindingAction = function(key) return bindings[key] or "" end
        GetBindingKey = function(action)
            for key, a in pairs(bindings) do
                if a == action then return key end
            end
        end
        SetBinding = function(key, action)
            bindings[key] = action
            return true
        end
        SaveBindings = function(set) saved = set end
        GetCurrentBindingSet = function() return 2 end
        InCombatLockdown = function() return game.combat end
    end
    local function Said(text)
        for _, line in ipairs(game.printed) do
            if line:find(text, 1, true) then return true end
        end
        return false
    end

    Install({})
    Start(nil)
    equal(bindings["CTRL-B"], "EASYBANK_TOGGLE", "Ctrl+B is set for it on the first login")
    equal(saved, 2, "and saved with the character's bindings")
    equal(BINDING_NAME_EASYBANK_TOGGLE, "Open or close EasyBank", "the Key Bindings list names it")
    EasyBank_Toggle()
    local window
    for _, frame in ipairs(game.frames) do
        if frame.name == "EasyBankFrame" then window = frame end
    end
    check(window and window:IsShown(), "and it opens the window")

    Install({})
    Start({ keySet = true })
    equal(bindings["CTRL-B"], nil, "once set, a key cleared in Key Bindings stays cleared")

    Install({ ["CTRL-B"] = "SOMETHING_ELSE" })
    Start(nil)
    equal(bindings["CTRL-B"], "SOMETHING_ELSE", "a key already taken is left alone")
    check(Said("Ctrl+B is already taken (SOMETHING_ELSE)"), "and it says so")

    Install({ ["SHIFT-X"] = "EASYBANK_TOGGLE" })
    Start(nil)
    equal(bindings["CTRL-B"], nil, "a key already chosen for it is kept")

    Install({})
    ResetGame()
    InstallGame()
    game.combat = true
    EasyBankDB = nil
    LoadAddon()
    Fire("ADDON_LOADED", ADDON)
    Fire("PLAYER_LOGIN")
    equal(bindings["CTRL-B"], nil, "nothing changes in combat")
    check(not EasyBankDB.keySet, "and the next login tries again")
    GetBindingAction, GetBindingKey, SetBinding, SaveBindings, GetCurrentBindingSet, InCombatLockdown = nil, nil, nil, nil, nil, nil
end

---------------------------------------------------------------------------
-- Two characters of the same name, the realm unknown (as on WoW: Forever)
---------------------------------------------------------------------------
do
    local function Login(saved, class, guid)
        ResetGame()
        InstallGame()
        game.class = class
        GetRealmName = function() return "" end
        UnitGUID = function() return guid end
        EasyBankDB = saved
        local ns = LoadAddon()
        Fire("ADDON_LOADED", ADDON)
        Fire("PLAYER_LOGIN")
        return ns
    end

    -- Saved before by name and realm: taken over by that character.
    local saved = { chars = { ["Coxinha-Forever"] = { name = "Coxinha", realm = "Forever", class = "WARLOCK",
        bags = {}, bank = { [LINEN] = 3 }, bagList = {}, bankList = {} } } }
    ResetGame()
    InstallGame()
    UnitGUID = function() return "Player-1-AAA" end
    EasyBankDB = saved
    LoadAddon()
    Fire("ADDON_LOADED", ADDON)
    Fire("PLAYER_LOGIN")
    check(saved.chars["Player-1-AAA"] and saved.chars["Player-1-AAA"].bank[LINEN] == 3,
        "a character takes over what was kept under its name and realm")
    equal(saved.chars["Coxinha-Forever"], nil, "and the old entry goes")

    -- Saved before without a realm: any Coxinha's, maybe a mix. It goes.
    saved = { chars = { ["Coxinha-"] = { name = "Coxinha", realm = "", class = "WARLOCK",
        bags = {}, bank = { [LINEN] = 3 }, bagList = {}, bankList = {} } } }
    UnitFullName = function() return "Coxinha", "Podre" end
    Login(saved, "WARLOCK", "Player-6924-0526E354")
    equal(saved.chars["Coxinha-"], nil, "an entry kept without a realm goes")
    local mine = saved.chars["Player-6924-0526E354"]
    check(mine and mine.bank[LINEN] == nil, "and isn't taken as this character's")
    equal(mine.fullName, "Coxinha Podre", "the character's whole name is kept")
    EasyBank_Toggle()
    local shown = false
    for _, frame in ipairs(game.frames) do
        if rawget(frame, "text") == "|cff8788eeCoxinha Podre|r" then shown = true end
    end
    check(shown, "and shown, whole")
    UnitFullName = nil

    Login(saved, "MAGE", "Player-6800-01907C7F")
    local keys = {}
    for key in pairs(saved.chars) do keys[#keys + 1] = key end
    equal(#keys, 2, "the mage of the same name is kept apart")
    equal(saved.chars["Player-6924-0526E354"].class, "WARLOCK", "the warlock is untouched")
    LOCALIZED_CLASS_NAMES_MALE = { WARLOCK = "Warlock", MAGE = "Mage" }
    EasyBank_Toggle()
    equal(saved.view.char, "Player-6800-01907C7F", "the window shows the mage")
    local names = {}
    for _, frame in ipairs(game.frames) do
        local text = rawget(frame, "text")
        if type(text) == "string" then names[text] = true end
    end
    check(names["|cff3fc7ebCoxinha|r"], "a name unlike any other is shown as it is")
    LOCALIZED_CLASS_NAMES_MALE, UnitGUID = nil, nil
end

io.write(("%d checks, %d failed\n"):format(checks, failures))
if failures > 0 then os.exit(1) end
