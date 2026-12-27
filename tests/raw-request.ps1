param(
    [Parameter(Mandatory = $true)]
    [int]$Port,

    [Parameter(Mandatory = $true)]
    [ValidateSet(
        'malformed-head',
        'invalid-version',
        'incomplete',
        'oversized-line',
        'oversized-header',
        'oversized-total',
        'header-count'
    )]
    [string]$Mode
)

$request = switch ($Mode) {
    'malformed-head' {
        "HEAD / HTTP/9.9`r`nHost: localhost`r`nConnection: close`r`n`r`n"
    }
    'invalid-version' {
        "GET / HTTP/9.9`r`nHost: localhost`r`nConnection: close`r`n`r`n"
    }
    'incomplete' {
        "GET / HTTP/1.1`r`nHost: localhost`r`n"
    }
    'oversized-line' {
        "GET /" + ('x' * 8193) + " HTTP/1.1`r`nHost: localhost`r`n`r`n"
    }
    'oversized-header' {
        "GET / HTTP/1.1`r`nHost: localhost`r`nX-Test: " +
            ('x' * 8193) + "`r`n`r`n"
    }
    'oversized-total' {
        $value = "GET / HTTP/1.1`r`nHost: localhost`r`n"
        for ($i = 1; $i -le 5; $i++) {
            $value += "X-$i`: " + ('x' * 7000) + "`r`n"
        }
        $value + "`r`n"
    }
    'header-count' {
        $value = "GET / HTTP/1.1`r`nHost: localhost`r`n"
        for ($i = 1; $i -le 101; $i++) {
            $value += "X-$i`: x`r`n"
        }
        $value + "`r`n"
    }
}

$client = New-Object Net.Sockets.TcpClient('127.0.0.1', $Port)
$stream = $client.GetStream()
$stream.ReadTimeout = 8000

$writer = New-Object IO.StreamWriter($stream)
$writer.NewLine = "`r`n"
$writer.Write($request)
$writer.Flush()

$reader = New-Object IO.StreamReader($stream)
$response = $reader.ReadToEnd()

$client.Close()
Write-Output $response
