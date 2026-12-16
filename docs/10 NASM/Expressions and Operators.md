---
tags: [nasm, reference]
---
# Expressions and Operators

NASM evaluates constant expressions wherever a number is allowed: immediates, displacements, data, `times` counts, `equ`, `%assign`, `%if`. Arithmetic is done in 64-bit integers. This note lists every operator with its precedence, the difference between signed and unsigned operators, and the rules for expressions that contain addresses.

## Operator table

From **lowest** to **highest** precedence. Operators on the same row have equal precedence and group left to right. The results in the last column were checked with NASM 3.01.

| Prec. | Operator | Meaning | Example → result |
|---|---|---|---|
| 1 (lowest) | `a ? b : c` | conditional | `0 ? 10 : 20` → 20 |
| 2 | `\|\|` | logical OR (result 0 or 1) | `0 \|\| 5` → 1 |
| 3 | `^^` | logical XOR | `1 ^^ 1` → 0 |
| 4 | `&&` | logical AND | `1 && 0` → 0 |
| 5 | `=` `==` | equal | `3 == 3` → 1 |
|   | `!=` `<>` | not equal | `3 <> 4` → 1 |
|   | `<` `<=` `>` `>=` | signed comparisons | `-1 < 0` → 1 |
|   | `<=>` | three-way compare | see [[#Pitfalls]] |
| 6 | `\|` | bitwise OR | `0xF0 \| 0x0F` → 0xFF |
| 7 | `^` | bitwise XOR | `0xFF ^ 0x0F` → 0xF0 |
| 8 | `&` | bitwise AND | `0xF0 & 0x3C` → 0x30 |
| 9 | `<<` `>>` | shift left, **logical** (unsigned) shift right | `-16 >> 2` → 0x3FFFFFFFFFFFFFFC |
|   | `<<<` `>>>` | shift left, **arithmetic** (signed) shift right | `-16 >>> 2` → −4 |
| 10 | `+` `-` | add, subtract | |
| 11 | `*` | multiply | |
|   | `/` `%` | **unsigned** divide and remainder | `-7 / 2` → 9223372036854775804 |
|   | `//` `%%` | **signed** divide and remainder (truncate toward zero) | `-7 // 2` → −3, `-7 %% 3` → −1 |
| 12 (highest) | unary `-` `+` `~` `!` | negate, no-op, bitwise NOT, logical NOT | `!5` → 0, `~0` → −1 |
|   | unary `seg` | segment of a symbol | not available in ELF |
|   | `wrt` (binary, after a symbol) | relative to a segment or special symbol | `puts wrt ..plt` |

Parentheses override everything: `(2 + 3) * 4` → 20, `2 + 3 * 4` → 14.

### How NASM differs from C

- **Comparisons bind more loosely than `|`, `^` and `&`.** In C, `1 | 2 == 2` is `1 | (2 == 2)` = 1. In NASM it is `(1 | 2) == 2` = 0. Parenthesise mixed expressions.
- **`/` and `%` are unsigned.** Use `//` and `%%` for signed division. `-7 % 3` gives 0 (it is computed on 2^64 − 7).
- **`>>` is a logical shift.** Use `>>>` to keep the sign. `<<<` and `<<` are the same.
- Logical operators return exactly 0 or 1, as in C; there is also a logical XOR `^^`.
- Comparisons are signed: `-1 < 0` is 1.
- Division by zero is an error: `division by zero`.

### Writing `%%` and `%` in macros

Inside a multi-line macro `%%name` means a macro-local label, and `%1` means a parameter. The operators still work when followed by a space or a non-identifier: `%assign r a %% b`. See [[Multi-line Macros]].

## Precedence checks

Each line shows the expression and the value NASM 3.01 computed (`%assign` then `%warning`):

```text
1 << 2 + 1        = 8      ; + before <<
2 * 3 << 1        = 12     ; * before <<
1 | 2 == 2        = 0      ; | before ==
6 & 3 | 8         = 10     ; & before |
1 ^ 3 & 2         = 3      ; & before ^
1 | 2 ^ 3         = 1      ; ^ before |
1 ^^ 0 && 0       = 1      ; && before ^^
1 || 1 ^^ 1       = 1      ; ^^ before ||
0 || 1 ? 5 : 6    = 5      ; ?: lowest
3 > 2 > 1         = 0      ; left to right: (3 > 2) > 1
!1 + 1            = 1      ; unary first
```

## Where expressions are used

| Context | Must be | Example |
|---|---|---|
| immediate operand | constant or relocatable | `mov eax, BUFSZ * 2`, `mov rdi, msg + 1` |
| displacement in `[ ]` | constant or relocatable | `[rbx + node.next]`, `[table + 8]` |
| `db`/`dw`/`dd`/`dq` item | constant or relocatable | `dq handler`, `dd end - start` |
| `equ` | constant or relocatable, forward refs allowed | `len equ $ - msg` |
| `times` count, `resb` size, `align` | **critical**: constant, known in the first pass | `times 64 - ($ - $$) db 0` |
| `%assign`, `%if`, `%rep` count | constant, and visible to the **preprocessor** | `%assign N 16` |

The preprocessor sees only numbers and `%define`d text. It cannot see labels or `equ` constants: `%if msg_len > 10` fails because `msg_len` is not a preprocessor value. See [[Conditional Assembly]].

## Expressions with addresses

A label is an address that the linker fixes later. NASM can only emit expressions the object format can describe as a **relocation**: "symbol + constant", or "symbol − current position" (PC-relative):

| Expression | Allowed? | Why |
|---|---|---|
| `msg + 4` | yes | symbol + constant |
| `end - start` (same section) | yes, it is a plain number | the distance is known at assembly time |
| `e - $` (`e` extern) | yes | PC-relative relocation |
| `x * 2` | **no** | `error: expression is not simple or relocatable` |
| `y - x` with `x`, `y` in different sections | **no** | same error: the distance is not known until link time |
| `seg x` | **no** in ELF | `error: ELF format does not support segment base references` |

The difference of two labels in the same section is the usual way to get a size:

```nasm
section .rodata
msg:     db "hello", 10
msg_len  equ $ - msg            ; 6
```

## Special operators and functions

| Form | Meaning | Note |
|---|---|---|
| `$`, `$$` | current line address, section start | see [[Labels and Symbols#Current position]] |
| `strict` | keep the size you wrote, do not optimise | `add eax, strict dword 1` (5 bytes instead of 3); see [[Effective Addresses#Size and strict]] |
| `__?float64?__(1.5)` etc. | float to integer bit pattern | see [[Floating-point Constants]] |
| `__?utf16?__("x")` etc. | string to UTF-16/32 | see [[Numbers Characters and Strings#Unicode string functions]] |
| `__?ilog2e?__(x)` | exact log2, error if not a power of two | |
| `__?ilog2w?__(x)` | log2 rounded down, warns if not a power of two | |
| `__?ilog2f?__(x)` | log2 rounded down (floor) | |
| `__?ilog2c?__(x)` | log2 rounded up (ceiling) | |

`%use ifunc` adds short names for the log functions: `ilog2(x)` (= `ilog2e`), `ilog2e`, `ilog2w`, `ilog2f`, `ilog2c`, `ilog2fw`, `ilog2cw`:

```nasm
%use ifunc
dd ilog2e(64), ilog2w(64), ilog2f(100), ilog2c(100), ilog2(4096)   ; 6, 6, 6, 7, 12
```

`ilog2e(100)` → `error: ilog2 argument is not a power of two`; `ilog2w(100)` → 6 with `warning: ilog2 argument is not a power of two [-w+other]`. Handy for shift counts: `shl rax, ilog2(ELEM_SIZE)`.

The preprocessor adds functions of its own (`%eval()`, `%num()`, `%hex()`, `%cond()`, `%sel()`, `%abs()`…), evaluated before assembly. See [[Preprocessor String Functions]].

## Pitfalls

- **`<=>` is unreliable in NASM 3.01.** `2 <=> 2` gives 0 and `3 <=> 2` gives 1, but `1 <=> 2` assembled as 0 in `dq`, and `%assign a (1 <=> 2)` failed with `` non-constant value given to `%assign' ``. Write `(a > b) - (a < b)` instead, which gives −1, 0 or 1 as expected.
- **Large unsigned values in 64-bit instructions** are sign-extended from 32 bits. See [[Numbers Characters and Strings#Range checks when a value is stored]].
- `-7 / 2` is not −3. Use `//`.
- Character constants are numbers: `'a' + 1` is `'b'` (98).

## See also
- [[Numbers Characters and Strings]]
- [[Effective Addresses]]
- [[Labels and Symbols]]
- [[Conditional Assembly]]
- [[Preprocessor String Functions]]
