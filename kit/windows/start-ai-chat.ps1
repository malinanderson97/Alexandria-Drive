# Starts a local AI chat (fully offline) with llama.cpp and opens it in your web browser.
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$Models = Join-Path $Root "models"

$server = Get-ChildItem -Recurse -Filter llama-server.exe (Join-Path $Root "apps\llama.cpp") -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $server) { Write-Host "  llama.cpp is not installed yet. Run Install-Alexandria-Drive.cmd first." -ForegroundColor Red; Read-Host; exit 1 }

$rows = Get-Content (Join-Path $Root "kit\manifest\models.tsv") -Encoding UTF8 | Where-Object { $_ -and -not $_.StartsWith("#") } | Select-Object -Skip 1
$installed = @()
foreach ($r in $rows) {
    $f = $r.Split("`t")
    if ($f[7] -ne "model") { continue }
    $path = Join-Path $Models "$($f[1])\$($f[9])"
    if ((Test-Path -LiteralPath $path) -and -not (Test-Path -LiteralPath "$path.aria2")) {
        $proj = ($rows | Where-Object { $_.Split("`t")[1] -eq $f[1] -and $_.Split("`t")[7] -eq "mmproj" } | Select-Object -First 1)
        $projPath = if ($proj) { Join-Path $Models "$($f[1])\$($proj.Split("`t")[9])" } else { "" }
        $installed += [pscustomobject]@{ Label = $f[2]; Abl = $f[4]; Ram = [int]$f[5]; Path = $path; Proj = $projPath }
    }
}
if (-not $installed) { Write-Host "  No AI models are installed yet. Run Install-Alexandria-Drive.cmd first." -ForegroundColor Red; Read-Host; exit 1 }

$ram = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
Write-Host ""
Write-Host "  Pick a model (this computer has about $ram GB of RAM):"
for ($i = 0; $i -lt $installed.Count; $i++) {
    $m = $installed[$i]
    $note = if ($m.Ram -gt $ram) { "  [needs ~$($m.Ram) GB RAM]" } else { "" }
    $color = if ($m.Abl -eq "yes") { "Yellow" } else { "Gray" }
    Write-Host ("   {0,2}  {1}{2}" -f ($i + 1), $m.Label, $note) -ForegroundColor $color
}
Write-Host ""
$c = Read-Host "  Number [1]"
if (-not $c) { $c = "1" }
$m = $installed[[int]$c - 1]
if (-not $m) { Write-Host "  Not a valid choice."; Read-Host; exit 1 }

# With the library bridge, the AI searches the Kiwix library on this drive before it answers.
$bridgeArch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
# Newer installs use apps\alexandria-drive-bridge; drives set up before the rename have apps\doomsday-bridge.
$bridge = ""
foreach ($c in @("alexandria-drive-bridge\alexandria-drive-bridge-windows-$bridgeArch.exe", "alexandria-drive-bridge\alexandria-drive-bridge-windows-amd64.exe",
                 "doomsday-bridge\doomsday-bridge-windows-$bridgeArch.exe", "doomsday-bridge\doomsday-bridge-windows-amd64.exe")) {
    $p = Join-Path $Root "apps\$c"
    if (Test-Path -LiteralPath $p) { $bridge = $p; break }
}
if ($bridge) {
    Write-Host ""
    Write-Host "  Loading $($m.Label) and your library. This can take a minute or two from a USB drive."
    Write-Host "  Your browser opens by itself at http://127.0.0.1:8080 when it's ready."
    Write-Host "  Close this window to stop the AI."
    Write-Host ""
    $bArgs = @("--root", $Root, "--model", $m.Path, "--label", $m.Label)
    if ($m.Proj -and (Test-Path -LiteralPath $m.Proj)) { $bArgs += @("--mmproj", $m.Proj) }
    & $bridge @bArgs
    exit $LASTEXITCODE
}

# No bridge yet (run Install-Alexandria-Drive.cmd again to get it): plain chat without library search.
Write-Host ""
Write-Host "  Loading $($m.Label). This can take a minute or two from a USB drive."
Write-Host "  (Library search is not installed. Run Install-Alexandria-Drive.cmd again to add it.)"
Write-Host "  Your browser opens by itself at http://127.0.0.1:8080 when it's ready."
Write-Host "  Close this window to stop the AI."
Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile", "-Command",
    "for(`$i=0;`$i -lt 600;`$i++){try{if((Invoke-WebRequest http://127.0.0.1:8080/health -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200){Start-Process http://127.0.0.1:8080;break}}catch{};Start-Sleep 2}"
$cliArgs = @("-m", $m.Path, "-c", "8192", "--host", "127.0.0.1", "--port", "8080")
if ($m.Proj -and (Test-Path -LiteralPath $m.Proj)) { $cliArgs += @("--mmproj", $m.Proj) }
& $server.FullName @cliArgs
