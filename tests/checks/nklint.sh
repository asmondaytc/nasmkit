# tools/nklint: registers read after a macro or call changed them.
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== nklint (registers changed by macros)"
out=$(python3 -I tests/nklint_cases.py 2>&1)
[[ "$out" == *" cases, 0 wrong" ]] && ok "nklint: $(tail -1 <<< "$out" | cut -d" " -f1) small programs flagged (or left alone) exactly as expected: branches, loops, .break, labels, calls, syscall, rep, xmm" || bad "nklint cases" "$out"
out=$(find apps examples tests course templates bench lib -name '*.asm' -not -path '*/build/*' -not -name trap_clobber.asm -not -path course/15-everyday/first_try.asm -print0 | xargs -0 python3 -I tools/nklint 2>&1)
[[ -z "$out" ]] && ok "nklint: every program in the kit is clean (apps, examples, tests, course, templates, the library)" || bad "nklint on the kit" "$(head -5 <<< "$out")"
out=$(python3 -I tools/nklint --explain read_line)
[[ "$out" == *"returns in: rax, rcx, rdx"* ]] && ok "nklint --explain: what a macro changes and returns (from its note)" || bad "nklint --explain" "$out"
out=$(tools/nkbuild -f course/03-arithmetic/trap_clobber.asm 2>&1)
[[ "$out" == *"trap_clobber.asm:13: warning: rax is read here, but \`print_lit\` on line 12 changed it"*"[nklint]"* ]] && ok "nkbuild runs nklint: lesson 3's trap is pointed out at its line" || bad "nkbuild + nklint" "$out"
out=$(NK_NO_LINT=1 tools/nkbuild -f course/03-arithmetic/trap_clobber.asm 2>&1)
[[ "$out" != *"[nklint]"* ]] && ok "NK_NO_LINT=1 turns it off" || bad "NK_NO_LINT" "$out"
out=$(python3 -I tools/nklint "$TMP/no_such_file.asm" 2>&1); st=$?
[[ $st == 2 && "$out" == "nklint: $TMP/no_such_file.asm: No such file or directory" ]] && ok "nklint: a missing file is a message and exit status 2" || bad "nklint missing file" "$st $out"
