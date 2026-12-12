# herdr-agent-context

A Herdr app mod. Each row in the agents list shows the context size of that agent's
Claude Code session, also for nested `hc` crewmates. Under a captain that labels its terminal
`crew.ledger=<file>`, each crewmate row also shows its model and thinking level, and closed
crewmates stay as muted rows. See [RECIPE.md](RECIPE.md) for the full description, and
[preview.png](preview.png).

## Install

1. Clone the repo, and run the next commands from its root:

   ```sh
   git clone https://github.com/AgkTF/herdr-agent-context ~/projects/herdr-agent-context
   cd ~/projects/herdr-agent-context
   ```

   The mod is built for the Herdr version in `mods/agents-context/mod.json` (`cloned_from`).
   If `herdr-app --version` is newer, step 3 merges that version's `sheet-side` changes into
   the mod.

2. Link the mod into Herdr:

   ```sh
   ln -s "$PWD/mods/agents-context" ~/.config/herdr-app/mods/agents-context
   herdr-app check ~/.config/herdr-app/mods/agents-context
   ```

   Herdr loads a symlinked mod folder. Herdr writes `gpui-kit.d.ts` and `jsconfig.json` into
   the folder. Git ignores them.

3. With the Herdr app running, build the mod for your Herdr version and write the layout:

   ```sh
   scripts/rebuild.sh
   herdr-app do layout.switch '{"name":"main-context"}'
   ```

   The script needs `git` and `jq`. It writes `~/.config/herdr-app/layouts/main-context.json`:
   the shipped `main` layout, with its `agents` block drawn by `agents-context`. If it prints
   `updated to <version>`, it changed files under `mods/` and `upstream/`: commit them.

4. Paste `statusline/context-label.sh` into your Claude Code status-line script, after
   `input=$(cat)`. It needs `jq` and `hc`. It sets two labels on the terminal: `usage.ctx`, the
   context value, and `usage.session`, the conversation ID that the captain ledger matches. If
   you have no status-line script, make one that starts with `input=$(cat)`, and add it to
   `~/.claude/settings.json`:

   ```json
   { "statusLine": { "type": "command", "command": "bash ~/.claude/statusline-command.sh" } }
   ```

   The captain ledger's session key is `<process ID>/<conversation ID>`. Limits: the ledger
   hides an earlier conversation's rows after `/clear` only with this block in your status-line
   script, and only in Claude Code. Pi and Codex leave the second part empty (or an old value
   that does not change), so `/clear` there keeps the rows. `claude --resume` starts a new
   process, so the resumed session's rows show only after the captain takes the ledger over.

## After a Herdr update

Clones never update. Run `scripts/rebuild.sh` (Herdr running, no uncommitted changes in
`mods/agents-context` or `upstream/sheet-side`). It clones the shipped `sheet-side` mod, merges
its changes into `mods/agents-context` (`upstream/sheet-side` is the merge base), runs
`herdr-app check`, and regenerates the `main-context` layout. The old layout stays next to it as
`main-context.json.bak-<time>`; manual edits to the layout live only there.

- `updated to <version>` or `up to date`: done. Commit the changed files.
- Exit 1: the script names each conflicting file, or prints the failed check, and changes
  nothing. Apply the `CONTEXT` and `LEDGER` changes by hand as [RECIPE.md](RECIPE.md) describes, then run
  the script again.

## Remove

Switch to another layout (`ctrl-shift-l`). Delete the symlink, the layout file, and the status-line
block. Live terminals keep their last labels. To remove them: `hc label <terminal> usage.ctx=`
and `hc label <terminal> usage.session=`.

## License

Apache License 2.0, see [LICENSE](LICENSE). `mods/agents-context/agents.js` is changed from the
`sheet-side` mod that ships with the Herdr app (the version in `mods/agents-context/mod.json`,
`cloned_from`). The changes are marked `CONTEXT` or `LEDGER`.
`upstream/sheet-side/` is that mod as `mod.clone` copies it, unchanged otherwise.
