# AccuKnox DevOps Assessment

## Project overview

This repository contains completed implementation work for Phases 1 through
6 of the AccuKnox DevOps Trainee Practical Assessment. It includes Wisecow
source and local validation, secure non-root Docker runtime, Docker Hub
traceability, a local three-node Kubernetes cluster, v1.0.1 reliability
improvements, and local HTTPS through Traefik.

The original application is preserved in `wisecow/` without source logic
changes. Public production certificate management and future security automation
remain separate from this implementation phase.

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

Phase 2 is complete:

- Official Debian Bookworm slim base image.
- Runtime dependencies installed with `--no-install-recommends`.
- Dedicated non-root UID/GID 10001.
- Writable runtime directory with named pipe support.
- Docker `HEALTHCHECK` using HTTP and response content.
- Loopback-only host port publishing on 127.0.0.1:8080.
- Container lifecycle, security, reliability, and fresh recreation tests.
- Reusable `tests/docker-smoke-test.sh`.

Phase 3 is complete:

- Docker Hub repository `sheshagiri62/wisecow` verified as public.
- Existing remote release tags verified as absent before publication.
- A traced `wisecow:release-candidate` built from current Git HEAD.
- Pre-publication smoke test passed.
- Public Docker Hub tags `v1.0.0`, `sha-4c598ac`, and `latest` published.
- Registry metadata, digest-pinned pull, runtime, and smoke test validated.

Phase 4 is complete:

- Dedicated `wisecow-multi` Minikube profile created.
- Exactly one control plane and two worker nodes.
- Worker labels and control-plane isolation configured.
- Cross-node networking, DNS, ClusterIP Service, self-healing, and cordon tests passed.
- Published Wisecow image verified on both workers.
- Original `wisecow` single-node profile preserved and stopped.
- No Wisecow application workload deployed.

Phase 5 implementation and validation are complete:

- Validated v2 reliability implementation promoted into the standard Dockerfile.
- Persistent socat listener and independent Bash handlers retained.
- Correct HEAD, 405, CRLF, Content-Length, HTML escaping, and health checks.
- Request bounds, execution bounds, and temporary-file cleanup implemented.
- Live v1.0.1 Deployment uses digest `6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9`.
- Two live Pods are Ready across both workers with zero container restarts.
- The post-deployment 100-request test completed 100/100 successfully.
- Temporary `wisecow-candidate` resources were removed.

Phase 6 implementation is complete:

- Traefik Helm chart 43.4.0 / app v3.8.3 installed.
- Dedicated `traefik` IngressClass configured.
- `wisecow.localhost` Ingress and TLS Secret created.
- HTTP redirects to HTTPS.
- Automated HTTPS smoke test passed.
- Manual browser verification remains pending.

Phase 8 preparation is complete:

- CI workflow prepared for Docker SHA tags and immutable OCI digest promotion.
- `deploy/wisecow` worktree created locally.
- Flux RBAC and suspended GitRepository/Kustomization manifests prepared.
- Restricted RBAC positive and negative checks passed.
- No deployment branch commit or push was performed.
- No Flux reconciliation or live rollout occurred.

Phase 8 activation is verified:

- Remote branch SHA: `e083c34d3471a28574b7f84c18cf895fb8cb3f37`.
- Flux source Ready and artifact revision matches the remote branch.
- Flux Kustomization Ready and Healthy.
- Applied revision: `deploy/wisecow@sha1:e083c34d3471a28574b7f84c18cf895fb8cb3f37`.
- Live image and Pod UIDs remained unchanged during initial adoption.
- Live Deployment remains revision 2 with 2/2 Ready Pods.

## Manual Git publication checkpoint

The deployment branch is already published. Main-branch Phase 8 files require
manual review, staging, commit and push. The exact commands are recorded in
the Phase 8 validation and continuous-deployment documentation.

## Technology stack

Implemented in the current repository:

- Ubuntu 26.04 LTS under WSL2
- Bash
- GNU/Ubuntu `fortune`
- `cowsay`
- OpenBSD `netcat`
- `curl`
- Git
- Docker
- Docker Buildx
- Debian Bookworm slim
- socat
- Minikube
- kubectl
- Kindnet CNI
- Traefik 3.8.3

Planned for later phases:

- Public production certificate management

## Project structure

```text
AccuKnox-DevOps-Assessment/
├── .github/
│   └── workflows/
├── wisecow/
│   ├── wisecow.sh
│   ├── README.md
│   ├── LICENSE
│   ├── Dockerfile
│   └── .dockerignore
├── kubernetes/
│   ├── namespace.yaml
│   ├── deployment.yaml
│   ├── service.yaml
│   ├── ingress.yaml
│   ├── traefik/
│   │   ├── namespace.yaml
│   │   └── values.yaml
│   └── flux/
│       ├── 01-rbac.yaml
│       ├── 02-source.yaml
│       └── 03-sync.yaml
├── clusters/
│   └── wisecow-multi/
│       └── wisecow/
│           ├── deployment.yaml
│           ├── service.yaml
│           ├── ingress.yaml
│           └── kustomization.yaml
├── scripts/
│   └── create-wisecow-tls.ps1
├── tests/
│   ├── docker-smoke-test.sh
│   ├── reliability-test.sh
│   ├── healthcheck-test.sh
│   ├── concurrency-test.ps1
│   ├── raw-request.ps1
│   └── tls-smoke-test.ps1
├── docs/
│   ├── screenshots/
│   ├── application-overview.md
│   ├── phase-1-validation.md
│   ├── dockerization.md
│   ├── phase-2-validation.md
│   ├── docker-hub.md
│   ├── phase-3-validation.md
│   ├── kubernetes-setup.md
│   ├── kubernetes-architecture.md
│   ├── phase-4-validation.md
│   ├── application-reliability.md
│   ├── release-preparation-v1.0.1.md
│   ├── kubernetes-deployment.md
│   ├── phase-5-validation.md
│   ├── ingress-and-tls.md
│   ├── phase-6-validation.md
│   ├── continuous-deployment.md
│   ├── phase-8-validation.md
│   └── cicd-architecture.md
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

## Docker execution

Build the image from the project root:

```bash
docker build -t wisecow:phase2 ./wisecow
```

Run it on the loopback interface:

```bash
docker run -d --name wisecow-phase2 \
  -p 127.0.0.1:8080:4499 wisecow:phase2
```

Open:

```text
http://localhost:8080
```

Inspect logs and health:

```bash
docker logs wisecow-phase2
docker inspect wisecow-phase2
docker port wisecow-phase2
```

Stop and restart:

```bash
docker stop --timeout 5 wisecow-phase2
docker start wisecow-phase2
docker restart --timeout 5 wisecow-phase2
```

The container runs as UID/GID 10001 and creates `response` in its writable
`/app/runtime` directory.

## Docker Hub

The intended public repository is:

```text
https://hub.docker.com/r/sheshagiri62/wisecow
```

The intended release tags are:

```text
sheshagiri62/wisecow:v1.0.0
sheshagiri62/wisecow:sha-4c598ac
sheshagiri62/wisecow:latest
```

Docker Hub publication is complete. The published release digest is:

```text
sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

## v1.0.1 release precheck

The standard promoted implementation is available locally as:

```text
wisecow:release-precheck-v1.0.1
```

Build it with:

```powershell
docker build -t wisecow:release-precheck-v1.0.1 ./wisecow
```

This image is for validation only. It is not published or deployed. The
existing v1.0.0 registry digest remains the rollback reference.

Live v1.0.1 deployment:

```text
sheshagiri62/wisecow@sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9
```

The live deployment uses revision 2, two Ready replicas, and two Ready
EndpointSlice addresses. A final 100-request Service test completed 100/100
without failures.

## Kubernetes cluster

The local Phase 4 profile is:

```text
wisecow-multi
```

It contains:

- One control plane: `wisecow-multi`
- Worker: `wisecow-multi-m02`
- Worker: `wisecow-multi-m03`

Inspect it with:

```powershell
minikube -p wisecow-multi status
kubectl --context=wisecow-multi get nodes -o wide
kubectl --context=wisecow-multi get pods -A -o wide
```

The original single-node `wisecow` profile remains stopped and available.
Wisecow application deployment is intentionally deferred to Phase 5.

## HTTPS access

Start the loopback Minikube tunnel:

```powershell
minikube -p wisecow-multi tunnel --bind-address 127.0.0.1 --cleanup=true
```

Open:

```text
https://wisecow.localhost
```

HTTP redirects to HTTPS:

```text
http://wisecow.localhost
```

The TLS certificate is for local development trust only and private key
material is outside the Git repository.

## HTTPS access

Start the scoped tunnel:

```powershell
minikube -p wisecow-multi tunnel --bind-address 127.0.0.1 --cleanup=true
```

Open:

```text
https://wisecow.localhost
```

HTTP redirects to HTTPS automatically:

```text
http://wisecow.localhost
```

The TLS certificate is local-development trust only. Private certificate keys
remain outside the Git repository.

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

Run the container smoke test:

```bash
HOST_PORT=8084 IMAGE_NAME=wisecow:phase2 \
  tests/docker-smoke-test.sh
```

The test creates a unique disposable container, verifies non-root execution,
HTTP 200, expected response content, Docker health, and container restart.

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

Phase 5 deployment and validation are complete. Later phases may add Ingress,
TLS, GitHub Actions CI/CD, and final security testing after explicit approval.
