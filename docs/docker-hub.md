# Docker Hub integration

## Purpose

Docker Hub provides a registry for the Wisecow image. It allows the image to
be pulled on another machine, pinned by digest, and consumed by future
Kubernetes and CI/CD automation.

## Registry architecture

```mermaid
flowchart LR
    Git[Git revision 4c598ac] --> Build[Docker build]
    Build --> RC[wisecow:release-candidate]
    RC --> Tags[Version, Git SHA, latest tags]
    Tags --> Hub[Docker Hub: sheshagiri62/wisecow]
    Hub --> Pull[Docker pull]
    Pull --> RegistryTest[Registry validation container]
    RegistryTest --> K8s[Future Kubernetes]
    RegistryTest --> CI[Future GitHub Actions]
```

## Repository

The intended public repository is:

```text
https://hub.docker.com/r/sheshagiri62/wisecow
```

Docker repository reference:

```text
docker.io/sheshagiri62/wisecow
```

The repository exists publicly. The intended release tags were absent before
publication and are now present.

## Source traceability

The release candidate was built from current Git HEAD:

```text
4c598ac7c513ad1db0cfccc314fc76860ea8dd00
```

The local release-candidate image ID was:

```text
sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

OCI labels recorded:

```text
org.opencontainers.image.revision=4c598ac7c513ad1db0cfccc314fc76860ea8dd00
org.opencontainers.image.source=https://github.com/nyrahul/wisecow
org.opencontainers.image.version=v1.0.0
```

## Tagging strategy

The intended tags are:

```text
sheshagiri62/wisecow:v1.0.0
sheshagiri62/wisecow:sha-4c598ac
sheshagiri62/wisecow:latest
```

The version tag identifies the application release. The Git SHA tag provides
source traceability. `latest` is convenient for demonstrations but is mutable
and should not be the only deployment reference.

## Authentication

The user performs Docker Hub authentication manually:

```powershell
docker login
```

Do not paste a password or personal access token into chat. Do not print
Docker credential-store contents.

Docker authentication was completed manually by the user. The push operation
confirmed that the Docker CLI could authenticate to Docker Hub.

## Build and tag commands

Build a traced release candidate:

```powershell
docker build --pull `
  --label org.opencontainers.image.revision=4c598ac7c513ad1db0cfccc314fc76860ea8dd00 `
  --label org.opencontainers.image.source=https://github.com/nyrahul/wisecow `
  --label org.opencontainers.image.version=v1.0.0 `
  -t wisecow:release-candidate ./wisecow
```

After approval, create the intended tags:

```powershell
docker tag wisecow:release-candidate sheshagiri62/wisecow:v1.0.0
docker tag wisecow:release-candidate sheshagiri62/wisecow:sha-4c598ac
docker tag wisecow:release-candidate sheshagiri62/wisecow:latest
```

Push versioned and Git SHA tags before `latest`:

```powershell
docker push sheshagiri62/wisecow:v1.0.0
docker push sheshagiri62/wisecow:sha-4c598ac
docker push sheshagiri62/wisecow:latest
```

Do not use `--all-tags`.

## Image IDs, manifests, and digests

A local image ID identifies the local image configuration. A registry
manifest digest identifies content stored in the registry. A multi-platform
image index digest can differ from the platform-specific manifest digest.

After push, inspect the remote reference:

```powershell
docker buildx imagetools inspect sheshagiri62/wisecow:v1.0.0
```

Actual published index digest:

```text
sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

The platform-specific manifest digest is:

```text
sha256:d463ec739e453512c3419cae3e3ff60937b9d76fdcb0686a1d0d7a78dd783cb3
```

Use the actual registry digest returned by this command for digest-pinned
pulls:

```powershell
docker pull sheshagiri62/wisecow@sha256:<actual-digest>
```

The actual digest-pinned pull is:

```powershell
docker pull sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

## Pull and run

After publication:

```powershell
docker pull sheshagiri62/wisecow:v1.0.0
docker run -d --name wisecow-registry-test `
  -p 127.0.0.1:8085:4499 `
  sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
curl.exe -i --max-time 5 http://127.0.0.1:8085/
```

## Version management

Use semantic versioning:

- Patch: `v1.0.1` for backward-compatible fixes.
- Minor: `v1.1.0` for backward-compatible features.
- Major: `v2.0.0` for incompatible changes.

Keep Git SHA tags and registry digests for traceability. Mutable tags such as
`latest` can move, so rollback should use a verified earlier version tag or
digest.

## Future Kubernetes and CI/CD

Future Kubernetes deployments can reference a digest-pinned image. Native
Kubernetes HTTP probes evaluate status codes, not response body content.

Future GitHub Actions can:

1. Build the image.
2. Run `tests/docker-smoke-test.sh`.
3. Tag the image with semantic version and Git SHA.
4. Push the image.
5. Deploy the verified digest.

No Kubernetes manifest or GitHub Actions workflow is included in Phase 3.

## Troubleshooting

### Authentication failed

Run `docker login` manually. If the error mentions credentials or token
permissions, verify the Docker Hub account and access token without printing
the token.

### Tag already exists remotely

Inspect the remote tag with `docker buildx imagetools inspect`. Do not
overwrite it if it references different content.

### Pull is not anonymous

The repository is public. If anonymous access fails, verify the repository
name and Docker Hub availability. Do not log out of the existing account
without permission.
