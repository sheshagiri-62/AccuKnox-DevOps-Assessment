param(
    [string]$HostName = "wisecow.localhost",
    [string]$HttpsUrl = "https://wisecow.localhost/",
    [int]$TimeoutSeconds = 10
)

$ErrorActionPreference = "Stop"
$failures = 0

function Fail-Test {
    param([string]$Message)
    Write-Error "FAIL: $Message"
    $script:failures++
}

Write-Output "TLS smoke test"
Write-Output "Host: $HostName"

$helmStatus = helm list --kube-context wisecow-multi -n traefik -o json |
    ConvertFrom-Json
$traefikRelease = $helmStatus | Where-Object name -eq "traefik"
if (-not $traefikRelease -or $traefikRelease.status -ne "deployed") {
    Fail-Test "Traefik Helm release is not deployed."
} else {
    Write-Output "PASS: Traefik Helm release is deployed."
}

$traefikPods = kubectl --context=wisecow-multi -n traefik get pods `
    -l app.kubernetes.io/name=traefik `
    -o json | ConvertFrom-Json
$readyTraefikPods = 0
foreach ($item in $traefikPods.items) {
    $readyCondition = $item.status.conditions | Where-Object {
        $_.type -eq "Ready"
    }
    if ($item.status.phase -eq "Running" -and $readyCondition.status -eq "True") {
        $readyTraefikPods++
    }
}
if ($readyTraefikPods -lt 1) {
    Fail-Test "No Traefik Pod is ready."
} else {
    Write-Output "PASS: Traefik Pod is ready."
}

$ingressClass = kubectl --context=wisecow-multi get ingressclass traefik `
    -o json 2>$null
if ($LASTEXITCODE -ne 0 -or -not $ingressClass) {
    Fail-Test "Traefik IngressClass is missing."
} else {
    Write-Output "PASS: Traefik IngressClass exists."
}

$ingress = kubectl --context=wisecow-multi -n wisecow get ingress wisecow `
    -o json 2>$null
if ($LASTEXITCODE -ne 0 -or -not $ingress) {
    Fail-Test "Wisecow Ingress is missing."
} else {
    Write-Output "PASS: Wisecow Ingress exists."
}

$secret = kubectl --context=wisecow-multi -n wisecow get secret wisecow-tls `
    -o json | ConvertFrom-Json
if ($secret.type -ne "kubernetes.io/tls") {
    Fail-Test "wisecow-tls is not a kubernetes.io/tls Secret."
} elseif (-not $secret.data.'tls.crt' -or -not $secret.data.'tls.key') {
    Fail-Test "wisecow-tls does not contain both TLS fields."
} else {
    Write-Output "PASS: wisecow-tls is a TLS Secret."
}

$service = kubectl --context=wisecow-multi -n wisecow get service wisecow `
    -o json | ConvertFrom-Json
if ($service.spec.clusterIP -and $service.spec.ports.port -contains 80) {
    Write-Output "PASS: Wisecow ClusterIP Service has port 80."
} else {
    Fail-Test "Wisecow ClusterIP Service is missing or invalid."
}

$endpoints = kubectl --context=wisecow-multi -n wisecow get endpointslices `
    -l kubernetes.io/service-name=wisecow `
    -o json | ConvertFrom-Json
$readyEndpoints = @($endpoints.items | ForEach-Object {
    $_.endpoints | Where-Object { $_.conditions.ready -eq $true }
}).Count
if ($readyEndpoints -lt 2) {
    Fail-Test "Fewer than two Wisecow EndpointSlice endpoints are ready."
} else {
    Write-Output "PASS: Two Wisecow endpoints are ready."
}

$httpHeaders = curl.exe -sS -I --max-time $TimeoutSeconds `
    "http://$HostName/" 2>&1
$httpHeaderText = $httpHeaders -join "`n"
if ($LASTEXITCODE -ne 0 -or $httpHeaderText -notmatch "308 Permanent Redirect") {
    Fail-Test "HTTP did not redirect to HTTPS with 308."
} elseif ($httpHeaderText -notmatch "Location: https://$HostName/") {
    Fail-Test "HTTP redirect did not point to https://$HostName/"
} else {
    Write-Output "PASS: HTTP redirects to HTTPS."
}

$httpsStatus = curl.exe --ssl-no-revoke -sS -o NUL -w "%{http_code}" `
    --max-time $TimeoutSeconds `
    "$HttpsUrl"
if ($LASTEXITCODE -ne 0 -or $httpsStatus -ne "200") {
    Fail-Test "HTTPS did not return 200."
} else {
    Write-Output "PASS: HTTPS returned 200."
}

$httpsBody = curl.exe --ssl-no-revoke -sS --max-time $TimeoutSeconds `
    "$HttpsUrl"
$httpsBodyText = $httpsBody -join "`n"
if (-not $httpsBodyText.Contains("<pre>") -or -not $httpsBodyText.Contains("</pre>")) {
    Fail-Test "HTTPS response did not contain complete Wisecow HTML."
} elseif (-not $httpsBodyText.Contains("^__^")) {
    Fail-Test "HTTPS response did not contain cowsay ASCII output."
} else {
    Write-Output "PASS: HTTPS response contains Wisecow HTML and cowsay output."
}

$tlsDirectory = Join-Path $env:LOCALAPPDATA "AccuKnox\wisecow-tls"
$rootCA = Join-Path $env:LOCALAPPDATA "mkcert\rootCA.pem"
$serverCertificate = Join-Path $tlsDirectory "wisecow.localhost.pem"

if (-not (Test-Path $serverCertificate) -or -not (Test-Path $rootCA)) {
    Fail-Test "Local server certificate or mkcert root CA is missing."
} else {
    $opensslOutput = cmd.exe /d /c "echo|openssl s_client -connect 127.0.0.1:443 -servername $HostName -CAfile `"$rootCA`" -verify_return_error -verify_hostname $HostName"
    $opensslText = $opensslOutput -join "`n"
    if ($LASTEXITCODE -ne 0 -or
        $opensslText -match "verify error|self[- ]signed certificate|certificate verify failed") {
        Fail-Test "OpenSSL did not verify the certificate chain and hostname."
    } else {
        Write-Output "PASS: OpenSSL verified the certificate and hostname."
    }
}

$sequentialResults = @()
for ($i = 1; $i -le 20; $i++) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $code = curl.exe --ssl-no-revoke -sS -o NUL -w "%{http_code}" `
        --max-time $TimeoutSeconds "$HttpsUrl" 2>$null
    $sw.Stop()
    $sequentialResults += [pscustomobject]@{
        Code = $code
        Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 4)
    }
}
$sequentialSuccess = @($sequentialResults | Where-Object Code -eq "200").Count
Write-Output "SEQUENTIAL total=20 success=$sequentialSuccess failures=$((20 - $sequentialSuccess))"
if ($sequentialSuccess -ne 20) {
    Fail-Test "Sequential HTTPS test did not pass 20/20."
}

$concurrentJobs = @()
for ($i = 1; $i -le 5; $i++) {
    $concurrentJobs += Start-Job -ArgumentList $HttpsUrl, $TimeoutSeconds -ScriptBlock {
        param($url, $timeoutSeconds)
        $code = curl.exe --ssl-no-revoke -sS -o NUL -w "%{http_code}" `
            --max-time $timeoutSeconds $url 2>$null
        [pscustomobject]@{
            Code = $code
            ExitCode = $LASTEXITCODE
        }
    }
}

Wait-Job $concurrentJobs | Out-Null
$concurrentResults = @()
foreach ($job in $concurrentJobs) {
    $concurrentResults += Receive-Job $job
    Remove-Job $job
}
$concurrentSuccess = @($concurrentResults | Where-Object {
    $_.ExitCode -eq 0 -and $_.Code -eq "200"
}).Count
Write-Output "CONCURRENT total=5 success=$concurrentSuccess failures=$((5 - $concurrentSuccess))"
if ($concurrentSuccess -ne 5) {
    Fail-Test "Concurrent HTTPS test did not pass 5/5."
}

$pods = kubectl --context=wisecow-multi -n wisecow get pods `
    -l app=wisecow -o json | ConvertFrom-Json
$podRestarts = @($pods.items | ForEach-Object {
    $_.status.containerStatuses[0].restartCount
})
if (($podRestarts | Measure-Object -Sum).Sum -ne 0) {
    Fail-Test "Wisecow Pods have unexpected restarts."
} else {
    Write-Output "PASS: Wisecow Pods have zero restarts."
}

$traefikLogs = kubectl --context=wisecow-multi -n traefik logs `
    deployment/traefik --tail=200
$traefikErrors = @($traefikLogs | Select-String -Pattern "ERR|FATAL")
if ($traefikErrors.Count -gt 0) {
    Fail-Test "Traefik logs contain error or fatal messages."
} else {
    Write-Output "PASS: Traefik logs contain no ERR or FATAL messages."
}

$deployment = kubectl --context=wisecow-multi -n wisecow get deployment wisecow `
    -o json | ConvertFrom-Json
$deploymentRevision = [int]$deployment.metadata.annotations.'deployment.kubernetes.io/revision'
$replicaSets = kubectl --context=wisecow-multi -n wisecow get replicasets `
    -l app=wisecow -o json | ConvertFrom-Json
$currentReplicaSet = $replicaSets.items | Where-Object {
    $ownedByDeployment = @($_.metadata.ownerReferences | Where-Object {
        $_.uid -eq $deployment.metadata.uid
    }).Count -gt 0
    $replicaSetRevision = [int]$_.metadata.annotations.'deployment.kubernetes.io/revision'
    $ownedByDeployment -and $replicaSetRevision -eq $deploymentRevision
} | Select-Object -First 1

if (-not $currentReplicaSet) {
    Fail-Test "Could not identify the ReplicaSet for Deployment revision $deploymentRevision."
} else {
    $currentHash = $currentReplicaSet.metadata.labels.'pod-template-hash'
    $currentPodNames = @((kubectl --context=wisecow-multi -n wisecow get pods `
        -l "app=wisecow,pod-template-hash=$currentHash" `
        -o json | ConvertFrom-Json).items | ForEach-Object {
        $_.metadata.name
    })
    if ($currentPodNames.Count -eq 0) {
        Fail-Test "No Pods were found for current ReplicaSet $($currentReplicaSet.metadata.name)."
    } else {
        $warningEvents = kubectl --context=wisecow-multi -n wisecow get events `
            --field-selector type=Warning -o json | ConvertFrom-Json
        $currentObjectNames = @($currentPodNames) + @($currentReplicaSet.metadata.name)
        $newWarningEvents = @($warningEvents.items | Where-Object {
            $_.involvedObject.name -in $currentObjectNames
        })
        if ($newWarningEvents.Count -gt 0) {
            $warningSummary = ($newWarningEvents | ForEach-Object {
                "$($_.involvedObject.kind)/$($_.involvedObject.name): $($_.reason)"
            }) -join "; "
            Fail-Test "Warning events are associated with current Deployment revision ${deploymentRevision}: $warningSummary"
        } else {
            Write-Output "PASS: No warning events are associated with current Deployment revision $deploymentRevision."
        }
    }
}

if ($failures -gt 0) {
    Write-Error "TLS smoke test failed with $failures failure(s)."
    exit 1
}

Write-Output "SUMMARY: TLS smoke test passed."
