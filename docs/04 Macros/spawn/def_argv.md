---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# def_argv

Define an argv array in `.rodata`: a label for an array of pointers to the strings you list, ending with a 0 pointer. This is the `ARGV` that [[run]], [[spawn]], [[run_capture]] and the other macros of [[spawn.inc]] take.

## Syntax
```nasm
def_argv NAME, "program" [, "arg" ...]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | the label the array gets | any label name (also a local `.name`) |
| `"program"`, `"arg"` | the strings, in order; each becomes NUL-terminated text in `.rodata` | string literals; NASM `"..."` has no escapes, use backquotes for `\n` |

## Result
- No code: data only. `NAME` points to `dq s0, s1, ..., 0` (8-byte aligned).

## Registers
- **Clobbers:** nothing: it only puts data into the program (the array and its strings in `.rodata`, no instructions) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; def_argv.asm - argv arrays as data
%include "spawn.inc"
%include "fmt.inc"

def_argv list_dirs, "ls", "-d", "/usr", "/tmp"
def_argv greet,     "printf", "%s, %s!\n", "Hello", "world"

section .text
global _start
_start:
    run list_dirs
    run greet
    mov rbx, [list_dirs + 8]        ; the array is ordinary data:
    print "argv[1] of list_dirs is %s\n", rbx   ; pointers to strings
    sys_exit 0
```
```text
/tmp
/usr
Hello, world!
argv[1] of list_dirs is -d
```

## Notes
- The strings are passed to the program **exactly as written**: no shell is involved, so no quotes are needed around words with spaces, and `$HOME` or `*.c` are not expanded. `def_argv a, "ls", "my dir"` gives `ls` one argument, `my dir`.
- In the example, `printf` interprets the `\n` in its format itself: NASM's `"..."` strings keep the backslash.
- The array is read-only. For arguments known only at run time, build the array yourself in `.bss` or on the stack: `mov [args + 8], rbx` and so on, with a 0 after the last pointer. Or use [[cmd_split]] on a string.
- It can be used anywhere in the source, also between instructions: it switches to `.rodata` and back.

## Under the hood
```nasm
[section .rodata]
align 8
NAME: dq ..s0, ..s1, 0
..s0: db "ls", 0
..s1: db "-d", 0
__SECT__
```

## See also
- [[run]], [[spawn]], [[cmd_split]]
- [[cstr]]: one string in `.rodata`
