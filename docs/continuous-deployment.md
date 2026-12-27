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

## Verified delivery

The Phase 9 application change was pushed to main at:

```text
2a13c6591d1265ab42025bef67009f3b2d32ec8c
```

GitHub Actions run [52103064039](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52103064039)
successfully detected the application change, built and smoke-tested the
image, published `sha-2a13c65`, verified its registry digest, and promoted
that digest.

The resulting `deploy/wisecow` commit is:

```text
365d9c0476c0fa48c6ca7c246f407ffaf9d2508f
```

Only the Wisecow Deployment image reference changed in that promotion.
The Flux GitRepository fetched this exact revision, and the Kustomization
applied it with Ready=True and Healthy=True. Kubernetes Deployment revision
3 runs two Ready replicas from the promoted digest. Phase 9 records measured
request results, one transient readiness timeout during rollout, and the
rollback reference.

The initial suspended state and manual activation instructions above describe
the original bootstrap checkpoint. The current Kustomization is active.
