---
tags: [macro, layer/proc]
layer: "[[proc.inc]]"
---
# proc

Start a function with named arguments. Together with [[endproc]] it writes the prologue and epilogue for you, stores the register arguments in the stack frame so you can refer to them by name, and makes the function a normal C-ABI function that anything can call.

## Syntax
```nasm
proc NAME [, ARG1, ARG2, ... ARG6]
    [uses REG, ...]
    [local NAME, NAME:BYTES, ...]
    ...
    [return VALUE]
endproc
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | the function's label: what you `invoke` or `call` | an identifier; add `global NAME` yourself to export it |
| `ARG1`…`ARG6` | names for the arguments, in order | identifiers, at most 6 |

Argument *n* arrives in the System V register for position *n* (`rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`) and is stored at `[rbp-8]`, `[rbp-16]`, …. Inside the proc, the name **means that address**: `[a]` is the value, `qword [a]` the same with a size, `lea rdi, [a]` its address.

## Result
- Emits `NAME:`, then `push rbp` / `mov rbp, rsp` / `sub rsp, FRAME`, then one `mov [rbp-8*n], reg` per argument.
- `FRAME` is the space for arguments and [[local]] variables, rounded up to 16 bytes. It is computed at [[endproc]], so locals can be declared anywhere in the proc.
- The argument registers still hold the arguments after the prologue; the names are an extra, stable copy.

## Registers
- **Clobbers:** `rbp`, `rsp` (the new frame; restored by [[endproc]]), the flags
- **Preserves:** every other register, including the argument registers

## Example
```nasm
; sum3.asm - a proc with named arguments
%include "proc.inc"
%include "io.inc"

section .text
global _start

proc sum3, a, b, c
    mov rax, [a]
    add rax, [b]
    add rax, [c]
endproc                         ; rax = a + b + c

_start:
    invoke sum3, 10, 20, 12
    print_udec rax
    print_nl
    sys_exit 0
```
```text
42
```

## Notes
- **The C calling convention, both ways.** A proc reads its arguments from the System V registers and returns in `rax`, so it can be called with [[invoke]], [[ccall]], a plain `call` after loading registers, **or by C**: `tests/proc_c_test.asm` passes a proc to libc's `qsort` as its comparator. As in C, a proc must keep `rbx`, `rbp`, `r12`–`r15` intact: declare the ones it changes with [[uses]].
- **Names are text macros.** `a` above is `%define`d as `rbp - 8` until [[endproc]] removes it again, so the same name can be used in every proc, and a global label with that name works again after `endproc`. While the proc is open, the name hides a label of the same name.
- **An argument cannot be named after an instruction** that the structured macros write into the code (`cmp`, `test`, `mov`, `jmp`, `call` and about 30 more): `proc sort, v, cmp` stops with `fatal: proc argument cmp is an instruction name: pick another name`. Inside the proc the name becomes `rbp - 16`, so `.if` (which writes a `cmp`) would turn into nonsense. The same holds for `local`.
- **An argument cannot be named after a register.** `proc f, rax` stops the build with `fatal: proc argument rax is a register name: pick another name` (every later `rax` would otherwise become `rbp - 8`).
- **Nor after an operand size:** `byte`, `word`, `dword`, `qword`, `tword`, `oword`, `yword`, `zword`. `proc first_byte, byte` stops with `fatal: proc argument byte is an operand size word: pick another name (inside the proc it would break every 'byte [...]')`: `movzx eax, byte [rdi]` would become `movzx eax, rbp - 8 [rdi]`, and `.if qword [x] == 0` would break the same way, with error messages that point nowhere near the cause. (`local` does not check this yet: do not name a local `byte` either.) A name that is already a `%define` is not detected: avoid it, or everything mentioning it changes inside the proc.
- **At most 6 arguments**, all integers or pointers. A proc called from C with more arguments, or with `double` arguments (in `xmm0`…), must read those itself: stack arguments start at `[rbp+16]`.
- **Stack alignment.** On entry to the body, `rsp` is 16-byte aligned if the caller followed the ABI; [[uses]] pushes may change that. [[invoke]] and [[ccall]] align the stack themselves, so calls made with them are always correct. A raw `call` into C from a proc must align it first (see [[Stack Alignment]]).
- No proc inside a proc: `fatal: proc inside a proc: close the previous one with endproc`.

## Under the hood
What `proc demo, x, y` with `uses rbx` and `local total` produces (`objdump -d -M intel`):
```nasm
; frame.asm - what proc, local, uses and endproc generate
%include "proc.inc"

section .text
global _start

proc demo, x, y
    uses rbx
    local total
    mov rbx, [x]
    add rbx, [y]
    mov [total], rbx
    return [total]
endproc

_start:
    invoke demo, 3, 4
    mov rdi, rax
    mov eax, 60
    syscall
```
```text
demo:
  push   rbp
  mov    rbp,rsp
  sub    rsp,0x20                       ; 3 slots of 8, rounded up to 32
  mov    QWORD PTR [rbp-0x8],rdi        ; x
  mov    QWORD PTR [rbp-0x10],rsi       ; y
  push   rbx                            ; uses rbx
  mov    rbx,QWORD PTR [rbp-0x8]
  add    rbx,QWORD PTR [rbp-0x10]
  mov    QWORD PTR [rbp-0x18],rbx       ; total
  mov    rax,QWORD PTR [rbp-0x18]       ; return [total]
  jmp    ..@nkproc1_exit
..@nkproc1_exit:
  pop    rbx
  leave
  ret
```
The program exits with status 7 (3 + 4).

## See also
- [[endproc]], [[local]], [[uses]], [[return]], [[invoke]]
- [[proc.inc]]: the layer and its pitfalls
- [[Registers and Calling Conventions]], [[Stack Alignment]]
- [[cfunc]] / [[cret]]: the older, simpler prologue in [[ccall.inc]]
- [[ENTER]], [[LEAVE]], [[CALL]], [[RET]]: the instructions underneath
- [[Recipe - Structured Programs with proc]]
