; dupes.inc - shared declarations of dupes (a duplicate-file finder)
%include "fmt.inc"
%include "vec.inc"
%include "heap.inc"
%include "dir.inc"
%include "hash.inc"
%include "args.inc"
%include "term_ansi.inc"
%include "spawn.inc"
%include "thread.inc"

; struct stat fields used (x86-64 Linux)
%define ST_DEV          0
%define ST_INO          8
%define ST_NLINK        16
%define ST_MTIME        88
%define ST_MTIME_NS     96
%define AT_SYMLINK_NOFOLLOW_ 0x100

%define HEAD_BYTES      4096            ; the first hash covers this much

; one regular file found by the scan
struc File
    .path:   resq 1                     ; NUL-terminated, from mem_alloc
    .size:   resq 1
    .dev:    resq 1
    .ino:    resq 1
    .mtime:  resq 1                     ; seconds
    .mtns:   resq 1                     ; and nanoseconds (to see a change)
    .nlink:  resq 1                     ; names the file has (st_nlink)
    .action: resq 1                     ; ACT_* (what -D, -L or -i will do)
    .err:    resq 1                     ; -errno from a parallel step, reported after it
    .state:  resq 1                     ; FS_* below
    .h1:     resq 1                     ; xxh64 of the first HEAD_BYTES
    .h2:     resq 1                     ; xxh64 of the whole file
    .group:  resq 1                     ; 1, 2, ... = in that group of copies
    .prim:   resq 1                     ; path of the file's first name (itself,
                                        ; or the name a hard link belongs to)
endstruc

%define FS_CANDIDATE    0               ; may still have a copy
%define FS_UNIQUE       1               ; ruled out: no other file like it
%define FS_LINK         2               ; another name (hard link) of a file
%define FS_ERROR        3               ; could not be read
%define FS_REPEAT       4               ; the same path found twice (a folder
                                        ; named twice): ignored

; one group of identical files: items [first, first + count) of `files`
; once match_files has sorted them by group
struc Group
    .size:   resq 1                     ; bytes of each file
    .count:  resq 1                     ; how many identical files
    .first:  resq 1                     ; index of the first one in `files`
    .total:  resq 1                     ; items in `files`, hard links included
endstruc

; scan.asm
extern scan_root, files, opt_min, opt_name, opt_hidden, opt_depth, errors
; match.asm
extern match_files, groups, links, repeats, bytes_hashed, same_content, opt_sha, opt_jobs
; act.asm
extern act_choose, act_rule_group, act_plan, act_apply, confirm, human2
extern opt_mode, opt_rule, opt_prefer, nprefer, keep_ref
; ui.asm
extern choose_ui

%define MODE_REPORT     0
%define MODE_DELETE     1               ; -D
%define MODE_LINK       2               ; -L
%define MODE_CHOOSE     3               ; -i: the full-screen chooser
%define ACT_KEEP        0               ; File.action
%define ACT_DELETE      1
%define ACT_LINK        2
%define RULE_OLDEST     0               ; -k: which copy to keep
%define RULE_NEWEST     1
%define RULE_SHORTEST   2
%define RULE_FIRST      3
%define MAX_PREFER      16              ; -K folders
