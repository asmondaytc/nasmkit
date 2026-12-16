# tools/nklist: the machine code of each source line, from NASM's listing.
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== nklist (machine code per source line)"
out=$(python3 -I tests/nklist_check.py tests/nklist/small.asm examples/hello.asm examples/sha256sum.asm \
      apps/seek/src/seek.asm apps/httpd/src/serve.asm 2>&1)
[[ "$out" == *" files, "*" instructions, 0 wrong" ]] \
  && ok "nklist: offsets and bytes of every line agree with the object file and objdump -d ($(tail -1 <<< "$out" | cut -d, -f2 | xargs), 5 programs, a project with an include folder)" \
  || bad "nklist against objdump" "$(head -12 <<< "$out")"
# the check notices a listing read wrongly (one offset off by one)
mkdir -p "$TMP/nklist_bad/tools" && ln -sfn "$ROOT/include" "$TMP/nklist_bad/include"
sed 's/num, off, field, depth, text = int(m.group(1)), int(m.group(2), 16)/&  + (1 if int(m.group(2), 16) == 0x3D else 0)/' \
    tools/nklist > "$TMP/nklist_bad/tools/nklist"
out=$(NKLIST="$TMP/nklist_bad/tools/nklist" python3 -I tests/nklist_check.py tests/nklist/small.asm 2>&1)
[[ "$out" == *"line 28: \`mov rbx, rax\` at .text+3E: objdump has no instruction starting at 3E"* ]] \
  && ok "nklist check: a wrong offset is caught" || bad "nklist check catches a wrong offset" "$out"
out=$(tools/nklist tests/nklist/small.asm)
[[ "$out" == *"   30  .text    0000005F  B8 3C 00 00 00 "*"mov eax, 60"* && "$out" == *"   32  .text    00000066  0F 05 "*"syscall"* \
   && "$out" == *"   29  .text    00000040  print: 31 bytes (+9 in .rodata) "* && "$out" == *"   13  .bss     00000000  16 bytes reserved "* ]] \
  && ok "nklist: a table of lines, bytes, macro sizes" || bad "nklist table" "$out"
out=$(tools/nklist -e 29 tests/nklist/small.asm)
[[ "$out" == "line 29: print \"sum=%d\n\", rbx   (macro, 31 bytes in .text, 9 in .rodata)"* && "$out" == *".text    00000056  E8 ?? ?? ?? ??           call nk_vfprint"* ]] \
  && ok "nklist -e: what a macro line becomes" || bad "nklist -e" "$out"
sed 's/mov eax, 60/mov eax, 231/' tests/nklist/small.asm > "$TMP/nklist_buf.asm"
out=$(tools/nklist --text "$TMP/nklist_buf.asm" tests/nklist/small.asm | grep "mov eax")
[[ "$out" == *"0000005F  B8 E7 00 00 00"* ]] && ok "nklist --text: an unsaved editor buffer" || bad "nklist --text" "$out"
sed 's/mov eax, 60/mov eax, nosuch/' tests/nklist/small.asm > "$TMP/nklist_buf.asm"
out=$(tools/nklist --text "$TMP/nklist_buf.asm" tests/nklist/small.asm 2>&1); rc=$?
[[ $rc == 1 && "$out" == *"tests/nklist/small.asm:30: error: symbol \`nosuch' not defined"* ]] \
  && ok "nklist: an error names the real file and line" || bad "nklist error" "rc=$rc $out"
out=$(tools/nklist --tsv tests/nklist/small.asm | grep -P '^S\t30\t')
[[ "$out" == $'S\t30\tinsn\t.text\t5f\t5\t-\tB83C000000' ]] && ok "nklist --tsv: records for the editor" || bad "nklist --tsv" "$out"
