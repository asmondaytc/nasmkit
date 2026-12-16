---
tags: [macro, layer/args]
layer: "[[args.inc]]"
---
# args_init

Record the program's arguments and environment, so [[arg]] and [[env_get]] can find them. It must be the **first** line of `_start`, before anything is pushed.

## Syntax
```nasm
_start:
    args_init
```

## Parameters
None. It reads the stack exactly as the kernel left it at `_start`.

## Result
Sets three globals (declared in [[args.inc]]):

| Symbol | Contents |
|---|---|
| `nk_argc` | qword: number of arguments, including the program name |
| `nk_argv` | pointer to `argv[0]`; `argv[nk_argc]` is 0 |
| `nk_envp` | pointer to the environment array of `"NAME=value"` strings, ending with 0 |

## Registers
- **Clobbers:** rax, rdx, rdi
- **Preserves:** everything else, including rsp

## Example
```nasm
; args.asm - list the arguments and two environment variables
%include "args.inc"
%include "fmt.inc"

section .text
global _start
_start:
    args_init                   ; first line: before anything is pushed
    xor ebx, ebx
.next:
    arg rbx
    test rax, rax
    jz .env                     ; 0: no more arguments
    print "argv[%d] = %s\n", rbx, rax
    inc rbx
    jmp .next
.env:
    print "argc = %d\n", qword [nk_argc]
    env_get "LANG"
    print "LANG = %s\n", rax
    env_get "NO_SUCH_VARIABLE"
    print "NO_SUCH_VARIABLE -> %p\n", rax
    sys_exit 0
```
```text
$ LANG=en_US.UTF-8 ./build/args one "two words" 3
argv[0] = ./build/args
argv[1] = one
argv[2] = two words
argv[3] = 3
argc = 4
LANG = en_US.UTF-8
NO_SUCH_VARIABLE -> 0x0
```

## Notes
- **First line only.** At `_start` the kernel has put `argc` at `[rsp]`, then the `argv` pointers, a 0, the environment pointers and another 0 (see [[Program Entry - _start vs main]]). `args_init` passes the current `rsp` to the library; after a `push` it would read the wrong slots.
- In a program with `main` (linked with libc) use [[args_init_main]] instead: there is no `_start` of your own.
- Without `args_init`, `nk_argc` stays 0: [[arg]] then always gives 0 and [[env_get]] finds nothing.
- The arrays are the kernel's own: do not free them. The strings can be changed in place (they are writable), but they are what `/proc/self/cmdline` and `environ` show.

## Under the hood
```nasm
    mov rdi, rsp
    call nk_args_init_start      ; argc = [rdi], argv = rdi + 8,
                                 ; envp = argv + 8 * (argc + 1)
```

## See also
- [[args_init_main]]: the same for `main`
- [[arg]], [[env_get]]
- [[Recipe - Process Command-Line Arguments]]
- [[Program Entry - _start vs main]]
