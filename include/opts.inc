; =============================================================================
;  opts.inc - command-line options from a table                    (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a, system calls only (no libc; works in _start
;  programs after args_init). Not thread-safe (parse once, at the start).
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11 (like other library calls).
;
;  Declaring the options (anywhere: the table goes to .data by itself)
;    opts_begin NAME, USAGE [, DESCRIPTION]
;                        start table NAME. USAGE is the usage line without
;                        "usage: " ("seek [options] TEXT [PATH...]"); its
;                        first word is the program name in messages.
;                        DESCRIPTION: text printed under it by -h.
;    opts_mode MODE      where options may be (default OPTS_PERMUTE):
;                        OPTS_PERMUTE         anywhere, like GNU tools
;                        OPTS_IN_ORDER        until the first operand (POSIX)
;                        OPTS_OPERANDS_FIRST  operands, then options (find)
;                        + OPTS_LONG_ONLY     long options with one dash
;                                             (-name), like find
;    opts_operands MIN, MAX   how many operands (MAX -1: no limit; the
;                        default is 0, -1)
;    opts_version TEXT   --version prints TEXT and exits 0
;    opts_epilog TEXT    text printed by -h after the list of options
;    opts_status N       exit status for usage errors (default 2)
;    opt_flag   S, L, VAR, HELP [, VALUE]   qword VAR = VALUE (default 1)
;    opt_count  S, L, VAR, HELP             qword VAR + 1 each time
;    opt_number S, L, VAR, META, HELP [, MIN, MAX]   decimal: unsigned, or
;                                           signed (-5, +5) if MIN < 0;
;                                           OPTS_INT_MIN/OPTS_INT_MAX: no limit
;    opt_size   S, L, VAR, META, HELP       bytes: 4096, 4096c, 10k, 2M, 1G, 1T
;                                           (k m g t in either case)
;    opt_string S, L, VAR, META, HELP       qword VAR = pointer to the value
;                                           (the last one given wins)
;    opt_list   S, L, COUNT, ARRAY, MAX, META, HELP   each value appended to
;                                           qword ARRAY[COUNT++], MAX at most
;    opt_choice S, L, VAR, "a|b|c", HELP    qword VAR = index of the word
;    opt_call   S, L, FUNC, META, HELP      FUNC(value) (C ABI; META 0: no
;                                           value, FUNC(0)); FUNC returns
;                                           rax = 0 (ok) or the address of
;                                           a reason (NUL-terminated)
;    opt_optional VALUE  after an option with a value: the value may be
;                        left out (--color, -c; then it is VALUE, a string
;                        read as if typed, or 0 for opt_call: FUNC(0)); a
;                        value only as --color=WHEN or -cWHEN, never from
;                        the next argument. Help: -c, --color[=WHEN]
;    opts_command NAME, TABLE, HELP   a subcommand ("run"): the first
;                        operand picks it, the arguments after it are read
;                        with TABLE (its own options, operands and -h);
;                        options before it with this table. -h lists the
;                        commands with HELP. A table with commands has no
;                        operands of its own; commands may be nested.
;    opts_end            end of the table
;    S = short name as a character ('i') or 0; L = long name as a string
;    ("ignore-case") or 0. META = the value's name in the help ("N").
;    -h / --help (if not taken) and --version (with opts_version) come by
;    themselves.
;
;  Parsing
;    opts_parse NAME     read nk_argv: set the variables, rax = number of
;                        operands (the other arguments), rdx = address of
;                        their array (qwords, a 0 after the last), rcx =
;                        the table that read the last arguments: the chosen
;                        command's table, or NAME if it has no commands
;                        (qword [T + NkOpts.command] = the index of the
;                        command chosen in table T, from 0). -h,
;                        --version: print, exit 0. A mistake: message and
;                        usage on stderr, exit 2 (opts_status).
;    opts_operand I      rax = operand I (from 0), or 0 past the end
;    opts_fail FMT [, args...]   "PROGRAM: <message>" and the usage line on
;                        stderr, exit 2 (as for a bad option); FMT and args
;                        as for eprint. Uses the table of the last opts_parse.
;    opts_help NAME      print the help text to stdout (and return)
;
;  Forms accepted: -i -l = -il, -j 4 = -j4, --jobs 4 = --jobs=4, a long
;  name may be shortened while it is unambiguous (--ign), "--" ends the
;  options, "-" alone is an operand.
; =============================================================================

%ifndef NASMKIT_OPTS_INC
%define NASMKIT_OPTS_INC

%include "syscalls.inc"
%include "fmt.inc"               ; eprint (for opts_fail), io.inc, proc.inc

%ifndef NASMKIT_BUILDING_LIB
extern nk_opts_parse, nk_opts_operand, nk_opts_help
extern nk_opts_fail_begin, nk_opts_fail_end
extern nk_opts_count, nk_opts_list
%endif

%define OPTS_PERMUTE         0
%define OPTS_IN_ORDER        1
%define OPTS_OPERANDS_FIRST  2
%define OPTS_LONG_ONLY       4
%define OPTS_INT_MIN         (-9223372036854775807 - 1)
%define OPTS_INT_MAX         9223372036854775807

; option kinds (the first byte of an entry)
%define NK_OPT_END       0
%define NK_OPT_FLAG      1
%define NK_OPT_COUNT     2
%define NK_OPT_NUMBER    3
%define NK_OPT_SIZE      4
%define NK_OPT_STRING    5
%define NK_OPT_LIST      6
%define NK_OPT_CHOICE    7
%define NK_OPT_CALL      8
%define NK_OPT_CALL0     9
%define NK_OPT_HELP     10
%define NK_OPT_VERSION  11
%define NK_OPT_COMMAND  12      ; a subcommand: long = name, var = its table

; entry flags
%define NK_OPTF_OPTIONAL 1      ; the value may be left out: b is used
%define NK_OPTF_SIGNED   2      ; opt_number with a negative MIN

; the table: a header, then one 64-byte entry per option, then a 0 kind
struc NkOpts
  .usage:   resq 1
  .desc:    resq 1
  .epilog:  resq 1
  .version: resq 1
  .mode:    resq 1
  .min:     resq 1
  .max:     resq 1
  .status:  resq 1
  .count:   resq 1          ; after opts_parse: the operands
  .list:    resq 1
  .command: resq 1          ; after opts_parse: the command chosen (-1: none)
  .entries:
endstruc
struc NkOpt
  .kind:    resb 1
  .short:   resb 1
  .flags:   resb 1          ; NK_OPTF_*
  .pad:     resb 5
  .long:    resq 1
  .var:     resq 1
  .meta:    resq 1
  .help:    resq 1
  .a:       resq 1          ; flag: value; number: min; list: array;
                            ; choice: words; call: function
  .b:       resq 1          ; opt_optional: the value without one (or 0)
  .c:       resq 1          ; number: max; list: max
endstruc

; ------------------------------------------------------------- the table ---

%macro opts_begin 2-3.nolist 0
  %push nk_opts
  %xdefine %$table %1
  %assign %$mode 0
  %assign %$min 0
  %assign %$max -1
  %assign %$status 2
  %assign %$has_version 0
  %assign %$has_epilog 0
  %assign %$n 0             ; entries so far
  %assign %$open 0          ; 1: the last entry may still get opt_optional
  %assign %$lastkind 0
  %assign %$ncmd 0
  %assign %$set_operands 0
  %define %$shorts ","
  %define %$cmds "|"
  [section .rodata]
  %%usage: db %2, 0
  %ifnidn %3, 0
    %%desc: db %3, 0
  %endif
  [section .data]
  align 8
  %1:
    dq %%usage
  %ifnidn %3, 0
    dq %%desc
  %else
    dq 0
  %endif
    dq %$epilog, %$version, %$mode_v, %$min_v, %$max_v, %$status_v, 0, 0, -1
  __SECT__
%endmacro

%macro __nk_opts_in_table 1.nolist
  %ifnctx nk_opts
    %error %1 must be between opts_begin and opts_end
  %endif
%endmacro

%macro opts_mode 1.nolist
  __nk_opts_in_table opts_mode
  %assign %$mode %1
%endmacro
%macro opts_operands 2.nolist
  __nk_opts_in_table opts_operands
  %assign %$min %1
  %assign %$max %2
  %assign %$set_operands 1
%endmacro
%macro opts_status 1.nolist
  __nk_opts_in_table opts_status
  %assign %$status %1
%endmacro
%macro opts_version 1.nolist
  __nk_opts_in_table opts_version
  %assign %$has_version 1
  [section .rodata]
  %$version: db %1, 0
  __SECT__
%endmacro
%macro opts_epilog 1.nolist
  __nk_opts_in_table opts_epilog
  %assign %$has_epilog 1
  [section .rodata]
  %$epilog: db %1, 0
  __SECT__
%endmacro

; __nk_opt_close - the last entry gets no opt_optional: its flag and
; value symbols are 0
%macro __nk_opt_close 0.nolist
  %if %$open
    %$optf_%[%$n] equ 0
    %$optv_%[%$n] equ 0
    %assign %$open 0
  %endif
%endmacro

; __nk_opt KIND, SHORT, LONG, VAR, META, HELP, A, FLAGS, C - one entry
; (b is filled in by opt_optional, or 0)
%macro __nk_opt 9.nolist
  __nk_opts_in_table opt_...
  %ifnctx nk_opts
    %exitmacro
  %endif
  __nk_opt_close
  %assign %$n %$n + 1
  %assign %$open 1
  %assign %$lastkind %1
  %ifnidn %2, 0
    %assign %%c %2
    %if %%c < 33 || %%c > 126 || %%c == '-'
      %error short option name must be a printable character other than '-'
    %endif
    %defstr %%key ,%[%%c],
    __nk_strfind %$shorts, %%key
    %if __nk_pos
      %error short option %2 is in the table twice
    %endif
    %strcat %$shorts %$shorts, %%key
  %endif
  %ifidn %3, 0
    %ifidn %2, 0
      %error an option needs a short name, a long name or both
    %endif
  %endif
  [section .rodata]
  %ifnidn %3, 0
    %%long: db %3, 0
  %endif
  %ifnidn %5, 0
    %%meta: db %5, 0
  %endif
  %%help: db %6, 0
  [section .data]
    db %1, %2, (%8) | %$optf_%[%$n], 0, 0, 0, 0, 0
  %ifnidn %3, 0
    dq %%long
  %else
    dq 0
  %endif
    dq %4
  %ifnidn %5, 0
    dq %%meta
  %else
    dq 0
  %endif
    dq %%help, %7, %$optv_%[%$n], %9
  __SECT__
%endmacro

%macro opt_flag 4-5.nolist 1
  __nk_opt NK_OPT_FLAG, %1, %2, %3, 0, %4, %5, 0, 0
%endmacro
%macro opt_count 4.nolist
  __nk_opt NK_OPT_COUNT, %1, %2, %3, 0, %4, 0, 0, 0
%endmacro
%macro opt_number 5-7.nolist 0, -1
  %if (%6) < 0
    %if (%7) < 0 && (%7) < (%6)       ; (both negative: no overflow)
      %error opt_number: MAX is below MIN
    %endif
    __nk_opt NK_OPT_NUMBER, %1, %2, %3, %4, %5, %6, NK_OPTF_SIGNED, %7
  %else
    __nk_opt NK_OPT_NUMBER, %1, %2, %3, %4, %5, %6, 0, %7
  %endif
%endmacro
%macro opt_size 5.nolist
  __nk_opt NK_OPT_SIZE, %1, %2, %3, %4, %5, 0, 0, 0
%endmacro
%macro opt_string 5.nolist
  __nk_opt NK_OPT_STRING, %1, %2, %3, %4, %5, 0, 0, 0
%endmacro
%macro opt_list 7.nolist
  __nk_opt NK_OPT_LIST, %1, %2, %3, %6, %7, %4, 0, %5
%endmacro
%macro opt_choice 5.nolist
  [section .rodata]
  %%words: db %4, 0
  __SECT__
  __nk_opt NK_OPT_CHOICE, %1, %2, %3, 0, %5, %%words, 0, 0
%endmacro
%macro opt_call 5.nolist
  %ifidn %4, 0
    __nk_opt NK_OPT_CALL0, %1, %2, 0, 0, %5, %3, 0, 0
  %else
    __nk_opt NK_OPT_CALL, %1, %2, 0, %4, %5, %3, 0, 0
  %endif
%endmacro

; opt_optional VALUE - the option before may come without a value
%macro opt_optional 1.nolist
  __nk_opts_in_table opt_optional
  %ifnctx nk_opts
    %exitmacro
  %endif
  %if %$open == 0
    %error opt_optional must follow an option that takes a value
  %elif %$lastkind < NK_OPT_NUMBER || %$lastkind > NK_OPT_CALL
    %error opt_optional must follow an option that takes a value
  %else
    %ifidn %1, 0
      %if %$lastkind != NK_OPT_CALL
        %error opt_optional 0 is only for opt_call (the others need a string)
      %endif
      %$optv_%[%$n] equ 0
    %else
      [section .rodata]
      %%value: db %1, 0
      __SECT__
      %$optv_%[%$n] equ %%value
    %endif
    %$optf_%[%$n] equ NK_OPTF_OPTIONAL
    %assign %$open 0
  %endif
%endmacro

; opts_command NAME, TABLE, HELP - a subcommand read with its own table
%macro opts_command 3.nolist
  __nk_opts_in_table opts_command
  %ifnctx nk_opts
    %exitmacro
  %endif
  %substr %%first %1 1
  %strlen %%len %1
  %if %%len == 0
    %error opts_command: the name is empty
  %elifidn %%first, '-'
    %error opts_command: a command name cannot start with '-'
  %endif
  %strcat %%key "|", %1, "|"
  __nk_strfind %$cmds, %%key
  %if __nk_pos
    %error command %1 is in the table twice
  %endif
  %substr %%rest %%key 2, -1
  %strcat %$cmds %$cmds, %%rest
  %assign %$ncmd %$ncmd + 1
  __nk_opt NK_OPT_COMMAND, 0, %1, %2, 0, %3, 0, 0, 0
  __nk_opt_close
%endmacro

%macro opts_end 0.nolist
  __nk_opts_in_table opts_end
  %ifnctx nk_opts
    %exitmacro
  %endif
  __nk_opt_close
  %if %$ncmd
    %if %$set_operands
      %error a table with commands has no operands (the command tables have them)
    %endif
    %if (%$mode & 3) == OPTS_OPERANDS_FIRST
      %error a table with commands cannot have its operands first (the command comes first)
    %endif
  %endif
  [section .data]
    dq NK_OPT_END, 0, 0, 0, 0, 0, 0, 0
  __SECT__
  %if %$has_version == 0
    %$version equ 0
  %endif
  %if %$has_epilog == 0
    %$epilog equ 0
  %endif
  %$mode_v   equ %$mode
  %$min_v    equ %$min
  %$max_v    equ %$max
  %$status_v equ %$status
  %pop nk_opts
%endmacro

; ------------------------------------------------------------- parsing ---

%macro opts_parse 1.nolist
  __nk_load_c %1
  call nk_opts_parse
%endmacro
%macro opts_operand 1.nolist
  __nk_load_c %1
  call nk_opts_operand
%endmacro
%macro opts_help 1.nolist
  __nk_load_c %1
  call nk_opts_help
%endmacro
%macro opts_fail 1-11.nolist
  call nk_opts_fail_begin               ; "PROGRAM: "
  eprint %{1:-1}
  call nk_opts_fail_end                 ; newline, usage, exit
%endmacro

%endif ; NASMKIT_OPTS_INC
