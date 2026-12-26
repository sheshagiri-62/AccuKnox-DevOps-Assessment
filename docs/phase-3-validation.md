# Phase 3 validation report

## Docker configuration

Actual environment:

- Docker CLI: 29.10.2
- Docker Desktop: 4.103.0
- Docker Engine: 29.10.2
- Active context: `desktop-linux`
- Operating system: Linux
- Architecture: `x86_64`
- WSL Docker integration: disabled
- Working Docker CLI: Windows Docker CLI through Git Bash

## Git source revision

Current Git HEAD:

```text
4c598ac7c513ad1db0cfccc314fc76860ea8dd00
```

Current Git status was clean. No Git remote was configured.

The original `wisecow/wisecow.sh` remained unchanged.

## Existing local image

Existing `wisecow:phase2` image:

```text
sha256:b6aa12ba5fe7eafd61933643c573d8aeff05518e32b268ea6b0ebad6ecf17e58
```

The existing image had:

- Runtime user: `10001:10001`
- Working directory: `/app/runtime`
- Entrypoint: `/app/wisecow.sh`
- Exposed port: `4499/tcp`
- Docker health check: 30-second interval, 5-second timeout, 10-second
  start period, 3 retries

## Release candidate

A separate `wisecow:release-candidate` was built from current HEAD without
altering `wisecow:phase2` or `wisecow:practice`.

Local image ID:

```text
sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

OCI labels:

```text
org.opencontainers.image.revision=4c598ac7c513ad1db0cfccc314fc76860ea8dd00
org.opencontainers.image.source=https://github.com/nyrahul/wisecow
org.opencontainers.image.version=v1.0.0
```

The image was built with `--pull`. The base image resolved to:

```text
debian:bookworm-slim@sha256:8fc23199a66929a35c183c2592c022cd5a99f07fd512fc0e1b9cee4b7329fe2c
```

## Docker Hub repository

Repository:

```text
https://hub.docker.com/r/sheshagiri62/wisecow
```

The repository exists and is public. The Docker Hub API reported:

```text
namespace=sheshagiri62
name=wisecow
is_private=false
```

Remote `v1.0.0`, `latest`, and `sha-4c598ac` tags were absent before
publication.

## Authentication readiness

Docker authentication was completed manually by the user. Docker push
operations succeeded, which verified that the Docker CLI could authenticate
to Docker Hub.

The manual command used was:

```powershell
docker login
```

No password, personal access token, or browser authentication code was
requested or displayed.

## Pre-publication smoke test

The release candidate was tested through Git Bash on host port 8086:

```text
Image: wisecow:release-candidate
Host port: 8086
PASS: Docker daemon is available.
PASS: Container started and returned HTTP 200.
PASS: Response contains HTML and cowsay output.
PASS: Container runs as UID/GID 10001/10001.
PASS: Docker health status became healthy.
PASS: Container restart preserved application availability.
SUMMARY: All Docker smoke tests passed.
```

The disposable test container was removed by the script.

## Pre-publication checks

- Docker daemon connectivity: passed
- Release-candidate build: passed
- Application source unchanged: passed
- Runtime UID/GID 10001: passed
- Working directory: `/app/runtime`
- Runtime directory permissions: passed
- FIFO creation: passed
- HTTP 200: passed
- Cowsay response: passed
- Non-empty quotation: passed
- Docker health: passed
- Container restart: passed
- No host mounts: passed
- Not privileged: passed
- Original Apache 2.0 license present: passed
- No credential or private-key match found in `/app`: passed

## Published image

Destination repository:

```text
docker.io/sheshagiri62/wisecow
```

Visibility:

```text
Public
```

Source image:

```text
wisecow:release-candidate
sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

Git revision:

```text
4c598ac7c513ad1db0cfccc314fc76860ea8dd00
```

Published tags:

```text
sheshagiri62/wisecow:v1.0.0
sheshagiri62/wisecow:sha-4c598ac
sheshagiri62/wisecow:latest
```

All three tags were pushed successfully.

Push results:

| Tag | Registry digest | Result |
|---|---|---|
| `v1.0.0` | `sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815` | Pushed |
| `sha-4c598ac` | `sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815` | Pushed |
| `latest` | `sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815` | Pushed |

The `sha-4c598ac` and `latest` pushes reused layers already uploaded by the
versioned tag. Docker reported `Layer already exists` for reused layers.

## Remote verification

`docker buildx imagetools inspect` verified all three tags:

- Media type: OCI image index
- Index digest: `sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815`
- Platform manifest: `linux/amd64`
- Platform manifest digest: `sha256:d463ec739e453512c3419cae3e3ff60937b9d76fdcb0686a1d0d7a78dd783cb3`
- Attestation manifest: `unknown/unknown`
- Attestation digest: `sha256:678bff74e40ade3f259e45fc509b934482a8c52e6bec77ba42f9612095938959`

All three tags referenced the same index digest.

## Pull verification

Both release-tag and digest-pinned pulls succeeded:

```text
docker pull sheshagiri62/wisecow:v1.0.0
docker pull sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

Both reported `Status: Image is up to date`, because the local release candidate
already contained the same image layers.

## Registry container validation

A separate digest-pinned container was started:

```text
Name: wisecow-registry-test
Host port: 127.0.0.1:8085
Container port: 4499
Image: sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
Runtime user: 10001:10001
Working directory: /app/runtime
```

The container was running, non-privileged, had no host mounts, and became
healthy. HTTP 200 content contained `<pre>`, a non-empty quotation, and cowsay
ASCII output.

### Ten sequential registry requests

| Metric | Result |
|---|---|
| Total | 10 |
| Successful | 10 |
| Failed | 0 |
| Success | 100% |
| Minimum | 0.0482 seconds |
| Maximum | 0.1778 seconds |
| Average | 0.1053 seconds |

Every request returned HTTP 200.

The container was restarted and then returned HTTP 200 with healthy status.

## Digest-pinned smoke test

The existing smoke test was executed through Git Bash using the actual digest
reference on host port 8087:

```text
PASS: Docker daemon is available.
PASS: Container started and returned HTTP 200.
PASS: Response contains HTML and cowsay output.
PASS: Container runs as UID/GID 10001/10001.
PASS: Docker health status became healthy.
PASS: Container restart preserved application availability.
SUMMARY: All Docker smoke tests passed.
```

The disposable smoke-test container was removed.

## Browser validation

The registry container was opened at `http://localhost:8085` and rendered
cowsay content.

Screenshots:

- [Docker Hub repository](screenshots/docker-hub-repository.png)
- [Docker Hub tags](screenshots/docker-hub-tags.png)
- [Registry browser validation](screenshots/docker-registry-browser.png)

## Issues and resolutions

| Issue | Root cause | Resolution | Verification |
|---|---|---|---|
| `docker login --get-login` returned false | Docker CLI 29.10.2 does not support that option | Used actual authenticated push operations as the auth check | Three pushes succeeded |
| Registry container became unhealthy | A diagnostic `grep -R /app` process read the named pipe and stole the response | Killed only the diagnostic PIDs and restarted the container | HTTP 200 and healthy |
| `grep -R` diagnostic hung | It attempted to read the FIFO `response` | Replaced with file-specific `grep` checks | Source hashes and secret checks completed |

The health failure was caused by the diagnostic command, not the published
image. The container recovered after restart.

## Remaining limitations

- The original application remains sequential and may encounter listener
  restart gaps.
- Docker health status does not guarantee permanent reliability.
- The mutable `latest` tag should not be the only deployment reference.
- The build uses mutable `debian:bookworm-slim` and package repository versions.
- WSL Docker integration remains disabled; Git Bash was used for smoke tests.

## Final status

Phase 3 completed successfully. The public Docker Hub repository contains
`v1.0.0`, `sha-4c598ac`, and `latest`. Remote metadata, digest-pinned pull,
registry container runtime, HTTP reliability, restart behavior, browser
rendering, and digest-pinned smoke test were validated.
