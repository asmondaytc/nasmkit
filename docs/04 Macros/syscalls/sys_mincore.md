---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_mincore

Find out which pages of a mapped range are currently in memory (resident), one byte per page.

**Syscall:** number 27 (`SYS_mincore`) · `man 2 mincore` · `int mincore(void *addr, size_t length, unsigned char *vec);`

## Syntax
```nasm
sys_mincore ADDR, LEN, VEC
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | start of the range; **must be page aligned** | register, label |
| `LEN` | length in bytes | register, immediate |
| `VEC` | address of a byte array with one entry per page: `(LEN + 4095) / 4096` bytes | label, register |

## Result
- `rax` = 0 and `VEC` filled: bit 0 of each byte is 1 if that page is resident. The other bits are undefined; mask them off.
- `rax` = `-ENOMEM` (12) if part of the range is not mapped, `-EINVAL` (22) if `ADDR` is not page aligned, `-EFAULT` (14) for a bad `VEC`. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Touch two of four fresh pages, then ask which are resident:

```nasm
%include "io.inc"

section .bss
vec: resb 4                         ; one byte per page

section .text
global _start
_start:
    alloc_pages 4 * 4096
    or_die "mmap"
    mov rbx, rax
    mov byte [rbx], 1               ; touch pages 0 and 2
    mov byte [rbx + 2 * 4096], 1
    sys_mincore rbx, 4 * 4096, vec
    or_die "mincore"
    print_lit "resident pages: "
    xor r12d, r12d
.next:
    movzx eax, byte [vec + r12]
    and eax, 1                      ; bit 0 = page is in memory
    print_udec rax
    inc r12
    cmp r12, 4
    jb .next
    print_nl
    sys_munmap rbx, 4 * 4096
    sys_mincore rbx, 4096, vec      ; no longer mapped
    mov r15, rax
    print_lit "after munmap: "
    print_sdec r15
    print_lit "  (-ENOMEM)", 10
    sys_exit 0
```
```text
resident pages: 1010
after munmap: -12  (-ENOMEM)
```

## Notes
- **Fresh anonymous memory is not resident** until it is first touched: the kernel only reserves the addresses. That is why `alloc_pages` of a large size is fast.
- The answer can be out of date by the time you read it; use it for statistics and decisions that tolerate that.
- `-ENOMEM` makes `mincore` a cheap "is this address mapped?" test that cannot crash, unlike reading the address.
- Pages swapped out count as not resident.

## Under the hood
```nasm
    ; sys_mincore rbx, 16384, vec  expands to:
    sys SYS_mincore, rbx, 16384, vec
```

## See also
- [[sys_mmap]], [[alloc_pages]], [[sys_munmap]]
- [[sys_madvise]]
- [[Memory Constants]]
