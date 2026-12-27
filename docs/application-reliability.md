# Wisecow application reliability candidate

## Purpose

This document describes the isolated reliability candidate developed after the
Phase 5 investigation. It preserves the original `wisecow/wisecow.sh` and
builds a separate local candidate image.

The candidate was used as the basis for the Phase 5 v1.0.1 implementation.
The existing live Deployment is deployed with the verified v1.0.1 digest.
No new registry publication is performed by this repository.

## Root cause

The original application creates a new `nc -lN` listener for every request.
After a request completes, the listener exits and the script sleeps for 0.01
seconds before starting another listener.

The investigation confirmed a listener restart gap:

- One direct request succeeded.
- The next four immediate requests were refused.
- A later request succeeded after a short wait.
- Probe-only baseline traffic generated readiness and liveness failures.

The existing resource limits and OOM behavior were not supported by evidence.

## Candidate architecture

```mermaid
flowchart LR
    Client[HTTP client] -->|TCP 4499| Socat[socat persistent listener]
    Socat -->|fork, max-children=10| Handler1[handle-request.sh]
    Socat --> Handler2[handle-request.sh]
    Socat --> HandlerN[handle-request.sh]
    Handler1 --> Fortune[fortune]
    Handler2 --> Fortune
    HandlerN --> Fortune
    Fortune --> Cowsay[cowsay]
    Cowsay --> Response[Independent HTTP response]
    Response --> Client
```

The candidate uses:

- A persistent socat TCP listener.
- `fork` for independent connection handlers.
- `max-children=10` to bound concurrency.
- A separate Bash handler process for each connection.
- Independent temporary body files.
- No shared response FIFO.

## Why `nc -lkN` is insufficient

A simple `nc -lkN` change can keep the listener open, but it does not remove the
shared FIFO design. Concurrent handlers would still write to the same
`response` file and can overwrite or consume each other's response.

The candidate therefore uses socat fork mode and a separate Bash handler
process per connection. Each handler creates its own temporary body file.

## Request handling

The handler:

1. Reads the request line with a five-second timeout and 8 KiB limit.
2. Parses method, target, and HTTP version.
3. Rejects malformed request lines.
4. Accepts `GET` and `HEAD`.
5. Consumes headers with 8 KiB individual limits, 32 KiB total limit,
   100-header limit, and a five-second inactivity timeout.
6. Rejects incomplete header sections.
7. Runs `fortune` with a five-second execution deadline.
8. Runs `cowsay` with a five-second execution deadline.
9. HTML-escapes generated content.
10. Writes an independent temporary body file.
11. Sends valid HTTP headers and body.

Client-supplied method and path values are never evaluated as shell commands.

The overall handler processing deadline is 10 seconds.

## HTTP response

The candidate sends:

```text
HTTP/1.1 200 OK\r\n
Content-Type: text/html; charset=utf-8\r\n
Content-Length: <accurate byte count>\r\n
Connection: close\r\n
\r\n
<pre>escaped cowsay output</pre>
```

The response uses CRLF line endings. The body file is used to calculate the
exact byte count.

For `HEAD`, the candidate returns the same `Content-Type` and `Connection`
headers with no body and no `Content-Length`. A dynamic representation length
is not calculated for `HEAD`.

For `405`, the response includes:

```text
Allow: GET, HEAD
```

HEAD error responses do not include a body or `Content-Length`.

## Concurrency and timeouts

The socat listener uses:

```text
fork
max-children=10
total inactivity timeout=5 seconds
```

The handler also uses a five-second per-line read timeout. These limits prevent
unbounded concurrent handlers and idle clients.

## Signal handling

`wisecow-reliable.sh`:

- Runs socat in a separate process group using `setsid`.
- Traps `SIGTERM` and `SIGINT`.
- Sends `SIGTERM` to the socat process group.
- Waits for socat to exit.
- Returns exit code 0 after a graceful stop.

`SOCAT_VERBOSE` controls socat diagnostic verbosity. The default is `0`.
The candidate logs concise operational messages and avoids logging raw
request targets.

The local Docker test confirmed:

```text
docker stop --time 5
container exit code 0
```

## Files

Candidate files:

- `wisecow/wisecow-reliable.sh`
- `wisecow/handle-request.sh`
- `tests/reliability-test.sh`

The standard promoted files are:

- `wisecow/wisecow.sh` preserved unchanged.
- `wisecow/wisecow-reliable.sh` promoted entrypoint.
- `wisecow/handle-request.sh` promoted handler.
- `wisecow/Dockerfile` promoted standard build.
- `wisecow/README.md` and `wisecow/LICENSE` preserved.

## Candidate image

Local image:

```text
wisecow:reliability-candidate-v2
```

Local image ID:

```text
sha256:12655a5d651847599ad072c422f7b132b865a7c6feac432d6be6b9355f3d1962
```

The image uses:

- Debian Bookworm slim
- Bash
- fortune-mod
- fortunes-min
- cowsay
- socat
- curl
- UID/GID 10001
- `/app/runtime` writable by UID/GID 10001
- read-only root filesystem compatibility

## Docker health check

The candidate health check performs all of these checks:

1. Curl completes successfully.
2. The HTTP request succeeds.
3. The response contains `<pre>`.
4. The response contains `</pre>`.
5. The response file is non-empty.

The curl deadline is 4 seconds, below the Docker health-check timeout of 5
seconds. The existing 30-second interval, 10-second start period, and 3 retries
remain unchanged.

Regression tests verified:

- Complete response: health command succeeds.
- Partial response: health command fails.
- Failed connection: health command fails.

## Local Docker validation

The candidate passed:

- Bash syntax validation
- Docker build
- Non-root UID/GID 10001
- HTTP 200
- Valid CRLF headers
- Accurate Content-Length
- `<pre>` and cowsay output
- 20 sequential requests with 200 ms delays: 20/20
- 50 immediate sequential requests: 50/50
- Two concurrent requests: 2/2
- Five concurrent requests: 5/5
- Ten concurrent requests: 10/10
- Twenty concurrent requests: 20/20
- HEAD response: valid, no body, no Content-Length
- POST response: 405 with `Allow: GET, HEAD`
- Oversized request line: 414
- Oversized header line: 431
- Oversized total headers: 431
- Oversized header count: 431
- Idle client timeout
- Incomplete request timeout
- Recovery after disconnected clients
- Docker health
- Container restart
- Graceful stop with exit code 0
- Read-only root filesystem
- 128 MiB memory and 250m CPU constraints
- Existing Docker smoke test

Observed sequential response times:

- 20-request average: 0.0807 seconds
- 50-request average: 0.1003 seconds

The 20 concurrent test completed in approximately 4.1 seconds at the
worst observed request time. The configured limit is 10 children, not 20.

## Standard v1.0.1 precheck build

The standard `wisecow/Dockerfile` was promoted to use the validated reliability
entrypoint and handler scripts. The original `wisecow.sh` is also copied into
the image at `/app/wisecow.sh` with root ownership and mode `0755`; it is
preserved as upstream source and is not the container entrypoint.

Build the release-precheck image:

```powershell
docker build -t wisecow:release-precheck-v1.0.1 ./wisecow
```

Precheck image ID:

```text
sha256:0211ef93c8a1f0bec50cbbf4a1da320347a7759a8fa21a3c04776ce9b833f0e1
```

Precheck image size:

```text
199565018 bytes
```

The standard build passed the existing smoke test and health-check
regression tests. It passed 20 and 50 sequential requests, 2/5/10 concurrent
requests, GET/HEAD/405 validation, and raw request-size checks.

The 20-concurrent standard-build stress test was not fully successful:

- Repeat 1: 11/20 successes, 9 failures
- Repeat 2: 10/20 successes, 10 failures

No automatic retries were used for that stress result. Ten concurrent requests
passed consistently in the dedicated test harness.

## Isolated Kubernetes validation

Temporary namespace:

```text
wisecow-candidate
```

The candidate image was loaded locally into both workers. It was not pushed.

Candidate pods:

- `wisecow-multi-m02`: one candidate pod
- `wisecow-multi-m03`: one candidate pod

The temporary Deployment and Service used:

- Two replicas
- Existing worker node selector
- Existing topology spread
- Existing 50m/64Mi requests
- Existing 250m/128Mi limits
- Existing security context
- Existing probe timings
- Read-only root filesystem
- Writable emptyDir runtime volume

### Probe-only baseline

The complete probe-only observation lasted 640.22 seconds:

- Duration: 640.22 seconds
- Both pods Ready throughout
- Restart counts remained zero
- EndpointSlice remained ready
- No warning events during the 600-second baseline samples
- Host memory remained responsive

### Controlled traffic

Five-minute observation:

- 10 HTTP requests at 30-second intervals
- 10/10 HTTP 200
- Average response time: 0.1351 seconds
Exact controlled observation duration: 271.26 seconds
- No warning events during the controlled traffic window
- Restart counts remained zero

### Direct and Service access

Both candidate pods returned HTTP 200 through direct pod port-forward.

The candidate Service:

- 20 sequential requests: 20/20
- 50 immediate requests: 50/50
- Two concurrent requests: 2/2
- Five concurrent requests: 5/5
- Ten concurrent requests: 10/10
- Twenty concurrent requests: 20/20
- Browser-style `/`: HTTP 200
- Browser-style `/favicon.ico`: HTTP 200

The candidate Service DNS test returned a valid cowsay response.

During the 20-concurrent Kubernetes test, one readiness probe timed out
while the pod remained Ready and no container restarted. This is a remaining
concurrency/probe interaction risk.

## Comparison

| Area | Existing application | Reliability candidate |
|---|---|---|
| Listener | New netcat listener per request | Persistent socat listener |
| Concurrency | Sequential | Forked independent handlers |
| Response storage | Shared FIFO | Independent temporary files |
| Concurrency limit | None | 10 children |
| Request timeout | None | Five-second per-line timeout |
| HTTP headers | Minimal | Content-Type, Content-Length, Connection |
| HTML escaping | No | Yes |
| Shutdown | No explicit handling | SIGTERM process-group cleanup |
| Original source | Preserved | Preserved separately |

## Resource consumption

Local candidate container:

- CPU limit: 250m
- Memory limit: 128Mi
- UID/GID: 10001

Kubernetes container stats:

- Worker 1: approximately 1.6 MiB memory
- Worker 2: approximately 1.6 MiB memory
- CPU: 0.00% in the sampled idle state

## Remaining limitations

- The candidate is local and not published.
- The candidate has not been tested with production-scale load.
- Twenty concurrent Kubernetes requests can overlap a 3-second probe timeout.
- The candidate does not add a full HTTP framework.
- The exact browser-side timeout from the original investigation was not
  reproduced.
- The candidate's persistent listener is not a production-grade HTTP server.
- A Kubernetes readiness probe timed out once during the 20-concurrent
  request test. The pod remained Ready and did not restart.
- Updated v2 browser verification is pending manual confirmation.

## Manual browser evidence

Manual Kubernetes browser verification was completed by the user:

- URL: `http://127.0.0.1:8097`
- Five Chrome tabs opened.
- Approximately 10–15 manual refreshes performed.
- Fortune quotations rendered successfully.
- Cowsay ASCII output rendered successfully.
- No connection failure was observed during the manual verification.

The user provided manual Chrome validation evidence for the original
reliability candidate:

- URL: `http://127.0.0.1:8095`
- Five browser tabs opened.
- Approximately 10–15 manual refreshes performed.
- Wisecow ASCII cow rendering was successful.
- Fortune quotation rendering was successful.

This evidence applies to the original candidate only. It is not evidence for
the updated v2 candidate.

## Live v1.0.1 deployment

The live Wisecow Deployment uses:

```text
sheshagiri62/wisecow@sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9
```

Post-deployment validation found 100 successful requests out of 100, two Ready
Pods, and zero current container restarts. The rolling-update observation found
241 successes out of 249 completed requests, with 8 failures and one
unaccounted/interrupted request. It is not documented as zero downtime.

## Rollback

The original published image remains:

```text
sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

No live deployment was changed.

## Proposed release plan

If approved for v1.0.1:

1. Review the candidate source and test evidence.
2. Create a separate release image.
3. Run local and isolated Kubernetes tests again.
4. Publish only the approved version and Git SHA tags.
5. Update the existing deployment only after explicit approval.
6. Monitor readiness, liveness, restart count, and HTTP success.
7. Keep the v1.0.0 digest available for rollback.
