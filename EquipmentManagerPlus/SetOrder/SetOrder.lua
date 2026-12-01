-- Your own order for your equipment sets, saved per character (sets belong
-- to the character). This file only keeps the order and puts a list of sets
-- into it; OrderMenu.lua applies it to the game's Equipment Manager.
--
-- The order is a list of set IDs, top first. Sets not in it (new ones) go
-- below those that are, in the order the game gives them, so a new set
-- shows up at the bottom of an ordered list.

local _, ns = ...
local EquipmentManagerPlus = ns.EquipmentManagerPlus

local SetOrder = {}
EquipmentManagerPlus.SetOrder = SetOrder

SetOrder.UP = "up"
SetOrder.DOWN = "down"
SetOrder.TOP = "top"
SetOrder.BOTTOM = "bottom"

local function Saved()
    return EquipmentManagerPlusCharDB and EquipmentManagerPlusCharDB.order
end

local function Save(order)
    EquipmentManagerPlusCharDB = EquipmentManagerPlusCharDB or {}
    EquipmentManagerPlusCharDB.order = order
end

-- Puts ids (a list of set IDs, as the game sorted them) into your order, in
-- place, writing only the entries that change. Returns whether any did.
function SetOrder.Apply(ids)
    local order = Saved()
    if order == nil or #order == 0 then
        return false
    end
    local rank = {}
    for index, id in ipairs(order) do
        rank[id] = index
    end
    local placed, rest = {}, {}
    for _, id in ipairs(ids) do
        table.insert(rank[id] and placed or rest, id)
    end
    table.sort(placed, function(a, b) return rank[a] < rank[b] end)
    local changed = false
    local index = 0
    for _, list in ipairs({ placed, rest }) do
        for _, id in ipairs(list) do
            index = index + 1
            if ids[index] ~= id then
                ids[index] = id
                changed = true
            end
        end
    end
    return changed
end

local function IndexOf(ids, setID)
    for index, id in ipairs(ids) do
        if id == setID then
            return index
        end
    end
end

-- Where setID would go in ids (the list as shown), or nil if it can't move
-- that way (already at that end, or not in the list).
local function Target(ids, setID, where)
    local from = IndexOf(ids, setID)
    if from == nil then
        return nil
    end
    local to
    if where == SetOrder.UP then
        to = from - 1
    elseif where == SetOrder.DOWN then
        to = from + 1
    elseif where == SetOrder.TOP then
        to = 1
    elseif where == SetOrder.BOTTOM then
        to = #ids
    end
    if to == nil or to < 1 or to > #ids or to == from then
        return nil
    end
    return from, to
end

-- Whether setID can move that way in ids (the list as shown).
function SetOrder.CanMove(ids, setID, where)
    return Target(ids, setID, where) ~= nil
end

-- Moves setID that way in ids (the list as shown) and saves the result as
-- your order: every set placed as you now see them. ids isn't changed.
function SetOrder.Move(ids, setID, where)
    local from, to = Target(ids, setID, where)
    if from == nil then
        return
    end
    local order = { unpack(ids) }
    table.remove(order, from)
    table.insert(order, to, setID)
    Save(order)
end

-- Forgets sets that no longer exist. The game reuses a deleted set's ID for
-- the next new set, which would otherwise take the deleted one's place
-- rather than appear at the bottom.
function SetOrder.Forget(existing)
    local order = Saved()
    if order == nil then
        return
    end
    local exists = {}
    for _, id in ipairs(existing) do
        exists[id] = true
    end
    local kept = {}
    for _, id in ipairs(order) do
        if exists[id] then
            table.insert(kept, id)
        end
    end
    Save(kept)
end

-- Sets are created and deleted with EQUIPMENT_SETS_CHANGED. Around login the
-- game can report no sets before it has loaded them (it reads 0 or empty
-- briefly around loading screens: docs/addon-playbook.md), so an empty list
-- only counts once this session has seen the character's sets.
local seenSets = false
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("EQUIPMENT_SETS_CHANGED")
watcher:SetScript("OnEvent", EquipmentManagerPlus.Safe(function()
    local ids = C_EquipmentSet.GetEquipmentSetIDs()
    if #ids > 0 then
        seenSets = true
    end
    if seenSets then
        SetOrder.Forget(ids)
    end
end))
