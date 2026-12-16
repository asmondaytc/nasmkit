; nkdu.inc - shared declarations of nkdu (a disk usage browser)
%include "fmt.inc"
%include "vec.inc"
%include "map.inc"
%include "heap.inc"
%include "dir.inc"
%include "thread.inc"
%include "time.inc"
%include "buf.inc"
%include "term_ansi.inc"

; struct stat of x86-64 Linux (fstatat), with the real field sizes, so
; nklint can check every access (syscalls.inc only has st_mode, st_size)
struc KStat
    .dev:     resq 1
    .ino:     resq 1
    .nlink:   resq 1
    .mode:    resd 1
    .uid:     resd 1
    .gid:     resd 1
    .pad0:    resd 1
    .rdev:    resq 1
    .size:    resq 1                    ; bytes (the apparent size)
    .blksize: resq 1
    .blocks:  resq 1                    ; 512-byte blocks really used
    .times:   resq 6                    ; atime, mtime, ctime (s, ns)
    .unused:  resq 3
endstruc

; one entry of the tree: a file, a directory, a link ... The name follows
; the struct in the same heap block.
struc Node
    .parent: resq 1                     ; 0 for the top
    .size:   resq 1                     ; bytes: itself and all below it
    .items:  resq 1                     ; entries below it (not itself)
    .kids:   resq 1                     ; Vec of Node pointers (directories), or 0
    .dev:    resq 1
    .ino:    resq 1
    .type:   resq 1                     ; DT_*
    .flags:  resq 1                     ; F_* below
    .name:                              ; NUL-terminated, the rest of the block
endstruc

%define F_ERROR    1                    ; could not be read (or stat'ed)
%define F_SUBERR   2                    ; something below could not be read
%define F_HLINK    4                    ; another name of a file counted elsewhere

; scan.asm
extern scan_tree, tree_totals, node_path, node_free_kids, kids_sort
extern top_node, nfiles, ndirs, errors, scan_rescan
extern opt_xdev, opt_hidden, opt_apparent, opt_jobs, nexclude, excludes
; ui.asm
extern browse
; delete.asm
extern delete_node, del_error, del_failed
; main.asm
extern human

%define SORT_SIZE   0                   ; kids_sort orders
%define SORT_NAME   1
%define MAX_EXCLUDE 64                  ; -e patterns
