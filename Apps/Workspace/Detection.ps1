$Version = "###VERSION###"
$DisplayNamePattern = "Citrix Workspace 2*"

$RegistryPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
)

$foundEntry = $null

foreach ($basePath in $RegistryPaths) {
    try {
        $subKeys = Get-ChildItem -Path $basePath -ErrorAction SilentlyContinue
        foreach ($key in $subKeys) {
            if ($key.GetValue("DisplayName") -like $DisplayNamePattern) {
                $foundEntry = $key
                break
            }
        }
    } catch {}
    if ($foundEntry) { break }
}

if (-not $foundEntry) {
    Write-Output "Citrix Workspace App not found in registry."
    exit 1
}

$installedVersionString = $foundEntry.GetValue("DisplayVersion")

try {
    [version]$installedVersion = $installedVersionString
} catch {
    Write-Output "Unable to parse installed version: $installedVersionString"
    exit 1
}

if ([version]$installedVersion -lt [version]$Version) {
    Write-Output "Installed version $installedVersion is below required $RequiredVersion."
    exit 1
}

Write-Output "Detected: $($foundEntry.GetValue("DisplayName")) - Version $installedVersion"
exit 0