# Phase 8 — Wisecow GitOps validation

**Initial Flux adoption passed. Automated delivery of a new image remains to be verified.**

## Recorded state

The deployment branch was published and reconciled at the revision below.
The GitRepository initially reported a missing remote branch during setup.
Publishing the branch resolved the error. The original setup instructions
for creating the deployment branch do not need to be repeated.

| Check | Observed result |
|---|---|
| Main branch at review | `7d17b85`, before the CI/CD workflow commit |
| Deployment branch | `deploy/wisecow` |
| Source and applied revision | `deploy/wisecow@sha1:e083c34d3471a28574b7f84c18cf895fb8cb3f37` |
| Flux source and Kustomization | Both Ready, neither suspended |
| Cluster and application | `wisecow-multi`, namespace `wisecow` |
| Deployment | Revision 2, two replicas ready, up to date and available |
| Initial adoption | Existing Pod UIDs preserved, zero restarts reported |
| Local HTTPS check | Redirect 308, HTTPS 200, fortune and cow rendered |

The recorded live image remained pinned to the v1.0.1 index.

```text
sheshagiri62/wisecow@sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9
```

### Permissions and bootstrap

The initial checks reported that the reconciliation ServiceAccount could patch
the named Wisecow Deployment, Service and Ingress. Direct reads of the TLS
Secret, deletion of the Deployment, patching Traefik and reading cluster nodes
were denied. Treat deployment branch writers as trusted because they can
change the workload specification.

The checked-in `kubernetes/flux/03-sync.yaml` deliberately starts suspended
for first-time setup. The live Kustomization was resumed after review.
Reapplying that bootstrap file can pause synchronization. It is not part of
the application promotion.

## Delivery contract

Flux reads `clusters/wisecow-multi/wisecow` **on the deployment branch**.
Any copies on main are initial examples. The automated job checks out the
existing deployment branch and updates only the digest of the container
named `wisecow`. Changes to other deployment settings require a separate
reviewed change on that branch.

Pull requests to main build and test. Successful pushes to main also publish
a SHA-tagged image. Promotion is eligible only when the net change in the
push affects `wisecow/`. A workflow or documentation commit alone should
skip promotion. A newer change to the application supersedes an older build.
A successful Git push records desired state. Flux reports what the cluster
has actually applied.

## Remaining end-to-end evidence

Record the results in Phase 9. An unchanged initial rollout cannot establish
the availability of a future rolling update.

- Link the first run of the revised workflow and record the expected promotion
  skip for a configuration-only change.
- For one reviewed application change, record the main SHA, run ID, tested
  image tag, verified registry digest and resulting deployment commit.
- Match the deployment commit to the Flux source and applied revisions. Check
  the live Deployment image by digest and confirm the new rollout is healthy.
- Record the rollout's old and new ReplicaSets, Pod readiness, restart counts,
  service endpoints and warning events.
- Report at least 100 HTTPS attempts spanning the rollout and a separate
  post-rollout sample. Keep failures and incomplete attempts visible.
- Preserve the previous known-good digest and deployment revision for rollback.
  Reverting an offending GitOps commit is a separate action. A failed readiness
  check alone does not revert Git.
