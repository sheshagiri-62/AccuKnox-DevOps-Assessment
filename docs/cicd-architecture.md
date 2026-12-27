# CI/CD architecture

## Flow

```mermaid
flowchart LR
    Developer[Developer push to main] --> CI[GitHub Actions CI/CD]
    CI --> Build[Build image]
    Build --> Test[Docker and Bash tests]
    Test --> DockerHub[Docker Hub SHA tag]
    DockerHub --> Digest[OCI index digest]
    Digest --> DeployBranch[deploy/wisecow]
    DeployBranch --> FluxSource[Flux GitRepository]
    FluxSource --> FluxSync[Flux Kustomization]
    FluxSync --> Cluster[Wisecow Kubernetes Deployment]
    Cluster --> Service[ClusterIP Service]
    Service --> Traefik[Traefik HTTPS Ingress]
```

## CI behavior

Pull requests and feature branches cannot deploy.

Trusted `main` pushes:

- Validate Bash scripts.
- Build the linux/amd64 image.
- Run Docker smoke tests.
- Push the SHA-based tag.
- Read the published OCI index digest.
- Update `deploy/wisecow`.

Documentation-only pushes do not promote application images.

## Promotion behavior

The promotion job uses `GITHUB_TOKEN` with `contents: write`.

It:

- Updates only the Wisecow container image line.
- Rejects invalid digests.
- Runs Kustomize validation.
- Avoids empty commits.
- Pushes only `deploy/wisecow`.

The promotion job does not have Kubernetes credentials.

## GitOps behavior

The Flux GitRepository watches `deploy/wisecow`.

The Flux Kustomization:

- Watches `./clusters/wisecow-multi/wisecow`.
- Uses the restricted `wisecow-reconciler` ServiceAccount.
- Has pruning disabled.
- Has forced replacement disabled.
- Starts suspended.

Activation occurs only after the branch is published and reviewed.

## Current implementation state

The CI/CD files and Flux bootstrap manifests are prepared.

The deployment branch is not remote yet. The GitRepository is therefore not
Ready, and the Kustomization remains suspended. No automatic Kubernetes
rollout has occurred from Flux.
