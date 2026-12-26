# Kubernetes architecture

## Actual topology

```mermaid
flowchart LR
    Windows[Windows host and Docker Desktop] --> Docker[Docker bridge network 192.168.58.0/24]
    Docker --> CP[wisecow-multi control plane]
    Docker --> W1[wisecow-multi-m02 worker]
    Docker --> W2[wisecow-multi-m03 worker]

    CP --> API[kube-apiserver]
    CP --> ETCD[etcd]
    CP --> CM[kube-controller-manager]
    CP --> SCH[kube-scheduler]

    CP --> KubeletCP[kubelet]
    W1 --> Kubelet1[kubelet]
    W2 --> Kubelet2[kubelet]

    KubeletCP --> ContainerdCP[containerd]
    Kubelet1 --> Containerd1[containerd]
    Kubelet2 --> Containerd2[containerd]

    W1 --> Kindnet1[kindnet CNI]
    W2 --> Kindnet2[kindnet CNI]
    CP --> KindnetCP[kindnet CNI]

    W1 --> Pod1[Application pod]
    W2 --> Pod2[Application pod]
    Pod1 -->|Pod CIDR 10.244.1.0/24| Pod2
    Pod1 -->|Service CIDR 10.96.0.0/12| Svc[ClusterIP Service]
    Svc --> Pod2
```

## Docker driver and Kubernetes nodes

Docker Desktop provides the Docker daemon. Minikube creates one Docker
container per Kubernetes node:

- `wisecow-multi`: control plane
- `wisecow-multi-m02`: worker
- `wisecow-multi-m03`: worker

The Docker containers are the node hosts. Inside each node, kubelet uses
containerd as the CRI runtime.

## Control plane

The control plane runs:

- kube-apiserver
- etcd
- kube-controller-manager
- kube-scheduler
- kubelet
- containerd
- kindnet
- kube-proxy
- storage-provisioner
- CoreDNS

The control plane is tainted `node-role.kubernetes.io/control-plane:NoSchedule`.
System pods that require control-plane scheduling retain their required
tolerations.

## Workers

Both workers run:

- kubelet
- containerd
- kindnet
- kube-proxy

Workers have:

```text
node-role.kubernetes.io/worker=worker
wisecow.io/workload=application
```

The dedicated `wisecow.io/workload=application` label is the future
application scheduling selector.

## Pod creation lifecycle

1. A user submits a Deployment to kube-apiserver.
2. The Deployment controller creates or maintains a ReplicaSet.
3. The ReplicaSet creates Pod objects.
4. The scheduler evaluates node labels, taints, resources, affinity and spread.
5. The scheduler binds the Pod to an eligible node.
6. Kubelet on that node receives the Pod spec.
7. Kubelet asks containerd to create the container.
8. The CNI configures Pod networking.
9. Kubelet reports readiness to the API server.

## Networking

Actual network information:

- Docker network: `wisecow-multi`
- Docker subnet: `192.168.58.0/24`
- Control plane: `192.168.58.2`
- Worker 1: `192.168.58.3`
- Worker 2: `192.168.58.4`
- Pod subnet: `10.244.0.0/16`
- Control-plane Pod CIDR: `10.244.0.0/24`
- Worker 1 Pod CIDR: `10.244.1.0/24`
- Worker 2 Pod CIDR: `10.244.2.0/24`
- Service CIDR: `10.96.0.0/12`
- Kubernetes Service: `10.96.0.1`
- CoreDNS Service: `10.96.0.10`
- CNI: kindnet

The temporary client on worker 1 reached a server on worker 2 through:

- Direct Pod IP
- Short Service DNS name
- Full Service FQDN

## DNS and Service routing

CoreDNS resolved:

```text
phase4-server.phase4-validation.svc.cluster.local -> 10.101.197.20
kubernetes.default.svc.cluster.local -> 10.96.0.1
```

The temporary ClusterIP Service used `10.101.197.20` and routed to endpoint
`10.244.2.3`.

## Scheduling

The scheduler uses labels, taints and tolerations:

- Node selector: `wisecow.io/workload=application`
- Conventional worker role: `node-role.kubernetes.io/worker=worker`
- Control-plane taint: `node-role.kubernetes.io/control-plane:NoSchedule`
- Pod anti-affinity: separates client and server across workers
- Topology spread: distributes two scheduler replicas across workers

The control-plane taint is a scheduling constraint. It does not stop existing
control-plane system pods.

## Self-healing

A temporary scheduler pod was deleted. The ReplicaSet created a replacement
with a new UID. The Deployment restored desired replica count and the pod
became Ready in 30.97 seconds.

The responsibilities are:

- Deployment controller: maintains desired Deployment state.
- ReplicaSet controller: maintains desired Pod count.
- Scheduler: assigns replacement Pod to an eligible node.
- Kubelet: starts the container.
- containerd: executes the container.

## Storage

The default StorageClass is:

```text
standard
provisioner: k8s.io/minikube-hostpath
```

No PV or PVC existed. This hostPath provisioner is local to the Minikube
environment and is not shared multi-node storage.

Wisecow requires a writable runtime directory for its named pipe. A future
Wisecow Deployment should use an emptyDir or dedicated writable volume
appropriate to the application lifecycle.
