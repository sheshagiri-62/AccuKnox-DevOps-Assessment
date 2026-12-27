param(
    [Parameter(Mandatory = $true)]
    [int]$Count,

    [Parameter(Mandatory = $true)]
    [int]$Port,

    [int]$TimeoutSeconds = 5
)

$jobs = @()

for ($i = 1; $i -le $Count; $i++) {
    $jobs += Start-Job -ArgumentList $i, $Port, $TimeoutSeconds -ScriptBlock {
        param($requestNumber, $port, $timeoutSeconds)

        $output = curl.exe -sS -o NUL -w '%{http_code} %{time_total}' `
            --max-time $timeoutSeconds `
            "http://127.0.0.1:$port/" 2>$null

        [pscustomobject]@{
            Request = $requestNumber
            Output = $output
            ExitCode = $LASTEXITCODE
        }
    }
}

Wait-Job $jobs | Out-Null

$results = @()
foreach ($job in $jobs) {
    $results += Receive-Job $job
    Remove-Job $job
}

$success = @($results | Where-Object {
    $_.ExitCode -eq 0 -and $_.Output.StartsWith('200 ')
}).Count
$failures = $Count - $success

foreach ($result in $results) {
    Write-Output "REQUEST=$($result.Request) OUTPUT=$($result.Output) EXIT=$($result.ExitCode)"
}

Write-Output "CONCURRENT count=$Count success=$success failures=$failures"

if ($failures -ne 0) {
    exit 1
}
