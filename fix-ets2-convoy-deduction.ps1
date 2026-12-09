<#
  ETS2 / ATS  -  "money got deducted after a Convoy session" recovery helper  (v1.0)

  What happened (short version):
    The game writes a backup save named  save\multiplayer_backup*  at the moment
    you join a Convoy session, so a session that ruins your money/damage can be
    rolled back.  This script finds the newest of those backups and copies it
    into a NEW, clearly named save slot you can load from the in-game
    "Load game" list.

  What this script does (it never deletes and never overwrites anything):
    0. checks that the game and Steam are closed
    1. locates the ETS2 (and ATS) profile folders - local Documents + Steam Cloud
    2. makes a timestamped safety copy of those folders (put on your Desktop)
    3. lists every Convoy backup save (multiplayer_backup*), newest first
    4. copies the newest one into a new save slot  "convoy_recovery"
    5. prints exactly what to do inside the game

  How to run (normal user, no admin needed):
    right click this file -> "Run with PowerShell"
    or:  powershell -ExecutionPolicy Bypass -File ".\fix-ets2-convoy-deduction.ps1"

  Optional switches:
    -ProfileId <profile folder name>
    -Ets2Home  "<path to>\Euro Truck Simulator 2"
    -SteamRoot "<path to>\Steam"
    -BackupRoot "<path for the safety copy>"
    -Force              continue even if Steam is still running (not recommended)
#>

[CmdletBinding()]
param(
    [string] $ProfileId  = '',
    [string] $Ets2Home   = '',
    [string] $SteamRoot  = '',
    [string] $BackupRoot = '',
    [switch] $Force
)

$ErrorActionPreference = 'Stop'

function Say  ([string]$m) { Write-Host $m }
function Head ([string]$m) { Write-Host ''; Write-Host ('=== ' + $m + ' ===') }

# --------------------------------------------------------------------------
# 0. make sure nothing is locking / syncing the files
# --------------------------------------------------------------------------
Head 'Step 0 - check running programs'

$gameProcs = @(Get-Process -Name 'eurotrucks2', 'eurotrucks2_64', 'amtrucks', 'amtrucks_64' -ErrorAction SilentlyContinue)
if ($gameProcs.Count -gt 0) {
    Say 'The game is still running. Quit ETS2/ATS completely (back to desktop), then run this script again.'
    exit 1
}

$steamProcs = @(Get-Process -Name 'steam', 'steamwebhelper' -ErrorAction SilentlyContinue)
if ($steamProcs.Count -gt 0 -and -not $Force) {
    Say 'Steam is still running.'
    Say 'Please exit Steam first (tray icon -> Exit), so Steam Cloud cannot overwrite'
    Say 'the files while we work on them. If you really want to continue anyway: add -Force'
    exit 1
}
Say 'OK - no game / Steam process is holding the files.'

# --------------------------------------------------------------------------
# 1. locate the game documents folders
# --------------------------------------------------------------------------
Head 'Step 1 - locate the ETS2 documents folder'

function Test-GameHome([string]$path) {
    if ([string]::IsNullOrWhiteSpace($path)) { return $false }
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    if (Test-Path -LiteralPath (Join-Path $path 'steam_profiles')) { return $true }
    if (Test-Path -LiteralPath (Join-Path $path 'profiles'))       { return $true }
    return $false
}

$homeCandidates = New-Object System.Collections.Generic.List[string]
if ($Ets2Home) { $homeCandidates.Add($Ets2Home) }
if ($env:USERPROFILE) {
    $homeCandidates.Add((Join-Path $env:USERPROFILE 'Documents\Euro Truck Simulator 2'))
    $homeCandidates.Add((Join-Path $env:USERPROFILE 'OneDrive\Documents\Euro Truck Simulator 2'))
}
foreach ($drive in @('C', 'D', 'E', 'F', 'G', 'H')) {
    $homeCandidates.Add(($drive + ':\Documents\Euro Truck Simulator 2'))
    $homeCandidates.Add(($drive + ':\OneDrive\Documents\Euro Truck Simulator 2'))
}

$gameHomes = @()
foreach ($cand in $homeCandidates) {
    if (Test-GameHome $cand) {
        $full = (Resolve-Path -LiteralPath $cand).Path
        if ($gameHomes -notcontains $full) { $gameHomes += $full }
    }
}
if ($gameHomes.Count -eq 0) {
    Say 'Could not find your ETS2 documents folder automatically.'
    Say 'Run the script again and tell it where it is, for example:'
    Say '  .\fix-ets2-convoy-deduction.ps1 -Ets2Home "C:\Users\<you>\Documents\Euro Truck Simulator 2"'
    exit 1
}
foreach ($h in $gameHomes) { Say ('game folder : ' + $h) }

# --------------------------------------------------------------------------
# 2. collect every profile folder (local + Steam Cloud) and back them up
# --------------------------------------------------------------------------
Head 'Step 2 - collect profile folders'

$steamRoots = New-Object System.Collections.Generic.List[string]
if ($SteamRoot) { $steamRoots.Add($SteamRoot) }
foreach ($regPath in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam')) {
    try {
        $props = Get-ItemProperty -Path $regPath -ErrorAction Stop
        foreach ($name in @('SteamPath', 'InstallPath')) {
            $value = $props.$name
            if ($value) { $steamRoots.Add($value) }
        }
    } catch { }
}
foreach ($p in @('C:\Program Files (x86)\Steam', 'C:\Program Files\Steam',
                 'D:\steam', 'D:\Steam', 'E:\steam', 'E:\Steam', 'F:\steam', 'G:\steam')) {
    $steamRoots.Add($p)
}

$appIds = @('227300', '270880')   # 227300 = ETS2, 270880 = ATS

$profileDirs = @()
foreach ($gameHome in $gameHomes) {
    foreach ($sub in @('steam_profiles', 'profiles')) {
        $root = Join-Path $gameHome $sub
        if (Test-Path -LiteralPath $root) {
            foreach ($d in (Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue)) {
                $profileDirs += $d.FullName
            }
        }
    }
}

$cloudRoots = @()
foreach ($sr in ($steamRoots | Select-Object -Unique)) {
    $userdata = Join-Path $sr 'userdata'
    if (-not (Test-Path -LiteralPath $userdata)) { continue }
    foreach ($u in (Get-ChildItem -LiteralPath $userdata -Directory -ErrorAction SilentlyContinue)) {
        foreach ($appId in $appIds) {
            $remoteProfiles = Join-Path $u.FullName ($appId + '\remote\profiles')
            if (Test-Path -LiteralPath $remoteProfiles) {
                $cloudRoots += $remoteProfiles
                foreach ($d in (Get-ChildItem -LiteralPath $remoteProfiles -Directory -ErrorAction SilentlyContinue)) {
                    $profileDirs += $d.FullName
                }
            }
        }
    }
}

if ($ProfileId) {
    $filtered = @()
    foreach ($p in $profileDirs) {
        if ((Split-Path -Leaf $p) -eq $ProfileId) { $filtered += $p }
    }
    $profileDirs = $filtered
}

$profileDirs = @($profileDirs | Select-Object -Unique)
if ($profileDirs.Count -eq 0) {
    Say 'No profile folder found (looked in local steam_profiles / profiles and in Steam Cloud).'
    exit 1
}
foreach ($p in $profileDirs) {
    $hasSave = Test-Path -LiteralPath (Join-Path $p 'save')
    Say ('profile dir  : ' + $p + $(if ($hasSave) { '   [has save folder]' } else { '   [no save folder]' }))
}

# ---- safety backup (copy only) -------------------------------------------
Head 'Step 3 - safety backup'

if (-not $BackupRoot) {
    $desktop = [Environment]::GetFolderPath('Desktop')
    if ([string]::IsNullOrWhiteSpace($desktop)) { $desktop = $env:USERPROFILE }
    $BackupRoot = Join-Path $desktop ('ets2-profile-backup-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
}
if (-not (Test-Path -LiteralPath $BackupRoot)) {
    New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null
}
Say ('backup folder: ' + $BackupRoot)

$backupPairs = @()
foreach ($gameHome in $gameHomes) {
    foreach ($sub in @('steam_profiles', 'profiles')) {
        $root = Join-Path $gameHome $sub
        if (Test-Path -LiteralPath $root) {
            foreach ($d in (Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue)) {
                $backupPairs += [pscustomobject]@{
                    Source = $d.FullName
                    Name   = ('local-' + $sub + '-' + (Split-Path -Leaf $gameHome) + '-' + $d.Name)
                }
            }
        }
    }
    # keep the game's own version backups too (e.g. steam_profiles(1.61.1.1s).bak)
    foreach ($d in (Get-ChildItem -LiteralPath $gameHome -Directory -ErrorAction SilentlyContinue)) {
        if ($d.Name -like 'steam_profiles(*' -or $d.Name -like 'profiles(*') {
            $backupPairs += [pscustomobject]@{
                Source = $d.FullName
                Name   = ('local-versionbak-' + $d.Name)
            }
        }
    }
}
foreach ($cr in ($cloudRoots | Select-Object -Unique)) {
    $cloudAppId = Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $cr))          # 227300 / 270880
    $cloudUser  = Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $cr)))  # steam id
    $backupPairs += [pscustomobject]@{
        Source = $cr
        Name   = ('steamcloud-' + $cloudUser + '-' + $cloudAppId + '-remote')
    }
}

$backupPairs = @($backupPairs | Sort-Object Name -Unique)
foreach ($pair in $backupPairs) {
    $dest = Join-Path $BackupRoot $pair.Name
    if (Test-Path -LiteralPath $dest) { continue }
    Say ('copying: ' + $pair.Source)
    Copy-Item -LiteralPath $pair.Source -Destination $dest -Recurse -Force
}
Say 'safety backup finished (nothing was deleted or moved).'

# --------------------------------------------------------------------------
# 4. find the Convoy backups ("multiplayer_backup*")
# --------------------------------------------------------------------------
Head 'Step 4 - Convoy backup saves found'

$convoySaves = @()
foreach ($pd in $profileDirs) {
    $saveDir = Join-Path $pd 'save'
    if (-not (Test-Path -LiteralPath $saveDir)) { continue }
    foreach ($d in (Get-ChildItem -LiteralPath $saveDir -Directory -ErrorAction SilentlyContinue)) {
        if ($d.Name -notlike 'multiplayer_backup*') { continue }
        $gameSii = Join-Path $d.FullName 'game.sii'
        if (-not (Test-Path -LiteralPath $gameSii)) { continue }
        $convoySaves += [pscustomobject]@{
            ProfileDir = $pd
            Folder     = $d.FullName
            Name       = $d.Name
            Time       = (Get-Item -LiteralPath $gameSii).LastWriteTime
        }
    }
}

if ($convoySaves.Count -eq 0) {
    Say 'No "multiplayer_backup*" save found.'
    Say 'That means the game never stored a pre-session backup for this profile,'
    Say 'so the only way back is an older save from the in-game "Load game" list,'
    Say 'or a manual savegame edit.'
    exit 1
}

$sorted = @($convoySaves | Sort-Object Time -Descending)
foreach ($s in $sorted) {
    Say ($s.Time.ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $s.Folder)
}
$pick = $sorted[0]
Say ''
Say ('newest (this is the one made just before the session you want to undo):')
Say ('  ' + $pick.Folder + '   ' + $pick.Time.ToString('yyyy-MM-dd HH:mm:ss'))

# --------------------------------------------------------------------------
# 5. copy it into a fresh, clearly named save slot
# --------------------------------------------------------------------------
Head 'Step 5 - create a loadable save from that backup'

function Set-SaveName([string]$infoPath, [string]$newName) {
    if (-not (Test-Path -LiteralPath $infoPath)) { return $false }
    try {
        $bytes = [System.IO.File]::ReadAllBytes($infoPath)
        foreach ($b in $bytes) { if ($b -eq 0) { return $false } }   # real binary / encrypted -> leave alone
        $text = [System.Text.Encoding]::UTF8.GetString($bytes)
        if ($text -notmatch 'save_name') { return $false }
        $updated = [regex]::Replace($text, '(save_name\s*:\s*")[^"]*(")', ('${1}' + $newName + '${2}'))
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($infoPath, $updated, $utf8NoBom)
        return $true
    } catch {
        return $false
    }
}

$created = @()
foreach ($pd in ($profileDirs | Select-Object -Unique)) {
    $saveDir = Join-Path $pd 'save'
    if (-not (Test-Path -LiteralPath $saveDir)) { continue }
    # only touch profile folders that really hold saves
    $hasAnySave = $false
    foreach ($d in (Get-ChildItem -LiteralPath $saveDir -Directory -ErrorAction SilentlyContinue)) {
        if (Test-Path -LiteralPath (Join-Path $d.FullName 'game.sii')) { $hasAnySave = $true; break }
    }
    if (-not $hasAnySave) { continue }

    $target = Join-Path $saveDir 'convoy_recovery'
    $n = 1
    while (Test-Path -LiteralPath $target) {
        $n++
        $target = Join-Path $saveDir ('convoy_recovery_' + $n)
    }
    Copy-Item -LiteralPath $pick.Folder -Destination $target -Recurse -Force
    $renamed = Set-SaveName (Join-Path $target 'info.sii') 'convoy recovery (before session)'
    $created += $target
    Say ('created save : ' + $target + $(if ($renamed) { '   [display name set]' } else { '   [display name left as is]' }))
}

if ($created.Count -eq 0) {
    Say 'Nothing was created - no profile folder with a usable save folder was found.'
    exit 1
}

# --------------------------------------------------------------------------
# summary
# --------------------------------------------------------------------------
Head 'Done - what to do now'
Say '1. Start the game and open the profile.'
Say '2. Load game  ->  look for the save "convoy recovery (before session)"'
Say '   (or the save named "multiplayer_backup_1" / "multiplayer_backup").'
Say '3. Check your money. If it is back, just keep playing - the game will save'
Say '   into your normal slots again.'
Say ''
Say 'Notes:'
Say ' * Nothing was deleted or overwritten. The restore rolls back money, damage'
Say '   and the loan state to the moment right before that Convoy session.'
Say ' * If Steam asks about a cloud conflict on the next start, keep the CLOUD'
Say '   (download) version.'
Say ' * Do not drive this profile in Convoy again while it still has that modded'
Say '   loan - the session economy will charge the instalments again.'
Say ''
Say ('safety backup : ' + $BackupRoot)
Say ('backup source : ' + $pick.Folder)
foreach ($c in $created) { Say ('new save      : ' + $c) }
