---
tags: [example, application, sockets]
---
# Application - httpd

A small web server for static files, in about 1200 lines over two source files, with no C library. Point a browser at it to look at a directory of HTML pages, pictures or notes. It is the [[net.inc]] model program: [[tcp_listen]], [[tcp_accept]], one forked child per connection, a request read with [[read_line]] on the socket, files sent with `sendfile`, and paths checked so that nothing outside the served directory can be reached.

```text
$ cd ~/site && httpd
httpd: serving . on http://127.0.0.1:8080/
127.0.0.1 "GET / HTTP/1.0" 200 45
127.0.0.1 "GET /notes/ HTTP/1.0" 200 266
127.0.0.1 "GET /../etc/passwd HTTP/1.0" 403 107
127.0.0.1 "GET /notes HTTP/1.1" 301 75
```
One line per request: client address, the request line, the status, the length of the body.

## Using it
```text
httpd [options] [DIR]
```
| Option | Meaning |
|---|---|
| `-c`, `--config FILE` | read the settings from a configuration file (below); options on the command line win over it |
| `-p`, `--port PORT` | port to listen on, default 8080. `-p 0`: any free port; the one chosen is printed |
| `-b`, `--bind ADDRESS` | address to listen on, default `127.0.0.1` (only this machine can connect). `-b 0.0.0.0` serves the whole network |
| `-t`, `--timeout SECONDS` | a client must send its whole request within this time (1-3600, default 10); also the limit for a send that makes no progress |
| `--no-listing` | a directory without `index.html` is a `403`, not a listing |
| `-l`, `--log FILE` | append the log to `FILE` instead of standard output |
| `-q`, `--quiet` | no log |
| `-h`, `--help` | the list of options |
| `DIR` | the directory to serve, default the current one |

The options are read with [[opts.inc]], so the GNU forms work (`--port=8000`, `-p8000`, `--no-l`), and a mistake is named before the usage line (exit status 2):
```text
$ httpd -p 99999
httpd: option -p: '99999' is out of range (0 to 65535)
usage: httpd [options] [DIR]   (httpd -h: help)
```

## A configuration file
For a server you start often with the same settings, put them in a file and give it with `-c` (read with [[ini.inc]]). `apps/httpd/httpd.ini.example` lists every key with its default and an explanation:

| Key | Value | Same as |
|---|---|---|
| `port` | 0-65535 | `-p` |
| `bind` | an IPv4 address | `-b` |
| `root` | the directory to serve; a relative path is taken from **the directory of the configuration file**, so `root = site` next to the file works wherever httpd is started | `DIR` |
| `timeout` | seconds, 1-3600 | `-t` |
| `listing` | `yes` / `no` (also `true`/`false`, `on`/`off`, `1`/`0`) | `--no-listing` |
| `log` | `yes` (standard output), `no`, or a file name to append to | `-l`, `-q` |

The defaults come first, then the file, then the command line: `httpd -c site.ini -p 9000` uses everything in `site.ini` except its port. An unknown key is reported with its file and line and then ignored (a typo should not stop a server, but should not go unnoticed either); a bad value stops httpd before it listens, naming the file, the line and the key, with exit status 2:
```text
$ cat site.ini
port = 8099
root = site
listing = no
color = blue
$ httpd -c site.ini
httpd: site.ini:4: warning: unknown key "color" (ignored)
httpd: serving site on http://127.0.0.1:8099/
127.0.0.1 "GET / HTTP/1.1" 200 15
127.0.0.1 "GET /notes/ HTTP/1.1" 403 107
127.0.0.1 "GET /notes HTTP/1.1" 301 75
127.0.0.1 "GET /notes/a.txt HTTP/1.1" 200 3
$ cat bad.ini
port = 8o80
$ httpd -c bad.ini
httpd: bad.ini:1: port: bad value "8o80" (want a port number, 0-65535)
```
The line numbers come from [[ini_at]], which gives each key's line next to its section and value. The program walks every key with [[ini_at]] rather than asking for the ones it knows with [[ini_get]]: that is how it finds the unknown ones.

What it does with a request:

| Request | Answer |
|---|---|
| a file | `200` with `Content-Type` from the extension (html, txt, css, js, json, png, jpg, gif, svg, pdf, wasm ... any case; unknown: `application/octet-stream`) and `Content-Length` |
| a directory, with `/` at the end | its `index.html`, or else a **listing**: an HTML list of the entries, sorted, sub-directories marked with `/`, names escaped |
| a directory without the `/` | `301` to the same path with `/` (so relative links in the page work) |
| something that does not exist | `404` |
| a path with a `..` segment (also written `%2e%2e`), a symbolic link leading out of `DIR`, a device or FIFO | `403` |
| not HTTP, a bad `%` escape, `%00` | `400`; a request line over 4096 bytes `414`; `HTTP/2.0` `505` |
| a method other than GET and HEAD | `501` with `Allow: GET, HEAD` |

HTTP/1.0 and HTTP/1.1 both work. A 1.1 client keeps the connection open for more requests (**keep-alive**) unless it sends `Connection: close`; a 1.0 client only if it sends `Connection: keep-alive`. Requests sent one after the other without waiting (pipelining) are answered in order. Stop the server with Ctrl+C.

## Building and running
```sh
nkbuild apps/httpd
apps/httpd/build/httpd -p 8000 docs        # then open http://127.0.0.1:8000/
examples/build/http_get 127.0.0.1:8000 /   # or ask it from the terminal
```
`make test` starts it on a free port and drives it from Python: content and headers of many file types, 404, 301, listings with odd names, a listing of 5000 entries and one of 1.1 MB (600 long names full of characters to escape), both complete, 13 path traversal attempts (`../`, `%2e%2e`, `%2f`, the absolute form `http://host/../`), symbolic links in and out, malformed requests, a 5 MiB file compared byte for byte, 200 requests in a row, keep-alive and pipelining, a slow client, a client that stops in the middle of a request, a client that sends one byte every half second, and the log lines (one with a 4 KB request line). Then the configuration file: every key used, the command line winning over it, `-q`, the unknown-key warning, eight bad values and lines with their messages, a missing file. See [[Running the Tests]].

## How it is organised
```text
apps/httpd/
  nkproject            name = httpd, sources = src/*.asm, include = include
  httpd.ini.example    a configuration file with every key, for -c
  include/httpd.inc    the layers, a few numbers (alarm, openat2), shared variables
  src/main.asm         options, the configuration file, opening DIR and the log
                       file, listening, the accept loop and fork
  src/serve.asm        one connection: requests, paths, files, listings, the log
```

## One process per connection: main.asm
After the options and the configuration file, `main.asm` opens the log file if there is one (`O_APPEND`, once, shared by every child) and `DIR` once (`O_DIRECTORY`) and keeps the descriptor: every file is later looked up *beneath* it. Then [[tcp_listen]], and the loop:

```nasm
    .while 1
        tcp_accept r13
        ...
        sys_fork
        .if rax == 0                    ; the child serves this client
            sys_close r13
            invoke serve_client, rbx, r12
            sys_exit 0
        .endif
        sys_close rbx                   ; the parent: the child owns it now
    .endw
```
**Why fork, and not one client at a time?** A server that serves clients one after the other is shorter, but one slow or stuck client (a phone on a bad network, a browser that opens a connection "just in case") stops everybody else for as long as it takes. With a child per connection the parent is back in `accept` at once, and the kernel shares the time. It also isolates mistakes: a crash in a child loses one request, not the server. The price is a `fork` per connection, which on Linux costs well under a millisecond (`make test` does 200 requests in about 0.1 s): fine for a personal server, not for ten thousand connections at once, which would need `epoll` and non-blocking sockets ([[sys_epoll_wait]]).

Two signal settings make this work: SIGCHLD is ignored, so the kernel removes finished children by itself (no zombies, no `wait` calls), and SIGPIPE is ignored, so a client that disconnects while a file is being sent gives an error code instead of killing the child.

## A request: serve.asm
`serve_client` sets [[sock_timeout]] on the socket, puts a [[reader_init]] reader on it, and loops over requests:

1. **`read_request`**: the request line and the headers, each with [[read_line]] (a line over 64 KiB or cut off is a `400`). The request line is copied, with control characters replaced, for the log. Only three headers matter: `Connection` (close / keep-alive), and `Content-Length` / `Transfer-Encoding`, which mean a body follows that this server does not read, so the connection is closed after the answer.
2. **`decode_target`**: `/a%20b/c.txt?x=1` becomes `/a b/c.txt`: the query is dropped, `%XX` escapes are decoded (a bad one or `%00` is a `400`), and then every segment between slashes is checked: a `..` segment is a `403`. Decoding first and checking afterwards is what catches `%2e%2e`.
3. **`respond`**: the leading slashes go, the rest is opened relative to `DIR`, then `fstat` decides: a regular file is sent, a directory gets its `index.html` or a listing, anything else is a `403`.

## Staying inside DIR: two locks
The `..` check of step 2 is the first lock. The second is the kernel's: files are opened with **`openat2`** and `RESOLVE_BENEATH`, which refuses (`-EXDEV`) any path that would leave `DIR` in any way: `..`, an absolute symbolic link, a relative one that climbs out. So a link like `DIR/oops -> /etc/passwd` gives `403`, while a link to a file inside `DIR` works. On a kernel older than 5.6 (no `openat2`) the server falls back to plain `openat`, and the `..` check alone remains; symbolic links in `DIR` are then followed wherever they point. Absolute request paths cannot escape either: `GET //etc/passwd` asks for `DIR/etc/passwd`.

Files are opened with `O_NONBLOCK`, so a FIFO in `DIR` cannot make the child wait for a writer; it is refused as "not a regular file".

## Building the answer: one send
Every answer is built in a growing buffer ([[buf.inc]]) before anything is sent: `put_head` empties the per-connection buffer `out` and appends the status line and the headers with [[buf_print]]; an error page, a redirect or a listing is built in a second buffer, `body`, with [[buf_print]], [[buf_str]] and [[buf_byte]], and appended to `out` (not for `HEAD`), so the whole reply leaves in **one** [[sock_send_all]]: one system call, and usually one TCP packet for a small reply instead of two. The buffers are in `.bss` and start empty (all zeros); each forked child has its own copy, grows it as needed, reuses it with [[buf_clear]] for the next request on a keep-alive connection, and frees it when the connection ends. There is no size to choose and nothing is cut: a `Location:` header or a listing page is as long as it needs to be.

## Sending a file
The headers are built in `out` as above and sent with [[sock_send_all]]. The body goes with the `sendfile` system call: the kernel copies from the file to the socket directly, without the bytes passing through the program, in a loop because one call may send only part of it. A `HEAD` request gets the same headers and no body.

## Slow and silent clients
- [[sock_timeout]] (`-t`, 10 s) makes every `read` and every send give up when nothing moves for that long.
- That is not enough on its own: a client sending one byte every 9 seconds never trips a 10-second limit per read. So the child also calls **`alarm(T)`** before each request: if the whole request head has not arrived in `T` seconds, SIGALRM ends the child. The alarm is switched off while the answer is being sent (a big file to a slow reader may take longer; the send limit covers a reader that stops).
- An idle keep-alive connection is closed the same way after `T` seconds.

When the child is done it calls `shutdown(SHUT_WR)` and reads what the client may still send (each wait at most a second, two seconds in all, enforced by another `alarm`) before `close`. Closing a socket with unread data makes the kernel send a reset, which can destroy the end of the answer before the client has read it.

## The listing
`getdents64` reads the entries into a growing buffer ([[buf_reserve]] 64 KiB, then [[buf_commit]] what the call returned, until it returns 0), `fstatat` tells directories from files (following symbolic links), the names' addresses go into a [[vec.inc|Vec]], and [[vec_sort_unstable]] with a [[str_cmp]] comparison puts them in order. Each name appears twice in the HTML: in the link, **percent-encoded** (everything except letters, digits and `-._~`, so `a b&c` becomes `a%20b%26c`), and as text, with `& < > " '` written as entities. The page is built in `body` and has no limit: earlier versions used fixed buffers (1 MiB of entries, 4096 names, a 1 MiB page) and cut longer listings silently; `make test` lists 5000 entries and a 1.1 MB page in full.

## The log
Each child builds its line in a buffer ([[buf_clear]], [[buf_print]]) and writes it with a single [[buf_write]]: lines from several children running at once never mix, because one `write` to a pipe or a terminal of less than 4 KiB is not interleaved with others, and a file opened with `O_APPEND` (`-l FILE`, `log = FILE`) gets each `write` added at its end whole. Nothing is cut, however long the request line. Keep it with `-l access.log` or `httpd > access.log`.

## What it does not do
Request bodies (POST, PUT), byte ranges (`Range:` for resuming downloads or seeking in videos), `If-Modified-Since` caching, compression, HTTPS, IPv6, virtual hosts, CGI. Each could be added in `serve.asm`; HTTPS would need a TLS library (see [[Recipe - Call Any C Function]]) or a proxy in front.

## Things worth copying
- **Fork per connection, SIGCHLD ignored**: the simplest server that does not let one client block the others.
- **Decode first, then check**, and let the kernel check again (`openat2`) for anything that touches the file system on behalf of somebody else.
- **Two kinds of time limit**: per system call ([[sock_timeout]]) and per request (`alarm`).
- **Shut down, then close** a socket after the last answer.
- Copy what you need from [[read_line]]'s buffer before the next call: the request line is kept in `reqline` for the log.
- **Build, then send once**: a growing buffer per connection for the whole reply.
- **Defaults, then the file, then the command line**: keep "given on the command line" apart (here: -1 or 0 until an option sets it) and apply it last.

## See also
- [[net.inc]], [[Recipe - TCP Client and Server]], [[Example - http_get]]
- [[buf.inc]], [[ini.inc]], [[opts.inc]]
- [[Example - echo_server]], [[Recipe - TCP Server]]: the same structure with bare system calls
- [[Multi-file Projects]]
