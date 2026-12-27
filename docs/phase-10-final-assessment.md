# Phase 10 final assessment

## Executive summary

The two selected Problem Statement 2 utilities are integrated and validated.
The repository audit, security scans, current-cluster checks, and final TLS
smoke test passed. The assessment is **ready for submission after review and
manual publication of the current local changes**. The previously observed
readiness/liveness and Endpoint/EndpointSlice warnings are disclosed below;
their root cause was not established. The final TLS smoke test found no
warnings associated with Deployment revision 3. No zero-downtime guarantee is
claimed.

No infrastructure was recreated, and no Git files were staged, committed, or
pushed during this work.

## Requirement completion matrix

| Requirement | Status | Evidence |
|---|---|---|
| Problem Statement 1: retain Wisecow application and license | Complete | `wisecow/wisecow.sh`, upstream README, and Apache 2.0 license retained |
| Container image and publication | Complete | Docker Hub `sheshagiri62/wisecow`; source-SHA image and OCI digest below |
| Kubernetes Deployment, Service, worker placement | Complete | Explicit `wisecow-multi` checks: 2/2 Ready on workers `wisecow-multi-m02` and `wisecow-multi-m03` |
| Ingress, TLS, HTTP redirect | Complete | Final TLS smoke test passed; HTTP 308, HTTPS 200, certificate and hostname verified |
| GitHub Actions CI and digest promotion | Complete | Runs [52099383934](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52099383934) and [52103064039](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52103064039) |
| Flux GitOps and restricted reconciliation | Complete | Applied GitOps revision `365d9c0476c0fa48c6ca7c246f407ffaf9d2508f`; RBAC checks documented below |
| Problem Statement 2: Linux system health | Complete | CPU, memory, disk, process sampling and configurable alerts executed in Ubuntu WSL |
| Problem Statement 2: HTTP/HTTPS health checking | Complete | Live Windows HTTPS run: 5/5 status 200; CA trust and hostname verification retained |
| Regression tests and documentation | Complete | 16/16 Python tests; usage guide and this report added |
| Repository security and syntax audit | Complete | Docker Gitleaks history/worktree scans clean; YAML, Kustomize, PowerShell, Python, and links validated |

Problem Statement 2 implements the supplied package's System Health
Monitoring and Application Health Checker objectives. The two remaining
sample-package files were not copied because they were not required for these
selected objectives.

## Verified delivery and live state

- Repository: [AccuKnox-DevOps-Assessment](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment)
- Docker Hub: [sheshagiri62/wisecow](https://hub.docker.com/r/sheshagiri62/wisecow)
- Baseline `main` and `origin/main` at audit: `db99565c88baf0b3fd4db0b7f18e09fd957467a2`
- Source commit for the application change: `2a13c6591d1265ab42025bef67009f3b2d32ec8c`
- CI/CD run for that source commit:
  [52103064039](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52103064039)
- Promoted image tag: `sha-2a13c65`
- Published OCI digest: `sha256:4105cfb8c563911500d89c0aa821d370de2a3a09fb21551248e51e48153880ae`
- GitOps commit: `365d9c0476c0fa48c6ca7c246f407ffaf9d2508f`
- Flux GitRepository and Kustomization applied the same deployment revision;
  both were Ready, and the Kustomization was Healthy.
- Kubernetes context used: `wisecow-multi`
- Deployment revision 3, 2/2 Ready; image digest matches the published OCI
  digest. Pods had zero restarts and were distributed across two workers.
- Current Service endpoints were Ready. Current namespace Warning event query
  returned no records.
- Existing v1.0.1 rollback image remained available at
  `sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9`.

The earlier Phase 8 configuration-only run (52099383934) succeeded: Docker
build and smoke tests passed, while application change detection was false
and image promotion was correctly skipped.

## Availability and application validation

The deployment-spanning monitor captured **640/640** successful
body-validated HTTPS responses (observed success rate 100%). Its measured
latency was minimum 72.97 ms, average 496.28 ms, maximum 6186.2 ms, and p95
1146.92 ms. This sample does not prove uninterrupted availability.

Additional Phase 9 evidence:

- 100/100 sequential post-deployment HTTPS requests passed; latency minimum
  92.94 ms, average 314.01 ms, maximum 1389.79 ms, p95 581.83 ms.
- Five concurrent body-validated requests passed.
- Pre-push restored-tunnel check: 20/20 consecutive HTTPS requests passed.
- Final TLS smoke test: 20/20 sequential and 5/5 concurrent passed; HTTP
  redirected with 308, HTTPS returned 200, OpenSSL verified the mkcert chain
  and `wisecow.localhost` hostname, and the final current-revision warning
  assertion passed.
- Problem 2 Windows application checker: 5/5 HTTPS 200 responses using the
  trusted mkcert public CA. The optional `--resolve` setting addresses this
  Windows `.localhost` resolver limitation without weakening TLS validation.
- Internal Kubernetes Service DNS returned valid HTTP 200 responses.

The rollout monitor's CSV and summary JSON, along with other Phase 9 evidence,
are stored outside Git-tracked paths. See
[Phase 9 validation](phase-9-validation.md) for all detailed measurements.

## Problem Statement 2 implementation and test results

- `scripts/system_health.py`: Linux CPU, memory, disk use, and running-process
  monitoring with configurable thresholds and explicit exit codes. It ran in
  Ubuntu WSL; a normal-threshold sample exited 0, and a deliberately
  unreachable memory threshold produced an alert and exit 1.
- `scripts/application_health.py`: HTTP and HTTPS checks, status
  classification, expected status, timeout and connection-failure handling,
  redirect behavior, system/public CA trust, and optional `--resolve`.
  HTTPS verification remains required, including hostname validation.
- `tests/test_automation.py`: **16/16 passed**, including threshold,
  connection, timeout, status, CA, hostname/TLS, redirect, and explicit
  resolution behavior.
- `docs/automation-scripts.md` documents the scripts' project-specific usage,
  options, behavior, and exit codes.

## Security, quality, and remaining limitations

- Docker-based Gitleaks v8.30.1 scans of 23 Git commits and the current
  working tree both returned zero findings.
- Tracked-path checks found no kubeconfig, certificate/private-key, or
  environment files. No insecure TLS bypass was added.
- GitHub Actions uses top-level `contents: read`; only the digest-promotion
  job grants `contents: write`.
- The runtime uses UID/GID 10001, read-only root filesystem, dropped
  capabilities, disabled privilege escalation, and configured CPU/memory
  requests and limits. Flux RBAC allows patching the named Deployment but
  denied Secret reads and Deployment deletion.
- YAML files parsed and the application Kustomize build rendered.
  PowerShell scripts parsed successfully. Python regression tests passed.
  Documentation relative links and screenshot paths were checked.
- Kubernetes Metrics API was unavailable during the Phase 9 capture, so
  per-Pod live CPU/memory metrics were not available. Host and worker memory
  observations are recorded in the Phase 9 report.
- A readiness probe exceeded its timeout during rollout. The Pod recovered,
  remained Ready with zero restarts, and five monitor samples around the
  event returned valid HTTP 200 responses. Later audit observations included
  readiness/liveness timeout and HTTP 408 probe events, plus
  Endpoint/EndpointSlice `Unauthorized` warnings. Their root cause was not
  established. After those events aged out, the final smoke test passed with
  no warning events for revision 3. Do not silently disregard a recurrence:
  inspect current events, probe configuration, and controller authorization.
- The original tunnel-outage monitor evidence is retained but excluded from
  availability claims; it contained connection failures while the local
  Minikube tunnel was unavailable and responses rejected by a narrow
  validator. The corrected monitor produced the 640/640 evidence.
- The local WSL Docker CLI integration was unavailable for a manual Docker
  smoke rerun. The automated GitHub Actions Docker build and smoke-test steps
  passed before image publication.

## Recommended screenshots

Capture fresh screenshots from the actual current state; redact tokens and
account identifiers if present.

1. GitHub Actions run 52103064039 showing successful build, smoke, publish,
   digest verification, and promotion.
2. Docker Hub `sha-2a13c65` tag and matching OCI digest.
3. `deploy/wisecow` commit showing only the Deployment image digest change.
4. Flux GitRepository and Kustomization Ready conditions and matching source
   and applied revision.
5. `kubectl --context wisecow-multi` Deployment and Pods showing 2/2 Ready
   across both workers.
6. Browser showing `https://wisecow.localhost` with a valid Wisecow response.
7. Sanitized monitor summary showing 640/640 and latency percentiles.
8. Test output showing 16/16 Python tests and the passed TLS smoke test.

Existing milestone screenshots are listed in the repository README; capture
new evidence for the current digest and revision rather than presenting old
screenshots as current.

## Suggested submission description

> Implemented and validated a secure Wisecow delivery platform with a
> non-root container, multi-worker Kubernetes deployment, local HTTPS,
> GitHub Actions image build and digest promotion, and Flux GitOps. Added
> Linux system-health and HTTP/HTTPS health-check utilities with regression
> tests. Automated rollout evidence recorded 640/640 successful validated
> HTTPS samples. Detailed setup, measurements, security checks, limitations,
> and rollback procedure are documented in the repository.

## Suggested demonstration video flow

1. Introduce the two assessment objectives and show the architecture diagram.
2. Show the original Wisecow response and verified local HTTPS certificate.
3. Show the Dockerfile/runtime security choices and run the local image if
   available.
4. Run the Python regression suite and briefly demonstrate the WSL health
   monitor and Windows HTTPS checker.
5. Show the successful Actions run, SHA-tagged registry image, and digest
   promotion commit.
6. Show Flux's matching fetched/applied revision and the two Ready Pods on
   separate workers.
7. Show the sanitized 640/640 monitor summary and mention the transient
   readiness warning and its unresolved root cause.
8. Close with the documented rollback method and known metrics limitation.

## Manual publication commands

Review the working tree and stage only the intended assessment files. These
commands are for the user to run; none have been run by the assistant:

```powershell
Set-Location C:\Users\shesh\Downloads\AccuKnox
git status --short --branch
git diff --check
git add README.md docs/automation-scripts.md docs/continuous-deployment.md docs/kubernetes-deployment.md docs/phase-5-validation.md docs/phase-9-validation.md docs/phase-10-final-assessment.md scripts/application_health.py scripts/system_health.py tests/test_automation.py tests/tls-smoke-test.ps1
git diff --cached --check
git diff --cached
git commit -m "docs: complete final AccuKnox assessment"
git push origin main
```

The audit baseline showed local `main` matched `origin/main` at
`db99565c88baf0b3fd4db0b7f18e09fd957467a2`. Recheck before publishing in
case the remote has advanced. Do not publish if review reveals unrelated
changes or a remote update that must first be integrated.
