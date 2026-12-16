---
tags: [example, application, sockets]
---
# Application - httpd

A small web server for static files, in about 1000 lines over two source files, with no C library. Point a browser at it to look at a directory of HTML pages, pictures or notes. It is the [[net.inc]] model program: [[tcp_listen]], [[tcp_accept]], one forked child per connection, a request read with [[read_line]] on the socket, files sent with `sendfile`, and paths checked so that nothing outside the served directory can be reached.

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
httpd [-p PORT] [-b ADDRESS] [-t SECONDS] [DIR]
```
| Option | Meaning |
|---|---|
| `-p PORT` | port to listen on, default 8080. `-p 0`: any free port; the one chosen is printed |
| `-b ADDRESS` | address to listen on, default `127.0.0.1` (only this machine can connect). `-b 0.0.0.0` serves the whole network |
| `-t SECONDS` | a client must send its whole request within this time (default 10); also the limit for a send that makes no progress |
| `DIR` | the directory to serve, default the current one |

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
`make test` starts it on a free port and drives it from Python: content and headers of many file types, 404, 301, listings with odd names, 13 path traversal attempts (`../`, `%2e%2e`, `%2f`, the absolute form `http://host/../`), symbolic links in and out, malformed requests, a 5 MiB file compared byte for byte, 200 requests in a row, keep-alive and pipelining, a slow client, a client that stops in the middle of a request, a client that sends one byte every half second, and the log lines. See [[Running the Tests]].

## How it is organised
```text
apps/httpd/
  nkproject            name = httpd, sources = src/*.asm, include = include
  include/httpd.inc    the layers, a few numbers (alarm, openat2), shared variables
  src/main.asm         options, opening DIR, listening, the accept loop and fork
  src/serve.asm        one connection: requests, paths, files, listings, the log
```

## One process per connection: main.asm
After the options, `main.asm` opens `DIR` once (`O_DIRECTORY`) and keeps the descriptor: every file is later looked up *beneath* it. Then [[tcp_listen]], and the loop:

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

## Sending a file
The headers are built with [[sprint]] and sent with [[sock_send_all]]. The body goes with the `sendfile` system call: the kernel copies from the file to the socket directly, without the bytes passing through the program, in a loop because one call may send only part of it. A `HEAD` request gets the same headers and no body.

## Slow and silent clients
- [[sock_timeout]] (`-t`, 10 s) makes every `read` and every send give up when nothing moves for that long.
- That is not enough on its own: a client sending one byte every 9 seconds never trips a 10-second limit per read. So the child also calls **`alarm(T)`** before each request: if the whole request head has not arrived in `T` seconds, SIGALRM ends the child. The alarm is switched off while the answer is being sent (a big file to a slow reader may take longer; the send limit covers a reader that stops).
- An idle keep-alive connection is closed the same way after `T` seconds.

When the child is done it calls `shutdown(SHUT_WR)` and reads what the client may still send (each wait at most a second, two seconds in all, enforced by another `alarm`) before `close`. Closing a socket with unread data makes the kernel send a reset, which can destroy the end of the answer before the client has read it.

## The listing
`getdents64` reads the entries into a buffer, `fstatat` tells directories from files (following symbolic links), and an insertion sort with [[str_cmp]] puts the names in order. Each name appears twice in the HTML: in the link, **percent-encoded** (everything except letters, digits and `-._~`, so `a b&c` becomes `a%20b%26c`), and as text, with `& < > " '` written as entities. Up to 4096 entries are listed.

## The log
Each child writes its line with a single `write`: lines from several children running at once never mix, because one `write` to a pipe or a terminal of less than 4 KiB is not interleaved with others. Redirect it to keep it: `httpd > access.log`.

## What it does not do
Request bodies (POST, PUT), byte ranges (`Range:` for resuming downloads or seeking in videos), `If-Modified-Since` caching, compression, HTTPS, IPv6, virtual hosts, CGI. Each could be added in `serve.asm`; HTTPS would need a TLS library (see [[Recipe - Call Any C Function]]) or a proxy in front.

## Things worth copying
- **Fork per connection, SIGCHLD ignored**: the simplest server that does not let one client block the others.
- **Decode first, then check**, and let the kernel check again (`openat2`) for anything that touches the file system on behalf of somebody else.
- **Two kinds of time limit**: per system call ([[sock_timeout]]) and per request (`alarm`).
- **Shut down, then close** a socket after the last answer.
- Copy what you need from [[read_line]]'s buffer before the next call: the request line is kept in `reqline` for the log.

## See also
- [[net.inc]], [[Recipe - TCP Client and Server]], [[Example - http_get]]
- [[Example - echo_server]], [[Recipe - TCP Server]]: the same structure with bare system calls
- [[Multi-file Projects]]
