# tools/nkfmt: the column formatter. Sourced by tests/run.sh (helpers
# ok/bad/skp/check, $ROOT, $TMP).
echo "== nkfmt (column formatter)"
out=$(python3 -I tests/nkfmt_objects.py "$TMP/nkfmt" 2>&1)
[[ "$out" == *" objects identical, 0 problems" ]] \
  && ok "nkfmt: every .asm and .inc of the kit formatted: $(tail -1 <<< "$out" | cut -d, -f2 | sed 's/^ //') to the byte, formatting twice changes nothing" \
  || bad "nkfmt on the kit" "$(tail -5 <<< "$out")"
out=$(tools/nkfmt tests/nkfmt/messy.asm)
[[ "$out" == "$(cat tests/nkfmt/messy.out)" ]] && ok "nkfmt: a messy file comes out exactly as expected (labels, .if levels, data runs, struc, opts table, comments, %macro, \\ lines)" \
  || bad "nkfmt messy.asm" "$(diff <(echo "$out") tests/nkfmt/messy.out | head -8)"
mkdir -p "$TMP/nkfmt/a" "$TMP/nkfmt/b"
cp tests/nkfmt/messy.asm "$TMP/nkfmt/a/m.asm"; cp tests/nkfmt/messy.out "$TMP/nkfmt/b/m.asm"
(cd "$TMP/nkfmt/a" && nasm -f elf64 -I "$ROOT/include/" m.asm) && (cd "$TMP/nkfmt/b" && nasm -f elf64 -I "$ROOT/include/" m.asm) \
  && cmp -s "$TMP/nkfmt/a/m.o" "$TMP/nkfmt/b/m.o" && ok "nkfmt: the messy file and its formatted copy assemble to the same object" || bad "nkfmt messy object" "differs"
out=$(tools/nkfmt tests/nkfmt/messy.out)
[[ "$out" == "$(cat tests/nkfmt/messy.out)" ]] && ok "nkfmt: a formatted file stays as it is" || bad "nkfmt idempotent" "$(diff <(echo "$out") tests/nkfmt/messy.out | head -5)"
cp tests/nkfmt/messy.asm "$TMP/nkfmt/c.asm"; cp tests/nkfmt/messy.out "$TMP/nkfmt/d.asm"
out=$(tools/nkfmt --check "$TMP/nkfmt/c.asm" "$TMP/nkfmt/d.asm" 2>&1); rc=$?
[[ $rc -eq 1 && "$out" == "$TMP/nkfmt/c.asm: not formatted" ]] && ok "nkfmt --check: names the file that would change, exit 1" || bad "nkfmt --check" "$rc $out"
tools/nkfmt -i "$TMP/nkfmt/c.asm"; tools/nkfmt --check "$TMP/nkfmt/c.asm" && cmp -s "$TMP/nkfmt/c.asm" tests/nkfmt/messy.out \
  && ok "nkfmt -i: formats in place; --check then exits 0" || bad "nkfmt -i" "$(diff "$TMP/nkfmt/c.asm" tests/nkfmt/messy.out | head -5)"
out=$(tools/nkfmt - < tests/nkfmt/messy.asm); [[ "$out" == "$(cat tests/nkfmt/messy.out)" ]] && ok "nkfmt -: standard input to standard output" || bad "nkfmt stdin" "$out"
out=$(printf 'section .text\n; nkfmt: off\n  mov   rax ,  1   ; x\n; nkfmt: on\n  mov   rax,1   ; x\n' | tools/nkfmt -)
[[ "$out" == $'section .text\n; nkfmt: off\n  mov   rax ,  1   ; x\n; nkfmt: on\n    mov rax,1                           ; x' ]] \
  && ok "nkfmt: lines between ; nkfmt: off and ; nkfmt: on are left exactly as written" || bad "nkfmt off/on" "$out"
out=$(printf 'section .text\nf:\nmov rax, 1 ; c\nx: db 1\nlonglabel: db 2\nlongerlabel: db 3\n' | tools/nkfmt --comment-column 24 --operand-column 8 -)
[[ "$out" == $'section .text\nf:\n    mov     rax, 1      ; c\nx:           db      1\nlonglabel:   db      2\nlongerlabel: db      3' ]] \
  && ok "nkfmt --comment-column 24 --operand-column 8: settable columns" || bad "nkfmt options" "$out"
out=$(printf 'a: db 1\nlonglabel: db 2\n' | tools/nkfmt --no-align-data -)
[[ "$out" == $'a: db 1\nlonglabel: db 2' ]] && ok "nkfmt --no-align-data: data lines keep one space" || bad "nkfmt --no-align-data" "$out"
out=$(printf 'section .text\n    mov rax, 1    ; a comment that is long\n    mov qword [rbx + Some.long_field_name], rax ; past column 40\n' | tools/nkfmt -)
[[ "$out" == $'section .text\n    mov rax, 1                          ; a comment that is long\n    mov qword [rbx + Some.long_field_name], rax ; past column 40' ]] \
  && ok "nkfmt: comments at column 40, or one space after code that is longer" || bad "nkfmt comment column" "$out"
out=$(tools/nkfmt --bogus x 2>&1); [[ $? -eq 2 && "$out" == *"unknown option --bogus"* ]] && ok "nkfmt: a bad option is refused (exit 2)" || bad "nkfmt bad option" "$out"
out=$(tools/nkfmt /nonexistent.asm 2>&1); [[ $? -eq 2 && "$out" == "nkfmt: /nonexistent.asm: No such file or directory" ]] && ok "nkfmt: a missing file is reported (exit 2)" || bad "nkfmt missing file" "$out"
