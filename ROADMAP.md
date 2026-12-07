# Roadmap

## Upstream row detail from a terminal label

Open. Ask Herdr for a row detail from a terminal label (for example `herdr.detail`), so the
shipped agents list shows the context value and no mod is needed. Not in our control. Until then,
`mods/agents-context` is a clone that `scripts/rebuild.sh` keeps in step (see the closed item
below).

## Close the drift of `agents-context` from the shipped agents list

Recorded 2026-12-07. Closed 2026-12-07.

**Problem.** `mods/agents-context` was a clone of the shipped `agents` mod from Herdr app 0.1.13.
Clones are never updated ("Clones are yours and never updated", `~/.config/herdr-app/AGENTS.md`).
By herdr-app 0.1.20 the shipped `agents` mod had changes the clone lacked, and the shipped `main`
layout drew its sidebar with `sheet-side`, whose list is `sheet-side/agents.js`. `RECIPE.md`
rebuilt the clone by hand after each Herdr update.

**Why then.** The captain ledger (skills repo, `captain/ROADMAP.md`, "Ledger only in the chat")
adds `model · thinking`, a tint, and closed crewmates to the crewmate rows of this list. That
change waits for this item, so it is written once, on the base this item picked.

**Options, cheapest first.**

1. **Wrap instead of clone.** An own mod imports the shipped list and changes only the row.
   Ruled out: probed 2026-12-07 on 0.1.20, a mod import outside the mod's own folder fails
   ("resolves outside the application directory"), also through a symlink.
2. **Patch and script.** Chosen, as a three-way merge instead of a stored patch.
3. **Upstream extension point.** Kept open as its own item above.

**Result.** The base is `sheet-side` 0.1.20, the list the shipped `main` layout shows. The
`CONTEXT` changes are in `mods/agents-context/agents.js`; `upstream/sheet-side/` is the pristine
clone and the merge base. After a Herdr update, `scripts/rebuild.sh` clones the shipped
`sheet-side`, merges each file, runs `herdr-app check`, and regenerates the `main-context`
layout. On a conflict or a failed check it changes nothing and exits 1.
