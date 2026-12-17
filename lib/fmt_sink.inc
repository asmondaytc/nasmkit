; lib/fmt_sink.inc - the output sink shared by lib/fmt.asm and lib/fmtbuf.asm
%define SINK_CHUNK 512          ; print: write() every 512 bytes

struc Sink
  .buf:    resq 1               ; where bytes go
  .len:    resq 1               ; bytes in buf now
  .cap:    resq 1               ; capacity of buf (for sprint: size - 1)
  .fd:     resq 1               ; >= 0: flush to this fd when full; -1: string;
                                ; -2: grow the NkBuf at .nkbuf
  .total:  resq 1               ; bytes produced in all
  .err:    resq 1               ; first write error (-errno) or 0
  .nkbuf:  resq 1               ; fd -2: the NkBuf (its len is kept in .len)
  .grow:   resq 1               ; fd -2: the routine that makes room (sink_grow,
                                ; lib/fmtbuf.asm: only programs that use NkBuf
                                ; printing link the buffer code)
endstruc

; NkBuf fields (as in buf.inc)
%define NKBUF_DATA 0
%define NKBUF_LEN  8
%define NKBUF_CAP  16
%define SINK_GROW  -2
