#Requires -Version 7.2
<#
.SYNOPSIS
    Audit (and optionally tidy) a Windows dev machine to stay as clean as the macOS setup.

.DESCRIPTION
    Read-only by default. Prints dead/duplicate PATH entries, stray home/root
    items, empty folders, startup entries, and tool-parity checks.

    -FixPath backs up the current User (and, if elevated, Machine) PATH to
    ~/.dotfiles-backups/ before removing entries that don't exist on disk or
    are duplicates.

.EXAMPLE
    ./scripts/windows-doctor.ps1            # read-only report
    ./scripts/windows-doctor.ps1 -FixPath   # back up and prune dead/duplicate PATH entries
#>
[CmdletBinding()]
param(
    [switch]$FixPath
)

$ErrorActionPreference = 'Stop'

function Test-IsElevated {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).
        IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-PathReport {
    param([Parameter(Mandatory)][ValidateSet('User', 'Machine')][string]$Scope)

    $raw = [Environment]::GetEnvironmentVariable('Path', $Scope)
    $entries = @($raw -split ';' | Where-Object { $_ -ne '' })
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $keep = [Collections.Generic.List[string]]::new()
    $issues = [Collections.Generic.List[pscustomobject]]::new()

    for ($i = 0; $i -lt $entries.Count; $i++) {
        $entry = $entries[$i]
        $norm = $entry.TrimEnd('\')
        $exists = Test-Path -LiteralPath $entry
        $isDup = -not $seen.Add($norm)

        if (-not $exists -or $isDup) {
            $reason = if (-not $exists -and $isDup) { 'DEAD+DUP' } elseif (-not $exists) { 'DEAD' } else { 'DUP' }
            $issues.Add([pscustomobject]@{ Index = $i + 1; Reason = $reason; Entry = $entry })
        } else {
            $keep.Add($entry)
        }
    }

    [pscustomobject]@{
        Scope   = $Scope
        Raw     = $raw
        Total   = $entries.Count
        Keep    = $keep
        Issues  = $issues
    }
}

$elevated = Test-IsElevated
$backupDir = Join-Path $HOME '.dotfiles-backups'

Write-Host "`n=== PATH ===" -ForegroundColor Cyan
foreach ($scope in 'Machine', 'User') {
    $report = Get-PathReport -Scope $scope
    Write-Host ("{0,-7} {1} entries, {2} dead/dup" -f $scope, $report.Total, $report.Issues.Count)
    foreach ($issue in $report.Issues) {
        Write-Host ("  [{0,2}] {1,-8} {2}" -f $issue.Index, $issue.Reason, $issue.Entry) -ForegroundColor Yellow
    }

    if ($FixPath -and $report.Issues.Count -gt 0) {
        if ($scope -eq 'Machine' -and -not $elevated) {
            Write-Host '  skipped Machine PATH (run from an elevated PowerShell to fix)' -ForegroundColor DarkGray
            continue
        }
        New-Item -ItemType Directory -Force $backupDir | Out-Null
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $backupFile = Join-Path $backupDir "path-$($scope.ToLowerInvariant())-$stamp.txt"
        Set-Content -Path $backupFile -Value $report.Raw -Encoding utf8
        $newPath = $report.Keep -join ';'
        [Environment]::SetEnvironmentVariable('Path', $newPath, $scope)
        Write-Host "  backed up to $backupFile" -ForegroundColor Green
        Write-Host ("  updated {0} PATH: {1} -> {2} entries" -f $scope, $report.Total, $report.Keep.Count) -ForegroundColor Green
    }
}

Write-Host "`n=== Stray files in ~ ===" -ForegroundColor Cyan
$homeIgnore = @(
    '.claude.json', '.claude.json.backup', '.gitconfig', '.gitconfig.local',
    '.gitignore_global', '.bunfig.toml', '.npmrc', '.pwsh.local.ps1',
    '.profile', '.node_repl_history', 'cobalt2.omp.json',
    'skills-lock.json', 'ntuser.ini', 'CLEANUP-CHECKLIST.md'
)
$strayFiles = Get-ChildItem -LiteralPath $HOME -File -Force -ErrorAction SilentlyContinue |
    Where-Object {
        $_.Name -notlike 'NTUSER.DAT*' -and
        $_.Name -notlike 'ntuser.dat*' -and
        $_.Name -notmatch '^\.[0-9A-F]{8}-' -and
        $homeIgnore -notcontains $_.Name
    }
if ($strayFiles) {
    $strayFiles | Sort-Object Name | ForEach-Object {
        Write-Host ("  {0,-42} {1,8:N1} KB" -f $_.Name, ($_.Length / 1KB)) -ForegroundColor Yellow
    }
} else {
    Write-Host '  clean' -ForegroundColor Green
}

Write-Host "`n=== Empty directories in ~ ===" -ForegroundColor Cyan
$emptyDirs = Get-ChildItem -LiteralPath $HOME -Directory -ErrorAction SilentlyContinue |
    Where-Object {
        $_.Name -notin @('Contacts', 'Favorites', 'Links', 'Music', 'OneDrive', 'Saved Games', 'Searches', 'Videos', 'Pictures', 'Documents', 'Downloads', 'Desktop') -and
        @(Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue).Count -eq 0
    }
if ($emptyDirs) {
    $emptyDirs | ForEach-Object { Write-Host "  $($_.Name)" -ForegroundColor Yellow }
} else {
    Write-Host '  clean' -ForegroundColor Green
}

Write-Host "`n=== Non-standard C:\ root directories ===" -ForegroundColor Cyan
$stdRoot = @(
    '$Recycle.Bin', '$WinREAgent', 'Config.Msi', 'Documents and Settings', 'inetpub',
    'Intel', 'Mount', 'PerfLogs', 'Program Files', 'Program Files (x86)', 'ProgramData',
    'Recovery', 'System Volume Information', 'Users', 'Windows', 'XboxGames'
)
$strayRoot = Get-ChildItem -LiteralPath 'C:\' -Directory -Force -ErrorAction SilentlyContinue |
    Where-Object { $stdRoot -notcontains $_.Name }
if ($strayRoot) {
    $strayRoot | Sort-Object Name | ForEach-Object {
        $count = @(Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue).Count
        Write-Host ("  {0,-20} ({1} top-level items)" -f $_.FullName, $count) -ForegroundColor Yellow
    }
} else {
    Write-Host '  clean' -ForegroundColor Green
}

Write-Host "`n=== Startup entries (HKCU\Run) ===" -ForegroundColor Cyan
$run = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue
if ($run) {
    $names = @($run.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' } | Select-Object -ExpandProperty Name)
    Write-Host "  $($names.Count) entries: $($names -join ', ')"
}

Write-Host "`n=== Tool parity ===" -ForegroundColor Cyan
foreach ($pair in @(
    @{ Group = 'pkg';     Tools = @('winget', 'choco', 'scoop') },
    @{ Group = 'node';    Tools = @('fnm', 'nvm', 'pnpm', 'bun') },
    @{ Group = 'python';  Tools = @('uv', 'python', 'conda') },
    @{ Group = 'editors'; Tools = @('code', 'zed', 'cursor', 'windsurf') }
)) {
    $found = @($pair.Tools | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue })
    $color = if ($found.Count -gt 1 -and $pair.Group -in @('pkg', 'editors')) { 'Yellow' } else { 'Gray' }
    Write-Host ("  {0,-8} {1}" -f $pair.Group, ($found -join ', ')) -ForegroundColor $color
}
Write-Host ''
