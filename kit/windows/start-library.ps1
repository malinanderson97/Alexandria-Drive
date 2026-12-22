# Opens the Kiwix library in your web browser (fully offline) with kiwix-serve.
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$serve = Get-ChildItem -Recurse -Filter kiwix-serve.exe (Join-Path $Root "apps\kiwix-tools") -ErrorAction SilentlyContinue | Select-Object -First 1
$zims = @(Get-ChildItem -LiteralPath (Join-Path $Root "kiwix\zim") -Filter *.zim -ErrorAction SilentlyContinue |
    Where-Object { -not (Test-Path ($_.FullName + ".aria2")) } | ForEach-Object { $_.FullName })
if (-not $zims) { Write-Host "  No finished library archives yet. Run Install-Alexandria-Drive.cmd first." -ForegroundColor Red; Read-Host; exit 1 }
if (-not $serve) {
    Write-Host "  kiwix-serve is missing. Install Kiwix desktop from https://kiwix.org/en/applications/" -ForegroundColor Red
    Write-Host "  and open the .zim files in $(Join-Path $Root 'kiwix\zim')"
    Read-Host; exit 1
}
Write-Host ""
Write-Host "  Opening $($zims.Count) archives. Your browser opens at http://127.0.0.1:8081"
Write-Host "  Close this window to stop the library."
Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile", "-Command",
    "for(`$i=0;`$i -lt 300;`$i++){try{if((Invoke-WebRequest http://127.0.0.1:8081/ -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200){Start-Process http://127.0.0.1:8081;break}}catch{};Start-Sleep 2}"
& $serve.FullName --address=127.0.0.1 --port=8081 @zims
