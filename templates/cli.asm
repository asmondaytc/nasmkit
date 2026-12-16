; {{NAME}}.asm - command-line tool: options, files as operands, a test file
;   {{NAME}} [options] FILE...      (tests: {{NAME}}_test.asm, run with nk test)

%include "args.inc"
%include "opts.inc"
%include "file.inc"
%include "str.inc"
%include "debug.inc"

opts_begin options, "{{NAME}} [options] FILE...", "Count the lines of each FILE."
  opts_operands 1, -1                   ; at least one FILE, no upper limit
  opts_version "{{NAME}} 0.1"
  opt_flag  'q', "quiet",   quiet, "print only the total"
  opt_count 'v', "verbose", verbose, "say more (repeatable: -vv)"
opts_end

section .bss
quiet:   resq 1
verbose: resq 1
total:   resq 1
errors:  resq 1

section .text
global _start

; count_lines(buf, len) -> rax = number of lines (a last line without a
; newline counts too)
proc count_lines, buf, len
    mem_count qword [buf], qword [len], 10
    mov rcx, [len]
    .if rcx != 0
        mov rdx, [buf]
        .if byte [rdx + rcx - 1] != 10
            inc rax
        .endif
    .endif
endproc

; do_file(path) - count one file's lines, print them, add them to the total
proc do_file, path
    uses rbx, r12
    read_file qword [path]              ; rax = data, rdx = length
    .if rax < 0
        mov rbx, rax
        eprint "{{NAME}}: %s: ", qword [path]
        mov rax, rbx
        eprint_errno
        eprint_lit 10
        inc qword [errors]
        return
    .endif
    mov rbx, rax
    invoke count_lines, rbx, rdx
    mov r12, rax
    add [total], r12
    .if qword [quiet] == 0
        print "%8d %s\n", r12, qword [path]
    .endif
    free_file rbx
endproc

_start:
    args_init
    crash_report
    opts_parse options                  ; rax = number of FILEs, rdx = them
    mov rbx, rdx
    .while qword [rbx] != 0
        .if qword [verbose] != 0
            eprint "{{NAME}}: reading %s\n", qword [rbx]
        .endif
        invoke do_file, qword [rbx]
        add rbx, 8
    .endw
    print "%8d total\n", qword [total]
    .if qword [errors] != 0
        quit 1
    .endif
    quit 0
