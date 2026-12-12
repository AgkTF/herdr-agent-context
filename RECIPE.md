# Agents context

The Herdr agents list, with one more value on each agent row: the context size of that agent's
session. Nested `hc` crewmates show it too. Normally the value is a dim token number at the row
end, for example `82K`. Near the end of the context window, the number moves into a small
red-tinted badge. Rows do not get taller. A row without data shows nothing.

![Agents context](preview.png)

## What you see

The agents list of the shipped `main` layout: the `agents` part of the `sheet-side` mod (left
sidebar, under Spaces). Each agent row and each nested crewmate row has one more element,
directly before the status mark (spinner, ring, dot, or "Needs you"):

- **Normal:** the token count as text. Size 10.5px, color `theme().dim`. Format: `950` below 1000,
  `82K` (rounded thousands) from 1000, `1.2M` (one decimal) from 999,500 (so never `1000K`).
- **Warning:** from `WINDOW_MARGIN = 0.8` of the window (800K on a 1M window). The same number in
  a badge: 15px high, 4px side padding, radius 4, background `theme().blocked + "26"`, text 10px
  semibold in `theme().blocked`.
- **No data:** no element. This applies to a terminal that never ran Claude Code with the writer
  (a plain shell, Pi, Codex). A terminal that ran Claude Code earlier keeps its last value: see
  Watch out.

In a crewmate row, the value has a 6px right margin before the status mark. In an agent row, the
row's own spacing applies.

When the sidebar is folded to a rail (44 px; 76 px on macOS), each agent cell shows the token
count in place of its app icon. It is plain text: 9.5px, right-aligned, `theme().dim`. From
`WINDOW_MARGIN`, the text is `theme().blocked`, with no badge. The tooltip is the same as on the
expanded row. A cell without data keeps its app icon (or its number, for a program without an
icon). To fit wide values such as `950K`, the cell is 42px wide (was 36px) with a 1px gap (was
3px). The status mark stays.

## How it behaves

- Hover over the value: a tooltip `Context 82K / 1.0M (8%)`. On the badge, the tooltip also has
  ` · near compaction (from 800K)`.
- The value changes when the session's status line runs again. It does not change on its own
  timer.
- Agent status (working, blocked, done, idle), clicks, pins, sorting, folding, and the age text
  stay exactly as in the shipped `sheet-side` list. The value does not react to clicks.
- The window size comes from the label, per session. Do not use a fixed table: Haiku reports a
  1M window on some setups.

## Built from

- **Mod:** a `mod.clone` of the shipped `sheet-side` mod, named `agents-context`. The Herdr
  version it is built from is `cloned_from.version` in `mods/agents-context/mod.json`; the clone
  writes it, and `scripts/rebuild.sh` keeps it current. The shipped `main` layout draws
  its whole sidebar with `sheet-side` (parts `top`, `spaces`, `agents`, `foot`); this mod draws
  only the `agents` part. `upstream/sheet-side/` holds the same clone without changes: the merge
  base for `scripts/rebuild.sh`. `diff -r upstream/sheet-side mods/agents-context` shows all
  changes. The context changes are all in `agents.js` and marked `CONTEXT`; the ledger changes
  are in `ledger.js` and in hooks marked `LEDGER` (see Captain ledger). At the top of `agents.js`, a
  two-line notice says that the file is changed from the shipped mod under the Apache License
  2.0, and that the changes are marked `CONTEXT` or `LEDGER`. Apache 2.0 requires this notice.
  Keep it; the script updates the version on its first line. The added code, in `agents.js`:
  - module level: `WINDOW_MARGIN`, `ctxOf(k)` (parses the label `usage.ctx` =
    `<used>/<size>` from a `terminals()` record; null when absent, malformed, or size 0),
    `hot(c)` (from `WINDOW_MARGIN`), `short(n)`, `tip(c)` (adds the near-compaction part when
    `hot`);
  - `AgentList.usage(t, k, kind)`: takes a `terminals()` record and returns the badge, the dim
    text, the rail text, or null. `kind` is `"ag"`, `"sub"` or `"rail"` and goes into the element
    id `ctx-<kind>-<address>`;
  - `rows`: `this.termOf`, a map from address to `terminals()` record, built from `all`. Agent
    rows come from `agents()`, which has no labels, so the agent row and the rail cell look up
    `this.termOf.get(a.address)`;
  - `row`: adds `.children([this.usage(t, this.termOf.get(a.address), "ag")].filter(Boolean))`
    before `mark(...)`;
  - `subRow`: adds `.children([this.usage(t, k, "sub")].filter(Boolean).map(u => div().mr(6).child(u)))`
    before `mark(...)`;
  - `rows`, rail branch: the cell is `w(42)` (was 36) and `gap(1)` (was 3), and its lead is
    `this.usage(t, this.termOf.get(a.address), "rail") ?? appIcon(...) ?? <number>`.
- **Layout:** `main-context`, written by `scripts/rebuild.sh`: the shipped `main.json` with
  `cloned_from: {name: "main", version: <Herdr version>}`, and its `agents` block's
  `content.mod` set to `agents-context`. The block keeps `props: {part: "agents"}`.
- **Writer:** `statusline/context-label.sh`, pasted into the Claude Code status-line script. It
  reads `.context_window.total_input_tokens` and `.context_window.context_window_size` from the
  status-line JSON. When `HC_TERMINAL_ID` is set, it runs
  `hc label "$HC_TERMINAL_ID" usage.ctx=<used>/<size>` in the background. It keeps the last value
  in `$XDG_RUNTIME_DIR/herdr-agent-context.<terminal>` (`/tmp/...` when `XDG_RUNTIME_DIR` is
  unset) and writes the label only when the value changes. It writes the cache file only after
  `hc label` succeeds, so a failed label is retried at the next render. In the same way it runs
  `hc label "$HC_TERMINAL_ID" usage.session=<session id>` from `.session_id`, with its own cache
  file `herdr-agent-context.<terminal>.session`. The captain ledger uses that label as the session
  key (see Captain ledger).
- **Programs:** the writer runs `jq` and `hc`. The mod runs no programs and does not reach the
  network. It reads one kind of file: the captain ledger files that `crew.ledger` labels name
  (`readTextFile`), and it watches their folders (`watchFolder`). It writes no files.

## Captain ledger

The captain skill keeps a ledger of its crewmates in a JSON file. The captain labels its own
terminal `crew.ledger=<absolute path>`. The file format (version 1) and the reading rules are a
contract with the captain skill: `<git common dir>/captain/ledger-<branch>.json`, with `version`,
`captain`, `session`, `branch` and `rows[]` (`id`, `name`, `address`, `status`, `model`,
`thinking`, `reason`, `ctx`, and more that the mod ignores). Status words: `working`, `blocked`,
`done`, `to review`, `failed`, `closed`.

`session` is the captain's session key, a string `<process ID>/<conversation ID>` (`null` in the
TUI).
The captain reads it from its terminal record:
`hc get "$HC_TERMINAL_ID" --json | jq -r '"\(.foreground.pid)/\(.labels["usage.session"] // "")"'`.
The mod computes the same key from the `terminals()` record (`keyOf`): `foreground.pid`, a
slash, and the label `usage.session` (the conversation ID, set by the status line block; empty
when absent or not a string). A pid that is not a number gives no key. Both parts are needed:
`/clear` in Claude Code keeps the process ID but changes the conversation ID, and the label
stays on the terminal after Claude Code exits, while the next agent gets a new process ID.

What the list shows, for each terminal with a `crew.ledger` label whose file names it as `captain`
and whose `session` equals the terminal's current session key (the captain):

- **Live crewmate:** a direct live child of the captain whose address a ledger row names (the
  last row with that address that is not `closed`). After the name, dim, 11px: the first word of
  `model` and the thinking level, `Opus · high`. The name truncates first; the model text is at
  most 110px. A soft tint, the theme colour + alpha `14`, no border: `theme().blocked` for status
  `blocked`, or when the terminal's own live status is `blocked`, whatever the file says;
  `theme().done` for `to review`. Tooltip: `<id> · <status>`, then `<model> · <thinking>: <reason>`.
  The context value and the status mark stay as they are. A child that no row names is unchanged.
- **Closed tail:** after the captain's live crewmates, the ledger rows with status `closed`, or
  whose address is not a live child of the captain, in file order. One muted row each (opacity
  0.65): the captain's program icon, `name`, `Opus · high`, the `ctx` value formatted like the
  context value (`226K`, tooltip `Context at end ...`), and a check mark. Same tooltip as a live
  row. The tree line runs on from the live crewmates to the tail.
- A captain can itself be a crewmate: its rows and tail show at its depth in the tree.
- **No label:** the list is exactly the one without the ledger.

How it reads the file:

- `ledger.js`, class `Ledger`. Each render, `sync(terminals())` maps each live terminal with an
  absolute `crew.ledger` path to that path, and records its session key. A 1 s timer
  (`scan`) starts one reader per new path and stops readers for paths no label names any more.
- A reader watches the file's folder with `watchFolder`, starts each watch before it reads, and
  reads again only when a batch names the file or the folder, or is empty (watch released). A
  folder it cannot watch is polled by the 1 s timer instead. A change shows within about 1 s.
- `readTextFile`, then `JSON.parse`. A failed read or invalid JSON keeps the last good rows. A
  missing file shows no ledger rows: the `work-item` cleanup deletes the file once the merge is
  proven, and the label can stay. A JSON object whose `version` is not 1 (also `{}`) shows no
  ledger rows. Unknown fields are ignored.
- A terminal shows ledger rows only when the file's `captain` equals that terminal's address and
  the file's `session` equals that terminal's current session key. Otherwise it shows none. A
  `crew.ledger` label can stay behind: on the old captain after a takeover, and on a terminal
  where a new session starts after the captain's ended, also after `/clear`. A file whose
  `session` is not a non-empty string (missing, `null`, a number), or a terminal without a key,
  shows no rows.
- During `herdr-app check` (`persist` false) it starts no timer and reads nothing.

The hooks in `agents.js`, each marked `LEDGER`:

- the import of `Ledger` from `./ledger.js`;
- the constructor: `this.ledger = new Ledger(cx, persist, { ctxOf, short, appIcon })`;
- `rows`: `this.ledger.sync(all)` after `this.termOf`;
- `subRow`: `const L = this.ledger.live(t, k, status)`; `.when(Boolean(L), el => L.paint(el))`
  before the selected background (the selected background wins); the name element is passed
  through `L.name` (or gets `flex_1()` as before);
- the helper rows in `rows`: `this.ledger.weave(t, a.address, kids, program, k => this.subRow(...))`
  in place of `kids.map(...)`. It draws the same rows, with each captain's tail after its own
  crewmates. With the helpers folded the tail is hidden too, unless the agent has no live helpers.

When you rebuild by hand, apply the `LEDGER` hooks with the `CONTEXT` changes. `ledger.js` is the
mod's own file, so `scripts/rebuild.sh` copies it unchanged.

## Watch out

- `agents()` lists only agents that have a pane. `hc run` crewmates have no pane. The shipped list
  nests them through `tree()` over `terminals()`, so `subRow` already gets the terminal record.
  Do not build crewmate rows from `agents()`.
- `mod.clone` renames self-opening `openOverlay` mod names (the machines and space menus in
  `main.js` and `spaces.js`) to the new name. The script clones as `agents-context-next`, because
  `mod.clone` refuses an existing destination and `agents-context` is the repo symlink. It then
  renames that string to `agents-context` and deletes the temporary clone. The sort menu opens
  the shipped `agents` mod and stays so.
- A mod cannot import from another mod's folder, also not through a symlink ("resolves outside
  the application directory", probed on 0.1.20). So the mod is a full clone, not a wrapper.
- `0.8` is a chosen margin, not a measured fact. Per the Claude Code docs (model-config and
  env-vars pages, read 2026-11-07): Claude Code compacts at the window limit by default (about
  967K on 1M models), and `CLAUDE_CODE_AUTO_COMPACT_WINDOW` and
  `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` change that. The status-line JSON has no compaction field.
  Check these again before you change the margin.
- The label stays on the terminal after Claude Code exits. The mod does not know which program
  wrote it. So a terminal that ran Claude Code earlier shows the old value on a later Pi or
  Codex agent, and on a new Claude Code session before its first refresh.
  `hc label <terminal> usage.ctx=` removes the label. `usage.session` stays too, but the ledger
  key also holds the process ID, so an ended session's rows do not show. Pi and Codex do not
  change the label, so `/clear` there keeps the rows. `claude --resume` starts a new process, so
  its earlier rows show only after a takeover. `hc label <terminal> usage.session=` removes it.
- After `/clear`, `usage.session` changes only at the next status line render. Until then the
  key still matches, so the earlier conversation's rows can show for that moment.
- `.child()` does not accept `null`, so add the optional value with `.children([...].filter(Boolean))`
  (or `.when`). The value needs `.id()`, because the tooltip needs an id.
- A pinned crewmate that has its own pane shows as a top row and as a nested row. (An unpinned
  one shows only nested; the rail shows top rows only.) The `kind` part of the id keeps the two
  ids apart.
- A label change shows on the next render. A `herdr-app shot` directly after `hc label` can show
  the old value. A mod save reloads the mod and resets its in-memory state.
- Clones never update. After a Herdr update, run `scripts/rebuild.sh`. When it reports a
  conflict, rebuild by hand:
  1. `herdr-app do mod.clone '{"name":"sheet-side","as":"agents-context-next"}'`.
  2. Copy its files, except `gpui-kit.d.ts` and `jsconfig.json`, into `upstream/sheet-side/` and
     `mods/agents-context/`. In both, change `agents-context-next` to `agents-context`.
  3. Delete `~/.config/herdr-app/mods/agents-context-next`.
  4. Apply the `CONTEXT` changes above and the `LEDGER` hooks (see Captain ledger), and set the
     version in the notice on line 1 of `agents.js`. `ledger.js` stays as it is. Commit.
  5. Run the script again. It prints `up to date` and writes the layout.
- The script regenerates `main-context.json` from the shipped `main.json`. Manual edits to it
  survive only in the `main-context.json.bak-<time>` backup.
- Remote machines (`vps/t7` addresses) are not tested.

## Done when

- `herdr-app check <path to mods/agents-context>` passes.
- With layout `main-context`, a Claude Code agent row shows a dim token number after its first
  status-line refresh. The number matches `hc get <terminal>` → `labels["usage.ctx"]`.
- A crewmate from `hc run --bg --label crew.captain=<captain> -- claude --model haiku -- 'Reply OK only.'`
  shows its own dim number in its nested row.
- `hc label <crewmate> usage.ctx=850000/1000000` (a fake value) turns that row's value into the
  red badge `850K`. Its tooltip ends with `near compaction (from 800K)`.
- No row is taller than in the shipped `sheet-side` list, in a light theme (`paper`) and in a dark
  theme (`graphite`).
- A terminal without the label (a plain shell, Pi, Codex that never ran Claude Code) shows no
  value.
- Fold the sidebar to the rail (44px). A Claude Code agent cell shows its token number in place
  of its app icon, not clipped (`950K` fits). The fake `850000/1000000` label shows `850K` in
  red text, with no badge. A cell without the label shows its app icon.
- `scripts/rebuild.sh` on the Herdr version in `cloned_from` prints `up to date` and leaves
  `git status` clean. `scripts/test-rebuild.sh` (Herdr running) prints `all passed`: it runs the
  up-to-date, conflict and update paths on throwaway clones.
