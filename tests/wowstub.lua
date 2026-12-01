-- A minimal fake of the WoW: Forever client: only what Equipment Manager Plus
-- uses, plus the game's Equipment Manager list and set tooltips, shaped like
-- Forever's own code (Blizzard_UIPanels_Game, Camelot\PaperDollFrame.lua;
-- Blizzard_SharedXMLGame, Tooltip\TooltipDataHandler.lua; build 1.60.1) but
-- written for the tests. It is not the real client: what passes here still
-- needs checking in game.

local stub = {}
_G.__stub = stub

stub.metadata = {}
stub.errors = {}
stub.chat = {}
stub.timers = {}
stub.items = {}       -- itemID -> { name, quality, icon, cached }
stub.loads = {}       -- itemID -> { fn, ... } waiting for ContinueOnItemLoad
stub.sets = {}        -- setID -> { name, icon, items = { [slot] = itemID }, locations = { [slot] = n }, spec }
stub.setIDs = {}      -- the game's order of set IDs (GetEquipmentSetIDs)
stub.rebuilds = 0     -- times a tooltip was drawn again from its info
stub.inits = 0        -- times an Equipment Manager row was drawn

function geterrorhandler()
    return function(err) table.insert(stub.errors, tostring(err)) end
end

C_AddOns = { GetAddOnMetadata = function(addon, key) return stub.metadata[addon] and stub.metadata[addon][key] end }

-- Frames: only events.
local frames = {}
function CreateFrame()
    local frame = { events = {}, scripts = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    table.insert(frames, frame)
    return frame
end

function stub.Fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

function hooksecurefunc(tbl, name, hook)
    if type(tbl) == "string" then
        tbl, name, hook = _G, tbl, name
    end
    local original = tbl[name]
    tbl[name] = function(...)
        local results = { original(...) }
        hook(...)
        return unpack(results)
    end
end

C_Timer = { After = function(seconds, fn) table.insert(stub.timers, fn) end }
function stub.RunTimers()
    while #stub.timers > 0 do
        local due = stub.timers
        stub.timers = {}
        for _, fn in ipairs(due) do fn() end
    end
end

DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) table.insert(stub.chat, text) end }

-- Colors and the game's slot names.
local function Color(r, g, b) return { GetRGB = function() return r, g, b end, r = r, g = g, b = b } end
RED_FONT_COLOR = Color(1, 0.13, 0.13)
NORMAL_FONT_COLOR = Color(1, 0.82, 0)
HEADSLOT, FINGER0SLOT, FINGER1SLOT, TRINKET0SLOT, MAINHANDSLOT = "Head", "Finger", "Finger", "Trinket", "Main Hand"

-- Items.
function stub.AddItem(itemID, name, cached)
    stub.items[itemID] = { name = name, quality = 3, icon = 1000 + itemID, cached = cached ~= false }
end

function stub.Link(itemID)
    return "|cff0070dd|Hitem:" .. itemID .. "|h[" .. stub.items[itemID].name .. "]|h|r"
end

C_Item = {
    GetItemInfo = function(itemID)
        local item = stub.items[itemID]
        if item == nil or not item.cached then
            return nil
        end
        return item.name, stub.Link(itemID), item.quality, 1, 1, "Armor", "Misc", 1, "INVTYPE_FINGER", item.icon
    end,
}

Item = {}
function Item:CreateFromItemID(itemID)
    return {
        ContinueOnItemLoad = function(_, fn)
            if stub.items[itemID] and stub.items[itemID].cached then
                fn()
            else
                stub.loads[itemID] = stub.loads[itemID] or {}
                table.insert(stub.loads[itemID], fn)
            end
        end,
    }
end

-- The game's item info arriving.
function stub.LoadItem(itemID)
    stub.items[itemID].cached = true
    local waiting = stub.loads[itemID] or {}
    stub.loads[itemID] = nil
    for _, fn in ipairs(waiting) do fn() end
end

-- Equipment sets. Locations: -1 missing, 0 empty, 1 ignored, else packed
-- (player, bags or bank).
stub.PLAYER, stub.BAGS, stub.BANK = 0x00100000, 0x00200000, 0x00400000

function stub.AddSet(setID, name, items, locations, spec)
    stub.sets[setID] = { name = name, icon = 132000 + setID, items = items or {}, locations = locations or {}, spec = spec }
    table.insert(stub.setIDs, setID)
end

function stub.DeleteSet(setID)
    stub.sets[setID] = nil
    for index, id in ipairs(stub.setIDs) do
        if id == setID then table.remove(stub.setIDs, index) break end
    end
end

local function Copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

C_EquipmentSet = {
    GetEquipmentSetIDs = function() return Copy(stub.setIDs) end,
    GetNumEquipmentSets = function() return #stub.setIDs end,
    GetEquipmentSetAssignedSpec = function(setID) return stub.sets[setID] and stub.sets[setID].spec end,
    GetItemIDs = function(setID) return stub.sets[setID] and Copy(stub.sets[setID].items) end,
    GetItemLocations = function(setID) return stub.sets[setID] and Copy(stub.sets[setID].locations) end,
    GetEquipmentSetInfo = function(setID)
        local set = stub.sets[setID]
        if set == nil then return nil end
        local lost = 0
        for _, location in pairs(set.locations) do
            if location == -1 then lost = lost + 1 end
        end
        return set.name, set.icon, setID, false, 0, 0, 0, lost, 0
    end,
}

-- The game's unpacking of a location: only whether it's in the bank.
function EquipmentManager_GetLocationData(location)
    if location < 0 then return {} end
    return { isBank = math.floor(location / stub.BANK) % 2 == 1 }
end

-- Tooltips, as TooltipDataHandler builds them: a Set call makes an info
-- (getter and its arguments), processing it clears the lines, adds the
-- game's own and runs the post-calls registered for its type.
Enum = { TooltipDataType = { EquipmentSet = 14 } }
local postCalls = {}
TooltipDataProcessor = {
    AddTooltipPostCall = function(tooltipType, fn)
        postCalls[tooltipType] = postCalls[tooltipType] or {}
        table.insert(postCalls[tooltipType], fn)
    end,
}

GameTooltip = { lines = {}, shown = false }
function GameTooltip:ClearLines() self.lines = {} end
function GameTooltip:AddLine(text, r, g, b) table.insert(self.lines, { left = text, color = { r, g, b } }) end
function GameTooltip:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
    table.insert(self.lines, { left = left, right = right, rightColor = { rr, rg, rb } })
end
function GameTooltip:Show() self.shown = true end
function GameTooltip:Hide() self.shown = false; self.infoList = nil end
function GameTooltip:IsShown() return self.shown end
function GameTooltip:GetPrimaryTooltipInfo() return self.infoList and self.infoList[1] end

local function SetData(setID, id)
    local set = stub.sets[setID]
    if set == nil then return nil end
    local data = { type = Enum.TooltipDataType.EquipmentSet, id = id, lines = { { leftText = set.name } } }
    local _, _, _, _, _, _, _, lost = C_EquipmentSet.GetEquipmentSetInfo(setID)
    if lost > 0 then
        table.insert(data.lines, { leftText = "Items missing" })
    end
    return data
end

-- Getters, as C_TooltipInfo's: an action slot holds a set (stub.actions).
stub.actions = {}
stub.actionDataID = function(setID) return setID end   -- what the action's data.id holds
local getters = {
    GetEquipmentSet = function(setID) return SetData(setID, nil) end,
    GetAction = function(slot)
        local setID = stub.actions[slot]
        return setID and SetData(setID, stub.actionDataID(setID))
    end,
}

function GameTooltip:ProcessInfo(info)
    local data = getters[info.getterName](unpack(info.getterArgs))
    if data == nil then
        self:Hide()
        return false
    end
    self.infoList = { info }
    self:ClearLines()
    for _, line in ipairs(data.lines) do
        self:AddLine(line.leftText)
    end
    for _, fn in ipairs(postCalls[data.type] or {}) do
        fn(self, data)
    end
    self:Show()
    return true
end

function GameTooltip:SetEquipmentSet(setID) return self:ProcessInfo({ getterName = "GetEquipmentSet", getterArgs = { setID } }) end
function GameTooltip:SetAction(slot) return self:ProcessInfo({ getterName = "GetAction", getterArgs = { slot } }) end
function GameTooltip:RebuildFromTooltipInfo()
    stub.rebuilds = stub.rebuilds + 1
    local info = self:GetPrimaryTooltipInfo()
    if info then self:ProcessInfo(info) end
end

-- The tooltip's lines as text, for the checks.
function stub.TooltipText()
    local out = {}
    for _, line in ipairs(GameTooltip.lines) do
        table.insert(out, line.right and (line.left .. " | " .. line.right) or line.left)
    end
    return out
end

-- Menus, as Blizzard_Menu: a generator fills a root description; then the
-- callbacks for its tag (Menu.ModifyMenu) run with the owner and the root.
local modifiers = {}
Menu = {
    ModifyMenu = function(tag, fn)
        modifiers[tag] = modifiers[tag] or {}
        table.insert(modifiers[tag], fn)
    end,
}

local function Description()
    local root = { items = {} }
    function root:SetTag(tag) self.tag = tag end
    function root:CreateDivider() table.insert(self.items, { divider = true }) end
    function root:CreateButton(text, fn)
        local button = { text = text, fn = fn, enabled = true }
        function button:SetEnabled(enabled) self.enabled = enabled end
        table.insert(self.items, button)
        return button
    end
    return root
end

MenuUtil = {
    CreateContextMenu = function(owner, generator)
        local root = Description()
        generator(owner, root)
        for _, fn in ipairs(root.tag and modifiers[root.tag] or {}) do
            fn(owner, root, nil)
        end
        stub.menu = root
        return root
    end,
}

-- A menu item by its text (nil if it isn't there), and clicking it.
function stub.MenuItem(text)
    for _, item in ipairs(stub.menu and stub.menu.items or {}) do
        if item.text == text then return item end
    end
end

function stub.MenuTexts()
    local out = {}
    for _, item in ipairs(stub.menu.items) do
        table.insert(out, item.divider and "-" or (item.enabled and item.text or "(" .. item.text .. ")"))
    end
    return out
end

-- The Equipment Manager: a scroll box of rows, each holding an index into
-- the pane's list of set IDs. It shows stub.visibleRows rows from
-- stub.firstRow, drawing a row whenever it's (re)used, as ScrollBox does.
EventUtil = {
    ContinueOnAddOnLoaded = function(addon, fn)
        if addon == "Blizzard_UIPanels_Game" then fn() end
    end,
}

stub.visibleRows = 10
stub.firstRow = 1

local function Button()
    local button = { text = { } }
    function button.text:SetText(t) self.value = t end
    function button.text:SetTextColor(r, g, b) self.color = { r, g, b } end
    button.EditButton = { mouseOver = false }
    function button.EditButton:IsMouseOver() return self.mouseOver end
    function button:GetElementData() return self.elementData end
    return button
end

local scrollBox = { frames = {} }
function scrollBox:SetDataProvider(elements)
    self.elements = elements
    self:Layout()
end
function scrollBox:Layout()
    self.frames = {}
    for index = stub.firstRow, math.min(#self.elements, stub.firstRow + stub.visibleRows - 1) do
        local button = Button()
        button.elementData = self.elements[index]
        PaperDollEquipmentManagerPane_InitButton(button, button.elementData)
        table.insert(self.frames, button)
    end
end
function scrollBox:ForEachFrame(fn)
    for _, frame in ipairs(self.frames) do fn(frame) end
end

local pane = { ScrollBox = scrollBox }
PaperDollFrame = { EquipmentManagerPane = pane }

function SortEquipmentSetIDs(ids)
    local sorted = {}
    for _, id in ipairs(ids) do
        if C_EquipmentSet.GetEquipmentSetAssignedSpec(id) then table.insert(sorted, id) end
    end
    for _, id in ipairs(ids) do
        if not C_EquipmentSet.GetEquipmentSetAssignedSpec(id) then table.insert(sorted, id) end
    end
    return sorted
end

function PaperDollEquipmentManagerPane_InitButton(button, elementData)
    stub.inits = stub.inits + 1
    local setID = pane.equipmentSetIDs[elementData.index]
    local name, _, id, _, _, _, _, lost = C_EquipmentSet.GetEquipmentSetInfo(setID)
    button.setID = id
    button.text:SetText(name)
    button.text:SetTextColor(lost > 0 and 1 or 1, lost > 0 and 0.13 or 0.82, lost > 0 and 0.13 or 0)
end

function PaperDollEquipmentManagerPane_Update(equipmentSetsDirty)
    if equipmentSetsDirty then
        pane.equipmentSetIDs = SortEquipmentSetIDs(C_EquipmentSet.GetEquipmentSetIDs())
    end
    local elements = {}
    for index = 1, #pane.equipmentSetIDs do
        elements[index] = { index = index }
    end
    scrollBox:SetDataProvider(elements)
end

-- The pane opening, as its OnShow does; and the game's events for it.
function stub.ShowPane() PaperDollEquipmentManagerPane_Update(true) end
function stub.SetsChanged()
    stub.Fire("EQUIPMENT_SETS_CHANGED")
    PaperDollEquipmentManagerPane_Update(true)
end

-- Scrolling the list: rows reused for other indexes.
function stub.Scroll(first)
    stub.firstRow = first
    scrollBox:Layout()
end

-- The names in the rows shown, top first.
function stub.Rows()
    local out = {}
    for _, frame in ipairs(scrollBox.frames) do table.insert(out, frame.text.value) end
    return out
end

-- The row showing a set, by name.
function stub.Row(name)
    for _, frame in ipairs(scrollBox.frames) do
        if frame.text.value == name then return frame end
    end
end

-- The gear button's menu (GearSetEditButton_OnMouseDown), opened on a row.
function stub.OpenGearMenu(name)
    local button = stub.Row(name)
    button.EditButton.mouseOver = true
    MenuUtil.CreateContextMenu(pane, function(owner, root)
        root:SetTag("MENU_PAPERDOLL_FRAME")
        root:CreateButton("Edit", function() end)
    end)
    button.EditButton.mouseOver = false
end

-- Hovering a row (GearSetButton_OnEnter).
function stub.HoverRow(name)
    GameTooltip:SetEquipmentSet(stub.Row(name).setID)
end
