---
tags: [nasm, reference]
---
# GAS vs NASM Syntax

Most x86-64 assembly you will read online, in compiler output, in `objdump` and in gdb is in **AT&T syntax**, the default of the GNU assembler (GAS). NASM uses **Intel syntax**, with a few NASM-specific rules on top. This note shows how to read one in terms of the other, how to make the GNU tools speak Intel syntax, and how to turn `gcc -S` output into a NASM source that assembles.

## The main differences

| Topic | AT&T (GAS default) | NASM |
|---|---|---|
| operand order | `source, destination`: `movq %rsi, %rax` | `destination, source`: `mov rax, rsi` |
| register names | `%` prefix: `%rax` | bare: `rax` |
| immediates | `$` prefix: `$42`, `$msg` (address) | bare: `42`, `msg` |
| operand size | suffix on the mnemonic: `b w l q` (`movl`, `addq`) | implied by a register, or a keyword on memory: `dword [x]` |
| memory operand | `disp(base, index, scale)`: `-8(%rbp)`, `(%rax,%rdi,8)` | `[base + index*scale + disp]`: `[rbp-8]`, `[rax+rdi*8]` |
| RIP-relative | `table(%rip)` | `[rel table]`, or `[table]` under `default rel` |
| memory vs address | `msg` = contents, `$msg` = address | `[msg]` = contents, `msg` = address |
| indirect jump/call | `jmp *%rax`, `call *8(%rbx)` | `jmp rax`, `call [rbx+8]` |
| comments | `#` (and `/* */`) | `;` |
| sign/zero extension | `movzbl`, `movsbq`, `movslq`, `cltq`, `cqto` | `movzx eax, byte […]`, `movsx rax, byte […]`, `movsxd`, `cdqe`, `cqo` |
| 64-bit immediate move | `movabs $0x1122334455667788, %rax` | `mov rax, 0x1122334455667788` |
| far/segment | `%fs:0x28` | `[fs:0x28]` |

The same loop body in both syntaxes (from `gcc -O1 -S`):

```text
AT&T                                 NASM
movq    (%rax), %rdx                 mov     rdx, qword [rax]
leaq    (%rdx,%rdx,2), %rdx          lea     rdx, [rdx+rdx*2]
addq    %rdx, %rcx                   add     rcx, rdx
addq    $8, %rax                     add     rax, 8
cmpq    %rsi, %rax                   cmp     rax, rsi
leaq    table(%rip), %rax            lea     rax, [rel table]
movl    $0, %ecx                     mov     ecx, 0
```

Watch the order in `cmp`: AT&T `cmpq %rsi, %rax` compares `rax` **with** `rsi` (it computes `rax - rsi`), exactly like NASM `cmp rax, rsi`, so a following `jl` means "rax < rsi" in both. Reading AT&T `cmp` left-to-right is the most common source of inverted conditions.

### Mnemonic differences

| AT&T | Intel / NASM |
|---|---|
| `movzbl`, `movzwl`, `movzbq`… | [[MOVZX]] |
| `movsbl`, `movswq`, `movslq`… | [[MOVSX]], [[MOVSXD]] |
| `cbtw`, `cwtl`, `cltq` | `cbw`, `cwde`, `cdqe` ([[CDQE]]) |
| `cwtd`, `cltd`, `cqto` | `cwd`, `cdq`, `cqo` ([[CQO]]) |
| `movabsq` | `mov` with a 64-bit immediate or `moffs` |
| `lcall`, `ljmp`, `lret` | `call far`, `jmp far`, `retf` |
| `movsd` (string, with `l` suffix: `movsl`) | `movsd` is the **SSE** move in NASM; the string dword move is also `movsd` with no operands ([[MOVSD]], [[MOVS]]) |

## Directives

| GAS | NASM |
|---|---|
| `.text`, `.data`, `.bss`, `.section .rodata` | `section .text` … |
| `.globl name` | `global name` |
| `.type name, @function` / `@object` | `global name:function` / `:data` |
| `.size name, .-name` | `global name:function (name.end - name)` |
| `.extern name` (optional in GAS) | `extern name` (required) |
| `.byte`, `.word`/`.short`, `.long`/`.int`, `.quad` | `db`, `dw`, `dd`, `dq` |
| `.ascii "x"` / `.asciz "x"` / `.string "x"` | `db "x"` / `db "x", 0` |
| `.zero N`, `.skip N`, `.space N` | `times N db 0`, or `resb N` in `.bss` |
| `.align N` (bytes on x86), `.p2align K` | `align N`, `align 1<<K` |
| `.comm name, size, align` | `common name size:align` |
| `.lcomm name, size` | `name: resb size` in `.bss` |
| `.equ name, v` / `.set name, v` / `name = v` | `name equ v` (constant) or `%assign` |
| `.include "f"` | `%include "f"` |
| `.macro` … `.endm` | `%macro` … `%endmacro` |
| `.rept N` … `.endr` | `%rep N` … `%endrep` |
| `.L3:` (assembler-local label) | `.L3:` works in NASM as a local label of the previous label |
| `1:` … `jmp 1b` / `1f` (numeric local labels) | no equivalent; use `.name` labels or `%%name` in macros |
| `.intel_syntax noprefix` | (NASM is always Intel syntax) |

## Making the GNU tools use Intel syntax

| Tool | Option |
|---|---|
| gcc / clang | `gcc -S -masm=intel file.c` |
| objdump | `objdump -d -M intel prog` (add `-r` for relocations, `--no-show-raw-insn` for no bytes) |
| gdb | `set disassembly-flavor intel` (put it in `~/.gdbinit`) |
| GAS itself | `.intel_syntax noprefix` at the top of a `.s` file |

Intel output from GNU tools is still not NASM syntax: it writes `QWORD PTR [rax]`, `OFFSET FLAT:label`, `label[rip]` and `rip+0x2ff4`.

## Reading compiler and objdump output

`objdump -d -M intel` on a nasmkit program built by nkbuild:

```text
0000000000401000 <sum_table>:
  401000:	test   rdi,rdi
  401003:	jle    40102c <sum_table.L4>
  401005:	lea    rax,[rip+0x2ff4]        # 404000 <table>
  40100c:	lea    rsi,[rax+rdi*8]
  401010:	mov    ecx,0x0
```

The same with the default AT&T syntax:

```text
  401005:	lea    0x2ff4(%rip),%rax        # 404000 <table>
  40100c:	lea    (%rax,%rdi,8),%rsi
  401010:	mov    $0x0,%ecx
```

Local labels appear with their full names (`sum_table.L4`), because NASM keeps them in the symbol table ([[Labels and Symbols#Local labels]]).

## Translating gcc output into NASM

Take a C function:

```c
long table[4] = {10, 20, 30, 40};
long sum_table(long n) {
    long s = 0;
    for (long i = 0; i < n; i++) s += table[i] * 3;
    return s;
}
```

`gcc -O1 -S -fno-asynchronous-unwind-tables -masm=intel -o - sum.c` (GCC on this Debian system puts symbol names in quotes):

```text
	.intel_syntax noprefix
	.text
	.globl	"sum_table"
	.type	"sum_table", @function
"sum_table":
	test	rdi, rdi
	jle	.L4
	lea	rax, "table"[rip]
	lea	rsi, [rax+rdi*8]
	mov	ecx, 0
.L3:
	mov	rdx, QWORD PTR [rax]
	lea	rdx, [rdx+rdx*2]
	add	rcx, rdx
	add	rax, 8
	cmp	rax, rsi
	jne	.L3
.L1:
	mov	rax, rcx
	ret
.L4:
	mov	ecx, 0
	jmp	.L1
	.size	"sum_table", .-"sum_table"
	.globl	"table"
	.data
	.align 32
	.type	"table", @object
	.size	"table", 32
"table":
	.quad	10
	.quad	20
	.quad	30
	.quad	40
```

The rules, applied line by line:

1. Delete `.intel_syntax`, `.file`, `.ident`, `.cfi_*` and `.section .note.GNU-stack` lines (`-fno-asynchronous-unwind-tables` already drops most `.cfi_*`).
2. Remove the quotes around names.
3. `.text`/`.data` → `section .text`/`section .data`; `.globl` + `.type` → `global name:function` or `:data`; drop `.size` or turn it into a size on `global`.
4. `QWORD PTR [x]` → `qword [x]`; `DWORD PTR` → `dword`, etc. Drop `PTR` everywhere.
5. `name[rip]` → `[rel name]` (or `[name]` with `default rel`); `OFFSET FLAT:name` → `name`.
6. Data directives: `.quad` → `dq`, `.long` → `dd`, `.string` → `db "…", 0`, `.align 32` → `align 32, db 0`.
7. `.L3` labels can stay: in NASM they become local labels of `sum_table`.
8. Calls to libc: `call printf@PLT` → `call printf wrt ..plt` (PIE) or `call printf` (nasmkit's non-PIE builds), plus `extern printf`.

The result, with a `_start` that calls it:

```nasm
; fromgcc.asm - gcc -O1 -masm=intel output for sum_table(), translated to NASM
%include "io.inc"                       ; also sets default rel

section .data
        align 32, db 0                  ; .align 32
table:  dq 10, 20, 30, 40               ; .quad 10 / .quad 20 / ...

section .text
global sum_table:function               ; .globl + .type @function
sum_table:
        test    rdi, rdi
        jle     .L4
        lea     rax, [table]            ; was: lea rax, "table"[rip]
        lea     rsi, [rax+rdi*8]
        mov     ecx, 0
.L3:
        mov     rdx, qword [rax]        ; was: QWORD PTR [rax]
        lea     rdx, [rdx+rdx*2]
        add     rcx, rdx
        add     rax, 8
        cmp     rax, rsi
        jne     .L3
.L1:
        mov     rax, rcx
        ret
.L4:
        mov     ecx, 0
        jmp     .L1

global _start
_start:
        mov     edi, 4
        call    sum_table
        print_udec rax                  ; (10+20+30+40)*3 = 300
        print_nl
        sys_exit 0
```
```text
300
```

Compiler output is a good way to learn idioms: here `lea rdx, [rdx+rdx*2]` multiplies by 3 ([[LEA]]), and the loop runs on a pointer rather than an index.

## Writing GAS-friendly habits in NASM

- `%use masm` makes NASM accept `ptr`, `offset` and `flat` (see [[Include Files and Search Paths#Standard macro packages]]), which helps when pasting MASM-style code. It does not accept AT&T syntax.
- There is no automatic converter shipped with NASM. For small pieces, convert by hand with the tables above; for whole files, `objconv` (Agner Fog) can disassemble an object file into NASM syntax.

## See also
- [[NASM Syntax Basics]]
- [[Effective Addresses]]
- [[Operand Sizes and Zero Extension]]
- [[Output Format ELF64]]
- [[Debugging with edb and gdb]]
- [[x86-64 Instruction Set]]
