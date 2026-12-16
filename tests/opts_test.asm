; opts_test.asm - every kind of option in opts.inc, for tests/checks/opts.sh
; and tests/opts_model.py. Parses its arguments with the table below and
; prints every variable and the operands on one line each.
; OPTT_MODE, OPTT_MIN, OPTT_MAX (environment) change the table's mode and
; operand limits, so the one program covers every mode.
; "optt fail" (as the only operand): opts_fail with a register argument.

%include "opts.inc"
%include "args.inc"
%include "fmt.inc"
%include "str.inc"

opts_begin T, "optt [options] FILE...", "Test every kind of option."
  opts_version "optt 1.0"
  opts_epilog `Exit status: 0 ok, 2 a usage mistake.`
  opt_flag   'a', "all",      v_all,  "all of them"
  opt_flag    0,  "none",     v_all,  "none of them (sets all to 7)", 7
  opt_flag   'b',  0,         v_b,    "a short-only flag"
  opt_count  'v', "verbose",  v_verb, "more output (repeatable)"
  opt_flag    0,  "verbatim", v_vbt,  "long only: --verb is ambiguous"
  opt_number 'j', "jobs",     v_jobs, "N", "N threads (1 to 64)", 1, 64
  opt_number 'n', "number",   v_num,  "N", "any number"
  opt_size   's', "size",     v_size, "SIZE", "a size: 10, 10c, 4k, 2M, 1G, 1T"
  opt_string 'o', "output",   v_out,  "FILE", "write to FILE"
  opt_list   'g', "glob",     v_ng, v_globs, 3, "GLOB", `only names matching GLOB\n(up to 3 times)`
  opt_choice 'k', "keep",     v_keep, "oldest|newest|shortest|first", "which copy to keep"
  opt_call   'x', "hex",      on_hex, "HEX", "a hex number, checked by a function"
  opt_call   'z',  0,         on_z,   0, "call a function (no value)"
  opt_flag    0,  "a-very-long-option-name", v_long, "too wide: the help goes on the next line"
opts_end

section .data
v_keep: dq -1
v_hex:  dq -1
s_nothex: db "not a hex number", 0
s_none:   db "-", 0

section .bss
v_all:   resq 1
v_b:     resq 1
v_verb:  resq 1
v_vbt:   resq 1
v_jobs:  resq 1
v_num:   resq 1
v_size:  resq 1
v_out:   resq 1
v_ng:    resq 1
v_globs: resq 3
v_z:     resq 1
v_long:  resq 1

section .text
global _start

; on_hex(value) -> rax = 0, or a reason
proc on_hex, value
    mov rax, [value]
    .if byte [rax] == 0
        return s_nothex
    .endif
    parse_hex qword [value]
    .if byte [rdx] != 0
        return s_nothex
    .endif
    mov [v_hex], rax
    return 0
endproc

proc on_z, value
    inc qword [v_z]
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

_start:
    args_init
    invoke env_num, "OPTT_MODE", 0
    mov [T + NkOpts.mode], rax
    invoke env_num, "OPTT_MIN", 0
    mov [T + NkOpts.min], rax
    invoke env_num, "OPTT_MAX", -1
    mov [T + NkOpts.max], rax

    opts_parse T
    mov r12, rax                        ; operand count
    mov r13, rdx                        ; their array
    .if r12 == 1
        str_eq qword [r13], "fail"
        .if rax != 0
            mov rbx, 42
            mov rcx, [r13]
            opts_fail "something is wrong with '%s' (%d)", rcx, rbx
        .endif
    .endif
    print "all=%d b=%d verbose=%d verbatim=%d jobs=%d number=%u size=%u\n", qword [v_all], qword [v_b], qword [v_verb], qword [v_vbt], qword [v_jobs], qword [v_num], qword [v_size]
    mov rax, qword [v_out]
    .if rax == 0
        mov rax, s_none
    .endif
    print "output=%s keep=%d hex=%d z=%d long=%d globs=%d:", rax, qword [v_keep], qword [v_hex], qword [v_z], qword [v_long], qword [v_ng]
    xor ebx, ebx
    .while rbx u< qword [v_ng]
        print " [%s]", qword [v_globs + rbx*8]
        inc rbx
    .endw
    print "\noperands=%d:", r12
    xor ebx, ebx
    .while rbx u< r12
        opts_operand rbx
        print " [%s]", rax
        inc rbx
    .endw
    .if qword [r13 + r12*8] != 0
        print " NOT-ZERO-TERMINATED"
    .endif
    print "\n"
    quit 0
