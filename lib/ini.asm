; =============================================================================
;  lib/ini.asm - INI-style configuration files for ini.inc            (nasmkit)
; =============================================================================
;  Ini *nk_ini_load(const char *path)     -> handle, -errno (rdx = 0) or
;                                            -EINVAL (rdx = line number)
;  Ini *nk_ini_parse(const char *buf, long len)   the same for memory
;  char *nk_ini_get(Ini *h, const char *sec, const char *key)  value or 0
;  long nk_ini_get_num(Ini *h, sec, key, long dflt)   rdx = 1 if from the file
;  long nk_ini_get_bool(Ini *h, sec, key, long dflt)  rdx = 1 if from the file
;  long nk_ini_count(Ini *h)
;  char *nk_ini_at(Ini *h, long i)        rax = section, rdx = key, rcx = value,
;                                         r8 = line number
;  void nk_ini_free(Ini *h)
;
;  The text is copied once; names and values are cut out of the copy in
;  place (a NUL written after each). sections: a Map from section name to a
;  heap Map from key to the entry's index in ents, a Vec of {section, key,
;  value} in file order. The syntax is described in include/ini.inc.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "ini.inc"
%include "map.inc"
%include "vec.inc"

struc Ini
  .text: resq 1                 ; the copy (len + 1 bytes)
  .secs: resb Map_size          ; section name -> Map* of its keys
  .ents: resb Vec_size          ; IniEnt, in file order
endstruc

struc IniEnt
  .sec: resq 1
  .key: resq 1
  .val: resq 1
  .line: resq 1                 ; line number of the value (from 1)
endstruc

section .rodata
empty:    db 0
bools:    db "yes", 0, "true", 0, "on", 0, "1", 0, 0      ; -> 1
          db "no", 0, "false", 0, "off", 0, "0", 0, 0     ; -> 0

section .text
global nk_ini_load, nk_ini_parse, nk_ini_get, nk_ini_get_num, nk_ini_get_bool
global nk_ini_count, nk_ini_at, nk_ini_free
extern nk_mem_alloc, nk_mem_alloc_zero, nk_mem_free, nk_mem_copy, nk_mem_chr
extern nk_map_init, nk_map_slot, nk_map_get, nk_map_next, nk_map_free
extern nk_vec_init, nk_vec_add, nk_vec_at, nk_vec_free
extern nk_read_file, nk_free_file, nk_oom

; is_ws: ZF = 1 if al is a space, tab or CR
%macro is_ws 0
  cmp al, ' '
  je %%y
  cmp al, 9
  je %%y
  cmp al, 13
%%y:
%endmacro

; -----------------------------------------------------------------------------
; nk_ini_load(path)
; -----------------------------------------------------------------------------
nk_ini_load:
    push rbx
    push r12
    push r13
    call nk_read_file                   ; rax = data or -errno, rdx = size
    cmp rax, -4095
    jae .ferr
    mov rbx, rax
    mov rdi, rax
    mov rsi, rdx
    call nk_ini_parse
    mov r12, rax
    mov r13, rdx
    mov rdi, rbx
    call nk_free_file
    mov rax, r12
    mov rdx, r13
    jmp .out
.ferr:
    xor edx, edx
.out:
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_ini_parse(buf, len)
;   rbx = Ini, r12 = cursor, r13 = end of text, r14 = line number,
;   r15 = current section's key Map (0: none yet)
;   locals: [rbp-8] current section name, [rbp-16] next line start,
;           [rbp-24] key start, [rbp-32] key end, [rbp-40] value start,
;           [rbp-48] value end, [rbp-56] end of a quoted value's line
; -----------------------------------------------------------------------------
%define CURSEC  qword [rbp - 8]
%define NEXTL   qword [rbp - 16]
%define KEYS    qword [rbp - 24]
%define KEYE    qword [rbp - 32]
%define VALS    qword [rbp - 40]
%define VALE    qword [rbp - 48]
%define QEND    qword [rbp - 56]
nk_ini_parse:
    push rbp
    mov rbp, rsp
    sub rsp, 64
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    mov r12, rdi
    mov r13, rsi
    mov edi, Ini_size
    call nk_mem_alloc_zero
    test rax, rax
    jz nk_oom
    mov rbx, rax
    lea rdi, [rbx + Ini.secs]
    call nk_map_init
    lea rdi, [rbx + Ini.ents]
    mov esi, IniEnt_size
    call nk_vec_init
    lea rdi, [r13 + 1]
    call nk_mem_alloc
    test rax, rax
    jz nk_oom
    mov [rbx + Ini.text], rax
    mov rdi, rax
    mov rsi, r12
    mov rdx, r13
    call nk_mem_copy
    mov r12, [rbx + Ini.text]
    add r13, r12                        ; end
    mov byte [r13], 0
    ; a UTF-8 byte order mark
    mov rax, r13
    sub rax, r12
    cmp rax, 3
    jb .start
    cmp word [r12], 0xBBEF
    jne .start
    cmp byte [r12 + 2], 0xBF
    jne .start
    add r12, 3
.start:
    xor r14d, r14d
    xor r15d, r15d
    lea rax, [empty]
    mov CURSEC, rax

.line:
    cmp r12, r13
    jae .done
    inc r14
    ; the line is r12 .. r8 (r8 = newline or end)
    mov rdi, r12
    mov rsi, r13
    sub rsi, r12
    mov edx, 10
    call nk_mem_chr
    test rax, rax
    jnz .have_nl
    mov rax, r13
.have_nl:
    lea rcx, [rax + 1]
    mov NEXTL, rcx
    mov KEYE, rax                       ; (line end, for now)
    mov rdi, r12                        ; a NUL byte in the line?
    mov rsi, rax
    sub rsi, r12
    xor edx, edx
    call nk_mem_chr
    test rax, rax
    jnz .error
    mov rsi, r12                        ; rsi = start, rdi = end, trimmed
    mov rdi, KEYE
    call trim
    cmp rsi, rdi
    je .next
    mov al, [rsi]
    cmp al, ';'
    je .next
    cmp al, '#'
    je .next
    cmp al, '['
    je .section

    ; ---- key = value
    mov KEYS, rsi
    mov VALE, rdi                       ; (line end, trimmed)
    mov rdx, rdi
    mov rdi, rsi
    mov rsi, rdx
    sub rsi, rdi
    mov edx, '='
    call nk_mem_chr
    test rax, rax
    jz .error
    lea rcx, [rax + 1]
    mov VALS, rcx
    mov rsi, KEYS                       ; trim the key
    mov rdi, rax
    call trim
    cmp rsi, rdi
    je .error                           ; empty key
    mov KEYE, rdi
    mov rsi, VALS                       ; trim the value
    mov rdi, VALE
    call trim
    cmp rsi, rdi
    je .value_ok                        ; empty
    cmp byte [rsi], '"'
    je .quoted
    ; unquoted: a ; or # at the start or after a blank starts a comment
    mov rcx, rsi
.scan:
    cmp rcx, rdi
    jae .value_ok
    mov al, [rcx]
    cmp al, ';'
    je .maybe_comment
    cmp al, '#'
    jne .scan_next
.maybe_comment:
    cmp rcx, rsi
    je .cut
    mov al, [rcx - 1]
    cmp al, ' '
    je .cut
    cmp al, 9
    je .cut
.scan_next:
    inc rcx
    jmp .scan
.cut:
    mov rdi, rcx
    call trim                           ; (rsi stays: it was trimmed)
    jmp .value_ok
.quoted:
    inc rsi
    mov VALS, rsi
    mov QEND, rdi
    mov rdx, rdi
    mov rdi, rsi
    mov rsi, rdx
    sub rsi, rdi
    mov edx, '"'
    call nk_mem_chr
    test rax, rax
    jz .error                           ; no closing quote
    mov rcx, rax                        ; after it: nothing or a comment
    inc rcx
    mov rdx, QEND
.after_q:
    cmp rcx, rdx
    jae .q_ok
    mov dl, [rcx]
    cmp dl, ';'
    je .q_ok
    cmp dl, '#'
    je .q_ok
    cmp dl, ' '
    je .q_blank
    cmp dl, 9
    jne .error
.q_blank:
    mov rdx, QEND
    inc rcx
    jmp .after_q
.q_ok:
    mov rsi, VALS
    mov rdi, rax
.value_ok:
    mov VALS, rsi
    mov VALE, rdi
    ; the global section, on its first key
    test r15, r15
    jnz .add
    lea rdi, [empty]
    call section_map
    mov r15, rax
.add:
    ; cut the strings: NUL after the key and after the value
    mov rax, KEYE
    mov byte [rax], 0
    mov rax, VALE
    mov byte [rax], 0
    mov rdi, r15
    mov rsi, KEYS                       ; (the line was trimmed: the key's start)
    call nk_map_slot                    ; rax = &index, rdx = 1 if new
    test rdx, rdx
    jz .again
    mov rcx, [rbx + Ini.ents + Vec.len]
    mov [rax], rcx                      ; the index of the entry made next
    lea rdi, [rbx + Ini.ents]
    call nk_vec_add                     ; rax = new entry
    mov rcx, CURSEC
    mov [rax + IniEnt.sec], rcx
    mov rcx, KEYS
    mov [rax + IniEnt.key], rcx
    mov rcx, VALS
    mov [rax + IniEnt.val], rcx
    mov [rax + IniEnt.line], r14
    jmp .next
.again:                                 ; a key seen before: the new value wins
    mov rax, [rax]
    imul rax, rax, IniEnt_size
    add rax, [rbx + Ini.ents + Vec.data]
    mov rcx, VALS
    mov [rax + IniEnt.val], rcx
    mov [rax + IniEnt.line], r14
    jmp .next

    ; ---- [section]
.section:
    mov KEYE, rdi                       ; trimmed line end
    lea rax, [rsi + 1]
    mov KEYS, rax
    mov rdx, rdi
    mov rdi, rax
    mov rsi, rdx
    sub rsi, rdi
    mov edx, ']'
    call nk_mem_chr
    test rax, rax
    jz .error
    mov VALE, rax                       ; the ]
    lea rcx, [rax + 1]                  ; after it: nothing or a comment
    cmp rcx, KEYE
    jae .s_name
.s_after:
    mov dl, [rcx]
    cmp dl, ';'
    je .s_name
    cmp dl, '#'
    je .s_name
    cmp dl, ' '
    je .s_blank
    cmp dl, 9
    jne .error
.s_blank:
    inc rcx
    cmp rcx, KEYE
    jb .s_after
.s_name:
    mov rsi, KEYS
    mov rdi, VALE
    call trim
    cmp rsi, rdi
    je .error                           ; []
    mov byte [rdi], 0
    mov CURSEC, rsi
    mov rdi, rsi
    call section_map
    mov r15, rax

.next:
    mov r12, NEXTL
    jmp .line

.done:
    mov rax, rbx
    xor edx, edx
    jmp .out
.error:
    mov rdi, rbx
    call nk_ini_free
    mov rax, -EINVAL
    mov rdx, r14
.out:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret

; trim: rsi = start, rdi = end -> blanks (space, tab, CR) removed from both
; ends; clobbers al
trim:
.left:
    cmp rsi, rdi
    jae .right
    mov al, [rsi]
    is_ws
    jne .right
    inc rsi
    jmp .left
.right:
    cmp rdi, rsi
    jbe .done
    mov al, [rdi - 1]
    is_ws
    jne .done
    dec rdi
    jmp .right
.done:
    ret

; section_map(name in rdi) -> rax = its key Map, made if new (rbx = Ini)
section_map:
    push r12
    lea rsi, [rdi]
    lea rdi, [rbx + Ini.secs]
    call nk_map_slot                    ; rax = &value, rdx = 1 if new
    test rdx, rdx
    jz .old
    mov r12, rax
    mov edi, Map_size
    call nk_mem_alloc
    test rax, rax
    jz nk_oom
    mov [r12], rax
    mov rdi, rax
    call nk_map_init
    mov rax, [r12]
    pop r12
    ret
.old:
    mov rax, [rax]
    pop r12
    ret

; -----------------------------------------------------------------------------
; nk_ini_get(h, sec, key) -> rax = value or 0; rcx = the entry (internal use)
; -----------------------------------------------------------------------------
nk_ini_get:
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rdi
    mov r12, rdx                        ; key
    test rsi, rsi
    jnz .sec
    lea rsi, [empty]
.sec:
    lea rdi, [rbx + Ini.secs]
    call nk_map_get                     ; rax = key Map, rdx = found
    test rdx, rdx
    jz .none
    mov rdi, rax
    mov rsi, r12
    call nk_map_get                     ; rax = entry index
    test rdx, rdx
    jz .none
    imul rax, rax, IniEnt_size
    add rax, [rbx + Ini.ents + Vec.data]
    mov rax, [rax + IniEnt.val]
    jmp .out
.none:
    xor eax, eax
.out:
    add rsp, 8
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_ini_get_num(h, sec, key, dflt) -> rax, rdx = 1 if from the file
; -----------------------------------------------------------------------------
nk_ini_get_num:
    push rbx
    mov rbx, rcx                        ; default
    call nk_ini_get
    test rax, rax
    jz .default
    mov rsi, rax
    xor r8d, r8d                        ; 1 = negative
    mov al, [rsi]
    cmp al, '+'
    je .sign
    cmp al, '-'
    jne .digits
    inc r8d
.sign:
    inc rsi
.digits:
    xor eax, eax                        ; the magnitude
    cmp byte [rsi], '0'
    jne .dec
    mov cl, [rsi + 1]
    or cl, 0x20
    cmp cl, 'x'
    je .hex
.dec:
    cmp byte [rsi], 0
    je .default                         ; no digits
.dloop:
    movzx ecx, byte [rsi]
    test ecx, ecx
    jz .dec_end
    sub ecx, '0'
    cmp ecx, 9
    ja .default
    mov edx, 10
    mul rdx
    jc .default
    add rax, rcx
    jc .default
    inc rsi
    jmp .dloop
.dec_end:                               ; fits: <= 2^63 - 1, or 2^63 if negative
    test r8d, r8d
    jnz .neg_check
    test rax, rax
    js .default
    jmp .found
.neg_check:
    mov rcx, 0x8000000000000000
    cmp rax, rcx
    ja .default
    jmp .apply_sign
.hex:
    add rsi, 2
    cmp byte [rsi], 0
    je .default
    xor edx, edx                        ; digit count
.hloop:
    movzx ecx, byte [rsi]
    test ecx, ecx
    jz .apply_sign
    lea r9d, [rcx - '0']
    cmp r9d, 9
    jbe .hdigit
    or ecx, 0x20
    lea r9d, [rcx - 'a']
    cmp r9d, 5
    ja .default
    add r9d, 10
.hdigit:
    inc edx
    cmp edx, 16
    ja .default                         ; more than 64 bits
    shl rax, 4
    or rax, r9
    inc rsi
    jmp .hloop
.apply_sign:
    test r8d, r8d
    jz .found
    neg rax
.found:
    mov edx, 1
    pop rbx
    ret
.default:
    mov rax, rbx
    xor edx, edx
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_ini_get_bool(h, sec, key, dflt) -> rax = 1 / 0, rdx = 1 if from the file
; -----------------------------------------------------------------------------
nk_ini_get_bool:
    push rbx
    mov rbx, rcx
    call nk_ini_get
    test rax, rax
    jz .default
    lea rsi, [bools]                    ; the words, each NUL-terminated
    xor r8d, r8d                        ; 0: true words, 1: false words
.word:
    cmp byte [rsi], 0
    jne .cmp
    inc rsi                             ; end of a list
    inc r8d
    cmp r8d, 2
    jb .word
    jmp .default
.cmp:
    xor ecx, ecx
.char:
    movzx edx, byte [rax + rcx]
    lea r9d, [rdx - 'A']
    cmp r9d, 25
    ja .lower
    or edx, 0x20
.lower:
    cmp dl, [rsi + rcx]
    jne .skip
    test dl, dl
    jz .match
    inc rcx
    jmp .char
.skip:                                  ; to the next word
    cmp byte [rsi], 0
    je .skipped
    inc rsi
    jmp .skip
.skipped:
    inc rsi
    jmp .word
.match:
    mov eax, 1
    sub eax, r8d
    mov edx, 1
    pop rbx
    ret
.default:
    mov rax, rbx
    xor edx, edx
    pop rbx
    ret

; -----------------------------------------------------------------------------
nk_ini_count:
    mov rax, [rdi + Ini.ents + Vec.len]
    ret

nk_ini_at:
    cmp rsi, [rdi + Ini.ents + Vec.len]
    jae .none
    imul rsi, rsi, IniEnt_size
    add rsi, [rdi + Ini.ents + Vec.data]
    mov rax, [rsi + IniEnt.sec]
    mov rdx, [rsi + IniEnt.key]
    mov rcx, [rsi + IniEnt.val]
    mov r8, [rsi + IniEnt.line]
    ret
.none:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    xor r8d, r8d
    ret

; -----------------------------------------------------------------------------
; nk_ini_free(h): every key Map, the section Map, the entries, the text
; -----------------------------------------------------------------------------
nk_ini_free:
    test rdi, rdi
    jz .ret
    push rbx
    push r12
    push r13
    mov rbx, rdi
    xor r13d, r13d                      ; the map_next cursor
    push r13
.each:
    lea rdi, [rbx + Ini.secs]
    mov rsi, rsp
    call nk_map_next                    ; rdx = key Map
    test rax, rax
    jz .maps_done
    mov r12, rdx
    mov rdi, rdx
    call nk_map_free
    mov rdi, r12
    call nk_mem_free
    jmp .each
.maps_done:
    pop r13
    lea rdi, [rbx + Ini.secs]
    call nk_map_free
    lea rdi, [rbx + Ini.ents]
    call nk_vec_free
    mov rdi, [rbx + Ini.text]
    call nk_mem_free
    mov rdi, rbx
    call nk_mem_free
    pop r13
    pop r12
    pop rbx
.ret:
    ret
