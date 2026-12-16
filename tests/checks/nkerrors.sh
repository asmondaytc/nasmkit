# tools/nkerrors (through nkbuild): clearer messages for mistakes with macros.
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== clearer build errors (nkerrors)"
E="$TMP/nkerr"; mkdir -p "$E"
mistake() {     # NAME BODY EXPECTED-PART
  printf '%%include "fmt.inc"\n%%include "vec.inc"\nsection .text\nglobal _start\n_start:\n    %s\n    sys_exit 0\n' "$2" > "$E/m.asm"
  local out; out=$(tools/nkbuild -f "$E/m.asm" 2>&1 >/dev/null); local rc=$?
  if [[ $rc -ne 0 && "$out" == *"m.asm:6: "*"$3"* ]]; then ok "$1"; else bad "$1" "rc=$rc $out"; fi
}
mistake "too few arguments: \`str_eq\` takes 2 arguments, not 1, with its syntax" 'str_eq rax' 'error: `str_eq` takes 2 arguments, not 1:  str_eq A, B  (nk doc str_eq)'
mistake "too many arguments" 'print_udec rax, rbx' 'error: `print_udec` takes 1 argument, not 2'
mistake "no arguments at all is an error, not a silent label" 'vec_push' 'error: `vec_push` takes 2 arguments, not 0'
mistake "a misspelled macro: did you mean ..." 'prnt "x"' 'did you mean `print`'
mistake "a missing %include is named" 'thread_id' 'is a nasmkit macro from thread.inc: is %include "thread.inc" missing?'
mistake "an undefined symbol gets a hint" 'invoke no_such_proc, 1' "symbol \`no_such_proc' not defined (a label, procedure or variable that does not exist"
mistake ".if with = instead of ==" '.if rax = 5
    .endif' 'fatal: condition rax = 5: use == to compare'
printf '%%include "fmt.inc"\nsection .text\nglobal _start\n_start:\n    .if rax == 5\n    .endif\n    sys_exit 0\n' > "$E/good.asm"
out=$(tools/nkbuild -f "$E/good.asm" 2>&1); rc=$?
[[ $rc -eq 0 && "$out" != *": error"* && "$out" == *"+ nasm"* ]] && ok "correct code builds as before (the nasm line still on stdout)" || bad "nkerrors good" "rc=$rc $out"
