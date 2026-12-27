param(
    [switch]$InstallLocalCA
)

$ErrorActionPreference = "Stop"

$tlsDirectory = Join-Path $env:LOCALAPPDATA "AccuKnox\wisecow-tls"
$certificateFile = Join-Path $tlsDirectory "wisecow.localhost.pem"
$keyFile = Join-Path $tlsDirectory "wisecow.localhost-key.pem"

if (-not (Get-Command mkcert -ErrorAction SilentlyContinue)) {
    throw "mkcert is unavailable. Install mkcert before running this script."
}

New-Item -ItemType Directory -Force -Path $tlsDirectory | Out-Null

if ($InstallLocalCA) {
    mkcert -install
}

Push-Location $tlsDirectory
try {
    mkcert `
        -cert-file $certificateFile `
        -key-file $keyFile `
        wisecow.localhost
}
finally {
    Pop-Location
}

Write-Output "Certificate: $certificateFile"
Write-Output "Private key: $keyFile"

kubectl --context=wisecow-multi -n wisecow create secret tls wisecow-tls `
    --cert=$certificateFile `
    --key=$keyFile `
    --dry-run=client `
    -o yaml |
    kubectl --context=wisecow-multi apply -f -
