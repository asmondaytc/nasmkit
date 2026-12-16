---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_ioctl

Send a device-specific control request to a file descriptor. Mostly used with terminals: read the window size, get and set terminal modes.

**Syscall:** number 16 (`SYS_ioctl`) · `man 2 ioctl`, `man 2 ioctl_tty` · `int ioctl(int fd, unsigned long request, ...);`

## Syntax
```nasm
sys_ioctl FD, REQUEST, ARG
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | descriptor of the device (terminal, etc.) | register, immediate, `qword [mem]` |
| `REQUEST` | request code, for example `TIOCGWINSZ` (0x5413), `TCGETS` (0x5401), `TCSETS` (0x5402) | immediate |
| `ARG` | usually the address of a struct the request reads or fills; for some requests an integer | label, register, immediate |

The request codes are not defined in `syscalls.inc`; define the ones you use (see `man 2 ioctl_tty` or `/usr/include/asm-generic/ioctls.h`).

## Result
- `rax` = 0 (or a request-specific value) on success.
- `rax` = `-errno` on failure: `-ENOTTY` (25, `FD` is not a terminal, or the request does not apply to this kind of file), `-EBADF` (9), `-EINVAL` (22, unknown request or bad argument), `-EFAULT` (14). See [[Error Handling]]. `ENOTTY` is not defined in `syscalls.inc`, and [[eprint_errno]] prints "Unknown error" for it.

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Print the terminal size, using `TIOCGWINSZ` and `struct winsize { u16 ws_row, ws_col, ws_xpixel, ws_ypixel }`:

```nasm
%include "io.inc"

%define TIOCGWINSZ 0x5413       ; struct winsize { u16 rows, cols, xpix, ypix }

section .bss
ws: resw 4

section .text
global _start
_start:
    sys_ioctl STDOUT, TIOCGWINSZ, ws
    jerr .notty
    print_lit "terminal: "
    movzx eax, word [ws + 2]    ; ws_col
    print_udec rax
    print_lit " columns x "
    movzx eax, word [ws]        ; ws_row
    print_udec rax
    print_lit " rows", 10
    sys_exit 0
.notty:                         ; -ENOTTY (-25) when stdout is a file or pipe
    mov r15, rax                ; save: eprint_lit overwrites rax
    eprint_lit "stdout is not a terminal, rax = "
    eprint_sdec r15
    eprint_lit 10
    sys_exit 1
```
In a 100×30 terminal:
```text
terminal: 100 columns x 30 rows
```
With output redirected (`./build/sys_ioctl > file`), stdout is no longer a terminal:
```text
stdout is not a terminal, rax = -25
```

## Notes
- **`-ENOTTY` is the usual way to ask "is this a terminal?"** That is how C's `isatty()` works: try a terminal ioctl and check for failure.
- The struct size and field widths depend on the request: `winsize` uses 16-bit fields, so read them with `movzx eax, word [...]`.
- For raw keyboard input you do not need to call `TCGETS`/`TCSETS` yourself: [[term_raw]] and [[term_restore]] do it.
- Get request numbers right: a wrong number may do something else entirely on some device types.

## Under the hood
```nasm
    ; sys_ioctl STDOUT, TIOCGWINSZ, ws  expands to:
    sys SYS_ioctl, 1, 0x5413, ws
```

## See also
- [[term_raw]], [[term_restore]]: terminal modes through `TCGETS`/`TCSETS`
- [[sys_fcntl]]: generic descriptor flags
- [[term_ansi.inc]]
- [[Recipe - Interactive Terminal Program]]
