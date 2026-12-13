local _, ns = ...

-- Reads what the character carries and, while the bank is open, what it
-- keeps there, into the character's saved counts.

local function Wipe(t)
    for k in pairs(t) do t[k] = nil end
    return t
end

-- The backpack and the bags worn, and the reagent bag where the client has one.
local function BagContainers()
    local list = {}
    local first = BACKPACK_CONTAINER or 0
    for bag = first, first + (NUM_BAG_SLOTS or 4) do list[#list + 1] = bag end
    local indexes = Enum and Enum.BagIndex
    if indexes and indexes.ReagentBag then list[#list + 1] = indexes.ReagentBag end
    return list
end

-- The bank's containers: the main slots and its bags or tabs, whichever this
-- client has.
local function BankContainers()
    local list = {}
    local indexes = Enum and Enum.BagIndex
    if indexes then
        for name, index in pairs(indexes) do
            if name == "Bank" or name == "Reagentbank" or name:find("^BankBag_") or name:find("^CharacterBankTab_") then
                list[#list + 1] = index
            end
        end
    end
    if #list == 0 then
        list[1] = BANK_CONTAINER or -1
        local first = (NUM_BAG_SLOTS or 4) + 1
        for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do list[#list + 1] = bag end
    end
    return list
end

-- What the bags show of an item, kept for when the game's cache is cold.
local function RememberItem(itemID, info)
    local item = ns.db.items[itemID] or {}
    if type(info.iconFileID) == "number" or type(info.iconFileID) == "string" then item.icon = info.iconFileID end
    if type(info.quality) == "number" then item.quality = info.quality end
    local link = info.hyperlink
    if type(link) == "string" and not ns.IsSecret(link) then
        local name = link:match("%[(.-)%]")
        if name and name ~= "" then item.name = name end
    end
    ns.db.items[itemID] = item
end

-- Counts every item in these containers, and their slots: free and in all.
-- `list` gets each slot in the game's order: { itemID, count }, or false when
-- empty ({} when something the game keeps secret is in it). Nothing when the
-- game can't be read.
local function Read(containers, into, list)
    local container = C_Container
    if not (container and container.GetContainerNumSlots and container.GetContainerItemInfo) then return end
    Wipe(into)
    Wipe(list)
    local free, total = 0, 0
    for _, bag in ipairs(containers) do
        local ok, slots = pcall(container.GetContainerNumSlots, bag)
        for slot = 1, ok and type(slots) == "number" and slots or 0 do
            local info = container.GetContainerItemInfo(bag, slot)
            total = total + 1
            if not info then free = free + 1 end
            local itemID, stack = info and info.itemID, info and info.stackCount
            if type(itemID) == "number" and type(stack) == "number" and not ns.IsSecret(itemID) then
                into[itemID] = (into[itemID] or 0) + stack
                RememberItem(itemID, info)
                list[total] = { itemID, stack }
            else
                list[total] = info and {} or false
            end
        end
    end
    return { free = free, total = total }
end

local bankOpen = false

local function ReadBags()
    local slots = Read(BagContainers(), ns.char.bags, ns.char.bagList)
    if slots then ns.char.bagsAt, ns.char.bagSlots = time(), slots end
end

-- At closing the bank's contents may already be gone, so it is only read open.
local function ReadBank()
    local slots = bankOpen and Read(BankContainers(), ns.char.bank, ns.char.bankList)
    if slots then ns.char.bankAt, ns.char.bankSlots = time(), slots end
end

local queued = false
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        ReadBags()
        ReadBank()
        ns.Changed()
    end)
end

local watcher = CreateFrame("Frame")
watcher:SetScript("OnEvent", function(_, event)
    if event == "BANKFRAME_CLOSED" then
        bankOpen = false
        return
    end
    if event == "BANKFRAME_OPENED" then
        bankOpen = true
        -- Its contents can arrive just after the window.
        C_Timer.After(0.5, Queue)
    end
    Queue()
end)

function ns.StartScanner()
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED" }) do
        pcall(watcher.RegisterEvent, watcher, event)
    end
    ReadBags()
end
