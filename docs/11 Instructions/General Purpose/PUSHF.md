---
tags: [instruction, group/stack, group/flags]
aliases: [POPF, PUSHFQ, POPFQ]
---
# PUSHF

`pushf` pushes the RFLAGS register onto the stack; `popf` pops the stack into RFLAGS. In 64-bit mode both work on 8 bytes, and `pushfq`/`popfq` are the explicit names for the same instructions.

**Forms:** `pushf` = `pushfq` (`9C`) · `popf` = `popfq` (`9D`) · `pushfw`/`popfw` (`66 9C`/`66 9D`, 16-bit) · **Extension:** base

## Operation
```text
pushfq:  rsp -= 8; qword [rsp] = RFLAGS with RF (bit 16) and VM (bit 17) cleared
popfq:   RFLAGS = qword [rsp] for the bits user code may change; rsp += 8
```
In user mode (CPL 3, IOPL 0), `popf` changes **CF, PF, AF, ZF, SF, TF, DF, OF, AC, ID** and the NT bit. It silently ignores IF and IOPL: no fault, no change. VM, VIF, VIP and RF are never loaded by `popf`.

## Flags
`pushf`: not affected. `popf`: loaded from the stack as described above.

## Examples
Read the flags into a register (the only way to see them all at once):
```nasm
    mov eax, 5
    cmp eax, 7
    pushfq
    pop rbx                 ; rbx = 0x293 = CF, AF, SF, IF and the always-1 bit 1
```
Checked on this machine: `0x293`. Decode it with the bit table in [[Flags Register]].

Set the trap flag: the CPU raises a debug exception after the next instruction, which Linux delivers as `SIGTRAP`:
```nasm
    pushfq
    or qword [rsp], 1 << 8  ; TF
    popfq
    nop                     ; SIGTRAP after this; the shell prints "Trace/breakpoint trap"
```

Set the alignment-check flag: Linux enables alignment checking (CR0.AM), so with AC = 1 a misaligned access raises `SIGBUS`:
```nasm
    pushfq
    or qword [rsp], 1 << 18 ; AC
    popfq
    mov eax, [v+1]          ; misaligned 4-byte load -> SIGBUS ("Bus error", exit status 135)
```

Test for CPUID support by toggling the ID flag (bit 21). Every x86-64 CPU has CPUID, so this is a 32-bit-era check, shown because it is a common question:
```nasm
    pushfq
    pop rax
    mov rbx, rax
    xor rax, 1 << 21
    push rax
    popfq
    pushfq
    pop rax
    xor rax, rbx            ; rax = 0x200000: the bit could be changed
```

## Notes
- Trying to clear IF: `and qword [rsp], ~(1<<9)` / `popfq` / `pushfq` reads back `0x202` on this machine: IF is still set, and nothing faulted. Use [[Privileged Instructions]] (`cli`) to see what actually faults.
- `popf` is slow (microcoded, tens of cycles on many cores), because it can change TF, AC and DF. Save and restore only the bits you need: `lahf`/`sahf` for the arithmetic flags, `setc`/`bt` for one flag. See [[LAHF]].
- Saving flags around code that destroys them: `pushfq` … `popfq`. This is how you preserve CF across a call, for example in a multi-precision loop that calls a helper.
- The direction flag must be clear (DF = 0) at every function call and return under the System V ABI; `popf` of a value with DF set breaks libc's `memcpy`. See [[CLD]].
- `pushf`/`popf` move `rsp` by 8, which affects [[Stack Alignment]] like any push.

## See also
- [[Flags Register]]: every bit
- [[LAHF]] (SAHF): only the low byte, fast
- [[CLC]], [[CLD]]: change single flags
- [[PUSH]], [[POP]]
- [[CPU Feature Detection]]
