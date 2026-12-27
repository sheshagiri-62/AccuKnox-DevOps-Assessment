# Phase 8 continuous deployment

## Purpose

Phase 8 connects the existing Wisecow CI pipeline to a GitOps deployment
branch. Docker images are built and tested on `main`, immutable registry
digests are promoted to `deploy/wisecow`, and Flux reconciles those manifests
into the `wisecow` namespace.

Publishing the deployment branch is a separate manual action. The live
deployment remains unchanged until the branch is published and Flux is resumed.

## Architecture

```mermaid
flowchart LR
    Dev[Developer push to main] --> CI[GitHub Actions]
    CI --> Build[Build linux/amd64 image]
    Build --> Test[Smoke and reliability tests]
    Test --> Hub[Docker Hub SHA tag]
    Hub --> Digest[Registry OCI digest]
    Digest --> DeployBranch[deploy/wisecow branch]
    DeployBranch --> GitRepo[Flux GitRepository]
    GitRepo --> Kustomization[Flux Kustomization]
    Kustomization --> Kube[Wisecow Deployment and Service]
    Kube --> Pods[Two Wisecow Pods]
    Pods --> Traefik[Traefik HTTPS Ingress]
```

The promotion job uses `GITHUB_TOKEN` with `contents: write`. It does not use
Kubernetes credentials or a personal access token.

## Deployment branch

The deployment branch contains only:

```text
clusters/wisecow-multi/wisecow/deployment.yaml
clusters/wisecow-multi/wisecow/service.yaml
clusters/wisecow-multi/wisecow/ingress.yaml
clusters/wisecow-multi/wisecow/kustomization.yaml
```

The branch is an orphan branch. It must not contain application source,
workflows, certificates, private keys or Flux bootstrap resources.

## Flux configuration

The public GitRepository watches:

```text
Repository: sheshagiri-62/AccuKnox-DevOps-Assessment
Branch: deploy/wisecow
Interval: 1m
```

The Kustomization is initially suspended:

```text
suspend: true
prune: false
force: false
deletionPolicy: Orphan
```

It uses the `wisecow-reconciler` ServiceAccount and the restricted
`wisecow-reconciler` Role.

## Restricted RBAC

Positive permissions:

- Patch the named `wisecow` Deployment.
- Patch the named `wisecow` Service.
- Patch the named `wisecow` Ingress.
- Get/list/watch enough deployment status for reconciliation.

Denied permissions:

- Read TLS Secret data.
- Delete the Wisecow Deployment.
- Modify Traefik resources.
- Modify unrelated namespaces.
- Modify cluster-level resources.

## CI behavior

Pull requests and feature branches never deploy.

On trusted `main` pushes:

1. Validate Bash scripts.
2. Build a linux/amd64 image.
3. Run the Docker smoke test.
4. Push the SHA-based image tag.
5. Read the published OCI index digest.
6. Update only the Wisecow image reference.
7. Commit and push `deploy/wisecow`.

Documentation-only main commits do not promote because the workflow detects
changes outside `wisecow/`.

## Activation

Before activation:

1. Publish the `deploy/wisecow` branch.
2. Wait for Flux source Ready.
3. Verify the fetched revision.
4. Perform a server-side dry run.
5. Compare live Deployment revision and Pod UIDs.
6. Resume the suspended Kustomization.

No automatic reconciliation should occur while the branch is absent or the
Kustomization remains suspended.

## Rollback

Rollback is documented, not automatic:

1. Suspend the Kustomization.
2. Identify the previous known-good Git commit and OCI digest.
3. Restore the digest in the deployment branch.
4. Commit and push the rollback.
5. Verify the Flux source and applied revisions.
6. Verify Pod rollout, EndpointSlice readiness and HTTPS.

Standard Flux reconciliation may fail or remain unhealthy; it does not
automatically revert Git history.

## Current implementation status

The CI workflow is prepared to promote immutable OCI digests. The deployment
branch worktree contains exactly four Kustomize files. The Flux RBAC, source
and suspended sync manifests are applied and server-dry-run validated.

The remote `deploy/wisecow` branch is now published at:

```text
e083c34d3471a28574b7f84c18cf895fb8cb3f37
```

Flux source Ready is True and the Kustomization is Ready/Healthy with the
same applied revision. The live image and Pod UIDs remained unchanged during
initial adoption.
