# tools/nklint --state: what is known about each register at a line (the
# Lite XL hover on a register uses it). Sourced by tests/run.sh.
echo "== nklint --state (register knowledge at a line)"
out=$(python3 -I tests/nklint_state_cases.py 2>&1)
[[ "$out" == *" cases, 0 wrong" ]] && ok "nklint --state: $(tail -1 <<< "$out" | cut -d" " -f1) cases: your value / changed by a macro / a result / nothing known, through branches, loops, .break, calls, syscall" || bad "nklint --state cases" "$out"
out=$(python3 -I tools/nklint --state course/03-arithmetic/trap_clobber.asm 13 rax)
[[ "$out" == 'rax: changed by `print_lit` on line 12' ]] && ok "nklint --state: lesson 3's trap, rax before line 13" || bad "nklint --state trap" "$out"
