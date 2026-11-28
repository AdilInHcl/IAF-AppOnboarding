<#

.SYNOPSIS
PSAppDeployToolkit - This script performs the installation or uninstallation of an application(s).

.DESCRIPTION
- The script is provided as a template to perform an install, uninstall, or repair of an application(s).
- The script either performs an "Install", "Uninstall", or "Repair" deployment type.
- The install deployment type is broken down into 3 main sections/phases: Pre-Install, Install, and Post-Install.

The script imports the PSAppDeployToolkit module which contains the logic and functions required to install or uninstall an application.

.PARAMETER DeploymentType
The type of deployment to perform.

.PARAMETER DeployMode
Specifies whether the installation should be run in Interactive (shows dialogs), Silent (no dialogs), NonInteractive (dialogs without prompts) mode, or Auto (shows dialogs if a user is logged on, device is not in the OOBE, and there's no running apps to close).

Silent mode is automatically set if it is detected that the process is not user interactive, no users are logged on, the device is in Autopilot mode, or there's specified processes to close that are currently running.

.PARAMETER SuppressRebootPassThru
Suppresses the 3010 return code (requires restart) from being passed back to the parent process (e.g. SCCM) if detected from an installation. If 3010 is passed back to SCCM, a reboot prompt will be triggered.

.PARAMETER TerminalServerMode
Changes to "user install mode" and back to "user execute mode" for installing/uninstalling applications for Remote Desktop Session Hosts/Citrix servers.

.PARAMETER DisableLogging
Disables logging to file for the script.

.EXAMPLE
powershell.exe -File Invoke-AppDeployToolkit.ps1

.EXAMPLE
powershell.exe -File Invoke-AppDeployToolkit.ps1 -DeployMode Silent

.EXAMPLE
powershell.exe -File Invoke-AppDeployToolkit.ps1 -DeploymentType Uninstall

.EXAMPLE
Invoke-AppDeployToolkit.exe -DeploymentType Install -DeployMode Silent

.INPUTS
None. You cannot pipe objects to this script.

.OUTPUTS
None. This script does not generate any output.

.NOTES
Toolkit Exit Code Ranges:
- 60000 - 68999: Reserved for built-in exit codes in Invoke-AppDeployToolkit.ps1, and Invoke-AppDeployToolkit.exe
- 69000 - 69999: Recommended for user customized exit codes in Invoke-AppDeployToolkit.ps1
- 70000 - 79999: Recommended for user customized exit codes in PSAppDeployToolkit.Extensions module.

.LINK
https://psappdeploytoolkit.com

#>

[CmdletBinding()]
param
(
    # Default is 'Install'.
    [Parameter(Mandatory = $false)]
    [ValidateSet('Install', 'Uninstall', 'Repair')]
    [System.String]$DeploymentType,

    # Default is 'Auto'. Don't hard-code this unless required.
    [Parameter(Mandatory = $false)]
    [ValidateSet('Auto', 'Interactive', 'NonInteractive', 'Silent')]
    [System.String]$DeployMode,

    [Parameter(Mandatory = $false)]
    [ValidateSet('RAPPS')]
    [System.String]$Platform,

    [Parameter(Mandatory = $false)]
    [Switch]$NoDefer,

    [Parameter(Mandatory = $false)]
    [System.Management.Automation.SwitchParameter]$SuppressRebootPassThru,

    [Parameter(Mandatory = $false)]
    [System.Management.Automation.SwitchParameter]$TerminalServerMode,

    [Parameter(Mandatory = $false)]
    [System.Management.Automation.SwitchParameter]$DisableLogging
)


##================================================
## MARK: Variables
##================================================

# Zero-Config MSI support is provided when "AppName" is null or empty.
# By setting the "AppName" property, Zero-Config MSI will be disabled.
$adtSession = @{
    # App variables.
    AppVendor = '###APPPUBLISHER###'
    AppName = '###INTUNEAPPNAME###'
    AppVersion = '###VERSION###'
    AppArch = 'x64'
    AppLang = 'EN'
    AppRevision = '01'
    AppSuccessExitCodes = @(0)
    AppRebootExitCodes = @(1641, 3010)
    AppProcessesToClose = @("")  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM4645'
    Platform = 'AMC and AVC'
    # Install Titles (Only set here to override defaults set by the toolkit).
    InstallName = ""
    InstallTitle = " "

    # Script variables.
    DeployAppScriptFriendlyName = $MyInvocation.MyCommand.Name
    DeployAppScriptParameters = $PSBoundParameters
    DeployAppScriptVersion = '4.1.5'
    DeployAppScriptDate = '2026-02-11'
}

function Install-ADTDeployment
{
    [CmdletBinding()]
    param
    (
    )

    ##================================================
    ## MARK: Pre-Install
    ##================================================
    $adtSession.InstallPhase = "Pre-$($adtSession.DeploymentType)"

    ## Show Welcome Message, close processes if specified, allow up to 3 deferrals, verify there is enough disk space to complete the install, and persist the prompt.
    if($Nodefer){
      $Defertime = 900
      $DeferCount = 0  
     
    }else{
        $Defertime = 900
        $DeferCount = 1
    }
 
    $saiwParams = @{
        AllowDefer = $true
        DeferTimes = $DeferCount
        CheckDiskSpace = $true
        PersistPrompt = $true
        ForceCountdown = $Defertime
    }
    if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        $saiwParams.Add('CloseProcesses', $adtSession.AppProcessesToClose)
 
        Show-ADTInstallationWelcome @saiwParams
    }

    ## <Perform Pre-Installation tasks here>

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File

    #Previous version uninstallation

    $uninstallString = $null
    $DisplayVer = $null
    
    # Enumerate all loaded user SIDs under HKU
    $UserSIDs = Get-ChildItem -Path Registry::HKEY_USERS -ErrorAction SilentlyContinue |
        Where-Object {
            $_.PSChildName -match '^S-1-(5|12)-'
        }
    foreach ($UserSID in $UserSIDs)
    {
        $RegistryPaths = @(
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Microsoft\Windows\CurrentVersion\Uninstall",
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
        )

        foreach ($RegistryPath in $RegistryPaths)
        {
            if (-not (Test-Path $RegistryPath))
            {
                continue
            }
            $SubKeys = Get-ChildItem -Path $RegistryPath -ErrorAction SilentlyContinue
            foreach ($SubKey in $SubKeys)
            {
                $App = Get-ItemProperty -Path $SubKey.PSPath -ErrorAction SilentlyContinue
                if ($App.DisplayName -like '*FinaPotpis*')
                {                    
                    $uninstallString = $App.UninstallString
                    $version = $App.DisplayVersion
                    $DisplayVer = $version -replace '-', '.'
                    Write-ADTLogEntry -Message "Found $($adtSession.AppVendor) $($adtSession.AppName) under SID [$($UserSID.PSChildName)] Version [$DisplayVer]"
                    break
                }
            }
            if ($uninstallString)
            {
                break
            }
        }
        if ($uninstallString)
        {
            break
        }
    }
    if ($uninstallString -and $DisplayVer)
    {
        try
        {
            if ($DisplayVer -lt $adtSession.AppVersion)
            {
                if (($uninstallString -like '*.exe*') -and ($uninstallString -notlike '*Msiexec.exe*'))
                {
                    try
                    {
                        $uninstallExe = $uninstallString.Trim('"').Trim()
                        Write-ADTLogEntry -Message "Attempting to uninstall $($adtSession.AppVendor) $($adtSession.AppName) version [$DisplayVer] using [$uninstallExe]"
                        
                        if(Test-Path $uninstallExe)
                        {
                            Start-ADTProcess -FilePath $uninstallExe -ArgumentList "/VERYSILENT /NORESTART /Log=`"$envProgramData\AZMDM\AppLogs\FINA_WebPotpis_$DisplayVer_PKG_Uninstall.log`"" -CreateNoWindow -ErrorAction SilentlyContinue
                        }

                        Remove-ADTFolder -Path "$envProgramFiles\FinaPotpis64-bit" -ErrorAction SilentlyContinue

                        #folder & reg cleanup
                        $LogU = Get-ADTLoggedOnUser
                        $LUname = $LogU.Username
                        $currentUserSID = $LogU.SID
 
                        Remove-ADTFolder -Path "$envSystemdrive\Users\$LUname\Local\Programs\FinaPotpis64-bit" -ErrorAction SilentlyContinue

                        Invoke-ADTAllUsersRegistryAction -ScriptBlock {
                            Remove-ADTRegistryKey -SID $_.SID -LiteralPath "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\$($App.PSChildName)" -ErrorAction SilentlyContinue
                        }

                        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -ErrorAction SilentlyContinue
                        
                        Write-ADTLogEntry -Message "Successfully uninstalled $($adtSession.AppVendor) $($adtSession.AppName) version [$DisplayVer]"
                    }
                    catch
                    {
                        Write-ADTLogEntry -Message "Uninstallation of $($adtSession.AppVendor) $($adtSession.AppName) failed: $_"
                    }
                }
                else
                {
                    Write-ADTLogEntry -Message "$($adtSession.AppVendor) $($adtSession.AppName) found but uninstall string is not a supported EXE uninstall: [$uninstallString]"
                }
            }
            else
            {
                Write-ADTLogEntry -Message "Installed $($adtSession.AppVendor) $($adtSession.AppName) version [$DisplayVer] meets or exceeds required version [$($adtSession.AppVersion)]. No uninstall required."
            }
        }
        catch
        {
            Write-ADTLogEntry -Message "Unable to compare installed version [$DisplayVer] with required version [$($adtSession.AppVersion)]. Error: $_"
            throw
        }
    }
    else
    {
        Write-ADTLogEntry -Message "No installed $($adtSession.AppVendor) $($adtSession.AppName) found in any loaded HKU hive."
    }

    #folder & reg cleanup
    $LogU = Get-ADTLoggedOnUser
    $LUname = $LogU.Username
    $currentUserSID = $LogU.SID
 
    Remove-ADTFile -Path "$envSystemdrive\Users\$LUname\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\.lnk" -ErrorAction SilentlyContinue
    
    ##================================================
    ## MARK: Install
    ##================================================
    $adtSession.InstallPhase = $adtSession.DeploymentType

    ## Handle Zero-Config MSI installations.
    if ($adtSession.UseDefaultMsi)
    {
        $ExecuteDefaultMSISplat = @{ Action = $adtSession.DeploymentType; FilePath = $adtSession.DefaultMsiFile }
        if ($adtSession.DefaultMstFile)
        {
            $ExecuteDefaultMSISplat.Add('Transforms', $adtSession.DefaultMstFile)
        }
        Start-ADTMsiProcess @ExecuteDefaultMSISplat
        if ($adtSession.DefaultMspFiles)
        {
            $adtSession.DefaultMspFiles | Start-ADTMsiProcess -Action Patch
        }
    }

    ## <Perform Installation tasks here>

    [string]$ProgramsPath = [Microsoft.Win32.Registry]::CurrentUser.
    OpenSubKey('Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders').
    GetValue('Programs',$null,'DoNotExpandEnvironmentNames')
 
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" -Name "Programs" -Value "$envProgramData\Microsoft\Windows\Start Menu\Programs" -ErrorAction SilentlyContinue -Type ExpandString

    $FinaPotpisApp = $null
 
    # Enumerate all user SIDs loaded under HKU
    $UserSIDs = Get-ChildItem -Path Registry::HKEY_USERS -ErrorAction SilentlyContinue |
        Where-Object {
            $_.PSChildName -match '^S-1-(5|12)-'
        }
 
    foreach ($UserSID in $UserSIDs)
    {
        $RegistryPaths = @(
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Microsoft\Windows\CurrentVersion\Uninstall",
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
        )
 
        foreach ($RegistryPath in $RegistryPaths)
        {
            if (-not (Test-Path $RegistryPath))
            {
                continue
            }
 
            $SubKeys = Get-ChildItem -Path $RegistryPath -ErrorAction SilentlyContinue
 
            foreach ($SubKey in $SubKeys)
            {
                $App = Get-ItemProperty -Path $SubKey.PSPath -ErrorAction SilentlyContinue
 
                if ($App.DisplayName -like '*FinaPotpis*')
                {
                    $FinaPotpisApp = $App
 
                    Write-ADTLogEntry -Message "Found $($adtSession.AppVendor) $($adtSession.AppName) under SID [$($UserSID.PSChildName)] Version [$($App.DisplayVersion)]"
 
                    break
                }
            }
 
            if ($FinaPotpisApp)
            {
                break
            }
        }
 
        if ($FinaPotpisApp)
        {
            break
        }
    }
 
    if ($FinaPotpisApp)
    { 
        $version = $FinaPotpisApp.DisplayVersion
        $DisplayVer = $version -replace '-', '.'
 
        Write-ADTLogEntry -Message "Found $($adtSession.AppVendor) $($adtSession.AppName) version [$DisplayVer]."
 
        try
        {
            if(!($DisplayVer -ge $adtSession.AppVersion))
            {
                Write-ADTLogEntry -Message "Installed version [$DisplayVer] is lower than required version [$($adtSession.AppVersion)]. Proceeding with installation."
 
                Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/DIR=`"$envProgramFiles\FinaPotpis64-bit`" /VERYSILENT /NORESTART /Log=`"$envProgramData\azmdm\AppLogs\FINA_FinaWebPotpis_$($adtSession.AppVersion)_PKG_Install.log`"" -WindowStyle 'Hidden'
            }
            else
            {
                Write-ADTLogEntry -Message "A higher or equivalent version [$DisplayVer] of $($adtSession.AppVendor) $($adtSession.AppName) is already installed. Skipping installation."
            }
        }
        catch
        {
            Write-ADTLogEntry -Message "Unable to compare installed version [$DisplayVer] with required version [$($adtSession.AppVersion)]. Error: $_"
            throw
        }
    }
    else
    {
        Write-ADTLogEntry -Message "$($adtSession.AppVendor) $($adtSession.AppName) was not found under any loaded HKU SID. Proceeding with installation."
 
        Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/DIR=`"$envProgramFiles\FinaPotpis64-bit`" /VERYSILENT /NORESTART /Log=`"$envProgramData\AZMDM\AppLogs\FINA_FinaWebPotpis_$($adtSession.AppVersion)_PKG_Install.log`"" -WindowStyle 'Hidden'
    }

    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" -Name Programs -Value "$ProgramsPath" -ErrorAction SilentlyContinue -Type ExpandString

    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>

    ##All user's configuration will be handled only with this if condition
    If($Platform -eq "RAPPS"){
        <#Write-ADTLogEntry -message "Platform - $Platform User configuration is being applied"
        
        ##### RAPPS User config - All the ps1 file should be copied####

        If(Test-Path "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"){}
        else{
            New-ADTFolder -LiteralPath "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"
        }

        Copy-ADTFile -Path "$($adtSession.DirFiles)\RAPPS\*" -Destination "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"#>
    }
    else{
       #Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."
    }

    ##====================
    #<Branding Registry>
    ##====================
    
    $UserSIDs = Get-ChildItem -Path Registry::HKEY_USERS -ErrorAction SilentlyContinue |
        Where-Object {
            $_.PSChildName -match '^S-1-(5|12)-'
        }
 
    foreach ($UserSID in $UserSIDs)
    {
        $RegistryPaths = @(
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Microsoft\Windows\CurrentVersion\Uninstall",
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
        )
 
        foreach ($RegistryPath in $RegistryPaths)
        {
            if (-not (Test-Path $RegistryPath))
            {
                continue
            }
 
            $SubKeys = Get-ChildItem -Path $RegistryPath -ErrorAction SilentlyContinue
            foreach ($SubKey in $SubKeys)
            {
                $App = Get-ItemProperty -Path $SubKey.PSPath -ErrorAction SilentlyContinue
 
                if ($App.DisplayName -like '*FinaPotpis*')
                {
                    $FinaPotpisApp = $App
 
                    Write-ADTLogEntry -Message "Found $($adtSession.AppVendor) $($adtSession.AppName) under SID [$($UserSID.PSChildName)] Version [$($App.DisplayVersion)]"
 
                    break
                }
            }
 
            if ($FinaPotpisApp)
            {
                break
            }
        }
 
        if ($FinaPotpisApp)
        {
            break
        }
    }

    if ($FinaPotpisApp)
    {
        $version = $FinaPotpisApp.DisplayVersion
        $DisplayVer = $version -replace '-', '.'
 
        if($DisplayVer -ge $adtSession.AppVersion)
        {
            Write-ADTLogEntry -Message "Found $($adtSession.AppVendor) $($adtSession.AppName) version [$DisplayVer]. Creating branding registry."
            Remove-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\.lnk" -ErrorAction SilentlyContinue
            Branding-Key -Action "Create"

            If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
        }
        else{
            Write-ADTLogEntry -Message "$($adtSession.AppVendor) $($adtSession.AppName) app not found, skipping branding creation."
        }
    }

    if (Test-Path -Path "$envProgramFiles\FinaPotpis64-bit") 
    {
        #Pasting INI file
        Copy-ADTFile -Path "$($adtSession.DirFiles)\*.ini" -Destination "$envProgramFiles\FinaPotpis64-bit"

        $UninstallFile = (Get-ChildItem "$env:ProgramFiles\FinaPotpis64-bit" -Filter "unins*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1).FullName
        
        #Creating ARP entry:
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'DisplayName' -Value "Fina WebPotpis" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'DisplayVersion' -Value "$($adtSession.AppVersion)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'Publisher' -Value "Financial Agency (FINA)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'UninstallString' -Value "$UninstallFile" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'NoModify' -Value '1' -Type Dword
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'NoRemove' -Value '1' -Type Dword
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'NoRepair' -Value '0' -Type Dword        
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'DisplayIcon' -Value "$UninstallFile" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'InstallLocation' -Value "$envProgramFiles\FinaPotpis64-bit" -Type String
    }
}

function Uninstall-ADTDeployment
{
    [CmdletBinding()]
    param
    (
    )

    ##================================================
    ## MARK: Pre-Uninstall
    ##================================================
    $adtSession.InstallPhase = "Pre-$($adtSession.DeploymentType)"

    ## If there are processes to close, show Welcome Message with a 10 minutes countdown before automatically closing.
    
    if($NoDefer){
      $Defertime = 900
      $DeferCount = 0   
    }else{
        $Defertime = 900
        $DeferCount = 1
    }
    if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        Show-ADTInstallationWelcome -CloseProcesses $adtSession.AppProcessesToClose -Silent
    }

    ## <Perform Pre-Uninstallation tasks here> 


    ##================================================
    ## MARK: Uninstall
    ##================================================
    $adtSession.InstallPhase = $adtSession.DeploymentType

    ## Handle Zero-Config MSI uninstallations.
    if ($adtSession.UseDefaultMsi)
    {
        $ExecuteDefaultMSISplat = @{ Action = $adtSession.DeploymentType; FilePath = $adtSession.DefaultMsiFile }
        if ($adtSession.DefaultMstFile)
        {
            $ExecuteDefaultMSISplat.Add('Transforms', $adtSession.DefaultMstFile)
        }
        Start-ADTMsiProcess @ExecuteDefaultMSISplat
    }

    ## <Perform Uninstallation tasks here>
  
    $FinaPotpisApp = $null
  
    $UserSIDs = Get-ChildItem -Path Registry::HKEY_USERS -ErrorAction SilentlyContinue |
        Where-Object {
            $_.PSChildName -match '^S-1-(5|12)-'
        }
 
    foreach ($UserSID in $UserSIDs)
    {
        $RegistryPaths = @(
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Microsoft\Windows\CurrentVersion\Uninstall",
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
        )
 
        foreach ($RegistryPath in $RegistryPaths)
        {
            if (-not (Test-Path $RegistryPath))
            {
                continue
            }
 
            $SubKeys = Get-ChildItem -Path $RegistryPath -ErrorAction SilentlyContinue
            foreach ($SubKey in $SubKeys)
            {
                $App = Get-ItemProperty -Path $SubKey.PSPath -ErrorAction SilentlyContinue
 
                if ($App.DisplayName -like '*FinaPotpis*')
                {
                    $FinaPotpisApp = $App
 
                    Write-ADTLogEntry -Message "Found $($adtSession.AppVendor) $($adtSession.AppName) under SID [$($UserSID.PSChildName)] Version [$($App.DisplayVersion)]"
 
                    break
                }
            }
 
            if ($FinaPotpisApp)
            {
                break
            }
        }
 
        if ($FinaPotpisApp)
        {
            break
        }
    }
 
    if ($FinaPotpisApp)
    {
        $UninstallString = $FinaPotpisApp.UninstallString

        $uninstallExe = $uninstallString.Trim('"').Trim()
        
        if(Test-Path $uninstallExe)
        {
            Start-ADTProcess -FilePath $uninstallExe -ArgumentList "/VERYSILENT /NORESTART /Log=`"$envProgramData\AZMDM\AppLogs\FINA_WebPotpis_PKG_Uninstall.log`"" -CreateNoWindow -ErrorAction SilentlyContinue
        }   
    }
    else
    {
        Write-ADTLogEntry -Message "No installed $($adtSession.AppVendor) $($adtSession.AppName) found in any loaded HKU hive."
    }
    
    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    ##==========================
    #<Remove Branding Registry>
    ##==========================  
    
    $FinaPotpisApp = $null

    $UserSIDs = Get-ChildItem -Path Registry::HKEY_USERS -ErrorAction SilentlyContinue |
        Where-Object {
            $_.PSChildName -match '^S-1-(5|12)-'
        }
    foreach ($UserSID in $UserSIDs)
    {
        $RegistryPaths = @(
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Microsoft\Windows\CurrentVersion\Uninstall",
            "Registry::HKEY_USERS\$($UserSID.PSChildName)\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
        )
        foreach ($RegistryPath in $RegistryPaths)
        {
            if (-not (Test-Path $RegistryPath))
            {
                continue
            }
            $SubKeys = Get-ChildItem -Path $RegistryPath -ErrorAction SilentlyContinue
            foreach ($SubKey in $SubKeys)
            {
                $App = Get-ItemProperty -Path $SubKey.PSPath -ErrorAction SilentlyContinue
                if ($App.DisplayName -like '*FinaPotpis*')
                {
                    $FinaPotpisApp = $App
                    Write-ADTLogEntry -Message "Found $($adtSession.AppVendor) $($adtSession.AppName) under SID [$($UserSID.PSChildName)] Version [$($App.DisplayVersion)]"
                    break
                }
            }
            if ($FinaPotpisApp)
            {
                break
            }
        }
        if ($FinaPotpisApp)
        {
            break
        }
    }
    if(!($FinaPotpisApp))
    {
        Remove-ADTFolder -Path "$envProgramFiles\FinaPotpis64-bit" -ErrorAction SilentlyContinue

        #folder & reg cleanup
        $LogU = Get-ADTLoggedOnUser
        $LUname = $LogU.Username
        $currentUserSID = $LogU.SID
 
        Remove-ADTFolder -Path "$envSystemdrive\Users\$LUname\Local\Programs\FinaPotpis64-bit" -ErrorAction SilentlyContinue

        Invoke-ADTAllUsersRegistryAction -ScriptBlock {
            Remove-ADTRegistryKey -SID $_.SID -LiteralPath "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\$($App.PSChildName)" -ErrorAction SilentlyContinue
        }

        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -ErrorAction SilentlyContinue

        Branding-Key -Action "Delete"
                        
        Write-ADTLogEntry -Message "Successfully uninstalled $($adtSession.AppVendor) $($adtSession.AppName) application."
    }
}

function Repair-ADTDeployment
{
    [CmdletBinding()]
    param
    (
    )

    ##================================================
    ## MARK: Pre-Repair
    ##================================================
    $adtSession.InstallPhase = "Pre-$($adtSession.DeploymentType)"

    ## If there are processes to close, show Welcome Message with a 60 second countdown before automatically closing.
    if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        Show-ADTInstallationWelcome -CloseProcesses $adtSession.AppProcessesToClose -CloseProcessesCountdown 60
    }

    ## Show Progress Message (with the default message).
    Show-ADTInstallationProgress

    ## <Perform Pre-Repair tasks here>


    ##================================================
    ## MARK: Repair
    ##================================================
    $adtSession.InstallPhase = $adtSession.DeploymentType

    ## Handle Zero-Config MSI repairs.
    if ($adtSession.UseDefaultMsi)
    {
        $ExecuteDefaultMSISplat = @{ Action = $adtSession.DeploymentType; FilePath = $adtSession.DefaultMsiFile }
        if ($adtSession.DefaultMstFile)
        {
            $ExecuteDefaultMSISplat.Add('Transforms', $adtSession.DefaultMstFile)
        }
        Start-ADTMsiProcess @ExecuteDefaultMSISplat
    }

    ## <Perform Repair tasks here>


    ##================================================
    ## MARK: Post-Repair
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Repair tasks here>
}


##================================================
## MARK: Initialization
##================================================

# Set strict error handling across entire operation.
$ErrorActionPreference = [System.Management.Automation.ActionPreference]::Stop
$ProgressPreference = [System.Management.Automation.ActionPreference]::SilentlyContinue
Set-StrictMode -Version 1

# Import the module and instantiate a new session.
try
{
    # Import the module locally if available, otherwise try to find it from PSModulePath.
    if (Test-Path -LiteralPath "$PSScriptRoot\PSAppDeployToolkit\PSAppDeployToolkit.psd1" -PathType Leaf)
    {
        Get-ChildItem -LiteralPath "$PSScriptRoot\PSAppDeployToolkit" -Recurse -File | Unblock-File -ErrorAction Ignore
        Import-Module -FullyQualifiedName @{ ModuleName = "$PSScriptRoot\PSAppDeployToolkit\PSAppDeployToolkit.psd1"; Guid = '8c3c366b-8606-4576-9f2d-4051144f7ca2'; ModuleVersion = '4.1.5' } -Force
    }
    else
    {
        Import-Module -FullyQualifiedName @{ ModuleName = 'PSAppDeployToolkit'; Guid = '8c3c366b-8606-4576-9f2d-4051144f7ca2'; ModuleVersion = '4.1.5' } -Force
    }

    # Open a new deployment session, replacing $adtSession with a DeploymentSession.
    $iadtParams = Get-ADTBoundParametersAndDefaultValues -Invocation $MyInvocation
    $adtSession = Remove-ADTHashtableNullOrEmptyValues -Hashtable $adtSession
    $adtSession = Open-ADTSession @adtSession @iadtParams -PassThru
}
catch
{
    $Host.UI.WriteErrorLine((Out-String -InputObject $_ -Width ([System.Int32]::MaxValue)))
    exit 60008
}


##================================================
## MARK: Invocation
##================================================

# Commence the actual deployment operation.
try
{
    # Import any found extensions before proceeding with the deployment.
    Get-ChildItem -LiteralPath $PSScriptRoot -Directory | & {
        process
        {
            if ($_.Name -match 'PSAppDeployToolkit\..+$')
            {
                Get-ChildItem -LiteralPath $_.FullName -Recurse -File | Unblock-File -ErrorAction Ignore
                Import-Module -Name $_.FullName -Force
            }
        }
    }

    # Invoke the deployment and close out the session.
    & "$($adtSession.DeploymentType)-ADTDeployment"
    Close-ADTSession
}
catch
{
    # An unhandled error has been caught.
    $mainErrorMessage = "An unhandled error within [$($MyInvocation.MyCommand.Name)] has occurred.`n$(Resolve-ADTErrorRecord -ErrorRecord $_)"
    Write-ADTLogEntry -Message $mainErrorMessage -Severity 3

    ## Error details hidden from the user by default. Show a simple dialog with full stack trace:
    # Show-ADTDialogBox -Text $mainErrorMessage -Icon Stop -NoWait

    ## Or, a themed dialog with basic error message:
    # Show-ADTInstallationPrompt -Message "$($adtSession.DeploymentType) failed at line $($_.InvocationInfo.ScriptLineNumber), char $($_.InvocationInfo.OffsetInLine):`n$($_.InvocationInfo.Line.Trim())`n`nMessage:`n$($_.Exception.Message)" -MessageAlignment Left -ButtonRightText OK -Icon Error -NoWait

    Close-ADTSession -ExitCode 60001
}