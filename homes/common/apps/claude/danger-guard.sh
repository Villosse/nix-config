# PreToolUse hook on Bash: blocks destructive or remote-execution commands.
# Exit 2 = block, stderr is shown to Claude. A speed bump against mistakes,
# not a security boundary: an obfuscated command gets past any regex.
cmd=$(jq -r '.tool_input.command // empty')
[ -z "$cmd" ] && exit 0

patterns=(
  'rm[[:space:]]+-[a-zA-Z]*r[a-zA-Z]*[[:space:]]+(/|~|\$HOME)([[:space:]]|/?\*?$)'
  '(^|[[:space:];&|])mkfs'
  '(^|[[:space:];&|])dd[[:space:]]+if='
  ':\(\)[[:space:]]*\{'
  'chmod[[:space:]]+-R[[:space:]]+777'
  '(curl|wget)[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z)?sh'
  'base64[[:space:]]+(-d|--decode)[^|]*\|[[:space:]]*(ba|z)?sh'
  'git[[:space:]]+push[^;&|]*(--force|-f([[:space:]]|$))'
  'dangerously-skip-permissions'
  '(^|[[:space:];&|])sudo[[:space:]]'
)
for p in "${patterns[@]}"; do
  if grep -Eq -- "$p" <<<"$cmd"; then
    echo "[danger-guard] blocked (pattern: $p). If intended, the user runs it outside Claude Code." >&2
    exit 2
  fi
done
exit 0
