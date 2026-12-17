---
tags: [concept, macros, registers]
---
# Clobbered Registers

A register is **clobbered** by a macro when its value after the macro is not what it was before. Every nasmkit macro clobbers some registers. This note lists them per macro family, so you know where to keep values that must survive.

The short version: **`rbx`, `rbp`, `r12`, `r13`, `r14`, `r15` and `rsp` survive every nasmkit macro.** Anything else may not. The flags survive only the few macros that emit no instructions (block ends like `.endif`, data like [[cstr]]) and the [[test.inc]] checks.

## Per family

| Family | Macros | Clobbers | Preserves |
|---|---|---|---|
| system calls | [[sys]], every `sys_*`, [[alloc_pages]] | `rax` (result), `rcx`, `r11`, and each **argument register used**: `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` in that order | every other register |
| literal output | [[print_lit]], [[eprint_lit]], [[print_nl]] | `rax`, `rcx`, `r11`, `rdi`, `rsi`, `rdx` (a `write` call) | everything else |
| constant terminal output | [[term_clear]], [[term_home]], [[term_clear_line]], [[term_clear_eol]], [[term_hide_cursor]], [[term_show_cursor]], [[term_reset]], [[term_bold]], [[term_dim]], [[term_underline]], [[term_reverse]], [[term_alt_screen]], [[term_main_screen]], [[term_fg]], [[term_bg]], [[term_fg_bright]], [[term_bg_bright]] | same as `print_lit` | everything else |
| io routines | [[print_udec]], [[eprint_udec]], [[print_sdec]], [[eprint_sdec]], [[print_hex]], [[print_cstr]], [[eprint_cstr]], [[strlen]], [[parse_udec]], [[eprint_errno]] | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` | `rbx`, `rbp`, `r12`–`r15`, `rsp`, `xmm` registers |
| formatted output | [[print]], [[eprint]], [[fprint]], [[sprint]] | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`, **`xmm0`–`xmm7`** | `rbx`, `rbp`, `r12`–`r15`, `rsp`, `xmm8`–`xmm15` |
| string routines | [[str_eq]], [[str_cmp]], [[str_starts]], [[str_ends]], [[str_copy]], [[str_cat]], [[str_chr]], [[str_find]], [[str_upper]], [[str_lower]], [[str_trim]], [[next_token]], [[parse_sdec]], [[parse_hex]], [[mem_copy]], [[mem_set]], [[mem_eq]] | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` | `rbx`, `rbp`, `r12`–`r15`, `rsp`, `xmm` registers |
| CPU features | [[cpu_has]], [[cpu_require]], [[cpu_name]] | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` | `rbx`, `rbp`, `r12`–`r15`, `rsp`, `xmm` and `ymm` registers |
| file routines | [[read_file]], [[free_file]], [[write_file]], [[next_line]], [[reader_init]], [[read_line]] | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` | `rbx`, `rbp`, `r12`–`r15`, `rsp`, `xmm` registers |
| terminal routines | [[term_goto]], [[term_sgr]], [[term_raw]], [[term_restore]], `term_cleanup`, [[read_key]] | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` | `rbx`, `rbp`, `r12`–`r15`, `rsp` |
| other library layers | the macros of [[dir.inc]], [[heap.inc]], [[vec.inc]], [[map.inc]], [[buf.inc]], [[opts.inc]], [[spawn.inc]], [[net.inc]], [[thread.inc]], [[time.inc]], [[random.inc]], [[args.inc]], [[hash.inc]] (xxh64), [[utf8_decode]], [[char_width]], [[str_width]], [[fmt_size]], [[errno_str]], [[is_tty]] | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` | `rbx`, `rbp`, `r12`–`r15`, `rsp`, `xmm` registers |
| library calls that use vector registers | [[mem_chr]], [[mem_rchr]] (also `xmm0`, `xmm1`); [[mem_find]], [[mem_find_nocase]], [[mem_count]], [[buf_print]] (also `xmm0`–`xmm7`); [[ini_load]], [[ini_parse]] (also `xmm0`–`xmm8`); [[rand_double]] (also `xmm0`, `xmm1`); the `sha256` macros and every [[regex.inc]] macro (also the `xmm` registers) | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` and those vector registers (`ymm` too on AVX2 CPUs) | `rbx`, `rbp`, `r12`–`r15`, `rsp` |
| C libraries | the [[ncurses.inc]] helpers, the [[game.inc]] macros | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`, the `xmm` registers | `rbx`, `rbp`, `r12`–`r15`, `rsp` |
| keep everything | [[dump_regs]], [[expect_eq]] and the other [[test.inc]] checks | nothing, flags included | all |
| error checks | [[jerr]], [[or_die]] (when it does not exit) | flags only | all registers |
| no return | [[die]], [[fail]], `quit`, [[sys_exit]] | — (the program ends) | — |
| C calls | [[ccall]], [[ccall_raw]], [[g_signal_connect]] | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`, **all `xmm` registers** | `rbx`, `rbp`, `r12`–`r15`, `rsp` |
| C calls with doubles | [[ccallf]] | as `ccall`; `r11` is also used as scratch while loading the doubles | `rbx`, `rbp`, `r12`–`r15`, `rsp` |
| function frame | [[cfunc]], [[cret]] | `cfunc` sets `rbp` to the frame; `cret` restores `rbx`, `rbp`, `r12`–`r15` to the caller's values | — |
| procedures | [[proc]], [[endproc]], [[uses]], [[local]], [[return]] | `proc` sets `rbp`/`rsp` to the new frame (restored by `endproc`); [[return]] `VALUE` sets `rax`; `local` emits no code | all argument registers, and the [[uses]] registers for the caller |
| calling procs | [[invoke]] | same as [[ccall]] (it **is** `ccall`) | `rbx`, `rbp`, `r12`–`r15`, `rsp` |
| control flow | [[if\|.if]], [[elseif\|.elseif]], [[while\|.while]], [[until\|.until]], [[break\|.break]], [[continue\|.continue]] with a condition | **flags only** (`cmp`/`test`) | every register |
| block ends | [[else\|.else]], [[endif\|.endif]], [[endw\|.endw]], [[repeat\|.repeat]] | nothing (jumps and labels) | everything, flags included |
| data | [[cstr]] | nothing: it only defines data | all |

"Result registers" are part of the clobber list: `rax` for every call that returns something, plus `rdx` for [[read_file]] (size), [[parse_udec]] (end pointer), [[next_line]] and [[read_line]] (length), and `rcx` for `next_line` and `read_line` (had a newline). Their notes say exactly what each register holds afterwards.

Library routines follow the C convention (System V), so every family that calls them clobbers the whole caller-saved set, even when a particular routine happens to leave some register alone today. Code that relies on such accidents breaks when the library changes. Assume the full list.

## The pitfalls

**`rax` after any output.** Every printing macro is a `write` or calls one, and the result lands in `rax`:

```nasm
    mov rax, 42
    print_lit "answer: "        ; rax = 8 now
    print_udec rax              ; prints 8
```

**`rdx` after `print_lit`.** `print_lit` is a `write(fd, buf, len)`, so `rdx` = the literal's length afterwards. A length kept in `rdx` is silently replaced:

```nasm
    lea rbx, [name]             ; rbx is safe across macros
    mov rdx, name_len           ; rdx is NOT: print_lit overwrites it
    print_lit "Your name, as stored on this system, is: "
    sys_write STDOUT, rbx, rdx  ; writes 41 bytes from name: garbage
```

The full program and its output are in [[Troubleshooting#Garbage after print_lit (rdx clobbered)]].

**`rcx` as a loop counter.** The `syscall` instruction itself puts the return address into `rcx`. A `loop` instruction, or any `rcx` counter, around a macro never ends or ends at once. Count in `rbx` or `r12`–`r15`.

**`rsi`/`rdi` as string pointers.** `rep movsb` style code keeps pointers in `rsi` and `rdi`; any macro in between destroys them.

**`r10`, `r8`, `r9` in syscalls.** Four-to-six-argument calls (`sys_mmap`, `sys_sendto`, `sys_setsockopt`, ...) overwrite them. Short syscalls do not, but do not rely on that; it changes if you switch to another macro.

**`xmm` registers across C calls.** C functions may change every `xmm` register. A double computed before a `ccall` must be kept in memory (`movsd [tmp], xmm0`), not in `xmm8`.

**Flags.** No macro preserves the flags. Compare and branch *after* the macro, not before.

## Where to keep your values

| Value lives... | Use |
|---|---|
| across macros and C calls, in `_start` code | `rbx`, `rbp`, `r12`–`r15` freely: nothing calls you, so there is nobody to preserve them for |
| across macros and C calls, in `main` or a callback | the same registers, but they must be saved and restored: [[cfunc]] / [[cret]] do that |
| longer, or more than six values | `.bss` variables: `mov [count], rax` ... `print_udec qword [count]` |
| between two instructions with no macro in between | any register |

## Checking at build time

[[nklint]] (run by nkbuild on every build) points at the lines that read a register after a macro changed it, including inside `.if` branches and loops. Its knowledge comes from the "Clobbers" line of each macro's note (the table above is a summary of them); a macro without a note, and a plain `call` or `syscall`, count as clobbering `rax`, `rcx`, `rdx`, `rsi`, `rdi` and `r8`–`r11`. `python3 -I tools/nklint --explain NAME` shows what it believes about one macro.

## Checking with gdb

`info registers` right after a macro shows what it left behind. After `print_lit "6 * 7 = "` (8 bytes):

```text
rax            0x8                 8
rcx            0x40102f            4198447
rdx            0x8                 8
rsi            0x402011            4202513
rdi            0x1                 1
r11            0x202               514
```

`rcx` holds the return address and `r11` the flags saved by `syscall`. See [[Debugging with edb and gdb#What the registers show after a system call]].

## See also
- [[Registers and Calling Conventions]]
- [[How Macro Arguments Are Passed]]
- [[Stack Alignment]]
- [[Troubleshooting]]
