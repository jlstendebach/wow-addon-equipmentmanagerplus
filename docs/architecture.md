# Architecture

How the addon's code is divided into modules, what each one owns, and how
modules may talk to each other. Read it before adding a file, moving code
between files, or making one part of the addon use another.

Why individual features are the way they are lives in `decisions.md`. This
file is only about structure. The tests read it (the public API list and
the events table) and check the code against it, so keep it in step. The
method is the playbook's (`wow-addon-development/playbook.md`,
"Architecture"): the addon is small, but it has the same layers and rules
from the start, so it can grow without tangling.

## Layers

```
 Features      Set Order        Missing Items
                   |                  |
 Foundation    Core ------------------+
```

- **Features** are what a player sees: each adds to the game's own
  Equipment Manager. The addon has no window of its own.
- **Core**: the in-game text, the version and slash command, the
  events bus, running our code from the game's hooks safely, slot names,
  and what the game knows about a set's items.

## The rules

1. **Calls go down.** A module may call the public API of any module in a
   lower layer. Nothing calls up.
2. **Across only through an API, never in a circle.** One feature may call
   another feature's public API along a link listed here. None today: a new
   one needs a line here, and must not close a loop.
3. **News goes up as events.** What a lower layer, or a feature with no
   link, needs to hear about is an event on the bus (`Core/Events.lua`;
   "Events" below), never a call up. The catalogue is empty so far: each
   feature listens to the game's own events directly.
4. **Each module owns its saved data.** Only the owning module reads or
   writes its keys of `EquipmentManagerPlusCharDB` (see the table below).
   Others ask through its API.
5. **Insides are sealed.** A module keeps its internals as file-local
   `local`s and exports one table: its public API. Module tables hang off
   the addon's own table, which is private: each file gets it from the
   addon's namespace (`local EquipmentManagerPlus = ns.EquipmentManagerPlus`),
   and there's no global `EquipmentManagerPlus`. The addon's only global is
   what the game needs by name: its saved variable and the slash command
   (a test checks).
6. **The game's code is read, never changed.** Features hook the game's
   functions after they run (`hooksecurefunc`), add to its menus
   (`Menu.ModifyMenu`) and tooltips (`TooltipDataProcessor`), each wrapped
   in `EquipmentManagerPlus.Safe` so an error of ours is reported without
   breaking the game's own code. No game function is replaced.
7. **Tests belong to the module they test.** A module's tests may use any
   of its functions, not only the public ones. Helpers that exist only for
   tests go under `Module._test`, which the addon itself never uses.
8. **The rules are tested.** A test scans every file for uses of other
   modules and checks each: the layers, the allowed links between features,
   and the target module's public API (listed below; the test reads that
   list, and checks each name on it exists), and uses of the addon's own
   table (`EquipmentManagerPlus.X`), which only Core fills; and that every
   event is in the catalogue and is both sent and heard.

## Modules

| Module | Folder and files | Owns saved data | Hooks into the game |
|---|---|---|---|
| **Set Order** | `SetOrder/`: SetOrder (the order), OrderMenu (the list and the gear menu) | `order` | `PaperDollEquipmentManagerPane_Update`, the `MENU_PAPERDOLL_FRAME` menu, `EQUIPMENT_SETS_CHANGED` |
| **Missing Items** | `MissingItems/`: MissingTooltip | none | equipment set tooltips (post-call) |
| **Core** | `Core/`: Core, Events, Sets | none | none |

## Public APIs

What each module offers the others: the only names another module may use.
The test reads this list: a call into another module that isn't on it
fails, and so does a name here that its module doesn't define. Add a name
when another module needs it, after checking it belongs in the API (a
question about the module's data, or an action on it) rather than reaching
into how the module works.

- **Core**: `EquipmentManagerPlus.L`, `EquipmentManagerPlus.Safe`, `EquipmentManagerPlus.SlotName`, `Events.Listen`, `Events.Send`, `Events.Unlisten`, `Sets.ItemInfo`, `Sets.Unavailable`
- **Set Order**: none
- **Missing Items**: none

`EquipmentManagerPlus.X` is a name on the addon's own table rather than a
module table: Core's shared helpers. Only Core puts names there, and the
test checks other modules' uses of them against this list like any other
call.

## Events

Names are past tense: something that happened. Delivery is immediate, in
the order listeners started listening; a listener's error is reported and
doesn't stop the others. Add an event here when you add one to
`Events.KNOWN`.

| Event | Sent by | Arguments | When |
|---|---|---|---|

## The game's code we rely on

From Forever's own interface code (the `forever` branch of
github.com/Gethe/wow-ui-source; the files are under `Camelot\`), build
1.60.1. A patch that changes these needs the addon checked:

- `PaperDollEquipmentManagerPane_Update(dirty)` rebuilds
  `PaperDollFrame.EquipmentManagerPane.equipmentSetIDs` (from
  `SortEquipmentSetIDs`) only when `dirty`, then gives the scroll box one
  element per set, `{ index = i }`, an index into that list.
- `PaperDollEquipmentManagerPane_InitButton(button, elementData)` draws a
  row from `equipmentSetIDs[elementData.index]`.
- `GearSetEditButton_OnMouseDown` opens the gear menu with
  `MenuUtil.CreateContextMenu(PaperDollFrame.EquipmentManagerPane, ...)`,
  tagged `MENU_PAPERDOLL_FRAME`.
- `GearSetButton_OnEnter` shows `GameTooltip:SetEquipmentSet(setID)`, an
  `Enum.TooltipDataType.EquipmentSet` tooltip whose info has
  `getterName = "GetEquipmentSet"` and `getterArgs = { setID }`.
- `C_EquipmentSet.GetItemLocations`: -1 missing, 0 empty, 1 ignored, else a
  packed location, unpacked by `EquipmentManager_GetLocationData`. Seen in
  game: ignored slots and items in the bank (away from it) come back as -1
  too, so ignored slots come from `C_EquipmentSet.GetIgnoredSlots`, as the
  game's own `PaperDollFrame_IgnoreSlotsForSet` reads them, and the bank
  from `C_Item.GetItemCount(itemID, true)`.

If `PaperDollEquipmentManagerPane_Update` or `_InitButton` is gone, Set
Order does nothing rather than erroring (tested).
