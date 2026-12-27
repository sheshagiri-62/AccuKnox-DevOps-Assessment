# Phase 7 — Wisecow continuous integration

**Result — PASS for branch builds and automatic Docker Hub publication from main.**

GitHub Actions built and smoke-tested commit `9a91584` twice. The first run
validated the feature branch. After a fast-forward merge, the main run built
the image again, tested it and pushed it to Docker Hub. A separate registry
inspection confirmed that the new tag resolved and that the existing
`v1.0.1` release kept its original digest.

## Evidence

| GitHub Actions run | Trigger | Job duration | Result |
|---|---|---:|---|
| [52080803809](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52080803809) | Push to `ci/wisecow` | 32 s | Passed. The workflow restricts publication to main. |
| [52081348124](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/actions/runs/52081348124/job/161038597572) | Push to `main` | 37 s | All ten configured steps passed, including Docker Hub publication and registry inspection. |

The feature branch run took 40 seconds overall. The main job spent 15 seconds
building the image, 12 seconds on container smoke tests and 4 seconds pushing
the image. The durations come from the GitHub Actions job summaries.

## Workflow behavior

The [Wisecow CI workflow](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/blob/9a91584/.github/workflows/ci.yaml)
runs on Ubuntu with a 15-minute job timeout and read-only repository contents
permission. It checks out the source without persisting credentials.

1. Validate Bash syntax in the application and test directories.
2. Derive the image tag from the first seven characters of the triggering commit.
3. Build a Linux AMD64 image from `./wisecow` with OCI metadata including the full revision.
4. Inspect the configured user and entrypoint, then run
   [the Docker smoke test](https://github.com/sheshagiri-62/AccuKnox-DevOps-Assessment/blob/9a91584/tests/docker-smoke-test.sh)
   against that image on host port 8101.
5. On a successful push build for `main`, log in using the repository secrets
   `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`, push the tested image, and
   inspect its registry tag. The logout step runs even if a preceding main
   branch step fails.

Pushes to other branches and pull requests targeting `main` run the build and
tests without publishing. The two recorded executions were push events.
A pull request event was not exercised in this validation.

## Registry evidence

Repository — [sheshagiri62/wisecow](https://hub.docker.com/r/sheshagiri62/wisecow/tags)

| Image tag | Registry object | Digest |
|---|---|---|
| `sha-9a91584` | OCI image index | `sha256:54ae1daada276e83c70412df85e995731448471d31de3c09250fa0b546a58485` |
| `sha-9a91584` | Linux AMD64 image manifest | `sha256:7c5a6f08bfe71c2164b953cfa22d5fc5108d0919f686d59d3cf881084b118fb9` |
| `v1.0.1` | Existing release index | `sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9` |

The additional manifest listed as `unknown/unknown` carries the
`attestation-manifest` annotation. The Linux AMD64 entry identifies the
runnable image. The following reference pins the exact index observed for
this CI run.

```text
sheshagiri62/wisecow@sha256:54ae1daada276e83c70412df85e995731448471d31de3c09250fa0b546a58485
```

## Reproduce the checks

Run these read-only commands from the repository in PowerShell.

```powershell
gh run view --job 161036820144
gh run view --job 161038597572
docker buildx imagetools inspect sheshagiri62/wisecow:sha-9a91584
docker buildx imagetools inspect sheshagiri62/wisecow:v1.0.1
```

Compare the top-level digest for each tag against its index entry above.
The CI inspection reports what the registry serves. The workflow has no
separate digest equality assertion.

## Deployment scope

This workflow only publishes the commit-specific tag. It does not update
`latest`, change a versioned release, or run Kubernetes commands. The last
validated Wisecow deployment used the `v1.0.1` index. This phase did not
recheck the live cluster or roll out the new CI image.

The workflow has no path filters. A documentation-only push to `main` also
builds, tests and publishes an image for that commit.
