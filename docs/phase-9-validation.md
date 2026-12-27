# Phase 9 CI/CD and GitOps validation

## Status

The controlled application change was manually published to `main`, the
automated workflow built and published its image, GitHub Actions promoted its
immutable digest to the GitOps branch, and Flux deployed it. Post-deployment
validation completed without sampled HTTP failures. One transient Kubernetes
readiness warning occurred during rollout; it is recorded below. This report
does not claim uninterrupted availability.

## Phase 8 verification

Repository: `sheshagiri-62/AccuKnox-DevOps-Assessment`

- Main source commit: `8399dbe59f8d8880ea9610f97dddced34cb06358`
- GitOps branch commit: `e083c34d3471a28574b7f84c18cf895fb8cb3f37`
- GitHub Actions run: [52099383934](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52099383934)
- Workflow result: success
- Run duration: 51 seconds
- Application change detection: `false` (`Application tree unchanged.`)
- Docker build: passed
- Docker smoke tests: passed
- Docker Hub authentication and publication: passed
- Registry digest verification: passed
- Promotion: skipped, as expected for the configuration-only commit

## Phase 9 automated delivery

- Source commit: `2a13c6591d1265ab42025bef67009f3b2d32ec8c`
- GitHub Actions run: [52103064039](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52103064039)
- Workflow result: success; elapsed time about 61 seconds
- Change detection: succeeded and the promotion job ran, confirming the
  application change was detected
- Bash validation, Docker build, image inspection, Docker smoke test, Docker
  Hub login, push, registry digest verification, and promotion: all passed
- Promotion image tag: `sha-2a13c65`
- OCI image index digest:
  `sha256:4105cfb8c563911500d89c0aa821d370de2a3a09fb21551248e51e48153880ae`
- Docker Hub inspection independently confirmed the same tag and digest
- Exactly one workflow run was found for the source commit; the automated
  commit on `deploy/wisecow` did not trigger a recursive main workflow

The GitOps promotion commit is
`365d9c0476c0fa48c6ca7c246f407ffaf9d2508f`. Its only changed file was
`clusters/wisecow-multi/wisecow/deployment.yaml`; the patch replaced only the
previous image digest with the newly tested digest.

## Pre-deployment baseline

Captured against Kubernetes context `wisecow-multi` on 2026-12-27:

- Flux GitRepository: Ready=True, source revision
  `deploy/wisecow@sha1:e083c34d3471a28574b7f84c18cf895fb8cb3f37`
- Flux Kustomization: Ready=True, applied the same revision
- Kustomization is active (`suspend` is not set), with `prune=false` and
  `force=false`
- Deployment revision: 2; 2 desired and 2 available
- Image: `sheshagiri62/wisecow@sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9`
- Pods: `wisecow-fb7bbd5cc-9pbln` (UID `6d9e48ba-a68f-44ad-8f50-94bd07793a0e`, IP `10.244.2.10`, worker `wisecow-multi-m03`) and `wisecow-fb7bbd5cc-mcnt8` (UID `ca76e5de-f13e-4bea-9857-443c519fa99c`, IP `10.244.1.16`, worker `wisecow-multi-m02`)
- Both Pods Ready with 0 restarts
- Previous ReplicaSet: 0 replicas; current ReplicaSet: 2/2 Ready
- ClusterIP Service: `10.109.253.124`, port 80, selector `app=wisecow`
- EndpointSlice: two endpoints, ports to application target 4499
- Ingress: Traefik class, host `wisecow.localhost`, TLS Secret reference `wisecow-tls`
- Current warning events in namespace `wisecow`: none
- In-Pod request through `wisecow.wisecow.svc.cluster.local`: HTTP 200 with
  complete cowsay/fortune response
- Requests/limits: 50m CPU/64Mi memory and 250m CPU/128Mi memory
- Container security: non-root UID/GID 10001, read-only root filesystem,
  privilege escalation disabled, all capabilities dropped; startup, readiness,
  and liveness probes are configured
- Host memory at capture: 881 MiB free of 16069 MiB
- Worker memory from the specified Minikube profile: about 119 MiB free and
  5822-5824 MiB available on each worker
- Kubernetes Metrics API was unavailable, so `kubectl top` usage metrics could
  not be captured

## HTTPS preflight limitation

The configured URL `https://wisecow.localhost/` could not be reached during
preflight: Windows `curl.exe` reported exit code 7, and no local process was
listening on ports 80 or 443. The application Pods and Flux remain healthy.
The user restored the existing Minikube tunnel; no TLS, Traefik, Minikube, or
host networking configuration was changed by this work.

The first monitor's 227 attempts reported 41 successes and 186 failures. CSV
review showed 147 connection failures (curl exit 7) during the tunnel outage
and 39 HTTP 200 responses rejected by the original, too-narrow fortune
validator. Its reported 18.06% is not a valid application availability rate
and is not rollout evidence. A subsequent interim monitor also used that
narrow validator. Both CSV/JSON pairs are preserved separately, but neither
is used for availability conclusions.

## Controlled change and monitor

The planned application-only change adds the OCI image description label to
`wisecow/Dockerfile`. It does not alter application code, ports, resource
limits, probes, security settings, or the reliability implementation.

`tests/rollout-availability-test.ps1` performs bounded, sequential HTTPS
requests using Windows `curl.exe`, requires HTTP 200 plus the complete
cowsay/fortune response, and records timestamp, status, latency, curl exit
code, response validity, and result. It uses
`--ssl-revoke-best-effort`; certificate verification remains enabled. CSV and
JSON evidence default to the Windows temporary directory. The monitor runs
until at least 100 attempts are recorded and its stop-signal file exists, or
its 45-minute maximum duration is reached.

The workflow run, published SHA tag and registry digest, automated GitOps
commit, Flux applied revision, rollout, and availability/latency measurements
are recorded below.

Monitor validation completed locally: the PowerShell parser reported no
syntax errors, Windows curl supports `--ssl-revoke-best-effort`, the live
in-cluster response passed the monitor's complete-response checks, and a
bounded one-request preflight correctly recorded the unreachable HTTPS
endpoint as a failed request (curl exit 7), not an incomplete attempt. This
preflight is not deployment availability evidence.

After tunnel restoration, 20 consecutive pre-push HTTPS requests returned
HTTP 200, curl exit 0, and valid complete cowsay/fortune responses. No TLS
verification bypass was used. For those 20 successful requests: minimum
latency 283.44 ms, average 422.35 ms, maximum 693.57 ms, p95 498.52 ms.
Evidence is saved outside the repository as
`wisecow-phase9-prepush-20-validated-20261227.csv`.

## GitOps and Kubernetes rollout

- Remote `deploy/wisecow` commit:
  `365d9c0476c0fa48c6ca7c246f407ffaf9d2508f`
- Flux GitRepository source revision:
  `deploy/wisecow@sha1:365d9c0476c0fa48c6ca7c246f407ffaf9d2508f`
- Flux Kustomization applied the same revision; Ready=True and Healthy=True
- Deployment revision changed from 2 to 3; rollout status completed
- Deployment image and Pod image IDs match:
  `sheshagiri62/wisecow@sha256:4105cfb8c563911500d89c0aa821d370de2a3a09fb21551248e51e48153880ae`
- New ReplicaSet `wisecow-5db98b9885`: 2 desired, 2 Ready
- Previous ReplicaSets for v1.0.0 and v1.0.1: scaled to 0
- New Pods:
  - `wisecow-5db98b9885-66m5r`, UID
    `655caec0-de82-4036-a17a-e06d28a8d329`, IP `10.244.2.12`,
    worker `wisecow-multi-m03`
  - `wisecow-5db98b9885-qdx9j`, UID
    `15cfb8bd-e8bb-4bee-bbbd-27566de2bf86`, IP `10.244.1.21`,
    worker `wisecow-multi-m02`
- Both Pods Ready with 0 restarts; Service ClusterIP remained
  `10.109.253.124`, and both EndpointSlice addresses are Ready
- Ingress remained on Traefik for `wisecow.localhost` with the existing TLS
  Secret reference
- The pulled image was reported as 45,642,540 bytes by the node
- Post-deployment host memory: 1616 MiB free of 16069 MiB; each worker reported
  about 693 MiB free and 5769-5770 MiB available
- Kubernetes Metrics API remained unavailable, so live per-Pod CPU/memory
  metrics could not be collected

The Deployment retained UID/GID 10001, a read-only root filesystem, a
writable `/app/runtime` volume, dropped capabilities, disabled privilege
escalation, 50m CPU/64Mi memory requests, 250m CPU/128Mi memory limits, and
startup/readiness/liveness probes. In-Pod `id` confirmed UID/GID 10001; the
application Service DNS returned HTTP 200 with a valid cowsay response.

One warning event occurred at `2026-12-27T11:42:59Z`: the readiness probe for
`wisecow-5db98b9885-qdx9j` exceeded its 3-second timeout. The Pod is currently
Ready with 0 restarts, and no repeated readiness or liveness warning was
found. A `socat` broken-pipe log entry was recorded at the same second; the
cause of the probe timeout was not conclusively established. Five availability
monitor samples around the warning still returned validated HTTP 200
responses. This is evidence of a transient probe warning, not proof of
uninterrupted availability.

The existing TLS smoke test's warning-event assertion filters for the prior
v1.0.1 ReplicaSet name, so it was not used to assess warnings for the new
ReplicaSet. The namespace-wide event query above is the authoritative
post-rollout warning result.

## Post-deployment HTTP and TLS validation

- Existing TLS smoke test: passed
- HTTP to HTTPS redirect: HTTP 308 with the expected HTTPS `Location`
- HTTPS: HTTP 200; Windows curl retained certificate verification, and
  OpenSSL verified the mkcert chain and `wisecow.localhost` hostname
- Existing TLS smoke test sequential requests: 20/20 passed
- Existing TLS smoke test concurrent requests: 5/5 returned HTTP 200
- Additional body-validated concurrent requests: 5/5 passed, each with curl
  exit 0 and complete cowsay/fortune content
- Additional sequential HTTPS run: 100/100 passed, 0 failed, 0 incomplete;
  success rate 100%
- 100-request latency: minimum 92.94 ms, average 314.01 ms, maximum
  1389.79 ms, p95 581.83 ms
- Internal Kubernetes Service DNS returned HTTP 200 with complete
  application content

The 100-request evidence is stored outside the repository as
`wisecow-phase9-postdeploy-100-20261227.csv` and its `.summary.json`. The
five-request concurrent evidence is
`wisecow-phase9-concurrent5-20261227.csv`.

## Deployment-spanning availability monitor

The corrected monitor ran from before the main push through the workflow,
promotion, Flux reconciliation, rollout, and post-deployment tests. Its final
result was 640 sequential requests, 640 successful, 0 failed, and 0
incomplete (observed success rate 100%). Latency across all requests:
minimum 72.97 ms, average 496.28 ms, maximum 6186.2 ms, p95 1146.92 ms.

Evidence is stored outside the repository as
`wisecow-phase9-predeploy-20261227.csv` and
`wisecow-phase9-predeploy-20261227.summary.json`. The deployment-spanning
sample and 100-request sample are observed results, not a guarantee of
uninterrupted availability.

## Security checks

- Reconciler authorization checks: patch named Deployment `yes`; read Secrets
  `no`; delete Deployment `no`.
- Runtime UID/GID: 10001/10001; `/app/runtime` writable and `/app` not writable.
- No tracked kubeconfig, certificate/private-key, or environment file paths
  were found by the tracked-path check.
- No private-key or common token signature matches were found in scanned text
  files. Gitleaks is not installed in this environment, so no Gitleaks history
  scan is claimed.
- Workflow top-level permission is `contents: read`; only the promotion job
  grants `contents: write`. Reconciler authorization allowed patching the
  named Deployment and denied Secret reads and Deployment deletion.
- A local Docker smoke rerun from WSL was unavailable because Docker CLI
  integration is not enabled in that WSL distribution. The exact automated
  Docker smoke-test step passed in the GitHub Actions run before publication.

## Manual documentation checkpoint

The application change was committed and pushed manually as
`2a13c6591d1265ab42025bef67009f3b2d32ec8c`. No Git staging, commit, or push
was performed by this validation work. The report remains a local untracked
file; after review, publish it manually:

```powershell
Set-Location C:\Users\shesh\Downloads\AccuKnox
git status --short --branch
git diff --check
git add docs/phase-9-validation.md
git diff --cached --check
git diff --cached
git commit -m "docs: record Phase 9 CI/CD validation evidence"
git push origin main
```

## Rollback reference

The previous known-good v1.0.1 image digest is
`sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9`.
Docker Hub registry inspection confirmed the `v1.0.1` tag still resolves to
that OCI index digest.
The pre-change GitOps commit is
`e083c34d3471a28574b7f84c18cf895fb8cb3f37`. Rollback should be performed by
reverting the GitOps deployment manifest to that known-good digest through a
reviewed commit on `deploy/wisecow`, then verifying Flux application and
Kubernetes health. No rollback has been executed.

## Availability monitor state

The corrected long-running monitor completed after the post-deployment tests;
it was gracefully stopped using its stop signal after its minimum request
count was met. The initial tunnel-outage and interim narrow-validator files
remain separate from the corrected evidence.

## Later final-audit observation

The Phase 10 audit later observed additional warning events associated with
the current ReplicaSet: readiness/liveness probe timeouts and one HTTP 408
readiness result. It also observed Endpoint/EndpointSlice controller
`Unauthorized` warnings. Both current Pods remained Ready with zero restarts,
and both Service endpoints remained ready. These later warnings were not part
of the Phase 9 640-request sampling window; their cause was not established.
After those events aged out, the corrected TLS smoke test passed and found no
warning events for Deployment revision 3. See
`phase-10-final-assessment.md` for the final audit details.

## Assessment screenshots to capture

- Successful GitHub Actions run showing build, smoke tests, publication, and
  promotion jobs
- Docker Hub SHA tag and its immutable digest
- `deploy/wisecow` commit showing only the image reference update
- Flux GitRepository and Kustomization Ready conditions with matching revision
- Kubernetes rollout showing both new replicas Ready on separate workers
- Availability-monitor CSV summary with request counts and latency percentiles
- Browser showing the verified HTTPS Wisecow response

Capture only screenshots that exist after the relevant checks pass; do not
include secrets, certificate private keys, or credentials.
