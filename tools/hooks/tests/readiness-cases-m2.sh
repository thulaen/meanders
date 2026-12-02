# Mutation survivors, part 2: code and hook paths, ignores, R8 to R11.
# REQ: REQ-23-065
# REQ: REQ-23-066
# REQ: REQ-23-067
# REQ: REQ-23-068
# REQ: REQ-23-073
# Sourced by test-readiness.sh after readiness-cases-m1.sh.

# R7: every path class of the spec is code on its own.
for p in frontend/x.txt backend/x.txt xenforo/x.txt tools/x.txt \
  .claude/x.txt .github/x.txt src/x.txt .githooks/x.txt a/.githooks/x.txt \
  a/b/.githooks/y.txt Frontend/X.txt; do
  new_fx; put "$p" '#'; msg "chore: x"
  tm "m2 R7 $p is code" 1 'R7 .*no Spec'
done
for p in Dockerfile Dockerfile.dev docker-compose.yml \
  docker-compose.override.yaml build.gradle build.gradle.kts \
  settings.gradle settings.gradle.kts package.json composer.json \
  x.java x.ts x.tsx x.php x.css x.sql x.sh x.rego X.TSX; do
  new_fx; put "web/$p" '#'; msg "chore: x"
  tm "m2 R7 $p is code" 1 'R7 .*no Spec'
done
for p in docs/x.txt reference/x.md README.md notes/frontend/x.txt \
  notes/tools/x.txt web/notes.txt web/data.json web/x.tsv web/x.md \
  web/docker.txt web/gradle.txt; do
  new_fx; put "$p" '#'; msg "chore: x"
  tm "m2 R7 $p is not code" 0
done

# R11: a nested .githooks directory is a hook path.
for p in sub/.githooks/x sub/dir/.githooks/y; do
  new_fx; hook "$p"; tm "m2 R11 $p is a hook path" 1 'R11 '
done

# Ignore patterns compare in lower case; comments are not patterns.
for p in Build/Out.java BACKEND/Dist/x.java tools/Node_Modules/a.sh \
  Frontend/TARGET/x.ts; do
  new_fx; put "$p" '#'; msg "chore: x"
  tm "m2 ignore $p is ignored in any case" 0
done
new_fx; put tools/builds/x.sh '#'; msg "chore: x"
tm "m2 ignore tools/builds is not ignored" 1 'R7 '
new_fx; printf '# note *\n' >> "$FX/tools/hooks/readiness/ignore.txt"
put "# note x.sh" '#'; msg "chore: x"
tm "m2 an ignore comment is not a pattern" 1 'R7 '

# The baseline must be hex; a name that resolves is still refused.
new_fx; n=$(g rev-parse HEAD); b=$(printf 'x%.0s' $(seq 1 ${#n}))
g branch "$b"; printf '%s\n' "$b" > "$FX/tools/hooks/readiness/BASELINE"
good; tm "m2 baseline that is a branch name is refused" 2 \
  'E0 .*not a commit id'
for v in "${n}0" "${n:1}" ""; do
  new_fx; printf '%s\n' "$v" > "$FX/tools/hooks/readiness/BASELINE"
  good; tm "m2 baseline [${#v} chars] is refused" 2 'E0 .*BASELINE'
done

# Pipeline authors are matched as whole lines and comments do not count.
rev_fx() { # EMAIL: a genuine revert of a commit that has no trailer
  new_fx; put src/Beta.java //; msg "feat: old"; g commit -q -F "$MSG"
  orig=$(g rev-parse HEAD); g revert --no-commit HEAD >/dev/null 2>&1
  msg 'Revert "feat: old"' "" "This reverts commit $orig."
  g config user.email "$1"
}
rev_fx ci@pipeline.fixture; printf 'ci@pipeline.fixture\n' \
  >> "$FX/tools/hooks/PIPELINE_AUTHORS"
tm "m2 a listed pipeline author is exempt" 0
rev_fx i@pipeline.fixture; printf 'ci@pipeline.fixture\n' \
  >> "$FX/tools/hooks/PIPELINE_AUTHORS"
tm "m2 a substring of a listed author is not exempt" 1 'R7 '
rev_fx ci2@pipeline.fixture
printf '# ci2@pipeline.fixture\n' >> "$FX/tools/hooks/PIPELINE_AUTHORS"
tm "m2 a commented author is not exempt" 1 'R7 '
rev_fx ci@pipeline.fixture
printf '  ci@pipeline.fixture\n' >> "$FX/tools/hooks/PIPELINE_AUTHORS"
tm "m2 an author with spaces around it is not exempt" 1 'R7 '

# A failing helper fails closed (fake awk and git on the path).
fake() { # NAME BODY: a program that shadows the real one
  mkdir -p "$RT_WORK/fake"; printf '#!/bin/sh\n%s\n' "$2" > "$RT_WORK/fake/$1"
  chmod +x "$RT_WORK/fake/$1"
}
fake awk 'exit 2'
new_fx; good; OUT=$(cd "$FX" && PATH="$RT_WORK/fake:$PATH" \
  "$FX/$RT_SCRIPT" --staged 2>&1); RC=$?
expect "m2 a fatal awk fails closed" 2 'E0 .*could not run'
rm -f "$RT_WORK/fake/awk"
realgit=$(command -v git)
fake git "case \" \$* \" in *\" ls-files \"*) exit 5 ;; esac
exec $realgit \"\$@\""
new_fx; good; OUT=$(cd "$FX" && PATH="$RT_WORK/fake:$PATH" \
  "$FX/$RT_SCRIPT" --staged 2>&1); RC=$?
expect "m2 a failing file listing fails closed" 2 'E0 '
fake git "case \" \$* \" in *\" ls-tree \"*) exit 5 ;; esac
exec $realgit \"\$@\""
new_fx; good; g commit -q -F "$MSG"
OUT=$(cd "$FX" && PATH="$RT_WORK/fake:$PATH" \
  "$FX/$RT_SCRIPT" --commit HEAD 2>&1); RC=$?
expect "m2 a failing tree listing fails closed" 2 'E0 '
fake git "case \" \$* \" in *\" merge-base \"*) exit 128 ;; esac
exec $realgit \"\$@\""
new_fx; good; g commit -q -F "$MSG"
OUT=$(cd "$FX" && PATH="$RT_WORK/fake:$PATH" \
  "$FX/$RT_SCRIPT" --commit HEAD 2>&1); RC=$?
expect "m2 a failing baseline comparison fails closed" 2 'cannot compare'
rm -f "$RT_WORK/fake/git"
fake git "case \" \$* \" in *\" ls-files \"*)
  printf 'docs/traceability/01-alpha.md\\0'; exit 5 ;; esac
exec $realgit \"\$@\""
new_fx; good
OUT=$(cd "$FX" && PATH="$RT_WORK/fake:$PATH" \
  "$FX/$RT_SCRIPT" --staged 2>&1); RC=$?
expect "m2 a listing that fails after output fails closed" 2 'cannot list'
rm -f "$RT_WORK/fake/git"

# Hook files that carry comments are code: R8 asks for an annotation.
for p in .githooks/x.yml a/.githooks/x.yml sub/lefthook.yaml \
  lefthook-local.yaml; do
  new_fx; good; put "$p" '#'
  msg "chore: x" "Spec: REQ-01-002" "Owner-Approval: ADR-0001"
  tm "m2 R8 $p is code and needs an annotation" 1 'R8 .*no annotation'
done
