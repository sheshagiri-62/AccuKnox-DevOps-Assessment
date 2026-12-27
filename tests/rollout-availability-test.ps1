param(
    [string]$Url = "https://wisecow.localhost/",
    [int]$MinimumRequests = 100,
    [int]$IntervalSeconds = 1,
    [int]$RequestTimeoutSeconds = 8,
    [int]$MaximumDurationMinutes = 45,
    [string]$OutputPath,
    [string]$StopFilePath
)

$ErrorActionPreference = "Stop"

if ($MinimumRequests -lt 1 -or $IntervalSeconds -lt 0 -or
    $RequestTimeoutSeconds -lt 1 -or $MaximumDurationMinutes -lt 1) {
    throw "Request count, interval, timeout, and maximum duration must be valid positive values."
}

$runId = Get-Date -Format "yyyyMMdd-HHmmss"
if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $env:TEMP "wisecow-rollout-$runId.csv"
}
if ([string]::IsNullOrWhiteSpace($StopFilePath)) {
    $StopFilePath = Join-Path $env:TEMP "wisecow-rollout-$runId.stop"
}

$outputDirectory = Split-Path -Parent $OutputPath
if (-not [string]::IsNullOrWhiteSpace($outputDirectory)) {
    New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
}

$curlCommand = Get-Command curl.exe -ErrorAction Stop
$curlPath = $curlCommand.Source
$curlOptions = (& $curlPath --help all 2>$null) -join "`n"
if ($curlOptions -notmatch "--ssl-revoke-best-effort") {
    throw "curl.exe lacks --ssl-revoke-best-effort; install a current Windows curl without disabling certificate validation."
}

$responseFile = Join-Path $env:TEMP "wisecow-response-$PID-$runId.tmp"
$curlErrorFile = Join-Path $env:TEMP "wisecow-curl-error-$PID-$runId.tmp"
$records = New-Object System.Collections.Generic.List[object]
$activeAttempt = $null
$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
$maximumSeconds = $MaximumDurationMinutes * 60

function Write-Record {
    param([Parameter(Mandatory = $true)][object]$Record)

    $records.Add($Record)
    if ($records.Count -eq 1) {
        $Record | Export-Csv -LiteralPath $OutputPath -NoTypeInformation -Encoding UTF8
    } else {
        $Record | Export-Csv -LiteralPath $OutputPath -NoTypeInformation -Encoding UTF8 -Append
    }
}

function Get-LatencySummary {
    param([object[]]$Values)

    $sorted = @($Values | Sort-Object)
    if ($sorted.Count -eq 0) {
        return [pscustomobject]@{
            MinimumMilliseconds = $null
            AverageMilliseconds = $null
            MaximumMilliseconds = $null
            P95Milliseconds = $null
        }
    }

    $p95Index = [math]::Max(0, [math]::Ceiling(0.95 * $sorted.Count) - 1)
    return [pscustomobject]@{
        MinimumMilliseconds = [math]::Round($sorted[0], 2)
        AverageMilliseconds = [math]::Round((($sorted | Measure-Object -Average).Average), 2)
        MaximumMilliseconds = [math]::Round($sorted[-1], 2)
        P95Milliseconds = [math]::Round($sorted[$p95Index], 2)
    }
}

Write-Output "Wisecow rollout availability monitor"
Write-Output "URL: $Url"
Write-Output "CSV evidence: $OutputPath"
Write-Output "Stop signal file: $StopFilePath"
Write-Output "Minimum requests: $MinimumRequests; maximum duration: $MaximumDurationMinutes minutes"
Write-Output "TLS certificate validation is enabled; no insecure bypass is used."

try {
    while ($stopwatch.Elapsed.TotalSeconds -lt $maximumSeconds) {
        if ($records.Count -ge $MinimumRequests -and (Test-Path -LiteralPath $StopFilePath)) {
            break
        }

        $activeAttempt = [pscustomobject]@{
            TimestampUtc = [DateTimeOffset]::UtcNow.ToString("o")
            RequestNumber = $records.Count + 1
            Url = $Url
        }
        $requestClock = [System.Diagnostics.Stopwatch]::StartNew()
        $httpStatus = "000"
        $curlElapsedSeconds = $null
        $curlExitCode = $null
        $responseValid = $false
        $result = "Failed"
        $errorText = ""
        $bodyBytes = 0

        try {
            Remove-Item -LiteralPath $responseFile, $curlErrorFile -Force -ErrorAction SilentlyContinue
            $previousErrorPreference = $ErrorActionPreference
            try {
                $ErrorActionPreference = "Continue"
                $curlOutput = & $curlPath `
                    --silent `
                    --show-error `
                    --ssl-revoke-best-effort `
                    --connect-timeout ([math]::Min(5, $RequestTimeoutSeconds)) `
                    --max-time $RequestTimeoutSeconds `
                    --output $responseFile `
                    --write-out "%{http_code}|%{time_total}" `
                    $Url 2> $curlErrorFile
                $curlExitCode = $LASTEXITCODE
            } finally {
                $ErrorActionPreference = $previousErrorPreference
            }
            $writeOut = ($curlOutput -join "").Trim()
            $parts = $writeOut -split "\|", 2
            if ($parts.Count -eq 2) {
                $httpStatus = $parts[0]
                $parsedSeconds = 0.0
                if ([double]::TryParse(
                    $parts[1],
                    [System.Globalization.NumberStyles]::Float,
                    [System.Globalization.CultureInfo]::InvariantCulture,
                    [ref]$parsedSeconds
                )) {
                    $curlElapsedSeconds = $parsedSeconds
                }
            }

            if (Test-Path -LiteralPath $responseFile) {
                $bodyBytes = (Get-Item -LiteralPath $responseFile).Length
                $body = [System.IO.File]::ReadAllText($responseFile)
                $preMatch = [regex]::Match($body, "(?s)<pre>(.*?)</pre>")
                if ($preMatch.Success) {
                    $preContent = $preMatch.Groups[1].Value
                    $hasCow = $preContent -match "\^__\^"
                    $hasFortune = @($preContent -split "`r?`n" | Where-Object {
                        $_ -match '^\|.*\S.*\|$' -or
                        $_ -match '^&lt;.*\S.*&gt;$' -or
                        $_ -match '^/.*\S.*\\$' -or
                        $_ -match '^\\.*\S.*/$'
                    }).Count -gt 0
                    $responseValid = $hasCow -and $hasFortune
                }
            }

            if ($curlExitCode -ne 0) {
                $result = "Failed"
                if (Test-Path -LiteralPath $curlErrorFile) {
                    $curlError = [System.IO.File]::ReadAllText($curlErrorFile)
                    $curlMessage = @($curlError -split "`r?`n" | Where-Object {
                        $_ -match "curl: \("
                    } | Select-Object -First 1)
                    if ($curlMessage.Count -gt 0) {
                        $errorText = $curlMessage[0].Trim() -replace '^.*?(curl: \()', '$1'
                    } else {
                        $errorText = ($curlError -split "`r?`n" |
                            Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                            Select-Object -First 1).Trim()
                    }
                }
            } elseif ($httpStatus -eq "200" -and $responseValid) {
                $result = "Succeeded"
            } else {
                $result = "Failed"
                $errorText = "Expected HTTP 200 with a complete cowsay and fortune response."
            }
        } catch {
            $result = "Incomplete"
            $errorText = $_.Exception.Message
        } finally {
            $requestClock.Stop()
        }

        $latencyMilliseconds = if ($null -ne $curlElapsedSeconds) {
            [math]::Round($curlElapsedSeconds * 1000, 2)
        } else {
            [math]::Round($requestClock.Elapsed.TotalMilliseconds, 2)
        }
        $record = [pscustomobject]@{
            TimestampUtc = $activeAttempt.TimestampUtc
            RequestNumber = $activeAttempt.RequestNumber
            Url = $Url
            HttpStatus = $httpStatus
            LatencyMilliseconds = $latencyMilliseconds
            CurlExitCode = $curlExitCode
            ResponseValid = $responseValid
            Result = $result
            Error = $errorText
            BodyBytes = $bodyBytes
        }
        Write-Record $record
        $activeAttempt = $null

        if (($records.Count % 10) -eq 0) {
            Write-Output ("{0} requests recorded; success={1}, failed={2}, incomplete={3}" -f
                $records.Count,
                @($records | Where-Object Result -eq "Succeeded").Count,
                @($records | Where-Object Result -eq "Failed").Count,
                @($records | Where-Object Result -eq "Incomplete").Count)
        }

        if ($IntervalSeconds -gt 0) {
            Start-Sleep -Seconds $IntervalSeconds
        }
    }
} finally {
    if ($null -ne $activeAttempt) {
        Write-Record ([pscustomobject]@{
            TimestampUtc = $activeAttempt.TimestampUtc
            RequestNumber = $activeAttempt.RequestNumber
            Url = $Url
            HttpStatus = "000"
            LatencyMilliseconds = $null
            CurlExitCode = $null
            ResponseValid = $false
            Result = "Incomplete"
            Error = "Monitoring stopped before this request produced a final result."
            BodyBytes = 0
        })
    }

    $stopwatch.Stop()
    Remove-Item -LiteralPath $responseFile, $curlErrorFile -Force -ErrorAction SilentlyContinue

    $successCount = @($records | Where-Object Result -eq "Succeeded").Count
    $failedCount = @($records | Where-Object Result -eq "Failed").Count
    $incompleteCount = @($records | Where-Object Result -eq "Incomplete").Count
    $latencies = @($records | Where-Object {
        $_.Result -ne "Incomplete" -and $null -ne $_.LatencyMilliseconds
    } | ForEach-Object { [double]$_.LatencyMilliseconds })
    $latencySummary = Get-LatencySummary $latencies
    $successRate = if ($records.Count -gt 0) {
        [math]::Round(100 * $successCount / $records.Count, 2)
    } else {
        0
    }
    $summary = [pscustomobject]@{
        Url = $Url
        StartedAtUtc = if ($records.Count -gt 0) { $records[0].TimestampUtc } else { $null }
        FinishedAtUtc = [DateTimeOffset]::UtcNow.ToString("o")
        DurationSeconds = [math]::Round($stopwatch.Elapsed.TotalSeconds, 2)
        TotalRequests = $records.Count
        SuccessfulRequests = $successCount
        FailedRequests = $failedCount
        IncompleteRequests = $incompleteCount
        SuccessRatePercent = $successRate
        LatencyScope = "All requests with a recorded curl result, including HTTP and transport failures"
        Latency = $latencySummary
        CsvEvidence = $OutputPath
    }
    $summaryPath = [System.IO.Path]::ChangeExtension($OutputPath, ".summary.json")
    $summary | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $summaryPath -Encoding UTF8

    Write-Output ("SUMMARY total={0} succeeded={1} failed={2} incomplete={3} success_rate={4}%" -f
        $records.Count, $successCount, $failedCount, $incompleteCount, $successRate)
    Write-Output ("LATENCY min={0}ms avg={1}ms max={2}ms p95={3}ms" -f
        $latencySummary.MinimumMilliseconds,
        $latencySummary.AverageMilliseconds,
        $latencySummary.MaximumMilliseconds,
        $latencySummary.P95Milliseconds)
    Write-Output "CSV: $OutputPath"
    Write-Output "Summary: $summaryPath"
}
