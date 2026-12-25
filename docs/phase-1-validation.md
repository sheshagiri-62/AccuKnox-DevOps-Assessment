# Phase 1 validation report

## Environment

- Host OS: Microsoft Windows 11 Home Single Language
- Windows build: 26300
- WSL: WSL2
- Ubuntu: 26.04.1 LTS (`Resolute Raccoon`)
- WSL kernel: 6.18.33.2-microsoft-standard-WSL2
- Current user: `shesh`
- Current workspace: `C:\Users\shesh\Downloads\AccuKnox`
- Ubuntu Git: 2.53.0
- Windows Git: 2.55.0
- Bash: 5.3.9
- Curl: 8.18.0
- OpenBSD netcat: 1.234-1
- TCP 4499: initially not listening

Future-phase tools were checked without installation:

- Docker: available on Windows
- kubectl: available on Windows
- Helm: available on Windows
- Minikube: unavailable

No Docker, Kubernetes, Helm, or Minikube operation was performed.

## Commands executed

Important commands included:

```bash
wsl.exe --status
wsl.exe --list --verbose
git status --short --branch
git remote -v
dpkg -s fortune-mod
dpkg -s fortunes-min
dpkg -s cowsay
command -v fortune
command -v cowsay
command -v nc
nc -h
bash -n wisecow.sh
stat -c '%A %a %n' wisecow.sh
ss -ltnp
curl -i --max-time 10 http://localhost:4499
curl -sS -o /dev/null -w '%{http_code} %{time_total}\n' http://localhost:4499
ps -eo pid,ppid,stat,args
kill <specific-wisecow-pids>
```

The upstream repository was cloned with:

```bash
git clone --depth=1 https://github.com/nyrahul/wisecow.git
```

## Dependency validation

Installed package versions:

| Package | Version | Status |
| --- | --- | --- |
| bash | 5.3-2ubuntu1 | installed |
| fortune-mod | 1:1.99.1-9.2 | installed |
| fortunes-min | 1:1.99.1-9.2 | installed |
| cowsay | 3.03+dfsg2-8build1 | installed |
| netcat-openbsd | 1.234-1 | installed |
| curl | 8.18.0-1ubuntu2.8 | installed |
| git | 1:2.53.0-1ubuntu1.1 | installed |

Command locations:

```text
fortune=/usr/games/fortune
cowsay=/usr/games/cowsay
nc=/usr/bin/nc
curl=/usr/bin/curl
```

The `nc -h` output included `-N`, confirming OpenBSD netcat supports the
option used by the original script.

Functional tests:

- `fortune` returned a non-empty quotation.
- `cowsay "Hello AccuKnox"` returned an ASCII cow with the message.
- `fortune | cowsay` returned a non-empty cowsay rendering.

## Application validation

### Syntax and permissions

- `bash -n wisecow.sh` completed successfully.
- `wisecow.sh` had mode `777` and executable permission.
- The application directory was writable.
- No stale `response` file existed before the first run.
- TCP port 4499 was initially unavailable.

### Initial execution issue

Running the script directly from `/mnt/c/.../AccuKnox/wisecow` produced:

```text
mkfifo: cannot create fifo 'response': Operation not supported
Wisdom served on port=4499...
cat: response: No such file or directory
```

The application listener was active but the HTTP request received an empty
reply. The root cause was that the Windows-mounted filesystem does not support
the named pipe required by `mkfifo`.

The failed process was stopped by PID. The original source was not changed.

### Linux-filesystem execution

An unchanged copy was run from `/tmp/accuknox-wisecow-run`, which supports
named pipes. Startup output:

```text
Wisdom served on port=4499...
```

The listener showed:

```text
LISTEN 0 1 0.0.0.0:4499 0.0.0.0:* users:(("nc",pid=...))
```

`curl -i --max-time 10 http://localhost:4499` returned:

```text
HTTP/1.1 200


<pre> ...cowsay ASCII art... </pre>
```

The response contained a non-empty quotation, cowsay ASCII art, and `<pre>`
HTML content.

### Repeated request test

Ten sequential requests were sent after a 0.5-second startup delay, with
0.2-second delay between requests:

| Request | HTTP code | Response time |
| --- | --- | --- |
| 1 | 200 | 0.112255 s |
| 2 | 200 | 0.099709 s |
| 3 | 200 | 0.107433 s |
| 4 | 200 | 0.105178 s |
| 5 | 200 | 0.099153 s |
| 6 | 200 | 0.085698 s |
| 7 | 200 | 0.090664 s |
| 8 | 200 | 0.087979 s |
| 9 | 200 | 0.091699 s |
| 10 | 200 | 0.089906 s |

- Total requests: 10
- Successful requests: 10
- Failed requests: 0
- Success percentage: 100%
- HTTP status codes: 200 on every request

An earlier immediate test had one transient connection failure before the
listener restarted. A later 10-request test with a small delay produced 100%
success. The transient failure was retained as evidence and is documented as
an operational limitation of the listener restart loop.

### Restart validation

The application process started for Phase 1 was stopped by specific PID.
Port 4499 was no longer listening. A stale named pipe remained after the
process stopped.

The application was restarted from the Linux filesystem. Startup output was:

```text
Wisdom served on port=4499...
```

The script removed and recreated `response`, port 4499 was listening, and a
restart request returned HTTP 200 in 0.104437 seconds.

### Browser validation

The URL `http://localhost:4499` was opened in the integrated browser and
rendered the cowsay output. A screenshot was saved at:

```text
docs/screenshots/wisecow-browser-validation.png
```

## Issues and resolutions

| Issue | Root cause | Resolution | Retest |
| --- | --- | --- | --- |
| `mkfifo` failed on `/mnt/c` | Windows-mounted filesystem does not support named pipes | Run unchanged copy from `/tmp` | Passed |
| Initial HTTP request returned empty reply | Missing `response` FIFO caused `cat response` failure | Run from Linux filesystem | HTTP 200 |
| One immediate repeated request failed | Listener restart gap in the original loop | Added 0.2-second delay between requests | 10/10 passed |
| A later HTTP check timed out | The original one-at-a-time listener entered a no-response state after prior requests | Stopped only the started process IDs and restarted | HTTP 200 |

No original application logic was modified.

## Remaining manual verification

The browser validation is complete. No manual verification remains for
Phase 1. The server can be left running for manual review.

## Final status

Phase 1 validation completed successfully. All acceptance criteria were met,
except that no future-phase tool installation or implementation was performed.
