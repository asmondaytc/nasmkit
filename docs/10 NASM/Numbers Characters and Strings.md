---
tags: [nasm, reference]
---
# Numbers Characters and Strings

How to write constant values in NASM: integers in every base, character constants, the three kinds of quoted string and their escapes, and Unicode helpers. Floating-point literals have their own note: [[Floating-point Constants]].

## Integers

All of these are the number 200. The listing (`nasm -l`) shows each assembles to `C8 00`:

```nasm
dw 200          ; decimal
dw 0200         ; still decimal: a leading 0 does NOT mean octal
dw 0200d        ; decimal, suffix d
dw 0d200        ; decimal, prefix 0d
dw 0c8h         ; hex, suffix h (must start with a digit: 0c8h, not c8h)
dw 0xc8         ; hex, prefix 0x
dw 0hc8         ; hex, prefix 0h
dw $0c8         ; hex, prefix $ (deprecated, warns)
dw 310q         ; octal, suffix q
dw 310o         ; octal, suffix o
dw 0o310        ; octal, prefix 0o
dw 0q310        ; octal, prefix 0q
dw 11001000b    ; binary, suffix b
dw 1100_1000y   ; binary, suffix y
dw 0b1100_1000  ; binary, prefix 0b
dw 0y1100_1000  ; binary, prefix 0y
```

| Base | Prefixes | Suffixes |
|---|---|---|
| 2 | `0b`, `0y` | `b`, `y` |
| 8 | `0o`, `0q` | `o`, `q` |
| 10 | `0d`, `0t` (or none) | `d`, `t` |
| 16 | `0x`, `0h`, `$` (deprecated) | `h` |

Rules and pitfalls:

- **A leading zero is not octal.** `0200` is two hundred. Use `0o200` or `200q` for octal (Linux permission bits: `0o644`).
- A hex number with an `h` suffix must start with a digit, or NASM reads it as a name: write `0ffh`, not `ffh`.
- Prefixes and suffixes are case-insensitive: `0XFF`, `0FFH`.
- **Underscores** may separate digits anywhere: `1_000_000`, `0xFFFF_FFFF`, `0b1010_0101`.
- `$` as a hex prefix still works but warns: `` $ prefix for hexadecimal is deprecated [-w+number-deprecated-hex] ``. It also clashes with `$` (the current position) and `$name` (escaped identifier). Use `0x`.
- A minus sign is the unary operator, not part of the number: `-1` is `-(1)`. See [[Expressions and Operators]].
- Values are computed in 64-bit arithmetic. A literal that does not fit warns and is truncated:

```text
esc.asm:9: warning: numeric constant 0x1_0000_0000_0000_0000 does not fit in 64 bits [-w+number-overflow]
```

### Range checks when a value is stored

NASM does not know whether you mean a signed or unsigned field, so it accepts anything that fits either way, and a bit more:

| Field | Accepted without warning | Example of a warning |
|---|---|---|
| byte (`db`, `mov al, …`) | −255 … 255 | `db 256` → `byte exceeds bounds [-w+number-overflow]` |
| word | −65535 … 65535 | `dw 70000` → `word exceeds bounds` |
| dword | −2^32+1 … 2^32−1 | `mov eax, 0x100000000` → `dword exceeds bounds` |
| sign-extended imm32 in a 64-bit instruction | −2^31 … 2^31−1 | `add rax, 0x80000000` → `signed dword exceeds bounds` |

nkbuild passes `-w+error=number-overflow`, so in a nasmkit build each of these warnings is an error and the build stops.

Observed with NASM 3.01: `db -129` silently stores `7F`, and `dw -32769` silently stores `FF 7F`. Both are outside the signed range but inside the "either way" range above, so be careful with negative constants in small fields.

> [!warning] 64-bit instructions sign-extend 32-bit immediates
> `add rax, 0xFFFFFFFF` does not add 4294967295. The CPU sign-extends the 32-bit immediate, so it adds −1. NASM warns (`signed dword exceeds bounds`) and assembles `48 83 C0 FF`. Load large values into a register first: `mov rcx, 0xFFFFFFFF` / `add rax, rcx`. Only [[MOV]] to a 64-bit register accepts a full 64-bit immediate. See [[Operand Sizes and Zero Extension]].

`mov rax, 0x80000000` is fine: NASM encodes it as `mov eax, 0x80000000` (5 bytes), which zero-extends to the same 64-bit value.

## Character constants

A quoted string used where a number is expected is a **character constant**: its bytes, little-endian, packed into an integer. The first character goes into the lowest byte, so it lands at the lowest address when stored:

```nasm
        mov eax, 'abcd'       ; B8 61 62 63 64: eax = 0x64636261
        mov [buf], eax        ; memory now reads "abcd"
        mov rax, 'abcdefgh'   ; up to 8 characters for a 64-bit register
        cmp al, 'A'           ; one character: its code, 65
        add al, '0'           ; digit to ASCII
```

A character constant may take part in arithmetic: `mov eax, 'ab' + 1` gives `0x6262` (`'b','b'`).

## Strings

In data directives (`db`, `dw`, `dd`, `dq`…) a string emits its bytes in order. NASM has three quote styles:

| Quotes | Escapes | Use for |
|---|---|---|
| `'single'` | none: `'a\tb'` is the 4 bytes `a \ t b` | plain text; can contain `"` |
| `"double"` | none: `"\n"` is two bytes `5C 6E` | plain text; can contain `'` |
| `` `backquote` `` | C-style escapes, see below | anything with control characters or Unicode |

**Doubling a quote is not an escape** in NASM. `db 'it''s'` is an error (`` comma expected after operand, got `s' ``). Use the other quote type, or backquotes:

```nasm
db "it's", 'say "hi"', `both ' and " and \``
```

Use a comma to combine strings and numbers: `db "hello", 10, 0` is `hello`, newline, NUL. See [[Strings - Length vs NUL-terminated]] for which form the nasmkit macros expect.

### Backquote escapes

| Escape | Byte(s) | Meaning |
|---|---|---|
| `` \' `` `` \" `` `` \` `` `` \\ `` `` \? `` | 27, 22, 60, 5C, 3F | the character itself |
| `\a` | 07 | bell |
| `\b` | 08 | backspace |
| `\t` | 09 | tab |
| `\n` | 0A | newline |
| `\v` | 0B | vertical tab |
| `\f` | 0C | form feed |
| `\r` | 0D | carriage return |
| `\e` | 1B | escape (ANSI terminal sequences; see [[term_ansi.inc]]) |
| `\0` … `\377` | 1 to 3 octal digits | `\0` = NUL, `\101` = `A` |
| `\xHH` | 1 or 2 hex digits | `\x41` = `A` |
| `\uHHHH` | UTF-8 encoding of a BMP code point | `` `€` `` = `E2 82 AC` (€) |
| `\UHHHHHHHH` | UTF-8 encoding of any code point | `` `\U0001F600` `` = `F0 9F 98 80` |

Listing of the escapes, assembled with NASM 3.01:

```text
     1 00000000 2722605C3F              db `\'\"\`\\\?`
     2 00000005 0708090A0B0C0D1B        db `\a\b\t\n\v\f\r\e`
     3 0000000D 000741FF                db `\0\7\101\377`
     4 00000011 417E                    db `\x41\x7e`
     5 00000013 E282AC                  db `€`
     6 00000016 F09F9880                db `\U0001F600`
     7 0000001A 5C6E                    db "\n"
     8 0000001C 615C7462                db 'a\tb'
```

(The listing prints the source line after decoding `€` as `€`.) A NASM source file is read as bytes, so you can also type UTF-8 text directly inside any quotes: `db "héllo"`.

### Strings in wider data

In `dw`, `dd` and `dq` a string is padded with zero bytes up to a multiple of the item size:

```text
     1 00000000 61626300                dw 'abc'
     2 00000004 6162636465000000        dd 'abcde'
     3 0000000C 616200000000000001-     dq 'ab', 1
     3 00000015 00000000000000
```

## Unicode string functions

These built-in functions turn a string into UTF-16 or UTF-32 code units, for Windows APIs, Java class files and the like:

| Function | Produces |
|---|---|
| `__?utf16?__(s)`, `__?utf16le?__(s)` | UTF-16, little-endian |
| `__?utf16be?__(s)` | UTF-16, big-endian |
| `__?utf32?__(s)`, `__?utf32le?__(s)` | UTF-32, little-endian |
| `__?utf32be?__(s)` | UTF-32, big-endian |

The older names without `?` (`__utf16__`) are aliases. Use them with the matching data size:

```nasm
dw __?utf16?__('hé')       ; 68 00 E9 00
dd __?utf32?__("A€")       ; 41 00 00 00 AC 20 00 00
dw __?utf16be?__('A')      ; 00 41
```

## Strings in the preprocessor

The preprocessor has its own string functions (`%strlen`, `%substr`, `%strcat`, `%str()`, `%num()`, `%hex()`…) for building strings and labels at assembly time. See [[Preprocessor String Functions]].

## See also
- [[Floating-point Constants]]
- [[Expressions and Operators]]
- [[Data Definition Pseudo-instructions]]
- [[Strings - Length vs NUL-terminated]]
- [[Preprocessor String Functions]]
- [[NASM Warnings]]
