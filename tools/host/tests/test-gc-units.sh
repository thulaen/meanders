#!/usr/bin/env bash
# Tests for the scheduled seven-day Docker/Testcontainers GC units.
# REQ: REQ-04-076
set -euo pipefail; export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd -P)
HOST_DIR=$(cd "${HERE}/.." && pwd -P)
INSTALL="${HOST_DIR}/setup-gc-units.sh"
HARDEN="${HOST_DIR}/harden-os.sh"
CTL="${HOST_DIR}/../ctl/meanders-ctl.sh"
BASE_TMP="${TMPDIR:-/srv/data/meanders/tmp}"
mkdir -p "$BASE_TMP"
WORK=$(mktemp -d "${BASE_TMP}/test-gc.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
PASS=0 FAIL=0
ok() { PASS=$((PASS + 1)); printf 'test-gc: PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'test-gc: FAIL %s\n' "$1" >&2; }
check() {
  local n=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$n"; else bad "$n"; fi
}
eq() {
  if [ "$2" = "$3" ]; then ok "$1"
  else bad "$1 (got '$2', want '$3')"; fi
}

t_units_are_written_and_scheduled() {
  local r="${WORK}/a" svc tm
  check "installer succeeds" \
    bash "$INSTALL" --root "$r" --data-root /srv/data
  svc="${r}/etc/systemd/system/meanders-gc.service"
  tm="${r}/etc/systemd/system/meanders-gc.timer"
  check "service written" test -f "$svc"
  check "timer written" test -f "$tm"
  check "service is oneshot" grep -qx 'Type=oneshot' "$svc"
  check "service waits for /srv/data" \
    grep -qx 'RequiresMountsFor=/srv/data' "$svc"
  check "service needs docker" grep -qx 'Requires=docker.service' "$svc"
  check "weekly midweek schedule" \
    grep -qx 'OnCalendar=Wed \*-\*-\* 03:00:00' "$tm"
  check "timer persists missed runs" grep -qx 'Persistent=true' "$tm"
  check "timer jitters the start" \
    grep -qx 'RandomizedDelaySec=1h' "$tm"
  check "timer installs into timers.target" \
    grep -qx 'WantedBy=timers.target' "$tm"
}

t_retention_is_seven_days() {
  local r="${WORK}/b" svc
  bash "$INSTALL" --root "$r" --data-root /srv/data >/dev/null 2>&1
  svc="${r}/etc/systemd/system/meanders-gc.service"
  check "gc runs the ctl gc command" grep -q 'meanders-ctl.sh gc' "$svc"
  check "unit does not restate the window" \
    bash -c "! grep -q -- '--until' \"$svc\""
  check "gc default window is seven days" \
    grep -q 'until="168h"' "$CTL"
  check "service does not stop gradle daemons" \
    bash -c "! grep -q -- '--stop' \"$svc\""
}

t_install_is_idempotent() {
  local r="${WORK}/c" out1 out2
  out1=$(bash "$INSTALL" --root "$r" --data-root /srv/data 2>&1 \
    | grep -c '^wrote')
  out2=$(bash "$INSTALL" --root "$r" --data-root /srv/data 2>&1 \
    | grep -c '^unchanged')
  eq "first run writes two units" "$out1" "2"
  eq "second run rewrites nothing" "$out2" "2"
}

t_dry_run_writes_nothing() {
  local r="${WORK}/f"
  bash "$INSTALL" --root "$r" --data-root /srv/data --dry-run \
    >/dev/null 2>&1
  check "dry-run creates no service" \
    test ! -e "${r}/etc/systemd/system/meanders-gc.service"
  check "dry-run creates no timer" \
    test ! -e "${r}/etc/systemd/system/meanders-gc.timer"
}

t_missing_values_fail_closed() {
  local rc=0
  bash "$INSTALL" --root >/dev/null 2>&1 || rc=$?
  eq "missing --root value rejected" "$rc" "2"
  rc=0
  bash "$INSTALL" --data-root >/dev/null 2>&1 || rc=$?
  eq "missing --data-root value rejected" "$rc" "2"
}

t_install_refuses_unsafe_data_root() {
  local rc=0
  bash "$INSTALL" --root "${WORK}/d" --data-root / \
    >/dev/null 2>&1 || rc=$?
  eq "refuses DATA_ROOT=/" "$rc" "2"
  rc=0
  bash "$INSTALL" --root "${WORK}/d" --data-root /srv/../data \
    >/dev/null 2>&1 || rc=$?
  eq "refuses DATA_ROOT with .." "$rc" "2"
  rc=0
  bash "$INSTALL" --root "${WORK}/d" \
    --data-root "$(printf '/srv/data\nExecStart=/bin/true')" \
    >/dev/null 2>&1 || rc=$?
  eq "refuses DATA_ROOT with newline" "$rc" "2"
  rc=0
  bash "$INSTALL" --root "${WORK}/d" --data-root "" \
    >/dev/null 2>&1 || rc=$?
  eq "refuses empty DATA_ROOT" "$rc" "2"
  rc=0
  bash "$INSTALL" --root "relative" --data-root /srv/data \
    >/dev/null 2>&1 || rc=$?
  eq "refuses relative ROOT" "$rc" "2"
  rc=0
  bash "$INSTALL" --root "/srv/../x" --data-root /srv/data \
    >/dev/null 2>&1 || rc=$?
  eq "refuses ROOT with .." "$rc" "2"
}

t_harden_enables_the_timer() {
  check "harden runtime enables gc timer" \
    grep -q 'systemctl enable --now meanders-gc.timer' "$HARDEN"
  check "harden installs gc units" \
    grep -q 'setup-gc-units.sh' "$HARDEN"
}

t_ctl_gc_scopes_to_testcontainers_labels() {
  check "labeled Testcontainers filter" \
    grep -q 'label=org.testcontainers=true' "$CTL"
  check "container prune keeps seven days" \
    grep -q -- '--filter "$tc" --filter "until=' "$CTL"
  check "volumes pruned only when labeled" \
    grep -q 'volume prune --force --filter "$tc"' "$CTL"
  if grep -q 'volume prune --force *$' "$CTL"; then
    bad "unscoped volume prune present"
  else ok "no unscoped volume prune"; fi
}

t_unit_exec_lines_are_plain() {
  local r="${WORK}/e" svc
  bash "$INSTALL" --root "$r" --data-root /srv/data >/dev/null 2>&1
  svc="${r}/etc/systemd/system/meanders-gc.service"
  if grep -Eq 'ExecStart=.*(\$\(|`|;|&&|\|\|)' "$svc"; then
    bad "service Exec line contains a shell metacharacter"
  else ok "service Exec lines are plain commands"; fi
  if [ "$(grep -c '^ExecStart=' "$svc")" = "1" ] \
    && [ "$(grep -c '^ExecStartPre=' "$svc")" = "0" ]; then
    ok "exactly one start line and no pre-start"
  else bad "unexpected ExecStart count"; fi
}

t_units_are_written_and_scheduled
t_retention_is_seven_days
t_install_is_idempotent
t_dry_run_writes_nothing
t_missing_values_fail_closed
t_install_refuses_unsafe_data_root
t_harden_enables_the_timer
t_ctl_gc_scopes_to_testcontainers_labels
t_unit_exec_lines_are_plain
printf 'test-gc: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
