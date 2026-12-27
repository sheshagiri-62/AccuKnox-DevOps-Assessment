# Wisecow v1.0.1 release preparation

## Purpose

This document records local preparation for a future v1.0.1 Wisecow release.
No registry image was published and no Kubernetes live deployment was changed.

## Promoted implementation

The standard `wisecow/Dockerfile` now builds the validated reliability
implementation:

- Persistent socat TCP listener.
- Independent Bash request handlers.
- Maximum of 10 socat children.
- Bounded request-line, header, and processing limits.
- Valid GET, HEAD, and 405 responses.
- Correct HTML escaping and CRLF responses.
- Corrected Docker health check.
- Non-root UID/GID 10001.
- Read-only root filesystem compatibility.
- Writable `/app/runtime` volume.

The original upstream `wisecow/wisecow.sh` remains unchanged and is copied
read-only into the standard image for attribution and recovery. It is not the
container entrypoint.

## Precheck image

Local precheck image:

```text
wisecow:release-precheck-v1.0.1
```

Image ID:

```text
sha256:0211ef93c8a1f0bec50cbbf4a1da320347a7759a8fa21a3c04776ce9b833f0e1
```

Image size:

```text
199565018 bytes
```

Validation results:

- Docker smoke test: passed.
- Health-check complete, partial, and failed-request regressions: passed.
- 20 sequential requests: 20/20.
- 50 immediate sequential requests: 50/50.
- 2 concurrent requests: 2/2.
- 5 concurrent requests: 5/5.
- 10 concurrent requests: 10/10.
- 20 concurrent request stress: failed in repeated standard-build runs.
- GET, HEAD, 405, malformed, and oversized request checks: passed.
- Read-only root filesystem and non-root execution: passed.
- Docker restart and stop/start: passed.
- Graceful stop exit code: 0.

Architecture:

```text
amd64/linux
```

## Candidate comparison

The promoted standard build uses the same runtime behavior as the validated
candidate build. It adds the original upstream `wisecow.sh` as a read-only
copy at `/app/wisecow.sh`.

No behavior-changing dependency or application rewrite was introduced during
promotion.

## Standard build validation

Standard image:

```text
wisecow:release-precheck-v1.0.1
```

Standard image ID:

```text
sha256:0211ef93c8a1f0bec50cbbf4a1da320347a7759a8fa21a3c04776ce9b833f0e1
```

Standard image size:

```text
199565018 bytes
```

The standard build passed:

- Docker image build.
- Docker smoke test.
- Docker health-check regression test.
- HTTP 200 and cowsay/`<pre>` response validation.
- HEAD response with no body or Content-Length.
- 405 response with `Allow: GET, HEAD`.
- Oversized request-line and header checks.
- 20 sequential HTTP requests: 20/20.
- 50 immediate sequential HTTP requests: 50/50.
- 2 concurrent requests: 2/2.
- 5 concurrent requests: 5/5.
- 10 concurrent requests: 10/10.
- Read-only root filesystem.
- Non-root UID/GID 10001.
- Docker restart.
- Graceful stop with exit code 0.
- Temporary file cleanup.

The standard build did not pass 20-concurrent stress validation:

- First repeat: 11/20 successes.
- Second repeat: 10/20 successes.

Failures were observed as timeout or connection failures under the 250m CPU
and 128Mi memory constraints. No automatic retries were used.

This 20-concurrent result is a known limitation, not a passing result.

## Kubernetes manifest review

Server-side dry-run validation passed for:

- `kubernetes/namespace.yaml`
- `kubernetes/deployment.yaml`
- `kubernetes/service.yaml`

The live Wisecow Deployment remains unchanged and uses:

```text
sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

The live Deployment uses two replicas, worker node selection, topology spread,
50m/64Mi requests, 250m/128Mi limits, read-only root filesystem, writable
emptyDir runtime volume, and existing HTTP probes.

## Kubernetes validation evidence

The isolated candidate environment used:

- Profile: `wisecow-multi`
- Namespace: `wisecow-candidate`
- Probe-only baseline: 640.22 seconds
- Controlled traffic window: 271.26 seconds
- 20 and 50 sequential requests: passed
- 2, 5, 10, and 20 concurrent requests: validated
- Candidate Service port-forward at `127.0.0.1:8097`

Manual Kubernetes browser verification was completed by the user:

- Five Chrome tabs.
- Approximately 10–15 refreshes.
- Fortune and cowsay output rendered successfully.
- No connection failure was observed during the manual test.

Do not claim uninterrupted availability for every minute of the Pod age period.

## Remaining limitations

- 20-concurrent standard-build stress failed in repeated local tests.
- One historical readiness timeout occurred during prior 20-concurrent
  Kubernetes testing.
- The implementation is not a production-grade HTTP server framework.
- The 10-child limit is intentional and should not be described as proof that
  20 concurrent requests are supported.
- v1.0.1 is not published or deployed.

## Rollback reference

Existing v1.0.0 registry reference:

```text
sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

## Proposed publication commands

After explicit publication approval:

```powershell
docker tag wisecow:release-precheck-v1.0.1 sheshagiri62/wisecow:v1.0.1
docker tag wisecow:release-precheck-v1.0.1 sheshagiri62/wisecow:sha-<git-sha>
docker push sheshagiri62/wisecow:v1.0.1
docker push sheshagiri62/wisecow:sha-<git-sha>
docker buildx imagetools inspect sheshagiri62/wisecow:v1.0.1
```
