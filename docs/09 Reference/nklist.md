---
tags: [reference, tools]
---
# nklist

`tools/nklist` shows the machine code of every line of a source file: where it lands (section and offset), its bytes, and for a macro line the total size of everything it expanded to. With `-e` it shows what one line becomes, instruction by instruction, with nested macros flattened. The Lite XL plugin uses it for its machine-code column and expansion panel ([[Lite XL - Machine Code and Macros]]).

```text
$ nklist examples/hello.asm
   11  .text    00000000  print_lit: 19 bytes (+33 in .rodata)  print_lit "Hello from NASM on Linux x86-64!", 10
   13  .text    00000013  print_lit: 19 bytes (+10 in .rodata)  print_lit "My PID is "
   14  .text    00000026  sys_getpid: 7 bytes                   sys_getpid
   15  .text    0000002D  print_udec: 10 bytes                  print_udec rax
   16  .text    00000037  print_lit: 19 bytes (+1 in .rodata)   print_lit 10
   19  .text    0000004A  print_lit: 19 bytes (+12 in .rodata)  print_lit "I was given "
   20  .text    0000005D  48 8B 04 24                           mov rax, [rsp]
   21  .text    00000061  48 FF C8                              dec rax
...
```

## Usage

```sh
nklist FILE.asm             # each line that makes bytes: line, section, offset, bytes or size, the line
nklist -e LINE FILE.asm     # what line LINE becomes, every instruction with its bytes (also --expand LINE)
nklist --tsv FILE.asm       # the same as tab-separated records (for the editor and scripts)
nklist --text BUF FILE.asm  # assemble the text in BUF as if it were FILE (an unsaved editor buffer)
nklist -o OBJ FILE.asm      # keep the object file
```

```text
$ nklist -e 21 tests/nklist/small.asm
line 21: .if rax > 5   (macro, 6 bytes in .text)
  .text    00000018  48 83 F8 05              cmp rax, 5
  .text    0000001C  7E 03                    jle ..@32.next0
```

The exit status is 1 when the file does not assemble (NASM's messages are printed, naming the file), 2 for a usage error.

## How it works

nklist assembles FILE the way [[Building with nkbuild|nkbuild]] does: `nasm -f elf64` from the file's folder, with `-I` for the kit's `include/`, the include folders of the project when an `nkproject` file is above FILE (see [[Multi-file Projects]]), and the file's own folder. It asks NASM for a listing with every macro expansion (`-Lfe`: the expanded text, also of the kit's `.nolist` macros) and charges each listing line to the line of FILE it came from: everything a macro call, `%include` or `%rep` produced goes to that line.

- Offsets are within the section, in the object file (before linking).
- Bytes the linker fills in (addresses of symbols in other sections or files) are shown as `??`; in the object file they are zero.
- A line's size counts the bytes in the section it started in; bytes it put in other sections (the string of a [[print]]) are listed after it: `(+9 in .rodata)`.
- `resb`/`resq` lines have no bytes; their size is given as `N bytes reserved`.

`make test` checks nklist against the object file: for five programs (including `apps/seek` and the httpd project), every byte nklist gives must be the byte in the section, and every instruction line must start where `objdump -d` starts an instruction and cover whole instructions (`tests/nklist_check.py`).

## The --tsv records

Fields are separated by tabs; offsets are hex.

```text
S  line  kind  section  offset  size  others  first-bytes
R  line  depth  section  offset  size  bytes  text
```

- `S`: one per line that makes bytes or reserves space. `kind` is `insn`, `data`, `res`, `macro` (a macro call, [[proc]], [[.if]] ...), `include` or `rep`; `others` is `-` or `.rodata:9,.data:8`; `first-bytes` up to 16 bytes, `??` for linker bytes.
- `R`: one per instruction, data line, label or section switch the line expands to (depth 0: the line itself), `-` for offset and bytes when it makes none.

```text
$ nklist --tsv tests/nklist/small.asm | grep -P '^S\t30\t'
S	30	insn	.text	5f	5	-	B83C000000
```

## See also

- [[Lite XL - Machine Code and Macros]]
- [[Building with nkbuild]]
- [[nklint]]
