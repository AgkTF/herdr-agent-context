# Roadmap

## Close the drift of `agents-context` from the shipped agents list

Recorded 2026-12-07.

**Problem.** `mods/agents-context` is a clone of the shipped `agents` mod from Herdr app 0.1.13.
Clones are never updated ("Clones are yours and never updated", `~/.config/herdr-app/AGENTS.md`).
By herdr-app 0.1.20 the shipped `agents` mod has changes the clone lacks: a click on a kept
sub-agent focuses its pane, no duplicate row for it, sturdier title cleaning and storage parsing.
The shipped `main` layout now draws its sidebar with `sheet-side`, whose list is
`sheet-side/agents.js`, while the `main-context` layout keeps the 0.1.13 structure. Today
`RECIPE.md` rebuilds the clone by hand after each Herdr update.

**Why now.** The captain ledger (skills repo, `captain/ROADMAP.md`, "Ledger only in the chat")
adds `model · thinking`, a tint, and closed crewmates to the crewmate rows of this list. That
change waits for this item, so it is written once, on the base this item picks.

**Options, cheapest first.**

1. **Wrap instead of clone.** An own mod imports the shipped list (`../agents/main.js` or
   `../sheet-side/agents.js`) and changes only the row. Updates then arrive with nothing to redo.
   Unknown: whether a mod may import from another mod's folder. Shipped mods import only their
   own files (`./spaces.js`). Test this first.
2. **Patch and script.** Keep the changes as a patch. After each Herdr update, a script clones the
   current shipped mod and applies the patch, and stops loudly when the patch no longer applies.
   This automates `RECIPE.md`.
3. **Upstream extension point.** Ask Herdr for a row detail from a terminal label (for example
   `herdr.detail`), so no mod is needed. Not in our control; can run in parallel.

Also decide the base: the `agents` mod or `sheet-side`, which the shipped `main` layout now uses.

**Done when.** The context number works on the current shipped list, and a Herdr update needs
no manual rebuild, or only a scripted one that fails loudly.
