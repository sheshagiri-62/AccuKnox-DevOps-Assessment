# AccuKnox DevOps Assessment

## Project overview

This repository contains Phase 1 of the AccuKnox DevOps Trainee Practical
Assessment. Phase 1 establishes the Wisecow application source, validates it
locally on Ubuntu/WSL, and records the architecture and test evidence.

The original application is preserved in `wisecow/` without source logic
changes. Docker, Kubernetes, CI/CD, and TLS implementation are intentionally
not part of this phase.

## Assessment objectives

- Inspect the development environment and project workspace.
- Preserve the original Wisecow source and Apache 2.0 license.
- Understand the application request lifecycle.
- Install and validate required runtime dependencies.
- Execute and repeatedly validate the application on localhost.
- Record architecture, containerization readiness, and test evidence.
- Create a clean initial Git commit.

## Original application attribution

The application source is from
[nyrahul/wisecow](https://github.com/nyrahul/wisecow). The verified upstream
commit used for this phase is:

`32b220c9deecb46d621f6c849599d838b39ad488`

The original `README.md` and `LICENSE` are retained in `wisecow/`.

## Current implementation status

Phase 1 is complete:

- Environment inspected.
- Original source copied unchanged.
- Runtime dependencies installed and tested.
- Application syntax and executable permissions verified.
- HTTP 200 response and response content verified.
- Ten sequential requests completed with 100% success.
- Application restart verified.
- Browser rendering verified and captured.
- Architecture and containerization readiness documented.

Docker, Kubernetes manifests, GitHub Actions, and TLS remain future work.

## Technology stack

Implemented in this phase:

- Ubuntu 26.04 LTS under WSL2
- Bash
- GNU/Ubuntu `fortune`
- `cowsay`
- OpenBSD `netcat`
- `curl`
- Git

Planned for later phases:

- Docker
- Kubernetes
- Helm (if selected)
- GitHub Actions
- TLS certificate management

## Project structure

```text
AccuKnox-DevOps-Assessment/
├── .github/
│   └── workflows/
├── wisecow/
│   ├── wisecow.sh
│   ├── README.md
│   └── LICENSE
├── kubernetes/
├── scripts/
├── tests/
├── docs/
│   ├── screenshots/
│   ├── application-overview.md
│   └── phase-1-validation.md
├── .gitignore
└── README.md
```

Empty directories are retained for later phases.

## Prerequisites

Run the commands from Ubuntu/WSL:

```bash
sudo apt-get update
sudo apt-get install -y bash fortune-mod fortunes-min cowsay netcat-openbsd curl git
```

The application requires `/usr/games` in `PATH` because Ubuntu installs
`fortune` and `cowsay` there.

## Local execution

The repository is stored on a Windows-mounted filesystem. The original script
uses `mkfifo`, which is unsupported by the mounted filesystem in this
environment. Phase 1 therefore executed an unchanged copy from a Linux
filesystem:

```bash
mkdir -p /tmp/accuknox-wisecow-run
cp wisecow/wisecow.sh /tmp/accuknox-wisecow-run/wisecow.sh
chmod +x /tmp/accuknox-wisecow-run/wisecow.sh
cd /tmp/accuknox-wisecow-run
./wisecow.sh
```

The application prints:

```text
Wisdom served on port=4499...
```

It listens on all IPv4 interfaces on TCP port 4499. Do not expose it publicly.

## Local testing

```bash
bash -n wisecow/wisecow.sh
curl -i --max-time 10 http://localhost:4499
curl -sS -o /dev/null -w '%{http_code} %{time_total}\n' http://localhost:4499
ss -ltnp | grep ':4499'
```

The response should contain `HTTP/1.1 200`, `<pre>`, a cowsay ASCII drawing,
and a generated fortune.

## Expected behavior

The application:

1. Removes and recreates a named pipe called `response`.
2. Verifies `fortune` and `cowsay`.
3. Opens a TCP listener on port 4499.
4. Reads the first request line.
5. Generates a random fortune.
6. Converts it to a cowsay message.
7. Sends a minimal HTTP/1.1 200 response.
8. Reopens the listener for the next request.

## Troubleshooting

### `mkfifo: Operation not supported`

This occurs when the script runs from a Windows-mounted filesystem such as
`/mnt/c`. Run an unchanged copy from `/tmp` or another Linux filesystem.

### `Install prerequisites`

Verify the commands:

```bash
command -v fortune
command -v cowsay
command -v nc
```

Ensure `/usr/games` is in `PATH`.

### Port 4499 is already in use

Inspect listeners without terminating unrelated processes:

```bash
ss -ltnp | grep ':4499'
```

Stop only the Wisecow process started for this assessment.

## License and attribution

The original Wisecow application is licensed under the Apache License 2.0.
The original license is retained at `wisecow/LICENSE`. The original repository
URL and upstream commit are recorded above.

## Future roadmap

Phase 2 may add containerization. Later phases may add Kubernetes deployment,
Service exposure, GitHub Actions CI/CD, and secure TLS communication after
explicit approval.
