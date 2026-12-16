# tools/nk: the one front-end command.
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== nk (front-end command)"
NK="$ROOT/tools/nk"
W="$TMP/nk"; mkdir -p "$W"
out=$(cd "$W" && "$NK" new plain greet 2>&1 && "$NK" run 2>/dev/null)
[[ "$out" == *"created:"*"greet.asm"*"Hello from greet"* ]] && ok "nk new + nk run (the only .asm file in the folder)" || bad "nk new/run" "$out"
out=$(cd "$W" && "$NK" new structured args && "$NK" run args.asm -- one two 2>/dev/null)
[[ "$out" == *"args: called with arguments"* ]] && ok "nk run FILE -- ARGS passes the arguments" || bad "nk run args" "$out"
out=$(cd "$W" && "$NK" run 2>&1); rc=$?
[[ $rc -eq 2 && "$out" == *"several .asm files here"* ]] && ok "nk run with several programs here asks which" || bad "nk run ambiguous" "rc=$rc $out"
out=$(cd "$W" && "$NK" new project proj >/dev/null && cd proj/src && "$NK" run 2>/dev/null)
[[ "$out" == "Hello, world!"* ]] && ok "nk run inside a project's folder builds the project" || bad "nk run project" "$out"
out=$("$NK" doc mem_count)
[[ "$out" == mem_count* && "$out" == *"Syntax"* && "$out" != *"---"*"tags:"* && "$out" != *"[["* ]] && ok "nk doc NAME: the note as text (no front matter, links as words)" || bad "nk doc" "$(head -5 <<< "$out")"
out=$("$NK" doc thread.inc | head -1); [[ "$out" == "thread.inc" ]] && ok "nk doc finds layer notes too" || bad "nk doc layer" "$out"
out=$("$NK" doc queue_zz 2>&1); rc=$?; [[ $rc -eq 1 && "$out" == *"no note named"* ]] && ok "nk doc: an unknown name gives close matches, exit 1" || bad "nk doc unknown" "rc=$rc $out"
out=$("$NK" doc -s queue_p); [[ "$out" == *"queue_pop "*"queue_push "* ]] && ok "nk doc -s WORD searches the notes" || bad "nk doc -s" "$out"
out=$("$NK" frob 2>&1); rc=$?; [[ $rc -eq 2 && "$out" == *"unknown command"* ]] && ok "nk: unknown command, exit 2" || bad "nk unknown" "rc=$rc"
[[ "$("$NK" version)" == "$(cat VERSION)" ]] && ok "nk version" || bad "nk version"
# watch: a change to the source builds and runs again
(cd "$W" && timeout 8 "$NK" watch greet.asm > "$W/watch.log" 2>&1 &)
sleep 2.5; sed -i 's/Hello from greet/Changed greet/' "$W/greet.asm"; sleep 3
out=$(cat "$W/watch.log")
[[ "$out" == *"Hello from greet"*"Changed greet"* ]] && ok "nk watch builds and runs again when the source changes" || bad "nk watch" "$out"
