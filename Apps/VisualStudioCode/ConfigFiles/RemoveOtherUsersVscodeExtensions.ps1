<#
    GOVERNANCE HEADER
    Owner:            AMC
    Change control:   TBD
    Purpose:          Delete the VS Code extensions folder of every local profile except the logged-on user(s).
#>

<#
.SYNOPSIS
    Runs in SYSTEM context (PSADT Start-ADTProcess). Deletes "<profile>\.vscode\extensions" for every
    local user profile EXCEPT the profile(s) of the currently logged-on user(s).

.PARAMETER LoggedOnUserSids
    Comma-separated SIDs of the logged-on users, as returned by PSADT Get-ADTLoggedOnUser.
    If empty / missing / none resolve to a profile, NOTHING is deleted (safety rule: no logged-on
    user = no deletion from any profile).

.PARAMETER DryRun
    Log what would be deleted without deleting.

.NOTES
    - Detailed log : C:\ProgramData\VSCodeExtensionUpdate\RemoveOtherUsersExtensions_<yyyy-MM-dd_HH-mm-ss>_UTC<+/-hhmm>.log
    - Stdout summary (names only, for the PSADT log): LogFile / Removed / Failed / Skipped
    - Only the folder "<profile>\.vscode\extensions" is ever deleted - never the profile, nor .vscode.
    - Exit codes: 0 = ok or skipped, 1 = one or more removals failed.
#>
param(
    [string]$LoggedOnUserSids,
    [switch]$DryRun
)

$LogDirectory = "C:\ProgramData\VSCodeExtensionUpdate"
$ErrorActionPreference = "Stop"

$now    = Get-Date
$offset = [TimeZoneInfo]::Local.GetUtcOffset($now)
$tzText = "UTC{0}{1:hhmm}" -f $(if ($offset -lt [TimeSpan]::Zero) { "-" } else { "+" }), $offset
$LogPath = Join-Path $LogDirectory ("RemoveOtherUsersExtensions_{0}_{1}.log" -f $now.ToString("yyyy-MM-dd_HH-mm-ss"), $tzText)

function Write-Log {
    param([string]$Message)
    $line = "[{0} {1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $tzText, $Message
    Write-Verbose $line
    try {
        if (-not (Test-Path -LiteralPath $LogDirectory)) { New-Item -ItemType Directory -Path $LogDirectory -Force | Out-Null }
        Add-Content -LiteralPath $LogPath -Value $line -ErrorAction Stop
    }
    catch { Write-Output ("WARNING: cannot write log " + $LogPath + " : " + $_.Exception.Message) }
}

# Extension trees (node_modules) exceed MAX_PATH; layered removal with robocopy fallback.
function Remove-FolderRobust {
    param([Parameter(Mandatory)] [string] $Path)

    $gone = { -not (Test-Path -LiteralPath $Path) }
    $errors = @()

    try {
        Get-ChildItem -LiteralPath $Path -Recurse -Force -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint } |
            ForEach-Object { [IO.Directory]::Delete($_.FullName) }
    } catch { $errors += "detach-links: " + $_.Exception.Message }

    try { Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop } catch { $errors += "plain: " + $_.Exception.Message }
    if (& $gone) { return }

    try { Remove-Item -LiteralPath ('\\?\' + $Path) -Recurse -Force -ErrorAction Stop } catch { $errors += "extended: " + $_.Exception.Message }
    if (& $gone) { return }

    foreach ($attempt in 1..2) {
        $empty = Join-Path ([IO.Path]::GetTempPath()) ("vsrem_empty_" + [guid]::NewGuid().ToString('N'))
        try {
            New-Item -ItemType Directory -Path $empty -Force | Out-Null
            & robocopy.exe $empty $Path /MIR /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
            Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
        } catch { $errors += "robocopy: " + $_.Exception.Message }
        finally { Remove-Item -LiteralPath $empty -Recurse -Force -ErrorAction SilentlyContinue }
        if (& $gone) { return }
        Start-Sleep -Seconds 2
    }
    throw ("Folder still exists after removal attempts: " + $Path + " [" + ($errors -join " | ") + "]")
}

$removed = @(); $failed = @(); $skipped = @()

Write-Log ("=== Remove other users' VS Code extensions started (running as " + [Security.Principal.WindowsIdentity]::GetCurrent().Name + ", DryRun=" + $DryRun.IsPresent + ") ===")

try {
    $profileListKey = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList"

    # 1. Resolve the logged-on users' profile paths. None resolved => skip everything.
    $activePaths = @()
    foreach ($sid in @($LoggedOnUserSids -split '[,;\s]+' | Where-Object { $_ })) {
        $img = (Get-ItemProperty -Path "$profileListKey\$sid" -Name ProfileImagePath -ErrorAction SilentlyContinue).ProfileImagePath
        if ($img) {
            $img = [Environment]::ExpandEnvironmentVariables($img).TrimEnd('\')
            $activePaths += $img
            Write-Log ("Logged-on user SID " + $sid + " -> profile " + $img + " (protected)")
        }
        else { Write-Log ("WARNING: no profile found for logged-on SID " + $sid) }
    }

    if ($activePaths.Count -eq 0) {
        Write-Log "No logged-on user profile resolved - skipping deletion for ALL profiles."
        $skipped += "ALL (no logged-on user)"
    }
    else {
        # 2. Candidate profiles: registry ProfileList + folders under the profiles directory.
        $profilesDirectory = (Get-ItemProperty -Path $profileListKey -Name ProfilesDirectory -ErrorAction SilentlyContinue).ProfilesDirectory
        if ([string]::IsNullOrWhiteSpace($profilesDirectory)) { $profilesDirectory = Join-Path $env:SystemDrive "Users" }
        $profilesDirectory = [Environment]::ExpandEnvironmentVariables($profilesDirectory).TrimEnd('\')

        $excludedSids = @("S-1-5-18", "S-1-5-19", "S-1-5-20")
        $paths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

        Get-ChildItem -Path $profileListKey -ErrorAction SilentlyContinue | ForEach-Object {
            if ($excludedSids -contains $_.PSChildName) { return }
            if ($_.PSChildName -match '^S-1-5-(80|82|83|90|96)-') { return }
            $img = (Get-ItemProperty -Path $_.PSPath -Name ProfileImagePath -ErrorAction SilentlyContinue).ProfileImagePath
            if ($img) { [void]$paths.Add(([Environment]::ExpandEnvironmentVariables($img)).TrimEnd('\')) }
        }
        Get-ChildItem -LiteralPath $profilesDirectory -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) { return }   # All Users / Default User junctions
            [void]$paths.Add($_.FullName.TrimEnd('\'))
        }
        Write-Log ("Candidate profiles: " + $paths.Count)

        # 3. Delete <profile>\.vscode\extensions for every non-protected profile.
        foreach ($profilePath in $paths) {
            $profileName = Split-Path -Path $profilePath -Leaf

            if ($activePaths -contains $profilePath) { Write-Log ("Skip (logged-on user): " + $profilePath); $skipped += $profileName; continue }
            if (-not (Test-Path -LiteralPath $profilePath -PathType Container)) { continue }

            $extRoot = Join-Path $profilePath ".vscode\extensions"
            if (-not (Test-Path -LiteralPath $extRoot -PathType Container)) { Write-Log ("No extensions folder in " + $profilePath); continue }

            # Guard: path must be exactly "<profile>\.vscode\extensions" and not a reparse point.
            $item = Get-Item -LiteralPath $extRoot -Force
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or ($item.FullName -ine (Join-Path $profilePath ".vscode\extensions"))) {
                Write-Log ("WARNING: unexpected/reparse extensions path, not touching: " + $extRoot)
                $skipped += $profileName
                continue
            }

            if ($DryRun) { Write-Log ("DRYRUN would remove: " + $extRoot); $skipped += ($profileName + " (dry run)"); continue }

            try {
                Remove-FolderRobust -Path $extRoot
                Write-Log ("Removed: " + $extRoot)
                $removed += $profileName
            }
            catch {
                Write-Log ("ERROR: failed to remove " + $extRoot + " : " + $_.Exception.Message)
                $failed += $profileName
            }
        }
    }
}
catch {
    Write-Log ("ERROR: " + $_.Exception.Message)
    $failed += "script error: " + $_.Exception.Message
}

Write-Log ("Summary - Removed: " + ($removed -join ", ") + " | Failed: " + ($failed -join ", ") + " | Skipped: " + ($skipped -join ", "))
Write-Log "=== Remove other users' VS Code extensions completed ==="

Write-Output ("LogFile: " + $LogPath)
Write-Output ("Removed (" + $removed.Count + "): " + ($removed -join ", "))
Write-Output ("Failed (" + $failed.Count + "): " + ($failed -join ", "))
Write-Output ("Skipped (" + $skipped.Count + "): " + ($skipped -join ", "))

if ($failed.Count -gt 0) { exit 1 }
exit 0
