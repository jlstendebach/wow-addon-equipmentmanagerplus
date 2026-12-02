"""Loads EquipmentManagerPlus into a stubbed WoW: Forever client (real Lua 5.1) and
checks it: its features, and the rules every addon built this way follows
(docs/architecture.md, the module rules; the .toc, the README and the
in-game text kept in step with the code).

The stub (wowstub.lua) is not the real client: anything here still needs
checking in game.

    pip install lupa
    python tests/test.py
"""
import pathlib
import re
import sys

from lupa import lua51

ADDON = pathlib.Path(__file__).resolve().parent.parent / "EquipmentManagerPlus"
HERE = pathlib.Path(__file__).resolve().parent
TOC = (ADDON / "EquipmentManagerPlus.toc").read_text()
# The files it loads, in order, as paths in the addon folder (the .toc writes
# them the game's way, Core\Core.lua).
FILES = [f.replace("\\", "/") for f in re.findall(r"^([\w\\]+\.lua)\s*$", TOC, re.M)]
TOC_VERSION = re.search(r"^## Version: (.+)$", TOC, re.M).group(1).strip()

results = []


def check(label, cond):
    results.append((label, bool(cond)))
    print(("PASS " if cond else "FAIL ") + label)


ADDED_GLOBALS = set()   # every global the addon's files define as they load


def client(before_load=""):
    """A fresh client with EquipmentManagerPlus loaded. before_load runs after the stub
    and before the addon, to change what the addon sees at load."""
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute((HERE / "wowstub.lua").read_text())
    lua.execute('__stub.metadata.EquipmentManagerPlus = { Version = "%s" }' % TOC_VERSION)
    lua.execute(before_load)
    ns = lua.eval("{}")
    loader = lua.execute("return function(src, name) return assert(loadstring(src, name)) end")
    names = "(function() local t = {} for k in pairs(_G) do t[#t + 1] = tostring(k) end return t end)()"
    before = set(lua.eval(names).values())
    for name in FILES:
        loader((ADDON / name).read_text(), "@" + name)("EquipmentManagerPlus", ns)
    ADDED_GLOBALS.update(set(lua.eval(names).values()) - before)
    # The tests' handle on the addon. The game has no such global: the addon
    # keeps its table private (ns).
    lua.globals()["EquipmentManagerPlus"] = ns["EquipmentManagerPlus"]
    lua.execute('__stub.Fire("ADDON_LOADED", "EquipmentManagerPlus")')
    lua.execute('__stub.Fire("PLAYER_LOGIN")')
    lua.execute('__stub.Fire("PLAYER_ENTERING_WORLD")')
    return lua.execute, lua.eval


run, ev = client()

# --- Loading -----------------------------------------------------------------
on_disk = sorted(f.relative_to(ADDON).as_posix() for f in ADDON.rglob("*.lua"))
check("the .toc loads every file in the addon's folders, and only those", on_disk == sorted(FILES))
# The README's file list, one table per folder, has every file under its own.
readme = (ADDON.parent / "README.md").read_text()
listed = {"%s/%s" % (folder, f) for folder, table in re.findall(r"^\*\*`(\w+)/`\*\*[^\n]*\n\n((?:\|[^\n]*\n)+)", readme, re.M)
          for f in re.findall(r"^\| `(\w+\.lua)` \|", table, re.M)}
check("the README lists every file under its folder", listed == set(FILES))
check("version read from the .toc", ev("EquipmentManagerPlus.VERSION") == TOC_VERSION)
check("the .toc keeps the placeholder; releases and deploys stamp the real version", TOC_VERSION == "@project-version@")
check("loads with no errors", ev("#__stub.errors") == 0)
check("files loaded in toc order", FILES == ["Core/Core.lua", "Core/Events.lua", "Core/Sets.lua", "SetOrder/SetOrder.lua",
      "SetOrder/OrderMenu.lua", "MissingItems/MissingTooltip.lua", "MissingItems/EquipReport.lua"])

# --- The slash command -----------------------------------------------------------
run('SlashCmdList.EQUIPMENTMANAGERPLUS("")')
check("/emp answers with the version", any(TOC_VERSION in line for line in ev("__stub.printed").values()))


def values(table):
    return list(table.values()) if table is not None else []


# A ring and a trinket that aren't on you: the ring is gone, the trinket's in
# the bank. The head is worn, the shirt ignored, the tabard kept empty.
HEAD, RING, TRINKET, SWORD = 100, 200, 300, 400
ITEMS = '''
__stub.AddItem(100, "Lionheart Helm")
__stub.AddItem(200, "Band of Accuria")
__stub.AddItem(300, "Hand of Justice")
__stub.AddItem(400, "Ironfoe")
'''
PVP = '__stub.AddSet(%d, "%s", { [1] = 100, [11] = 200, [13] = 300 }, { [1] = __stub.PLAYER + 1, [4] = 1, [11] = -1, [13] = __stub.BANK + 40, [19] = 0 })'
WHOLE = '__stub.AddSet(%d, "%s", { [16] = 400 }, { [16] = __stub.BAGS + 5 })'


# =============================================================================
# Missing items: the set's tooltip
# =============================================================================
run, ev = client()
run(ITEMS + PVP % (0, "PvP") + "; " + WHOLE % (1, "Dungeon"))
run("__stub.ShowPane(); __stub.HoverRow('PvP')")
lines = values(ev("__stub.TooltipText()"))
check("the game's own lines come first", lines[:2] == ["PvP", "Items missing"])
check("then what's missing, under a red heading, with its slot",
      lines[2:5] == [" ", "Missing:", "|T1200:0|t %s | Finger" % ev("__stub.Link(200)")]
      and values(ev("GameTooltip.lines[4].color")) == [1, 0.13, 0.13])
check("then what's in the bank, under a gold heading", lines[5:8] == [" ", "In your bank:", "|T1300:0|t %s | Trinket" % ev("__stub.Link(300)")]
      and values(ev("GameTooltip.lines[7].color")) == [1, 0.82, 0])
check("...and nothing else: worn, ignored and empty slots aren't listed", len(lines) == 8)
check("slot names in gray", values(ev("GameTooltip.lines[5].rightColor")) == [0.5, 0.5, 0.5])

run("__stub.HoverRow('Dungeon')")
check("a set with everything to hand: just the game's lines", values(ev("__stub.TooltipText()")) == ["Dungeon"])

# A slot the game says is missing but not what it held.
run('__stub.sets[1].locations[17] = -1; __stub.HoverRow("Dungeon")')
check("a missing item the game doesn't name: Unknown item", "Unknown item | " in values(ev("__stub.TooltipText()"))[-1])
run('__stub.sets[1].locations[17] = nil')

# Item info not here yet: Loading..., then drawn again once it arrives.
run, ev = client()
run(ITEMS + PVP % (0, "PvP") + '; __stub.items["item:200"].cached = false; __stub.items["item:300"].cached = false')
run("__stub.ShowPane(); __stub.HoverRow('PvP')")
lines = values(ev("__stub.TooltipText()"))
check("item info not here yet: Loading... in its place", lines[4] == "Loading... | Finger" and lines[7] == "Loading... | Trinket")
run('__stub.LoadItem("item:200"); __stub.LoadItem("item:300")')
check("...not drawn again until the batch is in", ev("__stub.rebuilds") == 0)
run("__stub.RunTimers()")
lines = values(ev("__stub.TooltipText()"))
check("...then drawn again once, with the items", ev("__stub.rebuilds") == 1
      and lines[4] == "|T1200:0|t %s | Finger" % ev("__stub.Link(200)") and lines[7].startswith("|T1300:0|t"))

# Arriving after the tooltip closed, or moved on to something else.
run('__stub.items["item:200"].cached = false; __stub.HoverRow("PvP"); GameTooltip:Hide(); __stub.LoadItem("item:200"); __stub.RunTimers()')
check("arriving after the tooltip closed: not drawn again", ev("__stub.rebuilds") == 1)
run(WHOLE % (1, "Dungeon") + '; __stub.ShowPane()')
run('__stub.items["item:200"].cached = false; __stub.HoverRow("PvP"); __stub.HoverRow("Dungeon"); __stub.LoadItem("item:200"); __stub.RunTimers()')
check("...or after it moved on to another set: not drawn again", ev("__stub.rebuilds") == 1
      and values(ev("__stub.TooltipText()")) == ["Dungeon"])

# The set on an action button: its tooltip comes from the action.
run, ev = client()
run(ITEMS + PVP % (0, "PvP") + '; __stub.actions[1] = 0; GameTooltip:SetAction(1)')
check("a set on an action button: listed too", "Missing:" in values(ev("__stub.TooltipText()")))
# An id that's another set's (one that's missing something too): its items
# would be wrong here, so nothing is added.
run('__stub.AddSet(1, "Dungeon", { [16] = 400 }, { [16] = -1 }); __stub.actionDataID = function() return 1 end; GameTooltip:SetAction(1)')
check("...but not when the tooltip's id is another set's (the title doesn't match)",
      values(ev("__stub.TooltipText()")) == ["PvP", "Items missing"])
check("no errors from tooltips", ev("#__stub.errors") == 0)

# =============================================================================
# Missing items: chat after equipping
# =============================================================================
run, ev = client()
run(ITEMS + PVP % (0, "PvP") + "; " + WHOLE % (1, "Dungeon"))
run('__stub.Fire("EQUIPMENT_SWAP_FINISHED", true, 0)')
chat = values(ev("__stub.printed"))
check("equipping a set that's missing items: says which, and which are in the bank",
      chat == ["|cffffd100Equipment Manager Plus:|r PvP is missing %s." % ev("__stub.Link(200)"),
               "|cffffd100Equipment Manager Plus:|r PvP needs %s from your bank." % ev("__stub.Link(300)")])
run('__stub.printed = {}; __stub.Fire("EQUIPMENT_SWAP_FINISHED", true, 1)')
check("...nothing for a set that put everything on", len(values(ev("__stub.printed"))) == 0)
run('__stub.Fire("EQUIPMENT_SWAP_FINISHED", false, nil); __stub.Fire("EQUIPMENT_SWAP_FINISHED", true, 9)')
check("...nor for a swap without a set, or a set deleted since", len(values(ev("__stub.printed"))) == 0)
run('__stub.items["item:200"].cached = false; __stub.items["item:300"].cached = false; __stub.Fire("EQUIPMENT_SWAP_FINISHED", true, 0)')
check("item info not here yet: waits rather than saying half", len(values(ev("__stub.printed"))) == 0)
run('__stub.LoadItem("item:200"); __stub.RunTimers()')
check("...still waiting for the rest", len(values(ev("__stub.printed"))) == 0)
run('__stub.LoadItem("item:300"); __stub.RunTimers()')
check("...then says it, once", len(values(ev("__stub.printed"))) == 2 and "PvP is missing" in ev("__stub.printed[1]"))
check("no errors from the chat report", ev("#__stub.errors") == 0)

# =============================================================================
# Set order
# =============================================================================
# The game lists sets tied to a spec first (SortEquipmentSetIDs).
SETS = '''
__stub.AddSet(0, "Tank", {}, {}, 1)
__stub.AddSet(1, "PvP", {}, {})
__stub.AddSet(2, "Dungeon", {}, {})
__stub.AddSet(3, "Fishing", {}, {})
__stub.AddSet(4, "Riding", {}, {})
'''
rows = lambda: values(ev("__stub.Rows()"))
run, ev = client()
run(SETS + "__stub.ShowPane()")
check("no order of your own: the game's", rows() == ["Tank", "PvP", "Dungeon", "Fishing", "Riding"])

# The gear menu.
run('__stub.OpenGearMenu("Dungeon")')
check("a set's gear menu: the game's Edit, then the moves",
      values(ev("__stub.MenuTexts()")) == ["Edit", "-", "Move Up", "Move Down", "Move to Top", "Move to Bottom"])
run('__stub.OpenGearMenu("Tank")')
check("the top set can't move up", values(ev("__stub.MenuTexts()")) == ["Edit", "-", "(Move Up)", "Move Down", "(Move to Top)", "Move to Bottom"])
run('__stub.OpenGearMenu("Riding")')
check("the bottom set can't move down", values(ev("__stub.MenuTexts()")) == ["Edit", "-", "Move Up", "(Move Down)", "Move to Top", "(Move to Bottom)"])
run('MenuUtil.CreateContextMenu(PaperDollFrame.EquipmentManagerPane, function(_, root) root:SetTag("MENU_PAPERDOLL_FRAME") end)')
check("the menu opened with no gear button under the mouse: nothing added", values(ev("__stub.MenuTexts()")) == [])
run('MenuUtil.CreateContextMenu({}, function(_, root) root:SetTag("MENU_PAPERDOLL_FRAME") end)')
check("...nor to a menu with the tag owned by something else", values(ev("__stub.MenuTexts()")) == [])

# Moving.
run('__stub.OpenGearMenu("Fishing"); __stub.MenuItem("Move to Top").fn()')
check("Move to Top: at the top straight away", rows() == ["Fishing", "Tank", "PvP", "Dungeon", "Riding"])
check("...saved for the character, every set as shown", values(ev("EquipmentManagerPlusCharDB.order")) == [3, 0, 1, 2, 4])
run('__stub.OpenGearMenu("Riding"); __stub.MenuItem("Move Up").fn()')
check("Move Up: one place up", rows() == ["Fishing", "Tank", "PvP", "Riding", "Dungeon"])
run('__stub.OpenGearMenu("Fishing"); __stub.MenuItem("Move Down").fn()')
check("Move Down: one place down", rows() == ["Tank", "Fishing", "PvP", "Riding", "Dungeon"])
run('__stub.OpenGearMenu("Tank"); __stub.MenuItem("Move to Bottom").fn()')
check("Move to Bottom: at the bottom; a set tied to a spec goes where you put it", rows() == ["Fishing", "PvP", "Riding", "Dungeon", "Tank"])
check("no errors from moving", ev("#__stub.errors") == 0)

# Kept when the game makes a fresh list (the window reopened, sets changed).
run("__stub.ShowPane()")
check("reopened: still your order", rows() == ["Fishing", "PvP", "Riding", "Dungeon", "Tank"])
run("PaperDollEquipmentManagerPane_Update()")
check("updated without a fresh list (bags changed): still your order", rows() == ["Fishing", "PvP", "Riding", "Dungeon", "Tank"])
inits = ev("__stub.inits")
run("PaperDollEquipmentManagerPane_Update()")
check("...rows drawn once by the game, not again by the addon when nothing moved", ev("__stub.inits") - inits == 5)

# Scrolling reuses rows: they follow the order.
run("__stub.visibleRows = 2; __stub.Scroll(3)")
check("scrolled: the rows further down follow your order too", rows() == ["Riding", "Dungeon"])
run("__stub.visibleRows = 10; __stub.Scroll(1)")

# A new set: at the bottom.
run('__stub.AddSet(5, "Gathering", {}, {}); __stub.SetsChanged()')
check("a new set goes at the bottom", rows() == ["Fishing", "PvP", "Riding", "Dungeon", "Tank", "Gathering"])

# Deleted, and its ID given to the next new set: that one goes to the bottom
# too, not to the deleted set's place.
run('__stub.DeleteSet(1); __stub.SetsChanged()')
check("a deleted set is forgotten", rows() == ["Fishing", "Riding", "Dungeon", "Tank", "Gathering"]
      and values(ev("EquipmentManagerPlusCharDB.order")) == [3, 4, 2, 0])
run('__stub.AddSet(1, "Herbs", {}, {}); __stub.SetsChanged()')
check("...a new set given its ID goes at the bottom, not in its old place",
      rows() == ["Fishing", "Riding", "Dungeon", "Tank", "Gathering", "Herbs"])

# Around login the game can report no sets before loading them.
run, ev = client()
run('EquipmentManagerPlusCharDB = { order = { 3, 0, 1, 2, 4 } }; __stub.Fire("EQUIPMENT_SETS_CHANGED")')
check("no sets reported before this session has seen any: the order is kept", values(ev("EquipmentManagerPlusCharDB.order")) == [3, 0, 1, 2, 4])
run(SETS + '__stub.Fire("EQUIPMENT_SETS_CHANGED"); __stub.ShowPane()')
check("...and applies once they're there", rows() == ["Fishing", "Tank", "PvP", "Dungeon", "Riding"])
run('for id = 0, 4 do __stub.DeleteSet(id) end; __stub.Fire("EQUIPMENT_SETS_CHANGED")')
check("every set deleted after they were seen: the order is emptied", values(ev("EquipmentManagerPlusCharDB.order")) == [])

# Our code failing never breaks the game's list.
run, ev = client()
run(SETS + 'EquipmentManagerPlusCharDB = { order = "broken" }; __stub.ShowPane()')
check("an error in the addon is reported, and the game's list still draws",
      ev("#__stub.errors") == 1 and rows() == ["Tank", "PvP", "Dungeon", "Fishing", "Riding"])

# The game renamed what's hooked (a patch): the addon stands down quietly.
run, ev = client("PaperDollEquipmentManagerPane_InitButton = nil")
check("the game's list code renamed: loads without errors, adds no menu items",
      ev("#__stub.errors") == 0 and run('MenuUtil.CreateContextMenu(PaperDollFrame.EquipmentManagerPane, function(_, root) root:SetTag("MENU_PAPERDOLL_FRAME") end)') is None
      and values(ev("__stub.MenuTexts()")) == [])


# =============================================================================
# The rules (docs/architecture.md). Keep these at the end of the file.
# =============================================================================

# --- Modules -------------------------------------------------------------------
# Every call one file makes into another module is checked against the rules:
# calls go down the layers, across between features only along the allowed
# links, never up; and only to names on the target module's list of public
# APIs, read from the architecture document. A file's module is its folder;
# a folder that's added needs its module here (and in the architecture
# document).
MODULE_FOLDER = {"Core": "Core", "SetOrder": "Set Order", "MissingItems": "Missing Items"}
MODULE_OF = {name: MODULE_FOLDER[name.split("/")[0]] for name in FILES
             if "/" in name and name.split("/")[0] in MODULE_FOLDER}
LAYER = {"Core": 0, "Set Order": 1, "Missing Items": 1}
# Feature to feature (the architecture document's rule 2), as ("From", "To").
ALLOWED_ACROSS = set()
ARCHITECTURE = (ADDON.parent / "docs" / "architecture.md").read_text()


def public_apis():
    """{ module: { "Table.name" or "Table.*" } }, from the document's list."""
    section = ARCHITECTURE.split("## Public APIs", 1)[1].split("\n## ", 1)[0]
    apis = {}
    for module, names in re.findall(r"^- \*\*(.+?)\*\*: (.+)$", section, re.M):
        apis[module] = set(re.findall(r"`([\w.*]+)`", names))
    return apis


def module_tables():
    """{ table: file } for every module table (EquipmentManagerPlus.X = X)."""
    owner = {}
    for name in FILES:
        for table in re.findall(r"^EquipmentManagerPlus\.([A-Z]\w*)\s*=\s*\1\s*$", (ADDON / name).read_text(), re.M):
            owner.setdefault(table, name)
    return owner


def module_calls():
    """{ (from file, to file, "Table.name") }: every use a file makes of another
    file's module table, directly (EquipmentManagerPlus.X.f) or through a local alias."""
    owner = module_tables()
    calls = set()
    for name in FILES:
        code = re.sub(r"--[^\n]*", "", (ADDON / name).read_text())
        uses = re.findall(r"EquipmentManagerPlus\.([A-Z]\w+)[.:](\w+)", code)
        for alias, table in re.findall(r"local\s+(\w+)\s*=\s*EquipmentManagerPlus\.([A-Z]\w+)\b(?![.:])", code):
            uses += [(table, field) for field in re.findall(r"(?<![\w.])" + alias + r"[.:](\w+)", code)]
        for table, field in uses:
            if table in owner and owner[table] != name:
                calls.add((name, owner[table], table + "." + field))
    return calls


def breaks_rules(source, target, used, apis):
    a, b = MODULE_OF[source], MODULE_OF[target]
    if a == b:
        return None
    if LAYER[b] > LAYER[a]:
        return "upward"
    if LAYER[b] == LAYER[a] and (a, b) not in ALLOWED_ACROSS:
        return "across without an allowed link"
    api = apis.get(b, set())
    if used not in api and used.split(".")[0] + ".*" not in api:
        return "not in %s's public API" % b
    return None


unplaced = [name for name in FILES if name not in MODULE_OF]
check("every file is in a module's folder" + (" (not placed: %s)" % ", ".join(unplaced) if unplaced else ""), not unplaced)
apis = public_apis()
check("the architecture document lists every module's public API", set(apis) == set(LAYER))
if not unplaced:
    broken = sorted("%s>%s (%s: %s)" % (source, used, target, why) for source, target, used in module_calls()
                    for why in [breaks_rules(source, target, used, apis)] if why)
    check("no calls that break the module rules" + (" (%s)" % "; ".join(broken) if broken else ""), not broken)
    # Every name on the list is one its module defines.
    owner = module_tables()
    sources = {module: "".join((ADDON / f).read_text() for f in FILES if MODULE_OF[f] == module) for module in LAYER}

    def defines(module, name):
        return re.search(r"(?:function\s+%s\s*\(|^%s\s*=)" % (re.escape(name), re.escape(name)), sources[module], re.M)
    stale = sorted(name for module, names in apis.items() for name in names
                   if name.startswith("EquipmentManagerPlus.") and not (module == "Core" and defines(module, name))
                   or not name.endswith(".*") and not name.startswith("EquipmentManagerPlus.")
                   and not (name.split(".")[0] in owner and MODULE_OF[owner[name.split(".")[0]]] == module
                            and defines(module, name)))
    check("every name on the public API lists is defined by its module" + (" (%s)" % ", ".join(stale) if stale else ""),
          not stale)
    # The addon's own table (EquipmentManagerPlus.X that isn't a module table) is Core's:
    # only Core puts things there, and another module uses only what Core's
    # list names, as EquipmentManagerPlus.X.
    root = {}
    for name in FILES:
        code = re.sub(r"--[^\n]*", "", (ADDON / name).read_text())
        for field in re.findall(r"^function\s+EquipmentManagerPlus\.(\w+)\s*\(", code, re.M) + re.findall(r"^EquipmentManagerPlus\.(\w+)\s*=", code, re.M):
            if field not in owner:
                root.setdefault(field, set()).add(name)
    outside = sorted("%s (%s)" % (field, ", ".join(sorted(files))) for field, files in root.items()
                     if any(MODULE_OF[f] != "Core" for f in files))
    check("only Core puts things on the addon's own table" + (" (%s)" % "; ".join(outside) if outside else ""), not outside)
    unlisted = sorted({"%s>EquipmentManagerPlus.%s" % (name, field) for name in FILES if MODULE_OF[name] != "Core"
                       for field in re.findall(r"EquipmentManagerPlus\.(\w+)", re.sub(r"--[^\n]*", "", (ADDON / name).read_text()))
                       if field in root and "EquipmentManagerPlus." + field not in apis["Core"]})
    check("other modules use only the names Core lists on the addon's own table"
          + (" (%s)" % "; ".join(unlisted) if unlisted else ""), not unlisted)

# --- Globals ---------------------------------------------------------------------
# No global addon table: it's private (ns). Its globals are only what the game
# needs by name: saved variables, the slash command, named frames.
check("the addon defines no global EquipmentManagerPlus", "EquipmentManagerPlus" not in ADDED_GLOBALS)
stray = sorted(g for g in ADDED_GLOBALS if g not in ("EquipmentManagerPlusDB", "EquipmentManagerPlusCharDB")
               and not re.match(r"^SLASH_EQUIPMENTMANAGERPLUS\d$", g) and not re.match(r"^EquipmentManagerPlus\w+(Button|Frame|Panel)$", g))
check("its only globals are saved variables, the slash command and named frames" + (" (%s)" % ", ".join(stray) if stray else ""),
      not stray)

# --- Test-only helpers -------------------------------------------------------------
# They live under Module._test: the addon itself never reaches them, and none
# is left behind that no test uses.
helpers, misuse = set(), []
for name in FILES:
    code = re.sub(r"--[^\n]*", "", (ADDON / name).read_text())
    helpers |= set(re.findall(r"^function\s+(\w+\._test\.\w+)\s*\(", code, re.M))
    rest = re.sub(r"^\w+\._test = \{\}$|^function\s+\w+\._test\.\w+\s*\(", "", code, flags=re.M)
    misuse += ["%s:%d" % (name, rest.count("\n", 0, m.start()) + 1) for m in re.finditer(r"\b_test\b", rest)]
check("the addon never uses its test-only helpers" + (" (%s)" % ", ".join(misuse) if misuse else ""), not misuse)
tests = pathlib.Path(__file__).read_text()
unused = sorted(h for h in helpers if not re.search(r"\b%s\._test\.%s\b" % (re.escape(h.split(".")[0]), h.split(".")[2]), tests))
check("every test-only helper is used by a test" + (" (unused: %s)" % ", ".join(unused) if unused else ""), not unused)

# --- The events bus -------------------------------------------------------------------
run, ev = client()
run('''
    EquipmentManagerPlus.Events.KNOWN.TestHappened = true
    __got = {}
    EquipmentManagerPlus.Events.Listen("TestHappened", function(a, b) table.insert(__got, "a" .. a .. "x" .. b) end)
    EquipmentManagerPlus.Events.Listen("TestHappened", function() error("listener broke") end)
    EquipmentManagerPlus.Events.Listen("TestHappened", function(a, b, extra) table.insert(__got, "b" .. tostring(extra)) end)
    EquipmentManagerPlus.Events.Send("TestHappened", 7, 3, nil)
''')
check("an event reaches every listener, in order, with its arguments, a broken one reported but not stopping the rest",
      list(ev("__got").values()) == ["a7x3", "bnil"] and ev("#__stub.errors") == 1)
misspelt = ev('(function() return select(2, pcall(EquipmentManagerPlus.Events.Send, "TestHapened")) end)()')
check("a misspelt event name is an error, not silence", "unknown event TestHapened" in str(misspelt))
run('''
    __n = 0
    local function count() __n = __n + 1 end
    EquipmentManagerPlus.Events.Listen("TestHappened", count)
    EquipmentManagerPlus.Events.Unlisten("TestHappened", count)
    EquipmentManagerPlus.Events.Send("TestHappened", 1, 1)
''')
check("a listener that stops listening hears nothing more", ev("__n") == 0)
known = set(re.findall(r"^    (\w+) = true,", (ADDON / "Core" / "Events.lua").read_text(), re.M))
documented = set(re.findall(r"^\| `(\w+)` \|", ARCHITECTURE, re.M))
check("the events the bus knows are the ones the architecture document lists", known == documented)
code = "".join(re.sub(r"--[^\n]*", "", (ADDON / name).read_text()) for name in FILES)
silent = sorted(e for e in known if not re.search(r'Send\("%s"' % e, code))
unheard = sorted(e for e in known if not re.search(r'Listen\("%s"' % e, code))
check("every event is sent somewhere and heard somewhere" + (" (never sent: %s; never heard: %s)" % (silent, unheard)
      if silent or unheard else ""), not silent and not unheard)

# --- In-game text ------------------------------------------------------------------------
# Every string in L is used somewhere.
sources = "".join((ADDON / name).read_text() for name in FILES)
keys = re.findall(r"^    ([A-Z][A-Z0-9_]+) = ", (ADDON / "Core" / "Core.lua").read_text(), re.M)
unused = [k for k in keys if not re.search(r"L\.%s\b" % k, sources)]
check("every string in L is used" + (" (unused: %s)" % ", ".join(unused) if unused else ""), not unused)


print()
failed = [label for label, ok in results if not ok]
print("%d passed, %d failed" % (len(results) - len(failed), len(failed)))
sys.exit(1 if failed else 0)
