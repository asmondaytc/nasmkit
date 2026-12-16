---
tags: [macro, layer/args]
layer: "[[args.inc]]"
---
# arg

Get command-line argument number `I` as a NUL-terminated string, or 0 if there is no such argument. `arg 0` is the program name as it was started.

## Syntax
```nasm
arg I
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `I` | argument number, 0 = program name | register, immediate, `qword [mem]` |

## Result
- `rax` = pointer to `argv[I]`, or 0 if `I` ≥ `argc`. The comparison is unsigned, so a negative `I` also gives 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11 (like other library calls)
- **Preserves:** rbx, rbp, r12–r15

## Example
Loop over all arguments until `arg` returns 0 (from [[args_init]]):
```nasm
    xor ebx, ebx
.next:
    arg rbx
    test rax, rax
    jz .env                     ; 0: no more arguments
    print "argv[%d] = %s\n", rbx, rax
    inc rbx
    jmp .next
```
```text
argv[0] = ./build/args
argv[1] = one
argv[2] = two words
argv[3] = 3
```

## Notes
- Needs [[args_init]] (or [[args_init_main]]) first; otherwise it always returns 0.
- The count is in `qword [nk_argc]`: `print "%d\n", qword [nk_argc]`.
- Quoting is done by the shell: `"two words"` arrives as one argument without the quotes.
- To turn an argument into a number use [[parse_sdec]] / [[parse_udec]] and check `rdx` (the first byte not used) to reject trailing garbage; see [[Recipe - Process Command-Line Arguments]].
- The counter in the loop above is in `rbx`: [[print]] clobbers `rcx`, `rdx`, … (see [[Clobbered Registers]]).

## Under the hood
`nk_arg(i)`: `if (i <u nk_argc) return nk_argv[i]; return 0;`

## See also
- [[args_init]], [[env_get]], [[args.inc]]
