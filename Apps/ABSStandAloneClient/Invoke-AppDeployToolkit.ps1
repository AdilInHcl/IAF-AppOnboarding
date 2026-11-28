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
    [ValidateRange(0,5)]
    [Int]$DeferCount = 1,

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
    AppProcessesToClose = @()  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM2975'
    Platform = 'AMC and AVC'

    # Install Titles (Only set here to override defaults set by the toolkit).
    InstallName = ""
    InstallTitle = " "

    # Script variables.
    DeployAppScriptFriendlyName = $MyInvocation.MyCommand.Name
    DeployAppScriptParameters = $PSBoundParameters
    DeployAppScriptVersion = '4.1.5'
    DeployAppScriptDate = '2025-02-11'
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

    ## If there are processes to close, show Welcome Message with a 10 minutes countdown before automatically closing.
    $saiwParams = @{
        AllowDefer = $true
        DeferTimes = $DeferCount
        CheckDiskSpace = $true
        PersistPrompt = $true
        ForceCountdown = 900
    }
    if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        $saiwParams.Add('CloseProcesses', $adtSession.AppProcessesToClose)
 
        Show-ADTInstallationWelcome @saiwParams
    } 

    ## <Perform Pre-Installation tasks here>

    #Close processes and services:
 
       $partialCommandLine = "$envProgramFilesx86\SAC"
           # Get all processes that contain the partial command line argument
           $processes = Get-WmiObject Win32_Process | Where-Object { $_.CommandLine -like "*$partialCommandLine*" }
           # Check if any processes were found
           if ($processes) {
               foreach ($process in $processes) {
                   Write-Host "Found process: $($process.Name) with ID: $($process.ProcessId) and CommandLine: $($process.CommandLine)"
                   # Attempt to kill the process
                   try {
                       Stop-Process -Id $process.ProcessId -Force
                   } catch {
                       Write-Host "Failed to kill process with ID: $($process.ProcessId). Error: $_"
                   }
               }
           } 
   
            $targetFolder = "$envProgramFilesx86\SAC"
            Get-CimInstance Win32_Process | Where-Object {
                ($_.ExecutablePath -like "$targetFolder*") -or
                ($_.CommandLine -like "*$targetFolder*")
            } | ForEach-Object {
                Write-Host "Stopping process: $($_.Name) (PID: $($_.ProcessId))"
                Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
            }  

            $targetFolder = "de.allianz.abs.adag.setup-2.7.1.jar"
            Get-CimInstance Win32_Process | Where-Object {
                ($_.ExecutablePath -like "$targetFolder*") -or
                ($_.CommandLine -like "*$targetFolder*")
            } | ForEach-Object {
                Write-Host "Stopping process: $($_.Name) (PID: $($_.ProcessId))"
                Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
            } 
            $targetFolder = "de.allianz.abs.adag.setup-2.7.2.jar"
            Get-CimInstance Win32_Process | Where-Object {
                ($_.ExecutablePath -like "$targetFolder*") -or
                ($_.CommandLine -like "*$targetFolder*")
            } | ForEach-Object {
                Write-Host "Stopping process: $($_.Name) (PID: $($_.ProcessId))"
                Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
            }
            $targetFolder = "commons-codec-1.11.jar"
            Get-CimInstance Win32_Process | Where-Object {
                ($_.ExecutablePath -like "$targetFolder*") -or
                ($_.CommandLine -like "*$targetFolder*")
            } | ForEach-Object {
                Write-Host "Stopping process: $($_.Name) (PID: $($_.ProcessId))"
                Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
            } 
            
            if (Test-Path "$envProgramFilesX86\SAC")
        {
        Write-ADTLogEntry -Message "Removing old SAC installation..."

        try
        {
        Get-Process | Where-Object { $_.ProcessName -like "SAC*" } | Stop-Process -Force -ErrorAction SilentlyContinue
        Get-Process | Where-Object { $_.ProcessName -like "java" } | Stop-Process -Force -ErrorAction SilentlyContinue

        Remove-Item "$envProgramFilesX86\SAC" -Recurse -Force -ErrorAction Stop
        }
        catch
        {
        Write-ADTLogEntry -Message "Initial removal failed. Retrying with CMD."

        #Start-ADTProcess -Path "$envComSpec" -ArgumentList "/c rmdir /s /q `"$envProgramFilesX86\SAC`"" -WindowStyle Hidden
        }
        }
        try {

        $PomFiles = Get-ChildItem "${env:ProgramFiles(x86)}\SAC*" -Recurse -Force -ErrorAction Stop |

        Where-Object { $_.Name -eq "pom.properties" }

        if ($PomFiles) {

        $PomFiles | ForEach-Object {

        Write-ADTLogEntry -Message "Found pom.properties: $($_.FullName)"

        }

        }

        else {

        Write-ADTLogEntry -Message "No pom.properties files found."

        }

        }

        catch {

        Write-ADTLogEntry -Message "No pom.properties files found or path unavailable."

        }   
         
        Remove-Item -Path "$envProgramFilesx86\SAC" -Recurse -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 20
        Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\SAC" -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 05

                
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\2975_Allianz_ABSStandAloneClient_2.5.2_PKG_R1" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\2975_Allianz_ABSStandAloneClient_2.5.2_PKG_R2" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4292_Allianz_ABSStandAloneClient_2.7.0_PKG_R1" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4292_Allianz_ABSStandAloneClient_2.7.0_PKG_R2" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4727_Allianz_ABSStandAloneClient_2.7.1_PKG_R1" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\5331_Allianz_ABSStandAloneClient_2.7.2_PKG_R1" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\5331_Allianz_ABSStandAloneClient_2.7.2_PKG_R2" -ErrorAction SilentlyContinue
    
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\ABS Stand Alone Client" -ErrorAction SilentlyContinue

            Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\SAC" -ErrorAction SilentlyContinue
 
        Start-Sleep -Seconds 10
        ## Removing Branding    
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -ErrorAction SilentlyContinue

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

    If(!(Test-Path "$envProgramFilesx86\SAC")) {
        New-ADTFolder -Path "$envProgramFilesx86\SAC"    
        }
    Expand-Archive -LiteralPath "$($adtSession.DirFiles)\sac320_jdk.zip" -DestinationPath "$envProgramFilesx86\SAC\" -Force -ErrorAction SilentlyContinue

        if(!(Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\SAC")) {
            New-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\SAC"
        }
       
        Copy-ADTFile -Path "$($adtSession.DirFiles)\ABS Stand Alone Client.lnk" -Destination "$envProgramData\Microsoft\Windows\Start Menu\Programs\SAC\" -ErrorAction SilentlyContinue
        
    
    
    
    # Run Kerberos registry
    Start-ADTProcess -FilePath "reg.exe" -ArgumentList "import `"$($adtSession.DirFiles)\Kerberos.reg`"" 
    
   #Granting access to the C:\Program Files(x86)\SAC    
    if (Test-Path "$envProgramFilesx86\SAC")
    {
        $Path = "$envProgramFilesx86\SAC"
        $UsersGroup = (New-Object System.Security.Principal.SecurityIdentifier("S-1-5-32-545")).Translate([System.Security.Principal.NTAccount])
        $Acl = Get-Acl -Path $Path
        $AccessRule = New-Object System.Security.AccessControl.FileSystemAccessRule($UsersGroup,"FullControl","ContainerInherit,ObjectInherit","None","Allow")
        $Acl.SetAccessRule($AccessRule)
        Set-Acl -Path $Path -AclObject $Acl

        Write-ADTLogEntry "Permissions successfully updated for the 'Users' on [$Path]."

        Start-Sleep -Seconds 3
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
       <# Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."#>
    }

    
    ##====================
    #<Branding Registry>
    ##====================

    If((Test-Path "$envProgramFilesx86\SAC\setup.cmd"))
    { 
    ##Creating ARP entry:  
    Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayName' -Value "$($adtSession.AppName)" -Type String
    Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayVersion' -Value "$($adtSession.AppVersion)" -Type String
    Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'Publisher' -Value "$($adtSession.AppVendor)" -Type String
    Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'UninstallString' -Value "Invoke-AppDeployToolkit.exe Uninstall" -Type String
    Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoModify' -Value '1' -Type Dword
    Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoRemove' -Value '1' -Type Dword
    Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoRepair' -Value '1' -Type Dword
    Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'Comments' -Value "$($adtSession.AppName) $($adtSession.AppVersion)" -Type String
    Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayIcon' -Value "$envProgramFilesX86\SAC\SAC.ico" -Type String
 
        
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppID)" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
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
        $targetFolder = "$envProgramFilesx86\SAC"
        Get-CimInstance Win32_Process | Where-Object {
            ($_.ExecutablePath -like "$targetFolder*") -or
            ($_.CommandLine -like "*$targetFolder*")
        } | ForEach-Object {
            Write-Host "Stopping process: $($_.Name) (PID: $($_.ProcessId))"
            Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
        }  

        $targetFolder = "de.allianz.abs.adag.setup-2.7.2.jar"
        Get-CimInstance Win32_Process | Where-Object {
            ($_.ExecutablePath -like "$targetFolder*") -or
            ($_.CommandLine -like "*$targetFolder*")
        } | ForEach-Object {
            Write-Host "Stopping process: $($_.Name) (PID: $($_.ProcessId))"
            Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
        }
        $targetFolder = "commons-codec-1.11.jar"
        Get-CimInstance Win32_Process | Where-Object {
            ($_.ExecutablePath -like "$targetFolder*") -or
            ($_.CommandLine -like "*$targetFolder*")
        } | ForEach-Object {
            Write-Host "Stopping process: $($_.Name) (PID: $($_.ProcessId))"
            Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
        } 
        $partialCommandLine = "$envProgramFilesx86\SAC"
        # Get all processes that contain the partial command line argument
        $processes = Get-WmiObject Win32_Process | Where-Object { $_.CommandLine -like "*$partialCommandLine*" }
        # Check if any processes were found
        if ($processes) {
            foreach ($process in $processes) {
                Write-Host "Found process: $($process.Name) with ID: $($process.ProcessId) and CommandLine: $($process.CommandLine)"
                # Attempt to kill the process
                try {
                    Stop-Process -Id $process.ProcessId -Force
                } catch {
                    Write-Host "Failed to kill process with ID: $($process.ProcessId). Error: $_"
                }
            }
        }
        if (Test-Path "$envProgramFilesX86\SAC")
    {
    Write-ADTLogEntry -Message  "Removing old SAC installation..."

    try
    {
    Get-Process | Where-Object { $_.ProcessName -like "SAC*" } | Stop-Process -Force -ErrorAction SilentlyContinue
    Get-Process | Where-Object { $_.ProcessName -like "java" } | Stop-Process -Force -ErrorAction SilentlyContinue

    Remove-ADTFolder -Path "$envProgramFilesx86\SAC"
    }
    catch
    {
    Write-ADTLogEntry -Message "Initial removal failed. Retrying with CMD."

    #Start-ADTProcess -Path "$envComSpec" -ArgumentList "/c rmdir /s /q `"$envProgramFilesX86\SAC`"" -WindowStyle Hidden
    }
    }
    try {

    $PomFiles = Get-ChildItem "${env:ProgramFiles(x86)}\SAC*" -Recurse -Force -ErrorAction Stop |

    Where-Object { $_.Name -eq "pom.properties" }

    if ($PomFiles) {

    $PomFiles | ForEach-Object {

    Write-ADTLogEntry -Message "Found pom.properties: $($_.FullName)"

    }

    }

    else {

    Write-ADTLogEntry -Message "No pom.properties files found."

    }

    }

    catch {

    Write-ADTLogEntry -Message "No pom.properties files found or path unavailable."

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
        If((Test-Path "$envProgramFilesx86\SAC\setup.cmd")){
        Remove-Item -Path "$envProgramFilesx86\SAC" -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\SAC\ABS Stand Alone Client.lnk")
        {
        Remove-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\SAC\ABS Stand Alone Client.lnk" -ErrorAction SilentlyContinue
        }
         $directoryInfo = "$envProgramData\Microsoft\Windows\Start Menu\Programs\SAC"

        if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path $directoryInfo -ErrorAction SilentlyContinue
        }
        Start-Sleep -Seconds 10
        ## Removing Branding    
       


    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    ##==========================
    #<Remove Branding Registry>
    ##==========================
    If(!(Test-Path "$envProgramFilesx86\SAC\setup.cmd"))
    {
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)"
        Branding-Key -Action "Delete"
    }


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