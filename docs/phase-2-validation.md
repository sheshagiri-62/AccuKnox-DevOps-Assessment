# Phase 2 validation report

## Docker environment

Actual Docker environment:

- Docker CLI: 29.10.2
- Docker Desktop: 4.103.0
- Docker Engine: 29.10.2
- Active context: `desktop-linux`
- Operating system: Linux
- Architecture: `x86_64`
- Kernel: 6.18.33.2-microsoft-standard-WSL2
- Storage driver: `overlayfs`
- Buildx: v0.39.0
- Host port 8080: available
- Existing Wisecow images: none
- Existing Wisecow containers: none

Docker Desktop was connected in Linux-container mode. WSL Docker integration
was not enabled, so direct WSL Docker daemon access failed. The actual smoke
test was executed through Git Bash, which uses the working Windows Docker CLI.

## Image details

| Property | Actual value |
|---|---|
| Base image | `debian:bookworm-slim` |
| Base digest | `sha256:8fc23199a66929a35c183c2592c022cd5a99f07fd512fc0e1b9cee4b7329fe2c` |
| Image name/tag | `wisecow:phase2` |
| Image ID | `sha256:b6aa12ba5fe7eafd61933643c573d8aeff05518e32b268ea6b0ebad6ecf17e58` |
| Architecture | `amd64` |
| OS | `linux` |
| Size | 198,285,988 bytes |
| Docker image list size | 198 MB disk usage, 45.3 MB content |
| Root filesystem layers | 7 |
| Runtime user | `10001:10001` |
| Working directory | `/app/runtime` |
| Entrypoint | `/app/wisecow.sh` |
| Exposed port | `4499/tcp` |
| Health check | 30-second interval, 5-second timeout, 10-second start period, 3 retries |

The initial build completed successfully. The second build used cached
package, user, workdir, copy, and runtime-directory layers.

Build output included a non-fatal update-alternatives warning about missing
netcat manpage links. It did not affect application behavior.

## Container configuration

The demonstration container:

```text
Name: wisecow-phase2
Image: wisecow:phase2
Port mapping: 127.0.0.1:8080 -> 4499
Runtime user: 10001:10001
Working directory: /app/runtime
Health status: healthy
```

Container inspection confirmed:

- Status: running
- Privileged: false
- No bind mounts
- No Docker socket mount
- No host directories mounted
- No extra capabilities added
- Only container port 4499 exposed

## Commands executed

Important commands included:

```bash
docker --version
docker version
docker info
docker context show
docker context ls
docker buildx version
docker image ls
docker container ls -a
docker build -t wisecow:phase2 ./wisecow
docker image inspect wisecow:phase2
docker history wisecow:phase2
docker run -d --name wisecow-phase2 \
  -p 127.0.0.1:8080:4499 wisecow:phase2
docker exec wisecow-phase2 id
docker exec wisecow-phase2 stat ...
docker logs wisecow-phase2
docker inspect wisecow-phase2
docker port wisecow-phase2
curl -i --max-time 5 http://localhost:8080
docker stop --timeout 5 wisecow-phase2
docker start wisecow-phase2
docker restart --timeout 5 wisecow-phase2
tests/docker-smoke-test.sh
```

## Test results

| Test ID | Test | Expected | Actual | Status |
|---|---|---|---|---|
| T01 | Docker Engine connectivity | Engine reachable | Docker Desktop engine reachable | PASS |
| T02 | Docker image build | Build succeeds | `wisecow:phase2` built successfully | PASS |
| T03 | Docker image metadata | Correct user, workdir, port, health | Metadata matched the Dockerfile | PASS |
| T04 | Dependency validation | Required commands work | Bash, fortune, cowsay, nc, curl, mkfifo worked | PASS |
| T05 | Container startup | Container starts | Container started successfully | PASS |
| T06 | Container running state | Container remains running | Container remained running | PASS |
| T07 | Non-root execution | UID/GID 10001 | `uid=10001(wisecow) gid=10001(wisecow)` | PASS |
| T08 | Script permissions | Executable, root-owned | `-rwxr-xr-x 755 root:root` | PASS |
| T09 | Runtime directory write access | Runtime user can write | Directory was `750 wisecow:wisecow` and writable | PASS |
| T10 | Named pipe creation | FIFO created in runtime directory | `fifo 644 wisecow:wisecow /app/runtime/response` | PASS |
| T11 | Host-to-container port mapping | Loopback port 8080 maps to 4499 | `127.0.0.1:8080 -> 4499` | PASS |
| T12 | Internal HTTP connectivity | HTTP 200 inside container | HTTP 200 returned | PASS |
| T13 | External host connectivity | HTTP 200 from host | HTTP 200 returned | PASS |
| T14 | HTTP 200 response | Status 200 | Status 200 on tested requests | PASS |
| T15 | Non-empty quotation | Fortune text present | Non-empty generated quotation present | PASS |
| T16 | Cowsay output | Cow ASCII present | `^__^` and cowsay drawing present | PASS |
| T17 | HTML response | `<pre>` present | `<pre>` element present | PASS |
| T18 | Docker HEALTHCHECK | Actual HTTP response checked | Health became healthy | PASS |
| T19 | 20 delayed requests | All requests succeed | 20/20 HTTP 200 | PASS |
| T20 | 10 immediate requests | Results reported honestly | 10/10 HTTP 200 | PASS |
| T21 | Two-minute availability | Application and health remain available | 13/13 HTTP 200, health healthy on all samples | PASS |
| T22 | Container restart | HTTP works after restart | HTTP 200 after `docker restart` | PASS |
| T23 | Container stop behavior | Bounded stop and state recorded | 5.424 seconds, exit code 137 | PASS |
| T24 | Fresh container recreation | New container works | Fresh container returned HTTP 200 | PASS |
| T25 | Browser validation | Browser rendering succeeds | Browser displayed cowsay content | PASS |
| T26 | Docker build caching | Second build uses cache | Package and source layers were cached | PASS |

## HTTP performance

### 20 sequential requests with 0.2-second delays

| Metric | Result |
|---|---|
| Total requests | 20 |
| Successful | 20 |
| Failed | 0 |
| Success percentage | 100% |
| Minimum response time | 0.0422 seconds |
| Maximum response time | 0.1785 seconds |
| Average response time | 0.0983 seconds |

Every request returned HTTP 200.

### 10 immediate sequential requests

| Metric | Result |
|---|---|
| Total requests | 10 |
| Successful | 10 |
| Failed | 0 |
| Success percentage | 100% |
| Minimum response time | 0.0324 seconds |
| Maximum response time | 0.0596 seconds |
| Average response time | 0.0402 seconds |

No artificial delay was used. These results do not guarantee that every future
immediate request will succeed because the original listener restart behavior
is known to have a gap.

### Two-minute availability observation

Thirteen samples were taken at approximately 10-second intervals:

- Total samples: 13
- HTTP 200: 13
- Failed: 0
- Success percentage: 100%
- Docker health status: healthy on all 13 samples

## Health check observations

Docker's health log contained five successful health check cycles with exit
code 0. The health status remained `healthy` during the two-minute observation.

The health check verifies an actual HTTP response containing `<pre>`. It does
not prove permanent reliability, and Docker does not automatically restart an
unhealthy container without a separate recovery mechanism.

## Lifecycle results

The demonstration container was stopped with a bounded 5-second timeout:

- Stop duration: 5.424 seconds
- Exit code: 137
- OOM killed: false
- Forced termination occurred after the timeout
- Host port was released

The same container was started again:

- FIFO was recreated
- HTTP 200 returned
- Health status transitioned to `starting` and later `healthy`

`docker restart --timeout 5` took 5.6 seconds and was followed by HTTP 200.
The result confirms that the original script has no explicit graceful SIGTERM
handling.

## Security validation

The demo container:

- Runs as UID/GID 10001
- Is not privileged
- Has no Docker socket mount
- Has no host directory mount
- Has no extra Linux capabilities
- Uses a root-owned executable
- Cannot modify `/app/wisecow.sh`
- Contains no credentials or private keys

Additional validation containers were tested with:

```text
--cap-drop=ALL
--security-opt=no-new-privileges
```

Both the standard restricted container and a read-only root filesystem
container returned HTTP 200 and became healthy.

The read-only container used:

```text
--read-only
--tmpfs /app/runtime:rw,noexec,nosuid,size=16m,uid=10001,gid=10001,mode=0750
```

This confirms that a read-only root filesystem is compatible with the
application when `/app/runtime` is separately writable.

## Automated smoke test

The smoke test was executed through Git Bash because WSL Docker integration
was not enabled. The actual result was:

```text
PASS: Docker daemon is available.
PASS: Container started and returned HTTP 200.
PASS: Response contains HTML and cowsay output.
PASS: Container runs as UID/GID 10001/10001.
PASS: Docker health status became healthy.
PASS: Container restart preserved application availability.
SUMMARY: All Docker smoke tests passed.
```

The test created a uniquely named disposable container on host port 8084,
verified HTTP and health, restarted the container, and removed only the
container it created.

## Issues and resolutions

| Issue | Root cause | Resolution | Verification |
|---|---|---|---|
| WSL Docker daemon access failed | Docker Desktop WSL integration was not enabled | Used Git Bash with the working Windows Docker CLI | Smoke test passed |
| Initial smoke test reported daemon unavailable | The WSL Docker CLI could not reach the daemon | Ran the same script from Git Bash | All checks passed |
| `stat` command formatting failed in one diagnostic | Shell quoting was interpreted by PowerShell | Used direct `docker exec stat` syntax | FIFO type and ownership verified |
| Stop took 5 seconds and exit code was 137 | Original script has no SIGTERM handler | Documented limitation; no source modification | HTTP recovered after restart |

## Screenshot evidence

The browser screenshot is:

[docker-browser-validation.png](/C:/Users/shesh/Downloads/AccuKnox/docs/screenshots/docker-browser-validation.png)

It was captured from `http://localhost:8080` after the container returned
HTTP 200.

## Remaining limitations

- The original script has no graceful shutdown handling.
- The listener is sequential.
- Immediate request behavior can still encounter a listener restart gap.
- Docker health status does not guarantee permanent reliability.
- WSL Docker integration is not enabled; Git Bash was used for the smoke test.

## Final status

Phase 2 containerization and testing completed successfully. The image,
container, security restrictions, health check, lifecycle behavior,
reliability tests, smoke test, and documentation were validated.
