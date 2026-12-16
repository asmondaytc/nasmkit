Each `NAME.sh` here is sourced by `tests/run.sh` (after the main groups,
before the random-input checks). It runs from the repository root and can
use the helpers `ok NAME`, `bad NAME DETAILS`, `skp NAME REASON`,
`check NAME COMMAND...`, and the variables `$ROOT` and `$TMP` (a scratch
directory removed at the end). Start it with `echo "== group name"`.
