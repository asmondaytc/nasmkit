---
tags: [recipe, layer/ini]
---
# Recipe - Read a Config File

**Goal:** let users change a program's settings in a file such as

```ini
# app.conf
[server]
host = 0.0.0.0
port = 9000
workrs = 8

[log]
verbose = yes
```

with built-in defaults for everything, a clear message with the line number for a bad line, a warning for misspelt settings (`workrs`), and range checks.

Ingredients: [[ini_load]] for the file, [[ini_get]] / [[ini_get_num]] / [[ini_get_bool]] for the values (each with its default), [[ini_at]] to walk all keys, [[arg]] for the file name.

## The program

```nasm
; appconf.asm - settings from a config file, with defaults and checks
;   usage: appconf [CONFIG]        (default: app.conf; a missing file is fine)
%include "ini.inc"
%include "args.inc"
%include "str.inc"
%include "fmt.inc"

section .data
path:     dq default_path               ; the config file to read
host:     dq default_host               ; the settings, with their defaults
port:     dq 8080
workers:  dq 4
verbose:  dq 0
cfg:      dq 0                          ; the handle (0: no file)

section .rodata
default_path: db "app.conf", 0
default_host: db "127.0.0.1", 0
; every setting the program knows: "section", 0, "key", 0 ... and a final 0
known:    db "server", 0, "host", 0
          db "server", 0, "port", 0
          db "server", 0, "workers", 0
          db "log", 0, "verbose", 0
          db 0

section .text
global _start

; is_known(sec, key) -> rax = 1 if the pair is in the known table
proc is_known, sec, key
    uses rbx, r12
    lea rbx, [known]
    .while byte [rbx]
        str_eq rbx, qword [sec]
        mov r12, rax                    ; (r12: strlen may change r8-r11)
        strlen rbx
        lea rbx, [rbx + rax + 1]        ; to the key
        .if r12
            str_eq rbx, qword [key]
            .if rax
                return 1
            .endif
        .endif
        strlen rbx
        lea rbx, [rbx + rax + 1]        ; to the next pair
    .endw
    return 0
endproc

; load_config - read [path] if it exists; stop on a bad line
proc load_config
    uses rbx, r12
    ini_load qword [path]
    .if rax == -ENOENT
        return                          ; no file: the defaults stay
    .endif
    .if rax == -EINVAL
        eprint "%s:%d: not a [section], key = value or comment line\n", qword [path], rdx
        quit 1
    .endif
    or_die "cannot read the config file"
    mov [cfg], rax
    mov rbx, rax
    ; warn about settings the program does not know (typos!)
    xor r12d, r12d
    .repeat
        ini_at rbx, r12                 ; rax = section, rdx = key, r8 = line
        .break rax == 0
        push r8
        push rdx
        push rax
        invoke is_known, rax, rdx
        pop rcx                         ; section
        pop rdx                         ; key
        pop r8                          ; line number
        .if rax == 0
            eprint "%s:%d: unknown setting [%s] %s\n", qword [path], r8, rcx, rdx
        .endif
        inc r12
    .until 0
    ; the values; what is missing keeps its default
    ini_get rbx, "server", "host"
    .if rax
        mov [host], rax                 ; valid until ini_free (at the end)
    .endif
    ini_get_num rbx, "server", "port", qword [port]
    .if rax < 1 || rax > 65535
        eprint "%s: [server] port must be 1 to 65535\n", qword [path]
        quit 1
    .endif
    mov [port], rax
    ini_get_num rbx, "server", "workers", qword [workers]
    mov [workers], rax
    ini_get_bool rbx, "log", "verbose", qword [verbose]
    mov [verbose], rax
endproc

_start:
    args_init
    arg 1
    .if rax
        mov [path], rax
    .endif
    invoke load_config
    print "host=%s port=%d workers=%d verbose=%d\n", qword [host], \
          qword [port], qword [workers], qword [verbose]
    ini_free qword [cfg]                ; (0 is fine)
    sys_exit 0
```
```text
$ ./build/appconf
app.conf:5: unknown setting [server] workrs
host=0.0.0.0 port=9000 workers=4 verbose=1
$ ./build/appconf none.conf
host=127.0.0.1 port=8080 workers=4 verbose=0
$ printf '[server]\nport = 9000\nhost 0.0.0.0\n' > bad.conf; ./build/appconf bad.conf
bad.conf:3: not a [section], key = value or comment line
$ printf '[server]\nport = 99999\n' > p.conf; ./build/appconf p.conf
p.conf: [server] port must be 1 to 65535
```

## Step by step
1. **Defaults first.** Every setting lives in `.data` with its default value. The file only changes what it mentions, and a program without a config file still runs.
2. **Load and sort the errors.** [[ini_load]] returns `-ENOENT` for a missing file (fine here: defaults), `-EINVAL` with the line number in `rdx` for a bad line (report it the way compilers do, `FILE:LINE: message`), or another `-errno` ([[or_die]] prints it).
3. **Unknown keys.** [[ini_at]] walks every key in file order (section in `rax`, key in `rdx`, value in `rcx`, line number in `r8`); each one is looked up in a table of known `section, key` pairs. A typo then gives a warning with its line instead of being silently ignored. The three values are pushed because [[invoke]] clobbers those registers.
4. **Values with defaults.** [[ini_get_num]] and [[ini_get_bool]] take the current value as the default, so a missing key changes nothing. Range checks are the program's job: here the port must be 1 to 65535.
5. **Strings belong to the handle.** `host` points into the handle's memory, so the handle stays open until the end, and [[ini_free]] comes last. Copy strings ([[str_copy]]) if you want to free the handle early.

## Variations
- **Command-line options over the file:** read the file first, then the options with [[opts_parse]] ([[Recipe - Command-Line Options]]), so `-p 9000` wins over the file. [[Application - httpd]] does this with `-c FILE`.
- **Defaults as INI text:** keep a built-in `defaults.ini` string, [[ini_parse]] it, and look a key up in the user's file first and in the defaults second.
- **Several files** (`/etc/app.conf`, then `~/.config/app.conf`): load each that exists and apply them in order with the same `load_config`.
- **Every key of a section**, for lists of things (`[aliases]`, `[mime types]`): walk [[ini_at]] and take the keys whose section matches.

## Pitfalls
- **Case:** `[Server]` and `Port` are not `[server]` and `port`; the unknown-key warning catches this.
- **`rdx` is fleeting:** the line number after `-EINVAL` must be used or saved before the next macro (here it goes straight into [[eprint]]).
- **Comments after values** need a space or tab before the `;` or `#` (`port = 80;x` is the value `80;x`, which [[ini_get_num]] then rejects); see [[ini.inc#The syntax]].

## See also
- [[ini.inc]], [[Recipe - Process Command-Line Arguments]], [[Error Handling]]
