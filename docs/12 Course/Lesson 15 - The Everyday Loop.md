---
tags: [course, lesson]
---
# Lesson 15 - The Everyday Loop

**Goal:** work the way you will work on every program from now on: write a procedure, write tests for it, run them with one command, let the tools point at the bugs, step through what is left in the editor's debugger, and keep the program rebuilding while you edit. The program is small on purpose; the loop around it is the lesson.

**You need:** [[Lesson 06 - Functions and the Stack]] (`proc`, `invoke`), [[Lesson 08 - Text In, Text Out]] (`print` formats) and [[Lesson 09 - Dynamic Memory and Data Structures]] (`struc`). You can take this lesson any time after lesson 9.

The programs are in `course/15-everyday/`. Copy the folder somewhere of your own first: in this lesson you change `first_try.asm` yourself.

## 1. The tools, in one table

Everything below has been in the kit all along; earlier lessons used the plain tools (`nkbuild`, then `./build/NAME`) so you could see each step. From now on:

| In a terminal | In Lite XL | What it does |
|---|---|---|
| `nk run FILE.asm` | F5 (a terminal), Shift+F5 (the output panel) | build, then run |
| `nk test FILE.asm` | F6 | build and run the tests in `FILE_test.asm` |
| `nk watch FILE.asm` | Ctrl+Shift+F5 (run on save) | build and run again on every save |
| `nk lint FILE.asm` | live, while you type | [[nklint]]: registers changed by a macro, fields written with the wrong size |
| `nk debug FILE.asm` | Ctrl+Shift+F9, F10, F5 | step through the program, watching the registers |
| `nk doc NAME` | F1 | the note for a macro, layer or tool |

[[nk]] is one command over the separate tools ([[Building with nkbuild|nkbuild]], [[nkgdb]], [[nklint]]), which still work on their own. With a single `.asm` file in the folder, the file name can be left out (`nk run`); here there are several, so name it.

## 2. The program

Temperature readings arrive as text: `"23C"`, `"98F"`. The program turns each into a record (a `struc`), then prints it in degrees Celsius. It was typed in one go, and it has three bugs:

```nasm
; first_try.asm - lesson 15: temperature readings like "98F", turned into
;   degrees Celsius. The first version, as it was typed: it has three bugs.
%include "fmt.inc"
%include "proc.inc"

struc Reading
  .value: resq 1                ; the number
  .unit:  resb 1                ; 'C' or 'F'
  .ok:    resb 1                ; 1 if the text was a reading
  .pad:   resb 6
endstruc

section .data
texts:  dq t1, t2, t3, t4, t5
COUNT   equ ($ - texts) / 8
t1:     db "23C", 0
t2:     db "98F", 0
t3:     db "7C", 0
t4:     db "hot", 0
t5:     db "451F", 0

section .bss
rec:    resb Reading_size

section .text
global _start

; parse_num(text) -> rax = the number the digits at text make,
;                    rdx = the address after the last digit
proc parse_num, text
    mov rsi, [text]
    xor eax, eax
    .while byte [rsi] >= '0' && byte [rsi] <= '9'
        movzx ecx, byte [rsi]
        sub ecx, '0'                    ; the digit's value
        add rax, rcx
        imul rax, rax, 10
        inc rsi
    .endw
    mov rdx, rsi
endproc

; parse_reading(text, r) - fill the Reading at r from a text like "98F"
proc parse_reading, text, r
    uses rbx
    mov rbx, [r]
    mov byte [rbx + Reading.ok], 0
    invoke parse_num, qword [text]
    .if rdx == qword [text]
        return                          ; no digits: not a reading
    .endif
    mov [rbx + Reading.value], rax
    movzx eax, byte [rdx]               ; the letter after the digits
    .if rax != 'C' && rax != 'F'
        return
    .endif
    mov byte [rbx + Reading.ok], 1
    mov [rbx + Reading.unit], rax
endproc

; show(text, r) - print the text and the reading in degrees Celsius
proc show, text, r
    uses rbx
    mov rbx, [r]
    .if byte [rbx + Reading.ok] == 0
        print "%-5s : not a reading\n", qword [text]
        return
    .endif
    mov rax, [rbx + Reading.value]
    .if byte [rbx + Reading.unit] == 'F'
        sub rax, 32                     ; C = (F - 32) * 5 / 9
        imul rax, rax, 5
        cqo
        mov rcx, 9
        idiv rcx
    .endif
    print "%-5s = ", qword [text]
    print "%d C\n", rax
endproc

_start:
    xor r12d, r12d
    .while r12 < COUNT
        mov r13, [texts + r12*8]
        invoke parse_reading, r13, rec
        invoke show, r13, rec
        inc r12
    .endw
    sys_exit 0
```

```text
$ nk run first_try.asm
first_try.asm:78: warning: rax is read here, but `print` on line 77 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
first_try.asm:58: warning: writes 8 bytes at Reading.unit, which has 1: overwrites Reading.ok [nklint]
built: build/first_try
23C   : not a reading
98F   : not a reading
7C    : not a reading
hot   : not a reading
451F  : not a reading
```

(Here and below, nkbuild's `+ nasm` and `+ ld` lines are left out and the file names are shortened.) Only "hot" is right, and the build printed two warnings. Before reading them, decide what the procedures *should* do: write it down as tests.

## 3. Tests

A test file is a program of its own: [[test.inc]] first, then the program being tested (its `_start` is moved out of the way), then the tests. Each [[testcase]] calls a procedure and checks its results with [[expect_eq]]; the checks keep every register, so they can go anywhere.

```nasm
; first_try_test.asm - lesson 15: tests for the procedures of first_try.asm
%include "test.inc"
%include "first_try.asm"

section .bss
r1:     resb Reading_size

section .text

testcase "parse_num reads one digit"
    invoke parse_num, "7"
    expect_eq rax, 7
endtest

testcase "parse_num reads several digits and stops at a letter"
    invoke parse_num, "451F"
    expect_eq rax, 451
endtest

testcase "a reading in Fahrenheit"
    invoke parse_reading, "98F", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 1
    movzx eax, byte [r1 + Reading.unit]
    expect_eq rax, 'F'
endtest

testcase "a word is not a reading"
    invoke parse_reading, "hot", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 0
endtest
```

Name it after the program with `_test` added, and `nk test first_try.asm` finds it:

```text
$ nk test first_try.asm
== first_try_test.asm
/home/you/course/15-everyday/first_try_test.asm:12: failed: expect_eq rax, 7
    left:  70 (0x46)
    right: 7 (0x7)
  FAIL  parse_num reads one digit
/home/you/course/15-everyday/first_try_test.asm:17: failed: expect_eq rax, 451
    left:  4510 (0x119e)
    right: 451 (0x1c3)
  FAIL  parse_num reads several digits and stops at a letter
/home/you/course/15-everyday/first_try_test.asm:23: failed: expect_eq rax, 1
    left:  0 (0x0)
    right: 1 (0x1)
  FAIL  a reading in Fahrenheit
  PASS  a word is not a reading
4 tests: 1 passed, 3 failed
```

Read a failure from the top: the file and line of the check, the check as you wrote it, then `left` (what the code gave) and `right` (what the test expected). `nk test` exits with status 1, so a script or `make` stops there. The tests found two problems:

- `parse_num` gives 70 for `"7"` and 4510 for `"451"`: ten times too much.
- `parse_reading` says `"98F"` is not a reading (`ok` is 0).

In Lite XL, F6 does the same: the output goes to the panel "nasmkit tests", and each failed check is marked at its line, with the values in the message (`expect_eq rax, 7: left 70, right 7`). F4 walks through the marks; Shift+F6 runs only the test the caret is in ([[Lite XL - Tests and Output]]). The snippet `testcase` + Tab writes a test's skeleton ([[Lite XL - Formatting and Snippets]]).

## 4. What nklint saw

Back to the two warnings of the build. [[nklint]] runs at every build (and in Lite XL while you type: a yellow wavy underline, F4 goes to it), and each warning names a line:

```text
first_try.asm:58: warning: writes 8 bytes at Reading.unit, which has 1: overwrites Reading.ok [nklint]
```

The `Reading` struc says `.unit` is one byte (`resb 1`), with `.ok` right after it. `mov [rbx + Reading.unit], rax` stores all eight bytes of `rax`: the `'F'` goes into `.unit`, and the seven zero bytes above it go into `.ok` and `.pad`. The `1` stored in `.ok` one line earlier is gone. That is the failed test "a reading in Fahrenheit". C would have refused this store; NASM cannot know how big a field is, so nklint compares the size the instruction writes with the size the struc gives the field. **Store as many bytes as the field has:** `mov [rbx + Reading.unit], al`.

```text
first_try.asm:78: warning: rax is read here, but `print` on line 77 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
```

The classic trap of [[Lesson 03 - Arithmetic and Flags]]: the first `print` returns the number of bytes it wrote in `rax`, and the second prints that instead of the degrees. No test caught this one, because `show` only prints; nklint does not need a test. **Keep the value where macros cannot reach it** (`rbx`, `r12`-`r15` or memory) before printing. In Lite XL, rest the mouse on `rax` in line 78 and a box says what nklint knows about it there: ``rax: changed by `print` on line 77`` ([[Lite XL - Symbols and Search]]).

Neither warning stops the build: a warning is not an error. Do not leave them standing; each one so far has been a real bug ([[nklint#What it found in the kit]]).

## 5. What no tool saw: stepping through parse_num

nklint has nothing to say about `parse_num`: its registers are fine, its arithmetic is wrong. Watch it work. Open `first_try.asm` in Lite XL, put the caret on line 36 (`add rax, rcx`) and press **F8**: a red breakpoint mark. Then **Ctrl+Shift+F9**: the editor builds the program, starts it under gdb and runs it to the breakpoint. Line 36 gets a blue bar, and the panel "nasmkit registers" at the right shows:

```text
stopped at first_try.asm:36
rip  0x0000000000401022  parse_num
rax  0x0000000000000000                    0
...
rcx  0x0000000000000002                    2
...
-- call stack  (double-click: show the line)
#0  parse_num      first_try.asm:36
#1  parse_reading  first_try.asm:48
#2  _start         first_try.asm:85
```

The first reading is `"23C"`: `rcx` holds the first digit, 2, and `rax` is still 0. The call stack shows how the program got here: `_start` called `parse_reading`, which called `parse_num`. Press **F10** (one line) twice and watch `rax`:

```text
rax* 0x0000000000000002                    2
...
rax* 0x0000000000000014                   20
```

A `*` marks a register that changed since the last stop. After the first digit `rax` should be 2; the `imul` has already made it 20, before the next digit was even read. The steps are in the wrong order: the number so far must be multiplied by ten *before* the new digit is added, `23 = 2 * 10 + 3`. **Shift+F5** ends the session. (F5 would run on to the next stop: the same line, digit 3.)

The other keys: Shift+F10 steps *into* the proc an `invoke` calls, Ctrl+Shift+F10 runs to the caret's line, and a program stuck in a loop is stopped where it is with Ctrl+Shift+F9 while it runs. `nasmkit:debug-memory` (in the command palette) shows the bytes at an address such as `rec`: there you would see the eight bytes of the store at `.unit` land. All of it is in [[Lite XL - Debugging in the Editor]]. In a terminal, `nk debug first_try.asm` starts [[nkgdb]], the same gdb with the kit's commands.

## 6. Fixing it, with the tests running

Three small changes:

```nasm
        imul rax, rax, 10               ; fixed: first make room ...
        add rax, rcx                    ; ... then add the digit
```

```nasm
    mov [rbx + Reading.unit], al        ; fixed: one byte, the field's size
```

```nasm
    mov r12, rax                        ; fixed: kept where print cannot reach
    print "%-5s = ", qword [text]
    print "%d C\n", r12
```

(`show` then needs `uses rbx, r12`.) `reading.asm` is the fixed program. While fixing it, the conversion from Fahrenheit moved out of `show` into a proc of its own, `to_celsius`, because a proc that returns a value can be tested and one that prints cannot. `reading_test.asm` has the same tests plus one for `to_celsius`:

```text
$ nk test reading.asm
== reading_test.asm
  PASS  parse_num reads one digit
  PASS  parse_num reads several digits and stops at a letter
  PASS  a reading in Fahrenheit
  PASS  a word is not a reading
  PASS  Fahrenheit to Celsius
5 tests: 5 passed, 0 failed
$ nk run reading.asm
built: build/reading
23C   = 23 C
98F   = 36 C
7C    = 7 C
hot   : not a reading
451F  = 232 C
```

While you edit, let the computer do the build-and-run part. In a second terminal next to the editor:

```text
$ nk watch reading.asm
=== nk watch: 10:40:05  reading.asm   (Ctrl+C stops)
built: build/reading
23C   = 23 C
98F   = 36 C
7C    = 7 C
hot   : not a reading
451F  = 232 C
=== exit status 0; waiting for a change
```

Every time you save, it clears the screen, builds (warnings included) and runs again; a failed build waits for the next save. In Lite XL, Ctrl+Shift+F5 switches on the same thing inside the editor: after each successful build on save, the program runs into the panel "nasmkit output".

## 7. The loop

1. Write a procedure that does one thing and returns its result (not one that prints).
2. Write a test for it, starting with the plain case and then the edges (an empty text, a single digit, no unit). `nk test` / F6.
3. Read every warning of the build. A wavy underline in the editor is the same warning, before you even save.
4. A wrong value with no warning: put a breakpoint (F8) before it and step (Ctrl+Shift+F9, F10), watching the registers.
5. Fix, and let the tests say that the fix did not break anything else.

Smaller helpers you met in the editor: F1 opens the note of the macro under the caret (`nk doc print` in a terminal); a clearer build error explains a wrong macro call (`` `sys_write` takes 3 arguments, not 2 ``, [[Building with nkbuild#Clearer messages]]); Ctrl+Alt+M shows the machine code of each line next to it, and Ctrl+Alt+E the instructions a macro line becomes ([[Lite XL - Machine Code and Macros]]).

## Exercises

1. Write more tests for `reading.asm` in a file of your own: Celsius stays as it is, -40 °F is -40 °C, a number without a unit and an empty text are not readings, `"451F"` stores the value 451.
2. Readings below zero: `"-5C"` should be a reading of -5. Write the tests first and watch them fail, then change `parse_reading` until they pass.
3. This program counts some numbers and finds the largest. It prints a single dot, a huge count, and says the largest is 0. Build it, read nklint's two warnings, and fix both.

```nasm
; stats.asm - exercise 3: how many numbers, and the largest. Two bugs.
%include "fmt.inc"

struc Stats
  .count: resd 1
  .max:   resd 1
endstruc

section .data
nums:   dd 12, 7, 31, 5, 19
N       equ ($ - nums) / 4

section .bss
st:     resb Stats_size

section .text
global _start

_start:
    mov dword [st + Stats.max], 0
    xor ecx, ecx
    .while rcx < N
        mov eax, [nums + rcx*4]
        .if eax > dword [st + Stats.max]
            mov [st + Stats.max], eax
        .endif
        print "."                       ; one dot per number
        inc rcx
    .endw
    mov [st + Stats.count], rcx
    mov eax, [st + Stats.count]
    mov ebx, [st + Stats.max]
    print "\n%d numbers, the largest is %d\n", rax, rbx
    sys_exit 0
```

## Solutions

**1.** Each test calls a proc of `reading.asm` and checks its result. `expect_eq` takes a memory operand too (`qword [...]`); a byte field is loaded with `movzx` first.

```nasm
; sol1_test.asm - exercise 1: more tests for reading.asm
%include "test.inc"
%include "reading.asm"

section .bss
r1:     resb Reading_size

section .text

testcase "Celsius stays as it is"
    invoke to_celsius, 23, 'C'
    expect_eq rax, 23
endtest

testcase "-40 F is -40 C"
    invoke to_celsius, -40, 'F'
    expect_eq rax, -40
endtest

testcase "a number without a unit is not a reading"
    invoke parse_reading, "12", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 0
endtest

testcase "an empty text is not a reading"
    invoke parse_reading, "", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 0
endtest

testcase "the value of a reading"
    invoke parse_reading, "451F", r1
    expect_eq qword [r1 + Reading.value], 451
endtest
```

```text
  PASS  Celsius stays as it is
  PASS  -40 F is -40 C
  PASS  a number without a unit is not a reading
  PASS  an empty text is not a reading
  PASS  the value of a reading
5 tests: 5 passed, 0 failed
```

**2.** The tests, written before the change (they failed: `"-5C"` was not a reading, since `parse_num` found no digit at the `-`):

```nasm
; sol2_test.asm - exercise 2: the tests written first, for sol2.asm
%include "test.inc"
%include "sol2.asm"

section .bss
r1:     resb Reading_size

section .text

testcase "a reading below zero"
    invoke parse_reading, "-5C", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 1
    expect_eq qword [r1 + Reading.value], -5
endtest

testcase "a minus sign alone is not a reading"
    invoke parse_reading, "-C", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 0
endtest

testcase "readings above zero still work"
    invoke parse_reading, "98F", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 1
    expect_eq qword [r1 + Reading.value], 98
endtest
```

`parse_reading` (in `sol2.asm`) now skips a minus sign and negates the number; the start of the digits stays in `r12`, which `invoke` keeps:

```nasm
proc parse_reading, text, r
    uses rbx, r12, r13
    mov rbx, [r]
    mov byte [rbx + Reading.ok], 0
    mov r12, [text]                     ; where the digits start
    xor r13d, r13d                      ; 1 if there is a minus sign
    .if byte [r12] == '-'
        mov r13d, 1
        inc r12
    .endif
    invoke parse_num, r12
    .if rdx == r12
        return                          ; no digits: not a reading
    .endif
    .if r13 == 1
        neg rax
    .endif
    mov [rbx + Reading.value], rax
    movzx eax, byte [rdx]               ; the letter after the digits
    .if rax != 'C' && rax != 'F'
        return
    .endif
    mov byte [rbx + Reading.ok], 1
    mov [rbx + Reading.unit], al        ; fixed: one byte, the field's size
```

```text
  PASS  a reading below zero
  PASS  a minus sign alone is not a reading
  PASS  readings above zero still work
3 tests: 3 passed, 0 failed
```

`sol2.asm` itself, with `"-5C"` and `"-40F"` added to its readings, prints:

```text
23C   = 23 C
98F   = 36 C
7C    = 7 C
hot   : not a reading
451F  = 232 C
-5C   = -5 C
-40F  = -40 C
```

**3.** The warnings:

```text
stats.asm:28: warning: rcx is read here, but `print` on line 27 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
stats.asm:30: warning: writes 8 bytes at Stats.count, which has 4: overwrites Stats.max [nklint]
```

The loop counter lived in `rcx`, and `print` changes `rcx`: after the first dot the counter was some large number, so the loop stopped. And `Stats.count` is a `resd` (4 bytes): storing all of `rcx` wrote its upper 4 bytes, zeros, over `Stats.max`. The counter goes to `r12`, and the store uses `r12d`, the low 4 bytes:

```nasm
; sol3.asm - exercise 3: stats.asm with both nklint warnings fixed
%include "fmt.inc"

struc Stats
  .count: resd 1
  .max:   resd 1
endstruc

section .data
nums:   dd 12, 7, 31, 5, 19
N       equ ($ - nums) / 4

section .bss
st:     resb Stats_size

section .text
global _start

_start:
    mov dword [st + Stats.max], 0
    xor r12d, r12d                      ; fixed: the counter in r12, which print keeps
    .while r12 < N
        mov eax, [nums + r12*4]
        .if eax > dword [st + Stats.max]
            mov [st + Stats.max], eax
        .endif
        print "."                       ; one dot per number
        inc r12
    .endw
    mov [st + Stats.count], r12d        ; fixed: 4 bytes, the field's size
    mov eax, [st + Stats.count]
    mov ebx, [st + Stats.max]
    print "\n%d numbers, the largest is %d\n", rax, rbx
    sys_exit 0
```

```text
.....
5 numbers, the largest is 31
```

## Going further
- [[nk]]: every command; [[Recipe - Test Your Code]], [[test.inc]] and its checks ([[expect_eq]], [[expect_str]], ...); tests in a multi-file project ([[Multi-file Projects]])
- [[nklint]]: what it checks and how to silence one line on purpose (`; nklint: ok`); [[Clobbered Registers]], [[Structures and Alignment]]
- [[Lite XL Workflow]] and its notes: [[Lite XL - Tests and Output]], [[Lite XL - Debugging in the Editor]], [[Lite XL - Live Lint]], [[Lite XL - Symbols and Search]], [[Lite XL - Formatting and Snippets]], [[Lite XL - Machine Code and Macros]]

Back to the start: [[Course Overview]]
