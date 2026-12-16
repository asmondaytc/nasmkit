---
tags: [macro, layer/args]
layer: "[[args.inc]]"
---
# env_get

Look up an environment variable: `rax` = its value as a NUL-terminated string, or 0 if it is not set. The `getenv` of nasmkit (named differently so it never clashes with libc's `getenv`).

## Syntax
```nasm
env_get NAME
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | the variable's name, without `=` | `"string literal"`, label, register, `qword [mem]` |

## Result
- `rax` = pointer to the text after `NAME=` in the environment, or 0 if `NAME` is not set.
- A variable that is set but empty (`FOO=`) gives a pointer to an empty string, not 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15

## Example
From [[args_init]]:
```nasm
    env_get "LANG"
    print "LANG = %s\n", rax
    env_get "NO_SUCH_VARIABLE"
    print "NO_SUCH_VARIABLE -> %p\n", rax
```
```text
LANG = en_US.UTF-8
NO_SUCH_VARIABLE -> 0x0
```
A typical use, a default file in the home directory (from `apps/todo`, see [[Application - todo]]):
```nasm
    env_get "HOME"
    .if rax == 0
        sprint pathbuf, 4096, ".todo.txt"
    .else
        sprint pathbuf, 4096, "%s/.todo.txt", rax
    .endif
```

## Notes
- Needs [[args_init]] or [[args_init_main]] first; before that it always returns 0.
- The name match is exact and case-sensitive. `NAME` must not contain `=`.
- The returned string belongs to the environment block: copy it (with [[str_copy]]) if you want to change it.
- `print "%s", rax` with `rax` = 0 prints `(null)`; test for 0 when the variable may be missing.

## Under the hood
`nk_getenv(name)` walks `nk_envp`, comparing each `"NAME=value"` entry byte by byte up to the `=`.

## See also
- [[args_init]], [[arg]], [[args.inc]]
