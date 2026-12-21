#  Usage examples:
# Fast safe cleanup (node + python, no lock files):
# .\clean-workspace.ps1 -Profiles all

# Aggressive cleanup including lock files:
# .\clean-workspace.ps1 -Profiles all -IncludeLockFiles

# Max throughput on strong hardware:
# .\clean-workspace.ps1 -Profiles all -ThrottleLimit 96

# Preview before deleting:
# .\clean-workspace.ps1 -Profiles all -WhatIf

# Verbose logging (detailed phase + target activity):
# .\clean-workspace.ps1 -Profiles all -Verbose

[CmdletBinding()]
param(
  [ValidateSet("node", "python", "all")]
  [string[]]$Profiles = @("all"),

  [switch]$IncludeLockFiles,

  [int]$ThrottleLimit = [Math]::Min([Environment]::ProcessorCount * 4, 128),

  [switch]$WhatIf
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Write-Verbose ("Starting cleanup in: " + (Get-Location).Path)
Write-Verbose ("Requested profiles: " + ($Profiles -join ", "))
Write-Verbose ("Include lock files: " + [bool]$IncludeLockFiles)
Write-Verbose ("Throttle limit: " + $ThrottleLimit)
Write-Verbose ("WhatIf: " + [bool]$WhatIf)

# Data-driven cleanup modules (easy to extend)
$CleanupModules = @{
  node = @{
    Dirs  = @(
      "node_modules",
      ".pnpm-store",
      ".yarn",
      ".turbo",
      ".vite",
      ".next",
      ".nuxt",
      ".svelte-kit",
      ".cache"
    )
    Files = @(
      "package-lock.json",
      "pnpm-lock.yaml",
      "yarn.lock",
      "bun.lockb",
      "npm-shrinkwrap.json"
    )
  }
  python = @{
    Dirs  = @(
      ".venv",
      "venv",
      "env",
      "__pycache__",
      ".pytest_cache",
      ".mypy_cache",
      ".ruff_cache",
      ".tox",
      ".nox",
      ".hypothesis"
    )
    Files = @(
      "poetry.lock",
      "Pipfile.lock"
    )
  }
}

function Resolve-ActiveProfiles {
  param([string[]]$Requested)

  Write-Verbose ("Resolving active profiles from: " + ($Requested -join ", "))

  if ($Requested -contains "all") {
    Write-Verbose "Profile 'all' selected. Expanding to: node, python"
    return @("node", "python")
  }

  $resolved = @()
  foreach ($p in $Requested) {
    if ($CleanupModules.ContainsKey($p)) {
      $resolved += $p
    }
  }

  $resolved = $resolved | Select-Object -Unique
  if ($resolved.Count -eq 0) {
    throw "No valid profiles selected."
  }

  Write-Verbose ("Resolved profiles: " + ($resolved -join ", "))
  return $resolved
}

function Get-TargetNames {
  param(
    [string[]]$ActiveProfiles,
    [bool]$IncludeLocks
  )

    Write-Verbose ("Building target name sets from profiles: " + ($ActiveProfiles -join ", "))
    Write-Verbose ("Lock file matching enabled: " + $IncludeLocks)

  $dirNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  $fileNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

  foreach ($profile in $ActiveProfiles) {
    foreach ($d in $CleanupModules[$profile].Dirs) {
      [void]$dirNames.Add($d)
    }

    if ($IncludeLocks) {
      foreach ($f in $CleanupModules[$profile].Files) {
        [void]$fileNames.Add($f)
      }
    }
  }

  Write-Verbose ("Directory names to match (" + $dirNames.Count + "): " + (($dirNames | Sort-Object) -join ", "))
  if ($fileNames.Count -gt 0) {
    Write-Verbose ("File names to match (" + $fileNames.Count + "): " + (($fileNames | Sort-Object) -join ", "))
  }
  else {
    Write-Verbose "No file names selected for matching."
  }

  return @{
    DirNames  = $dirNames
    FileNames = $fileNames
  }
}

function Get-CleanupTargets {
  param(
    [System.Collections.Generic.HashSet[string]]$DirNames,
    [System.Collections.Generic.HashSet[string]]$FileNames
  )

    $scanSw = [System.Diagnostics.Stopwatch]::StartNew()
    Write-Verbose "Scanning workspace recursively to discover cleanup candidates..."

  # Single pass recursion, then filter in-memory for speed and less overhead.
  $all = Get-ChildItem -Path . -Recurse -Force -ErrorAction SilentlyContinue
    Write-Verbose ("Filesystem scan complete. Items inspected: " + $all.Count)

  $dirs = $all |
    Where-Object { $_.PSIsContainer -and $DirNames.Contains($_.Name) } |
    Select-Object -ExpandProperty FullName

    $dirCount = @($dirs).Count
    Write-Verbose ("Matching directories before dedupe: " + $dirCount)

  $files = @()
  if ($FileNames.Count -gt 0) {
    $files = $all |
      Where-Object { -not $_.PSIsContainer -and $FileNames.Contains($_.Name) } |
      Select-Object -ExpandProperty FullName
  }

    $fileCount = @($files).Count
    Write-Verbose ("Matching files before dedupe: " + $fileCount)

  $dirTargets = $dirs | Select-Object -Unique
  $fileTargets = $files | Select-Object -Unique

    Write-Verbose ("Unique directory targets: " + @($dirTargets).Count)
    Write-Verbose ("Unique file targets: " + @($fileTargets).Count)

  # Prune nested directories when parent is already targeted.
  # This reduces contention and redundant work in parallel deletion.
  $prunedDirs = New-Object System.Collections.Generic.List[string]
  $sortedDirs = $dirTargets | Sort-Object Length

  foreach ($candidate in $sortedDirs) {
    $isChildOfKept = $false
    foreach ($kept in $prunedDirs) {
      if ($candidate.StartsWith($kept + [IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
        $isChildOfKept = $true
        break
      }
    }

    if (-not $isChildOfKept) {
      [void]$prunedDirs.Add($candidate)
    }
  }

  # Remove files that are inside directories we are already deleting.
  $prunedFiles = $fileTargets | Where-Object {
    $filePath = $_
    -not ($prunedDirs | Where-Object {
      $filePath.StartsWith($_ + [IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)
    })
  }

  # Directories first (deepest first for safety), then files.
  $finalDirs = $prunedDirs | Sort-Object Length -Descending
  $finalFiles = $prunedFiles | Sort-Object Length -Descending

  Write-Verbose ("Pruned directory targets: " + @($finalDirs).Count)
  Write-Verbose ("Pruned file targets: " + @($finalFiles).Count)

  $scanSw.Stop()
  Write-Verbose ("Target discovery finished in " + $scanSw.Elapsed.ToString("hh\:mm\:ss"))

  return @($finalDirs + $finalFiles)
}

function Remove-TargetsParallel {
  param(
    [string[]]$Targets,
    [int]$Limit,
    [switch]$DryRun
  )

    Write-Verbose "Starting parallel cleanup phase."

  $total = $Targets.Count
  if ($total -eq 0) {
    Write-Host "No cleanup targets found."
      Write-Verbose "Cleanup phase exited early because there were no targets."
    return
  }

  Write-Host ("Targets found: " + $total)
  Write-Host ("ThrottleLimit: " + $Limit)
  Write-Host ("WhatIf: " + [bool]$DryRun)

    Write-Verbose "Target list prepared."
    if ($total -le 200) {
      foreach ($target in $Targets) {
        Write-Verbose ("Target: " + $target)
      }
    }
    else {
      Write-Verbose "Target count is large. Showing first 200 targets in verbose output."
      $Targets | Select-Object -First 200 | ForEach-Object { Write-Verbose ("Target: " + $_) }
    }

  if ($DryRun) {
      Write-Verbose "Dry-run mode enabled. No items will be deleted."
    $Targets | ForEach-Object { Write-Host ("[WhatIf] " + $_) }
    return
  }

  $metrics = [System.Collections.Concurrent.ConcurrentDictionary[string, int]]::new()
  $null = $metrics.TryAdd("completed", 0)
  $null = $metrics.TryAdd("deleted", 0)
  $null = $metrics.TryAdd("failed", 0)

  $failures = [System.Collections.Concurrent.ConcurrentBag[string]]::new()
  $collectVerboseEvents = $VerbosePreference -eq "Continue"
  $maxVerboseEvents = 5000
  $verboseEvents = [System.Collections.Concurrent.ConcurrentBag[string]]::new()
  $verboseCounters = [System.Collections.Concurrent.ConcurrentDictionary[string, int]]::new()
  $null = $verboseCounters.TryAdd("logged", 0)
  $null = $verboseCounters.TryAdd("dropped", 0)
  $sw = [System.Diagnostics.Stopwatch]::StartNew()

  $job = $Targets | ForEach-Object -Parallel {
    param($path)

    $metricsRef = $using:metrics
    $failuresRef = $using:failures
    $collectVerboseLocal = $using:collectVerboseEvents
    $eventsRef = $using:verboseEvents
    $verboseCountersRef = $using:verboseCounters
    $maxVerboseRef = $using:maxVerboseEvents

    try {
      if (Test-Path -LiteralPath $path) {
        if ($collectVerboseLocal) {
          $eventIndex = $verboseCountersRef.AddOrUpdate("logged", 1, { param($k, $v) $v + 1 })
          if ($eventIndex -le $maxVerboseRef) {
            $eventsRef.Add("DELETE_START :: " + $path)
          }
          else {
            $null = $verboseCountersRef.AddOrUpdate("dropped", 1, { param($k, $v) $v + 1 })
          }
        }

        Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction Stop -ProgressAction SilentlyContinue
        $null = $metricsRef.AddOrUpdate("deleted", 1, { param($k, $v) $v + 1 })

        if ($collectVerboseLocal) {
          $eventIndex = $verboseCountersRef.AddOrUpdate("logged", 1, { param($k, $v) $v + 1 })
          if ($eventIndex -le $maxVerboseRef) {
            $eventsRef.Add("DELETE_OK :: " + $path)
          }
          else {
            $null = $verboseCountersRef.AddOrUpdate("dropped", 1, { param($k, $v) $v + 1 })
          }
        }
      }
      else {
        if ($collectVerboseLocal) {
          $eventIndex = $verboseCountersRef.AddOrUpdate("logged", 1, { param($k, $v) $v + 1 })
          if ($eventIndex -le $maxVerboseRef) {
            $eventsRef.Add("SKIP_MISSING :: " + $path)
          }
          else {
            $null = $verboseCountersRef.AddOrUpdate("dropped", 1, { param($k, $v) $v + 1 })
          }
        }
      }
    }
    catch {
      $msg = $path + " :: " + $_.Exception.Message
      $failuresRef.Add($msg)
      $null = $metricsRef.AddOrUpdate("failed", 1, { param($k, $v) $v + 1 })

      if ($collectVerboseLocal) {
        $eventIndex = $verboseCountersRef.AddOrUpdate("logged", 1, { param($k, $v) $v + 1 })
        if ($eventIndex -le $maxVerboseRef) {
          $eventsRef.Add("DELETE_FAIL :: " + $msg)
        }
        else {
          $null = $verboseCountersRef.AddOrUpdate("dropped", 1, { param($k, $v) $v + 1 })
        }
      }
    }
    finally {
      $null = $metricsRef.AddOrUpdate("completed", 1, { param($k, $v) $v + 1 })
    }
  } -ThrottleLimit $Limit -AsJob

  # Global progress loop while workers run.
  while ($job.State -eq "Running" -or $job.State -eq "NotStarted") {
    $done = $metrics["completed"]
    $deleted = $metrics["deleted"]
    $failed = $metrics["failed"]

    $pct = if ($total -gt 0) { [int](($done / $total) * 100) } else { 100 }

    $elapsedSec = [Math]::Max($sw.Elapsed.TotalSeconds, 0.1)
    $rate = $done / $elapsedSec
    $remaining = [Math]::Max($total - $done, 0)
    $etaSec = if ($rate -gt 0) { [int]($remaining / $rate) } else { 0 }

    $status = "Done $done/$total | Deleted $deleted | Failed $failed | ETA ${etaSec}s"
    Write-Progress -Id 1 -Activity "Cleaning workspace (parallel)" -Status $status -PercentComplete $pct

    Start-Sleep -Milliseconds 200
  }

  # Ensure completion and surface any stream output.
  Write-Verbose "Waiting for parallel deletion job to complete..."
  Receive-Job -Job $job -Wait -AutoRemoveJob | Out-Null
  Write-Progress -Id 1 -Activity "Cleaning workspace (parallel)" -Completed
  $sw.Stop()

  if ($collectVerboseEvents) {
    Write-Verbose ("Per-target verbose events (up to " + $maxVerboseEvents + "):")
    foreach ($evt in ($verboseEvents.ToArray() | Sort-Object)) {
      Write-Verbose $evt
    }

    $droppedVerbose = $verboseCounters["dropped"]
    if ($droppedVerbose -gt 0) {
      Write-Verbose ("Verbose event cap reached. Dropped events: " + $droppedVerbose)
    }
  }

  $completed = $metrics["completed"]
  $deleted = $metrics["deleted"]
  $failed = $metrics["failed"]

  Write-Host ""
  Write-Host "Cleanup complete."
  Write-Host ("Completed: " + $completed + " / " + $total)
  Write-Host ("Deleted:   " + $deleted)
  Write-Host ("Failed:    " + $failed)
  Write-Host ("Elapsed:   " + $sw.Elapsed.ToString("hh\:mm\:ss"))

  if ($failed -gt 0) {
    Write-Host ""
    Write-Host "Failures:"
    foreach ($f in $failures) {
      Write-Warning $f
    }
  }
}

$activeProfiles = Resolve-ActiveProfiles -Requested $Profiles
$names = Get-TargetNames -ActiveProfiles $activeProfiles -IncludeLocks:$IncludeLockFiles
$targets = Get-CleanupTargets -DirNames $names.DirNames -FileNames $names.FileNames

Write-Verbose ("Resolved active profiles: " + ($activeProfiles -join ", "))
Write-Verbose ("Total targets after pruning: " + $targets.Count)

Write-Host ("Profiles: " + ($activeProfiles -join ", "))
Write-Host ("Lock files included: " + [bool]$IncludeLockFiles)
Write-Host ("Targets after pruning: " + $targets.Count)
Write-Host ""

Remove-TargetsParallel -Targets $targets -Limit $ThrottleLimit -DryRun:$WhatIf
