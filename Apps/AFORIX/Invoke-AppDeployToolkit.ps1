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
    AppLang = 'ES'
    AppRevision = '01'
    AppSuccessExitCodes = @(0)
    AppRebootExitCodes = @(1641, 3010)
    AppProcessesToClose = @()  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM4883'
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
    $jarFilePath = "AFORIX"
    $javaProcesses = Get-CimInstance Win32_Process -Filter "Name='javaw.exe'"
    $filteredProcesses = $javaProcesses | Where-Object {
        $_.CommandLine -like "*$jarFilePath*"
    }
    $dynamicCloseProcesses = @()
    if ($filteredProcesses) {
        Write-ADTLogEntry "Matching Java process found. Preparing CloseProcesses..."
        $dynamicCloseProcesses += @{
            Name = 'javaw'
            Description = 'AFORIX'
        }
    }
    if ($dynamicCloseProcesses.Count -gt 0)
    {
        $saiwParams.Add('CloseProcesses', $dynamicCloseProcesses)
        Show-ADTInstallationWelcome @saiwParams
    }
    else
    {
        Write-ADTLogEntry "No matching Java process found"
    }

    ## <Perform Pre-Installation tasks here>

    #Close app prompt for filtered process via commandline



    ################################ Uninstall previous version  #############################

    #Uninstallation begins
    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File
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

            if ($App.DisplayName -like '*AFORIX*')
            {
                $uninstallString = $App.UninstallString
                $DisplayVer = $App.DisplayVersion

                Write-ADTLogEntry -Message "Found AFORIX under SID [$($UserSID.PSChildName)] Version [$DisplayVer]"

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
        if ([version]$DisplayVer -lt [version]$adtSession.AppVersion)
        {
            if (($uninstallString -like '*.exe*') -and ($uninstallString -notlike '*Msiexec.exe*'))
            {
                try
                {
                    $uninstallExe = $uninstallString.Trim('"').Trim()

                    Write-ADTLogEntry -Message "Attempting to uninstall AFORIX version [$DisplayVer] using [$uninstallExe]"

                    Start-ADTProcess `
                        -FilePath $uninstallExe `
                        -ArgumentList '/VERYSILENT' `
                        -CreateNoWindow `
                        -ErrorAction SilentlyContinue

                    Remove-ADTFile -Path "$envCommonStartMenuPrograms\AFORIX\AFORIX.lnk"

                    $PSChild = $App.PSChildName

                    Invoke-ADTAllUsersRegistryAction -ScriptBlock {

                    Remove-ADTRegistryKey -SID $_.SID -Key "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\$PSChild" -ErrorAction SilentlyContinue

                    }

                    if ((Get-ChildItem "$envCommonStartMenuPrograms\AFORIX" -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                    {
                        Remove-ADTFolder -Path "$envCommonStartMenuPrograms\AFORIX" -ErrorAction SilentlyContinue
                    }

                    Remove-ADTFolder -Path "$envProgramFiles\AFORIX\Documentacion" -ErrorAction SilentlyContinue
                    Remove-ADTFolder -Path "$envProgramFiles\AFORIX\java_vm" -ErrorAction SilentlyContinue
                    Remove-ADTFolder -Path "$envProgramFiles\AFORIX\lib" -ErrorAction SilentlyContinue
                    Remove-ADTFolder -Path "$envProgramFiles\AFORIX\temp" -ErrorAction SilentlyContinue

                    if ((Get-ChildItem "$envProgramFiles\AFORIX" -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                    {
                        Remove-ADTFolder -Path "$envProgramFiles\AFORIX" -ErrorAction SilentlyContinue
                    }

                    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -ErrorAction SilentlyContinue

                    

                    Write-ADTLogEntry -Message "Successfully uninstalled user-installed AFORIX version [$DisplayVer]"
                }
                catch
                {
                    Write-ADTLogEntry -Message "Uninstallation of user-installed AFORIX failed: $_"
                }
            }
            else
            {
                Write-ADTLogEntry -Message "AFORIX found but uninstall string is not a supported EXE uninstall: [$uninstallString]"
            }
        }
        else
        {
            Write-ADTLogEntry -Message "Installed AFORIX version [$DisplayVer] meets or exceeds required version [$($adtSession.AppVersion)]. No uninstall required."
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
    Write-ADTLogEntry -Message "No installed AFORIX found in any loaded HKU hive."
}
    
   

    #folder & reg cleanup
    $LogU = Get-ADTLoggedOnUser
    $LUname = $LogU.Username
    

    Remove-ADTFile -Path "$envSystemdrive\Users\$LUname\Desktop\AFORIX.lnk"

    Remove-ADTFile -Path "$envSystemdrive\Users\$LUname\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\AFORIX\AFORIX.lnk"

    

    

   

    ######################################################################### Uninstallation Ends ###################################################################################



   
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

$AforixApp = $null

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

            if ($App.DisplayName -like '*AFORIX*')
            {
                $AforixApp = $App

                Write-ADTLogEntry -Message "Found AFORIX under SID [$($UserSID.PSChildName)] Version [$($App.DisplayVersion)]"

                break
            }
        }

        if ($AforixApp)
        {
            break
        }
    }

    if ($AforixApp)
    {
        break
    }
}

if ($AforixApp)
{
    $DisplayVer = $AforixApp.DisplayVersion

    Write-ADTLogEntry -Message "Found AFORIX version [$DisplayVer]."

    try
    {
        if (!([version]$DisplayVer -ge [version]$adtSession.AppVersion))
        {
            Write-ADTLogEntry -Message "Installed version [$DisplayVer] is lower than required version [$($adtSession.AppVersion)]. Proceeding with installation."

            Start-ADTProcess `
                -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" `
                -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /DIR=`"$envProgramFiles\AFORIX`""
        }
        else
        {
            Write-ADTLogEntry -Message "A higher or equivalent version [$DisplayVer] of AFORIX is already installed. Skipping installation."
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
    Write-ADTLogEntry -Message "AFORIX was not found under any loaded HKU SID. Proceeding with installation."

    Start-ADTProcess `
        -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" `
        -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /DIR=`"$envProgramFiles\AFORIX`""
}

    
    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>

    ##All user's configuration will be handled only with this if condition
    If($Platform -eq "RAPPS"){
        <#Write-ADTLogEntry -message "Platform - $Platform User configuration is being applied"
        
        #####RAPPS User config####

 
        #####All the ps1 file should be copied ########
        If(Test-Path "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"){}
        else{
            New-ADTFolder -LiteralPath "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"
        }

        Copy-ADTFile -Path "$($adtSession.DirFiles)\RAPPS\*" -Destination "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"#>
    }
    else{
       <# Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."
        
        ##### User config ###########
        
        ##### For all user related configuration in AMC & AVCC, config should be handled for Default profile also (If it's a Coreapp or It's for Device base Installation)
        #>	
		
    }

        if (Test-Path "$envProgramFiles\AFORIX")
        {
        New-ADTFolder -LiteralPath "$envCommonStartMenuPrograms\AFORIX"   
        Write-ADTLogEntry -Message "Need to create a shortcut as none exists" -Source "Create a shortcut"
        New-ADTShortcut -Path "$envCommonStartMenuPrograms\AFORIX\AFORIX.lnk" -TargetPath "$envProgramFiles\AFORIX\AFORIX.exe" -IconLocation "$envProgramFiles\AFORIX\images\AFORIX.ico" -WorkingDirectory "$envProgramFiles\AFORIX\"
        }
    

   ##====================
    #<Branding Registry>
    ##====================

    $AforixApp = $null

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

            if ($App.DisplayName -like '*AFORIX*')
            {
                $AforixApp = $App

                Write-ADTLogEntry -Message "Found AFORIX under SID [$($UserSID.PSChildName)] Version [$($App.DisplayVersion)]"

                break
            }
        }

        if ($AforixApp)
        {
            break
        }
    }

    if ($AforixApp)
    {
        break
    }
}

    if ($AforixApp)
    {
    $DisplayVer = $AforixApp.DisplayVersion

    If([version]$DisplayVer -ge [version]$adtSession.AppVersion)

    {

    Branding-Key -Action "Create"
    If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }

    }


    }

    if (Test-Path "$envProgramFiles\AFORIX") 
    {

        ### Providing Folder permissions 

        
        Start-ADTProcess -FilePath "icacls.exe" -ArgumentList "`"$envProgramFiles\AFORIX`" /grant *S-1-5-32-545:(W) /T /C" -CreateNoWindow -ErrorAction SilentlyContinue



        #Creating ARP entry:
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayName' -Value "$($adtSession.AppName)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayVersion' -Value "$($adtSession.AppVersion)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'Publisher' -Value "$($adtSession.AppVendor)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'UninstallString' -Value "Invoke-AppDeployToolkit.exe Uninstall" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoModify' -Value '1' -Type Dword
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoRemove' -Value '1' -Type Dword
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoRepair' -Value '0' -Type Dword        
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayIcon' -Value "$envProgramFiles\AFORIX\images\AFORIX.ico" -Type String
        
    }

    else
    {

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


    ## <Perform Pre-Uninstallation tasks here> 

    
    # Define the path to the .cmd file
        $cmdFilePath = "AFORIX"
     
        # Get all cmd processes
        $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='javaw.exe'"
        # Filter processes based on the .cmd file path in the command line
        $filteredProcesses = $cmdProcesses | Where-Object {
            $_.CommandLine -like "*$cmdFilePath*"
        }
        # Terminate the filtered process and print command line
        if ($filteredProcesses) {
            $filteredProcesses | ForEach-Object {
                $commandLine = $_.CommandLine
                $_.Terminate()
                Write-Host "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
            }
        } else {
            Write-Host "CMD process not found or not matching the specific .cmd file path."
        }
     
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

    $AforixApp = $null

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

            if ($App.DisplayName -like '*AFORIX*')
            {
                $AforixApp = $App

                Write-ADTLogEntry -Message "Found AFORIX under SID [$($UserSID.PSChildName)] Version [$($App.DisplayVersion)]"

                break
            }
        }

        if ($AforixApp)
        {
            break
        }
    }

    if ($AforixApp)
    {
        break
    }
}

    if ($AforixApp)
    {
    $UninstallFile = $AforixApp.UninstallString.Trim('"').Trim()

    If(Test-Path "$UninstallFile")
    {
    Start-ADTProcess -FilePath "$UninstallFile" -ArgumentList "/VERYSILENT"

    $PSChild = $AforixApp.PSChildName

    Invoke-ADTAllUsersRegistryAction -ScriptBlock {

    Remove-ADTRegistryKey -SID $_.SID -Key "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\$PSChild" -ErrorAction SilentlyContinue

    }
    }
    }
    else{
    Write-ADTLogEntry -Message "AFORIX app not found, Skipping Uninstallation"    
    }
    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>
    
    ##==========================
    #<Remove Branding Registry>
    ##==========================

    $AforixApp = $null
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

            if ($App.DisplayName -like '*AFORIX*')
            {
                $AforixApp = $App

                Write-ADTLogEntry -Message "Found AFORIX under SID [$($UserSID.PSChildName)] Version [$($App.DisplayVersion)]"

                break
            }
        }

        if ($AforixApp)
        {
            break
        }
    }

    if ($AforixApp)
    {
        break
    }
}

    if (!($AforixApp))
    
    {

    Remove-ADTFile -Path "$envCommonStartMenuPrograms\AFORIX\AFORIX.lnk"

    if((Get-ChildItem "$envCommonStartMenuPrograms\AFORIX" -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
    {
    Remove-ADTFolder -Path "$envCommonStartMenuPrograms\AFORIX" -ErrorAction SilentlyContinue
    }

    Remove-ADTFolder -Path "$envProgramFiles\AFORIX\Documentacion"
    Remove-ADTFolder -Path "$envProgramFiles\AFORIX\java_vm"
    Remove-ADTFolder -Path "$envProgramFiles\AFORIX\lib"
    Remove-ADTFolder -Path "$envProgramFiles\AFORIX\temp"

    if((Get-ChildItem "$envProgramFiles\AFORIX" -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
    {

    Remove-ADTFolder -Path "$envProgramFiles\AFORIX"

    }

    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)"
    
    Branding-Key -Action "Delete"}
    else{
    Write-ADTLogEntry -Message "AFORIX app found, Skipping Branding deletion"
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