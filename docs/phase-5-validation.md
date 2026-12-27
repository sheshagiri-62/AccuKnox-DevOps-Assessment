# Phase 5 deployment validation

## Live deployment

Deployment revision:

```text
2
```

Replica state:

- Desired: 2
- Available: 2
- Ready: 2
- Updated: 2
- New ReplicaSet: `wisecow-fb7bbd5cc`
- Previous ReplicaSet: `wisecow-6d96c99`, scaled to zero

Live Pods:

| Pod | Worker | Pod IP | Ready | Restarts |
|---|---|---|---|---:|
| `wisecow-fb7bbd5cc-9pbln` | `wisecow-multi-m03` | `10.244.2.10` | true | 0 |
| `wisecow-fb7bbd5cc-mcnt8` | `wisecow-multi-m02` | `10.244.1.16` | true | 0 |

Live image:

```text
sheshagiri62/wisecow@sha256:6500e2af3fb909eb5878c09f244148eed7dc5f3e636736500f0b83f5746bd9c9
```

## Rolling update observation

The previously observed rolling-update requests were:

| Metric | Result |
|---|---:|
| Attempted requests | 250 |
| Completed requests | 249 |
| Successful requests | 241 |
| Failed requests | 8 |
| Success rate | 96.79% |
| Interrupted/unaccounted | 1 |

The exact cause of every rolling-update failure was not established.
This is not documented as zero downtime.

Post-deployment observation:

| Metric | Result |
|---|---:|
| Total requests | 100 |
| Successful requests | 100 |
| Failed requests | 0 |
| Success rate | 100% |

The post-deployment check found both Pods Ready and zero container restarts.

## Final live HTTP validation

A later final validation sent 100 Service requests through port `8097`:

| Metric | Result |
|---|---:|
| Total | 100 |
| Successful | 100 |
| Failed | 0 |
| Success | 100% |
| Minimum response time | 0.0959 seconds |
| Maximum response time | 0.5502 seconds |
| Average response time | 0.2424 seconds |

Both live Pod IPs remained in the EndpointSlice:

```text
10.244.2.10
10.244.1.16
```

The live ClusterIP remained:

```text
10.109.253.124
```

## HTTP correctness

Live response checks:

- `GET /`: HTTP 200.
- `HEAD /`: HTTP 200, no body, no Content-Length.
- `POST /`: HTTP 405 with `Allow: GET, HEAD`.
- Service DNS response contained `<pre>` and cowsay ASCII output.

## Security and runtime

Both live Pods reported:

- UID/GID: `10001/10001`
- Read-only root filesystem: true
- Privilege escalation: false
- Capabilities dropped: `ALL`
- Runtime directory writable.
- No temporary `body.*` files remained.

The runtime directory mode observed in Kubernetes was `2777`
`root:wisecow`, because the pod fsGroup and emptyDir mount apply
group ownership and setgid. The application scripts were root-owned mode `755`.

## Recent warnings

Recent warnings belonged to the previous `wisecow-6d96c99` Pods:

- Readiness probe EOF.
- Readiness probe connection reset.
- Readiness probe connection refused.
- Liveness probe EOF.

No warning events were associated with the new `wisecow-fb7bbd5cc` Pods
during final live validation.

## Cleanup

Temporary namespace:

```text
wisecow-candidate
```

The namespace contained only the temporary candidate Deployment, Service,
ReplicaSet, two Pods, EndpointSlice, default ServiceAccount, and
`kube-root-ca.crt` ConfigMap.

It was deleted and verified absent. Temporary Docker health-test containers
were removed only when positively identified as assessment test containers.
The existing live Wisecow containers and unrelated Docker resources were
preserved.

## Known limitations

- The rolling-update failure cause was not established for every request.
- The 250-request rolling-update test is not a zero-downtime claim.
- The previous Pod warnings remain in event history.
- The exact browser response capture for v1.0.1 is manual evidence, not an
  automated screenshot.
- 20-concurrent stress testing is limited by the 250m CPU and 128Mi memory
  constraints.

## Screenshots

Actual repository screenshots:

- [Wisecow Kubernetes browser candidate](screenshots/wisecow-kubernetes-browser-v2.png)
- [Rolling update screenshot](screenshots/kubernetes-rolling-update.png)
