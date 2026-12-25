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
#      Weapons Mod Merge build are here, it asks once; Enter keeps whatever you have now
#   3. Backs up your Nightreign save into "Save Backups" in this folder
#   4. Extracts More Map Variations into "MMV" in this folder
#   5. Puts Seamless Co-op inside MMV's mod folder, plus Chance Setter if its zip is here
#      (its settings live in ChanceSetter.ini next to this file, so they survive re-runs)
#      and Armament Scaling and Information if its zip is here (style in ArmamentStyle.txt)
#   6. Writes the shared launch file MMV_Seamless.me3
#   7. Copies your normal save to the Seamless save, only if you don't have one
#   8. Puts a "Nightreign (Modded)" shortcut on your desktop. It starts a small launcher that
#      first fetches the group's Chance Setter odds from Ken's GitHub (skipped if
#      KeepMyOdds.txt is next to this file), then starts the game
# Running it again with newer zips updates everything in place.
# ---------------------------------------------------------------------------

$ErrorActionPreference = 'Stop'
$IsWin = $env:OS -eq 'Windows_NT'
$SetupVersion = '2026-12-25.3'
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
$keepOdds = Join-Path $root 'KeepMyOdds.txt'
$launcherName = 'Launch Nightreign (Modded).bat'

# Where the group's Chance Setter odds live. Only this one settings file is ever fetched.
function Get-LatestSetup {
    $sources = @(
        @{ Uri = 'https://api.github.com/repos/kensuenaga-ui/Nightreign/contents/tools/Setup%20Nightreign%20Mods.bat?ref=main'; Headers = @{ Accept = 'application/vnd.github.raw' } },
        @{ Uri = 'https://raw.githubusercontent.com/kensuenaga-ui/Nightreign/main/tools/Setup%20Nightreign%20Mods.bat'; Headers = @{} }
    )
    if ($env:NR_SETUP_URL) { $sources = @(@{ Uri = $env:NR_SETUP_URL; Headers = @{} }) }
    foreach ($src in $sources) {
        try {
            $r = Invoke-WebRequest -Uri $src.Uri -Headers $src.Headers -UseBasicParsing -TimeoutSec 5
            $t = $r.Content
            if ($t -is [byte[]]) { $t = [System.Text.Encoding]::UTF8.GetString($t) }
            $m = [regex]::Match($t, "(?m)^\`$SetupVersion = '([0-9][0-9.\-]+)'")
            if ($m.Success -and $t -match 'NIGHTREIGN MOD SETUP' -and $t.StartsWith('<# :')) {
                $t = $t -replace "(?<!`r)`n", "`r`n"
                return @{ Text = $t; Version = $m.Groups[1].Value }
            }
        } catch {}
    }
    return $null
}
function Get-GroupOdds {
    $sources = @(
        @{ Uri = 'https://api.github.com/repos/kensuenaga-ui/Nightreign/contents/tools/ChanceSetter.ini?ref=main'; Headers = @{ Accept = 'application/vnd.github.raw' } },
        @{ Uri = 'https://raw.githubusercontent.com/kensuenaga-ui/Nightreign/main/tools/ChanceSetter.ini'; Headers = @{} }
    )
    if ($env:NR_ODDS_URL) { $sources = @(@{ Uri = $env:NR_ODDS_URL; Headers = @{} }) }
    foreach ($src in $sources) {
        try {
            $r = Invoke-WebRequest -Uri $src.Uri -Headers $src.Headers -UseBasicParsing -TimeoutSec 5
            $t = $r.Content
            if ($t -is [byte[]]) { $t = [System.Text.Encoding]::UTF8.GetString($t) }
            if ($t -match '(?m)^\s*configVersion\s*=' -and $t -match '\[nightlordChances\]') { return $t }
        } catch {}
    }
    return $null
}
$asStyleFile = Join-Path $root 'ArmamentStyle.txt'
$asStyles = @('letters_numbers_long', 'letters_numbers_short', 'letters_long', 'letters_short', 'numbers_long', 'numbers_short')
$final = Join-Path $root 'MMV'
$launchName = 'MMV_Seamless.me3'

function Cleanup {
    foreach ($p in @($stage, $scStage, $csStage, $asStage, $pvStage)) {
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue }
    }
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
        $strays = @(Get-ChildItem -LiteralPath $dl -File -Filter '*.zip' -ErrorAction SilentlyContinue | Where-Object {
            # Only kinds this folder doesn't have yet, so a second copy of MMV never comes over
            $n = $_.Name; $kind = $zipKinds | Where-Object { $n -match $_.Pattern } | Select-Object -First 1
            $kind -and -not @(Get-ChildItem -LiteralPath $root -File -Filter '*.zip' | Where-Object { $_.Name -match $kind.Pattern }).Count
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
    elseif (Test-Path -LiteralPath $final) { $current = 'plain' }

    # Both zips here: ask once. Enter / N always keeps what you have, so a re-run never switches by accident.
    if ($mmvPlain -and $mmvMerge) {
        if ($current -eq 'weapons') {
            Say 'You are on MMV + Weapons. The plain MMV zip is here too.' Yellow
            $mmvZip = if (Ask 'Switch BACK to plain MMV? Only say Y if the whole group is switching') { $mmvPlain } else { $mmvMerge }
        } else {
            if ($current -eq 'plain') { Say 'You are on plain MMV. The Weapons build is here too.' Yellow }
            else { Say 'Found both plain MMV and the Weapons build. The group plays MMV + Weapons.' Yellow }
            $mmvZip = if (Ask 'Switch to MMV + Weapons? Only say Y if the whole group is switching') { $mmvMerge } else { $mmvPlain }
        }
    } else {
        $mmvZip = if ($mmvPlain) { $mmvPlain } else { $mmvMerge }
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
    if ($IsWin) { foreach ($z in @($mmvZip, $scZip, $csZip, $asZip, $pvZip)) { if ($z) { Unblock-File -LiteralPath $z.FullName } } }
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
    Step 5 ('Adding Seamless Co-op' + $(if ($pvZip) { ', PoI Variations' } else { '' }) + $(if ($csZip) { ', Chance Setter' } else { '' }) + $(if ($asZip) { ', Armament Scaling' } else { '' }))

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
        Say "Armament Scaling added ($asStyle). Change the style in ArmamentStyle.txt." Green
    }

    # ---- 5c2. Relic details + weapon scaling in one text file --------------
    # With both PoI Variations and Armament Scaling, each replaces the same English item text.
    # Build a combined one here, on this PC, from this PC's own downloads: PoI Variations' text
    # with Armament Scaling's WeaponName + WeaponName_dlc01 tables. Uses the game's own Oodle DLL.
    # Any problem: keep Armament Scaling's text and carry on.
    $textCombined = $false
    if ($pvZip -and $asZip -and -not $env:NR_NO_TEXTMERGE) {
        function I32([byte[]]$b, [int]$o) { [BitConverter]::ToInt32($b, $o) }
        function U32([byte[]]$b, [int]$o) { [BitConverter]::ToUInt32($b, $o) }
        function I64([byte[]]$b, [int]$o) { [BitConverter]::ToInt64($b, $o) }
        function BE32([byte[]]$b, [int]$o) { ([uint32]$b[$o] -shl 24) -bor ([uint32]$b[$o + 1] -shl 16) -bor ([uint32]$b[$o + 2] -shl 8) -bor [uint32]$b[$o + 3] }
        function PutBE32([byte[]]$b, [int]$o, [uint32]$v) { $b[$o] = [byte](($v -shr 24) -band 0xFF); $b[$o + 1] = [byte](($v -shr 16) -band 0xFF); $b[$o + 2] = [byte](($v -shr 8) -band 0xFF); $b[$o + 3] = [byte]($v -band 0xFF) }
        function PutI64([byte[]]$b, [int]$o, [long]$v) { [Array]::Copy([BitConverter]::GetBytes($v), 0, $b, $o, 8) }
        function PutU32([byte[]]$b, [int]$o, [uint32]$v) { [Array]::Copy([BitConverter]::GetBytes($v), 0, $b, $o, 4) }
        function Rev8([int]$x) { $r = 0; for ($i = 0; $i -lt 8; $i++) { if ($x -band (1 -shl $i)) { $r = $r -bor (1 -shl (7 - $i)) } }; $r }
        function Slice([byte[]]$b, [long]$o, [long]$n) { $r = New-Object byte[] $n; [Array]::Copy($b, $o, $r, 0, $n); ,$r }
        $sha = [System.Security.Cryptography.SHA256]::Create()
        function SameBytes([byte[]]$a, [byte[]]$b) { ($a.Length -eq $b.Length) -and ([BitConverter]::ToString($sha.ComputeHash($a)) -eq [BitConverter]::ToString($sha.ComputeHash($b))) }

        function Find-Oodle {
            if ($env:NR_OODLE) { return $env:NR_OODLE }
            $libs = New-Object System.Collections.Generic.List[string]
            try {
                $steam = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath
                if ($steam) {
                    $libs.Add($steam)
                    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
                    if (Test-Path -LiteralPath $vdf) {
                        foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) { $libs.Add(($m.Groups[1].Value -replace '\\\\', '\')) }
                    }
                }
            } catch {}
            foreach ($d in @('C:\Program Files (x86)\Steam', 'D:\Steam', 'E:\Steam', 'E:\SteamLibrary', 'D:\SteamLibrary')) { $libs.Add($d) }
            foreach ($lib in $libs) {
                $game = Join-Path $lib 'steamapps\common\ELDEN RING NIGHTREIGN\Game'
                if (Test-Path -LiteralPath $game) {
                    $dll = Get-ChildItem -LiteralPath $game -Filter 'oo2core_*_win64.dll' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
                    if ($dll) { return $dll.FullName }
                }
            }
            return $null
        }

        function Init-NrOodle {
            if ('NrOodle' -as [type]) { return }
            $dllPath = Find-Oodle
            if (-not $dllPath) { throw "Couldn't find oo2core_*_win64.dll in the Nightreign game folder." }
            $dllName = Split-Path -Leaf $dllPath
            $script:nrOodleV6 = $dllName -match 'oo2core_6_'
        $nrSrc = @"
        using System;
        using System.Runtime.InteropServices;
        public static class NrOodle {
        [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)]
        public static extern IntPtr LoadLibrary(string path);
        [DllImport("$dllName", CallingConvention = CallingConvention.StdCall)]
        static extern long OodleLZ_Decompress(byte[] compBuf, long compBufSize, byte[] rawBuf, long rawLen,
            int fuzzSafe, int checkCRC, int verbosity, IntPtr decBufBase, long decBufSize,
            IntPtr fpCallback, IntPtr callbackUserData, IntPtr decoderMemory, long decoderMemorySize, int threadPhase);
        [DllImport("$dllName", CallingConvention = CallingConvention.StdCall)]
        static extern long OodleLZ_Compress(int compressor, byte[] rawBuf, long rawLen, byte[] compBuf, int level,
            IntPtr pOptions, IntPtr dictionaryBase, IntPtr lrm, IntPtr scratchMem, long scratchSize);
        [DllImport("$dllName", CallingConvention = CallingConvention.StdCall, EntryPoint = "OodleLZ_CompressOptions_GetDefault")]
        static extern IntPtr GetDefault0();
        [DllImport("$dllName", CallingConvention = CallingConvention.StdCall, EntryPoint = "OodleLZ_CompressOptions_GetDefault")]
        static extern IntPtr GetDefault2(int compressor, int level);
        public static byte[] Decompress(byte[] comp, long rawLen) {
            byte[] raw = new byte[rawLen + 64];
            long n = OodleLZ_Decompress(comp, comp.LongLength, raw, rawLen, 1, 0, 0, IntPtr.Zero, 0, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 0, 3);
            if (n != rawLen) throw new Exception("Oodle decompression failed (" + n + " of " + rawLen + " bytes)");
            byte[] r = new byte[rawLen]; Array.Copy(raw, r, rawLen); return r;
        }
        public static byte[] Compress(byte[] raw, int level, bool v6) {
            // Same as Smithbox: Kraken with seekChunkReset on and 0x40000 chunks, which the game needs
            IntPtr def = v6 ? GetDefault2(-1, 4) : GetDefault0();
            IntPtr opts = Marshal.AllocHGlobal(256);
            try {
                byte[] tmp = new byte[256];
                Marshal.Copy(def, tmp, 0, 52);
                Marshal.Copy(tmp, 0, opts, 256);
                Marshal.WriteInt32(opts, 8, 1);
                Marshal.WriteInt32(opts, 12, 0x40000);
                byte[] comp = new byte[raw.LongLength * 2 + 0x10000];
                long n = OodleLZ_Compress(8, raw, raw.LongLength, comp, level, opts, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 0);
                if (n <= 0) throw new Exception("Oodle compression failed (" + n + ")");
                byte[] r = new byte[n]; Array.Copy(comp, r, n); return r;
            } finally { Marshal.FreeHGlobal(opts); }
        }
        }
"@
        Add-Type -TypeDefinition $nrSrc -Language CSharp
            if ([NrOodle]::LoadLibrary($dllPath) -eq [IntPtr]::Zero) { throw "Windows wouldn't load $dllPath" }
        }
        function Read-Dcx([string]$path) {
            $b = [IO.File]::ReadAllBytes($path)
            if ([Text.Encoding]::ASCII.GetString($b, 0, 4) -ne "DCX`0") { throw "$path is not a DCX file." }
            $type = [Text.Encoding]::ASCII.GetString($b, 0x28, 4)
            if ($type -ne 'KRAK') { throw "$path uses $type compression, expected KRAK." }
            if ([Text.Encoding]::ASCII.GetString($b, 0x44, 4) -ne "DCA`0") { throw "$path has an unexpected DCX header." }
            $usize = BE32 $b 0x1C; $csize = BE32 $b 0x20
            $raw = [NrOodle]::Decompress((Slice $b 0x4C $csize), $usize)
            return @{ Header = (Slice $b 0 0x4C); Level = [int]$b[0x30]; Raw = $raw }
        }

        function Read-Bnd([byte[]]$b, [string]$label) {
            if ([Text.Encoding]::ASCII.GetString($b, 0, 4) -ne 'BND4') { throw "$label isn't a BND4 bundle." }
            if ($b[9] -ne 0) { throw "$label is big-endian, which this script doesn't handle." }
            $bitBE = ($b[10] -eq 0)
            $count = I32 $b 0x0C
            $fhs = I64 $b 0x20
            $unicode = ($b[0x30] -ne 0)
            $rf = [int]$b[0x31]
            $reverse = $bitBE -or ((($rf -band 1) -ne 0) -and (($rf -band 0x80) -eq 0))
            $fmt = if ($reverse) { $rf } else { Rev8 $rf }
            $hasC = ($fmt -band 0x20) -ne 0; $hasLO = ($fmt -band 0x10) -ne 0; $hasID = ($fmt -band 0x02) -ne 0; $hasN = ($fmt -band 0x0C) -ne 0
            $expect = 0x10 + $(if ($hasLO) { 8 } else { 4 }) + $(if ($hasC) { 8 } else { 0 }) + $(if ($hasID) { 4 } else { 0 }) + $(if ($hasN) { 4 } else { 0 }) + $(if ($fmt -eq 0x04) { 8 } else { 0 })
            if ($fhs -ne $expect) { throw "$label has an unexpected file header size (0x$('{0:X}' -f $fhs), expected 0x$('{0:X}' -f $expect))." }
            if (-not $hasN) { throw "$label has no file names." }
            $list = @()
            for ($i = 0; $i -lt $count; $i++) {
                $pos = 0x40 + $i * $fhs
                $e = @{ Index = $i; CompPos = $pos + 8; Size = (I64 $b ($pos + 8)); UncompPos = -1 }
                $p = $pos + 0x10
                if ($hasC) { $e.UncompPos = $p; $p += 8 }
                $e.OffPos = $p; $e.LongOff = $hasLO
                if ($hasLO) { $e.Offset = I64 $b $p; $p += 8 } else { $e.Offset = [long](U32 $b $p); $p += 4 }
                if ($hasID) { $p += 4 }
                $no = [int](U32 $b $p)
                if ($unicode) { $end = $no; while ($b[$end] -ne 0 -or $b[$end + 1] -ne 0) { $end += 2 }; $name = [Text.Encoding]::Unicode.GetString($b, $no, $end - $no) }
                else { $end = $no; while ($b[$end] -ne 0) { $end++ }; $name = [Text.Encoding]::ASCII.GetString($b, $no, $end - $no) }
                $e.Name = $name; $e.Short = ($name -split '[\\/]')[-1]
                $e.Data = Slice $b $e.Offset $e.Size
                $list += $e
            }
            return @{ Bytes = $b; Entries = $list }
        }

        function Build-Bnd($base, $replacements) {
            $b = $base.Bytes
            $start = ($base.Entries | ForEach-Object { $_.Offset } | Measure-Object -Minimum).Minimum
            $ms = New-Object IO.MemoryStream
            $head = Slice $b 0 $start
            $ms.Write($head, 0, $head.Length)
            foreach ($e in ($base.Entries | Sort-Object { $_.Offset })) {
                while ($ms.Length % 16 -ne 0) { $ms.WriteByte(0) }
                $data = $e.Data; $usize = $null
                if ($replacements.ContainsKey($e.Short)) { $data = $replacements[$e.Short].Data; $usize = $replacements[$e.Short].Uncomp }
                $off = $ms.Length
                $ms.Write($data, 0, $data.Length)
                $e.NewOffset = $off; $e.NewSize = $data.Length; $e.NewUncomp = $usize
            }
            $out = $ms.ToArray()
            foreach ($e in $base.Entries) {
                PutI64 $out $e.CompPos $e.NewSize
                if ($e.UncompPos -ge 0) {
                    $u = if ($null -ne $e.NewUncomp) { $e.NewUncomp } else { I64 $b $e.UncompPos }
                    PutI64 $out $e.UncompPos $u
                }
                if ($e.LongOff) { PutI64 $out $e.OffPos $e.NewOffset } else { PutU32 $out $e.OffPos ([uint32]$e.NewOffset) }
            }
            return ,$out
        }


        try {
            $poiText = Join-Path (Join-Path (Join-Path $pvSrc 'msg') 'engus') 'item_dlc01.msgbnd.dcx'
            $asText = Join-Path (Join-Path (Join-Path $modDir 'msg') 'engus') 'item_dlc01.msgbnd.dcx'
            if (-not (Test-Path -LiteralPath $poiText)) { throw 'PoI Variations has no English item text.' }
            Init-NrOodle
            $poiDcx = Read-Dcx $poiText; $poiB = Read-Bnd $poiDcx.Raw 'PoI Variations text'
            $asDcx = Read-Dcx $asText; $asB = Read-Bnd $asDcx.Raw 'Armament Scaling text'
            $repl = @{}
            foreach ($n in @('WeaponName.fmg', 'WeaponName_dlc01.fmg')) {
                $from = $asB.Entries | Where-Object { $_.Short -ieq $n } | Select-Object -First 1
                $to = $poiB.Entries | Where-Object { $_.Short -ieq $n } | Select-Object -First 1
                if (-not $from -or -not $to) { throw "$n is missing from one of the files." }
                $u = if ($from.UncompPos -ge 0) { I64 $asB.Bytes $from.UncompPos } else { $null }
                $repl[$to.Short] = @{ Data = $from.Data; Uncomp = $u }
            }
            $merged = Build-Bnd $poiB $repl
            $chk = Read-Bnd $merged 'Combined text'
            foreach ($e in $chk.Entries) {
                $want = if ($repl.ContainsKey($e.Short)) { $repl[$e.Short].Data } else { ($poiB.Entries | Where-Object { $_.Index -eq $e.Index }).Data }
                if (-not (SameBytes $e.Data $want)) { throw "Self-check failed on $($e.Short)." }
            }
            $comp = [NrOodle]::Compress($merged, $poiDcx.Level, $script:nrOodleV6)
            if (-not (SameBytes ([NrOodle]::Decompress($comp, $merged.Length)) $merged)) { throw 'Self-check failed after compressing.' }
            [byte[]]$hdr = Slice $poiDcx.Header 0 0x4C
            PutBE32 $hdr 0x1C ([uint32]$merged.Length)
            PutBE32 $hdr 0x20 ([uint32]$comp.Length)
            $outBytes = New-Object byte[] ($hdr.Length + $comp.Length)
            [Array]::Copy($hdr, 0, $outBytes, 0, $hdr.Length)
            [Array]::Copy($comp, 0, $outBytes, $hdr.Length, $comp.Length)
            [System.IO.File]::WriteAllBytes($asText, $outBytes)
            $textCombined = $true
            $tHash = [BitConverter]::ToString($sha.ComputeHash($outBytes)).Replace('-', '').Substring(0, 6).ToLower()
            Say "Combined relic details + weapon scaling into one text file [text $tHash]." Green
        } catch {
            Say "Couldn't combine the item text ($($_.Exception.Message)). Keeping weapon scaling text; relic details won't show for you." Yellow
        }
    }

    # ---- 5d. Personal overrides: files in "Overrides" go over everything else --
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
        if ($ovCount) { Say "Personal overrides added: $ovCount file(s) from Overrides." Green }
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
    [System.IO.File]::WriteAllText((Join-Path $mmvDir $launchName), ($toml -replace "`r?`n", "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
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
Log 'Starting game'
Invoke-Item -LiteralPath (Join-Path $here 'MMV_Seamless.me3')
'@
    $fnText = ${function:Get-GroupOdds}.ToString()
    $launcher = $launcher.Replace("`$log = Join-Path", "function Get-GroupOdds {$fnText}`n`$log = Join-Path")
    [System.IO.File]::WriteAllText((Join-Path $mmvDir $launcherName), ($launcher -replace "`r?`n", "`r`n"), (New-Object System.Text.UTF8Encoding($false)))

    # swap the new install into place, only now that everything above worked
    if (Test-Path -LiteralPath $final) { Remove-Item -LiteralPath $final -Recurse -Force }
    Move-Item -LiteralPath $mmvDir -Destination $final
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

    if ($IsWin) {
        $desk = [Environment]::GetFolderPath('Desktop')
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut((Join-Path $desk 'Nightreign (Modded).lnk'))
        $lnk.TargetPath = Join-Path $final $launcherName
        $lnk.WorkingDirectory = $final
        $lnk.WindowStyle = 7
        $lnk.Description = 'Nightreign with Seamless Co-op + More Map Variations'
        $lnk.Save()
        $slnk = $ws.CreateShortcut((Join-Path $desk 'Nightreign Mod Setup.lnk'))
        $slnk.TargetPath = Join-Path $root 'Setup Nightreign Mods.bat'
        $slnk.WorkingDirectory = $root
        $slnk.Description = 'Update the Nightreign mods (runs Setup)'
        $slnk.Save()
        Say 'OK: "Nightreign (Modded)" and "Nightreign Mod Setup" are on your desktop.' Green
    } else {
        Say 'Skipped (not Windows).' Yellow
    }

    # ---- Done ---------------------------------------------------------------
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
    if ($ovCount) { Write-Host "    Just for you (doesn't need to match): $ovCount override file(s)" -ForegroundColor DarkGray }
    $scLine = $scZip.BaseName
    if ($scVer) { $scLine += "   [nrsc.dll $scVer]" }
    Write-Host "    Seamless:      $scLine"
    if ($csZip) {
        $csLine = $csZip.BaseName
        if ($csHash) { $csLine += "   [settings $csHash]" }
        Write-Host "    Chance Setter: $csLine"
    }
    if ($asZip) {
        Write-Host ''
        $asNote = if ($textCombined) { ' + PoI relic details (combined)' } else { '' }
        Write-Host "  Just for you (doesn't need to match): Armament Scaling, $asStyle style$asNote" -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host '  Keep the .zip files in this folder. Setup needs them if you ever run it again.' -ForegroundColor DarkGray
}
catch {
    Fail $_.Exception.Message
}
