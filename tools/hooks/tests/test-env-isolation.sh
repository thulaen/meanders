#!/usr/bin/env bash
# Tests for hook test environment isolation (ADR-0106, step A): a test must
# start from a clean git and MEANDERS environment, whatever the caller set.
# REQ: REQ-23-097
# REQ: REQ-23-100
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
real=$(cd "$here/../../.." && pwd -P)
tmp=${TMPDIR:-$(cd "$real/.." && pwd)/tmp}
mkdir -p "$tmp" || exit 2
work=$(mktemp -d "$tmp/env-isolation.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
te_set_fixture_env "$work" || exit 2
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $1"; }
eq() { [ "$2" = "$3" ] && ok || bad "$1 (got '$2', want '$3')"; }
ne() { [ "$2" != "$3" ] && ok || bad "$1 (unexpected '$2')"; }

abs_git_path() {
  local p=$1
  case "$p" in
    /*) printf '%s' "$p" ;;
    *) printf '%s/%s' "$real" "$p" ;;
  esac
}
rgit() { git -c safe.directory='*' -C "$real" "$@"; }
raw_gd=$(rgit rev-parse --git-dir) || exit 2
raw_cd=$(rgit rev-parse --git-common-dir) || exit 2
[ -n "$raw_gd" ] && [ -n "$raw_cd" ] || exit 2
real_gdir=$(abs_git_path "$raw_gd")
real_cdir=$(abs_git_path "$raw_cd")

cat > "$work/probe.sh" <<'PROBE'
. "$1/clean-env.sh"
for v in MEANDERS_CI MEANDERS_AMEND MEANDERS_HEAVY_REQUIRE_STATE \
  MEANDERS_PRIVACY_REQUIRE_BLOCKLIST MEANDERS_NOW_UTC MEANDERS_AUTHOR_SESSION \
  MEANDERS_DISK_USED_PCT MEANDERS_MOCK_ELAPSED_SECS \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR \
  GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE \
  GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG_PARAMETERS \
  GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL; do
  [ -z "${!v+x}" ] || printf '%s=%s;' "$v" "${!v}"
done
bash -c 'printf "LOCK=%s;GLOBAL=%s;NOSYS=%s;TPL=%s;CEIL=%s" \
  "${MEANDERS_DELL_HEAVY_LOCK_HELD-unset}" "${GIT_CONFIG_GLOBAL-unset}" \
  "${GIT_CONFIG_NOSYSTEM-unset}" "${GIT_TEMPLATE_DIR-unset}" \
  "${GIT_CEILING_DIRECTORIES-unset}"'
PROBE

want_base="GLOBAL=/dev/null;NOSYS=1;TPL=;CEIL=${tmp}"
m_sent=(
  MEANDERS_AMEND=1 MEANDERS_HEAVY_REQUIRE_STATE=1
  MEANDERS_PRIVACY_REQUIRE_BLOCKLIST=1 MEANDERS_NOW_UTC=2020-01-01T00:00:00Z
  MEANDERS_AUTHOR_SESSION=bad MEANDERS_DISK_USED_PCT=99
  MEANDERS_MOCK_ELAPSED_SECS=999
)

# Case 13: MEANDERS_CI=1, =0 and unset all give the same clean start.
for ci in 1 0 -; do
  if [ "$ci" = "-" ]; then
    got=$(env -u MEANDERS_CI "${m_sent[@]}" MEANDERS_DELL_HEAVY_LOCK_HELD=1 \
      TMPDIR="$tmp" bash "$work/probe.sh" "$here")
  else
    got=$(env "MEANDERS_CI=$ci" "${m_sent[@]}" MEANDERS_DELL_HEAVY_LOCK_HELD=1 \
      TMPDIR="$tmp" bash "$work/probe.sh" "$here")
  fi
  eq "e13 CI=$ci sentinels cleared, lock kept" "$got" "LOCK=1;$want_base"
done
got=$(env -u MEANDERS_DELL_HEAVY_LOCK_HELD TMPDIR="$tmp" \
  bash "$work/probe.sh" "$here")
eq "e13b lock guard stays unset when caller has none" \
  "$got" "LOCK=unset;$want_base"

# Cases 5 and 12: all GIT_* vars cleared; child process sees exported vars.
got=$(env -i PATH="$PATH" TMPDIR="$tmp" HOME="" \
  GIT_DIR="$real_gdir" GIT_WORK_TREE="$real" \
  GIT_INDEX_FILE="$real_gdir/index" GIT_PREFIX=x/ GIT_COMMON_DIR="$real_cdir" \
  GIT_OBJECT_DIRECTORY="$real_cdir/objects" \
  GIT_ALTERNATE_OBJECT_DIRECTORIES="$real_cdir/objects" GIT_NAMESPACE=ns \
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.bare GIT_CONFIG_VALUE_0=true \
  GIT_CONFIG_PARAMETERS="'core.bare=true'" GIT_CEILING_DIRECTORIES=/wrong \
  GIT_AUTHOR_NAME=Leak GIT_AUTHOR_EMAIL=l@x.t \
  GIT_COMMITTER_NAME=Leak GIT_COMMITTER_EMAIL=l@x.t \
  bash "$work/probe.sh" "$here")
eq "e05 all GIT_* vars cleared under env -i" "$got" "LOCK=unset;$want_base"

# Unexported GIT_* / MEANDERS_* vars are also cleared by compgen -v.
got=$(bash -c 'GIT_DIR=/x MEANDERS_CI=1; . "$1/clean-env.sh"
  printf "%s|%s" "${GIT_DIR-unset}" "${MEANDERS_CI-unset}"' _ "$here")
eq "e05b unexported vars cleared" "$got" "unset|unset"

# Unset TMPDIR computes dynamic ceiling fallback from repo parent.
want_def="$(cd "$real/.." && pwd)/tmp"
got=$(env -u TMPDIR bash -c '. "$1/clean-env.sh"
  bash -c "printf %s \"\${GIT_CEILING_DIRECTORIES-unset}\""' _ "$here")
eq "e05c unset TMPDIR sets dynamic ceiling fallback" "$got" "$want_def"

# te_set_fixture_env isolates HOME, XDG_CONFIG_HOME, and ceiling in child.
fx_env="$work/fxenv"
mkdir "$fx_env"
got=$(bash -c '. "$1/clean-env.sh"; te_set_fixture_env "$2"
  bash -c "printf \"%s|%s|%s\" \"\$HOME\" \"\$XDG_CONFIG_HOME\" \
    \"\$GIT_CEILING_DIRECTORIES\""' _ "$here" "$fx_env")
eq "e05d te_set_fixture_env isolates HOME/XDG/ceiling" \
  "$got" "$fx_env|$fx_env/.config|$fx_env"

# Cases 1, 2 and 12: linked-worktree env, core.bare injection, explicit -c.
cfg_b=$(sha256sum "$real_cdir/config" 2>/dev/null | cut -c1-64)
ne "e12a real git config hash is non-empty" "$cfg_b" ""
head_b=$(rgit rev-parse HEAD) || exit 2
ref_b=$(rgit symbolic-ref -q HEAD || true)
fx="$work/fx"
mkdir "$fx"
(cd "$fx" && env GIT_CONFIG_PARAMETERS="'core.bare=true'" HOME="" \
  GIT_CONFIG_GLOBAL=/nonexistent/unreadable GIT_DIR="$real_gdir" \
  GIT_WORK_TREE="$real" GIT_INDEX_FILE="$real_gdir/index" \
  GIT_AUTHOR_NAME=Leak GIT_AUTHOR_EMAIL=l@x.t bash -c '
    . "$1/clean-env.sh"
    te_set_fixture_env "$2" || exit 2
    git init -q -b main . && git rev-parse --is-bare-repository \
      && git rev-parse --git-dir \
      && git -c user.name="Fixture Explicit" -c user.email="exp@fixture.test" \
        -c core.hooksPath=/dev/null commit -q --allow-empty -m "init" \
      && git log -1 --format="%an <%ae>"' _ "$here" "$fx" \
  > "$work/init.out" 2>&1)
eq "e12 fixture not bare, owns git dir, uses explicit -c author" \
  "$(tr '\n' '|' < "$work/init.out")" \
  "false|.git|Fixture Explicit <exp@fixture.test>|"
cfg_a=$(sha256sum "$real_cdir/config" 2>/dev/null | cut -c1-64)
head_a=$(rgit rev-parse HEAD) || exit 2
ref_a=$(rgit symbolic-ref -q HEAD || true)
eq "e01a real git config unchanged" "$cfg_a" "$cfg_b"
eq "e01b real HEAD unchanged" "$head_a" "$head_b"
eq "e01c real branch ref unchanged" "$ref_a" "$ref_b"

# Case 6: relative GIT_INDEX_FILE (main checkout) is cleared too.
got=$(env GIT_INDEX_FILE=.git/index bash -c \
  '. "$1/clean-env.sh"; printf "%s" "${GIT_INDEX_FILE-unset}"' _ "$here")
eq "e06 relative GIT_INDEX_FILE cleared" "$got" "unset"

# readiness-lib.sh preserves clean-env exports and isolates HOME/ceiling.
got=$(env MEANDERS_CI=1 GIT_DIR="$real_gdir" TMPDIR="$tmp" bash -c \
  '. "$1/readiness-lib.sh"
   bash -c "printf \"%s|%s|%s|%s|%s\" \"\${MEANDERS_CI-unset}\" \
     \"\${GIT_CONFIG_GLOBAL-unset}\" \"\${GIT_CONFIG_NOSYSTEM-unset}\" \
     \"\${GIT_TEMPLATE_DIR-unset}\" \
     \"\$([ \"\$HOME\" = \"\$GIT_CEILING_DIRECTORIES\" ] && echo ok)\""' \
  _ "$here")
eq "e01d readiness-lib keeps clean-env exports and fixture HOME" \
  "$got" "unset|/dev/null|1||ok"

# run-all.sh clears the caller mode before it starts any suite.
mkdir "$work/ra"
cp "$here/run-all.sh" "$here/clean-env.sh" "$work/ra/"
cat > "$work/ra/test-probe.sh" <<'PROBE'
#!/usr/bin/env bash
printf 'CI=%s AMEND=%s LOCK=%s DIR=%s GLOBAL=%s NOSYS=%s TPL=%s CEIL=%s\n' \
  "${MEANDERS_CI-unset}" "${MEANDERS_AMEND-unset}" \
  "${MEANDERS_DELL_HEAVY_LOCK_HELD-unset}" "${GIT_DIR-unset}" \
  "${GIT_CONFIG_GLOBAL-unset}" "${GIT_CONFIG_NOSYSTEM-unset}" \
  "${GIT_TEMPLATE_DIR-unset}" "${GIT_CEILING_DIRECTORIES-unset}"
PROBE
chmod +x "$work/ra/test-probe.sh"
out=$(env MEANDERS_CI=1 MEANDERS_AMEND=1 MEANDERS_DELL_HEAVY_LOCK_HELD=1 \
  GIT_DIR=/nonexistent TMPDIR="$tmp" bash "$work/ra/run-all.sh")
rc=$?
eq "e13c0 run-all exits 0 on probe suite" "$rc" "0"
want_p="CI=unset AMEND=unset LOCK=1 DIR=unset GLOBAL=/dev/null NOSYS=1"
want_p="${want_p} TPL= CEIL=${tmp}"
echo "$out" | grep -qF "$want_p" \
  && ok || bad "e13c run-all passes clean exported env to suites ($out)"

# The caller's CI switch must not change the m90 suite result (issue #36).
for ci in 1 0 -; do
  if [ "$ci" = "-" ]; then
    env -u MEANDERS_CI "${m_sent[@]}" bash "$here/test-gate-080-hooks.sh" \
      > "$work/g.out" 2>&1
  else
    env "MEANDERS_CI=$ci" "${m_sent[@]}" bash "$here/test-gate-080-hooks.sh" \
      > "$work/g.out" 2>&1
  fi
  rc=$?
  if [ "$rc" -ne 0 ]; then
    grep -E '^(FAIL|MISMATCH)' "$work/g.out" | head -6
  fi
  eq "e13d gate-080 suite passes with CI=$ci" "$rc" "0"
  grep -Eq '^test-gate-080-hooks: [1-9][0-9]* passed, 0 failed$' "$work/g.out" \
    && ok || bad "e13e gate-080 summary missing with CI=$ci"
  grep -q 'm90 partial fields bypass' "$work/g.out" \
    && bad "e13f m90 case failed with CI=$ci" || ok
done

printf 'test-env-isolation: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
