; =============================================================================
;  time.inc - clocks, sleeping, dates                               (nasmkit)
; =============================================================================
;    time_now                 rax = seconds since 1970-01-01 00:00 UTC,
;                             rdx = nanoseconds within that second
;    time_mono                rax = nanoseconds on the monotonic clock (never
;                             jumps; use differences to measure durations)
;    sleep_ms MS              sleep MS milliseconds
;    time_format BUF, SIZE, SECONDS
;                             "YYYY-MM-DD HH:MM:SS" (UTC) into BUF;
;                             rax = length
;    time_split SECONDS, TM   fill a Tm struct (UTC): [TM + Tm.year], .month
;                             (1-12), .day, .hour, .minute, .second,
;                             .weekday (0 = Sunday), .yearday (0-365)
;  All times are UTC: local time zones need the tz database (not provided).
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
; =============================================================================

%ifndef NASMKIT_TIME_INC
%define NASMKIT_TIME_INC

%include "syscalls.inc"

struc Tm
  .year:    resq 1
  .month:   resq 1
  .day:     resq 1
  .hour:    resq 1
  .minute:  resq 1
  .second:  resq 1
  .weekday: resq 1
  .yearday: resq 1
endstruc

%ifndef NASMKIT_BUILDING_LIB
extern nk_time_now, nk_time_mono, nk_sleep_ms, nk_time_format, nk_time_split
%endif

%macro time_now 0.nolist
  call nk_time_now
%endmacro
%macro time_mono 0.nolist
  call nk_time_mono
%endmacro
%macro sleep_ms 1.nolist
  __nk_load_c %1
  call nk_sleep_ms
%endmacro
%macro time_format 3.nolist
  __nk_load_c %1, %2, %3
  call nk_time_format
%endmacro
%macro time_split 2.nolist
  __nk_load_c %1, %2
  call nk_time_split
%endmacro

%endif ; NASMKIT_TIME_INC
