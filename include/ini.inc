; =============================================================================
;  ini.inc - read INI-style configuration files                     (nasmkit)
; =============================================================================
;      ini_load "app.conf"
;      jerr .no_config                   ; -errno, or -EINVAL with rdx = line
;      mov rbx, rax                      ; the handle
;      ini_get rbx, "server", "host"     ; rax = "localhost" or 0
;      ini_get_num rbx, "server", "port", 8080
;      ini_get_bool rbx, "log", "verbose", 0
;      ini_free rbx
;
;    ini_load PATH            read and parse a file; rax = handle, or -errno
;                             (file errors; rdx = 0), or -EINVAL for a syntax
;                             error with rdx = its line number (from 1)
;    ini_parse BUF, LEN       the same for text in memory (it is copied: BUF
;                             can be freed or changed afterwards)
;    ini_get H, SEC, KEY      rax = the value (a NUL-terminated string), or 0
;                             if there is none. SEC "" (or 0) is the part
;                             before the first [section].
;    ini_get_num H, SEC, KEY, DEFAULT   rax = the value as a signed number
;                             (decimal, -12, or hex 0x1F); DEFAULT if the key
;                             is missing or not a whole number that fits in
;                             64 bits. rdx = 1 if the value came from the
;                             file, 0 if it is DEFAULT.
;    ini_get_bool H, SEC, KEY, DEFAULT  rax = 1 for yes/true/on/1, 0 for
;                             no/false/off/0 (any letter case); DEFAULT if
;                             missing or anything else. rdx as for ini_get_num.
;    ini_count H              rax = number of keys (all sections)
;    ini_at H, I              key number I (0 .. count-1) in file order:
;                             rax = section, rdx = key, rcx = value,
;                             r8 = its line number in the file (from 1;
;                             for a key given twice, the later line);
;                             rax = 0 when I is out of range
;    ini_free H               release everything (H = 0 does nothing)
;
;  The syntax:
;      ; a comment          # also a comment (only at the start of a line,
;      name = top level       or after whitespace in a value: see below)
;      [server]
;      host = localhost
;      greeting = "  spaces kept  "   ; the quotes are removed
;  - A line is blank, a comment (first non-blank character ; or #), a
;    [section] header, or key = value. Anything else is an error.
;  - Whitespace (space, tab, CR) around names and values is removed, so
;    CRLF files work. A UTF-8 byte order mark at the start is skipped.
;  - In a value, ; or # starts a comment when it is the first character or
;    follows a space or tab: "a ; b" -> "a", but "a;b" and "x#1" stay whole.
;  - A value that starts with " ends at the next ": the text between is
;    kept exactly (spaces, ; and #); no escapes, so it cannot hold a ".
;    After the closing quote only a comment may follow.
;  - The first = splits key and value; keys and section names can contain
;    spaces inside. An empty key or section name is an error; an empty
;    value is fine ("").
;  - Names are CASE-SENSITIVE: [Server] and [server] differ, as do Port
;    and port (Python's configparser would make keys lower case).
;  - A key given twice: the later value wins (it keeps the first one's
;    place in ini_at order). A [section] given twice: one section.
;  - No line continuations, no values without =, no NUL bytes.
;  Strings returned are valid until ini_free. Reading from several threads
;  is fine. Out of memory stops the program.
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11 (ini_load and ini_parse
;  also xmm0 and xmm1: they search with mem_chr).
; =============================================================================

%ifndef NASMKIT_INI_INC
%define NASMKIT_INI_INC

%include "syscalls.inc"

%ifndef NASMKIT_BUILDING_LIB
extern nk_ini_load, nk_ini_parse, nk_ini_get, nk_ini_get_num, nk_ini_get_bool
extern nk_ini_count, nk_ini_at, nk_ini_free
%endif

%macro ini_load 1.nolist
  __nk_load_c %1
  call nk_ini_load
%endmacro
%macro ini_parse 2.nolist
  __nk_load_c %1, %2
  call nk_ini_parse
%endmacro
%macro ini_get 3.nolist
  __nk_load_c %1, %2, %3
  call nk_ini_get
%endmacro
%macro ini_get_num 4.nolist
  __nk_load_c %1, %2, %3, %4
  call nk_ini_get_num
%endmacro
%macro ini_get_bool 4.nolist
  __nk_load_c %1, %2, %3, %4
  call nk_ini_get_bool
%endmacro
%macro ini_count 1.nolist
  __nk_load_c %1
  call nk_ini_count
%endmacro
%macro ini_at 2.nolist
  __nk_load_c %1, %2
  call nk_ini_at
%endmacro
%macro ini_free 1.nolist
  __nk_load_c %1
  call nk_ini_free
%endmacro

%endif ; NASMKIT_INI_INC
