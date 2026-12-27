# Wisecow Ingress and TLS

## Purpose

This document describes the local HTTPS implementation for Wisecow. It adds
Traefik as an Ingress Controller, Kubernetes Ingress routing, and an
mkcert-issued certificate for local development.

The certificate is locally trusted but is not a public production certificate.

## Architecture

```mermaid
flowchart LR
    Browser[Browser or curl] -->|HTTPS 443| Tunnel[Minikube tunnel]
    Browser -->|HTTP 80| Tunnel
    Tunnel --> Traefik[Traefik LoadBalancer]
    Traefik -->|TLS termination| Router[wisecow.localhost router]
    Router -->|HTTP port 80| Service[Wisecow ClusterIP]
    Service --> Pod1[Wisecow Pod m02]
    Service --> Pod2[Wisecow Pod m03]
```

HTTP is redirected to HTTPS. Traefik terminates TLS and forwards plain HTTP to
the existing Wisecow ClusterIP Service on port 80.

## Components

| Component | Value |
|---|---|
| Ingress controller | Traefik v3.8.3 |
| Helm chart | `traefik/traefik` 43.4.0 |
| Helm release | `traefik` |
| Helm namespace | `traefik` |
| IngressClass | `traefik` |
| Default IngressClass | false |
| Host | `wisecow.localhost` |
| TLS Secret | `wisecow/tls/wisecow-tls` |
| Service | `wisecow/wisecow` |
| Application port | TCP 4499 |
| Service port | TCP 80 |

## Traefik installation

Repository:

```text
https://traefik.github.io/charts
```

The chart is pinned in the documented and reproducible process:

```powershell
helm upgrade --install traefik .\traefik-43.4.0.tgz `
  --kube-context wisecow-multi `
  --namespace traefik `
  --values kubernetes/traefik/values.yaml `
  --wait --timeout 5m
```

The Helm values file configures:

- One Deployment replica.
- LoadBalancer Service.
- HTTP port 80.
- HTTPS port 443.
- HTTP-to-HTTPS redirection.
- Kubernetes Ingress provider.
- Dedicated non-default `traefik` IngressClass.
- Worker node scheduling.
- 50m CPU/64Mi memory requests.
- 250m CPU/128Mi memory limits.
- Disabled dashboard exposure.
- No persistence.

## Ingress manifest

The Ingress:

- Uses `networking.k8s.io/v1`.
- Uses `ingressClassName: traefik`.
- Uses host `wisecow.localhost`.
- Matches path `/` with `pathType: Prefix`.
- Routes to Service `wisecow` on port 80.
- Uses TLS Secret `wisecow-tls`.

Traefik performs TLS termination. The upstream Wisecow Service remains
ClusterIP and receives plain HTTP on port 80.

## Local certificate

Certificate output directory:

```text
$env:LOCALAPPDATA\AccuKnox\wisecow-tls
```

Certificate files are outside the Git repository:

```text
wisecow.localhost.pem
wisecow.localhost-key.pem
```

Certificate metadata:

```text
Subject: O=mkcert development certificate
Issuer: mkcert development CA
SAN: DNS:wisecow.localhost
Not before: 2026-12-27
Not after: 2029-03-27
```

The private key and root CA private key are not stored or documented in the
repository.

Generate and install the certificate with:

```powershell
.\scripts\create-wisecow-tls.ps1
```

Only if Windows local CA trust is not installed:

```powershell
.\scripts\create-wisecow-tls.ps1 -InstallLocalCA
```

The script creates an idempotent Kubernetes TLS Secret through a
dry-run/client pipeline. It does not write Secret YAML to disk.

## Windows tunnel

The Traefik Service has:

```text
Type: LoadBalancer
External IP: 127.0.0.1
Ports: 80 and 443
```

Start the scoped tunnel:

```powershell
minikube -p wisecow-multi tunnel --bind-address 127.0.0.1 --cleanup=true
```

Keep the terminal open while testing. Do not close it or run the tunnel against
another Minikube profile.

## Access and verification

HTTP redirect:

```powershell
curl.exe -sS -I --max-time 10 http://wisecow.localhost/
```

Expected status:

```text
HTTP/1.1 308 Permanent Redirect
Location: https://wisecow.localhost/
```

HTTPS:

```powershell
curl.exe --ssl-no-revoke -sS -I --max-time 10 https://wisecow.localhost/
```

Certificate verification:

```powershell
openssl s_client -connect 127.0.0.1:443 `
  -servername wisecow.localhost `
  -CAfile "$env:LOCALAPPDATA\mkcert\rootCA.pem" `
  -verify_return_error `
  -verify_hostname wisecow.localhost
```

Do not use `curl -k` or `--insecure` as proof of TLS validation.

## Manual browser verification

1. Start the scoped tunnel.
2. Open `http://wisecow.localhost`.
3. Confirm automatic redirect to `https://wisecow.localhost`.
4. Open `https://wisecow.localhost`.
5. Inspect the certificate issuer and validity.
6. Confirm no certificate warning.
7. Open five tabs.
8. Refresh approximately 10–15 times.
9. Verify a fortune quotation and cowsay ASCII output.

The infrastructure remains running for manual browser verification.

## Automated validation

Run:

```powershell
.\tests\tls-smoke-test.ps1
```

The test verifies:

- Traefik Helm release and Pod.
- IngressClass and Ingress.
- TLS Secret metadata.
- Wisecow Service and EndpointSlice.
- HTTP redirect.
- HTTPS 200.
- Certificate chain and hostname.
- Wisecow response content.
- 20 sequential HTTPS requests.
- 5 concurrent HTTPS requests.
- Pod restarts and new warning events.
- Traefik error logs.

## Troubleshooting

### Windows Schannel revocation error

The automated script uses `--ssl-no-revoke` after Windows Schannel reports
revocation-check availability errors. It still validates certificate chain and
hostname by HTTPS and OpenSSL. This is a local development certificate and not
a public production PKI.

### Hostname not resolved

`wisecow.localhost` is a special-use localhost name and may resolve differently
by Windows tool. The tunnel test can use the explicit loopback address with
curl `--resolve` or the browser's localhost handling.

### Tunnel not started

Confirm:

```powershell
minikube -p wisecow-multi tunnel --bind-address 127.0.0.1 --cleanup=true
```

Do not close the terminal while testing.

### Certificate warning

Confirm the Windows Root store contains the mkcert development CA. Do not
disable certificate verification.

## Cleanup

Remove only the local Ingress setup after manual approval:

```powershell
kubectl --context=wisecow-multi -n wisecow delete ingress wisecow
kubectl --context=wisecow-multi -n wisecow delete secret wisecow-tls
helm uninstall traefik --kube-context wisecow-multi --namespace traefik
kubectl --context=wisecow-multi delete namespace traefik
```

Do not delete the live Wisecow namespace, Deployment, Service, or Minikube
profile.
