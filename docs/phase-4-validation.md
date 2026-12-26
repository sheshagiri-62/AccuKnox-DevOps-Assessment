# Phase 4 validation report

## Environment

Actual environment:

- Windows 11 Home Single Language
- 10 physical CPU cores, 12 logical processors
- 16 GB physical memory
- Docker Desktop 4.103.0
- Docker Engine/CLI 29.10.2
- Docker context: `desktop-linux`
- Docker capacity: 12 CPUs and 7.602 GiB memory
- Minikube v1.39.0
- kubectl v1.37.2
- C drive free space: 33.49 GB at baseline
- Active kubectl context before cluster work: `surgegate-demo`

The original `wisecow` single-node profile was already stopped and preserved.

## Resource comparison

| Stage | Free physical memory | Memory utilization | CPU load | Docker node memory |
|---|---:|---:|---:|---|
| Baseline | 3.51 GB | 77.6% | 70% | No Wisecow multi-node containers |
| Two-node stable | 2.60–2.75 GB | 82.47–83.46% | 25–28% | Control plane 0.73 GiB; worker 0.12 GiB |
| Three-node stable | 3.04–3.13 GB | 80.03–81.45% | 17–34% | Control plane 0.75 GiB; workers 0.12 GiB |
| Final after restart | 2.82 GB | 82.02% | 54% | Three node containers running |

The Docker node containers each had a 2 GiB memory limit and 2 CPU allocation.
The host remained responsive and no sustained memory-pressure condition was
observed.

## Cluster configuration

Profile:

```text
wisecow-multi
```

Nodes:

| Node | Role | IP | CPU | Memory limit |
|---|---|---|---:|---:|
| wisecow-multi | control plane | 192.168.58.2 | 2 | 2 GiB |
| wisecow-multi-m02 | worker | 192.168.58.3 | 2 | 2 GiB |
| wisecow-multi-m03 | worker | 192.168.58.4 | 2 | 2 GiB |

Kubernetes:

- Version: v1.37.0
- Container runtime: containerd 2.3.4
- CNI: kindnet
- Docker driver
- Pod subnet: `10.244.0.0/16`
- Service subnet: `10.96.0.0/12`

The initial two-node creation took 159.42 seconds. The second worker addition
took 43.16 seconds.

## Node resource inventory

| Node | CPU capacity | CPU allocatable | Memory capacity | Memory allocatable | Pod capacity | Pod CIDR |
|---|---:|---:|---:|---:|---:|---|
| wisecow-multi | 12 | 12 | 7971468Ki | 7971468Ki | 110 | 10.244.0.0/24 |
| wisecow-multi-m02 | 12 | 12 | 7971468Ki | 7971468Ki | 110 | 10.244.1.0/24 |
| wisecow-multi-m03 | 12 | 12 | 7971468Ki | 7971468Ki | 110 | 10.244.2.0/24 |

The Kubernetes values show the resources visible inside each node container.
They do not represent a direct physical host reservation.

All nodes reported:

- Ready=True
- MemoryPressure=False
- DiskPressure=False
- PIDPressure=False

## Labels and taints

Workers:

```text
node-role.kubernetes.io/worker=worker
wisecow.io/workload=application
```

Control plane:

```text
node-role.kubernetes.io/control-plane:NoSchedule
```

The control-plane taint did not disrupt required system components.

## System components

Actual system pods:

- kube-apiserver
- etcd
- kube-controller-manager
- kube-scheduler
- kube-proxy on all nodes
- kindnet on all nodes
- CoreDNS
- storage-provisioner

DaemonSets:

- kindnet: desired/current/ready 3/3/3
- kube-proxy: desired/current/ready 3/3/3

`/readyz?verbose` returned `readyz check passed`.

## Temporary workload validation

Temporary namespace:

```text
phase4-validation
```

Two scheduler replicas were placed across both workers:

| Pod | Node |
|---|---|
| phase4-scheduler-...-c52m4 | wisecow-multi-m02 |
| phase4-scheduler-...-qmg26 | wisecow-multi-m03 |

The client was on `m02`; the server was on `m03`.

## Networking and DNS

Actual values:

- Client Pod IP: `10.244.1.2`
- Server Pod IP: `10.244.2.3`
- Service IP: `10.101.197.20`
- CoreDNS: `10.96.0.10`
- Kubernetes Service: `10.96.0.1`

Validated:

- Direct Pod-IP HTTP: `phase4-ok`
- Short Service-name HTTP: `phase4-ok`
- FQDN HTTP: `phase4-ok`
- Service DNS resolved to `10.101.197.20`
- Kubernetes DNS resolved to `10.96.0.1`
- EndpointSlice endpoint was `10.244.2.3`

Node-to-node ping from `m02` to `m03` and from `m03` to `m02` completed with
0% packet loss.

The Windows host did not directly reach control-plane port 22 at
`192.168.58.2`. This confirms that the node IP is not assumed to be directly
reachable from Windows; Minikube's profile-scoped SSH and Docker port mappings
are used for node access.

## Self-healing

One scheduler pod was deleted:

```text
Old UID: b01b284d-49e0-416a-9262-a48f4086ab11
Replacement UID: fe8616b1-9caf-4901-ae91-d003e4a2113c
```

The replacement became Ready in 30.97 seconds. Desired replica count returned
to 2.

## Cordon and uncordon

Worker `wisecow-multi-m02` was cordoned:

- Status: `Ready,SchedulingDisabled`
- Temporary workload was scheduled onto `wisecow-multi-m03`
- Worker was uncordoned
- Worker returned to `Ready`

## Docker Hub image retrieval

Digest-pinned image:

```text
sheshagiri62/wisecow@sha256:991ea6ed6a85bc796c5405bb0294a068ffa6c0acbe858abbee5fa03e0e21b815
```

Both workers successfully pulled or confirmed the image:

- `wisecow-multi-m02`: image ID `e494c8414bcdf`
- `wisecow-multi-m03`: image ID `e494c8414bcdf`

The image was not executed.

## Storage

Default StorageClass:

```text
standard
provisioner: k8s.io/minikube-hostpath
```

No PV or PVC existed. The provisioner is local hostPath storage, not shared
multi-node storage.

## Cluster lifecycle

Controlled stop:

- Duration: 11.01 seconds
- All three nodes stopped

Restart:

- Duration: 123.5 seconds
- All three nodes became Ready
- Labels and control-plane taint were preserved
- Context was restored to `surgegate-demo`
- API readiness passed
- System pods recovered

The restart caused expected container restarts. The system pod restart counts
were 1 or 2, then remained stable.

## Cleanup

The temporary `phase4-validation` namespace was deleted. No temporary
workloads remained. Both workers stayed schedulable and all nodes remained
Ready.

## Test results

| Test ID | Test | Expected | Actual | Status |
|---|---|---|---|---|
| T01 | Docker Desktop connectivity | Running | Docker Engine reachable | PASS |
| T02 | Host resources | Sufficient headroom | Host responsive with 2.6–3.13 GB free | PASS |
| T03 | Initial two-node cluster | One control plane and one worker | Created and Ready | PASS |
| T04 | Add second worker | Three nodes | Worker m03 added | PASS |
| T05 | Three-node stability | Five-minute stable observation | 6 samples, nodes Ready | PASS |
| T06 | Node pressure | No pressure conditions | Memory/Disk/PID false | PASS |
| T07 | Context preservation | Original context preserved | Restored `surgegate-demo` | PASS |
| T08 | Worker labels | Both workers labeled | Labels present | PASS |
| T09 | Control-plane taint | NoSchedule applied | Taint present | PASS |
| T10 | System pods | Required pods healthy | 12 pods running, zero failures | PASS |
| T11 | Worker scheduling | Pods across both workers | m02 and m03 placement verified | PASS |
| T12 | Cross-node HTTP | Client reaches server | `phase4-ok` | PASS |
| T13 | DNS | Service and Kubernetes names resolve | Actual IPs returned | PASS |
| T14 | ClusterIP Service | Endpoint routes traffic | `phase4-ok` | PASS |
| T15 | Self-healing | Replacement pod created | New UID, 30.97 seconds | PASS |
| T16 | Cordon | Worker becomes unschedulable | SchedulingDisabled verified | PASS |
| T17 | Cordon scheduling | Remaining worker receives pod | m03 placement verified | PASS |
| T18 | Uncordon | Worker restored | Ready and schedulable | PASS |
| T19 | Registry pull on m02 | Digest image available | Image ID verified | PASS |
| T20 | Registry pull on m03 | Digest image available | Image ID verified | PASS |
| T21 | Storage inspection | Default storage identified | hostPath StorageClass | PASS |
| T22 | Cleanup | Temporary namespace removed | Namespace absent | PASS |
| T23 | Profile restart | Three nodes recover | All Ready, labels preserved | PASS |
| T24 | Original profile | Preserved and stopped | `wisecow` stopped | PASS |
| T25 | Node-to-node connectivity | Worker nodes communicate | 0% packet loss both directions | PASS |
| T26 | Host-to-node reachability | No unsupported assumption | Direct host TCP/ICMP was not reachable | PASS |

## Issues and resolutions

| Issue | Root cause | Resolution |
|---|---|---|
| Worker m03 initially NotReady | Node registration was still in progress | Bounded wait; node became Ready |
| `kubectl` context changed after restart | Minikube restart behavior selected its context | Restored `surgegate-demo` |
| Automatic unreachable taint appeared on m03 | Node lifecycle controller marked the stopped node | Cleared after node recovery |
| JSONPath condition command failed | PowerShell quoting changed the expression | Used JSON conversion and node descriptions |

No cluster recreation was performed after failures.

## Remaining limitations

- The environment is local Minikube, not physical high availability.
- Kubernetes node capacity values reflect container-visible resources.
- The host had 2.82 GB free memory after the final restart.
- The original application is not deployed.
- No Ingress, TLS, CI/CD, or permanent Kubernetes manifests were added.

## Final status

Phase 4 completed successfully. The dedicated `wisecow-multi` profile contains
exactly one control plane and two workers, all nodes are Ready, system
components are healthy, worker scheduling and isolation are validated,
networking and DNS work, self-healing and cordon behavior passed, and the
published Wisecow image is available on both workers.
