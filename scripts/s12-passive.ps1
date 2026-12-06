[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $ZapJar,
    [Parameter(Mandatory)] [string] $OutputDirectory
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http
$root = Split-Path $PSScriptRoot
$jar = (Resolve-Path -LiteralPath $ZapJar).Path
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
if (Test-Path -LiteralPath $out) { throw 'Choose a new output directory.' }

function New-LoopbackUrl {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    try { "http://127.0.0.1:$($listener.LocalEndpoint.Port)" }
    finally { $listener.Stop() }
}

function New-LocalClient([string] $Proxy) {
    $handler = [Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect = $false
    $handler.UseProxy = [bool]$Proxy
    if ($Proxy) { $handler.Proxy = [Net.WebProxy]::new($Proxy, $false) }
    $client = [Net.Http.HttpClient]::new($handler)
    $client.Timeout = [TimeSpan]::FromSeconds(5)
    $client
}

function Wait-LocalService($Process, [scriptblock] $Probe) {
    $deadline = [DateTime]::UtcNow.AddSeconds(90)
    do {
        if ($Process.HasExited) { throw "Local process exited with code $($Process.ExitCode)." }
        try { return (& $Probe) } catch { Start-Sleep -Milliseconds 500 }
    } while ([DateTime]::UtcNow -lt $deadline)
    throw 'Timed out waiting for the local service.'
}

function Measure-Response($Client, [string] $Path, [int] $Expected, [string] $Token) {
    $request = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Get, "$appUrl$Path")
    if ($Token) { $request.Headers.Authorization = [Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer', $Token) }
    $response = $null
    try {
        $response = $Client.SendAsync($request).GetAwaiter().GetResult()
        $status = [int]$response.StatusCode
        if ($status -ne $Expected) { throw "GET $Path returned $status. Expected $Expected." }
        $nosniff = $null
        if ($response.Headers.Contains('X-Content-Type-Options')) {
            $nosniff = $response.Headers.GetValues('X-Content-Type-Options') -join ', '
        }
        [ordered]@{
            method = 'GET'
            path = $Path
            status = $status
            nosniff = $nosniff
            server = $response.Headers.Server.ToString()
        }
    } finally {
        if ($response) { $response.Dispose() }
        $request.Dispose()
    }
}

function Read-Zap([string] $Path) {
    $separator = if ($Path.Contains('?')) { '&' } else { '?' }
    $direct.GetStringAsync("$zapUrl$Path${separator}apikey=$key").GetAwaiter().GetResult() | ConvertFrom-Json
}

Push-Location $root
$scratch = $null
$app = $null
$direct = $null
try {
    $commit = git rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { throw 'Cannot identify the app commit.' }
    $changes = @(git status --porcelain -- src/TaskSpace.Api global.json)
    if ($changes.Count) { throw 'Commit the API source and SDK configuration before collecting evidence.' }
    $project = 'src/TaskSpace.Api/TaskSpace.Api.csproj'
    dotnet restore $project --locked-mode
    if ($LASTEXITCODE -ne 0) { throw 'Restore failed.' }
    dotnet build $project --no-restore -c Release
    if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }

    $scratch = Join-Path ([IO.Path]::GetTempPath()) "taskspace-s12-$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $scratch, $out | Out-Null
    $distribution = Split-Path $jar
    $install = Join-Path $scratch 'zap'
    $plugins = Join-Path $install 'plugin'
    New-Item -ItemType Directory -Path $plugins -Force | Out-Null
    Copy-Item -LiteralPath $jar -Destination $install
    foreach ($directory in 'lib', 'db', 'lang', 'xml') {
        Copy-Item -LiteralPath (Join-Path $distribution $directory) -Destination $install -Recurse
    }
    $addonHashes = [ordered]@{}
    foreach ($id in 'network', 'database', 'commonlib', 'callhome', 'pscan', 'pscanrules') {
        $matches = @(Get-ChildItem -LiteralPath (Join-Path $distribution 'plugin') -Filter "$id-*.zap")
        if ($matches.Count -ne 1) { throw "Expected one bundled ZAP add-on for $id." }
        $addon = $matches[0]
        Copy-Item -LiteralPath $addon.FullName -Destination $plugins
        $addonHashes[$addon.Name] = (Get-FileHash -LiteralPath $addon.FullName).Hash
    }
    $localJar = Join-Path $install (Split-Path $jar -Leaf)
    $appDir = Join-Path $root 'src/TaskSpace.Api'
    $dll = Join-Path $appDir 'bin/Release/net10.0/TaskSpace.Api.dll'
    $appUrl = New-LoopbackUrl
    $db = Join-Path $scratch 'taskspace.db'
    $app = Start-Process dotnet -ArgumentList @(('"' + $dll + '"'), '--urls', $appUrl,
        '--environment', 'Production', '--ConnectionStrings:TaskSpace', ('"Data Source=' + $db + '"')) `
        -WorkingDirectory $appDir -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $scratch 'app.log') -RedirectStandardError (Join-Path $scratch 'app.err')
    $direct = New-LocalClient
    $manualHealth = Wait-LocalService $app { Measure-Response $direct '/health' 200 }
    $manualDenied = Measure-Response $direct '/api/tasks/1' 401
    $body = [Net.Http.StringContent]::new('{"username":"alice","password":"Study123!"}', [Text.Encoding]::UTF8, 'application/json')
    try {
        $login = $direct.PostAsync("$appUrl/api/auth/login", $body).GetAwaiter().GetResult()
        try {
            [void]$login.EnsureSuccessStatusCode()
            $token = ($login.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json).token
        } finally { $login.Dispose() }
    } finally { $body.Dispose() }
    if (-not $token) { throw 'The demo login did not return a bearer token.' }
    $manualOwnTask = Measure-Response $direct '/api/tasks/1' 200 $token
    $manualForeignTask = Measure-Response $direct '/api/tasks/3' 404 $token

    $toolVersion = $null
    foreach ($mode in 'anonymous', 'authenticated') {
        $zap = $null
        $proxy = $null
        try {
            $zapUrl = New-LoopbackUrl
            $port = ([uri]$zapUrl).Port
            $homeDir = Join-Path $scratch $mode
            New-Item -ItemType Directory -Path $homeDir | Out-Null
            $key = [guid]::NewGuid().ToString('N')
            $zap = Start-Process java -ArgumentList @('-jar', ('"' + $localJar + '"'), '-daemon', '-silent', '-host', '127.0.0.1',
                '-port', $port, '-dir', ('"' + $homeDir + '"'), '-config', "api.key=$key",
                '-installdir', ('"' + $install + '"')) `
                -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $scratch "$mode.log") `
                -RedirectStandardError (Join-Path $scratch "$mode.err")
            $toolVersion = (Wait-LocalService $zap { Read-Zap '/JSON/core/view/version/' }).version
            if ((Read-Zap '/JSON/core/action/setMode/?mode=safe').Result -ne 'OK') {
                throw 'Could not enable ZAP Safe mode.'
            }
            $proxy = New-LocalClient $zapUrl
            $requests = @(
                Measure-Response $proxy '/health' 200
                if ($mode -eq 'anonymous') {
                    Measure-Response $proxy '/api/teams/1/tasks' 401
                    Measure-Response $proxy '/api/tasks/1' 401
                } else {
                    Measure-Response $proxy '/api/teams/1/tasks' 200 $token
                    Measure-Response $proxy '/api/tasks/1' 200 $token
                    Measure-Response $proxy '/api/tasks/3' 404 $token
                }
            )
            $deadline = [DateTime]::UtcNow.AddSeconds(45)
            do {
                $remaining = [int](Read-Zap '/JSON/pscan/view/recordsToScan/').recordsToScan
                if ($remaining -eq 0) { break }
                Start-Sleep -Milliseconds 300
            } while ([DateTime]::UtcNow -lt $deadline)
            if ($remaining) { throw 'ZAP passive queue did not drain.' }
            $base = [uri]::EscapeDataString($appUrl)
            $urls = @((Read-Zap "/JSON/core/view/urls/?baseurl=$base").urls)
            foreach ($request in $requests) {
                if ("$appUrl$($request.path)" -notin $urls) { throw "ZAP did not record $($request.path)." }
            }
            $alerts = @((Read-Zap "/JSON/alert/view/alerts/?baseurl=$base").alerts |
                Select-Object pluginId, name, risk, confidence, url, method, param, cweid)
            [ordered]@{ mode = $mode; requests = $requests; zapUrls = $urls; alerts = $alerts } |
                ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $out "$mode.json") -Encoding utf8
        } catch {
            if ($zap -and $zap.HasExited) {
                Get-Content -LiteralPath (Join-Path $scratch "$mode.err") -Tail 10
            }
            throw
        } finally {
            if ($proxy) { $proxy.Dispose() }
            if ($zap -and -not $zap.HasExited) { taskkill.exe /PID $zap.Id /T /F | Out-Null; $zap.WaitForExit() }
        }
    }
    $hashes = [ordered]@{}
    foreach ($file in 'anonymous.json', 'authenticated.json') {
        $hashes[$file] = (Get-FileHash -LiteralPath (Join-Path $out $file)).Hash
    }
    [ordered]@{
        timestampUtc = [DateTime]::UtcNow.ToString('o')
        commit = $commit
        appBase = $appUrl
        appAssemblySha256 = (Get-FileHash -LiteralPath $dll).Hash
        dotnetSdk = (dotnet --version)
        zapVersion = $toolVersion
        zapAddonsSha256 = $addonHashes
        zapJarSha256 = (Get-FileHash -LiteralPath $jar).Hash
        manual = @($manualHealth, $manualDenied, $manualOwnTask, $manualForeignTask)
        reportsSha256 = $hashes
    } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $out 'run-info.json') -Encoding utf8
} finally {
    if ($direct) { $direct.Dispose() }
    if ($app -and -not $app.HasExited) { Stop-Process -Id $app.Id; $app.WaitForExit() }
    if ($scratch -and (Test-Path -LiteralPath $scratch)) {
        $absoluteScratch = (Resolve-Path -LiteralPath $scratch).Path
        $tempRoot = (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).Path.TrimEnd('\')
        if ((Split-Path $absoluteScratch) -eq $tempRoot -and (Split-Path $absoluteScratch -Leaf) -match '^taskspace-s12-[0-9a-f]{32}$') {
            Remove-Item -LiteralPath $absoluteScratch -Recurse -Force
        }
    }
    Pop-Location
}
