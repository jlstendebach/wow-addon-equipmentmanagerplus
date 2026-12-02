# Equipment Manager Plus

An addon for World of Warcraft: Forever that makes the game's own Equipment Manager (the equipment sets in the character window) better. It adds nothing of its own to look at: your sets stay Blizzard's, and everything here shows up in the game's list, its tooltips and its menus.

- **Missing items:** a set's tooltip lists the items it can't put on, each with its slot: those **missing** (sold, mailed, destroyed, or somewhere the game can't find) and those **in your bank**. The game's own tooltip only says something is missing. After you equip a set, a line in chat says the same.
- **Your own order:** each set's gear menu gets **Move Up**, **Move Down**, **Move to Top** and **Move to Bottom**. The list keeps your order from then on, for that character.

`/emp` says which version is installed.

## Install

Download the latest `EquipmentManagerPlus-<version>.zip` from the repository's **Releases** and unzip it into `World of Warcraft\_forever_\Interface\AddOns\`. Or copy the `EquipmentManagerPlus` folder there yourself. Everything in it is the addon. Everything outside it (this README, `tests/`, `scripts/`, `.github/`) is for development only.

```
wow-addon-equipmentmanagerplus/
    EquipmentManagerPlus/   <- the addon; copy this folder as-is
    tests/                  <- stubbed-client tests
    scripts/                <- release versioning and version stamping
    .github/                <- the test and release workflows
    docs/                   <- architecture and decisions
    deploy.bat              <- copies the addon into WoW (development)
    update.bat              <- brings your branch up to date with main, then deploys
    README.md
```

The folder must stay named `EquipmentManagerPlus` to match `EquipmentManagerPlus.toc`.

For development on Windows, `deploy.bat` mirrors the folder into AddOns and stamps the version from git. It shows the commit it deployed (its short hash and message, and *+ uncommitted changes* when the addon has edits not committed yet), so you can tell deploys apart. Run it, then `/reload` in game, or restart WoW if files were added or removed. It expects WoW in `C:\Program Files (x86)\World of Warcraft`; if yours is elsewhere, create a `deploy.local.bat` next to it (git ignores it) with one line:

```bat
set "ADDONS=D:\Games\World of Warcraft\_forever_\Interface\AddOns"
```

`update.bat` brings the branch you're on up to date with `main`, fetches the release tags, and runs `deploy.bat`. Run it after a pull request is merged.

## Missing items

Hover a set in the Equipment Manager. Below the game's own lines:

- **Missing:** (in red) each item the game can't find, with its slot on the right (*Finger*, *Trinket*).
- **In your bank:** (in gold) each item that's in your bank or its bags.

Items you're wearing or carrying, slots the set ignores, and slots it keeps empty aren't listed. A set with everything to hand shows just the game's lines. If the game hasn't loaded an item's name yet, it shows *Loading...* and the tooltip fills in a moment later. A missing slot the game doesn't name shows *Unknown item*.

The same lines are added to a set's tooltip on an action button, when the game says which set it is.

After a set is equipped (from the Equipment Manager, an action button or a macro), chat says what it couldn't put on: *PvP is missing [Band of Accuria].* and *PvP needs [Hand of Justice] from your bank.* Nothing is said when it put everything on. Armor left in your bags because you're in combat isn't missing, so it isn't mentioned.

## Set order

Hover a set and click its gear button. Under the game's **Edit**:

- **Move Up** and **Move Down**: one place.
- **Move to Top** and **Move to Bottom**.

Moves that can't happen (the top set up) are grayed out. The list changes straight away and stays in your order: reopening the window, equipping, scrolling and changing sets all keep it. Until you move a set, the list is in the game's order (sets tied to a specialization first). Once you have, your order wins, specialization or not.

A new set goes at the bottom. A deleted set is forgotten, so a new set the game gives the same ID goes at the bottom too, not into the deleted set's place.

The order is saved per character, in WoW's saved variables on the PC you play on.

## How it works

- It reads the game's equipment sets with `C_EquipmentSet` and never changes them: no set is created, saved, renamed or deleted by the addon.
- The game's Equipment Manager keeps the set IDs it shows in a list that each row points into. After every update of the list, the addon puts that list in your order and draws the rows on screen again (`docs/architecture.md`, "The game's code we rely on").
- The moves are added to the game's gear menu with `Menu.ModifyMenu`, the tooltip lines with `TooltipDataProcessor`, and the chat line on `EQUIPMENT_SWAP_FINISHED`.
- Every hook is wrapped so an error in the addon is reported without breaking the character window. If a patch renames the game's functions it hooks, the order feature does nothing rather than erroring.

Files, one folder per module (`docs/architecture.md`), in `EquipmentManagerPlus/`:

**`Core/`**: what every part of the addon shares.

| File | What it does |
| --- | --- |
| `Core.lua` | The in-game text, the version and `/emp`, chat, running the addon's code safely from the game's hooks, and slot names |
| `Events.lua` | The events bus: how modules tell each other news without calling each other (`docs/architecture.md`); no events yet |
| `Sets.lua` | Which of a set's items it can't put on (missing or in the bank), and items' links and icons once the game has them |

**`SetOrder/`**: your own order for your sets.

| File | What it does |
| --- | --- |
| `SetOrder.lua` | The saved order: putting a list of sets into it, moving a set, forgetting deleted sets |
| `OrderMenu.lua` | Puts the order on the game's Equipment Manager list, and the moves on each set's gear menu |

**`MissingItems/`**: what a set can't put on.

| File | What it does |
| --- | --- |
| `MissingTooltip.lua` | The Missing and In your bank lines in a set's tooltip |
| `EquipReport.lua` | The chat line after equipping a set that couldn't put everything on |

Saved data, per character (`EquipmentManagerPlusCharDB`):

- `order = { setID, ... }`: your order for your sets, top first. Absent until you first move a set.

## Tests

`tests/` loads the addon into a stubbed WoW: Forever client, shaped like the game's own Equipment Manager code, running real Lua 5.1:

```powershell
pip install lupa
python tests/test.py
```

The stub is not the real client. Anything it passes still needs checking in game.

## Contributing

`CLAUDE.md` holds the project's rules and the routine for every change (tests, README, branch, commit message, pull request), for Claude sessions and people alike. Personal additions go in a `CLAUDE.local.md`, which git ignores.

`main` is protected: every change goes through a pull request. `.github/workflows/test.yml` checks each one: the tests pass, every commit is a [Conventional Commit](https://www.conventionalcommits.org/) (`feat: ...`, `fix: ...`), the `.toc` still says `## Version: @project-version@`, and it notes what merging would release.

## Releases

Releases are automatic, and nobody sets the version by hand. `EquipmentManagerPlus.toc` says `## Version: @project-version@`; the real version is worked out from the commit messages. Merging into `main` runs `.github/workflows/release.yml`, which, if anything in `EquipmentManagerPlus/` changed since the last release:

1. works out the version (`scripts/next-version.sh`) from the commits since the last release that changed the addon, the biggest wins:
   - `feat!:` or `BREAKING CHANGE`: major (1.2.0 → 2.0.0)
   - `feat:`: minor (1.2.0 → 1.3.0)
   - anything else: patch (1.2.0 → 1.2.1)
2. runs the tests (no release if any fail),
3. stamps the version into the `.toc` inside the zip and checks every file it loads is there,
4. zips the `EquipmentManagerPlus` folder as `EquipmentManagerPlus-<version>.zip`,
5. publishes a GitHub release tagged `v<version>`, titled *Equipment Manager Plus &lt;version&gt;*, with the commit messages since the last release as its notes.

Merges that only change docs, tests or workflows release nothing. Squash merges count too: their message is the pull request's title, and `Feat - Scope - Title` counts as a `feat`.

**Local copies.** `scripts/stamp-version.ps1` stamps the version from git into a copy of the `.toc`, for deploy scripts: `1.2.0` on a release, `1.2.0-3` three commits past it, `dev` before the first release. Copied by hand, the addon shows `@project-version@`.
