-- Lists, in an equipment set's tooltip, the items it can't put on: those
-- missing, and those in the bank, each with its slot. The game's own
-- tooltip only says something is missing.
--
-- Added as a post-call for the game's equipment set tooltips
-- (TooltipDataProcessor), so the lines are there however the tooltip is
-- drawn, including when the game draws it again.

local _, ns = ...
local EquipmentManagerPlus = ns.EquipmentManagerPlus
local Sets = EquipmentManagerPlus.Sets
local L = EquipmentManagerPlus.L

-- The set a tooltip shows. The Equipment Manager's rows show it with
-- GameTooltip:SetEquipmentSet(setID), so it's the call's argument. Shown
-- some other way (an action button holding the set), the data's id is
-- taken only when the tooltip's title is that set's name: what id holds
-- there is unconfirmed in game.
local function ShownSet(tooltip, data)
    local info = tooltip.GetPrimaryTooltipInfo and tooltip:GetPrimaryTooltipInfo()
    if info and info.getterName == "GetEquipmentSet" and info.getterArgs then
        return info.getterArgs[1]
    end
    if data and data.id ~= nil then
        local name = C_EquipmentSet.GetEquipmentSetInfo(data.id)
        local title = data.lines and data.lines[1] and data.lines[1].leftText
        if name ~= nil and name == title then
            return data.id
        end
    end
end

-- A tooltip waiting for item info, and what it was showing when it asked:
-- it's drawn again only if it still shows that when the info arrives.
local waiting = {}
-- Each tooltip's one redraw, so it's queued once however many items it waits for.
local redraws = {}

local function Redraw(tooltip)
    if redraws[tooltip] == nil then
        redraws[tooltip] = EquipmentManagerPlus.Safe(function()
            local info = waiting[tooltip]
            waiting[tooltip] = nil
            if info ~= nil and tooltip:IsShown() and tooltip:GetPrimaryTooltipInfo() == info then
                tooltip:RebuildFromTooltipInfo()
            end
        end)
    end
    return redraws[tooltip]
end

local function AddItems(tooltip, heading, color, items)
    if #items == 0 then
        return
    end
    tooltip:AddLine(" ")
    tooltip:AddLine(heading, color:GetRGB())
    for _, item in ipairs(items) do
        local text = L.UNKNOWN_ITEM
        if item.itemID then
            local link, icon = Sets.ItemInfo(item.itemID, Redraw(tooltip))
            if link then
                text = ("|T%s:0|t %s"):format(icon, link)
            else
                text = L.LOADING
                waiting[tooltip] = tooltip:GetPrimaryTooltipInfo()
            end
        end
        tooltip:AddDoubleLine(text, EquipmentManagerPlus.SlotName(item.slot), 1, 1, 1, 0.5, 0.5, 0.5)
    end
end

local function OnSetTooltip(tooltip, data)
    local setID = ShownSet(tooltip, data)
    if setID == nil then
        return
    end
    local unavailable = Sets.Unavailable(setID)
    if unavailable == nil then
        return
    end
    AddItems(tooltip, L.MISSING, RED_FONT_COLOR, unavailable.missing)
    AddItems(tooltip, L.IN_BANK, NORMAL_FONT_COLOR, unavailable.bank)
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.EquipmentSet, EquipmentManagerPlus.Safe(OnSetTooltip))
