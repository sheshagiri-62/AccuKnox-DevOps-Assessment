# Wisecow Dockerization

## Purpose

This document describes the Phase 2 container implementation. It preserves
the original `wisecow/wisecow.sh` source and adds a container runtime around
that source.

## Container architecture

```mermaid
flowchart LR
    User[Browser or curl] -->|127.0.0.1:8080| HostPort[Host loopback port]
    HostPort -->|Docker publish| ContainerPort[Container TCP 4499]
    ContainerPort --> NC[netcat listener]
    NC --> App[Original wisecow.sh]
    App --> Fortune[fortune]
    Fortune --> Cowsay[cowsay]
    Cowsay --> FIFO[response named pipe]
    FIFO --> NC
    NC --> User
    Health[Docker HEALTHCHECK] -->|curl localhost:4499| ContainerPort
```

## Base image selection

The image uses:

```text
debian:bookworm-slim
```

This is a Debian release image rather than an unversioned `latest` tag. It is
small, official, and supports the required Debian packages. Debian Bookworm
also matches the package behavior used by the original application.

`debian:bookworm-slim` is still a mutable base tag. The build also installs
package versions selected by the current Debian repositories. Therefore, the
image is reproducible from the current Dockerfile and build context but is not
fully deterministic across future base or package updates.

An Alpine image was considered but rejected because the application uses
Debian package names and OpenBSD netcat behavior. A full Debian image was not
selected because the slim variant provides the required runtime with fewer
packages.

## Final Dockerfile

```dockerfile
FROM debian:bookworm-slim

ARG APP_UID=10001
ARG APP_GID=10001

ENV PATH="/usr/games:${PATH}"

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        fortune-mod \
        fortunes-min \
        cowsay \
        netcat-openbsd \
        curl \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid "${APP_GID}" wisecow \
    && useradd --uid "${APP_UID}" --gid "${APP_GID}" \
        --no-create-home --home-dir /app --shell /usr/sbin/nologin wisecow

WORKDIR /app/runtime

COPY --chown=root:root --chmod=0755 wisecow.sh /app/wisecow.sh
COPY --chown=root:root --chmod=0644 LICENSE /app/LICENSE

RUN mkdir -p /app/runtime \
    && chown "${APP_UID}:${APP_GID}" /app/runtime \
    && chmod 0750 /app/runtime

USER ${APP_UID}:${APP_GID}

EXPOSE 4499

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD curl --fail --silent --show-error --max-time 5 \
        http://127.0.0.1:4499/ | grep -q '<pre>'

ENTRYPOINT ["/app/wisecow.sh"]
```

## Dockerfile instruction explanations

### `FROM debian:bookworm-slim`

Selects the official Debian 12 slim base. It avoids an unversioned `latest`
tag and supplies a stable Linux filesystem for Bash and Debian packages.

### `ARG APP_UID=10001` and `ARG APP_GID=10001`

Defines predictable numeric IDs for the application user and group.
`10001` is an unprivileged UID/GID that does not conflict with common system
IDs.

### `ENV PATH="/usr/games:${PATH}"`

Adds `/usr/games`, where Debian installs `fortune` and `cowsay`, to the
runtime `PATH`.

### Package installation `RUN`

The apt update and install are in the same layer. `--no-install-recommends`
prevents optional packages. The package list is removed afterward to reduce
image size. The installed packages are:

- `bash`: executes the original script.
- `fortune-mod`: provides `fortune`.
- `fortunes-min`: supplies the minimum quotation database.
- `cowsay`: renders the quotation.
- `netcat-openbsd`: provides `nc -lN`.
- `curl`: performs the Docker health check.

`mkfifo` comes from Debian coreutils, which is present in the base image.

### User and group creation `RUN`

Creates a dedicated `wisecow` group and user. The user has no home directory,
uses `/usr/sbin/nologin`, and has UID/GID 10001.

### `WORKDIR /app/runtime`

Sets the application working directory. The original script creates
`response` in the current directory, so this directory must be writable.

### Script `COPY`

Copies the original script to `/app/wisecow.sh` with root ownership and
mode `0755`. The runtime user can execute it but cannot modify it.

### License `COPY`

Copies the original Apache 2.0 license to `/app/LICENSE` with mode `0644`.

### Runtime directory `RUN`

Creates `/app/runtime`, assigns it to UID/GID 10001, and sets mode `0750`.
This gives the application user write access without using `chmod 777`.

### `USER 10001:10001`

Runs the application as the dedicated non-root user. This is applied to the
application and health check process.

### `EXPOSE 4499`

Documents the application port. It does not publish the port by itself.

### `HEALTHCHECK`

Requests `http://127.0.0.1:4499/` inside the container and requires a
non-empty response containing `<pre>`.

- Interval: 30 seconds
- Timeout: 5 seconds
- Start period: 10 seconds
- Retries: 3

The health check is intentionally not more aggressive because the application
uses a sequential listener and a listener restart gap.

### `ENTRYPOINT ["/app/wisecow.sh"]`

Uses exec-form startup. Docker starts the original script directly as PID 1,
without a wrapper or process manager.

## Build context and `.dockerignore`

The build context is `wisecow/`, not the complete project. The context contains
only:

- `wisecow.sh`
- `LICENSE`
- `Dockerfile`
- `.dockerignore`

The `.dockerignore` excludes upstream README text, Git metadata, response
files, temporary files, logs, credentials, private keys, environment files,
IDE configuration, and caches.

## Layer caching

The package installation layer is placed before source copying. A source
change therefore does not invalidate the package installation cache. The
second build used cached package, user, workdir, and copy layers.

## Working directory and named pipe

The original script removes `response` and creates it with `mkfifo`. The
container uses a Linux overlay filesystem and `/app/runtime` is writable by
UID/GID 10001. The FIFO is recreated on every application start.

## Networking

The container exposes TCP 4499. The demo publishes only:

```text
127.0.0.1:8080 -> container:4499
```

The host browser URL is:

```text
http://localhost:8080
```

## Startup and shutdown behavior

The script runs in the foreground and Docker can manage its lifecycle. The
current script has no explicit SIGTERM handler. Docker stop with a 5-second
timeout caused forced termination with exit code 137. A minimal init process
was not added because it would not fix the original script's signal handling
and would add unnecessary complexity.

## Known limitations

- The listener handles one connection at a time.
- Immediate requests can encounter a listener restart gap.
- A later request may timeout and require application restart.
- The script has no graceful shutdown handling.
- The response has minimal HTTP headers.
- Docker health status does not guarantee permanent application reliability.

## Build, run, and test commands

```bash
docker build -t wisecow:phase2 ./wisecow
docker run -d --name wisecow-phase2 \
  -p 127.0.0.1:8080:4499 wisecow:phase2
curl -i --max-time 5 http://localhost:8080
docker logs wisecow-phase2
docker inspect wisecow-phase2
docker stop --timeout 5 wisecow-phase2
docker start wisecow-phase2
docker restart --timeout 5 wisecow-phase2
tests/docker-smoke-test.sh
```

The smoke test is configurable through `IMAGE_NAME`, `HOST_PORT`,
`TIMEOUT_SECONDS`, `CONTAINER_NAME`, and `READINESS_SECONDS`.

## Future Kubernetes considerations

The container is suitable for a later Kubernetes Deployment:

- Container port 4499 is explicit.
- The application user is non-root.
- The runtime directory is writable.
- The health check provides a model for a startup/readiness probe.
- The sequential listener requires a conservative probe interval.
- Native Kubernetes HTTP probes evaluate HTTP status codes; they cannot inspect
  response body content.
- A readiness probe should use a conservative HTTP status check.
- A liveness probe must tolerate the application's listener restart gap.

No Kubernetes manifest or cluster operation is included in Phase 2.
