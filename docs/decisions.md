# Decisions

Why the addon works the way it does: the choices made while building it, what
was tried and dropped, and what's still open. `README.md` says what each
feature does; this says why. Read it before changing a feature, so a rejected
idea isn't tried again by accident.

## The addon

- **Improve Blizzard's Equipment Manager, don't replace it** (Josh,
  2026-12-01). Josh found the game's Equipment Manager has everything he
  needs except two things: saying *which* items a set is missing (it only
  says something is), and putting the sets in his own order. Full gear
  addons (ItemRack, Outfitter Forever, Loadout) and new-window ones
  (Equipment Forever) were looked at and passed over: they bring their own
  sets, windows and automation. So the sets stay the game's, and the addon
  only adds to the game's own list, tooltip and menu.
- **Built the shared way** (Josh, 2026-12-01; moved 2026-12-02): the
  repository layout, docs, module rules, tests, deploy and release workflow
  of `wow-addon-development` (`playbook.md`, `forever-notes.md`,
  `ui-principles.md`). First built from Vendor Profit's copies; on
  2026-12-02 the tooling, the events bus, the slash command, the test
  harness and the stub's base were brought in line with
  `wow-addon-development/template/` (generated with `new-addon.py`), so
  future template changes apply cleanly. Vendor Profit stays the worked
  example.
- **The events bus is there, empty** (2026-12-02): the template's bus and
  its tests, with no events yet. Each feature listens to the game's own
  events (`EQUIPMENT_SETS_CHANGED`) and nothing has news for another
  module.
- **`/emp` says the version** (2026-12-02), as the template's does: the
  addon has no window to open, and it shows which deploy is in game.
- **Forever's own interface code is the reference** (2026-12-01). It's
  published on github.com/Gethe/wow-ui-source, branch `forever` (Forever's
  files are under `Camelot\`; build 1.60.1 when this was written). Both
  features were designed from it, not guessed: `docs/architecture.md` lists
  what we rely on.

## Missing items

- **In the set's tooltip** (2026-12-01): that's where the game says
  something is missing (the set's name turns red, its tooltip says so), so
  that's where the list goes. Each item shows its icon, its link (in its
  quality's color) and its slot on the right, so two missing rings are told
  apart.
- **Missing and in the bank are separate** (2026-12-01): an item in the
  bank isn't lost, it just can't be put on from here: telling them apart
  says whether to go looking or go to the bank. Ignored and empty slots
  aren't listed: the set doesn't want them.
- **Don't trust the locations for ignored slots or the bank** (bug,
  2026-12-02). Seen in game: a set's ignored slots (shirt, ranged, tabard)
  were listed as Missing, each *Loading...* for good, and an item in the
  bank was listed as Missing too. Cause: the first version trusted the
  game's constants (`GetItemLocations` says 1 for an ignored slot), but the
  game reports ignored slots as -1, missing, with an item ID that isn't an
  item (so its name never loads), and a banked item as -1 while you're away
  from the bank. Now ignored slots come from
  `C_EquipmentSet.GetIgnoredSlots` (what the game's own PaperDollFrame
  reads), and a -1 item you have a copy of in the bank (`GetItemCount`
  with the bank, as of your last visit) is listed as In your bank. Josh
  didn't mind the bank part much; kept because it's small and it's what
  the heading promised.
- **A tooltip post-call, not a hook on SetEquipmentSet** (2026-12-01).
  Forever's tooltips are built by `TooltipDataHandler`, which also rebuilds
  a tooltip by itself (`TOOLTIP_DATA_UPDATE`) without calling
  `SetEquipmentSet` again: lines added by a hook on it would vanish then.
  `TooltipDataProcessor.AddTooltipPostCall` runs on every build.
- **Which set a tooltip shows** (2026-12-01): `SetEquipmentSet(setID)`'s
  argument, read from the tooltip's info (certain, from the game's code).
- **Not on action buttons** (Josh, 2026-12-02): a set's tooltip on an action
  button got the lines too, when its data's `id` matched the set's name;
  dropped as not needed.
- **Item names not loaded yet** (2026-12-01): *Loading...* in their place,
  then the tooltip is drawn again once, after the batch arrives, and only if
  it still shows the same thing (not after it closed or moved on).
- **No chat line after equipping** (Josh, 2026-12-02). The first version
  said in chat what an equipped set couldn't put on
  (`EQUIPMENT_SWAP_FINISHED`). Nothing showed in game, and Josh doesn't
  need it: removed rather than debugged. If it's wanted again, first find
  out whether that event fires at all (and with the set's ID) on Forever.

## Set order

- **Moves in the set's gear menu** (2026-12-01): Move Up, Move Down, Move to
  Top, Move to Bottom, under the game's Edit, grayed out where they can't
  move. Chosen over drag and drop because dragging a set already picks it
  up for the action bars (the game's `PickupEquipmentSet`), and over extra
  arrow buttons on each row, which would crowd the row's gear and delete
  buttons. To Top and To Bottom save opening the menu many times for a long
  move. Drag to reorder could still come later (Shift-drag, say) if the
  menu feels slow.
- **Your order wins over the game's** (2026-12-01). The game puts sets tied
  to a specialization first. Once you've moved a set, your order is used
  as is; until then the game's order is untouched.
- **Saved as every set as shown** (2026-12-01): a move saves the whole list
  as you see it, not just the one set, so the order is always complete and
  sets you never moved stay where they were.
- **New sets at the bottom; deleted sets forgotten** (2026-12-01). The game
  reuses a deleted set's ID for the next new set, which would otherwise
  take the deleted one's place. Deleted sets are dropped from the order on
  `EQUIPMENT_SETS_CHANGED`, but an empty list only counts once this session
  has seen the character's sets: around login the game can say there are
  none before it has loaded them, which would wipe the order.
- **Applied to the game's list after each update** (2026-12-01). Forever's
  Equipment Manager keeps the set IDs it shows in
  `EquipmentManagerPane.equipmentSetIDs`, and each row holds only an index
  into it. After every `PaperDollEquipmentManagerPane_Update` the list is
  put in your order in place and the rows on screen drawn again; rows drawn
  later (scrolling) read the same list. Replacing `SortEquipmentSetIDs`
  instead was rejected: the game's own code would then run ours every time,
  tainting it. Only entries that move are written, and nothing is redrawn
  when nothing moved.
- **Taint** (2026-12-01): writing into the game's list makes those entries
  "tainted" (written by an addon). The game reads them only on later updates
  of that list, which nothing protected depends on, and makes a fresh,
  clean list whenever the window opens. No blocked actions seen in game so
  far (2026-12-02).
- **Per character** (2026-12-01): sets belong to the character, so the order
  is saved in `EquipmentManagerPlusCharDB`.

## Open items

- **Seen in game** (Josh, 2026-12-02): reordering works: the moves in the
  gear menu, the list following them, and the order holding (reopening,
  equipping, logging out). No "Interface action blocked" seen since; keep
  an eye out for one naming the addon, in combat especially, as taint can
  show up late.
- **Seen in game** (Josh, 2026-12-02): the Missing lines, with icon, link
  and slot name (a sold bracer, a banked chest).
- **Unconfirmed in game** (2026-12-02): the fix for ignored slots (not
  listed) and for banked items (under In your bank, in gold).
- **The order is per PC.** WoW's saved variables are local, so on a second
  PC the list starts in the game's order until sets are moved there too.
