#!/usr/bin/env bash
# Shared receipt helpers for review-receipt.sh (ADR-0085, ADR-0104, ADR-0105).
# REQ: REQ-23-084
# REQ: REQ-23-085
# REQ: REQ-23-086
# REQ: REQ-23-095
# REQ: REQ-23-096
# Sourced by review-receipt.sh; every function <= 40 lines (ADR-0069).

nontext_bins() { # DIFF_ARGS...
  local bins="" tok b c i=0 n
  local -a ntok=()
  mapfile -d '' -t ntok < <(git -c core.quotePath=false diff \
    --numstat -z -M "$@" 2>/dev/null) || true
  n=${#ntok[@]}
  while [ "$i" -lt "$n" ]; do
    tok=${ntok[i]}
    if [[ "$tok" == $'-\t-\t'* ]]; then
      c=${tok#$'-\t-\t'}
      if [ -z "$c" ]; then
        b=${ntok[i+2]:-}; bins="${bins}${b}"$'\n'; i=$((i + 3)); continue
      fi
      bins="${bins}${c}"$'\n'
    elif [[ "$tok" == *$'\t' ]]; then
      i=$((i + 3)); continue
    fi
    i=$((i + 1))
  done
  printf '%s' "$bins"
}

merge_claimed() { # NEED CLAIMED_CSV
  local need=$1 claimed=${2:-} ctok
  if [ -n "$claimed" ]; then
    while IFS= read -r ctok; do
      [ -z "$ctok" ] && continue
      valid_skill "$ctok" || die "invalid claimed skill: $ctok"
      need=$(printf '%s\n%s\n' "$need" "$ctok")
    done <<< "$(printf '%s' "$claimed" | tr ',' '\n')"
    need=$(printf '%s\n' "$need" | grep -v '^$' | LC_ALL=C sort -u)
  fi
  printf '%s\n' "$need"
}

# Reads/sets caller locals: auth, shash, sverd, ssess.
parse_receipt() { # FILE KEY
  local f=$1 key=$2 line s h verd sess got_schema=0 got_key=""
  local sk_re='^skill=([a-z0-9-]+)\|([0-9a-f]{64})\|(PASS|FAIL)\|'
  sk_re="${sk_re}([A-Za-z0-9._-]{1,64})\$"
  while IFS= read -r line || [ -n "$line" ]; do
    [ -z "$line" ] && die "blank line in receipt"
    if [ "$line" = "schema=1" ]; then got_schema=1
    elif [[ "$line" == patch_key=* ]]; then got_key=${line#patch_key=}
    elif [[ "$line" == author_session=* ]]; then
      auth=${line#author_session=}
    elif [[ "$line" =~ $sk_re ]]; then
      s=${BASH_REMATCH[1]}; h=${BASH_REMATCH[2]}
      verd=${BASH_REMATCH[3]}; sess=${BASH_REMATCH[4]}
      shash["$s"]=$h; sverd["$s"]=$verd; ssess["$s"]=$sess
    else
      die "unrecognized or malformed line in receipt"
    fi
  done < "$f"
  [ "$got_schema" -eq 1 ] && [ "$got_key" = "$key" ] \
    && valid_id "$auth" || die "invalid receipt header"
}

check_min_sessions() { # GVER AUTH REQ_SKILLS
  local gver=$1 auth=$2 req=$3 s
  local -A usess=()
  case "$gver" in
    0.[1-9]|0.[1-9].0) return 0 ;;
  esac
  usess["$auth"]=1
  while IFS= read -r s; do
    [ -z "$s" ] && continue
    [ -n "${ssess[$s]:-}" ] && usess["${ssess[$s]}"]=1
  done <<< "$req"
  [ "${#usess[@]}" -ge 5 ] \
    || die "receipt requires >= 5 distinct sessions (got ${#usess[@]})"
}
