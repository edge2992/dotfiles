#!/usr/bin/env bash
# Behavior tests for dot_claude/hooks/executable_settings-sync.sh, the
# PostToolUse hook that folds live ~/.claude/settings.json edits back into
# claude-settings-base.json. The hook runs under /bin/sh (its shebang) against
# a stubbed chezmoi in a throwaway HOME, and the real base is checked to
# register the hook under a matcher that actually fires for Write and Edit.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

HOOK="$PWD/dot_claude/hooks/executable_settings-sync.sh"
BASE=.chezmoitemplates/claude-settings-base.json
fail=0

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/home/.claude" "$TMP/src/.chezmoitemplates"
SETTINGS="$TMP/home/.claude/settings.json"
FAKE_BASE="$TMP/src/.chezmoitemplates/claude-settings-base.json"

# Stub renders the base verbatim (no overlay), which is what `chezmoi cat`
# produces on a machine without ~/.config/claude-overlay.
cat >"$TMP/bin/chezmoi" <<'EOF'
#!/bin/sh
case "$1" in
  cat) cat "$FAKE_SRC/.chezmoitemplates/claude-settings-base.json" ;;
  source-path) printf '%s\n' "$FAKE_SRC" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$TMP/bin/chezmoi"

echo "Testing settings-sync hook..."

# Claude Code reads a matcher made only of [A-Za-z0-9_ ,|-] as a list of exact
# tool names and anything else as an unanchored regex on the tool name
# (https://code.claude.com/docs/en/hooks). Permission-rule syntax such as
# "Write(~/.claude/settings.json)" is therefore a regex that never matches.
for tool in Write Edit; do
  hit=$(jq -r --arg t "$tool" '
    def hits($m):
      if ($m // "") == "" or $m == "*" then true
      elif ($m | test("^[A-Za-z0-9_ ,|-]+$")) then
        any($m | splits("[|,]") | gsub("^ +| +$"; ""); . == $t)
      else $t | test($m) end;
    any(.hooks.PostToolUse[]
        | select(any(.hooks[]; .command | endswith("/settings-sync.sh")));
        hits(.matcher))' "$BASE")
  if [ "$hit" = true ]; then
    echo "  OK: base registers settings-sync for $tool"
  else
    echo "  FAIL: no PostToolUse matcher fires settings-sync for $tool" >&2
    fail=1
  fi
done

# payload <tool> <file_path>: the PostToolUse stdin Claude Code sends
payload() {
  jq -cn --arg t "$1" --arg f "$2" '{tool_name: $t, tool_input: {file_path: $f}}'
}

# hook_case <label> <stdin> <base> <live> <expected_base> <expected_output>
# <expected_output> is a substring the hook must print ("" = print nothing).
hook_case() {
  local label="$1" stdin="$2" base="$3" live="$4" want_base="$5" want_out="$6"
  local out rc=0 got want
  printf '%s\n' "$base" >"$FAKE_BASE"
  printf '%s\n' "$live" >"$SETTINGS"
  out=$(printf '%s' "$stdin" |
    HOME="$TMP/home" FAKE_SRC="$TMP/src" PATH="$TMP/bin:$PATH" \
      sh "$HOOK" 2>&1) || rc=$?
  got=$(jq -cS . "$FAKE_BASE")
  want=$(printf '%s' "$want_base" | jq -cS .)
  if [ "$rc" -ne 0 ]; then
    echo "  FAIL: $label (exit $rc): $out" >&2
    fail=1
  elif [ "$got" != "$want" ]; then
    echo "  FAIL: $label" >&2
    echo "    base expected: $want" >&2
    echo "    base got:      $got" >&2
    echo "    hook said:     $out" >&2
    fail=1
  elif { [ -z "$want_out" ] && [ -n "$out" ]; } ||
    { [ -n "$want_out" ] && [[ "$out" != *"$want_out"* ]]; }; then
    echo "  FAIL: $label: expected output '${want_out:-<none>}', got '$out'" >&2
    fail=1
  else
    echo "  OK: $label"
  fi
}

hook_case "Edit of settings.json folds the change into base" \
  "$(payload Edit "$SETTINGS")" \
  '{"model":"opus","env":{"A":"1"}}' \
  '{"model":"opus[1m]","env":{"A":"1"}}' \
  '{"model":"opus[1m]","env":{"A":"1"}}' \
  "updated claude-settings-base.json"

hook_case "Write of settings.json folds additions and deletions into base" \
  "$(payload Write "$SETTINGS")" \
  '{"model":"opus","effortLevel":"high"}' \
  '{"model":"opus","env":{"NEW":"y"}}' \
  '{"model":"opus","env":{"NEW":"y"}}' \
  "updated claude-settings-base.json"

hook_case "Edit of another file leaves base alone" \
  "$(payload Edit "$TMP/home/.claude/other.json")" \
  '{"model":"opus"}' \
  '{"model":"sonnet"}' \
  '{"model":"opus"}' \
  ""

hook_case "Other tools touching settings.json are ignored" \
  "$(payload Read "$SETTINGS")" \
  '{"model":"opus"}' \
  '{"model":"sonnet"}' \
  '{"model":"opus"}' \
  ""

hook_case "Key reorder alone is not a change" \
  "$(payload Write "$SETTINGS")" \
  '{"model":"opus","effortLevel":"high"}' \
  '{"effortLevel":"high","model":"opus"}' \
  '{"model":"opus","effortLevel":"high"}' \
  "no semantic change"

hook_case "Unparseable live settings never fail the hook or touch base" \
  "$(payload Write "$SETTINGS")" \
  '{"model":"opus"}' \
  '{"model":' \
  '{"model":"opus"}' \
  "settings-sync:"

hook_case "Malformed hook stdin never fails the hook" \
  "garbage" \
  '{"model":"opus"}' \
  '{"model":"sonnet"}' \
  '{"model":"opus"}' \
  ""

if [ "$fail" -eq 0 ]; then
  echo "All settings-sync tests passed."
else
  echo "Settings-sync tests failed." >&2
  exit 1
fi
