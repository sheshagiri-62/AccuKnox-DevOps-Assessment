# Wisecow application overview

## Purpose

Wisecow is a small Bash-based HTTP server that returns a randomly generated
fortune rendered by cowsay. The application is intended for local and
container-style demonstrations rather than production traffic.

## Source and entry point

- Language: Bash
- Entry point: `wisecow/wisecow.sh`
- Interpreter: `/usr/bin/env bash`
- Listening port: TCP 4499
- Protocol: plain HTTP over TCP
- Upstream commit: `32b220c9deecb46d621f6c849599d838b39ad488`

The script calls `main` at the end of the file. `main` checks prerequisites,
prints a startup message, and enters an infinite listener loop.

## Runtime dependencies

| Dependency | Purpose |
| --- | --- |
| Bash | Executes the script and shell functions |
| `fortune` | Generates a random quotation |
| `cowsay` | Converts the quotation to ASCII art |
| OpenBSD `netcat` (`nc`) | Opens the TCP listener and transfers request/response bytes |
| `mkfifo` | Creates the named pipe used by the response path |
| `cat` | Reads the named pipe for response delivery |
| `sleep` | Adds a short delay between listener cycles |

Ubuntu installs `fortune` and `cowsay` under `/usr/games`; that directory must
be in `PATH`.

## Request lifecycle

1. `main` calls `prerequisites`.
2. `prerequisites` checks that `cowsay` and `fortune` are executable.
3. The script removes any existing file named `response`.
4. `mkfifo response` creates a named pipe.
5. The loop starts `cat response | nc -lN 4499 | handleRequest`.
6. `nc` accepts a TCP connection and emits the request bytes.
7. `handleRequest` calls `get_api`, which reads the first request line.
8. `handleRequest` runs `fortune` to generate a quotation.
9. The quotation is passed to `cowsay`.
10. A minimal HTTP/1.1 response is written to the named pipe.
11. `cat response` sends the response through the `nc` pipeline.
12. The loop sleeps for 0.01 seconds and starts another listener cycle.

```mermaid
flowchart LR
    Client[HTTP client] -->|TCP 4499| NC[netcat listener]
    NC -->|Request bytes| HR[handleRequest]
    HR -->|Read first line| API[get_api]
    HR -->|Generate quotation| Fortune[fortune]
    Fortune -->|Quotation| Cow[cowsay]
    Cow -->|ASCII response| FIFO[Named pipe: response]
    FIFO -->|cat response| NC
    NC -->|HTTP/1.1 200| Client
```

## Response format

The script writes:

```text
HTTP/1.1 200


<pre>...cowsay output...</pre>
```

It does not set `Content-Type`, `Content-Length`, `Connection`, or a
`Date` header. It also does not parse the request method or path.

## Filesystem requirements

The script requires a writable working directory. It creates and removes a
named pipe named `response`. `mkfifo` must be supported by the filesystem.

In this environment, running the script directly from
`C:\Users\shesh\Downloads\AccuKnox` through `/mnt/c` failed with:

```text
mkfifo: cannot create fifo 'response': Operation not supported
```

The application was therefore validated from an unchanged copy in
`/tmp/accuknox-wisecow-run`, a Linux filesystem that supports named pipes.
The source itself was not modified.

## Network requirements

- TCP port 4499 must be available.
- The listener binds to all IPv4 interfaces.
- A client must connect to port 4499 and send an HTTP request.
- No firewall rule or public exposure was configured during Phase 1.

## Operational limitations

- The listener handles one connection at a time.
- It does not validate HTTP methods or paths.
- It has no explicit request timeout or access logging.
- It has no graceful shutdown or signal handler.
- It creates a named pipe in the current working directory.
- Its response headers are minimal.
- It does not set a process user or container security context.
- It relies on `nc -N`, so the netcat implementation must support that option.

## Containerization readiness

The following items must be considered in a later Dockerization phase:

- Use a Linux base image with Bash, `fortune-mod`, `fortunes-min`, `cowsay`,
  OpenBSD `netcat`, and `ca-certificates` if needed.
- Set a predictable application working directory.
- Copy `wisecow.sh` and set executable permissions.
- Add `/usr/games` to `PATH` when the base image places commands there.
- Expose TCP port 4499.
- Run from a writable filesystem because the script creates `response`.
- Prefer a non-root user only after validating FIFO creation and listener
  permissions.
- Use a health check that requests `http://localhost:4499`.
- Add graceful signal handling or a wrapper because the current infinite loop
  has no explicit shutdown behavior.
- Account for sequential request handling and the listener restart gap.
- Consider Kubernetes readiness and liveness probes with suitable initial
  delays and timeouts.

No Dockerfile or container was created in Phase 1.
