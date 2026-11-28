<#
    GOVERNANCE HEADER
    Owner:            AMC
    Change control:   TBD
    Purpose:          Update outdated VS Code extensions of the logged-on user to the latest Marketplace version.
#>

<#
.SYNOPSIS
    Runs in the LOGGED-ON USER context (PSADT Start-ADTProcessAsUser). Lists the user's installed
    VS Code extensions via the 'code' CLI, compares each with the latest Marketplace version and
    installs the newer .vsix when outdated.

.NOTES
    - Detailed log : C:\ProgramData\VSCodeExtensionUpdate\Remediate_<yyyy-MM-dd_HH-mm-ss>_UTC<+/-hhmm>.log
    - Summary to stdout (names only, picked up by PSADT and written to the PSADT log):
          LogFile: <path>
          Updated (n): name, name
          Failed (n): name, name
          Already current (n): name, name
          Errors: <text>                      (only on fatal problems, e.g. code CLI not found)
    - Exit codes: 0 = ok, 1 = one or more failures / fatal problem.
    - The log folder must be writable by the user (PSADT grants Users:Modify on it).
#>

# ---- Inline configuration ----
$ExtensionAllowList = @()   # empty = every installed extension
$LogDirectory       = "C:\ProgramData\VSCodeExtensionUpdate"
$DownloadDirectory  = Join-Path $env:TEMP "VSCodeExtensionUpdates"
# ------------------------------

$ErrorActionPreference = "Stop"

# Readable timestamp incl. time zone, filename safe, e.g. 2026-11-09_16-40-42_UTC+0100
$now    = Get-Date
$offset = [TimeZoneInfo]::Local.GetUtcOffset($now)
$tzText = "UTC{0}{1:hhmm}" -f $(if ($offset -lt [TimeSpan]::Zero) { "-" } else { "+" }), $offset
$LogPath = Join-Path $LogDirectory ("Remediate_{0}_{1}.log" -f $now.ToString("yyyy-MM-dd_HH-mm-ss"), $tzText)

function Write-Log {
    param([string]$Message)
    $line = "[{0} {1}] [{2}] {3}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $tzText, $env:USERNAME, $Message
    Write-Verbose $line
    try {
        if (-not (Test-Path -LiteralPath $LogDirectory)) { New-Item -ItemType Directory -Path $LogDirectory -Force | Out-Null }
        Add-Content -LiteralPath $LogPath -Value $line -ErrorAction Stop
    }
    catch {
        # Never silent: surface to stdout so PSADT shows that the detailed log could not be written.
        Write-Output ("WARNING: cannot write log " + $LogPath + " : " + $_.Exception.Message)
    }
}

function Invoke-Native {
    param(
        [Parameter(Mandatory)] [string]   $FilePath,
        [Parameter(Mandatory)] [string[]] $Arguments
    )
    $prevEAP = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $output = & $FilePath @Arguments 2>&1
        $script:NativeExitCode = $LASTEXITCODE
        return $output
    }
    finally { $ErrorActionPreference = $prevEAP }
}

function Get-ExtensionLatestVersion {
    param([string]$ExtensionID)

    $queryBody = @{
        filters = @(
            @{
                criteria   = @(@{ filterType = 7; value = $ExtensionID })
                pageNumber = 1
                pageSize   = 1
                sortBy     = 0
                sortOrder  = 0
            }
        )
        flags   = 0x1
    } | ConvertTo-Json -Depth 6

    $response = Invoke-RestMethod -Method POST -Uri "https://marketplace.visualstudio.com/_apis/public/gallery/extensionquery" -Headers @{
        "Content-Type" = "application/json"
        "Accept"       = "application/json;api-version=7.1-preview.1"
    } -Body $queryBody

    $latestVersion = $response.results[0].extensions[0].versions[0].version
    if (-not $latestVersion) { throw "Unable to determine latest version for $ExtensionID." }
    return $latestVersion
}

function Install-ExtensionUpdate {
    param([string]$ExtensionID, [string]$LatestVersion)

    $parts = $ExtensionID.Split('.', 2)
    if ($parts.Count -ne 2) { throw "Unexpected extension ID format: $ExtensionID" }

    $downloadUrl = "https://marketplace.visualstudio.com/_apis/public/gallery/publishers/$($parts[0])/vsextensions/$($parts[1])/$LatestVersion/vspackage"
    $vsixPath = Join-Path $DownloadDirectory ($ExtensionID + "_" + $LatestVersion + ".vsix")

    try {
        Invoke-WebRequest -Uri $downloadUrl -OutFile $vsixPath -UseBasicParsing
        Write-Log ("Downloaded " + $ExtensionID + " " + $LatestVersion + " to " + $vsixPath)

        $installOutput = Invoke-Native -FilePath $script:CodeCli -Arguments @("--install-extension", $vsixPath, "--force")
        if ($script:NativeExitCode -ne 0) {
            throw ("code --install-extension exited with code " + $script:NativeExitCode + " for " + $ExtensionID + ": " + ($installOutput -join ' '))
        }
        Write-Log ("Installed " + $ExtensionID + " " + $LatestVersion + " successfully")
    }
    finally {
        Remove-Item -LiteralPath $vsixPath -Force -ErrorAction SilentlyContinue
    }
}

# --- Main ---
$updated = @(); $failed = @(); $current = @(); $fatal = $null

Write-Log "=== VS Code extension update started (user $env:USERDOMAIN\$env:USERNAME, profile $env:USERPROFILE) ==="

try {
    # Resolve 'code' CLI: PATH, machine-wide install, then the user's own per-user install.
    $script:CodeCli = $null
    $codeCmd = Get-Command code -ErrorAction SilentlyContinue
    if ($codeCmd) { $script:CodeCli = $codeCmd.Source }
    else {
        foreach ($p in @(
            (Join-Path $env:ProgramFiles "Microsoft VS Code\bin\code.cmd"),
            (Join-Path ${env:ProgramFiles(x86)} "Microsoft VS Code\bin\code.cmd"),
            (Join-Path $env:LOCALAPPDATA "Programs\Microsoft VS Code\bin\code.cmd"))) {
            if ($p -and (Test-Path -LiteralPath $p)) { $script:CodeCli = $p; break }
        }
    }
    if (-not $script:CodeCli) { throw "'code' CLI not found." }
    Write-Log ("Using code CLI: " + $script:CodeCli)

    if (-not (Test-Path -LiteralPath $DownloadDirectory)) { New-Item -ItemType Directory -Path $DownloadDirectory -Force | Out-Null }

    $rawList = Invoke-Native -FilePath $script:CodeCli -Arguments @("--list-extensions", "--show-versions")
    if ($script:NativeExitCode -ne 0) { throw ("'code --list-extensions' exited with code " + $script:NativeExitCode + ": " + ($rawList -join ' ')) }

    $installed = @{}
    foreach ($line in $rawList) {
        if ($line -match "^(?<id>[^@\s]+)@(?<ver>\S+)$") { $installed[$Matches.id] = $Matches.ver }
    }
    Write-Log ("Installed extensions found: " + $installed.Count)

    $toCheck = if ($ExtensionAllowList.Count -gt 0) { @($ExtensionAllowList) } else { @($installed.Keys) }

    foreach ($extId in $toCheck) {
        if (-not $installed.ContainsKey($extId)) {
            Write-Log ("WARNING: '" + $extId + "' is in the allow-list but not installed - skipping.")
            continue
        }
        $currentVersion = $installed[$extId]
        try {
            $latestVersion = Get-ExtensionLatestVersion -ExtensionID $extId
            if ($latestVersion -eq $currentVersion) {
                Write-Log ($extId + " already current (" + $currentVersion + ").")
                $current += $extId
                continue
            }
            Write-Log ($extId + " outdated: installed " + $currentVersion + ", latest " + $latestVersion + ". Upgrading...")
            Install-ExtensionUpdate -ExtensionID $extId -LatestVersion $latestVersion
            $updated += $extId
        }
        catch {
            Write-Log ("ERROR: Failed to update " + $extId + " : " + $_.Exception.Message)
            $failed += $extId
        }
    }
}
catch {
    $fatal = $_.Exception.Message
    Write-Log ("ERROR: " + $fatal)
}

Write-Log ("Summary - Updated: " + ($updated -join ", ") + " | Failed: " + ($failed -join ", ") + " | Already current: " + ($current -join ", "))
Write-Log "=== VS Code extension update completed ==="

# Names-only summary for the PSADT log (Intune/PSADT stdout).
Write-Output ("LogFile: " + $LogPath)
Write-Output ("Updated (" + $updated.Count + "): " + ($updated -join ", "))
Write-Output ("Failed (" + $failed.Count + "): " + ($failed -join ", "))
Write-Output ("Already current (" + $current.Count + "): " + ($current -join ", "))
if ($fatal) { Write-Output ("Errors: " + $fatal) }

if ($fatal -or $failed.Count -gt 0) { exit 1 }
exit 0
