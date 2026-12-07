#!/usr/bin/env bash
# Tests scripts/rebuild.sh on throwaway clones of this repo's HEAD and copies of the layouts
# folder. It never writes the repo or the real layouts. Needs the Herdr app running, like the
# script itself, and the Herdr version in mods/agents-context/mod.json.
#
#   1. up to date: exit 0, "up to date", clean clone, layout differs from main.json only in
#      cloned_from and the agents block's mod;
#   2. conflict: a committed edit in upstream/sheet-side/agents.js on a line the port changes,
#      exit 1, the file named, clone files and layouts unchanged;
#   3. update with no Herdr-written files: an older base, and a check that leaves no
#      gpui-kit.d.ts or jsconfig.json behind; exit 0, "updated to", result equals HEAD.
#
# AGENTS_CONTEXT_LAYOUTS: the layouts folder to copy (default ~/.config/herdr-app/layouts).
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
layouts=${AGENTS_CONTEXT_LAYOUTS:-$HOME/.config/herdr-app/layouts}
work=$(mktemp -d "${TMPDIR:-/tmp}/agents-context-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
head=$(git -C "$root" rev-parse HEAD)
fails=0

pass() { printf 'ok   %s\n' "$*"; }
fail() { printf 'FAIL %s\n' "$*"; fails=$((fails + 1)); }
# setup <name>: a clone of HEAD at $work/<name> and a layouts copy at $work/<name>-layouts.
setup() {
  git clone -q "$root" "$work/$1" && git -C "$work/$1" checkout -q "$head" \
    && cp -R "$layouts" "$work/$1-layouts"
}
commit() { git -C "$1" -c user.name=test -c user.email=test@example.invalid commit -qam "$2"; }
snapshot() { (cd "$1" && find . -path ./.git -prune -o -type f -print | sort | xargs cksum); }
run() { (cd "$work/$1" && TMPDIR=$work AGENTS_CONTEXT_LAYOUTS=$work/$1-layouts "${@:2}" scripts/rebuild.sh); }

# 1. Up to date.
setup uptodate
out=$(run uptodate env 2>&1); rc=$?
[ "$rc" = 0 ] && grep -qx "up to date" <<< "$out" && pass "up to date: exit 0" || fail "up to date: exit $rc: $out"
[ -z "$(git -C "$work/uptodate" status --porcelain)" ] && pass "up to date: clone clean" || fail "up to date: clone dirty"
d=$(diff <(jq -S 'del(.cloned_from)' "$work/uptodate-layouts/main.json") \
  <(jq -S 'del(.cloned_from) | (.. | objects | select(.id == "agents") | .content.mod) = "sheet-side"' \
    "$work/uptodate-layouts/main-context.json"))
[ -z "$d" ] && pass "up to date: layout = main.json + cloned_from + agents mod" || fail "up to date: layout differs: $d"

# 2. Conflict.
setup conflict
sed 's/w(36).h(26).px(1).gap(3)/w(38).h(26).px(1).gap(3)/' "$work/conflict/upstream/sheet-side/agents.js" > "$work/edit" \
  && mv "$work/edit" "$work/conflict/upstream/sheet-side/agents.js" && commit "$work/conflict" "test: conflicting upstream edit"
before=$(snapshot "$work/conflict"; snapshot "$work/conflict-layouts")
out=$(run conflict env 2>&1); rc=$?
[ "$rc" = 1 ] && grep -q "agents.js: 1 conflict" <<< "$out" && pass "conflict: exit 1, agents.js named" || fail "conflict: exit $rc: $out"
[ "$before" = "$(snapshot "$work/conflict"; snapshot "$work/conflict-layouts")" ] \
  && pass "conflict: files and layouts unchanged" || fail "conflict: something changed"

# 3. Update, and the check leaves no Herdr-written files in the merged copy.
setup nogen
for d in upstream/sheet-side mods/agents-context; do
  f=$work/nogen/$d/agents.js
  sed 's/idle: 1 };/idle: 0 };/' "$f" > "$work/edit" && mv "$work/edit" "$f"
  f=$work/nogen/$d/mod.json
  jq '.cloned_from.version = "0.0.1"' "$f" > "$work/edit" && mv "$work/edit" "$f"
done
commit "$work/nogen" "test: older base"
mkdir -p "$work/bin"
real=$(command -v herdr-app)
cat > "$work/bin/herdr-app" <<EOF
#!/usr/bin/env bash
"$real" "\$@"; rc=\$?
if [ "\$1" = check ]; then rm -f "\$2/gpui-kit.d.ts" "\$2/jsconfig.json"; fi
exit \$rc
EOF
chmod +x "$work/bin/herdr-app"
out=$(run nogen env PATH="$work/bin:$PATH" 2>&1); rc=$?
[ "$rc" = 0 ] && grep -q "^updated to " <<< "$out" && pass "update, no generated files: exit 0" || fail "update, no generated files: exit $rc: $out"
git -C "$work/nogen" diff --quiet "$head" -- mods upstream \
  && pass "update, no generated files: result equals HEAD" || fail "update, no generated files: result differs from HEAD"

[ ! -e "$HOME/.config/herdr-app/mods/agents-context-next" ] && pass "no temporary clone left" || fail "temporary clone left"
[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
