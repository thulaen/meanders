#!/usr/bin/env bash
# Tests for hook test environment isolation (ADR-0106, steps A and B): clean
# git/MEANDERS env, temp-root refusal, and repo tamper guard.
# REQ: REQ-23-097
# REQ: REQ-23-098
# REQ: REQ-23-099
# REQ: REQ-23-100
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/clean-env.sh"
te_check_temp_root || exit 2
real=$(cd "$here/../../.." && pwd -P)
tmp=$TMPDIR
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
cb_env=()
if [ -n "${CODEBUILD_SRC_DIR:-}" ]; then
  cb_env=("CODEBUILD_SRC_DIR=$CODEBUILD_SRC_DIR")
fi
got=$(env -i PATH="$PATH" TMPDIR="$tmp" HOME="" "${cb_env[@]}" \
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

# Cases 7 and 8 (REQ-23-099): temp-root refusal and allowed CI roots.
chk_tr() {
  local lbl=$1 want=$2 cmd=$3 out="" err="" rc=0
  out=$(bash -c "$cmd" _ "$here" "$work" 2>"$work/tr.err"); rc=$?
  err=$(cat "$work/tr.err" 2>/dev/null || true)
  eq "$lbl rc" "$rc" "$want"
  if [ "$want" -ne 0 ]; then
    [ -n "$err" ] && ok || bad "$lbl missing stderr"
    eq "$lbl stdout empty" "$out" ""
  fi
}
chk_tr "e08a /srv/data/* child ok" 0 \
  '. "$1/clean-env.sh"; TMPDIR=/srv/data/meanders/tmp
   te_check_temp_root /srv/data/meanders/tmp/fx'
chk_tr "e08b /srv/data/* equal ok" 0 \
  '. "$1/clean-env.sh"; TMPDIR=/srv/data/meanders/tmp
   te_check_temp_root /srv/data/meanders/tmp'
chk_tr "e08c /run/meanders/* Dagger ok" 0 \
  '. "$1/clean-env.sh"; TMPDIR=/run/meanders/tmp
   te_check_temp_root /run/meanders/tmp/fx'
chk_tr "e08d CodeBuild exact .meanders-tmp ok" 0 \
  '. "$1/clean-env.sh"; CODEBUILD_SRC_DIR=/codebuild/output/s1/src
   TMPDIR=/codebuild/output/s1/src/.meanders-tmp
   te_check_temp_root /codebuild/output/s1/src/.meanders-tmp/fx'
chk_tr "e08e CodeBuild subdir .meanders-tmp/* ok" 0 \
  '. "$1/clean-env.sh"; CODEBUILD_SRC_DIR=/codebuild/output/s1/src
   TMPDIR=/codebuild/output/s1/src/.meanders-tmp/sub
   te_check_temp_root /codebuild/output/s1/src/.meanders-tmp/sub/fx'
for bad_t in "" "rel/tmp" "/tmp/bad" "/var/tmp/bad" "/home/u/bad" "/root/bad" \
  "/srv/data" "/run/meanders" "/srv/data2/tmp" "/run/meanders2/tmp"; do
  chk_tr "e08f bad TMPDIR=${bad_t:-empty}" 2 \
    '. "$1/clean-env.sh"; unset CODEBUILD_SRC_DIR
     TMPDIR="'"$bad_t"'"; te_check_temp_root "${TMPDIR:-/x}"'
done
chk_tr "e08g unset TMPDIR refused" 2 \
  '. "$1/clean-env.sh"; unset TMPDIR CODEBUILD_SRC_DIR
   te_set_fixture_env "$2/never_unset"'
[ ! -e "$work/never_unset" ] && ok || bad "e08g created dir on unset TMPDIR"
for bad_cb in "" "codebuild/s" "/codebuild" "/codebuild2/s" "/" "/tmp" \
  "/tmp/s" "/var/s" "/home/u" "/root/s" "/srv" "/run" "/etc" "/workspace"; do
  chk_tr "e08h untrusted CODEBUILD_SRC_DIR=${bad_cb:-empty}" 2 \
    '. "$1/clean-env.sh"; CODEBUILD_SRC_DIR="'"$bad_cb"'"
     TMPDIR="${CODEBUILD_SRC_DIR:-/codebuild/output/s1}/.meanders-tmp"
     te_check_temp_root "$TMPDIR/fx"'
done
for bad_ct in "/codebuild/output/s1/src" \
  "/codebuild/output/s1/src/.meanders-tmp2"; do
  chk_tr "e08i CodeBuild boundary $bad_ct" 2 \
    '. "$1/clean-env.sh"; CODEBUILD_SRC_DIR=/codebuild/output/s1/src
     TMPDIR="'"$bad_ct"'"; te_check_temp_root "$TMPDIR/fx"'
done
mkdir -p "$work/sub" "$work/shim"
ln -s /tmp "$work/tmp_esc"; ln -s /tmp "$work/sub/dir_esc"
ln -s /tmp "$work/cb_esc"
printf '#!/usr/bin/env bash\ncase "$3" in\n  */.meanders-tmp*) echo /tmp ;;\n' \
  > "$work/shim/realpath"
printf '  *) echo /codebuild/output/s1/src ;;\nesac\n' >> "$work/shim/realpath"
chmod +x "$work/shim/realpath"
chk_tr "e07a empty working dir refused" 2 \
  '. "$1/clean-env.sh"; TMPDIR="$2/sub"; te_set_fixture_env ""'
chk_tr "e07b dir outside TMPDIR refused" 2 \
  '. "$1/clean-env.sh"; TMPDIR="$2/sub"; te_set_fixture_env "$2/outside"'
[ ! -e "$work/outside" ] && ok || bad "e07b created dir outside TMPDIR"
chk_tr "e07c sibling prefix dir refused" 2 \
  '. "$1/clean-env.sh"; TMPDIR="$2/sub"; te_set_fixture_env "$2/sub2"'
[ ! -e "$work/sub2" ] && ok || bad "e07c created sibling prefix dir"
chk_tr "e07d dir symlink escape refused" 2 \
  '. "$1/clean-env.sh"; TMPDIR="$2/sub"; te_set_fixture_env "$2/sub/dir_esc"'
chk_tr "e08j TMPDIR symlink escape refused" 2 \
  '. "$1/clean-env.sh"; TMPDIR="$2/tmp_esc"; te_set_fixture_env "$2/tmp_esc/x"'
chk_tr "e08k1 symlink CODEBUILD_SRC_DIR refused" 2 \
  '. "$1/clean-env.sh"; CODEBUILD_SRC_DIR="$2/cb_esc"
   TMPDIR="$2/cb_esc/.meanders-tmp"; te_check_temp_root "$TMPDIR/fx"'
chk_tr "e08k2 .meanders-tmp symlink under /codebuild refused" 2 \
  'PATH="$2/shim:$PATH"; . "$1/clean-env.sh"
   CODEBUILD_SRC_DIR=/codebuild/output/s1/src
   TMPDIR=/codebuild/output/s1/src/.meanders-tmp
   te_check_temp_root "$TMPDIR/fx"'
bad_os="/tmp/meanders-bad-test"
chk_tr "e08l readiness-lib unset TMPDIR exits 2" 2 \
  'unset TMPDIR; . "$1/readiness-lib.sh"'
chk_tr "e08m readiness-lib /tmp TMPDIR exits 2" 2 \
  'TMPDIR="'"$bad_os"'"; . "$1/readiness-lib.sh"'
for ds in test-codebuild-iac.sh test-heavy-gate.sh test-review-receipt.sh \
  test-run-all-parallel.sh mutate-hooks.sh; do
  chk_tr "e08n $ds /tmp refused" 2 'TMPDIR="'"$bad_os"'"; bash "$1/'"$ds"'"'
  chk_tr "e08o $ds unset TMPDIR refused" 2 'unset TMPDIR; bash "$1/'"$ds"'"'
done
[ ! -e "$bad_os" ] && ok || bad "e08m/n created dir under /tmp"

# Cases 3, 4, 9, 10, 11 (REQ-23-098): tamper guard in run-all.sh.
mk_mock_repo() {
  local d=$1
  mkdir -p "$d/tools/hooks/tests" "$d/.git"
  cp "$here/run-all.sh" "$here/clean-env.sh" "$d/tools/hooks/tests/"
  git -C "$d" init -q -b main; mkdir -p "$d/.git/hooks"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$d/.git/hooks/pre-commit"
  chmod +x "$d/.git/hooks/pre-commit"; printf 'v1\n' > "$d/a.txt"
  git -C "$d" add -A
  git -C "$d" -c user.name="Mock" -c user.email="m@fixture.test" \
    -c core.hooksPath=/dev/null commit -q -m "base"
  git -C "$d" branch other
}
wr_t() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$1"; chmod +x "$1"; }
run_mg() {
  local d=$1 sp=$2; shift 2
  env MEANDERS_AEGIS_SPOOL_DIR="$sp" TMPDIR="$tmp" "$@" \
    bash "$d/tools/hooks/tests/run-all.sh" --jobs 1 2>&1
}
has_s() { printf '%s' "$2" | grep -qF "$3" && ok || bad "$1 ($2)"; }

# Case 3: .git/config tamper fails, names change, keeps edit, writes spool.
mr3="$work/mr3"; sp3="$work/sp3"; mk_mock_repo "$mr3"
wr_t "$mr3/tools/hooks/tests/test-tamper.sh" \
  'printf "SP=%s\n" "${MEANDERS_AEGIS_SPOOL_DIR-unset}"
   printf "# tampered\n" >> "'"$mr3"'/.git/config"'
out=$(run_mg "$mr3" "$sp3"); eq "e03a config tamper exits 1" "$?" "1"
has_s "e03b git-config tamper msg" "$out" "TAMPER GUARD FAILED: git-config"
has_s "e03c spool env cleared" "$out" "SP=unset"
grep -qF "# tampered" "$mr3/.git/config" && ok || bad "e03d restored config"
[ -s "$sp3/defects.jsonl" ] && jq -e '.error_code == "REPO_TAMPER_DETECTED"' \
  "$sp3/defects.jsonl" >/dev/null 2>&1 && ok || bad "e03e bad spool JSON"
grep -qF "$work" "$sp3/defects.jsonl" && bad "e03f spool path leak" || ok

# Case 4: worker branch commit fails, names HEAD and branch-ref, keeps commit.
mr4="$work/mr4"; sp4="$work/sp4"; mk_mock_repo "$mr4"
h4_b=$(git -C "$mr4" rev-parse HEAD)
wr_t "$mr4/tools/hooks/tests/test-br.sh" \
  'git -C "'"$mr4"'" -c user.name="M" -c user.email="m@f.t" \
   -c core.hooksPath=/dev/null commit -q --allow-empty -m "junk"'
out=$(run_mg "$mr4" "$sp4"); eq "e04a branch tamper exits 1" "$?" "1"
has_s "e04b HEAD tamper" "$out" "TAMPER GUARD FAILED: HEAD changed"
has_s "e04c branch-ref tamper" "$out" "TAMPER GUARD FAILED: branch-ref"
ne "e04d junk commit kept" "$(git -C "$mr4" rev-parse HEAD)" "$h4_b"

# Case 9: failing suite does not hide guard failure (both reported).
mr9="$work/mr9"; sp9="$work/sp9"; mk_mock_repo "$mr9"
wr_t "$mr9/tools/hooks/tests/test-fail.sh" 'echo "FAIL boom"; exit 1'
wr_t "$mr9/tools/hooks/tests/test-tamp.sh" \
  'printf "# t9\n" >> "'"$mr9"'/.git/config"'
out=$(run_mg "$mr9" "$sp9"); eq "e09a fail + tamper exits 1" "$?" "1"
has_s "e09b suite fail shown" "$out" "FAIL  test-fail.sh"
has_s "e09c guard fail shown" "$out" "TAMPER GUARD FAILED: git-config"

# Case 10: another branch moving concurrently passes the guard.
mr10="$work/mr10"; sp10="$work/sp10"; mk_mock_repo "$mr10"
wr_t "$mr10/tools/hooks/tests/test-other.sh" \
  't=$(git -C "'"$mr10"'" rev-parse other^{tree})
   p=$(git -C "'"$mr10"'" rev-parse other)
   c=$(git -C "'"$mr10"'" -c user.name="M" -c user.email="m@f.t" \
     commit-tree "$t" -p "$p" -m "other move")
   git -C "'"$mr10"'" update-ref refs/heads/other "$c"'
out=$(run_mg "$mr10" "$sp10"); eq "e10 other branch move ok" "$?" "0"

# Case 11: decoy GIT_DIR ignored; guard hashes real repo, not decoy.
mr11="$work/mr11"; dec="$work/decoy"; sp11="$work/sp11"
mk_mock_repo "$mr11"; mk_mock_repo "$dec"
wr_t "$mr11/tools/hooks/tests/test-dec.sh" \
  'printf "# dec\n" >> "'"$dec"'/.git/config"'
out=$(run_mg "$mr11" "$sp11" GIT_DIR="$dec/.git")
eq "e11a decoy edit ok" "$?" "0"
wr_t "$mr11/tools/hooks/tests/test-dec.sh" \
  'printf "# real\n" >> "'"$mr11"'/.git/config"'
out=$(run_mg "$mr11" "$sp11" GIT_DIR="$dec/.git")
eq "e11b real edit fails despite decoy GIT_DIR" "$?" "1"

# Edge cases: detached HEAD, git-hooks, git-index, config.worktree.
mre="$work/mre"; spe="$work/spe"; mk_mock_repo "$mre"
git -C "$mre" checkout -q --detach HEAD
wr_t "$mre/tools/hooks/tests/test-ok.sh" 'echo "ok"'
out=$(run_mg "$mre" "$spe"); eq "e14a detached HEAD clean ok" "$?" "0"
wr_t "$mre/tools/hooks/tests/test-ok.sh" \
  'printf "x\n" > "'"$mre"'/.git/hooks/injected"'
out=$(run_mg "$mre" "$spe"); eq "e14b hooks tamper exits 1" "$?" "1"
has_s "e14b git-hooks msg" "$out" "TAMPER GUARD FAILED: git-hooks"
wr_t "$mre/tools/hooks/tests/test-ok.sh" \
  'printf "wt\n" > "'"$mre"'/.git/config.worktree"'
out=$(run_mg "$mre" "$spe"); eq "e14c config.worktree exits 1" "$?" "1"
has_s "e14c config.worktree msg" "$out" "TAMPER GUARD FAILED: config.worktree"
wr_t "$mre/tools/hooks/tests/test-ok.sh" \
  'printf "mod\n" > "'"$mre"'/a.txt"; git -C "'"$mre"'" add a.txt'
out=$(run_mg "$mre" "$spe"); eq "e14d index tamper exits 1" "$?" "1"
has_s "e14d git-index msg" "$out" "TAMPER GUARD FAILED: git-index"
# Linked worktree: guard_gdir != guard_cdir (worktree index vs common config).
wt1="$work/mre-wt"; git -C "$mre" worktree add -q -b wtb "$wt1" HEAD
wt_gd=$(git -C "$wt1" rev-parse --git-dir)
wr_t "$wt1/tools/hooks/tests/test-wt.sh" \
  'printf "wt\n" > "'"$wt_gd"'/config.worktree"'
out=$(run_mg "$wt1" "$spe"); eq "e14e linked wt config.wt exits 1" "$?" "1"
has_s "e14e linked wt msg" "$out" "TAMPER GUARD FAILED: config.worktree"

printf 'test-env-isolation: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
