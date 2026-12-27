# Phase 6 validation report

## Environment

- Kubernetes context: `wisecow-multi`
- Minikube profile: `wisecow-multi`
- Cluster nodes: 1 control plane, 2 workers
- Helm: v4.3.0
- Traefik chart: 43.4.0
- Traefik app: v3.8.3
- mkcert: v1.4.4
- OpenSSL: 3.6.2

## Pre-implementation state

All three Kubernetes nodes were Ready.

There was no existing:

- Traefik Helm release.
- Traefik namespace.
- Ingress resource.
- Traefik IngressClass.

Ports 80 and 443 had no existing listening process.

The live Wisecow Service returned HTTP 200 through an internal DNS test. Both
live Pods were Ready and had zero restarts.

## Helm validation

The pinned chart was linted successfully.

Server-side dry-run validation passed for:

- Traefik ServiceAccount.
- ClusterRole and ClusterRoleBinding.
- Traefik Deployment.
- Traefik LoadBalancer Service.
- Traefik IngressClass.

The chart was installed with:

```text
Release: traefik
Namespace: traefik
Revision: 1
Status: deployed
```

## Traefik resources

Traefik:

- One replica.
- Running on `wisecow-multi-m02`.
- Ready.
- Zero restarts.
- Resource requests 50m CPU/64Mi memory.
- Resource limits 250m CPU/128Mi memory.

LoadBalancer service:

```text
ClusterIP: 10.110.25.236
External IP: 127.0.0.1
Ports: 80 and 443
```

IngressClass:

```text
Name: traefik
Controller: traefik.io/ingress-controller
Default: false
```

## TLS implementation

Certificate:

```text
Subject: mkcert development certificate
Issuer: mkcert development CA
SAN: wisecow.localhost
Not before: 2026-12-27
Not after: 2029-03-27
SHA-256 fingerprint: 78:82:F4:23:4B:4C:88:48:1F:AE:7A:BE:96:F3:93:F6:30:27:10:B9:77:D1:4B:60:1A:91:10:5E:90:95:DB:3B
```

Certificate and private key files remain outside the repository.

Kubernetes Secret:

```text
Name: wisecow-tls
Namespace: wisecow
Type: kubernetes.io/tls
```

Certificate and key hashes matched.

## Ingress validation

Server-side dry-run validation passed.

The Ingress:

- Uses `ingressClassName: traefik`.
- Uses host `wisecow.localhost`.
- Uses path `/` with `PathType: Prefix`.
- Routes to Service `wisecow` on port 80.
- Terminates TLS with Secret `wisecow-tls`.

The Ingress description listed both ready application endpoints:

```text
10.244.2.10
10.244.1.16
```

## Network validation

The Minikube tunnel started successfully:

```text
External IP: 127.0.0.1
```

HTTP:

```text
HTTP/1.1 308 Permanent Redirect
Location: https://wisecow.localhost/
```

HTTPS:

```text
HTTP/1.1 200 OK
```

The HTTPS response contained `<pre>`, a generated quotation, and cowsay ASCII
output.

Windows Schannel initially reported a revocation-check availability error.
The HTTPS test using `--ssl-no-revoke` passed certificate chain and hostname
handling; OpenSSL verified the local certificate chain with SNI
`wisecow.localhost`.

The `--ssl-no-revoke` flag disables Schannel revocation checking. It does not
disable certificate chain or hostname validation. The mkcert certificate is
locally trusted development certificate, not a public production certificate.

## Automated TLS smoke test

The TLS smoke test passed:

- Traefik Helm release deployed.
- Traefik Pod ready.
- Traefik IngressClass exists.
- Wisecow Ingress exists.
- TLS Secret exists.
- ClusterIP Service exists.
- Two endpoints ready.
- HTTP 308 redirect.
- HTTPS 200.
- Complete Wisecow HTML and cowsay output.
- OpenSSL chain and hostname verification.
- 20 sequential HTTPS requests: 20/20.
- 5 concurrent HTTPS requests: 5/5.
- Wisecow Pod restarts: 0.
- No ERR or FATAL Traefik log messages.
- No warning events for updated Wisecow Pods.

## Host resource consumption

At pre-implementation inspection:

- Free physical memory: 1.89 GB.
- Memory utilization: 87.97%.
- CPU load: 44%.
- Docker node memory remained low.

The Traefik Pod requested 50m CPU/64Mi memory and was limited to 250m CPU/
128Mi memory.

## Remaining limitations

- Certificate trust is local-development trust.
- The Minikube tunnel must remain running.
- Windows `.localhost` DNS behavior may vary.
- Manual browser verification remains pending.
- The tunnel is not a production load balancer.
- The tunnel is not publicly exposed.
- The existing application has known sequential listener limitations.
