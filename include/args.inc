; =============================================================================
;  args.inc - command-line arguments and environment variables      (nasmkit)
; =============================================================================
;    args_init           FIRST line of _start (before anything is pushed):
;                        records argc, argv and the environment
;    args_init_main      first line of main (C programs): same, from the
;                        argc/argv/envp that main receives in rdi, rsi, rdx
;    arg I               rax = argv[I] (a NUL-terminated string), or 0 if
;                        there is no such argument. arg 0 is the program.
;    env_get NAME        rax = the value of environment variable NAME, or 0
;                        (NAME may be a literal: env_get "HOME")
;  The count is in [nk_argc]; [nk_argv] and [nk_envp] point to the arrays.
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11 (args_init: rdi, rax, rdx).
; =============================================================================

%ifndef NASMKIT_ARGS_INC
%define NASMKIT_ARGS_INC

%include "syscalls.inc"

%ifndef NASMKIT_BUILDING_LIB
extern nk_args_init_start, nk_args_init_main, nk_arg, nk_getenv
extern nk_argc, nk_argv, nk_envp
%endif

%macro args_init 0.nolist
  mov rdi, rsp
  call nk_args_init_start
%endmacro
%macro args_init_main 0.nolist
  call nk_args_init_main              ; argc, argv, envp already in rdi, rsi, rdx
%endmacro
%macro arg 1.nolist
  __nk_load_c %1
  call nk_arg
%endmacro
%macro env_get 1.nolist
  __nk_load_c %1
  call nk_getenv
%endmacro

%endif ; NASMKIT_ARGS_INC
