-- Equipment Manager Plus: what every part of the addon shares. The in-game
-- text (L), the version and the slash command, chat messages, running our
-- code from the game's hooks without breaking the game's own, and the names
-- of equipment slots.

local ADDON_NAME, ns = ...

-- The addon's table, private to its files (each gets it from ns): no global,
-- so no other addon or macro can reach into it (docs/architecture.md, rule
-- 5). The only globals are what the game needs by name: the saved variable
-- and the slash command.
local EquipmentManagerPlus = {}
ns.EquipmentManagerPlus = EquipmentManagerPlus

EquipmentManagerPlus.VERSION = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")

-- Every piece of text shown in game. Each one is used somewhere (a test
-- checks); take one out when nothing uses it any more.
EquipmentManagerPlus.L = {
    VERSION = "|cffffd100Equipment Manager Plus|r %s",

    -- A set's tooltip: what it can't put on.
    MISSING = "Missing:",
    IN_BANK = "In your bank:",
    LOADING = "Loading...",
    UNKNOWN_ITEM = "Unknown item",

    -- Chat, after equipping a set.
    CHAT_PREFIX = "|cffffd100Equipment Manager Plus:|r ",
    EQUIPPED_MISSING = "%s is missing %s.",
    EQUIPPED_IN_BANK = "%s needs %s from your bank.",

    -- A set's gear menu.
    MOVE_UP = "Move Up",
    MOVE_DOWN = "Move Down",
    MOVE_TOP = "Move to Top",
    MOVE_BOTTOM = "Move to Bottom",
}

local L = EquipmentManagerPlus.L

-- A line in chat, after the addon's name.
function EquipmentManagerPlus.Print(text)
    print(L.CHAT_PREFIX .. text)
end

-- /emp: says the version (the addon has no window to open).
SLASH_EQUIPMENTMANAGERPLUS1 = "/emp"
SlashCmdList.EQUIPMENTMANAGERPLUS = function()
    print(string.format(L.VERSION, tostring(EquipmentManagerPlus.VERSION)))
end

-- fn wrapped for the game to call (a hook, a menu callback): an error in it
-- is reported as any addon error is, but never stops the game's own code
-- that called it, so a bug of ours can't break the character window.
function EquipmentManagerPlus.Safe(fn)
    local handler = geterrorhandler()
    return function(...)
        local count = select("#", ...)
        local args = { ... }
        xpcall(function() return fn(unpack(args, 1, count)) end, handler)
    end
end

-- The game's own names for the equipment slots (its global strings, as the
-- character window's slot tooltips use), by inventory slot.
local SLOT_STRINGS = {
    "HEADSLOT", "NECKSLOT", "SHOULDERSLOT", "SHIRTSLOT", "CHESTSLOT",
    "WAISTSLOT", "LEGSSLOT", "FEETSLOT", "WRISTSLOT", "HANDSSLOT",
    "FINGER0SLOT", "FINGER1SLOT", "TRINKET0SLOT", "TRINKET1SLOT", "BACKSLOT",
    "MAINHANDSLOT", "SECONDARYHANDSLOT", "RANGEDSLOT", "TABARDSLOT",
}

-- "Head", "Finger", ...; empty for a slot the game has no name for.
function EquipmentManagerPlus.SlotName(slot)
    local key = SLOT_STRINGS[slot]
    return key and _G[key] or ""
end
