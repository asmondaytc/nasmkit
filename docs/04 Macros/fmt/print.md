---
tags: [macro, layer/fmt]
layer: "[[fmt.inc]]"
---
# print

Format text and numbers, like C's `printf`, and write the result to stdout in one go.

## Syntax
```nasm
print FMT [, ARG1 ... ARG10]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FMT` | the format: text with `%` conversions and `\` escapes | a string literal (`"..."`, `'...'` or `` `...` ``), or the label/register of a NUL-terminated string |
| `ARG1`… | one 64-bit value per conversion, in order (`%S` takes two) | register, immediate (signed 32-bit range), label, `qword [mem]` |

At most 10 arguments. They may be in any registers, including `rdi`, `rsi`, `rdx`, `rcx` and `r11` that the macro itself uses: every value is pushed before a register is changed. As with every nasmkit macro, arguments must be 64 bits wide and may not use `rsp` (see [[How Macro Arguments Are Passed]]); an `xmm` register is not accepted directly, see *Doubles* below.

### Conversions
| Conversion | Argument | Prints |
|---|---|---|
| `%d`, `%i` | integer | signed decimal: `-42` |
| `%u` | integer | unsigned decimal: `-1` prints `18446744073709551615` |
| `%x`, `%X` | integer | hexadecimal, lower / upper case: `2a`, `2A` |
| `%o` | integer | octal |
| `%b` | integer | binary: `101010` (not in C) |
| `%p` | address | `0x` and lower-case hex: `0x402000` |
| `%c` | integer | one character (the low byte) |
| `%s` | pointer | a NUL-terminated string; a null pointer prints `(null)` |
| `%S` | pointer, length | a string given as **two** arguments, address and byte count (not in C) |
| `%f` | double bits | fixed point, 6 decimals by default: `3.141593` |
| `%e` | double bits | scientific: `3.141593e+00` |
| `%%` | none | a percent sign |

Between `%` and the letter, in this order, as in C:

| Part | Meaning |
|---|---|
| flags `-` | left-align in the field (pad on the right) |
| flag `0` | pad numbers with zeros instead of spaces (after the sign); ignored with `-`, and for integers when a precision is given |
| flag `+` | always show a sign for `%d` and doubles: `+42` |
| flag ` ` (space) | a space where a `+` would go |
| width `12` | minimum field width; longer values are not cut |
| `.precision` | integers: minimum number of digits (`%.4d` → `0042`); `%s`/`%S`: at most this many bytes; doubles: number of decimals (at most 17) |

`%#x`, `*` widths, `%l`/`%ll` size letters and `%g` do not exist: every integer is 64 bits already. An unknown conversion is printed as it is (`%q` → `%q`).

### Escapes
The formatter understands `\n` (newline), `\t` (tab), `\r`, `\e` (escape, 27), `\\` (a backslash) and `\0` (a zero byte), so plain double-quoted NASM strings work. NASM's backquote strings (`` `...\n` ``) are also fine: NASM has already turned the escapes into bytes. Any other `\x` prints `x`.

## Result
- The text is written to stdout (fd 1).
- `rax` = number of bytes written, or `-errno` if a `write` failed (for example `-EPIPE` when the reader of a pipe has gone).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm7, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, xmm8–xmm15

## Example
```nasm
; print_basic.asm - print: integers, strings, widths, flags
%include "fmt.inc"

cstr name, "nasmkit"

section .text
global _start
_start:
    mov rbx, 42
    print "plain text, then a newline\n"
    print "%d %u %x %X %o %b\n", rbx, rbx, rbx, rbx, rbx, rbx
    print "negative: %d, as unsigned: %u\n", -5, -5
    print "[%6d] [%-6d] [%06d] [%+d] [% d] [%.4d]\n", rbx, rbx, rbx, rbx, rbx, rbx
    print "[%s] [%10s] [%-10s] [%.3s]\n", name, name, name, name
    print "char %c, address %p, 100%%\n", 'A', name
    sys_exit 0
```
```text
plain text, then a newline
42 42 2a 2A 52 101010
negative: -5, as unsigned: 18446744073709551611
[    42] [42    ] [000042] [+42] [ 42] [0042]
[nasmkit] [   nasmkit] [nasmkit   ] [nas]
char A, address 0x402000, 100%
```

### Doubles
A double is passed as its 64-bit pattern. Either point at it in memory with `qword [mem]`, or copy it out of an `xmm` register with `movq` first:

```nasm
; print_double.asm - doubles: from memory, or from an xmm register via movq
%include "fmt.inc"

section .data
pi:     dq 3.141592653589793
avogadro: dq 6.02214076e23
tiny:   dq -0.000123456

section .text
global _start
_start:
    print "%f %.2f %.0f %e\n", qword [pi], qword [pi], qword [pi], qword [pi]
    print "[%10.3f] [%-10.3f] [%010.3f] [%+.1f]\n", qword [pi], qword [pi], qword [pi], qword [pi]
    print "%e %.3e %f\n", qword [tiny], qword [tiny], qword [tiny]
    print "%.4e and %%f of it: %f\n", qword [avogadro], qword [avogadro]

    movsd xmm0, [pi]            ; a double computed in an xmm register:
    addsd xmm0, xmm0            ; 2 * pi
    movq rax, xmm0              ; copy its 64 bits to a general register
    print "2*pi = %.6f\n", rax
    sys_exit 0
```
```text
3.141593 3.14 3 3.141593e+00
[     3.142] [3.142     ] [000003.142] [+3.1]
-1.234560e-04 -1.235e-04 -0.000123
6.0221e+23 and %f of it: 6.022141e+23
2*pi = 6.283185
```

The last `%f` line shows the size limit: `%f` needs the integer part to fit in 63 bits, so values from 2⁶³ (about 9.2·10¹⁸) up are printed in `%e` form instead.

### Strings as pointer and length: %S
[[str_trim]], [[next_token]], [[next_line]] and [[read_line]] return a piece of a string as an address in `rax` and a length in `rdx`, without a terminating zero. `%S` prints exactly that:

```nasm
; print_strings.asm - %S prints pointer+length pairs (str_trim, next_token)
%include "fmt.inc"
%include "str.inc"

cstr line, "   key = value   "
cstr list, "red,green,,blue"
cstr comma, ","

section .bss
cursor: resq 1

section .text
global _start
_start:
    str_trim line               ; rax = first non-blank, rdx = length
    print "trimmed: [%S]\n", rax, rdx
    lea rax, [list]
    mov [cursor], rax
.next:
    next_token cursor, comma    ; rax = token, rdx = length; 0 at the end
    test rax, rax
    jz .done
    print "token: [%-6S] (%d bytes)\n", rax, rdx, rdx
    jmp .next
.done:
    sys_exit 0
```
```text
trimmed: [key = value]
token: [red   ] (3 bytes)
token: [green ] (5 bytes)
token: [blue  ] (4 bytes)
```

A width works on `%S` too (`%-6S` above). A precision cuts it: `%.3S`.

### Escapes, missing arguments, null strings
```nasm
; print_edge.asm - escapes, missing arguments, unknown conversions
%include "fmt.inc"

section .text
global _start
_start:
    print "tab:\t| backslash: \\ | 50%% done\n"
    print `backquote strings work too\n`
    print "one %d, two %d\n", 1          ; second argument missing
    print "unknown %q stays\n", 7
    print "null string: %s\n", 0
    sys_exit 0
```
```text
tab:	| backslash: \ | 50% done
backquote strings work too
one 1, two (missing arg)
unknown %q stays
null string: (null)
```

A conversion with no argument left prints `(missing arg)` instead of reading whatever is on the stack.

## Notes
- **One `write` per call** (one per 512 bytes of output for very long text). Nothing is held back in a buffer, so `print` output and [[print_lit]], [[print_udec]] or [[sys_write]] output always appear in the order the program wrote them, also through a pipe:

  ```nasm
  ; print_order.asm - print writes at once, so it mixes safely with print_lit
  %include "fmt.inc"

  section .text
  global _start
  _start:
      print_lit "1 print_lit", 10
      print "2 print %d\n", 2
      print_lit "3 print_lit", 10
      print "4 print %d\n", 4
      sys_exit 0
  ```
  Run as `./build/print_order | cat`:
  ```text
  1 print_lit
  2 print 2
  3 print_lit
  4 print 4
  ```

- **nan and infinity** print as `nan`, `inf`, `-inf`, and are padded with spaces even with the `0` flag, as in C: `print "[%08f] [%08f] [%08.2f]", ...` gives `[     nan] [    -inf] [-0001.50]` for NaN, −∞ and −1.5 (checked against the shell's `printf`).
- **Rounding is exactly C's.** `%f` and `%e` round the exact value of the double, ties to even, like glibc: `%.2f` of `0.125` is `0.12`, `%.1f` of `0.05` is `0.1` (the double is slightly above 0.05). `make test` checks about 2000 random integers and doubles against Python's `%` formatting, which follows C, on every run ([[Running the Tests]]).
- **`print` is not libc's `printf`.** It is a nasmkit macro and works without libc. In a C-linked program (`global main`) you can still call the real one with `ccall printf, fmt, ...`. `printf` buffers its output, so flush it with `ccall fflush, 0` before mixing:

  ```nasm
  ; print_libc.asm - print and libc's printf in the same program
  %include "fmt.inc"
  %include "ccall.inc"

  extern printf, fflush

  section .rodata
  cfmt: db "printf from libc: %d", 10, 0

  section .text
  global main
  main:
      print "print from nasmkit: %d\n", 1
      ccall printf, cfmt, 2
      ccall fflush, 0             ; printf buffers; flush before mixing
      print "print again: %d\n", 3
      xor eax, eax
      ret
  ```
  ```text
  print from nasmkit: 1
  printf from libc: 2
  print again: 3
  ```

- **`rax` is overwritten** with the byte count, like every print macro. Save a value you still need before printing it, then print the saved copy:

  ```nasm
  ; print_rax.asm - print returns the number of bytes written in rax
  %include "fmt.inc"

  section .text
  global _start
  _start:
      print "hello %s\n", world
      mov rbx, rax                ; save it: the next print overwrites rax
      print "that was %d bytes\n", rbx
      sys_exit 0

  section .rodata
  world: db "world", 0
  ```
  ```text
  hello world
  that was 12 bytes
  ```

- **`xmm0`–`xmm7` are overwritten** (the double formatting uses them). Keep doubles you still need in memory or in `xmm8`–`xmm15`.
- The format string is not checked against the arguments at assembly time: `%s` with a number crashes, `%d` with an address prints the address. Count conversions and arguments carefully; `%S` takes two.
- Up to 10 arguments. For more, split the output over two `print` calls.

## Under the hood
`print "x=%d y=%d\n", rax, rbx` assembles to:

```text
push   rbx                    ; arguments, last first: ARG1 ends up at [rsp]
push   rax
push   0x1                    ; fd = STDOUT
lea    r11,[rip+0xff5]        ; the format string, placed in .rodata
pop    rdi                    ; fd
mov    rsi,r11                ; fmt
mov    rdx,rsp                ; args: an array of qwords
mov    ecx,0x2                ; number of arguments
call   nk_vfprint
add    rsp,0x10               ; drop the arguments
```

`print` is `fprint STDOUT, ...`. [[nk_vfprint]] formats into a 512-byte buffer on its own stack and calls `write` whenever it is full and at the end. It uses only system calls, so it works in `_start` programs and in libc programs.

## See also
- [[eprint]]: the same to stderr
- [[fprint]]: to any file descriptor
- [[sprint]]: into memory
- [[print_lit]], [[print_udec]]: the single-purpose print macros
- [[fmt.inc]], [[Doubles and SSE Registers]], [[libnasmkit Routines]]
