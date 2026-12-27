# Problem Statement 2: Python automation

This repository implements two selected automation objectives using Python
3.9+ and the standard library:

1. **System Health Monitoring** — Linux CPU, memory, filesystem utilization,
   and running process thresholds.
2. **Application Health Checker** — HTTP/HTTPS availability, status
   classification, redirects, timeouts, certificate validation, and repeated
   checks.

## Linux system health

Run from Ubuntu or Ubuntu WSL. CPU is sampled from `/proc/stat` over the
requested interval; memory uses `MemAvailable`; disk use is measured for the
filesystem containing `--path`; running processes are those in Linux state
`R` at the time of the sample.

```bash
python3 scripts/system_health.py --cpu 80 --memory 85 --disk 90 --running 100 --path / --sample 1
```

Each threshold is configurable. A value strictly greater than a threshold
prints `ALERT` and returns exit code 1. Successful measurements return 0;
invalid arguments or unavailable Linux measurements return 2. This is a
point-in-time check, not a metrics collector or historical monitoring system.

## HTTP/HTTPS health check

Windows PowerShell example for the local Wisecow TLS endpoint:

```powershell
$ca = Join-Path (mkcert -CAROOT).Trim() 'rootCA.pem'
py -3 scripts/application_health.py https://wisecow.localhost/ `
  --ca-file "$ca" --resolve wisecow.localhost=127.0.0.1 `
  --expect 200 --checks 5 --interval 1 --timeout 10
```

The CA argument is the public mkcert root CA certificate. It adds that CA to
Python's normal verified trust context; certificate and hostname validation
remain enabled. `--resolve` directs the matching hostname to the tunnel's
loopback address without depending on Windows DNS behavior; the URL hostname
is still used for the HTTP Host header and TLS SNI/name verification. It
bypasses proxies for this checker invocation. Do not copy the mkcert private
key or server key into the repository. Without `--expect`, any 2xx status is accepted. Repeat
`--expect` to allow multiple 2xx statuses. Redirects are followed only within
HTTP/HTTPS, and HTTPS-to-HTTP downgrade redirects are rejected.

Exit codes are 0 when every sample passes, 1 when a sample is down or
unexpected, and 2 for invalid input. Connection errors, timeouts, HTTP error
statuses, and untrusted certificates are reported as DOWN. This checks status
and transport health, not application response content; the separate rollout
monitor validates Wisecow's cowsay/fortune body.

## Regression tests

Run without third-party packages or external network access:

```powershell
py -3 -B tests\test_automation.py -v
```

```bash
python3 -B tests/test_automation.py -v
```

The tests cover CPU/memory calculations, process state parsing, configurable
thresholds, HTTP status classification, expected status values, redirects,
connection failures, timeout handling, invalid inputs, default TLS
verification, loading a configured CA, explicit URL-host/IP resolution,
resolution argument validation, and rejection of HTTPS downgrade redirects.
