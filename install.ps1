#Requires -Version 7.2
<#
.SYNOPSIS
    Windows installer: PowerShell 7 profile, configs, Windows Terminal look, fonts.

.DESCRIPTION
    Idempotent.
    - Replaces Documents\PowerShell\Microsoft.PowerShell_profile.ps1 with a
      one-line stub that dot-sources powershell/ from this repo, backing up
      whatever was there first.
    - Writes commented ~/.pwsh.local.ps1 and ~/.gitconfig.local templates the
      first time; never overwrites ones that exist.
    - Links configs the way install.sh does on macOS: git/.gitconfig,
      git/.gitignore_global, ssh/config, windows/vscode-settings.json,
      windows/zed-settings.json, windows/bunfig.toml, windows/uv.toml.
      Existing files that differ are backed up to ~/.dotfiles-backups/ first;
      ssh/config.local and Zed's context_servers (tokens) are preserved.
    - Installs windows-terminal/dotfiles.json as a Windows Terminal fragment
      (VS Code Dark colours and SFMono on the PowerShell profile). Fragments
      add to settings.json without editing it; settings.json still wins.
    - Installs fonts/ for the current user if no SFMono font is present.

.EXAMPLE
    ./install.ps1           # profile, terminal fragment, fonts
    ./install.ps1 -Tools    # also install zoxide (and Terminal-Icons, opt-in in the profile)
    ./install.ps1 -Tune     # also turn off pwsh's telemetry and update check (~30 ms per start)
#>
[CmdletBinding()]
param([switch]$Tools, [switch]$Tune)

$ErrorActionPreference = 'Stop'

# Profile
$source = Join-Path $PSScriptRoot 'powershell\Microsoft.PowerShell_profile.ps1'
$target = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1'
$stub = @"
# Managed by $PSScriptRoot\install.ps1. Edit the repo copy, not this file.
. "$source"
"@

New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
if (Test-Path $target) {
    if ((Get-Content $target -Raw).Trim() -eq $stub.Trim()) {
        Write-Host "profile   already linked: $target"
    } else {
        $backup = "$target.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
        Move-Item $target $backup
        Write-Host "profile   backed up to $backup"
    }
}
if (-not (Test-Path $target)) {
    Set-Content -Path $target -Value $stub
    Write-Host "profile   linked: $target -> $source"
}

$local = Join-Path $HOME '.pwsh.local.ps1'
if (-not (Test-Path $local)) {
    Set-Content -Path $local -Value @'
# Machine-specific PowerShell settings. Loaded by the dotfiles profile, never committed.
# $ProfileMode is 'full' in an interactive terminal and 'lite' in scripts and agents.
#
# $env:PATH = "$HOME\bin;$env:PATH"
# $env:DEFAULT_USER = $env:USERNAME          # hide the ✝ segment, as on oh-my-zsh
# $ProfileIcons = $true                      # Terminal-Icons in ls (~0.5 s on the first ls)
'@
    Write-Host "local     template written: $local"
}

# Configs (same set install.sh links on macOS)
$backupDir = Join-Path $HOME '.dotfiles-backups'

function Read-RepoFile {
    param([Parameter(Mandatory)][string]$RelativePath)
    (Get-Content -LiteralPath (Join-Path $PSScriptRoot $RelativePath) -Raw).Replace("`r`n", "`n")
}

function Sync-Config {
    param(
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][string]$Target,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Content
    )
    $Content = $Content.Replace("`r`n", "`n")
    $dir = Split-Path -Path $Target -Parent
    if ($dir) { New-Item -ItemType Directory -Force $dir | Out-Null }

    if (Test-Path -LiteralPath $Target) {
        $current = (Get-Content -LiteralPath $Target -Raw -ErrorAction SilentlyContinue)
        if ($null -ne $current -and $current.Replace("`r`n", "`n") -ceq $Content) {
            Write-Host ("{0,-10} already linked: {1}" -f $Label, $Target)
            return
        }
        New-Item -ItemType Directory -Force $backupDir | Out-Null
        $backup = Join-Path $backupDir ("{0}-{1}-{2}" -f (Get-Date -Format 'yyyyMMdd-HHmmss'), $Label, (Split-Path $Target -Leaf))
        Copy-Item -LiteralPath $Target -Destination $backup -Force
        Write-Host ("{0,-10} backed up to {1}" -f $Label, $backup)
    }
    Set-Content -LiteralPath $Target -Value $Content -Encoding utf8NoBOM -NoNewline
    Write-Host ("{0,-10} linked: {1}" -f $Label, $Target)
}

# Returns the raw text of a top-level JSON object/array value (for preserving
# values we do not store in the repo, like Zed's token-bearing context_servers).
function Get-JsonBlock {
    param([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][string]$Key)
    $m = [regex]::Match($Text, '"' + [regex]::Escape($Key) + '"\s*:\s*')
    if (-not $m.Success) { return $null }
    $i = $m.Index + $m.Length
    if ($i -ge $Text.Length) { return $null }
    $open = $Text[$i]
    $close = if ($open -eq '{') { '}' } elseif ($open -eq '[') { ']' } else { return $null }
    $depth = 0; $inStr = $false; $esc = $false
    for ($j = $i; $j -lt $Text.Length; $j++) {
        $c = $Text[$j]
        if ($inStr) {
            if ($esc) { $esc = $false } elseif ($c -eq '\') { $esc = $true } elseif ($c -eq '"') { $inStr = $false }
            continue
        }
        if ($c -eq '"') { $inStr = $true }
        elseif ($c -eq $open) { $depth++ }
        elseif ($c -eq $close) {
            $depth--
            if ($depth -eq 0) { return $Text.Substring($i, $j - $i + 1) }
        }
    }
    return $null
}

Sync-Config 'gitconfig' (Join-Path $HOME '.gitconfig') (Read-RepoFile 'git\.gitconfig')
Sync-Config 'gitignore' (Join-Path $HOME '.gitignore_global') (Read-RepoFile 'git\.gitignore_global')

$gitLocal = Join-Path $HOME '.gitconfig.local'
if (-not (Test-Path $gitLocal)) {
    Set-Content -Path $gitLocal -Encoding utf8NoBOM -Value @'
# ~/.gitconfig.local - machine-specific Git settings. Never committed.
# Use the noreply address verified on your GitHub account.
[user]
    name = Your Name
    email = 0000000+you@users.noreply.github.com

# Windows: allow paths over 260 chars
[core]
    longpaths = true

[filter "lfs"]
    clean = git-lfs clean -- %f
    smudge = git-lfs smudge -- %f
    process = git-lfs filter-process
    required = true
'@
    Write-Host "gitlocal   template written: $gitLocal"
}

# ssh: keep machine hosts in config.local (untracked), then link the repo config
$sshDir = Join-Path $HOME '.ssh'
New-Item -ItemType Directory -Force $sshDir | Out-Null
$sshConfig = Join-Path $sshDir 'config'
$sshLocal = Join-Path $sshDir 'config.local'
if ((Test-Path $sshConfig) -and -not (Test-Path $sshLocal)) {
    $existing = Get-Content -LiteralPath $sshConfig -Raw
    if ($existing -notmatch '(?m)^\s*Include\s+~/.ssh/config\.local') {
        Set-Content -LiteralPath $sshLocal -Value $existing -Encoding utf8NoBOM -NoNewline
        Write-Host "ssh        moved machine hosts to $sshLocal"
    }
}
Sync-Config 'ssh' $sshConfig (Read-RepoFile 'ssh\config')
# ssh refuses to read keys/config with permissive Windows ACLs.
foreach ($f in @($sshConfig, $sshLocal)) {
    if (Test-Path -LiteralPath $f) { icacls $f /inheritance:r /grant:r "$($env:USERNAME):(F)" | Out-Null }
}

# VS Code: start from repo settings but keep the live chat.pluginLocations
# (absolute per-user plugin paths, never committed).
$vscodeTarget = Join-Path $env:APPDATA 'Code\User\settings.json'
$vscodeContent = Read-RepoFile 'windows\vscode-settings.json'
if (Test-Path $vscodeTarget) {
    $vscodeLive = Get-Content -LiteralPath $vscodeTarget -Raw
    $plugins = Get-JsonBlock -Text $vscodeLive -Key 'chat.pluginLocations'
    if ($plugins -and $vscodeContent -notmatch '"chat\.pluginLocations"') {
        $last = $vscodeContent.LastIndexOf('}')
        $head = $vscodeContent.Substring(0, $last).TrimEnd()
        if (-not $head.EndsWith(',')) { $head += ',' }
        $vscodeContent = $head + "`n    `"chat.pluginLocations`": " + $plugins + "`n}" + $vscodeContent.Substring($last + 1)
    }
}
Sync-Config 'vscode' $vscodeTarget $vscodeContent

# Zed: start from repo settings but keep the live context_servers (API tokens).
$zedTarget = Join-Path $env:APPDATA 'Zed\settings.json'
$zedContent = Read-RepoFile 'windows\zed-settings.json'
if (Test-Path $zedTarget) {
    $zedLive = Get-Content -LiteralPath $zedTarget -Raw
    $servers = Get-JsonBlock -Text $zedLive -Key 'context_servers'
    if ($servers -and $zedContent -notmatch '"context_servers"') {
        $last = $zedContent.LastIndexOf('}')
        $head = $zedContent.Substring(0, $last).TrimEnd()
        if (-not $head.EndsWith(',')) { $head += ',' }
        $zedContent = $head + "`n  `"context_servers`": " + $servers + "`n}" + $zedContent.Substring($last + 1)
    }
}
Sync-Config 'zed' $zedTarget $zedContent
Sync-Config 'bunfig' (Join-Path $HOME '.bunfig.toml') (Read-RepoFile 'windows\bunfig.toml')
Sync-Config 'uv' (Join-Path $env:APPDATA 'uv\uv.toml') (Read-RepoFile 'windows\uv.toml')

# Windows Terminal fragment
$fragmentDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal\Fragments\dotfiles'
New-Item -ItemType Directory -Force $fragmentDir | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'windows-terminal\dotfiles.json') $fragmentDir -Force
Write-Host "terminal  fragment installed: $fragmentDir (restart Windows Terminal)"

# Fonts, per user, only when no SFMono is installed
$fontKey = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
$installed = @((Get-ItemProperty $fontKey -ErrorAction Ignore).PSObject.Properties.Name) +
             @((Get-ItemProperty 'HKLM:\Software\Microsoft\Windows NT\CurrentVersion\Fonts').PSObject.Properties.Name)
if (-not ($installed -match 'SF ?Mono')) {
    $fontDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
    New-Item -ItemType Directory -Force $fontDir | Out-Null
    if (-not (Test-Path $fontKey)) { New-Item $fontKey -Force | Out-Null }
    foreach ($font in Get-ChildItem (Join-Path $PSScriptRoot 'fonts') -Filter *.otf) {
        $dest = Join-Path $fontDir $font.Name
        Copy-Item $font.FullName $dest -Force
        New-ItemProperty $fontKey -Name "$($font.BaseName) (OpenType)" -Value $dest -Force | Out-Null
    }
    Write-Host "fonts     SFMono installed for this user"
} else {
    Write-Host 'fonts     SFMono already installed'
}

if ($Tools) {
    winget install --id ajeetdsouza.zoxide --exact --source winget --accept-package-agreements --silent
    if (-not (Get-Module -ListAvailable Terminal-Icons)) {
        Install-Module Terminal-Icons -Scope CurrentUser -Repository PSGallery
    }
    Write-Host 'tools     installed'
}

if ($Tune) {
    # Read once at process start, so they only help as user environment variables.
    [Environment]::SetEnvironmentVariable('POWERSHELL_TELEMETRY_OPTOUT', '1', 'User')
    [Environment]::SetEnvironmentVariable('POWERSHELL_UPDATECHECK', 'Off', 'User')
    Write-Host 'tune      telemetry and update check off (user environment; new terminals pick it up)'
}

Write-Host 'done      open a new terminal.'
