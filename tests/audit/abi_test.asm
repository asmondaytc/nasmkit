; abi_test.asm - every libnasmkit routine keeps the System V ABI promises:
; rbx, rbp, r12-r15 and rsp unchanged, direction flag clear on return.
; Run with stdin from /dev/null and SDL_AUDIODRIVER=dummy (see run.sh).
%include "fmt.inc"
%include "str.inc"
%include "file.inc"
%include "heap.inc"
%include "vec.inc"
%include "map.inc"
%include "args.inc"
%include "random.inc"
%include "time.inc"
%include "term_ansi.inc"
%include "game.inc"
%include "debug.inc"
%include "simd.inc"
%include "opts.inc"

%define S_RBX 0x1111111111111111
%define S_RBP 0x2222222222222222
%define S_R12 0x3333333333333333
%define S_R13 0x4444444444444444
%define S_R14 0x5555555555555555
%define S_R15 0x6666666666666666

opts_begin abi_opts, "abi_test [options] [FILE...]", "A table for the ABI check."
  opts_version "abi_test 1"
  opt_flag   'a', "all",  opt_a, "a flag"
  opt_number 'n', "num",  opt_n, "N", "a number"
  opt_list   'g', "glob", opt_ng, opt_gs, 2, "GLOB", "a list"
opts_end

section .data
fake_stack: dq 1, prog_name, 0, env1, 0       ; argc, argv[0], NULL, envp, NULL
prog_name:  db "abi_test", 0
env1:       db "NK_ABI=yes", 0
text1:      db "hello world", 0
text2:      db "world", 0
lines:      db "one", 10, "two", 0
utf8txt:    db "日本 é😀", 0xFF, 0
cursor:     dq lines
tcursor:    dq text1
fmt1:       db "%d %s %x %f", 10, 0
argv4:      dq 42, text1, 255, 0x400921FB54442D18   ; 3.14159...
spaced:     db "  trim me  ", 0

section .bss
opt_a:      resq 1
opt_n:      resq 1
opt_ng:     resq 1
opt_gs:     resq 2
saved_rsp:  resq 1
failures:   resq 1
checked:    resq 1
buf:        resb 256
buf2:       resb 256
v:          resb Vec_size
m:          resb Map_size
rd:         resb NkReader_size
tm:         resb Tm_size
iter:       resq 1
block:      resq 1
ren:        resq 1
surface:    resq 1
argc0:      resq 1
argv0:      resq 1
envp0:      resq 1

section .text
global main

; report(name, what) - print a failure
report:
    push rbp
    mov rbp, rsp
    and rsp, -16
    mov rdx, rsi
    mov rsi, rdi
    eprint "ABI FAIL %s: %s\n", rsi, rdx
    inc qword [failures]
    leave
    ret

%macro chk 3                    ; register, sentinel, name-label
  mov rax, %2
  cmp %1, rax
  je %%ok
  lea rdi, [%3]
  lea rsi, [%%what]
  call report
  [section .rodata]
  %%what: db %str(%1), " changed", 0
  __SECT__
%%ok:
%endmacro

; abi ROUTINE [, args...] - call it with sentinels in place, then check
%macro abi 1-7
  [section .rodata]
  %%name: db %str(%1), 0
  __SECT__
  inc qword [checked]
  mov rbx, S_RBX
  mov rbp, S_RBP
  mov r12, S_R12
  mov r13, S_R13
  mov r14, S_R14
  mov r15, S_R15
  mov [saved_rsp], rsp
  %if %0 > 1
    __nk_load_c %{2:-1}
  %endif
  xor eax, eax
  call %1
  mov [scratch_rax], rax
  cmp rsp, [saved_rsp]
  je %%rsp_ok
  mov rsp, [saved_rsp]
  lea rdi, [%%name]
  lea rsi, [rsp_msg]
  call report
%%rsp_ok:
  pushfq
  pop rax
  bt rax, 10                    ; DF
  jnc %%df_ok
  cld
  lea rdi, [%%name]
  lea rsi, [df_msg]
  call report
%%df_ok:
  chk rbx, S_RBX, %%name
  chk rbp, S_RBP, %%name
  chk r12, S_R12, %%name
  chk r13, S_R13, %%name
  chk r14, S_R14, %%name
  chk r15, S_R15, %%name
  mov rax, [scratch_rax]
%endmacro

section .rodata
rsp_msg: db "rsp not restored", 0
df_msg:  db "direction flag left set", 0
section .bss
scratch_rax: resq 1
section .text

main:
    mov [argc0], rdi
    mov [argv0], rsi
    mov [envp0], rdx
    and rsp, -16                ; calls below happen with an aligned stack
    ; a software renderer for the text routines (not under test itself)
    ccall SDL_CreateRGBSurfaceWithFormat, 0, 64, 32, 32, SDL_PIXELFORMAT_RGB888
    mov [surface], rax
    ccall SDL_CreateSoftwareRenderer, rax
    mov [ren], rax

    ; ---- io
    abi nk_strlen, text1
    abi nk_fput_udec, STDOUT, 12345
    abi nk_fput_sdec, STDOUT, -12345
    abi nk_fput_hex, STDOUT, 0xbeef, 8
    abi nk_fput_cstr, STDOUT, text1
    abi nk_parse_udec, text1
    abi nk_errno_str, 2
    ; ---- fmt
    abi nk_vfprint, STDOUT, fmt1, argv4, 4
    abi nk_vsprint, buf, 256, fmt1, argv4, 4
    ; ---- str
    abi nk_str_eq, text1, text2
    abi nk_str_cmp, text1, text2
    abi nk_str_copy, buf, text1, 256
    abi nk_str_cat, buf, text2, 256
    abi nk_str_find, text1, text2
    abi nk_str_chr, text1, 'o'
    abi nk_str_starts, text1, text2
    abi nk_str_ends, text1, text2
    abi nk_str_upper, buf
    abi nk_str_lower, buf
    abi nk_str_trim, spaced
    abi nk_next_token, tcursor, " "
    abi nk_mem_copy, buf2, buf, 100
    abi nk_mem_set, buf2, 'x', 100
    abi nk_mem_eq, buf, buf2, 10
    abi nk_mem_eq, buf, buf2, 3
    abi nk_mem_eq, buf, buf2, 5
    abi nk_mem_eq, buf, buf2, 100
    abi nk_str_chr, text1, 0
    ; ---- simd
    abi nk_cpu_has, CPU_AVX2
    abi nk_cpu_has, CPU_AVX512F
    abi nk_cpu_has, CPU_SSE2
    abi nk_cpu_name, CPU_AVX2
    abi nk_cpu_require, CPU_SSE2
    abi nk_utf8_decode, utf8txt
    abi nk_char_width, 0x65E5
    abi nk_char_width, 0x301
    abi nk_str_width, utf8txt
    abi nk_parse_sdec, "-77z"
    abi nk_parse_hex, "0xff"
    ; ---- heap
    abi nk_mem_alloc, 40
    mov [block], rax
    abi nk_mem_size, qword [block]
    abi nk_mem_realloc, qword [block], 5000
    mov [block], rax
    abi nk_mem_free, qword [block]
    abi nk_mem_alloc_zero, 100
    mov [block], rax
    abi nk_mem_free, qword [block]
    ; ---- vec
    abi nk_vec_init, v, 8
    abi nk_vec_push, v, 7
    abi nk_vec_add, v
    abi nk_vec_at, v, 0
    abi nk_vec_remove, v, 0
    abi nk_vec_pop, v
    abi nk_vec_clear, v
    abi nk_vec_free, v
    ; ---- map
    abi nk_map_init, m
    abi nk_map_set, m, "key", 1
    abi nk_map_setn, m, text1, 5, 2
    abi nk_map_get, m, "key"
    abi nk_map_getn, m, text1, 5
    abi nk_map_slot, m, "other"
    abi nk_map_slotn, m, text2, 3
    abi nk_map_next, m, iter
    abi nk_map_del, m, "key"
    abi nk_map_deln, m, text1, 5
    abi nk_map_free, m
    ; ---- file
    abi nk_read_file, "/proc/self/status"
    mov [block], rax
    abi nk_free_file, qword [block]
    abi nk_write_file, "/dev/null", text1, 5
    abi nk_next_line, cursor
    abi nk_reader_init, rd, STDIN
    abi nk_read_line, rd
    ; ---- args
    mov rdi, [argc0]
    mov rsi, [argv0]
    mov rdx, [envp0]
    abi nk_args_init_main, qword [argc0], qword [argv0], qword [envp0]
    abi nk_arg, 0
    abi nk_getenv, "PATH"
    abi nk_args_init_start, fake_stack
    abi nk_getenv, "NK_ABI"
    ; ---- random, time
    abi nk_rand_seed, 5
    abi nk_rand_seed_os
    abi nk_rand
    abi nk_rand_range, 6
    abi nk_rand_double
    abi nk_time_now
    abi nk_time_mono
    abi nk_sleep_ms, 1
    abi nk_time_format, buf, 64, 1000000000
    abi nk_time_split, 1000000000, tm
    ; ---- terminal (stdin is not a terminal here)
    abi nk_term_goto, 2, 3
    abi nk_term_sgr, 31
    abi nk_term_raw
    abi nk_term_restore
    abi nk_term_size
    abi nk_read_key
    abi nk_read_keycode
    abi nk_term_read_line, buf, 16
    abi nk_term_cleanup
    ; ---- game (dummy audio driver)
    abi nk_text_width, text1, 2
    abi nk_text_draw, qword [ren], 0, 0, 1, text1, 0
    abi nk_text_draw, qword [ren], 32, 0, 2, text1, 1
    abi nk_sound_init
    abi nk_sound_tone, 440, 20, 10, 0
    abi nk_sound_slide, 440, 220, 20, 10, 1
    abi nk_sound_noise, 20, 10, 1
    abi nk_sound_busy
    abi nk_sound_load, "/no/such.wav"
    abi nk_sound_play, 0, 0
    abi nk_sound_free, 0
    ; ---- debug
    abi nk_crash_report_install
    ; ---- opts (no arguments here: argc is 1)
    abi nk_opts_parse, abi_opts
    abi nk_opts_operand, 0
    abi nk_opts_help, abi_opts

    eprint "ABI: %d routine calls checked, %d failure(s)\n", qword [checked], qword [failures]
    mov rax, [failures]
    .if rax
        sys_exit 1
    .endif
    sys_exit 0
