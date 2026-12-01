-- Puts your set order on the game's Equipment Manager (the list of sets in
-- the character window), and adds Move Up, Move Down, Move to Top and Move
-- to Bottom to each set's gear menu.
--
-- How Forever draws that list (Blizzard_UIPanels_Game, Camelot\
-- PaperDollFrame.lua, build 1.60.1): PaperDollEquipmentManagerPane_Update
-- keeps the set IDs it shows in PaperDollFrame.EquipmentManagerPane
-- .equipmentSetIDs, sorted by SortEquipmentSetIDs (sets tied to a spec
-- first), and each row of its scroll box holds only an index into that
-- list. So after every update the list is put into your order, in place,
-- and the rows on screen drawn again; rows drawn later (scrolling) read the
-- same list. The game only makes a fresh list when the sets change, and
-- that update is followed the same way.
--
-- Taint: the addon writes only the entries of that list that move, after
-- the game has drawn from its own fresh list. The game reads ours on later
-- updates (bags changing, equipping), which run on their own, not inside
-- opening a window. Nothing protected reads it. Unconfirmed in game: watch
-- for "Interface action blocked" after reordering.
--
-- The gear menu (GearSetEditButton_OnMouseDown) is the game's menu tagged
-- MENU_PAPERDOLL_FRAME, owned by the pane. It doesn't say which set it's
-- for; it opens as the mouse goes down on that set's gear button, so the
-- set is the row whose gear button is under the mouse.

local _, ns = ...
local EquipmentManagerPlus = ns.EquipmentManagerPlus
local SetOrder = EquipmentManagerPlus.SetOrder
local L = EquipmentManagerPlus.L

local MENU_TAG = "MENU_PAPERDOLL_FRAME"

local MOVES = {
    { text = L.MOVE_UP, where = SetOrder.UP },
    { text = L.MOVE_DOWN, where = SetOrder.DOWN },
    { text = L.MOVE_TOP, where = SetOrder.TOP },
    { text = L.MOVE_BOTTOM, where = SetOrder.BOTTOM },
}

local function Pane()
    return PaperDollFrame and PaperDollFrame.EquipmentManagerPane
end

-- After every update of the list: your order, and the rows drawn again if
-- anything moved.
local function FollowOrder()
    local pane = Pane()
    if pane == nil or pane.equipmentSetIDs == nil then
        return
    end
    if SetOrder.Apply(pane.equipmentSetIDs) then
        pane.ScrollBox:ForEachFrame(function(button)
            PaperDollEquipmentManagerPane_InitButton(button, button:GetElementData())
        end)
    end
end

local function SetUnderMouse(pane)
    local setID
    pane.ScrollBox:ForEachFrame(function(button)
        if button.setID ~= nil and button.EditButton and button.EditButton:IsMouseOver() then
            setID = button.setID
        end
    end)
    return setID
end

local function AddMoves(owner, rootDescription)
    local pane = Pane()
    if pane == nil or owner ~= pane or pane.equipmentSetIDs == nil then
        return
    end
    local setID = SetUnderMouse(pane)
    if setID == nil then
        return
    end
    rootDescription:CreateDivider()
    for _, move in ipairs(MOVES) do
        local button = rootDescription:CreateButton(move.text, EquipmentManagerPlus.Safe(function()
            SetOrder.Move(pane.equipmentSetIDs, setID, move.where)
            PaperDollEquipmentManagerPane_Update()
        end))
        button:SetEnabled(SetOrder.CanMove(pane.equipmentSetIDs, setID, move.where))
    end
end

-- The character window is part of the game's own Blizzard_UIPanels_Game,
-- loaded before addons; waiting for it costs nothing if it ever isn't. If
-- the game renames what we hook (a patch), the addon does nothing rather
-- than erroring at every login.
EventUtil.ContinueOnAddOnLoaded("Blizzard_UIPanels_Game", function()
    if type(PaperDollEquipmentManagerPane_Update) ~= "function"
        or type(PaperDollEquipmentManagerPane_InitButton) ~= "function" then
        return
    end
    hooksecurefunc("PaperDollEquipmentManagerPane_Update", EquipmentManagerPlus.Safe(FollowOrder))
    Menu.ModifyMenu(MENU_TAG, EquipmentManagerPlus.Safe(AddMoves))
end)
