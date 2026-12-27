# AccuKnox DevOps Assessment

Wisecow serves a fortune and an ASCII cow over HTTP. This repository packages
it in a non-root Docker image, deploys two replicas to a local Kubernetes
cluster, and delivers tested image updates through GitHub Actions and Flux.
It also includes two Python utilities for Linux and HTTP monitoring.

**Verified rollout.** GitHub Actions promoted a new image, Flux applied it,
and Kubernetes advanced the Deployment from revision 2 to 3. All **640 HTTPS
samples** collected across that rollout returned valid responses. One
readiness probe timed out and recovered. See the [rollout evidence](docs/phase-9-validation.md)
and [final assessment](docs/phase-10-final-assessment.md) for limitations.

## Assessment guide

| Deliverable | Implementation | Evidence and instructions |
|---|---|---|
| Problem 1 — Containerize Wisecow | [Dockerfile](wisecow/Dockerfile), non-root runtime and health check | [Docker setup](docs/dockerization.md) · [Docker Hub](https://hub.docker.com/r/sheshagiri62/wisecow) |
| Kubernetes deployment | [Deployment](kubernetes/deployment.yaml), [ClusterIP Service](kubernetes/service.yaml), worker placement and probes | [Cluster setup](docs/kubernetes-setup.md) · [Deployment](docs/kubernetes-deployment.md) |
| TLS | [Traefik Ingress](kubernetes/ingress.yaml), local mkcert certificate and HTTP redirect | [Ingress and TLS](docs/ingress-and-tls.md) |
| CI/CD | [GitHub Actions workflow](.github/workflows/ci.yaml), Docker Hub publication and digest promotion | [Workflow run](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52103064039) · [Architecture](docs/cicd-architecture.md) |
| GitOps | [Flux configuration](kubernetes/flux/), scoped reconciliation permissions | [Continuous deployment](docs/continuous-deployment.md) |
| Problem 2, objective 1 — System health | [Linux monitoring script](scripts/system_health.py) | [Thresholds and alerts](docs/automation-scripts.md) |
| Problem 2, objective 4 — Application health | [HTTP and HTTPS checker](scripts/application_health.py) | [Usage and tests](docs/automation-scripts.md) |

## Quick start with Docker

Run these commands from the repository root with Docker running. This path
requires no Kubernetes cluster.

```powershell
docker build -t wisecow:local ./wisecow
docker run --rm --name wisecow-local --publish 127.0.0.1:8080:4499 wisecow:local
```

Open [http://127.0.0.1:8080/](http://127.0.0.1:8080/) on the same machine.
Stop the foreground container with Ctrl+C. To run with a read-only root
filesystem, use the following command instead.

```powershell
docker run --rm --name wisecow-local `
  --read-only `
  --tmpfs /app/runtime:rw,noexec,nosuid,size=16m,uid=10001,gid=10001 `
  --publish 127.0.0.1:8080:4499 wisecow:local
```

The image runs as UID/GID 10001. The [original application](wisecow/wisecow.sh)
and [Apache 2.0 license](wisecow/LICENSE) from [upstream Wisecow](https://github.com/nyrahul/wisecow)
are preserved. The image starts a [persistent socat listener](wisecow/wisecow-reliable.sh)
with a [separate Bash handler](wisecow/handle-request.sh) for each connection.
Read the [reliability investigation](docs/application-reliability.md) for the
listener change and its tradeoffs.

## Kubernetes and HTTPS

The validated environment used Windows 11, Docker Desktop, Ubuntu on WSL2,
Minikube, kubectl, Helm, Traefik, mkcert, OpenSSL and Flux. For a fresh setup,
follow the [Minikube setup](docs/kubernetes-setup.md), [application deployment](docs/kubernetes-deployment.md),
[local TLS setup](docs/ingress-and-tls.md) and [Flux setup](docs/continuous-deployment.md)
in order. Keep private keys and kubeconfig files outside Git.

```mermaid
flowchart TD
    A["Browser or health checker"] -->|"HTTPS"| B["Minikube tunnel"]
    B --> C["Traefik terminates TLS"]
    C --> D["Wisecow Service on port 80"]
    D --> E["Pod on worker m02, port 4499"]
    D --> F["Pod on worker m03, port 4499"]
    G["Flux applies Deployment"] --> H["Kubernetes rolling update"]
    H --> E
    H --> F
```

For an existing cluster, check the profile and resources.

```powershell
minikube -p wisecow-multi status
kubectl --context=wisecow-multi -n wisecow get deployment,pods,service,endpointslices,ingress -o wide
```

Start the tunnel in a separate terminal if it is not already running.

```powershell
minikube -p wisecow-multi tunnel --bind-address 127.0.0.1
```

Open [https://wisecow.localhost/](https://wisecow.localhost/) on the machine
running the tunnel. This is a **local endpoint**. Other reviewers need their
own setup or can use the [browser screenshot](docs/screenshots/wisecow-https-browser.png).
HTTP redirects to HTTPS. The browser needs to trust the local mkcert CA.

## CI/CD and GitOps

| Event | Build and smoke test | Publish SHA tag | Update deployment branch |
|---|---|---|---|
| Pull request targeting main | Yes | No | No |
| Successful main push with changes under `wisecow/` | Yes | Yes | Eligible after digest verification |
| Successful main push with changes only outside `wisecow/`, including documentation | Yes | Yes | No |

The promotion job edits only the Wisecow container image reference on the
[deployment branch](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/tree/deploy/wisecow).
Flux watches `clusters/wisecow-multi/wisecow` on **that branch**. The copies
on main are bootstrap examples. Avoid applying them over the Flux-managed
Deployment. The bootstrap Kustomization starts suspended for review.
Reapplying it can pause an active reconciliation.

### Verified delivery

| Stage | Evidence |
|---|---|
| Application commit | [2a13c65](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/commit/2a13c6591d1265ab42025bef67009f3b2d32ec8c) |
| GitHub Actions | [Run 52103064039](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52103064039) |
| Docker Hub tag | `sheshagiri62/wisecow:sha-2a13c65` |
| OCI index digest | `sha256:4105cfb8c563911500d89c0aa821d370de2a3a09fb21551248e51e48153880ae` |
| GitOps commit applied by Flux | [365d9c0](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/commit/365d9c0476c0fa48c6ca7c246f407ffaf9d2508f) |
| Kubernetes result | Revision 3, two Ready Pods on separate workers and zero restarts at verification |

To roll back, restore the previous known-good image reference in a reviewed
commit on `deploy/wisecow`. Verify the applied Flux revision, Deployment
rollout and HTTPS response. The recorded v1.0.1 rollback reference is below.

```text
sheshagiri62/wisecow@sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9
```

## Python automation

Both utilities use Python 3.9+ and the standard library. Run the Linux
system check from Ubuntu or WSL. It measures CPU, memory, disk usage and
the number of running processes in the current Linux environment.

```bash
python3 scripts/system_health.py --cpu 80 --memory 85 --disk 90 --running 100 --path / --sample 1
```

For an HTTP check against the Docker quick start, use a second terminal.

```powershell
py -3 scripts/application_health.py http://127.0.0.1:8080/ --expect 200
```

For local Kubernetes HTTPS, use the public mkcert CA certificate.
The optional address override connects to loopback while preserving the
hostname for HTTP and TLS verification.

```powershell
$ca = Join-Path (mkcert -CAROOT).Trim() 'rootCA.pem'
py -3 scripts/application_health.py https://wisecow.localhost/ `
  --ca-file "$ca" --resolve wisecow.localhost=127.0.0.1 `
  --expect 200 --checks 5 --interval 1 --timeout 10
```

Both utilities return 0 on success, 1 on a threshold alert or a failed
HTTP sample, and 2 for invalid input or unavailable system measurements.
The application checker tests HTTP status. The rollout monitor also checks
the response body.

## Tests and limitations

Run Python tests in PowerShell. The TLS smoke test also requires the running
cluster, local CA and tunnel.

```powershell
py -3 -B tests/test_automation.py -v
.\tests\tls-smoke-test.ps1
```

| Observation | Result |
|---|---|
| Rollout monitor | 640/640 valid HTTPS responses |
| Separate post-rollout sample | 100/100, p95 latency 581.83 ms |
| Concurrent sample | 5/5 valid responses |
| TLS smoke test | HTTP 308 redirect, HTTPS 200, 20/20 sequential and 5/5 concurrent requests |

The samples cannot establish uninterrupted uptime. A readiness probe timed
out during rollout. A later audit also observed readiness and liveness
timeouts and Endpoint/EndpointSlice controller authorization warnings.
Their cause remained undetermined. After those events aged out, the corrected
TLS smoke test passed with no current warnings for revision 3. The
[Phase 9 report](docs/phase-9-validation.md) and [final assessment](docs/phase-10-final-assessment.md)
describe the observations and limitations.

## Troubleshooting and evidence

- **HTTPS is unreachable.** Check the Minikube tunnel and Traefik Service before changing the application.
- **Local DNS resolution fails.** Use the documented `--resolve` argument in the Python checker.
- **Certificate validation fails.** Check the local CA path and hostname. Keep TLS verification enabled.
- **A Pod is unhealthy.** Run `kubectl --context=wisecow-multi -n wisecow describe pods` and check recent namespace events.
- **Local FIFO errors occur.** See the [original application setup](docs/application-overview.md) for Linux filesystem requirements.

The [CI screenshot](docs/screenshots/github-actions-ci-success.png),
[Docker Hub release](docs/screenshots/docker-hub-v1.0.1-release.png),
[rolling update](docs/screenshots/kubernetes-rolling-update.png) and
[Kubernetes browser screenshot](docs/screenshots/wisecow-kubernetes-browser-v2.png)
show earlier milestones. See the [Docker Hub notes](docs/docker-hub.md),
[Kubernetes architecture](docs/kubernetes-architecture.md) and
[complete documentation](docs/) for setup details and recorded results.
