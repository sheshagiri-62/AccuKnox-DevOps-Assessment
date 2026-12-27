# Wisecow Kubernetes deployment

## Architecture

```mermaid
flowchart LR
    Browser[Browser or curl] -->|127.0.0.1 port forward| PF[kubectl port-forward]
    PF --> Service[Wisecow ClusterIP Service]
    Service --> EP1[Pod 1]
    Service --> EP2[Pod 2]

    subgraph Workers
        W1[wisecow-multi-m02]
        W2[wisecow-multi-m03]
    end

    EP1 --> W1
    EP2 --> W2

    Service -->|Service port 80| AppPort[Container port 4499]
```

The live namespace is `wisecow`. The Deployment uses two replicas and the
`wisecow.io/workload=application` worker selector. Topology spread uses
`kubernetes.io/hostname` with `ScheduleAnyway`.

## Image

Current live digest-pinned image (Deployment revision 3):

```text
sheshagiri62/wisecow@sha256:4105cfb8c563911500d89c0aa821d370de2a3a09fb21551248e51e48153880ae
```

Previous v1.0.1 rollback digest:

```text
sheshagiri62/wisecow@sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9
```

Earlier v1.0.0 digest:

```text
sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

## Deployment resources

- Replicas: 2
- CPU request: 50m
- CPU limit: 250m
- Memory request: 64Mi
- Memory limit: 128Mi
- Container port: 4499
- Service port: 80
- Service type: ClusterIP
- Service IP: `10.109.253.124`

The pod security context runs UID/GID 10001 with the RuntimeDefault seccomp
profile. The container disables privilege escalation, drops all capabilities,
and uses a read-only root filesystem.

The `/app/runtime` volume is a writable emptyDir sized to 16Mi.

## Health probes

- Startup: HTTP `/`, 5-second period, 3-second timeout, 12 failures.
- Readiness: HTTP `/`, 10-second period, 3-second timeout, 2 failures.
- Liveness: HTTP `/`, 31-second period, 4-second timeout, 3 failures.

Native Kubernetes HTTP probes evaluate HTTP status codes. They do not inspect
response body content.

## Rolling update

The Deployment uses:

```text
maxUnavailable: 0
maxSurge: 1
```

The live ReplicaSet is revision 3 and the previous ReplicaSets are scaled to
zero. The Service ClusterIP remained unchanged. Flux on `deploy/wisecow` is
the source of truth for the live Deployment; the main-branch manifest is a
bootstrap/template copy and may not have the latest promoted image digest.

## Access

Start a loopback-only port-forward:

```powershell
kubectl --context=wisecow-multi -n wisecow port-forward service/wisecow 8097:80
```

Open:

```text
http://127.0.0.1:8097
```

Browser tests:

- Open the page.
- Refresh 10–15 times.
- Verify `<pre>` HTML.
- Verify a non-empty cowsay ASCII representation.
- Verify a generated fortune quotation.

## Rollback documentation

Rollback is not implemented automatically. The current previous-release
reference is the v1.0.1 digest above. The older v1.0.0 digest is:

```text
sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```
