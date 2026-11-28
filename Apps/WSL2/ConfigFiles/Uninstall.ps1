# Uninstall all WSL distributions
$distributions = wsl --list --quiet

foreach ($distro in $distributions) {
    Write-Host "Uninstalling distribution: $distro"
    wsl --unregister $distro
}

# Disable WSL feature
$wslFeature = "Microsoft-Windows-Subsystem-Linux"

if ((Get-WindowsFeature -Name $wslFeature).Installed) {
    Write-Host "Disabling WSL feature..."
    Disable-WindowsOptionalFeature -Online -FeatureName $wslFeature -NoRestart
} else {
    Write-Host "WSL feature is not installed."
}

# Restart the computer
<#$restart = Read-Host "Do you want to restart your computer now? (Y/N)"
if ($restart -eq 'Y') {
    Write-Host "Restarting..."
    Restart-Computer
} else {
    Write-Host "Please remember to restart your computer later to complete the uninstallation."
}#>
#Start-Process Msiexec -ArgumentList "/x ""{6EB15DDD-5983-4269-A73E-F459398B8B98}"" /qn /L*v C:\ProgramData\AZMDM\AppLogs\WSL.log"
Unregister-ScheduledTask -TaskName AMC_WSLUpdate -Confirm:$false -ErrorAction SilentlyContinue
Remove-Item "C:\ProgramData\AZMDM\Scripts\WSLUpdate.xml" -Force

