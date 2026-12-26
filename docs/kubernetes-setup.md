# Kubernetes setup

## Infrastructure decision

Phase 4 creates a dedicated local Minikube profile named `wisecow-multi`.
The profile contains one control plane and two worker nodes. This is a local
learning environment, not a physical high-availability control plane.

The Docker driver is used because Docker Desktop is already available. Each
Kubernetes node is a Docker container running containerd.

## Required tools

Verified tools:

- Minikube v1.39.0
- kubectl v1.37.2
- Docker CLI/Engine 29.10.2
- Docker Desktop 4.103.0
- Docker context `desktop-linux`

The installed Minikube supports:

- `minikube start --nodes`
- `minikube node add --worker`
- `--container-runtime=containerd`
- `--kubernetes-version=v1.37.0`
- `--keep-context`

## Initial two-node creation

The initial profile was created with one control plane and one worker:

```powershell
minikube start -p wisecow-multi `
  --driver=docker `
  --nodes=2 `
  --cpus=2 `
  --memory=2048 `
  --container-runtime=containerd `
  --kubernetes-version=v1.37.0 `
  --keep-context
```

The command completed in 159.42 seconds. The resulting nodes were:

```text
wisecow-multi       control plane
wisecow-multi-m02   worker
```

## Add the second worker

After two-node stability checks:

```powershell
minikube -p wisecow-multi node add --worker
```

The command completed in 43.16 seconds and created:

```text
wisecow-multi-m03   worker
```

## Context management

The active context before cluster creation was `surgegate-demo`. The initial
`--keep-context` start preserved it. The profile restart changed the current
context to `wisecow-multi`, so it was restored with:

```powershell
kubectl config use-context surgegate-demo
```

All Wisecow cluster operations use an explicit context:

```powershell
kubectl --context=wisecow-multi ...
```

All Minikube operations use an explicit profile:

```powershell
minikube -p wisecow-multi ...
```

## Node labels and control-plane isolation

Both workers received:

```text
node-role.kubernetes.io/worker=worker
wisecow.io/workload=application
```

The control plane received:

```text
node-role.kubernetes.io/control-plane:NoSchedule
```

Worker labels are used for future application scheduling. The control-plane
taint prevents ordinary workloads from scheduling there.

## Cluster inspection

```powershell
minikube -p wisecow-multi status
minikube -p wisecow-multi node list
kubectl --context=wisecow-multi get nodes -o wide
kubectl --context=wisecow-multi wait --for=condition=Ready node --all --timeout=300s
kubectl --context=wisecow-multi get nodes --show-labels
kubectl --context=wisecow-multi get pods -A -o wide
```

## Cluster lifecycle

Stop:

```powershell
minikube -p wisecow-multi stop
```

Start the existing profile:

```powershell
minikube start -p wisecow-multi --keep-context
```

The controlled stop took 11.01 seconds. The restart took 123.5 seconds.
All three nodes became Ready and labels and taints were preserved.

The original `wisecow` single-node profile remained stopped and available.

## Resource management

Docker node containers were configured with:

- CPU: 2 CPUs per node
- Memory limit: 2 GiB per node

The Kubernetes node reports showed 12 CPUs and 7971468Ki memory per node.
Those values represent the node container's visible resources, not a direct
reservation of physical host hardware.

The host remained responsive. Three-node stability was observed for five
minutes with free memory around 3.04–3.13 GB and CPU load around 17–34%.

## Troubleshooting

### Node is NotReady after addition

Wait for kubelet and API registration:

```powershell
kubectl --context=wisecow-multi get nodes -o wide
kubectl --context=wisecow-multi describe node <node-name>
minikube -p wisecow-multi logs --node=<node-name>
```

Do not recreate the cluster before identifying the cause.

### Context changed after restart

Restore the original context:

```powershell
kubectl config use-context surgegate-demo
```

Use explicit `--context` for all Wisecow cluster commands.

### Temporary health failure from a diagnostic

A recursive `grep` over `/app` was not used in Kubernetes validation. For
Wisecow, recursive reads can interfere with its named pipe.

## Known limitations

- This is a local Minikube environment.
- It has one control plane and two workers.
- Docker Desktop resource limits are not physical host high availability.
- The original application is not deployed in Phase 4.
- No Ingress, TLS, CI/CD, or permanent Wisecow manifests were added.
