# Opens the Kiwix reader app (fully offline). Use File > Open file in the app and pick a .zim file in kiwix\zim.
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$app = Get-ChildItem -Recurse -Filter kiwix-desktop.exe (Join-Path $Root "apps\kiwix-reader\windows") -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $app) {
    Write-Host "  The Kiwix reader is not installed yet. Run Install-Alexandria-Drive.cmd first," -ForegroundColor Red
    Write-Host "  or use start-library.cmd to read the library in your browser."
    Read-Host; exit 1
}
$zimDir = Join-Path $Root "kiwix\zim"
Write-Host ""
Write-Host "  Opening the Kiwix reader. To open a book: File > Open file, then go to"
Write-Host "  $zimDir"
Write-Host "  (Tip: in Settings you can set that folder as the library folder so every book shows up.)"
$wiki = Get-ChildItem -LiteralPath $zimDir -Filter "wikipedia_en_all_*.zim" -ErrorAction SilentlyContinue |
    Where-Object { -not (Test-Path ($_.FullName + ".aria2")) } | Select-Object -First 1
if ($wiki) { Start-Process -FilePath $app.FullName -ArgumentList "`"$($wiki.FullName)`"" }
else { Start-Process -FilePath $app.FullName }
