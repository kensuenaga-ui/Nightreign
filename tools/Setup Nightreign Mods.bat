<# : Nightreign mod setup - Seamless Co-op + More Map Variations
@echo off
setlocal
set "NR_ROOT=%~dp0"
set "NR_SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex (Get-Content -LiteralPath $env:NR_SELF -Raw)"
echo.
pause
exit /b
#>

# ---------------------------------------------------------------------------
# What this does (nothing outside this list is touched):
#   1. Checks the game is closed and this folder is a sensible place
#   2. Finds the More Map Variations and Seamless Co-op zips. If both plain MMV and the
#      Weapons Mod Merge build are here, it always uses the Weapons build, like the whole group
#   3. Backs up your Nightreign save into "Save Backups" in this folder
#   4. Extracts More Map Variations into "MMV" in this folder
#   5. Puts Seamless Co-op inside MMV's mod folder, plus Chance Setter if its zip is here
#      (its settings live in ChanceSetter.ini next to this file, so they survive re-runs)
#      and Armament Scaling and Information if its zip is here (style in ArmamentStyle.txt)
#      and Ken's Triple or Nothing zip if it is here, with any add-ons inside it
#   6. Writes the shared launch file MMV_Seamless.me3
#   7. Copies your normal save to the Seamless save, only if you don't have one
#   8. Puts a "Nightreign (Modded)" shortcut on your desktop. It starts a small launcher that
#      first fetches the group's Chance Setter odds from Ken's GitHub (skipped if
#      KeepMyOdds.txt is next to this file), then starts the game
# Running it again with newer zips updates everything in place.
# ---------------------------------------------------------------------------

$ErrorActionPreference = 'Stop'
$IsWin = $env:OS -eq 'Windows_NT'
$SetupVersion = '2027-01-02.4'
try { $Host.UI.RawUI.WindowTitle = 'Nightreign Mod Setup' } catch {}

function Say($msg, $color = 'Gray') { Write-Host $msg -ForegroundColor $color }
function Step($n, $msg) { Write-Host ''; Write-Host "[$n/8] $msg" -ForegroundColor Cyan }
function Ask($msg) {
    Write-Host ''
    $a = Read-Host "$msg (y/N)"
    return ($a -match '^\s*y')
}
# Same, but Enter means yes. Only for harmless conveniences.
function AskYes($msg) {
    Write-Host ''
    $a = Read-Host "$msg (Y/n)"
    return -not ($a -match '^\s*n')
}
function Get-BrowserDownloadFolders {
    $out = @()
    if (-not $env:LOCALAPPDATA) { return $out }
    foreach ($pref in @('Google\Chrome\User Data\Default\Preferences', 'Microsoft\Edge\User Data\Default\Preferences', 'BraveSoftware\Brave-Browser\User Data\Default\Preferences')) {
        try {
            $f = Join-Path $env:LOCALAPPDATA $pref
            if (Test-Path -LiteralPath $f) {
                $d = (Get-Content -LiteralPath $f -Raw | ConvertFrom-Json).download.default_directory
                if ($d -and (Test-Path -LiteralPath $d)) { $out += $d }
            }
        } catch {}
    }
    return $out
}
function Get-DownloadsFolder {
    try { $p = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path; if ($p -and (Test-Path -LiteralPath $p)) { return $p } } catch {}
    if ($env:NR_DOWNLOADS) { return $env:NR_DOWNLOADS }
    $p = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads'
    if (Test-Path -LiteralPath $p) { return $p }
    return $null
}
$zipKinds = @(
    @{ Name = 'More Map Variations'; Pattern = 'map.?variation'; Url = 'https://www.nexusmods.com/eldenringnightreign/mods/578?tab=files' },
    @{ Name = 'Seamless Co-op'; Pattern = 'seamless'; Url = 'https://www.nexusmods.com/eldenringnightreign/mods/3?tab=files' },
    @{ Name = 'Chance Setter'; Pattern = 'chance.?setter'; Url = 'https://www.nexusmods.com/eldenringnightreign/mods/735?tab=files' },
    @{ Name = 'Armament Scaling'; Pattern = '(^|\s)947\s|armament.?scaling'; Url = 'https://www.nexusmods.com/eldenringnightreign/mods/947?tab=files' },
    @{ Name = 'Some PoI Variations'; Pattern = 'poi.?variations.*(mmv|weapon)'; Url = 'https://www.nexusmods.com/eldenringnightreign/mods/809?tab=files' }
)

$root = ($env:NR_ROOT).TrimEnd('\', '/')
$launchedFrom = $root
function Test-ModsHome($dir) {
    $z = @(Get-ChildItem -LiteralPath $dir -File -Filter '*.zip' -ErrorAction SilentlyContinue | ForEach-Object Name)
    return [bool](($z -match 'map.?variation') -and ($z -match 'seamless'))
}

# Opened from the wrong place, e.g. straight from the browser's Downloads (which may also
# hold some mod zips)? Find the real mods folder through the desktop shortcut, put this
# Setup there and carry on there.
if (-not (Test-ModsHome $root)) {
    try {
        $lnkTarget = $env:NR_TEST_LNK_TARGET
        if (-not $lnkTarget -and $IsWin) {
            $lnkPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Nightreign (Modded).lnk'
            if (Test-Path -LiteralPath $lnkPath) { $lnkTarget = (New-Object -ComObject WScript.Shell).CreateShortcut($lnkPath).TargetPath }
        }
        if ($lnkTarget) {
            $modsHome = Split-Path -Parent (Split-Path -Parent $lnkTarget)
            if ($modsHome -and ($modsHome -ne $root) -and (Test-Path -LiteralPath $modsHome) -and (Test-ModsHome $modsHome)) {
                Copy-Item -LiteralPath $env:NR_SELF -Destination (Join-Path $modsHome 'Setup Nightreign Mods.bat') -Force
                Write-Host ''
                Write-Host "  Found your mods folder: $modsHome" -ForegroundColor Cyan
                Write-Host '  Put this new Setup there (replacing the old one) and carrying on there.' -ForegroundColor Cyan
                $root = $modsHome
            }
        }
    } catch { Write-Host "  (Couldn't check the desktop shortcut: $($_.Exception.Message))" -ForegroundColor DarkGray }
}
$stage = Join-Path $root 'MMV_installing'
$scStage = Join-Path $root '_seamless_tmp'
$csStage = Join-Path $root '_chancesetter_tmp'
$csIni = Join-Path $root 'ChanceSetter.ini'
$asStage = Join-Path $root '_armament_tmp'
$pvStage = Join-Path $root '_poi_tmp'
$rrStage = Join-Path $root '_triple_tmp'
$keepOdds = Join-Path $root 'KeepMyOdds.txt'
$launcherName = 'Launch Nightreign (Modded).bat'

# Where the group's Chance Setter odds live. Only this one settings file is ever fetched.
# The group's files live in Ken's (private) GitHub repo. group-access.txt in the mods folder
# holds a read-only key for just that repo. Never printed or logged.
function Get-GroupKey {
    try {
        $f = Join-Path $root 'group-access.txt'
        if (-not (Test-Path -LiteralPath $f)) { return $null }
        $k = (Get-Content -LiteralPath $f | Where-Object { $_ -and -not $_.Trim().StartsWith('#') } | Select-Object -First 1)
        if ($k) { $k = $k.Trim() }
        if ($k -match '^(github_pat_|ghp_)[A-Za-z0-9_]+$') { return $k }
    } catch {}
    return $null
}
$script:groupKeyProblem = $false
function Get-GroupFile([string]$repoPath, [string]$overrideUri) {
    $key = Get-GroupKey
    $h = @{ Accept = 'application/vnd.github.raw'; 'User-Agent' = 'NightreignModSetup' }
    if ($key) { $h['Authorization'] = "Bearer $key"; $h['X-GitHub-Api-Version'] = '2022-11-28' }
    $enc = [uri]::EscapeDataString($repoPath).Replace('%2F', '/')
    $sources = @(
        @{ Uri = "https://api.github.com/repos/kensuenaga-ui/Nightreign/contents/$($enc)?ref=main"; Headers = $h },
        @{ Uri = "https://raw.githubusercontent.com/kensuenaga-ui/Nightreign/main/$enc"; Headers = $(if ($key) { @{ Authorization = "token $key" } } else { @{} }) }
    )
    if ($overrideUri) { $sources = @(@{ Uri = $overrideUri; Headers = $h }) }
    foreach ($src in $sources) {
        try {
            $r = Invoke-WebRequest -Uri $src.Uri -Headers $src.Headers -UseBasicParsing -TimeoutSec 5
            $t = $r.Content
            if ($t -is [byte[]]) { $t = [System.Text.Encoding]::UTF8.GetString($t) }
            return $t
        } catch {
            try { $code = [int]$_.Exception.Response.StatusCode } catch { $code = 0 }
            if ($key -and ($code -eq 401 -or $code -eq 403)) { $script:groupKeyProblem = $true }
        }
    }
    return $null
}
function Get-LatestSetup {
    $t = Get-GroupFile 'tools/Setup Nightreign Mods.bat' $env:NR_SETUP_URL
    if (-not $t) { return $null }
    $m = [regex]::Match($t, "(?m)^\`$SetupVersion = '([0-9][0-9.\-]+)'")
    if ($m.Success -and $t -match 'NIGHTREIGN MOD SETUP' -and $t.StartsWith('<# :')) {
        $t = $t -replace "(?<!`r)`n", "`r`n"
        return @{ Text = $t; Version = $m.Groups[1].Value }
    }
    return $null
}
function Get-GroupOdds {
    $t = Get-GroupFile 'tools/ChanceSetter.ini' $env:NR_ODDS_URL
    if ($t -and $t -match '(?m)^\s*configVersion\s*=' -and $t -match '\[nightlordChances\]') { return $t }
    return $null
}
function Get-GroupGuide {
    $t = Get-GroupFile 'nightreign_mod_setup.html' $env:NR_GUIDE_URL
    if ($t -and $t -match '(?i)<html' -and $t -match 'Nightreign') { return $t }
    return $null
}
$asStyleFile = Join-Path $root 'ArmamentStyle.txt'
$asStyles = @('letters_numbers_long', 'letters_numbers_short', 'letters_long', 'letters_short', 'numbers_long', 'numbers_short')
$final = Join-Path $root 'MMV'
$launchName = 'MMV_Seamless.me3'
$plainName = 'Without our add-ons.me3'
$icoDir = Join-Path $root 'Icons'
$rrPattern = 'triple.?or.?nothing|relic.?reroll'

function Cleanup {
    foreach ($p in @($stage, $scStage, $csStage, $asStage, $pvStage, $rrStage)) {
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
# Put the finished install in place. The old one is only removed once the new one is there,
# so if something still uses the folder (a half-closed game, for example) nothing is lost.
function Swap-Install($new, $final) {
    $old = "$final`_old"
    if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $old) { $old = "$final`_old_" + (Get-Date -Format 'yyyyMMdd_HHmmss') }
    if (-not (Test-Path -LiteralPath $final)) { Move-Item -LiteralPath $new -Destination $final; return }
    $renamed = $false
    try { Move-Item -LiteralPath $final -Destination $old -ErrorAction Stop; $renamed = $true } catch {}
    if ($renamed) {
        try { Move-Item -LiteralPath $new -Destination $final -ErrorAction Stop }
        catch { $why = $_.Exception.Message; Move-Item -LiteralPath $old -Destination $final; throw $why }
        Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
        return
    }
    # The folder itself is held, often only by a leftover program that was started in it.
    # If none of its files are in use, swap what is inside instead.
    foreach ($f in Get-ChildItem -LiteralPath $final -Recurse -File -Force) {
        try { $h = [System.IO.File]::Open($f.FullName, 'Open', 'Read', 'None'); $h.Close() }
        catch { throw "Something is still using the mods ($($f.Name)). Close the game, or restart the PC, then run Setup again." }
    }
    New-Item -ItemType Directory -Path $old | Out-Null
    $done = @()
    try {
        foreach ($i in Get-ChildItem -LiteralPath $final -Force) { Move-Item -LiteralPath $i.FullName -Destination $old -ErrorAction Stop; $done += $i.Name }
        foreach ($i in Get-ChildItem -LiteralPath $new -Force) { Move-Item -LiteralPath $i.FullName -Destination $final -ErrorAction Stop }
    } catch {
        $why = $_.Exception.Message
        foreach ($i in Get-ChildItem -LiteralPath $final -Force) { if ($done -contains $i.Name) { Remove-Item -LiteralPath $i.FullName -Recurse -Force -ErrorAction SilentlyContinue } }
        foreach ($n in $done) { Move-Item -LiteralPath (Join-Path $old $n) -Destination $final -Force }
        if (-not @(Get-ChildItem -LiteralPath $old -Force).Count) { Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue }
        throw "$why Close the game, or restart the PC, then run Setup again."
    }
    Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
}
function Fail($msg) {
    Cleanup
    Write-Host ''
    Write-Host "STOPPED: $msg" -ForegroundColor Red
    Write-Host 'Your game, your saves and any existing MMV folder were left as they were.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '  NIGHTREIGN MOD SETUP  -  Seamless Co-op + More Map Variations' -ForegroundColor Green
Write-Host "  Setup version $SetupVersion" -ForegroundColor DarkGray
Write-Host "  Folder: $root" -ForegroundColor DarkGray

# Keep everyone on the latest Setup: if Ken's GitHub has a newer one, offer to switch to it and run that instead
if (-not $env:NR_NO_UPDATE) {
    $latest = Get-LatestSetup
    if ($latest -and [string]::CompareOrdinal($latest.Version, $SetupVersion) -gt 0) {
        Say "A newer Setup ($($latest.Version)) is on Ken's GitHub." Yellow
        if (AskYes 'Update Setup and carry on with the new one?') {
            $newSelf = Join-Path $root 'Setup Nightreign Mods.bat'
            [System.IO.File]::WriteAllText($newSelf, $latest.Text)
            $env:NR_SELF = $newSelf
            $env:NR_ROOT = $root + [System.IO.Path]::DirectorySeparatorChar
            $env:NR_NO_UPDATE = '1'
            Say 'Updated. Starting the new Setup...' Green
            Invoke-Expression ([System.IO.File]::ReadAllText($newSelf))
            exit
        }
    }
}

try {
    # ---- 1. Sanity checks -------------------------------------------------
    Step 1 'Checking things are ready'

    if (Get-Process -Name 'nightreign' -ErrorAction SilentlyContinue) {
        Fail 'Nightreign is running. Quit the game completely, then run this again.'
    }
    if ($root -match 'steamapps[\\/]common') {
        Fail 'This folder is inside the Steam game folder. Move it somewhere else, e.g. E:\games\nightreign-mods.'
    }
    if ($root -match 'OneDrive') {
        Say 'Warning: this folder is inside OneDrive. Syncing can corrupt mod files mid-game.' Yellow
        Say 'Better: move this folder to something like E:\games\nightreign-mods.' Yellow
        if (-not (Ask 'Continue here anyway?')) { Fail 'Cancelled. Move the folder out of OneDrive and run this again.' }
    }
    if ($IsWin) {
        $me3Ok = $false
        try { $me3Ok = Test-Path 'Registry::HKEY_CLASSES_ROOT\.me3' } catch {}
        if (-not $me3Ok) {
            Say 'ModEngine 3 does not look installed (Windows does not know what a .me3 file is).' Yellow
            Say 'Get it from github.com/garyttierney/me3/releases  ->  me3_installer.exe' Yellow
            if (-not (Ask 'Continue anyway? Only say Y if you are sure me3 is installed')) { Fail 'Install ModEngine 3, then run this again.' }
        }
    }
    Say 'OK' Green

    # ---- 2. Find the downloads ---------------------------------------------
    Step 2 'Looking for the two mod downloads in this folder'

    # Zips saved to Downloads (or wherever this Setup was opened from): offer to move them here
    foreach ($dl in @($launchedFrom, (Get-DownloadsFolder)) + @(Get-BrowserDownloadFolders) | Where-Object { $_ } | ForEach-Object { (Resolve-Path -LiteralPath $_).Path.TrimEnd('\', '/') } | Select-Object -Unique) {
        if ($dl -eq $root) { continue }
        # The group key from Ken (group-access.txt, maybe saved as "group-access (1).txt"): newest one wins
        $keyIn = Get-ChildItem -LiteralPath $dl -File -Filter 'group-access*.txt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($keyIn) {
            $keyHere = Join-Path $root 'group-access.txt'
            if (-not (Test-Path -LiteralPath $keyHere) -or (Get-Item -LiteralPath $keyHere).LastWriteTime -lt $keyIn.LastWriteTime) {
                Move-Item -LiteralPath $keyIn.FullName -Destination $keyHere -Force
                Say 'Moved in the group key from Ken (group-access.txt).' Green
            }
        }
        $strays = @(Get-ChildItem -LiteralPath $dl -File -Filter '*.zip' -ErrorAction SilentlyContinue | Where-Object {
            # Only kinds this folder doesn't have yet, so a second copy of MMV never comes over
            $n = $_.Name; $kind = $zipKinds | Where-Object { $n -match $_.Pattern } | Select-Object -First 1
            # (Triple or Nothing is our own file, so a newer version of it from Ken does come over)
            ($kind -and -not @(Get-ChildItem -LiteralPath $root -File -Filter '*.zip' | Where-Object { $_.Name -match $kind.Pattern }).Count) -or
                ($n -match $rrPattern -and -not (Test-Path -LiteralPath (Join-Path $root $n)))
        })
        if ($strays.Count) {
            Say "Found mod downloads in $($dl):" Yellow
            $strays | ForEach-Object { Say "  $($_.Name)" Yellow }
            if (AskYes 'Move them into this folder?') {
                foreach ($z in $strays) { Move-Item -LiteralPath $z.FullName -Destination $root; Say "Moved: $($z.Name)" Green }
            }
        }
    }

    $all = Get-ChildItem -LiteralPath $root -File
    $mmvAll = @($all | Where-Object { $_.Extension -eq '.zip' -and $_.Name -match 'map.?variation' })
    $mmvPlain = $mmvAll | Where-Object { $_.Name -notmatch 'weapon' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    $mmvMerge = $mmvAll | Where-Object { $_.Name -match 'weapon' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1

    # Which build is installed right now? (installs made before this marker existed were plain MMV)
    $marker = Join-Path $final 'installed_build.txt'
    $current = 'none'
    if (Test-Path -LiteralPath $marker) { $current = (Get-Content -LiteralPath $marker -Raw).Trim() }
    elseif (Test-Path -LiteralPath (Join-Path $final $launchName)) { $current = 'plain' }

    # The group plays MMV + Weapons, so that zip always wins, whatever is installed now. No question to get wrong.
    $mmvZip = if ($mmvMerge) { $mmvMerge } else { $mmvPlain }
    if ($mmvPlain -and -not $mmvMerge) {
        Say 'This is plain MMV. The group plays the "More Map Variations and Weapons Mod Merge" file (about 4 GB).' Yellow
        Say 'With plain MMV you would see different enemies and items than the others.' Yellow
        if (AskYes 'Open its download page and stop here?') {
            try { Start-Process $zipKinds[0].Url } catch {}
            Fail 'Under Optional files, get "More Map Variations and Weapons Mod Merge" (2.1.8.3), save it to Downloads, then run Setup again.'
        }
    }
    $scZip = $all | Where-Object { $_.Extension -eq '.zip' -and $_.Name -match 'seamless' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    # Optional add-on: Chance Setter for Deep of Night. Its zip being here turns it on.
    $csZip = $all | Where-Object { $_.Extension -eq '.zip' -and $_.Name -match 'chance.?setter' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    # Optional, per person: Armament Scaling and Information (Nexus mod 947; its download is named "English 947 ...")
    $asZip = $all | Where-Object { $_.Extension -eq '.zip' -and ($_.Name -match '(^|\s)947\s' -or $_.Name -match 'armament.?scaling') } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    # Group add-on: Some PoI Variations (Nexus mod 809), the "MMV and Weapons Mod Merge" file only.
    # It changes game data, so everyone needs the same file. Its zip being here turns it on.
    $pvAll = @($all | Where-Object { $_.Extension -eq '.zip' -and $_.Name -match 'poi.?variations' })
    $pvZip = $pvAll | Where-Object { $_.Name -match 'mmv|weapon' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($pvAll.Count -and -not $pvZip) {
        Say 'Found Some PoI Variations, but not the "MMV and Weapons Mod Merge" file. That one would remove MMV, so it is skipped.' Yellow
        Say 'On its Files tab, use the SECOND Manual download button (the 7.8 MB "MMV and Weapons Mod Merge" file).' Yellow
    }

    # Group add-on: Triple or Nothing, our own mod. Ken sends the zip on LINE; it being here turns it on.
    $rrZip = $all | Where-Object { $_.Extension -eq '.zip' -and $_.Name -match $rrPattern } | Sort-Object LastWriteTime -Descending | Select-Object -First 1

    $missing = @()
    if (-not $mmvZip) { $missing += '  - More Map Variations  (nexusmods.com/eldenringnightreign/mods/578)' }
    if (-not $scZip) { $missing += '  - Seamless Co-op       (nexusmods.com/eldenringnightreign/mods/3)' }
    if ($missing.Count) {
        Say 'Missing:' Yellow
        $missing | ForEach-Object { Say $_ Yellow }
        if (AskYes 'Open the download page(s) for what is missing?') {
            if (-not $mmvZip) { try { Start-Process $zipKinds[0].Url } catch {} }
            if (-not $scZip) { try { Start-Process $zipKinds[1].Url } catch {} }
        }
        $odd = $all | Where-Object { $_.Extension -in '.7z', '.rar' }
        $hint = ''
        if ($odd) { $hint = "`nFound $($odd.Name -join ', ') - this script needs the .zip downloads." }
        Fail ("Put these .zip downloads in this folder first:`n" + ($missing -join "`n") + $hint)
    }
    $build = if ($mmvZip.Name -match 'weapon') { 'weapons' } else { 'plain' }
    $mmvLabel = if ($build -eq 'weapons') { 'MMV + Weapons:' } else { 'MMV:          ' }
    Say "$mmvLabel $($mmvZip.Name)"
    Say "Seamless:      $($scZip.Name)"
    if ($csZip) { Say "Chance Setter: $($csZip.Name)" }
    else {
        Say 'Chance Setter is not here. The group uses it for our Deep of Night odds.' Yellow
        Say 'Get the "For use with Other Me3 Mods" file, put it in this folder, then run Setup again.' Yellow
        if (AskYes 'Open its download page now?') { try { Start-Process $zipKinds[2].Url } catch {} }
        Say 'Carrying on without it for now.' DarkGray
    }
    if ($asZip) { Say "Armament info: $($asZip.Name)" }
    if ($pvZip) {
        # Belt and braces: the merge's game data is MMV-sized (about 3.3 MB); the standalone one is far smaller
        $pvReg = $null
        try {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $zr = [System.IO.Compression.ZipFile]::OpenRead($pvZip.FullName)
            $pvReg = $zr.Entries | Where-Object { $_.FullName -match '(^|/)regulation\.bin$' } | Select-Object -First 1
            $pvRegLen = if ($pvReg) { $pvReg.Length } else { 0 }
            $zr.Dispose()
        } catch { $pvRegLen = 0 }
        if ($pvRegLen -lt 3000000) {
            Say "Skipping $($pvZip.Name): it is not built on MMV + Weapons, so it would remove MMV." Yellow
            $pvZip = $null
        } elseif ($build -ne 'weapons') {
            Say 'Some PoI Variations needs the MMV + Weapons build. Skipped on plain MMV.' Yellow
            $pvZip = $null
        } else {
            Say "PoI Variations: $($pvZip.Name)"
        }
    }
    if (-not $pvZip -and $build -eq 'weapons') {
        Say 'Some PoI Variations is not here. The group uses it for remade churches, forts and camps.' Yellow
        Say 'Get the "MMV and Weapons Mod Merge" file (7.8 MB), save it to Downloads, then run Setup again.' Yellow
        if (AskYes 'Open its download page now?') { try { Start-Process $zipKinds[4].Url } catch {} }
        Say 'Carrying on without it for now.' DarkGray
    }

    if ($rrZip) { Say "Triple or Nothing: $($rrZip.Name)" }
    else { Say "Triple or Nothing is not here. Save Ken's zip to Downloads, then run Setup again." Yellow }

    $needBytes = [int64]($mmvZip.Length * 2.5) + 300MB
    $free = $null
    try { $free = (Get-Item -LiteralPath $root).PSDrive.Free } catch {}
    if ($free -and $free -lt $needBytes) {
        Fail ("Not enough space on this drive. Need about {0:N1} GB free, have {1:N1} GB." -f ($needBytes / 1GB), ($free / 1GB))
    }

    # ---- 3. Back up the save -----------------------------------------------
    Step 3 'Backing up your Nightreign save'

    $saveRoot = if ($env:APPDATA) { Join-Path $env:APPDATA 'Nightreign' } else { $null }
    if ($saveRoot -and (Test-Path -LiteralPath $saveRoot)) {
        $bkParent = Join-Path $root 'Save Backups'
        New-Item -ItemType Directory -Force -Path $bkParent | Out-Null
        $bk = Join-Path $bkParent (Get-Date -Format 'yyyy-MM-dd_HHmmss')
        Copy-Item -LiteralPath $saveRoot -Destination $bk -Recurse
        $srcCount = @(Get-ChildItem -LiteralPath $saveRoot -Recurse -File).Count
        $dstCount = @(Get-ChildItem -LiteralPath $bk -Recurse -File).Count
        if ($dstCount -lt $srcCount) { Fail "Backup copied $dstCount of $srcCount files. Close anything using the save (Steam sync, the game) and retry." }
        Say "Backed up $dstCount files to: Save Backups\$(Split-Path $bk -Leaf)" Green
    } else {
        Say 'No Nightreign save found. Launch the normal game once first if you want your progress carried over.' Yellow
        $saveRoot = $null
    }

    # ---- 4. Extract MMV ----------------------------------------------------
    Step 4 'Extracting More Map Variations (about a minute)'

    Cleanup
    if ($IsWin) { foreach ($z in @($mmvZip, $scZip, $csZip, $asZip, $pvZip, $rrZip)) { if ($z) { Unblock-File -LiteralPath $z.FullName } } }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($mmvZip.FullName, $stage)

    $mmvProfile = Get-ChildItem -LiteralPath $stage -Recurse -Filter '*.me3' -File |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.DirectoryName 'mod') -PathType Container } |
        Sort-Object { $_.FullName.Length } | Select-Object -First 1
    if (-not $mmvProfile) { Fail "Couldn't find MMV's 'mod' folder inside the zip. The download layout may have changed - tell Ken." }
    $mmvDir = $mmvProfile.DirectoryName
    $modDir = Join-Path $mmvDir 'mod'
    if ($current -ne 'none' -and $current -ne $build) {
        $nice = @{ plain = 'plain MMV'; weapons = 'MMV + Weapons' }
        Say "Switching from $($nice[$current]) to $($nice[$build])." Cyan
    }
    Say 'OK' Green

    # ---- 5. Seamless into mod\SeamlessCoop --------------------------------
    Step 5 ('Adding Seamless Co-op' + $(if ($pvZip) { ', PoI Variations' } else { '' }) + $(if ($csZip) { ', Chance Setter' } else { '' }) + $(if ($asZip) { ', Armament Scaling' } else { '' }) + $(if ($rrZip) { ', Triple or Nothing' } else { '' }))

    [System.IO.Compression.ZipFile]::ExtractToDirectory($scZip.FullName, $scStage)
    $dll = Get-ChildItem -LiteralPath $scStage -Recurse -Filter 'nrsc.dll' -File | Select-Object -First 1
    if (-not $dll) { Fail "No nrsc.dll inside the Seamless zip. Re-download Seamless Co-op from Nexus mod 3." }
    $scTarget = Join-Path $modDir 'SeamlessCoop'
    if (Test-Path -LiteralPath $scTarget) { Remove-Item -LiteralPath $scTarget -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $scTarget | Out-Null
    Copy-Item -Path (Join-Path $dll.DirectoryName '*') -Destination $scTarget -Recurse
    $scVer = $null
    try { $scVer = (Get-Item -LiteralPath (Join-Path $scTarget 'nrsc.dll')).VersionInfo.FileVersion } catch {}
    Say 'OK' Green

    # ---- 5a. Some PoI Variations over MMV's mod folder (group add-on) -------
    if ($pvZip) {
        [System.IO.Compression.ZipFile]::ExtractToDirectory($pvZip.FullName, $pvStage)
        $pvRoot = Get-ChildItem -LiteralPath $pvStage -Recurse -Filter 'regulation.bin' -File | Select-Object -First 1
        if (-not $pvRoot) { Fail "No regulation.bin inside the PoI Variations zip. Re-download the 'MMV and Weapons Mod Merge' file from Nexus mod 809." }
        $pvSrc = $pvRoot.DirectoryName
        Copy-Item -LiteralPath $pvRoot.FullName -Destination (Join-Path $modDir 'regulation.bin') -Force
        foreach ($sub in @('event', 'map', 'msg')) {
            $from = Join-Path $pvSrc $sub
            if (Test-Path -LiteralPath $from) { Copy-Item -Path $from -Destination $modDir -Recurse -Force }
        }
        Get-ChildItem -LiteralPath $modDir -Recurse -Filter 'desktop.ini' -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        Say 'Some PoI Variations added.' Green
    }

    # ---- 5b. Chance Setter into dll\ChanceSetter (optional) -----------------
    $csHash = $null
    if ($csZip) {
        [System.IO.Compression.ZipFile]::ExtractToDirectory($csZip.FullName, $csStage)
        $csDll = Get-ChildItem -LiteralPath $csStage -Recurse -Filter 'ChanceSetter.dll' -File | Select-Object -First 1
        if (-not $csDll) { Fail "No ChanceSetter.dll inside the Chance Setter zip. Download the 'For use with Other Me3 Mods' file from Nexus mod 735." }
        $csTarget = Join-Path (Join-Path $mmvDir 'dll') 'ChanceSetter'
        New-Item -ItemType Directory -Force -Path $csTarget | Out-Null
        Copy-Item -Path (Join-Path $csDll.DirectoryName '*') -Destination $csTarget -Recurse -Force
        $zipIni = Join-Path $csTarget 'ChanceSetter.ini'
        # The group's odds from Ken's GitHub win, unless KeepMyOdds.txt is here
        $groupOdds = $null
        if (-not (Test-Path -LiteralPath $keepOdds)) { $groupOdds = Get-GroupOdds }
        if ($groupOdds) {
            [System.IO.File]::WriteAllText($csIni, $groupOdds, (New-Object System.Text.UTF8Encoding($false)))
            Say "Chance Setter added, using the group's odds from Ken's GitHub." Green
        } elseif (Test-Path -LiteralPath $keepOdds) {
            Say 'KeepMyOdds.txt is here, so your own ChanceSetter.ini is used and never replaced.' Yellow
        }
        if ($groupOdds) {
            # already written above
        } elseif (-not (Test-Path -LiteralPath $csIni)) {
            if (-not (Test-Path -LiteralPath $zipIni)) { Fail 'No ChanceSetter.ini inside the Chance Setter zip. Re-download it from Nexus mod 735.' }
            Copy-Item -LiteralPath $zipIni -Destination $csIni
            Say 'Chance Setter added. Its settings are in ChanceSetter.ini next to Setup.' Green
        } else {
            $verOf = { param($f) $m = Select-String -LiteralPath $f -Pattern '^\s*configVersion\s*=\s*(\d+)' | Select-Object -First 1; if ($m) { [int]$m.Matches[0].Groups[1].Value } else { 0 } }
            if ((Test-Path -LiteralPath $zipIni) -and ((& $verOf $zipIni) -gt (& $verOf $csIni))) {
                Say 'This Chance Setter version has new settings your ChanceSetter.ini does not have.' Yellow
                Say 'Rename your ChanceSetter.ini, run Setup again for a fresh one, then copy your changes across.' Yellow
            }
            Say 'Chance Setter added, using your ChanceSetter.ini.' Green
        }
        Copy-Item -LiteralPath $csIni -Destination $zipIni -Force
        if (-not (Select-String -LiteralPath $csIni -Pattern '^\s*autoExtension\s*=\s*\.?co2\s*$' -Quiet) -and
            -not (Select-String -LiteralPath $csIni -Pattern '^\s*path\s*=\s*(?!auto\s*$)\S' -Quiet)) {
            Say 'Warning: ChanceSetter.ini should say autoExtension = .co2 to read your Seamless save.' Yellow
        }
        try { $csHash = (Get-FileHash -LiteralPath $csIni -Algorithm SHA256).Hash.Substring(0, 6).ToLower() } catch {}
    }

    # ---- 5c. Armament Scaling and Information (optional, per person) --------
    $asStyle = $null
    if ($asZip) {
        if (-not (Test-Path -LiteralPath $asStyleFile)) {
            $styleText = @(
                '# Pick how weapon scaling is shown. Keep ONE style on the first line that does not start with #.',
                ('# Options: ' + ($asStyles -join ', ')),
                $asStyles[0]
            ) -join "`r`n"
            [System.IO.File]::WriteAllText($asStyleFile, $styleText)
        }
        $asStyle = (Get-Content -LiteralPath $asStyleFile | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') } | Select-Object -First 1)
        if ($asStyle) { $asStyle = $asStyle.Trim() }
        if ($asStyles -notcontains $asStyle) {
            Say "ArmamentStyle.txt says '$asStyle', which isn't one of the styles. Using $($asStyles[0])." Yellow
            $asStyle = $asStyles[0]
        }
        [System.IO.Compression.ZipFile]::ExtractToDirectory($asZip.FullName, $asStage)
        $asDir = Get-ChildItem -LiteralPath $asStage -Recurse -Directory -Filter $asStyle | Select-Object -First 1
        if (-not $asDir -or -not (Test-Path -LiteralPath (Join-Path $asDir.FullName 'msg'))) {
            Fail "Couldn't find the '$asStyle' style inside the Armament Scaling zip. Re-download it from Nexus mod 947."
        }
        # Its weapon text replaces MMV's own; tested OK with the MMV + Weapons build
        Copy-Item -Path (Join-Path $asDir.FullName '*') -Destination $modDir -Recurse -Force
        Say "Weapon scaling added ($asStyle)." Green
    }

    # ---- 5e. Triple or Nothing (group add-on, our own mod) ----------------------
    $rrHash = $null
    $addOns = @()
    $fileMods = @()
    $fileSkipped = @()
    if ($rrZip) {
        [System.IO.Compression.ZipFile]::ExtractToDirectory($rrZip.FullName, $rrStage)
        $rrDll = Get-ChildItem -LiteralPath $rrStage -Recurse -File | Where-Object { $_.Name -match '^(TripleOrNothing|RelicReroll)\.dll$' } | Select-Object -First 1
        if (-not $rrDll) { Fail "The Triple or Nothing zip isn't right. Ask Ken to send it again." }
        $rrTarget = Join-Path (Join-Path $mmvDir 'dll') 'RelicReroll'
        New-Item -ItemType Directory -Force -Path $rrTarget | Out-Null
        Get-ChildItem -LiteralPath $rrDll.DirectoryName -File | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $rrTarget -Force }
        if ($rrDll.Name -ne 'RelicReroll.dll') { Move-Item -LiteralPath (Join-Path $rrTarget $rrDll.Name) -Destination (Join-Path $rrTarget 'RelicReroll.dll') -Force }
        $rrIni = Join-Path $rrTarget 'RelicReroll.ini'
        if (-not (Test-Path -LiteralPath $rrIni)) {
            [System.IO.File]::WriteAllText($rrIni, "; Button: Options, R3, L3, Select, Square or Triangle`r`n[RelicReroll]`r`nButton=Options`r`n")
        }
        # Keep your own button choice and the save backups it made
        $rrOld = Join-Path (Join-Path $final 'dll') 'RelicReroll'
        foreach ($keep in @('RelicReroll.ini', 'backups')) {
            $from = Join-Path $rrOld $keep
            if (Test-Path -LiteralPath $from) { Copy-Item -LiteralPath $from -Destination $rrTarget -Recurse -Force }
        }
        $rrHash = (Get-FileHash -LiteralPath (Join-Path $rrTarget 'RelicReroll.dll') -Algorithm SHA256).Hash.Substring(0, 6).ToLower()
        Say 'Triple or Nothing added.' Green
        # The same zip can carry more of our own add-ons, each in its own folder: AddOns\Name\Name.dll
        $addDir = Join-Path $rrDll.DirectoryName 'AddOns'
        if (Test-Path -LiteralPath $addDir) {
            foreach ($a in Get-ChildItem -LiteralPath $addDir -Directory | Where-Object { $_.Name -match '^[A-Za-z0-9]+$' } | Sort-Object Name) {
                if (-not (Test-Path -LiteralPath (Join-Path $a.FullName "$($a.Name).dll"))) { Fail "The Triple or Nothing zip isn't right ($($a.Name)). Ask Ken to send it again." }
                Copy-Item -LiteralPath $a.FullName -Destination (Join-Path $mmvDir 'dll') -Recurse -Force
                $addOns += $a.Name
                Say "$($a.Name) added." Green
            }
        }
        # It can also carry changed copies of MMV's own files: Files\Name\<path as in MMV\mod>. They go into their own
        # folder and me3 loads them over MMV's, which stay untouched. basis.txt names the MMV files they were made from
        # ("<start of SHA256> <path>", or "game <path>" for a game file that MMV has no copy of). If MMV has changed since, the copy would bring back an old file, so it is left out.
        $fileSums = ''
        $filesDir = Join-Path $rrDll.DirectoryName 'Files'
        if (Test-Path -LiteralPath $filesDir) {
            foreach ($a in Get-ChildItem -LiteralPath $filesDir -Directory | Where-Object { $_.Name -match '^[A-Za-z0-9]+$' } | Sort-Object Name) {
                $basis = Join-Path $a.FullName 'basis.txt'
                $lines = @()
                if (Test-Path -LiteralPath $basis) { $lines = @(Get-Content -LiteralPath $basis | Where-Object { $_ -match '^([0-9a-fA-F]{16,64}|game) \S' }) }
                if (-not $lines.Count) { Fail "The Triple or Nothing zip isn't right ($($a.Name)). Ask Ken to send it again." }
                $fits = $true
                $sums = ''
                foreach ($line in $lines) {
                    $want, $rel = $line.Trim() -split ' ', 2
                    $new = Join-Path $a.FullName $rel
                    if ($rel -match '\.\.|regulation\.bin' -or -not (Test-Path -LiteralPath $new)) { Fail "The Triple or Nothing zip isn't right ($($a.Name)). Ask Ken to send it again." }
                    $own = Join-Path $modDir $rel
                    $have = Test-Path -LiteralPath $own
                    if ($want -eq 'game') { $same = -not $have }
                    else { $same = $have -and (Get-FileHash -LiteralPath $own -Algorithm SHA256).Hash.StartsWith($want.ToUpper()) }
                    if (-not $same) { $fits = $false; break }
                    $sums += " $($a.Name)/$rel " + (Get-FileHash -LiteralPath $new -Algorithm SHA256).Hash
                }
                if (-not $fits) {
                    $fileSkipped += $a.Name
                    Say "$($a.Name) left out: it was made for another version of MMV." Yellow
                    continue
                }
                foreach ($line in $lines) {
                    $rel = ($line.Trim() -split ' ', 2)[1]
                    $dest = Join-Path (Join-Path (Join-Path $mmvDir 'files') $a.Name) $rel
                    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
                    Copy-Item -LiteralPath (Join-Path $a.FullName $rel) -Destination $dest -Force
                }
                $fileMods += $a.Name
                $fileSums += $sums
                Say "$($a.Name) added." Green
            }
        }
        # Desktop icons. They live next to Setup, so they stay when MMV is replaced
        $icoFrom = Join-Path $rrDll.DirectoryName 'Icons'
        if (Test-Path -LiteralPath $icoFrom) {
            try {
                New-Item -ItemType Directory -Force -Path $icoDir | Out-Null
                Get-ChildItem -LiteralPath $icoFrom -File -Filter '*.ico' | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $icoDir -Force }
            } catch { Say 'The new desktop icons could not be copied. Everything else is fine.' Yellow }
        }
        # One code for everything in the zip, so one look tells us we match
        if ($addOns.Count -or $fileMods.Count) {
            $sums = (Get-FileHash -LiteralPath (Join-Path $rrTarget 'RelicReroll.dll') -Algorithm SHA256).Hash
            foreach ($n in $addOns) { $sums += " $n " + (Get-FileHash -LiteralPath (Join-Path (Join-Path (Join-Path $mmvDir 'dll') $n) "$n.dll") -Algorithm SHA256).Hash }
            $sums += $fileSums
            $sha = [System.Security.Cryptography.SHA256]::Create()
            $rrHash = ([BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::ASCII.GetBytes($sums))) -replace '-', '').Substring(0, 6).ToLower()
        }
    }

    # ---- 5d. Overrides: files in "Overrides" go over everything else ---------
    # For per-person text tweaks (like a combined item text file). Game data is never taken
    # from here, so co-op can't be thrown out of sync by it.
    $ovDir = Join-Path $root 'Overrides'
    $ovCount = 0
    if (Test-Path -LiteralPath $ovDir) {
        foreach ($f in Get-ChildItem -LiteralPath $ovDir -Recurse -File) {
            $rel = $f.FullName.Substring($ovDir.Length).TrimStart('\', '/')
            if ($f.Name -match '^regulation\.bin' -or $rel -match '^(map|event|param)[\\/]' -or $f.Name -match '^(desktop\.ini|readme.*)$') {
                Say "Overrides: skipped $rel (only text and menu files are allowed here)." Yellow
                continue
            }
            $dest = Join-Path $modDir $rel
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
            Copy-Item -LiteralPath $f.FullName -Destination $dest -Force
            $ovCount++
        }
        if ($ovCount) { Say "Combined item text added from Overrides." Green }
    }

    # ---- 6. Launch file ----------------------------------------------------
    Step 6 'Writing the shared launch file'

    $toml = @'
profileVersion = "v1"
start_online = false

[[supports]]
game = "nightreign"

[[packages]]
id = "MMV"
path = 'mod'

[[natives]]
path = 'mod/SeamlessCoop/nrsc.dll'
load_early = true
'@
    if ($csZip) {
        $toml += @'


[[natives]]
path = 'dll/ChanceSetter/ChanceSetter.dll'
load_early = true
'@
    }
    $plainToml = $toml
    if ($rrZip) {
        $toml += @'


[[natives]]
path = 'dll/RelicReroll/RelicReroll.dll'
'@
    }
    foreach ($n in $addOns) { $toml += "`n`n[[natives]]`npath = 'dll/$n/$n.dll'" }
    foreach ($n in $fileMods) { $toml += "`n`n[[packages]]`nid = `"$n`"`npath = 'files/$n'`nload_after = [{ id = `"MMV`", optional = false }]" }
    [System.IO.File]::WriteAllText((Join-Path $mmvDir $launchName), ($toml -replace "`r?`n", "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
    # The way back, without running Setup: the same game without any of our own add-ons
    if ($rrZip) { [System.IO.File]::WriteAllText((Join-Path $mmvDir $plainName), ($plainToml -replace "`r?`n", "`r`n"), (New-Object System.Text.UTF8Encoding($false))) }
    [System.IO.File]::WriteAllText((Join-Path $mmvDir 'installed_build.txt'), $build)

    # The launcher the desktop shortcut runs: sync the group's odds, then start the game
    $launcher = @'
<# : Nightreign (Modded) launcher, written by Setup. Re-run Setup to rebuild it.
@echo off
set "NR_SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "iex (Get-Content -LiteralPath $env:NR_SELF -Raw)"
exit /b
#>
$here = Split-Path -Parent $env:NR_SELF
$root = Split-Path -Parent $here
$log = Join-Path $here 'launcher.log'
function Log($m) { try { Add-Content -LiteralPath $log -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $m) } catch {} }
$csDir = Join-Path (Join-Path $here 'dll') 'ChanceSetter'
if ((Test-Path -LiteralPath $csDir) -and -not (Test-Path -LiteralPath (Join-Path $root 'KeepMyOdds.txt'))) {
    $odds = Get-GroupOdds
    if ($odds) {
        $enc = New-Object System.Text.UTF8Encoding($false)
        foreach ($dest in @((Join-Path $csDir 'ChanceSetter.ini'), (Join-Path $root 'ChanceSetter.ini'))) {
            try { $tmp = "$dest.new"; [System.IO.File]::WriteAllText($tmp, $odds, $enc); Move-Item -LiteralPath $tmp -Destination $dest -Force } catch { Log "Could not write $dest" }
        }
        Log 'Odds synced from GitHub'
    } else { Log 'GitHub not reachable or no group odds yet - kept the last odds' }
}
try {
    $g = Get-GroupGuide
    if ($g) { [System.IO.File]::WriteAllText((Join-Path $root 'Nightreign Mod Guide.html'), $g, (New-Object System.Text.UTF8Encoding($false))) }
} catch {}
if ($script:groupKeyProblem) { Log 'The group key (group-access.txt) was refused - ask Ken for a new one' }
# Started again too soon after quitting, Mod Engine's launcher can get stuck without a game, and Steam then
# shows Nightreign as running. So let a closing game finish, then clear any launcher left without one.
for ($i = 0; $i -lt 20 -and (Get-Process -Name 'nightreign' -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 1 }
if (-not (Get-Process -Name 'nightreign' -ErrorAction SilentlyContinue)) {
    foreach ($p in @(Get-Process -Name 'me3-launcher' -ErrorAction SilentlyContinue)) {
        try { if (((Get-Date) - $p.StartTime).TotalSeconds -gt 15) { Stop-Process -Id $p.Id -Force; Log 'Cleared a stuck Mod Engine launcher' } } catch {}
    }
}
Log 'Starting game'
Invoke-Item -LiteralPath (Join-Path $here 'MMV_Seamless.me3')
'@
    $fnText = ''
    foreach ($fn in @('Get-GroupKey', 'Get-GroupFile', 'Get-GroupOdds', 'Get-GroupGuide')) { $fnText += "function $fn {" + (Get-Item "function:$fn").ScriptBlock.ToString() + "}`n" }
    $launcher = $launcher.Replace("`$log = Join-Path", "`$script:groupKeyProblem = `$false`n$fnText`$log = Join-Path")
    [System.IO.File]::WriteAllText((Join-Path $mmvDir $launcherName), ($launcher -replace "`r?`n", "`r`n"), (New-Object System.Text.UTF8Encoding($false)))

    # swap the new install into place, only now that everything above worked
    Swap-Install $mmvDir $final
    Cleanup
    $launch = Join-Path $final $launchName
    Say "OK: MMV\$launchName" Green

    # ---- 7. Carry progress over --------------------------------------------
    Step 7 'Carrying your progress over to the Seamless save'

    if ($saveRoot) {
        $did = 0; $had = 0
        foreach ($d in Get-ChildItem -LiteralPath $saveRoot -Directory) {
            $sl2 = Join-Path $d.FullName 'NR0000.sl2'
            $co2 = Join-Path $d.FullName 'NR0000.co2'
            if (Test-Path -LiteralPath $co2) { $had++ }
            elseif (Test-Path -LiteralPath $sl2) { Copy-Item -LiteralPath $sl2 -Destination $co2; $did++ }
        }
        if ($did) { Say 'Copied your relics and unlocks into a new Seamless save.' Green }
        elseif ($had) { Say 'You already have a Seamless save - left it alone.' Green }
        else { Say 'No save file to copy. Seamless will start a fresh save.' Yellow }
    } else {
        Say 'Skipped (no save found).' Yellow
    }

    # ---- 8. Desktop shortcut -----------------------------------------------
    Step 8 'Making the desktop shortcut'
    $guide = Get-GroupGuide
    $guidePath = Join-Path $root 'Nightreign Mod Guide.html'
    if ($guide) { [System.IO.File]::WriteAllText($guidePath, $guide, (New-Object System.Text.UTF8Encoding($false))); Say 'Guide saved: Nightreign Mod Guide.html' Green }

    if ($IsWin) {
        $desk = [Environment]::GetFolderPath('Desktop')
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut((Join-Path $desk 'Nightreign (Modded).lnk'))
        $lnk.TargetPath = Join-Path $final $launcherName
        $lnk.WorkingDirectory = $final
        $lnk.WindowStyle = 7
        $lnk.Description = 'Nightreign with Seamless Co-op + More Map Variations'
        $ico = Join-Path $icoDir 'Nightreign.ico'
        if (Test-Path -LiteralPath $ico) { $lnk.IconLocation = "$ico,0" }
        $lnk.Save()
        $slnk = $ws.CreateShortcut((Join-Path $desk 'Nightreign Mod Setup.lnk'))
        $slnk.TargetPath = Join-Path $root 'Setup Nightreign Mods.bat'
        $slnk.WorkingDirectory = $root
        $slnk.Description = 'Update the Nightreign mods (runs Setup)'
        $ico = Join-Path $icoDir 'Setup.ico'
        if (Test-Path -LiteralPath $ico) { $slnk.IconLocation = "$ico,0" }
        $slnk.Save()
        if (Test-Path -LiteralPath $guidePath) {
            $glnk = $ws.CreateShortcut((Join-Path $desk 'Nightreign Mod Guide.lnk'))
            $glnk.TargetPath = $guidePath
            $glnk.Description = 'Our Nightreign mod guide (kept up to date by Setup and the game shortcut)'
            $glnk.Save()
            Say 'OK: "Nightreign Mod Guide" is on your desktop.' Green
        }
        Say 'OK: "Nightreign (Modded)" and "Nightreign Mod Setup" are on your desktop.' Green
    } else {
        Say 'Skipped (not Windows).' Yellow
    }

    # ---- Done ---------------------------------------------------------------
    if ($script:groupKeyProblem) {
        Say ''
        Say "Ken's GitHub refused the group key (group-access.txt). It has probably expired: ask Ken for a new one. The game still works; only odds sync and updates are paused." Yellow
    } elseif (-not $guide -and -not (Get-GroupKey)) {
        Say ''
        Say "Couldn't reach Ken's GitHub, and there's no group key (group-access.txt) here. If Ken sent you one, save it to Downloads and run Setup again." Yellow
    }
    Write-Host ''
    Write-Host '  DONE. Open Steam, then double-click "Nightreign (Modded)" on your desktop.' -ForegroundColor Green
    Write-Host '  Launching Nightreign from Steam still gives you the normal, unmodded game.' -ForegroundColor DarkGray
    Write-Host ''
    Write-Host '  Paste this in The Terror of Tana so we know we match:' -ForegroundColor Cyan
    $dataHash = $null
    try { $dataHash = (Get-FileHash -LiteralPath (Join-Path (Join-Path $final 'mod') 'regulation.bin') -Algorithm SHA256).Hash.Substring(0, 6).ToLower() } catch {}
    $mmvLine = $mmvZip.BaseName
    if ($dataHash) { $mmvLine += "   [game data $dataHash]" }
    Write-Host "    $mmvLabel $mmvLine"
    if ($pvZip) { Write-Host "    PoI Variations: $($pvZip.BaseName)" }
    $scLine = $scZip.BaseName
    if ($scVer) { $scLine += "   [nrsc.dll $scVer]" }
    Write-Host "    Seamless:      $scLine"
    if ($csZip) {
        $csLine = $csZip.BaseName
        if ($csHash) { $csLine += "   [settings $csHash]" }
        Write-Host "    Chance Setter: $csLine"
    }
    if ($asZip) {
        $asLine = "$($asZip.BaseName)   ($asStyle)"
        # Once Merge Item Text has run, the installed English item text is the combined one: show its code
        if ($ovCount) {
            try { $asLine += "   [text " + (Get-FileHash -LiteralPath (Join-Path (Join-Path (Join-Path (Join-Path $final 'mod') 'msg') 'engus') 'item_dlc01.msgbnd.dcx') -Algorithm SHA256).Hash.Substring(0, 6).ToLower() + "]" } catch {}
        }
        Write-Host "    Weapon scaling: $asLine"
    }
    if ($rrZip) { Write-Host "    Triple or Nothing: $($rrZip.BaseName)   [triple $rrHash]" }
    if ($addOns.Count -or $fileMods.Count) { Write-Host "    Add-ons:       $(($addOns + $fileMods) -join ', ')" }
    # Say it loudly when this isn't what the group plays
    $lack = @()
    if ($build -ne 'weapons') { $lack += 'MMV + Weapons' }
    if (-not $pvZip) { $lack += 'Some PoI Variations' }
    if (-not $csZip) { $lack += 'Chance Setter' }
    if (-not $rrZip) { $lack += 'Triple or Nothing' }
    if ($fileSkipped.Count) { $lack += "$($fileSkipped -join ', ') (needs a new version from Ken)" }
    Write-Host ''
    if ($lack.Count) { Write-Host "  NOT the full group install. Missing: $($lack -join ', '). Save the zip to Downloads and run Setup again." -ForegroundColor Red }
    else { Write-Host '  This is the full group install.' -ForegroundColor Green }
    Write-Host ''
    Write-Host '  Keep the .zip files in this folder. Setup needs them if you ever run it again.' -ForegroundColor DarkGray
}
catch {
    Fail $_.Exception.Message
}
