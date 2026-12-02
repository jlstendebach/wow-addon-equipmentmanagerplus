# Equipment Manager Plus

A World of Warcraft: Forever addon (Interface 16001, a modern client with the
retail APIs: `C_EquipmentSet`, `TooltipDataProcessor`, `Menu`) that makes the
game's own Equipment Manager better: a set's tooltip lists the items it can't
put on, and each set's gear menu can move it up and down the list. It has no
window of its own. `README.md` describes every feature and file; read it
before changing anything. `docs/decisions.md` says why things are the way
they are, including ideas tried and dropped: read it before changing a
feature, so a rejected idea isn't tried again by accident.
`docs/architecture.md` sets out the modules, what each owns, how they may
call each other, and the game's code we rely on: read it before adding a
file or making one part of the addon use another, and keep it up to date.

This addon is built the way all of Josh's addons are: read
`C:\Users\Josh\Dropbox\Projects\personal\wow-addon-development\playbook.md`
(and its `forever-notes.md` and `ui-principles.md`) before starting work.
Missing tooling or tests come from its `template/` (run `new-addon.py` into
a scratch folder with this addon's names and copy what's missing). Vendor
Profit (`wow-addon-vendorprofit`) is the worked example: look at it for a
full-size version, but don't copy its features or edit its files. When you
learn something about the game, or a better way to work, say so, so Josh
can add it to `wow-addon-development`.

## Rules

- **No dependencies.** The addon needs no other addon.
- **Improve the game's Equipment Manager, don't replace it.** Sets stay the
  game's: the addon never creates, saves, renames or deletes one. Its
  features go into the game's own list, tooltips and menus, and look like
  them.
- **Hook, never replace.** The game's functions are hooked after they run
  (`hooksecurefunc`), its menus extended with `Menu.ModifyMenu` and its
  tooltips with `TooltipDataProcessor`. Every hook goes through
  `EquipmentManagerPlus.Safe`, so an error of ours never breaks the
  character window. Write as little of the game's data as possible, and say
  in the file why it's safe (see `SetOrder/OrderMenu.lua` on taint).
- **Know the game's code.** Forever's own interface code is on GitHub
  (github.com/Gethe/wow-ui-source, branch `forever`; Forever's files are
  under `Camelot\`). Read it before relying on how the game does something,
  and list what we rely on in `docs/architecture.md`.
- **One folder.** Everything the addon needs lives in
  `EquipmentManagerPlus/`; everything else (tests, README, workflows) is for
  development.
- **Text** shown in game goes in the `L` table in `Core/Core.lua`; every
  string there must be used, and nothing unused left behind.
- **Other addons are references, not sources.** When unsure how a Forever API
  behaves, read how an established addon does it and say what you found.
  Don't copy their code.

## How we work

- **Pick a side.** When there are options, recommend one and say why, briefly;
  the developer may still choose differently. Push back when a request has a
  problem.
- **Just do clear, cheap work.** Ask first only when a change is big or costly
  to redo, or the request is ambiguous; then explain the plan in a few lines
  and ask once.
- **Be honest about what's untested.** The tests use a stub, not the game. Say
  which parts depend on game behavior you couldn't check, and what to look
  for in game. Never claim something works in game unless it was seen there.
- **Explain causes.** For a bug, say what actually went wrong before the fix.
- **Keep the look consistent.** Follow `ui-principles.md`: what the addon
  adds matches the game's own Equipment Manager (its menus, its tooltip
  colors, its wording).
- **Comments say why.** Each file starts with what it's for; comments explain
  reasons and game quirks, not what the code obviously does.
- **Short replies.** End with what changed (a few bullets at most), what to
  check in game, the new version and the test count, then the commands. No
  recap of the steps taken.

## Every change

1. **Run the tests**, and add tests for what changed:
   ```
   pip install lupa
   python tests/test.py
   ```
   They load the addon into a stubbed client (`tests/wowstub.lua`), shaped
   like the game's own code; extend the stub when the addon uses something
   new, following the game's real code. For a bug, write the failing test
   first. Check a test catches its change: take the change out and see it
   fail.
2. **Never set the version.** `EquipmentManagerPlus.toc` says
   `## Version: @project-version@`, and stays that way: the release works the
   version out from the commit messages (see Releases). The PR check fails if
   the line changes.
3. **Update the README** wherever the change shows, and `docs/decisions.md`
   with why.
4. If files were added or removed in `EquipmentManagerPlus/`, say to restart
   WoW rather than `/reload` (the game only reads the file list at startup).
5. **Suggest the commands** (see below). Don't commit, push or merge yourself;
   the developer runs them.

## Releases come from commit messages

Merging into `main` releases the addon if anything in `EquipmentManagerPlus/`
changed since the last release (`.github/workflows/release.yml`). The version
is worked out from the commits that changed the addon since then
(`scripts/next-version.sh`), the biggest wins:

| Commit | Release | Example |
|---|---|---|
| `feat!: ...`, or `BREAKING CHANGE` in the body | major | 1.2.0 -> 2.0.0 |
| `feat: ...` | minor | 1.2.0 -> 1.3.0 |
| anything else that changed the addon | patch | 1.2.0 -> 1.2.1 |
| changes outside `EquipmentManagerPlus/` only | none | |

So **the commit message decides the release**; choose the type with care:

- `feat`: something new a player can see or do. Not a tweak to wording or
  layout of something that exists (that's `fix` or `refactor`).
- `fix`: something that didn't work, or worked wrong, now does.
- `perf`: faster, same behavior. `refactor`: restructured, same behavior.
- `docs`, `test`, `ci`, `chore`: no player-facing change. Even these release
  a patch if they touch `EquipmentManagerPlus/`, so an addon change always
  ships.
- `!` after the type (`feat!:`) only for changes that break saved data or
  how players use the addon.

One commit per change: don't mix a feature and an unrelated fix in one
commit, so each gets its own type and its own line in the release notes. The
release notes are the commit messages, so write them for players to read.

The PR check (`.github/workflows/test.yml`) runs the tests, fails any commit
that isn't a Conventional Commit, and notes what merging would release.

Deploying locally (`deploy.bat`) stamps the version from git
(`scripts/stamp-version.ps1`): `1.2.0` on a release, `1.2.0-3` three
commits past it. After a merge, `update.bat` brings the branch up to date
with `main`, fetches the tags and deploys.

## Branches and pull requests

`main` is protected: changes reach it only through a pull request, and the
**Tests and commits** check must pass.

- A long-lived personal branch (`josh-dev`), merged with a merge commit so
  its commits (and their types) reach `main`; or one branch per change,
  squash-merged, named after its commit (`feat/set-order`).
- **Squash-merged** branches: the squash commit's message is the pull
  request's title, and the release reads that format too
  (`Feat - Set Order - ...` counts as a `feat`), so the title's type must
  match the branch's biggest change.

## The commands

End every reply that changes files with one copyable code block, one command
per line (no `&&`, which fails in Windows PowerShell 5.1). On `main`, start a
branch first; on the change's own branch (or a personal branch), leave that
line out:

```
git add -A
git commit -m "feat: move sets up and down the list"
git push
.\deploy.bat
```

End with `.\deploy.bat` only when something in `EquipmentManagerPlus/`
changed, so the change can be tried in game; leave it out for docs, tests,
scripts and workflows. After a merge, suggest `.\update.bat` instead of
separate pull, fetch and deploy commands.

The commit message is a short [Conventional Commit](https://www.conventionalcommits.org/):
`type: what changed`, lowercase, under about 50 characters, no period, no
body (except `BREAKING CHANGE: ...` for a major release). Its type decides the
release (see above), so get it right. If a reply makes unrelated changes,
suggest a commit for each (`git add` the files of one, commit, then the next).

Don't write a pull request with every change: a branch often collects
several changes before it's merged. Give the pull request's title and summary
only when the developer asks for them, or makes clear they're ready to open a
pull request or merge. Then cover everything on the branch since `main`
(`git log origin/main..HEAD`), each in its own copyable code block:

- **Title:** `<Type> - <Scope> - <Short description>`, short, for example
  `Feat - Set Order - Move sets up and down`. The type is the biggest
  change's, capitalized (`Feat`, `Fix`, `Perf`, `Refactor`, `Test`, `Docs`,
  `CI`, `Chore`); the scope is the part of the addon (`Set Order`,
  `Missing Items`, `Workflow`, ...).
- **Summary:** a line on what it's for, a few bullets of what changed, and
  what merging releases (a minor or patch release, or none).

A `CLAUDE.local.md` (not in git) may add personal steps; follow it too.
