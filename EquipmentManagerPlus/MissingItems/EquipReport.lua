-- After a set is equipped, says in chat which of its items it couldn't put
-- on: those missing, and those in the bank. Nothing when it put everything
-- on. Items left in the bags (armor can't change in combat) aren't missing,
-- so they're not mentioned.

local _, ns = ...
local EquipmentManagerPlus = ns.EquipmentManagerPlus
local Sets = EquipmentManagerPlus.Sets
local L = EquipmentManagerPlus.L

-- The items' links, joined; nil until every one has its info (then report
-- is called again, once they've arrived).
local function Links(items, report)
    local links, ready = {}, true
    for _, item in ipairs(items) do
        if item.itemID == nil then
            table.insert(links, L.UNKNOWN_ITEM)
        else
            local link = Sets.ItemInfo(item.itemID, report)
            ready = ready and link ~= nil
            table.insert(links, link)
        end
    end
    return ready and table.concat(links, ", ") or nil
end

local function Report(setID)
    local unavailable = Sets.Unavailable(setID)
    if unavailable == nil or #unavailable.missing + #unavailable.bank == 0 then
        return
    end
    local name = C_EquipmentSet.GetEquipmentSetInfo(setID)
    local said = false
    local function Say()
        if said then
            return
        end
        local missing = Links(unavailable.missing, Say)
        local bank = Links(unavailable.bank, Say)
        if missing == nil or bank == nil then
            return
        end
        said = true
        if #unavailable.missing > 0 then
            EquipmentManagerPlus.Print(L.EQUIPPED_MISSING:format(name, missing))
        end
        if #unavailable.bank > 0 then
            EquipmentManagerPlus.Print(L.EQUIPPED_IN_BANK:format(name, bank))
        end
    end
    Say()
end

-- EQUIPMENT_SWAP_FINISHED says which set was equipped, from the Equipment
-- Manager, an action button or a macro alike.
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("EQUIPMENT_SWAP_FINISHED")
watcher:SetScript("OnEvent", EquipmentManagerPlus.Safe(function(_, _, _, setID)
    if setID ~= nil then
        Report(setID)
    end
end))
