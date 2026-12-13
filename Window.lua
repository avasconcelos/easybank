local _, ns = ...
local L = ns.L

--------------------------------------------------------------------------------
-- The window: the game's own (title bar, round portrait, inset, a grey strip
-- at the bottom), as in EasyRecipe and Zul's addons. Tabs on top choose the
-- bank, the bags or both; a button picks the character, or all of them.
--------------------------------------------------------------------------------

local PORTRAIT = [[Interface\AddOns\EasyBank\Media\Portrait]]
local WIDTH, HEIGHT = 432, 500
local SLOT, GAP = 36, 3
local COLUMNS = 10
-- The inset ends this high: the grey strip under it holds the bank's status.
local INSET_TOP, INSET_BOTTOM, STRIP_Y = -60, 34, 18
local SEARCH_X, SEARCH_Y = 66, -32
local TABS_LEFT, TABS_RAISE = 62, 0
local TABS = {
    { "bank", "TAB_BANK" },
    { "bags", "TAB_BAGS" },
    { "all", "TAB_ALL" },
}

local window, content, empty, status, charButton
local slots = {}
local search

-- What is shown, kept across sessions: the tab and the character ("all" for
-- every character).
local function View()
    local db = ns.db
    if type(db.view) ~= "table" then db.view = {} end
    local view = db.view
    if view.tab ~= "bank" and view.tab ~= "bags" and view.tab ~= "all" then view.tab = "bank" end
    if view.char ~= "all" and not db.chars[view.char or ""] then view.char = ns.charKey end
    return view
end

-- A part a template gives a frame (Inset, CloseButton, Text...), or nil when
-- this client's template has none.
local function Part(frame, key)
    local part = frame and frame[key]
    if type(part) == "table" or type(part) == "userdata" then return part end
end

-- A character's whole name in its class color; with another of the same
-- name, its realm too, or else its class, so the two can be told apart.
local function ClassColored(char)
    local label = char.fullName or char.name
    for _, other in pairs(ns.db.chars) do
        if other ~= char and (other.fullName or other.name) == label then
            local tag = (char.realm and char.realm ~= "" and char.realm ~= other.realm) and char.realm
                or (char.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[char.class])
                or char.class
            if tag then label = label .. " (" .. tag .. ")" end
            break
        end
    end
    local color = RAID_CLASS_COLORS and char.class and RAID_CLASS_COLORS[char.class]
    if color and color.colorStr then return "|c" .. color.colorStr .. label .. "|r" end
    return label
end

--------------------------------------------------------------------------------
-- Tabs on top of the window, opening upwards
--------------------------------------------------------------------------------

-- TOPLEFT <-> BOTTOMLEFT, TOP <-> BOTTOM, and so on.
local function MirrorPoint(point)
    if type(point) ~= "string" then return point end
    if point:find("^TOP") then return "BOTTOM" .. point:sub(4) end
    if point:find("^BOTTOM") then return "TOP" .. point:sub(7) end
    return point
end

-- Moves a region to the mirror of where it is, top for bottom.
local function MirrorAnchors(region, owner)
    local points = {}
    for i = 1, region:GetNumPoints() do points[i] = { region:GetPoint(i) } end
    if #points == 0 then return end
    region:ClearAllPoints()
    for _, p in ipairs(points) do
        region:SetPoint(MirrorPoint(p[1]), p[2] or owner, MirrorPoint(p[3]), p[4] or 0, -(p[5] or 0))
    end
end

-- Turns a bottom tab upside down: each texture's picture and its place in the
-- tab swap top for bottom, so the tab keeps its height and opens upwards.
local function FlipTab(button)
    for _, region in ipairs({ button:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then
            local ulx, uly, llx, lly, urx, ury, lrx, lry = region:GetTexCoord()
            if ulx then region:SetTexCoord(llx, lly, ulx, uly, lrx, lry, urx, ury) end
            MirrorAnchors(region, button)
        end
    end
    button.flipped = true
end

-- The game puts a tab's text lower or higher as it is chosen or not, for a
-- bottom tab: a turned tab needs it the other way round.
local function FlipTabText(button)
    local text = button.flipped and (Part(button, "Text") or button:GetFontString())
    if not (text and text:GetNumPoints() > 0) then return end
    local point, relativeTo, relativePoint, x, y = text:GetPoint(1)
    -- Already turned since the game last placed it.
    if button.textY ~= nil and y == button.textY then return end
    button.textY = -(y or 0)
    text:ClearAllPoints()
    text:SetPoint(MirrorPoint(point), relativeTo or button, MirrorPoint(relativePoint), x or 0, button.textY)
end

-- A tab that opens upwards: the game's top tab where the client has one,
-- otherwise its bottom tab turned over, otherwise a plain button.
local function TopTab(frame, name, id)
    -- A missing template only warns and makes a bare button: it has no text.
    local function Make(template)
        local ok, button = pcall(CreateFrame, "Button", name, frame, template)
        if ok and button and (Part(button, "Text") or button:GetFontString()) then return button end
        if ok and button then button:Hide() end
    end
    local button = Make("PanelTopTabButtonTemplate")
    if not button then
        button = Make("PanelTabButtonTemplate")
        if button then
            FlipTab(button)
        else
            button = CreateFrame("Button", name, frame, "UIPanelButtonTemplate")
            button:SetSize(100, 22)
        end
    end
    button:SetID(id)
    return button
end

--------------------------------------------------------------------------------
-- Item slots
--------------------------------------------------------------------------------

local function ShowTooltip(button)
    local entry = button.entry
    if not (entry and entry.itemID ~= 0) then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if not (GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, entry.itemID)) then
        GameTooltip:SetText(entry.name)
    end
    -- Who has it, and where.
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.TOOLTIP_HEADER, 0.2, 1, 0.6)
    local holders = ns.Holders(entry.itemID)
    for _, key in ipairs(ns.Characters()) do
        local by = holders[key]
        if by then
            local where = {}
            if by.bags > 0 then where[#where + 1] = by.bags .. " " .. L.IN_BAGS end
            if by.bank > 0 then where[#where + 1] = by.bank .. " " .. L.IN_BANK end
            GameTooltip:AddDoubleLine(ClassColored(ns.db.chars[key]), table.concat(where, ", "), 1, 1, 1, 1, 1, 1)
        end
    end
    GameTooltip:Show()
end

local function Slot(i)
    local button = slots[i]
    if button then return button end
    button = CreateFrame("Button", nil, content)
    button:SetSize(SLOT, SLOT)
    local row, column = math.floor((i - 1) / COLUMNS), (i - 1) % COLUMNS
    button:SetPoint("TOPLEFT", column * (SLOT + GAP), -row * (SLOT + GAP))
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    -- The quality's color around the icon, as in the bags.
    button.border = button:CreateTexture(nil, "OVERLAY")
    button.border:SetAllPoints()
    button.border:SetTexture([[Interface\Common\WhiteIconFrame]])
    button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.count:SetPoint("BOTTOMRIGHT", -2, 2)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetTexture([[Interface\Buttons\ButtonHilight-Square]])
    highlight:SetBlendMode("ADD")
    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    slots[i] = button
    return button
end

local EMPTY_SLOT = [[Interface\PaperDoll\UI-Backpack-EmptySlot]]

-- An item, or an empty slot (no entry), as the bags show them.
local function FillSlot(button, entry)
    button.entry = entry or nil
    button:Show()
    if not entry then
        button.icon:SetTexture(EMPTY_SLOT)
        button.count:SetText("")
        button.border:Hide()
        return
    end
    button.icon:SetTexture(entry.icon or [[Interface\Icons\INV_Misc_QuestionMark]])
    button.count:SetText(entry.count > 1 and entry.count or "")
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
    if color and entry.quality >= 2 then
        button.border:SetVertexColor(color.r, color.g, color.b)
        button.border:Show()
    else
        button.border:Hide()
    end
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

local function Keys(view)
    if view.char == "all" then return ns.Characters() end
    return { view.char }
end

-- "Bags: 12 free of 80": red when full, orange when nearly.
local function FreeText(label, slots)
    if type(slots) ~= "table" or not slots.total then return nil end
    local color = slots.free == 0 and "|cffff5555" or slots.free <= 4 and "|cffff9933" or "|cff33dd33"
    return L.FREE:format(label, color, slots.free, slots.total)
end

-- The strip's line: the free slots of the bags and the bank, and when the
-- bank was last seen.
local function StatusText(view)
    if view.char == "all" then
        if view.tab == "bags" then return "" end
        for _, key in ipairs(ns.Characters()) do
            if not ns.db.chars[key].bankAt then return L.BANK_NEVER_ALL end
        end
        return ""
    end
    local char = ns.db.chars[view.char]
    local parts = {}
    if view.tab ~= "bank" then parts[#parts + 1] = FreeText(L.TAB_BAGS, char.bagSlots) end
    if view.tab ~= "bags" then
        if char.bankAt then
            parts[#parts + 1] = FreeText(L.TAB_BANK, char.bankSlots)
            parts[#parts + 1] = L.BANK_SEEN:format(ns.Ago(char.bankAt))
        else
            parts[#parts + 1] = L.BANK_NEVER
        end
    end
    return table.concat(parts, "  ·  ")
end

local function EmptyText(view)
    if search then return L.NO_MATCH end
    if view.tab == "bank" and view.char ~= "all" and not ns.db.chars[view.char].bankAt then return L.EMPTY_BANK end
    return L.EMPTY
end

-- One character, no search: its slots as the game has them, the empty ones
-- too; on the All tab the bank starts on a row of its own. Nil when they were
-- never read slot by slot. Cells: an entry, false (empty) or "gap".
local function SlotCells(view)
    if view.char == "all" or search then return nil end
    local cells
    for _, place in ipairs({ "bags", "bank" }) do
        if view.tab == place or view.tab == "all" then
            local list = ns.Slots(view.char, place)
            if list then
                cells = cells or {}
                while #cells % COLUMNS ~= 0 do cells[#cells + 1] = "gap" end
                for _, cell in ipairs(list) do cells[#cells + 1] = cell end
            elseif place == "bags" or ns.db.chars[view.char].bankAt then
                -- Read before slots were kept: the items, without the slots.
                return nil
            end
        end
    end
    return cells
end

function ns.Refresh()
    if not (window and window:IsShown()) then return end
    local view = View()
    local cells = SlotCells(view) or ns.Items(Keys(view), view.tab, search)
    for i, cell in ipairs(cells) do
        if cell == "gap" then
            Slot(i):Hide()
            Slot(i).entry = nil
        else
            FillSlot(Slot(i), cell)
        end
    end
    for i = #cells + 1, #slots do
        slots[i]:Hide()
        slots[i].entry = nil
    end
    content:SetHeight(math.max(1, math.ceil(#cells / COLUMNS) * (SLOT + GAP)))
    empty:SetText(#cells == 0 and EmptyText(view) or "")
    status:SetText(StatusText(view))

    for i, info in ipairs(TABS) do
        local tab = window.tabs[i]
        if info[1] == view.tab then
            if not (PanelTemplates_SetTab and pcall(PanelTemplates_SetTab, window, i)) then tab:LockHighlight() end
        elseif not PanelTemplates_SetTab then
            tab:UnlockHighlight()
        end
    end
    for _, tab in ipairs(window.tabs) do FlipTabText(tab) end

    local label = view.char == "all" and L.ALL_CHARACTERS or ClassColored(ns.db.chars[view.char])
    charButton:SetText(label)
    local text = charButton:GetFontString()
    charButton:SetWidth(math.max(90, (text and text:GetStringWidth() or 0) + 24))
end

--------------------------------------------------------------------------------
-- The character button opens a list of its own under it: "All characters",
-- then each character, the one shown ticked. The game's own menus are left
-- alone: this client's don't always fill in.
--------------------------------------------------------------------------------

local MENU_ROW, MENU_PAD = 20, 8
local menu

local function Choose(key)
    View().char = key
    ns.Refresh()
end

local function MenuRow(i)
    local row = menu.rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, menu)
    row:SetHeight(MENU_ROW)
    row:SetPoint("TOPLEFT", MENU_PAD, -MENU_PAD - (i - 1) * MENU_ROW)
    row:SetPoint("RIGHT", menu, "RIGHT", -MENU_PAD, 0)
    row.check = row:CreateTexture(nil, "ARTWORK")
    row.check:SetSize(16, 16)
    row.check:SetPoint("LEFT")
    row.check:SetTexture([[Interface\Buttons\UI-CheckBox-Check]])
    row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.label:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
    row.label:SetJustifyH("LEFT")
    local light = row:CreateTexture(nil, "HIGHLIGHT")
    light:SetAllPoints()
    light:SetTexture([[Interface\QuestFrame\UI-QuestTitleHighlight]])
    light:SetBlendMode("ADD")
    row:SetScript("OnClick", function(self)
        menu:Hide()
        Choose(self.key)
    end)
    menu.rows[i] = row
    return row
end

local function BuildMenu()
    menu = CreateFrame("Frame", "EasyBankCharacterMenu", window, BackdropTemplateMixin and "BackdropTemplate" or nil)
    menu:SetFrameStrata("DIALOG")
    menu:SetToplevel(true)
    -- Clicks between the rows don't fall through to the window.
    menu:EnableMouse(true)
    if menu.SetBackdrop then
        menu:SetBackdrop({
            bgFile = [[Interface\Tooltips\UI-Tooltip-Background]],
            edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]],
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        menu:SetBackdropColor(0, 0, 0, 0.92)
        menu:SetBackdropBorderColor(0.6, 0.6, 0.6)
    end
    menu.rows = {}
    menu:Hide()
    -- Escape closes it.
    if UISpecialFrames then table.insert(UISpecialFrames, "EasyBankCharacterMenu") end
end

local function OpenCharacters(owner)
    if menu and menu:IsShown() then
        menu:Hide()
        return
    end
    if not menu then BuildMenu() end
    local options = { "all" }
    for _, key in ipairs(ns.Characters()) do options[#options + 1] = key end
    local width = 0
    for i, key in ipairs(options) do
        local row = MenuRow(i)
        row.key = key
        row.label:SetText(key == "all" and L.ALL_CHARACTERS or ClassColored(ns.db.chars[key]))
        row.check:SetShown(View().char == key)
        width = math.max(width, row.label:GetStringWidth() or 0)
        row:Show()
    end
    for i = #options + 1, #menu.rows do menu.rows[i]:Hide() end
    menu:SetSize(width + 20 + MENU_PAD * 2 + 8, #options * MENU_ROW + MENU_PAD * 2)
    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
    menu:Show()
end

--------------------------------------------------------------------------------
-- Building
--------------------------------------------------------------------------------

local function Build()
    local frame = CreateFrame("Frame", "EasyBankFrame", UIParent, "ButtonFrameTemplate")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    -- The tabs stay on screen with the window.
    frame:SetClampRectInsets(0, 0, 32, 0)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint(1)
        ns.db.windowPos = { point, relativePoint, x, y }
    end)
    local pos = ns.db.windowPos
    if type(pos) == "table" and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "EasyBankFrame") end

    if frame.SetTitle then
        frame:SetTitle(L.TITLE)
    elseif Part(frame, "TitleText") then
        frame.TitleText:SetText(L.TITLE)
    end
    if frame.SetPortraitToAsset then pcall(frame.SetPortraitToAsset, frame, PORTRAIT) end
    -- The template's close button uses HideUIPanel, protected in combat: hide directly.
    local close = Part(frame, "CloseButton") or Part(_G, "EasyBankFrameCloseButton")
    if close then close:SetScript("OnClick", function() frame:Hide() end) end

    -- The inset is a background: our own children draw over it. It ends above
    -- the grey strip.
    local inset = Part(frame, "Inset")
    if inset then
        inset:SetFrameLevel(frame:GetFrameLevel())
        inset:ClearAllPoints()
        inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, INSET_TOP)
        inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, INSET_BOTTOM)
    end

    -- Tabs: bank, bags, both.
    frame.tabs = {}
    frame.Tabs = frame.tabs
    for i, info in ipairs(TABS) do
        local tab = TopTab(frame, "EasyBankFrameTab" .. i, i)
        tab:SetText(L[info[2]])
        if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end
        if i == 1 then
            tab:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", TABS_LEFT, TABS_RAISE)
        else
            tab:SetPoint("BOTTOMLEFT", frame.tabs[i - 1], "BOTTOMRIGHT", 3, 0)
        end
        tab:SetScript("OnClick", function()
            View().tab = info[1]
            ns.Refresh()
        end)
        frame.tabs[i] = tab
    end
    if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, frame, #TABS) end
    -- The window's thick top border would cover the tabs' lower part.
    local border = Part(frame, "NineSlice") or Part(frame, "Border")
    local level = (border and border:GetFrameLevel() or frame:GetFrameLevel()) + 2
    for _, tab in ipairs(frame.tabs) do tab:SetFrameLevel(level) end

    -- The character, right of the search.
    charButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    charButton:SetHeight(22)
    charButton:SetPoint("TOPRIGHT", -20, SEARCH_Y + 1)
    charButton:SetScript("OnClick", OpenCharacters)

    -- A plain input box: SearchBoxTemplate is Blizzard UI on some clients.
    local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    box:SetHeight(20)
    box:SetPoint("TOPLEFT", SEARCH_X, SEARCH_Y)
    box:SetPoint("RIGHT", charButton, "LEFT", -8, 0)
    box:SetAutoFocus(false)
    box:SetTextInsets(8, 8, 0, 0)
    local hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", 10, 0)
    hint:SetText(L.SEARCH)
    box:HookScript("OnTextChanged", function(self)
        local text = (self:GetText() or ""):lower():match("^%s*(.-)%s*$")
        search = text ~= "" and text or nil
        if search then hint:Hide() elseif not self:HasFocus() then hint:Show() end
        ns.Refresh()
    end)
    box:SetScript("OnEditFocusGained", function() hint:Hide() end)
    box:SetScript("OnEditFocusLost", function(self)
        if (self:GetText() or "") == "" then hint:Show() end
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    -- The items, in rows, inside the inset.
    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, INSET_TOP - 8)
    scroll:SetPoint("BOTTOMRIGHT", -30, INSET_BOTTOM + 6)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(COLUMNS * (SLOT + GAP), 1)
    scroll:SetScrollChild(content)

    empty = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("TOPLEFT", 16, INSET_TOP - 12)
    empty:SetPoint("RIGHT", -24, 0)
    empty:SetJustifyH("LEFT")

    -- The grey strip: when the bank was last seen.
    status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("LEFT", frame, "BOTTOMLEFT", 14, STRIP_Y)

    frame:HookScript("OnShow", function() ns.Refresh() end)
    return frame
end

function ns.ToggleWindow()
    -- Kept only once complete, so a failed build is not shown half made.
    window = window or Build()
    window:SetShown(not window:IsShown())
end
