#!/usr/bin/env bash
# Atomic, idempotent, dry-run aware file writer for host tools.
# REQ: REQ-04-076
# Sourced, not executed. write_host_file DST MODE DRY BODY
write_host_file() {
  local dst=$1 mode=$2 dry=$3 body=$4 tmp
  if [ "$dry" -eq 1 ]; then
    printf 'dry-run: write %s\n' "$dst"
    return 0
  fi
  mkdir -p "$(dirname "$dst")"
  if [ -f "$dst" ] && printf '%s\n' "$body" | cmp -s - "$dst"; then
    printf 'unchanged %s\n' "$dst"
    return 0
  fi
  tmp=$(mktemp "$(dirname "$dst")/.mnd.XXXXXX")
  printf '%s\n' "$body" > "$tmp"
  chmod "$mode" "$tmp"
  mv -f "$tmp" "$dst"
  printf 'wrote %s\n' "$dst"
}
