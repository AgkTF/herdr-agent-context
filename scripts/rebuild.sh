#!/usr/bin/env bash
# Rebuild mods/agents-context after a Herdr update. Clones the shipped sheet-side mod, merges each
# file three ways (upstream/sheet-side is the base), runs herdr-app check, then writes the repo and
# regenerates the main-context layout from the shipped main layout.
#
# No arguments. Needs a running Herdr app (mod.clone talks to it), git and jq.
# Exit 0: prints "updated to <version>" or "up to date".
# Exit 1: names each conflicting file, or the failed check, on stderr. Nothing is written then.
#
# AGENTS_CONTEXT_LAYOUTS: the layouts folder (default ~/.config/herdr-app/layouts).
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mod=$root/mods/agents-context
base=$root/upstream/sheet-side
layouts=${AGENTS_CONTEXT_LAYOUTS:-$HOME/.config/herdr-app/layouts}
temp_name=agents-context-next
clone=$HOME/.config/herdr-app/mods/$temp_name
# Herdr writes these into a mod folder when it loads or checks it. They are not the mod's code,
# and the script never merges, copies or deletes them.
generated=(gpui-kit.d.ts jsconfig.json)

die() { printf 'rebuild: %s\n' "$*" >&2; exit 1; }

for tool in git jq herdr-app; do
  command -v "$tool" >/dev/null || die "needs $tool"
done
[ -f "$layouts/main.json" ] || die "no shipped layout at $layouts/main.json"

# Uncommitted changes would make a failed rebuild hard to undo.
dirty=$(git -C "$root" status --porcelain -- mods/agents-context upstream/sheet-side) \
  || die "git status failed in $root"
[ -z "$dirty" ] || die "uncommitted changes in mods/agents-context or upstream/sheet-side:
$dirty"

# mod.clone refuses an existing destination, and a folder there is not ours to delete.
[ ! -e "$clone" ] || die "$clone exists; remove it, then run again"

work=$(mktemp -d "${TMPDIR:-/tmp}/agents-context.XXXXXX")
cloned=0
cleanup() {
  rm -rf "$work"
  if [ "$cloned" = 1 ]; then rm -rf "$clone"; fi
}
trap cleanup EXIT

# Lists a folder's files, relative and sorted, without the Herdr-written ones. Cannot fail on
# an empty list.
files() {
  local f
  (cd "$1" && find . -type f) | sed 's|^\./||' | sort | while IFS= read -r f; do
    if ! is_generated "$f"; then printf '%s\n' "$f"; fi
  done
}
is_generated() {
  local g
  for g in "${generated[@]}"; do
    if [ "${1##*/}" = "$g" ]; then return 0; fi
  done
  return 1
}

cloned=1
out=$(herdr-app do mod.clone "{\"name\":\"sheet-side\",\"as\":\"$temp_name\"}" 2>&1) \
  || die "mod.clone failed (is the Herdr app running?): $out"
[ -f "$clone/mod.json" ] || die "mod.clone made no $clone: $out"
version=$(jq -r '.cloned_from.version // empty' "$clone/mod.json") \
  || die "cannot read $clone/mod.json"
[ -n "$version" ] || die "$clone/mod.json has no cloned_from.version"

# The new upstream: the clone with its self-name changed from the temporary one.
new=$work/upstream
while IFS= read -r f; do
  mkdir -p "$new/$(dirname "$f")"
  sed "s/$temp_name/agents-context/g" "$clone/$f" > "$new/$f"
done < <(files "$clone")

changed=0
[ "$(files "$base")" = "$(files "$new")" ] || changed=1
if [ "$changed" = 0 ]; then
  while IFS= read -r f; do cmp -s "$base/$f" "$new/$f" || { changed=1; break; }; done < <(files "$new")
fi

merged=$work/agents-context
if [ "$changed" = 1 ]; then
  # Three-way merge per file: ours (mods/agents-context), base (old upstream), theirs (new upstream).
  mkdir -p "$merged"
  conflicts=()
  while IFS= read -r f; do
    in_base=0; in_new=0; in_mod=0
    [ -f "$base/$f" ] && in_base=1
    [ -f "$new/$f" ] && in_new=1
    [ -f "$mod/$f" ] && in_mod=1
    dest=$merged/$f
    mkdir -p "$(dirname "$dest")"
    if [ "$in_base$in_new$in_mod" = 111 ]; then
      rc=0
      git merge-file -p -L agents-context -L "sheet-side (old)" -L "sheet-side $version" \
        "$mod/$f" "$base/$f" "$new/$f" > "$dest" || rc=$?
      [ "$rc" = 0 ] || conflicts+=("$f: $([ "$rc" -gt 0 ] && [ "$rc" -lt 128 ] && echo "$rc conflict(s)" || echo "merge failed")")
    elif [ "$in_base$in_new$in_mod" = 011 ]; then
      # Added upstream and here: fine only when the two match.
      if cmp -s "$mod/$f" "$new/$f"; then cp "$mod/$f" "$dest"; else conflicts+=("$f: added upstream and here"); fi
    elif [ "$in_base$in_new$in_mod" = 010 ]; then
      cp "$new/$f" "$dest"                          # new upstream file
    elif [ "$in_base$in_new$in_mod" = 101 ]; then
      # Removed upstream: drop it only when unchanged here.
      cmp -s "$mod/$f" "$base/$f" || conflicts+=("$f: removed upstream, changed here")
    elif [ "$in_base$in_new$in_mod" = 110 ]; then
      # Removed here: stays removed only while upstream did not change it.
      cmp -s "$base/$f" "$new/$f" || conflicts+=("$f: changed upstream, removed here")
    elif [ "$in_mod" = 1 ]; then
      cp "$mod/$f" "$dest"                          # our own file
    fi
  done < <(sort -u <(files "$base") <(files "$new") <(files "$mod"))

  if [ "${#conflicts[@]}" -gt 0 ]; then
    printf 'rebuild: conflicts merging sheet-side %s, nothing changed:\n' "$version" >&2
    printf '  %s\n' "${conflicts[@]}" >&2
    exit 1
  fi

  # Keep the Apache 2.0 notice's version current.
  if [ -f "$merged/agents.js" ]; then
    sed "1s/(version [0-9][0-9.]*)/(version $version)/" "$merged/agents.js" > "$work/agents.js" \
      && mv "$work/agents.js" "$merged/agents.js" || die "cannot update the notice version"
  fi

  check=$(herdr-app check "$merged" 2>&1) || die "herdr-app check failed, nothing changed:
$check"
fi

# The layout: the shipped main, with the agents block drawn by this mod.
layout=$work/main-context.json
agents_blocks=$(jq '[.. | objects | select(.id == "agents" and .content.props.part == "agents")] | length' "$layouts/main.json") \
  || die "cannot read $layouts/main.json"
[ "$agents_blocks" = 1 ] || die "the shipped main layout has $agents_blocks agents blocks with part \"agents\", expected 1; nothing changed"
jq --arg v "$version" '
  . as $l
  | {id: $l.id, cloned_from: {name: "main", version: $v}} + ($l | del(.id, .cloned_from))
  | (.. | objects | select(.id == "agents" and .content.props.part == "agents") | .content.mod) = "agents-context"
' "$layouts/main.json" > "$layout" || die "cannot build the main-context layout"

# Everything passed: write the repo, then the layout. The file lists come first; after them
# only rm, mkdir and cp run. Herdr-written files stay as they are.
# replace <from> <to> <files of from> <files of to>: makes <to> hold exactly the files of <from>.
replace() {
  local f
  while IFS= read -r f; do
    if [ -n "$f" ]; then rm -f "$2/$f"; fi
  done <<< "$4"
  while IFS= read -r f; do
    if [ -n "$f" ]; then mkdir -p "$2/$(dirname "$f")"; cp "$1/$f" "$2/$f"; fi
  done <<< "$3"
}
if [ "$changed" = 1 ]; then
  new_files=$(files "$new") && base_files=$(files "$base") \
    && merged_files=$(files "$merged") && mod_files=$(files "$mod") \
    || die "cannot list the files to write; nothing changed"
  replace "$new" "$base" "$new_files" "$base_files"
  replace "$merged" "$mod" "$merged_files" "$mod_files"
  find "$base" "$mod" -mindepth 1 -type d -empty -delete
fi

target=$layouts/main-context.json
if [ -f "$target" ] && cmp -s <(jq -S . "$target") <(jq -S . "$layout"); then
  :
else
  if [ -f "$target" ]; then
    backup=$target.bak-$(date +%Y%m%d-%H%M%S)
    cp "$target" "$backup"
    echo "main-context layout regenerated; old one kept as $backup"
  else
    echo "main-context layout written"
  fi
  cp "$layout" "$target.tmp" && mv "$target.tmp" "$target"
fi

if [ "$changed" = 1 ]; then echo "updated to $version"; else echo "up to date"; fi
