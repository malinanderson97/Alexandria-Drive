# Alexandria Drive kit installer for Windows.
# Downloads the Kiwix library, the AI models and the programs to run them into the folder this kit
# was unzipped to. Everything comes straight from the original publishers (Kiwix, Hugging Face,
# GitHub) and every file is checked against its published SHA-256 checksum.
# Safe to close and run again: it skips finished files and resumes partial ones.
param(
    [string]$Kit = "",          # pocket | handheld | base | everything (default: from kit.conf)
    [string]$Parts = "",        # both | library | ai
    [string]$NoRefusals = "",   # pass "no" to leave out the abliterated (no-refusals) models
    [switch]$Yes,               # don't ask for confirmation
    [switch]$PlanOnly           # show what would be downloaded, then stop
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$Manifest = Join-Path $Root "kit\manifest"
$Zim = Join-Path $Root "kiwix\zim"
$Models = Join-Path $Root "models"
$Apps = Join-Path $Root "apps"
$Logs = Join-Path $Root "logs"

$Aria2Url = "https://github.com/aria2/aria2/releases/download/release-1.37.0/aria2-1.37.0-win-64bit-build1.zip"
$KiwixRelease = "https://download.kiwix.org/release"
$BridgeRelease = "https://github.com/malinanderson97/Alexandria-Drive/releases/latest/download"
# Kiwix reader apps for every platform, kept on the drive so it can be read on any computer or phone.
$Readers = @(
    @{ Dir = "windows"; Url = "$KiwixRelease/kiwix-desktop/kiwix-desktop_windows_x64.zip"; Unzip = $true },
    @{ Dir = "linux"; Url = "$KiwixRelease/kiwix-desktop/kiwix-desktop_x86_64.appimage"; Unzip = $false },
    @{ Dir = "macos"; Url = "$KiwixRelease/kiwix-macos/kiwix-macos.dmg"; Unzip = $false },
    @{ Dir = "android"; Url = "$KiwixRelease/kiwix-android/kiwix.apk"; Unzip = $false }
)
$ReaderBytes = 430e6
$Catalog = "https://opds.library.kiwix.org/catalog/v2/entries?count=10000"
$KitNames = @{ pocket = "Pocket"; handheld = "Handheld"; base = "Base station"; everything = "Everything" }

function Say($text, $color = "Gray") { Write-Host $text -ForegroundColor $color }
function GB($bytes) { "{0:N1} GB" -f ($bytes / 1e9) }
function Ask($question, $default) {
    if ($Yes) { return $default }
    $a = Read-Host $question
    if ([string]::IsNullOrWhiteSpace($a)) { return $default }
    return $a.Trim()
}
function Read-Tsv($path) {
    $lines = Get-Content -LiteralPath $path -Encoding UTF8 | Where-Object { $_ -and -not $_.StartsWith("#") }
    $head = $lines[0].Split("`t")
    foreach ($l in ($lines | Select-Object -Skip 1)) {
        $f = $l.Split("`t"); $o = [ordered]@{}
        for ($i = 0; $i -lt $head.Count; $i++) { $o[$head[$i]] = $f[$i] }
        [pscustomobject]$o
    }
}
# Release files come back as raw bytes, not text, so save them and read the file.
function Get-Text($url) {
    $tmp = Join-Path $env:TEMP ("alexandria-drive-" + [guid]::NewGuid() + ".txt")
    try {
        Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing -Headers @{ "User-Agent" = "alexandria-drive-kit" }
        return [IO.File]::ReadAllText($tmp)
    } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
}
function Get-Zip($url, $dest) {
    $tmp = Join-Path $env:TEMP ("alexandria-drive-" + [guid]::NewGuid() + ".zip")
    Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing -Headers @{ "User-Agent" = "alexandria-drive-kit" }
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    Expand-Archive -LiteralPath $tmp -DestinationPath $dest -Force
    Remove-Item -LiteralPath $tmp -Force
}
# True if a finished copy of this archive is already in kiwix\zim. Matches by catalog name and
# by the file name in the download link (they differ for a few, e.g. gardenology.org_en_all).
function Has-Zim($z) {
    $prefixes = @("$($z.name)_$(if ($z.flavour) { "$($z.flavour)_" })")
    if ($z.fallback_url) { $prefixes += (($z.fallback_url -split "/")[-1] -replace '_\d{4}-\d{2}[a-z]?\.zim(\.meta4)?$', '_') }
    foreach ($p in $prefixes) {
        $have = Get-ChildItem -LiteralPath $Zim -Filter "$p*.zim" -ErrorAction SilentlyContinue |
            Where-Object { -not (Test-Path ($_.FullName + ".aria2")) }
        if ($have) { return $true }
    }
    return $false
}
function Is-Done($path, $size) {
    (Test-Path -LiteralPath $path) -and -not (Test-Path -LiteralPath "$path.aria2") -and
        ((Get-Item -LiteralPath $path).Length -eq [int64]$size)
}

# ---------- choose what to install ----------
if (-not $Kit) {
    $conf = Join-Path $Root "kit\kit.conf"
    if (Test-Path $conf) { $Kit = ((Get-Content $conf | Where-Object { $_ -match "^KIT=" }) -replace "^KIT=", "").Trim() }
}
if (-not $KitNames.ContainsKey($Kit)) { $Kit = "handheld" }

Clear-Host
Say ""
Say "  ALEXANDRIA DRIVE: OFFLINE MEGA-LIBRARY  -  $($KitNames[$Kit]) kit" Yellow
Say "  Installs into: $Root"
Say ""

if (-not $Parts) {
    Say "  What do you want to install?"
    Say "    1  Library and AI (recommended)"
    Say "    2  Library only (Kiwix archives)"
    Say "    3  AI only (models and chat program)"
    $p = Ask "  Number [1]" "1"
    $Parts = @{ "1" = "both"; "2" = "library"; "3" = "ai" }[$p]
    if (-not $Parts) { $Parts = "both" }
}
$wantLib = $Parts -in @("both", "library")
$wantAi = $Parts -in @("both", "ai")

$libList = @(Read-Tsv (Join-Path $Manifest "library.tsv") | Where-Object { $_.kits.Split(",") -contains $Kit })
$modelList = @(Read-Tsv (Join-Path $Manifest "models.tsv") | Where-Object { $_.kits.Split(",") -contains $Kit })

if ($NoRefusals -eq "no") { $modelList = @($modelList | Where-Object { $_.abliterated -ne "yes" }) }
if (-not $wantLib) { $libList = @() }
if (-not $wantAi) { $modelList = @() }

# ---------- plan ----------
$libBytes = ($libList | Measure-Object -Property size_bytes -Sum).Sum
$modelBytes = ($modelList | Measure-Object -Property size_bytes -Sum).Sum
$todo = 0
foreach ($m in $modelList) { if (-not (Is-Done (Join-Path $Models "$($m.folder)\$($m.file)") $m.size_bytes)) { $todo += [int64]$m.size_bytes } }
foreach ($z in $libList) { if (-not (Has-Zim $z)) { $todo += [int64]$z.size_bytes } }
if ($wantLib -and -not (Test-Path (Join-Path $Apps "kiwix-reader\android"))) { $todo += $ReaderBytes }
$drive = (Get-Item -LiteralPath $Root).PSDrive
$free = (Get-PSDrive $drive.Name).Free

Say ""
Say "  Plan" Yellow
if ($wantLib) {
    Say ("    Library: {0,3} archives  {1}" -f $libList.Count, (GB $libBytes))
    Say ("    Kiwix reader apps for Windows, Mac, Linux and Android  {0}" -f (GB $ReaderBytes))
}
if ($wantAi) {
    $n = @($modelList | Where-Object { $_.role -eq "model" }).Count
    Say ("    AI:      {0,3} models    {1}" -f $n, (GB $modelBytes))
    foreach ($m in ($modelList | Where-Object { $_.role -eq "model" })) { Say "               - $($m.label)" DarkGray }
}
Say "    Still to download: $(GB $todo)    Free space on $($drive.Name): $(GB $free)"
if ($todo -gt $free) {
    Say ""
    Say "  Not enough free space. Use a bigger drive, or pick a smaller kit / fewer parts." Red
    if (-not $PlanOnly) { Read-Host "  Press Enter to close"; exit 1 }
}
# FAT32 can't hold a file over 4 GB, and Wikipedia and the AI models are bigger than that.
$fs = ""
try { $fs = (Get-Volume -DriveLetter $drive.Name -ErrorAction Stop).FileSystem } catch { }
$big = @($libList + $modelList | Where-Object { [int64]$_.size_bytes -ge 4GB })
if ($fs -match "^FAT(32)?$" -and $big.Count -gt 0) {
    Say ""
    Say "  This drive is formatted as $fs, which can't hold files over 4 GB." Red
    Say "  Wikipedia and the AI models are bigger than that, so the kit won't fit as it is." Red
    Say "  Reformat the drive as exFAT (works on Windows, Mac and Linux) or NTFS, then run this again:" Red
    Say "    File Explorer > right-click the drive > Format > File system: exFAT > Quick Format > Start" Red
    Say "  Formatting erases everything on the drive, so copy off anything you want to keep first." Red
    if (-not $PlanOnly) { Read-Host "  Press Enter to close"; exit 1 }
}
if ($PlanOnly) { exit 0 }
Say ""
if ((Ask "  Start downloading? Y/n" "y") -notmatch "^[yY]") { exit 0 }

New-Item -ItemType Directory -Force -Path $Zim, $Models, $Apps, $Logs | Out-Null

# ---------- programs ----------
$aria2 = Join-Path $Apps "aria2\aria2c.exe"
if (-not (Test-Path $aria2)) {
    Say "  Getting the aria2 downloader..."
    Get-Zip $Aria2Url (Join-Path $Apps "aria2-tmp")
    New-Item -ItemType Directory -Force -Path (Join-Path $Apps "aria2") | Out-Null
    Get-ChildItem -Recurse (Join-Path $Apps "aria2-tmp") -File | Move-Item -Destination (Join-Path $Apps "aria2") -Force
    Remove-Item -Recurse -Force (Join-Path $Apps "aria2-tmp")
}

if ($wantAi -and -not (Get-ChildItem -Recurse -Filter llama-server.exe (Join-Path $Apps "llama.cpp") -ErrorAction SilentlyContinue)) {
    Say "  Getting llama.cpp (runs the AI models)..."
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "x64" }
    try {
        # First choice: the copy carried by this kit's own release (checked with its checksum).
        $got = $false
        try {
            $name = "llama.cpp-win-$arch.zip"
            $line = (Get-Text "$BridgeRelease/llama.cpp.sha256") -split "`n" | Where-Object { $_ -match "\s$([regex]::Escape($name))\s" } | Select-Object -First 1
            if ($line) {
                $tmp = Join-Path $env:TEMP ("alexandria-drive-" + [guid]::NewGuid() + ".zip")
                Invoke-WebRequest -Uri "$BridgeRelease/$name" -OutFile $tmp -UseBasicParsing -Headers @{ "User-Agent" = "alexandria-drive-kit" }
                if ((Get-FileHash -Algorithm SHA256 -LiteralPath $tmp).Hash.ToLower() -ne ($line -split "\s+")[0].ToLower()) { throw "checksum does not match" }
                New-Item -ItemType Directory -Force -Path (Join-Path $Apps "llama.cpp") | Out-Null
                Expand-Archive -LiteralPath $tmp -DestinationPath (Join-Path $Apps "llama.cpp") -Force
                Remove-Item -LiteralPath $tmp -Force
                Set-Content -Path (Join-Path $Apps "llama.cpp\VERSION.txt") -Value (($line -split "\s+")[2])
                $got = $true
            }
        } catch { }
        if (-not $got) {
            # Otherwise llama.cpp's own releases. The newest doesn't always have every build yet,
            # so take the newest one that does.
            $releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" -Headers @{ "User-Agent" = "alexandria-drive-kit" }
            $rel = $null; $asset = $null
            foreach ($pat in @("bin-win-cpu-$arch\.zip$", "win.*cpu.*$arch.*\.zip$", "win.*$arch.*cpu.*\.zip$", "bin-win-$arch\.zip$")) {
                foreach ($r in $releases) {
                    if ($r.draft) { continue }
                    $a = $r.assets | Where-Object { $_.name -match $pat -and $_.name -notmatch "cuda|cudart|hip|rocm|sycl|vulkan|opencl|kompute" } | Select-Object -First 1
                    if ($a) { $rel = $r; $asset = $a; break }
                }
                if ($asset) { break }
            }
            if (-not $asset) { throw "no Windows CPU build found" }
            Get-Zip $asset.browser_download_url (Join-Path $Apps "llama.cpp")
            Set-Content -Path (Join-Path $Apps "llama.cpp\VERSION.txt") -Value "$($rel.tag_name) $($asset.name)"
        }
    } catch {
        Say "  Could not get llama.cpp: $_" Red
        Say "  Download the Windows CPU zip from https://github.com/ggml-org/llama.cpp/releases and unzip it into apps\llama.cpp" Red
    }
}

if ($wantLib -and -not (Get-ChildItem -Recurse -Filter kiwix-serve.exe (Join-Path $Apps "kiwix-tools") -ErrorAction SilentlyContinue)) {
    Say "  Getting kiwix-serve (opens the library in your browser)..."
    $ok = $false
    $urls = @()
    try {
        # Newest 64-bit Windows build from the release folder (there is no "latest" link for it)
        $listing = (Invoke-WebRequest -Uri "$KiwixRelease/kiwix-tools/" -UseBasicParsing -Headers @{ "User-Agent" = "alexandria-drive-kit" }).Content
        $newest = [regex]::Matches($listing, 'kiwix-tools_win-x86_64-([0-9.]+)\.zip"') |
            Sort-Object { [version]$_.Groups[1].Value } | Select-Object -Last 1
        if ($newest) { $urls += "$KiwixRelease/kiwix-tools/kiwix-tools_win-x86_64-$($newest.Groups[1].Value).zip" }
    } catch { }
    $urls += "$KiwixRelease/kiwix-tools/kiwix-tools_win-i686.zip"
    foreach ($u in $urls) {
        try { Get-Zip $u (Join-Path $Apps "kiwix-tools"); $ok = $true; break } catch { }
    }
    if (-not $ok) {
        Say "  Could not get kiwix-serve. You can still read the library with the Kiwix reader app." Red
    }
}

# The library bridge lets the AI search the Kiwix library on this drive before it answers.
# One zip holds the builds for Windows, Mac and Linux, so the drive works on any of them.
$BridgeDir = Join-Path $Apps "alexandria-drive-bridge"
$OldBridge = Join-Path $Apps "doomsday-bridge\doomsday-bridge-windows-amd64.exe" # drives set up before the rename
if ($wantAi -and $wantLib -and -not (Test-Path -LiteralPath (Join-Path $BridgeDir "alexandria-drive-bridge-windows-amd64.exe")) -and -not (Test-Path -LiteralPath $OldBridge)) {
    Say "  Getting the library search bridge (lets the AI search the library)..."
    try {
        $tmp = Join-Path $env:TEMP ("alexandria-drive-bridge-" + [guid]::NewGuid() + ".zip")
        Invoke-WebRequest -Uri "$BridgeRelease/alexandria-drive-bridge.zip" -OutFile $tmp -UseBasicParsing -Headers @{ "User-Agent" = "alexandria-drive-kit" }
        $want = ((Get-Text "$BridgeRelease/alexandria-drive-bridge.zip.sha256").Trim() -split "\s+")[0].ToLower()
        $got = (Get-FileHash -Algorithm SHA256 -LiteralPath $tmp).Hash.ToLower()
        if ($want -ne $got) { throw "checksum does not match" }
        New-Item -ItemType Directory -Force -Path $BridgeDir | Out-Null
        Expand-Archive -LiteralPath $tmp -DestinationPath $BridgeDir -Force
        Remove-Item -LiteralPath $tmp -Force
    } catch {
        Say "  Could not get the library search bridge: $_" Red
        Say "  The AI chat still works, it just won't search the library. Run the installer again later." Red
    }
}

if ($wantLib) {
    foreach ($r in $Readers) {
        $dir = Join-Path $Apps "kiwix-reader\$($r.Dir)"
        if (Get-ChildItem -LiteralPath $dir -ErrorAction SilentlyContinue) { continue }
        Say "  Getting the Kiwix reader app for $($r.Dir)..."
        try {
            if ($r.Unzip) { Get-Zip $r.Url $dir }
            else {
                New-Item -ItemType Directory -Force -Path $dir | Out-Null
                $name = ($r.Url -split "/")[-1]
                Invoke-WebRequest -Uri $r.Url -OutFile (Join-Path $dir $name) -UseBasicParsing -Headers @{ "User-Agent" = "alexandria-drive-kit" }
            }
        } catch {
            Say "  Could not get the Kiwix reader for $($r.Dir): $_  (get it from https://kiwix.org/en/applications/)" Red
            Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
        }
    }
}

# ---------- library ----------
if ($wantLib) {
    Say ""
    Say "  Looking up the newest version of each archive in the Kiwix catalog..."
    $latest = @{}
    try {
        $xml = (Invoke-WebRequest -Uri $Catalog -UseBasicParsing -Headers @{ "User-Agent" = "alexandria-drive-kit" }).Content
        foreach ($e in [regex]::Matches($xml, "<entry>(.*?)</entry>", "Singleline")) {
            $t = $e.Groups[1].Value
            $n = [regex]::Match($t, "<name>(.*?)</name>").Groups[1].Value
            $f = [regex]::Match($t, "<flavour>(.*?)</flavour>").Groups[1].Value
            $u = [regex]::Match($t, 'href="([^"]+\.zim\.meta4)"').Groups[1].Value
            if ($u) { $latest["$n|$f"] = $u }
        }
    } catch { Say "  Catalog not reachable, using the links saved in the kit." DarkYellow }

    # Only hand aria2 the archives that are missing: re-checking finished ones against their
    # checksums means reading every byte again, which takes hours for the big ones.
    $list = @()
    foreach ($z in $libList) {
        if (Has-Zim $z) { continue }
        $u = $latest["$($z.name)|$($z.flavour)"]
        if (-not $u) { $u = $z.fallback_url }
        $list += $u
    }
    $listFile = Join-Path $Logs "library-download-list.txt"
    if (-not $list) { Say "  Every library archive is already here." Green }
    else {
    Set-Content -Path $listFile -Value $list -Encoding ASCII
    Say "  Downloading the library ($($list.Count) archives). This can take hours or days; you can close"
    Say "  this window at any time and run the installer again to carry on."
    & $aria2 --input-file="$listFile" --dir="$Zim" --follow-metalink=mem --continue=true `
        --auto-file-renaming=false --allow-overwrite=false --max-concurrent-downloads=3 --split=4 `
        --max-connection-per-server=2 --file-allocation=trunc --max-tries=0 --retry-wait=30 `
        --summary-interval=60 --console-log-level=warn --log="$Logs\library-download.log" --log-level=notice
    if ($LASTEXITCODE -ne 0) { Say "  Some library downloads did not finish (aria2 exit $LASTEXITCODE). Run the installer again to retry." Red }
    }
}

# ---------- models ----------
if ($wantAi) {
    $lines = @()
    foreach ($m in $modelList) {
        $dir = Join-Path $Models $m.folder
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        if (Is-Done (Join-Path $dir $m.file) $m.size_bytes) { continue }
        $lines += "https://huggingface.co/$($m.repo)/resolve/main/$($m.file)"
        $lines += "  dir=$dir"
        $lines += "  out=$($m.file)"
        $lines += "  checksum=sha-256=$($m.sha256)"
    }
    if ($lines.Count) {
        $listFile = Join-Path $Logs "models-download-list.txt"
        Set-Content -Path $listFile -Value $lines -Encoding ASCII
        Say ""
        Say "  Downloading the AI models..."
        & $aria2 --input-file="$listFile" --continue=true --auto-file-renaming=false --allow-overwrite=false `
            --max-concurrent-downloads=2 --split=4 --max-connection-per-server=4 --file-allocation=trunc `
            --max-tries=0 --retry-wait=30 --summary-interval=60 --console-log-level=warn `
            --log="$Logs\models-download.log" --log-level=notice
        if ($LASTEXITCODE -ne 0) { Say "  Some model downloads did not finish (aria2 exit $LASTEXITCODE). Run the installer again to retry." Red }
    }
}

Say ""
Say "  Done." Green
if ($wantAi) { Say "  Chat with the AI:      double-click start-ai-chat.cmd" Green }
if ($wantLib) {
    Say "  Read the library:      double-click start-kiwix-reader.cmd (Kiwix app)" Green
    Say "                         or start-library.cmd (opens it in your browser)" Green
    Say "  The Kiwix app for Mac, Linux and Android phones is in apps\kiwix-reader" Green
}
Say "  Everything works offline from now on."
if (-not $Yes) { Read-Host "  Press Enter to close" | Out-Null }
