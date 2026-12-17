; =============================================================================
;  regex.inc - regular expressions, in time linear in the text      (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a (lib/regex.asm), no libc. A pattern is compiled
;  once to a small program (a Thompson NFA) that a Pike VM runs over the
;  text: every possible way of matching is followed at the same time, one
;  text byte after the other, so the time grows with the text length times
;  the pattern size - never exponentially. (a*)*b on 50 KB of 'a's takes
;  milliseconds, not years. There is no backtracking.
;
;  Syntax (grep -E / Python re, on BYTES: no Unicode classes; UTF-8 text in
;  a pattern still matches as its byte sequence):
;    abc  .  [abc] [a-z] [^...]  \d \w \s \D \W \S  ^ $ \b \B \A \Z
;    ( )  (?: )  a|b  * + ? {n} {n,} {,m} {n,m}  (lazy: *? +? ?? {n,m}?)
;    \t \n \r \f \v \xHH, \ before any punctuation = that byte. Counts up
;    to 1000. Matching is LEFTMOST-FIRST, as in Python, Perl and
;    JavaScript: of the matches starting at the leftmost place, the one the
;    alternatives and quantifiers prefer ("a|ab" on "ab" matches "a").
;    See docs/03 Layers/regex.inc.md for the full table.
;
;  Flags (add them): REGEX_ICASE   ASCII letters in either case
;                    REGEX_MULTILINE  ^ and $ also at line starts and ends
;
;    regex_compile PATTERN, FLAGS   rax = handle, or 0 on a bad pattern:
;                         then rdx = message ("missing )"), rcx = its byte
;                         offset in PATTERN (NUL-terminated)
;    regex_free H                   give the memory back (H = 0: nothing)
;    regex_search H, BUF, LEN       rax = 1 if found, else 0; rdx = match
;                         start, rcx = match end (offsets in BUF)
;    regex_search_from H, BUF, LEN, FROM   the same, from offset FROM on;
;                         the bytes before FROM still count for ^ and \b
;    regex_exec H, BUF, LEN, FROM, CAPS    regex_search_from that also
;                         fills CAPS (2 * (groups + 1) qwords): start and
;                         end of the whole match, then of each ( ) group
;                         in the order of its "("; -1 -1 for a group that
;                         took no part. CAPS is unchanged if rax = 0
;    regex_match H, CSTR            rax = 1 if the WHOLE string matches
;    regex_groups H                 rax = number of ( ) groups
;    regex_find_line H, BUF, LEN    rax = 1 if a line of BUF matches, rdx =
;                         start of the first such line, rcx = its end (at
;                         its '\n' or LEN). Each line is matched alone, like
;                         grep: ^ and $ are its start and end. Fast: it
;                         jumps to the pattern's required text with
;                         mem_find first. Next line: BUF + rcx + 1
;    regex_literal H                rax = text every match contains (0 if
;                         none), rdx = its length, rcx = 1 if the pattern
;                         is exactly that text (with REGEX_ICASE: in any
;                         case)
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11; the searches also
;  xmm0-xmm7 (mem_find, mem_chr inside; regex_match only xmm0, xmm1).
;  The searches return rax = -ENOMEM if a very big pattern finds no memory
;  for its work area. A compiled regex is read-only: any number of threads
;  can search with the same handle at the same time (each call has its own
;  work area, on the stack up to 32 KiB, from the heap above that).
; =============================================================================

%ifndef NASMKIT_REGEX_INC
%define NASMKIT_REGEX_INC

%include "syscalls.inc"
%include "str.inc"               ; mem_find, mem_count ... (and io.inc, proc.inc)

%define REGEX_ICASE      1
%define REGEX_MULTILINE  2

%define REGEX_MAX_REPEAT 1000    ; the biggest count in {n,m}
%define REGEX_MAX_INST   65536   ; the biggest program, in instructions

%ifndef NASMKIT_BUILDING_LIB
extern nk_regex_compile, nk_regex_free, nk_regex_search, nk_regex_search_from
extern nk_regex_exec, nk_regex_match, nk_regex_groups, nk_regex_find_line
extern nk_regex_literal
%endif

%macro regex_compile 2.nolist
  __nk_load_c %1, %2
  call nk_regex_compile
%endmacro
%macro regex_free 1.nolist
  __nk_load_c %1
  call nk_regex_free
%endmacro
%macro regex_search 3.nolist
  __nk_load_c %1, %2, %3
  call nk_regex_search
%endmacro
%macro regex_search_from 4.nolist
  __nk_load_c %1, %2, %3, %4
  call nk_regex_search_from
%endmacro
%macro regex_exec 5.nolist
  __nk_load_c %1, %2, %3, %4, %5
  call nk_regex_exec
%endmacro
%macro regex_match 2.nolist
  __nk_load_c %1, %2
  call nk_regex_match
%endmacro
%macro regex_groups 1.nolist
  __nk_load_c %1
  call nk_regex_groups
%endmacro
%macro regex_find_line 3.nolist
  __nk_load_c %1, %2, %3
  call nk_regex_find_line
%endmacro
%macro regex_literal 1.nolist
  __nk_load_c %1
  call nk_regex_literal
%endmacro

%endif ; NASMKIT_REGEX_INC
