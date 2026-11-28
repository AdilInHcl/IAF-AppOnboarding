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
    [Switch]$NoDefer,

    [Parameter(Mandatory = $false)]
    [ValidateSet('RAPPS')]
    [System.String]$Platform,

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
    AppProcessesToClose = @("python","pythonw")  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM1276'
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

    ## Show Welcome Message, close processes if specified, allow up to 1 deferrals, verify there is enough disk space to complete the install, and persist the prompt.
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

    ##================================================
    ## Uninstalling previous version 1276_PSF_Python_3.13.2150.0_PKG_R1
    ##================================================
   
    If(Get-ADTApplication -Name "Python 3.13.2 (64-bit)")
    {
        if(Test-Path "$envProgramData\Package Cache\{2f6912bf-a96d-496e-9d97-7d9b771df28d}\python-3.13.2-amd64.exe")
        {
            Start-ADTProcess -Filepath "$envProgramData\Package Cache\{2f6912bf-a96d-496e-9d97-7d9b771df28d}\python-3.13.2-amd64.exe" -ArgumentList "/uninstall /quiet" -ErrorAction SilentlyContinue
        }
        if(Get-ADTApplication -ProductCode "{C7213DDA-56FA-4C9E-BA0C-1C907366F456}"){
        Start-ADTMsiProcess -Action 'UnInstall' -ProductCode "{C7213DDA-56FA-4C9E-BA0C-1C907366F456}" -ArgumentList '/QN /norestart' -LogFileName "1276_PSF_Python_3.13.2150.0_PKG_R1"
        }
        Remove-ADTFolder -Path "$envProgramData\Package Cache\{2f6912bf-a96d-496e-9d97-7d9b771df28d}" -ErrorAction SilentlyContinue
        
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{2f6912bf-a96d-496e-9d97-7d9b771df28d}" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1276_PSF_Python_3.13.2150.0_PKG_R1" -ErrorAction SilentlyContinue
    }

    ##================================================
    ## Uninstalling previous version 4068_PSF_Python_3.14.3150.0_PKG_R1
    ##================================================

    if(Get-ADTApplication -Name "Python 3.14.3 (64-bit)")
    {
        if(Test-Path "$envProgramData\Package Cache\{d91d5a08-1ddf-4529-909b-637a7fd19101}\python-3.14.3-amd64.exe")
        {
            Start-ADTProcess -Filepath "$envProgramData\Package Cache\{d91d5a08-1ddf-4529-909b-637a7fd19101}\python-3.14.3-amd64.exe" -ArgumentList "/uninstall /quiet"
        }
        if(Get-ADTApplication -ProductCode "{D1C302AD-2299-4673-987E-4BE725979548}"){
        Start-ADTMsiProcess -Action 'UnInstall' -ProductCode "{D1C302AD-2299-4673-987E-4BE725979548}" -ArgumentList '/qn /norestart' -LogFileName "4068_PSF_Python_3.14.3150.0_PKG_R1"
        }
        if(Test-Path "$envProgramFiles\Python314\*")
        {
            Remove-Item -Path "$envProgramFiles\Python314\*" -Force -Recurse -ErrorAction SilentlyContinue
        }

        $directoryInfo = "$envProgramFiles\Python314"
        if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramFiles\Python314" -ErrorAction SilentlyContinue
        } 

        Remove-ADTFolder -Path "$envProgramData\Package Cache\{d91d5a08-1ddf-4529-909b-637a7fd19101}" -ErrorAction SilentlyContinue

        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{d91d5a08-1ddf-4529-909b-637a7fd19101}" -ErrorAction SilentlyContinue 
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4068_PSF_Python_3.14.3150.0_PKG_R1" -ErrorAction SilentlyContinue
    }

    ##================================================
    ## Uninstalling previous version 4609_PSF_Python_3.14.5150.0_PKG_R1
    ##================================================

    if(Get-ADTApplication -Name "Python 3.14.5 (64-bit)")
    {
    if(Test-Path "$envProgramData\Package Cache\{2fc382fa-68a9-44f7-8851-98d7664255e6}\python-3.14.5-amd64.exe")
    {
        Start-ADTProcess -Filepath "$envProgramData\Package Cache\{2fc382fa-68a9-44f7-8851-98d7664255e6}\python-3.14.5-amd64.exe" -ArgumentList "/uninstall /quiet"
    }
    if(Get-ADTApplication -ProductCode "{A2CB2B82-276E-41CA-BD1D-FDA3F1FBD6BA}"){
    Start-ADTMsiProcess -Action 'UnInstall' -ProductCode "{A2CB2B82-276E-41CA-BD1D-FDA3F1FBD6BA}" -ArgumentList '/qn /norestart' -LogFileName "$($adtSession.AppID)"
    }
        Remove-ADTFolder -Path "$envProgramData\Package Cache\{2fc382fa-68a9-44f7-8851-98d7664255e6}" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{2fc382fa-68a9-44f7-8851-98d7664255e6}" -Recurse -ErrorAction SilentlyContinue
        
        if(Test-Path "$envProgramFiles\Python314\*")
        {
            Remove-Item -Path "$envProgramFiles\Python314\*" -Force -Recurse -ErrorAction SilentlyContinue
        }

        $directoryInfo = "$envProgramFiles\Python314"
        if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramFiles\Python314" -ErrorAction SilentlyContinue
        } 
    }

    #Remoing the previous version:

      $ARPs = Get-ADTApplication -Name "Python * (64-bit)" | select SystemComponent,DisplayVersion | Where-Object { $_.SystemComponent -eq "False" }
    
      If($ARPs.DisplayVersion -eq $($adtSession.AppVersion)){
       $uninstallCommand = $ARPs.QuietUninstallString
       Start-ADTProcess -FilePath "cmd.exe" -ArgumentList "/c `"$uninstallCommand`"" -CreateNoWindow 
       Start-Sleep -Seconds 60
      }
      if((Get-ADTApplication -Name "Python Launcher").DisplayVersion -lt $adtSession.AppVersion)
      {
      Uninstall-ADTApplication -Name "Python Launcher" -FilterScript { $_.Publisher -match 'Python Software Foundation' } -ApplicationType "MSI"
      }
      if(Test-Path "$envProgramFiles\Python*\*")
        {
            Remove-Item -Path "$envProgramFiles\Python*\*" -Force -Recurse -ErrorAction SilentlyContinue
        }

        $directoryInfo = "$envProgramFiles\Python*"
        if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramFiles\Python*" -ErrorAction SilentlyContinue
        }
        
    if(!(Get-ADTApplication -Name "Python Launcher")){
    $UninstallPaths = @(
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)

Get-ItemProperty $UninstallPaths -ErrorAction SilentlyContinue |
Where-Object {
    $_.DisplayName -like 'Python*' -and
    $_.DisplayName -like '*64-bit*' -and
    $_.SystemComponent -ne 1
} |
ForEach-Object {

    Write-Host "Found: $($_.DisplayName)"
    Write-Host "Deleting: $($_.PSPath)"

    try {
        if (Test-Path $_.PSPath) {
            Remove-Item -Path $_.PSPath -Recurse -Force -ErrorAction Stop
            Write-Host "Successfully deleted." -ForegroundColor Green
        }
        else {
            Write-Host "Registry key already removed." -ForegroundColor Yellow
        }
    }
    catch {
        Write-Host "Failed to delete key." -ForegroundColor Red
        Write-Host $_.Exception.Message
    }
}


    #Remove ARP:
    Start-ADTProcess -FilePath "$env:WinDir\regedit.exe" -ArgumentList "/s `"$($adtSession.DirFiles)\REMOVEARP.reg`"" 
    } 

    #Remove old branding:
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4068_PSF_Python_3.14.3150.0_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4609_PSF_Python_3.14.5150.0_PKG_R1" -ErrorAction SilentlyContinue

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

    $ARPs = Get-ADTApplication -Name 'Python Launcher'
    if (!([version]$($ARPs.DisplayVersion) -ge [version]$adtSession.AppVersion)){
    Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/quiet InstallAllUsers=1 PrependPath=1"
    Start-Sleep -Seconds 30
    Start-ADTProcess -FilePath "$env:WinDir\regedit.exe" -ArgumentList "/s `"$($adtSession.DirFiles)\ARP.reg`""
    $PythonInstallDir = "$envProgramdata\UninstallPython"
    if ($PythonInstallDir)
    {
        Remove-Item -Path "$PythonInstallDir\*" -Force -Recurse -ErrorAction SilentlyContinue
        Copy-ADTFile -Path "$($adtSession.DirFiles)\Uninstall\*" -Destination $PythonInstallDir
    }
    Else{
    # Creating the ProgramData\UninstallPython Folder 
          if(!(Test-Path "$envProgramdata\UninstallPython"))
          {
          New-ADTFolder -LiteralPath "$envProgramdata\UninstallPython"
          Copy-ADTFile -Path "$($adtSession.DirFiles)\Uninstall\*" -Destination $PythonInstallDir
          }
    }
    }
    else
    {
        Write-ADTLogEntry -message "Higher or same version of the application is installed. Skipping the installation."        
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
    
    #shortcut file:
    $ARPs = Get-ADTApplication -Name 'Python Launcher'
    if ([version]$($ARPs.DisplayVersion) -ge [version]$adtSession.AppVersion)
    {
    #Remove shortcuts:
    Remove-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Python 3.14\Python 3.14 Manuals (64-bit).lnk" -ErrorAction SilentlyContinue

    }


    ##====================
    #<Branding Registry>
    ##====================

   $ARPs = Get-ADTApplication -Name 'Python Launcher'
    if ([version]$($ARPs.DisplayVersion) -ge [version]$adtSession.AppVersion){
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }else{Write-ADTLogEntry -Message "Python app not found, Skipping Branding creation"
    }
    
    ## Display a message at the end of the install.
    #Show-ADTInstallationPrompt -Message "The installation of Test PSADT is completed. Kindly save all your work and reboot your machine for complete installation." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30
    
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

    $ARPs = Get-ADTApplication -Name "Python * (64-bit)" | select SystemComponent,DisplayVersion | Where-Object { $_.SystemComponent -eq "False" }
    
      If($ARPs.DisplayVersion -eq $($adtSession.AppVersion)){
       $uninstallCommand = $ARPs.QuietUninstallString
       Start-ADTProcess -FilePath "cmd.exe" -ArgumentList "/c `"$uninstallCommand`"" -CreateNoWindow 
       Start-Sleep -Seconds 60
      }
      
      if((Get-ADTApplication -Name "Python Launcher").DisplayVersion -eq $adtSession.AppVersion)
      {
      Uninstall-ADTApplication -Name "Python Launcher" -FilterScript { $_.Publisher -match 'Python Software Foundation' } -ApplicationType "MSI"
      }
      if(Test-Path "$envProgramFiles\Python*\*")
        {
            Remove-Item -Path "$envProgramFiles\Python*\*" -Force -Recurse -ErrorAction SilentlyContinue
        }

        $directoryInfo = "$envProgramFiles\Python*"
        if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramFiles\Python*" -ErrorAction SilentlyContinue
        }
        
    if(Test-Path -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Python 3.14")
        {
         Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Python 3.14" -ErrorAction SilentlyContinue
        }
    
    $PythonInstallDir = "$envProgramdata\UninstallPython"
    if ($PythonInstallDir)
    {
        Remove-Item -Path "$PythonInstallDir\*" -Force -Recurse -ErrorAction SilentlyContinue
    }

    if(!(Get-ADTApplication -Name "Python Launcher")){

    $UninstallPaths = @(
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    
    Get-ItemProperty $UninstallPaths -ErrorAction SilentlyContinue |
    Where-Object {
        $_.DisplayName -like 'Python*' -and
        $_.DisplayName -like '*64-bit*' -and
        $_.SystemComponent -ne 1
    } |
    ForEach-Object {
    
        Write-Host "Found: $($_.DisplayName)"
        Write-Host "Deleting: $($_.PSPath)"
    
        try {
            if (Test-Path $_.PSPath) {
                Remove-Item -Path $_.PSPath -Recurse -Force -ErrorAction Stop
                Write-Host "Successfully deleted." -ForegroundColor Green
            }
            else {
                Write-Host "Registry key already removed." -ForegroundColor Yellow
            }
        }
        catch {
            Write-Host "Failed to delete key." -ForegroundColor Red
            Write-Host $_.Exception.Message
        }
    }


    #Remove ARP:
    Start-ADTProcess -FilePath "$env:WinDir\regedit.exe" -ArgumentList "/s `"$($adtSession.DirFiles)\REMOVEARP.reg`"" 
    }

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    ##==========================
    #<Remove Branding Registry>
    ##==========================

    if(!(Get-ADTApplication -Name "Python Launcher"))
    {Branding-Key -Action "Delete"}
    else{Write-ADTLogEntry -Message "Python Launcher app found, Skipping Branding deletion"}
 
    ## Display a message at the end of the uninstall.
    #Show-ADTInstallationPrompt -Message "The uninstallation of Test PSADT is completed. Kindly save all your work and reboot your machine for complete removal." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30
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