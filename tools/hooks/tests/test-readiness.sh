#!/usr/bin/env bash
# Unit and fixture tests for tools/hooks/check-readiness.sh (part 23).
# REQ: REQ-23-063
# REQ: REQ-23-064
# REQ: REQ-23-065
# REQ: REQ-23-066
# REQ: REQ-23-067
# REQ: REQ-23-068
# REQ: REQ-23-069
# REQ: REQ-23-073
# REQ: REQ-23-081
# REQ: REQ-23-082
# REQ: REQ-23-083
# One fixture repository per case is copied from a template, so cases never
# share state. Cases are in the readiness-cases-*.sh files next to this one.
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=readiness-lib.sh
. "$here/readiness-lib.sh"

if [ ! -x "$RT_ROOT/$RT_SCRIPT" ]; then
  echo "note: $RT_SCRIPT is missing or not executable"
fi
. "$here/readiness-cases-tree.sh"
. "$here/readiness-cases-commit.sh"
. "$here/readiness-cases-fix.sh"
. "$here/readiness-cases-r3.sh"
. "$here/readiness-cases-r4.sh"
. "$here/readiness-cases-m1.sh"
. "$here/readiness-cases-m2.sh"
. "$here/readiness-cases-m3.sh"
. "$here/readiness-cases-r5.sh"
. "$here/readiness-cases-methods.sh"
. "$here/readiness-cases-self.sh"

rt_summary "test-readiness"
