# herdr-agent-context: publish this session's context use and ID to Herdr as terminal labels.
# Paste into your Claude Code status-line script, after `input=$(cat)`.
# It sets usage.ctx=<used>/<size> and usage.session=<session id> on this terminal, each only when
# its value changes. It caches a value only after hc label succeeds, so a failed label is retried
# at the next render. The agents-context mod reads the labels. Remove this block to undo.
if [ -n "$HC_TERMINAL_ID" ] && command -v hc >/dev/null 2>&1; then
  ctx_used=$(printf '%s' "$input" | jq -r '.context_window.total_input_tokens // empty')
  ctx_size=$(printf '%s' "$input" | jq -r '.context_window.context_window_size // empty')
  if [ -n "$ctx_used" ] && [ -n "$ctx_size" ]; then
    ctx_v="$ctx_used/$ctx_size"
    ctx_f="${XDG_RUNTIME_DIR:-/tmp}/herdr-agent-context.$HC_TERMINAL_ID"
    if [ "$(cat "$ctx_f" 2>/dev/null)" != "$ctx_v" ]; then
      ((hc label "$HC_TERMINAL_ID" "usage.ctx=$ctx_v" && printf '%s' "$ctx_v" > "$ctx_f") \
        >/dev/null 2>&1 &)
    fi
  fi
  ses_v=$(printf '%s' "$input" | jq -r '.session_id // empty')
  if [ -n "$ses_v" ]; then
    ses_f="${XDG_RUNTIME_DIR:-/tmp}/herdr-agent-context.$HC_TERMINAL_ID.session"
    if [ "$(cat "$ses_f" 2>/dev/null)" != "$ses_v" ]; then
      ((hc label "$HC_TERMINAL_ID" "usage.session=$ses_v" && printf '%s' "$ses_v" > "$ses_f") \
        >/dev/null 2>&1 &)
    fi
  fi
fi
# end herdr-agent-context
