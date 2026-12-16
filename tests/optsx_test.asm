; optsx_test.asm - commands, optional values and negative numbers in opts.inc,
; for tests/checks/optsx.sh and tests/opts_model.py (--commands). Parses its
; arguments with the tables below and prints every variable, the command
; chosen and the operands.
; OPTX_MODE (environment) sets the mode of the top table, OPTX_SUBMODE that
; of every command's table, so the one program covers every mode.
; "optx run fail": opts_fail after a command (the hint names the command).

%include "opts.inc"
%include "args.inc"
%include "fmt.inc"
%include "str.inc"

opts_begin T, "optx [options] COMMAND [ARGS...]", "Test commands, optional values and negative numbers."
  opts_version "optx 2.0"
  opts_epilog "optx COMMAND -h: the options of a command."
  opt_count  'v', "verbose", v_verb,  "more output"
  opt_choice 'c', "color",   v_color, "never|always|auto", "colour the output (alone: always)"
  opt_optional "always"
  opt_number 'o', "offset",  v_off,   "N", "an offset (-100 to 100)", -100, 100
  opts_command "run",    R, "run a program"
  opts_command "list",   L, "list things"
  opts_command "remote", M, `manage remotes\n(it has commands of its own)`
opts_end

opts_begin R, "optx run [options] PROG [ARG...]", "Run PROG."
  opts_operands 1, -1
  opt_flag   'x', "trace",   v_trace, "trace"
  opt_count  'v', "verbose", v_verb,  "more output (the same as before the command)"
  opt_number 'n', "nice",    v_nice,  "N", "any signed number", OPTS_INT_MIN, OPTS_INT_MAX
  opt_number 'p', "prio",    v_prio,  "N", "at least -20", -20, OPTS_INT_MAX
  opt_number 'q', "quota",   v_quota, "N", "at most 10", OPTS_INT_MIN, 10
  opt_number 'j', "jobs",    v_jobs,  "N", "1 to 64 (alone: 4)", 1, 64
  opt_optional "4"
  opt_string 'l', "log",     v_log,   "FILE", "log to FILE (alone: run.log)"
  opt_optional "run.log"
  opt_size   'm', "mem",     v_mem,   "SIZE", "memory (alone: 1m)"
  opt_optional "1m"
  opt_call   'd', "debug",   on_debug, "LEVEL", "a hex level (alone: 1)"
  opt_optional 0
  opt_string 'e', "env",     v_env,   "VAR", "a value that must be given"
opts_end

opts_begin L, "optx list [options] [PATTERN...]", "List things."
  opt_flag   '1', "one",     v_one,   "one per line (a digit option)"
  opt_flag   'a', "all",     v_all,   "all of them"
  opt_list   'g', "glob",    v_ng, v_globs, 3, "GLOB", "only GLOB (alone: *)"
  opt_optional "*"
  opt_choice 's', "sort",    v_sort,  "name|size|time", "sort (alone: name)"
  opt_optional "name"
  opt_number 'o', "offset",  v_off,   "N", "the global -o, here too", -100, 100
opts_end

opts_begin M, "optx remote [options] COMMAND [ARGS...]"
  opt_flag   'n', "dry-run", v_dry,   "only say what would be done"
  opts_command "add",    MA, "add a remote"
  opts_command "remove", MR, "remove a remote"
  opts_command "rm",     MR, "the same as remove"
opts_end

opts_begin MA, "optx remote add [options] NAME URL"
  opts_operands 2, 2
  opt_flag   'f', "fetch",   v_fetch, "fetch it at once"
opts_end

opts_begin MR, "optx remote remove NAME"
  opts_operands 1, 1
opts_end

section .data
v_color: dq -1
v_sort:  dq -1
v_debug: dq -1
s_nothex: db "not a hex number", 0
s_none:   db "-", 0
names:    dq T, n_T, R, n_R, L, n_L, M, n_M, MA, n_MA, MR, n_MR, 0, 0
n_T:  db "top", 0
n_R:  db "run", 0
n_L:  db "list", 0
n_M:  db "remote", 0
n_MA: db "remote-add", 0
n_MR: db "remote-remove", 0

section .bss
v_verb:  resq 1
v_off:   resq 1
v_trace: resq 1
v_nice:  resq 1
v_prio:  resq 1
v_quota: resq 1
v_jobs:  resq 1
v_log:   resq 1
v_mem:   resq 1
v_env:   resq 1
v_one:   resq 1
v_all:   resq 1
v_ng:    resq 1
v_globs: resq 3
v_dry:   resq 1
v_fetch: resq 1

section .text
global _start

; on_debug(value) -> rax = 0, or a reason; no value: level 1
proc on_debug, value
    mov rax, [value]
    .if rax == 0
        mov qword [v_debug], 1
        return 0
    .endif
    .if byte [rax] == 0
        return s_nothex
    .endif
    parse_hex qword [value]
    .if byte [rdx] != 0
        return s_nothex
    .endif
    mov [v_debug], rax
    return 0
endproc

; env_num(name, default) -> rax
proc env_num, name, default
    env_get qword [name]
    .if rax == 0
        return qword [default]
    .endif
    parse_sdec rax
endproc

; or_none(text) -> rax = text, or "-" for 0
proc or_none, text
    mov rax, [text]
    .if rax == 0
        mov rax, s_none
    .endif
endproc

_start:
    args_init
    invoke env_num, "OPTX_MODE", 0
    mov [T + NkOpts.mode], rax
    invoke env_num, "OPTX_SUBMODE", 0
    mov [R + NkOpts.mode], rax
    mov [L + NkOpts.mode], rax
    mov [M + NkOpts.mode], rax
    mov [MA + NkOpts.mode], rax
    mov [MR + NkOpts.mode], rax

    opts_parse T
    mov r12, rax                        ; operand count
    mov r13, rdx                        ; their array
    mov r14, rcx                        ; the table that read them
    .if r14 == R && r12 >= 1
        str_eq qword [r13], "fail"
        .if rax != 0
            mov rcx, [r13]
            opts_fail "something is wrong with '%s'", rcx
        .endif
    .endif
    print "verbose=%d color=%d offset=%d trace=%d nice=%d prio=%d quota=%d jobs=%d\n", qword [v_verb], qword [v_color], qword [v_off], qword [v_trace], qword [v_nice], qword [v_prio], qword [v_quota], qword [v_jobs]
    invoke or_none, qword [v_log]
    mov rbx, rax
    invoke or_none, qword [v_env]
    print "log=%s mem=%u debug=%d env=%s one=%d all=%d sort=%d dry=%d fetch=%d globs=%d:", rbx, qword [v_mem], qword [v_debug], rax, qword [v_one], qword [v_all], qword [v_sort], qword [v_dry], qword [v_fetch], qword [v_ng]
    xor ebx, ebx
    .while rbx u< qword [v_ng]
        print " [%s]", qword [v_globs + rbx*8]
        inc rbx
    .endw
    ; which table, and the command numbers
    mov rbx, names
    .while qword [rbx] != 0 && qword [rbx] != r14
        add rbx, 16
    .endw
    print "\ntable=%s command=%d/%d operands=%d:", qword [rbx + 8], qword [T + NkOpts.command], qword [M + NkOpts.command], r12
    xor ebx, ebx
    .while rbx u< r12
        print " [%s]", qword [r13 + rbx*8]
        inc rbx
    .endw
    .if qword [r13 + r12*8] != 0
        print " NOT-ZERO-TERMINATED"
    .endif
    print "\n"
    quit 0
