# Equivalent mutants of the readiness check

A mutation run changes one line of `check-readiness.sh`, `check-push.sh` or
`readiness/*.sh` and runs the tests. These mutants survive because the
program behaves the same for every input. One line each.

* R4 nw5 (`if (nw < 5) next` to `if (nw < 3) next`): a row of 3 or 4 words
  has no 5-gram, so its candidate set is empty and no overlap is reported
  either way. Identical text is already caught before this line.
* spec CRLF (`tr -d '\r'` removed when reading the message of a reverted
  commit): `trailer_ids` splits the ID list with `tr -s '[:space:]'`, and
  `\r` is a space character, so a trailing carriage return never reaches an
  ID.
* pipeline empty (`[ -n "$1" ] || return 1` in `is_pipeline`): blank and
  comment lines are removed from PIPELINE_AUTHORS before the match, and
  `grep -qxF ""` matches only an empty line, so an empty address never
  matches.
* check-push.sh gate trailer (`[ -z "$ver" ] ||` removed): an empty version
  never equals a line of GATE_VERSION, because the accepted list drops blank
  lines before `grep -qxF`, so the second test already rejects it.
