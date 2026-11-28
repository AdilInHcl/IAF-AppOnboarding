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
    [ValidateRange(0,5)]
    [Int]$DeferCount = 1,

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
    FamilyID = 'FAM5639'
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

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File
  
    #Previous version uninstallation:


    $PythonVersion = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Python\PythonCore\3.13" -ErrorAction SilentlyContinue).Version

     if([version]$PythonVersion -lt [version]$($adtSession.AppVersion))
     {
        
        Uninstall-ADTApplication -Name "Python 3.13.* (64-bit)" -FilterScript { $_.Publisher -match "$($adtSession.AppVendor)"} -ArgumentList "/uninstall /quiet"

        Remove-ADTRegistryKey -Key "HKLM:\SOFTWARE\Python\PythonCore\3.13" -Recurse

        #Folder cleanup:
        if (Test-Path -Path "$envProgramFiles\Python313"){
            Remove-ADTFolder -Path "$envProgramFiles\Python313" -ErrorAction SilentlyContinue
        }

        #Delete the backup Uninstaller exe:
        Remove-ADTFolder -Path "$envProgramData\UninstallPython313"

        #Remove ARP entry:
        #$PythonDisplayname = (Get-ItemProperty -Path "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python 3.13.* (64-bit)" -ErrorAction SilentlyContinue).DisplayName
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $PythonVersion (64-Bit)" -Recurse -ErrorAction SilentlyContinue
     
        if (Test-Path -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Python 3.13"){
            Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Python 3.13"
        }

     }

     else
     {
         Write-ADTLogEntry -Message "Python is not installed or Higher version already exists."
     }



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

    $PythonVersion = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Python\PythonCore\3.13" -ErrorAction SilentlyContinue).Version

    if (([version]$PythonVersion -lt [version]$($adtSession.AppVersion)) -or ($null -eq [version]$PythonVersion))
    {
        Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/quiet InstallAllUsers=1 PrependPath=1 /log `"$envProgramData\AZMDM\Python_$($adtSession.AppVersion)_Install.log`""
        Start-Sleep -Seconds 30

        #Shortcut remove:
        Remove-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Python 3.13\Python 3.13 Manuals (64-bit).lnk" -ErrorAction SilentlyContinue

      }
    else
    {
        Write-ADTLogEntry -Message "Python $($adtSession.AppVersion) already installed. Skipping installation."
    }


    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    # Backup source installer
    if (!(Test-Path "$envProgramData\UninstallPython313\$($adtSession.InstallerName)"))
     {
        New-ADTFolder -Path "$envProgramData\UninstallPython313"
        Copy-ADTFile -Path "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -Destination "$envProgramData\UninstallPython313" 
     }

    ##All user's configuration will be handled only with this if condition
    If($Platform -eq "RAPPS"){
        <#Write-ADTLogEntry -message "Platform - $Platform User configuration is being applied"
        
        #####RAPPS User config####

 
       <# Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."
        
        ##### User config ###########
        
        ##### For all user related configuration in AMC & AVCC, config should be handled for Default profile also (If it's a Coreapp or It's for Device base Installation)
        #>
    }
        
    ##====================
    #<Branding Registry>
    ##====================
    #ARP

    $PythonVersion = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Python\PythonCore\3.13" -ErrorAction SilentlyContinue).Version

    if ([version]$PythonVersion -ge [version]$($adtSession.AppVersion))
    {

        #ARP Uninstall button suppress:
        $ARPs = Get-ADTApplication -Name "Python *"
        ForEach ($ARP in $ARPs){If ($($ARP.PSPath)) {
            Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
            Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRepair" -Value "0" -Type DWord
        }}
        
        #Creating ARP entry:
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $($adtSession.AppVersion) (64-bit)" -Name 'DisplayName' -Value "Python $($adtSession.AppVersion) (64-bit)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $($adtSession.AppVersion) (64-bit)" -Name 'DisplayVersion' -Value "$($adtSession.AppVersion)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $($adtSession.AppVersion) (64-bit)" -Name 'Publisher' -Value "$($adtSession.AppVendor)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $($adtSession.AppVersion) (64-bit)" -Name 'UninstallString' -Value "$envProgramData\UninstallPython313\$($adtSession.InstallerName)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $($adtSession.AppVersion) (64-bit)" -Name 'NoModify' -Value '1' -Type Dword
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $($adtSession.AppVersion) (64-bit)" -Name 'NoRemove' -Value '1' -Type Dword
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $($adtSession.AppVersion) (64-bit)" -Name 'NoRepair' -Value '0' -Type Dword        
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $($adtSession.AppVersion) (64-bit)" -Name 'DisplayIcon' -Value "$envProgramData\UninstallPython313\$($adtSession.InstallerName)" -Type String


        #branding Key:
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppID)" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
        
    }
    else
    {
        Write-ADTLogEntry -Message "Python version $($adtSession.AppVersion) not found in registry. Skipping branding creation."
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
    $Defertime = 900
    $saiwParams = @{
        AllowDefer = $true
        DeferTimes = $DeferCount
        CheckDiskSpace = $true
        PersistPrompt = $true
        ForceCountdown = $Defertime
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
    
     
     $PythonVersion = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Python\PythonCore\3.13" -ErrorAction SilentlyContinue).Version

     if([version]$PythonVersion -eq [version]$($adtSession.AppVersion))
     {

        Uninstall-ADTApplication -Name "Python $($adtSession.AppVersion) (64-bit)" -FilterScript { $_.Publisher -match "$($adtSession.AppVendor)"} -ArgumentList "/uninstall /quiet"
  
     }

     Else
     {
        Write-ADTLogEntry -Message "Python $($adtSession.AppVersion) Doesn't exists. Skipping Python Uninstallation."
     }

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    $PythonVersion = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Python\PythonCore\3.13" -ErrorAction SilentlyContinue).Version

    if(!([version]$PythonVersion -eq [version]$($adtSession.AppVersion))){
        Remove-ADTRegistryKey ` -Key "HKLM:\SOFTWARE\Python\PythonCore\3.13" -Recurse

        #Folder cleanup:
        if (Test-Path -Path "$envProgramFiles\Python313"){
            Remove-ADTFolder -Path "$envProgramFiles\Python313" -ErrorAction SilentlyContinue
        }
    }


    if((Get-ChildItem "HKLM:\SOFTWARE\Python\PythonCore" -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0) 
    {
        if(Get-ADTApplication -Name "Python Launcher")
        {
            Uninstall-ADTApplication -Name "Python Launcher" -FilterScript { $_.Publisher -match 'Python Software Foundation' } -ApplicationType "MSI"
        }
        
    }

     if(!(Test-Path "HKLM:\SOFTWARE\Python\PythonCore\3.13"))
     {
        Remove-ADTFolder -Path "$envProgramData\UninstallPython313" 
        
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Python $($adtSession.AppVersion) (64-bit)" -Recurse -ErrorAction SilentlyContinue

        if (Test-Path -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Python 3.13"){
            Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Python 3.13"
        }


        ##==========================
        #<Remove Branding Registry>
        ##==========================
        Branding-Key -Action "Delete"

     }
     else
     {
         Write-ADTLogEntry -Message "Python $($adtSession.AppVersion) still exists. Skipping branding deletion."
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