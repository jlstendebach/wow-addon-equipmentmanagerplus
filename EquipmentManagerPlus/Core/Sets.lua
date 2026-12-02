-- What the game knows about an equipment set's items: which ones a set can't
-- put on (missing, or in the bank), and their names and icons for showing,
-- waiting for the game's item info when it isn't there yet.

local _, ns = ...
local EquipmentManagerPlus = ns.EquipmentManagerPlus

local Sets = {}
EquipmentManagerPlus.Sets = Sets

-- What C_EquipmentSet.GetItemLocations says for a slot (the game's
-- Constants.lua): -1 the set's item isn't on you or in your bags, 0 a slot
-- the set keeps empty, 1 a slot it ignores. Anything else is where the item
-- is, packed into one number.
--
-- Seen in game (2026-12-02), the game doesn't keep to those: an ignored slot
-- comes back as -1 (with an item ID that isn't an item), and so does an
-- item in the bank while you're away from it. So ignored slots are taken
-- from C_EquipmentSet.GetIgnoredSlots (as the game's own PaperDollFrame
-- does), and a -1 item you have in the bank is counted as in the bank.
local ITEM_MISSING = -1
local EMPTY_SLOT = 0
local IGNORED_SLOT = 1

-- Every equipment slot, head (1) to tabard (19). Read slot by slot, not with
-- pairs: the game's tables have holes, and pairs has no order.
local FIRST_SLOT, LAST_SLOT = 1, 19

-- Whether you have the item in the bank, as of your last visit there
-- (C_Item.GetItemCount counts the bank when asked). Any copy counts.
local function HaveInBank(itemID)
    return C_Item.GetItemCount(itemID, true) > C_Item.GetItemCount(itemID)
end

-- The set's items it can't put on, in slot order:
-- { missing = { { slot, itemID }, ... }, bank = { ... } }. itemID can be nil
-- if the game doesn't say what a missing slot held. nil for a set that
-- doesn't exist (deleted since).
function Sets.Unavailable(setID)
    local itemIDs = C_EquipmentSet.GetItemIDs(setID)
    local locations = C_EquipmentSet.GetItemLocations(setID)
    if itemIDs == nil or locations == nil then
        return nil
    end
    local ignored = C_EquipmentSet.GetIgnoredSlots(setID) or {}
    local result = { missing = {}, bank = {} }
    for slot = FIRST_SLOT, LAST_SLOT do
        local location, itemID = locations[slot], itemIDs[slot]
        if ignored[slot] then
            -- Not wanted by the set, whatever the location says.
        elseif location == ITEM_MISSING then
            local list = itemID and HaveInBank(itemID) and result.bank or result.missing
            table.insert(list, { slot = slot, itemID = itemID })
        elseif location ~= nil and location ~= EMPTY_SLOT and location ~= IGNORED_SLOT
            -- The game's own unpacking of a location (EquipmentManager.lua).
            and EquipmentManager_GetLocationData(location).isBank then
            table.insert(result.bank, { slot = slot, itemID = itemIDs[slot] })
        end
    end
    return result
end

-- Waiting for item info: itemID -> { [fn] = true }, and the callbacks due.
local waiting = {}
local due = {}
local scheduled = false

local function RunDue()
    scheduled = false
    local list = due
    due = {}
    for fn in pairs(list) do
        fn()
    end
end

-- Calls fn once the item's info is here. Items arriving together call each
-- fn once, a moment after the first: a tooltip listing four items not
-- loaded yet is redrawn once, not four times.
local function WhenLoaded(itemID, fn)
    if waiting[itemID] then
        waiting[itemID][fn] = true
        return
    end
    waiting[itemID] = { [fn] = true }
    Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
        for callback in pairs(waiting[itemID] or {}) do
            due[callback] = true
        end
        waiting[itemID] = nil
        if not scheduled then
            scheduled = true
            C_Timer.After(0, RunDue)
        end
    end)
end

-- The item's link (in its quality's color) and icon. nil while the game
-- hasn't its info yet; onLoad (optional) is then called once it arrives.
function Sets.ItemInfo(itemID, onLoad)
    local _, link, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
    if link == nil then
        if onLoad then
            WhenLoaded(itemID, onLoad)
        end
        return nil
    end
    return link, icon
end
