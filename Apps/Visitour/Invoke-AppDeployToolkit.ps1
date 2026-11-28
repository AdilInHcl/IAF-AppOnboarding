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
    AppProcessesToClose = @()
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM3687'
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
    $saiwParams = @{
        AllowDefer = $true
        DeferTimes = $DeferCount
        CheckDiskSpace = $true
        PersistPrompt = $true
        ForceCountdown = 900
    }
    
    $filteredProcesses = (Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*VISITOUR Client 3.0 -*" }).Name
    $dynamicCloseProcesses = @()
    if ($filteredProcesses) {
        Write-ADTLogEntry -Message "Matching process found running. Preparing CloseProcesses..."
        
        $Name = $filteredProcesses -replace '\.exe$',''
        $dynamicCloseProcesses += @{
            Name = "$Name"
            Description = 'FLS VISITOUR Client 3.0'
        }
    }
    if ($dynamicCloseProcesses.Count -gt 0)
    {
        $saiwParams.Add('CloseProcesses', $dynamicCloseProcesses)
        Show-ADTInstallationWelcome @saiwParams
    }
    else {
        Write-ADTLogEntry -Message "No matching process found running."
    }

    ## <Perform Pre-Installation tasks here>

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File

    #Previous version uninstallation
    if(Test-Path "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe")
    {
        $InstalledVers = (Get-Item "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe").VersionInfo.FileVersionRaw
        ForEach($InstalledVer in $InstalledVers)
        {
            if([version]$InstalledVer -lt [version]$adtSession.AppVersion)
            {
                Write-ADTLogEntry -Message "A lower version of $($adtSession.AppVendor) $($adtSession.AppName) [$InstalledVer] is available on the device. Hence, upgrading it to the latest version [$($adtSession.AppVersion)]."

                Remove-Item -Path "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe" -Recurse -Force -ErrorAction SilentlyContinue

                Start-Sleep -Seconds 10
            }
        }
    }

    if(!(Test-Path "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe"))
    {
        if((Get-ChildItem "$envProgramFiles\FLS GmbH\" -Force -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramFiles\FLS GmbH" -ErrorAction SilentlyContinue
        }    

	    Remove-Item -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\FLS GmbH\VISITOUR Client 3.0 -*.lnk" -Recurse -Force -Erroraction SilentlyContinu

        if((Get-ChildItem "$envProgramData\Microsoft\Windows\Start Menu\Programs\FLS GmbH\" -Force -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\FLS GmbH" -ErrorAction SilentlyContinue
        }
    }

    ##Removing previous version Branding Registry:
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Visitour" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3687_FLS_Visitour_3.0_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4715_FLS_Visitour_7070.1090.1000_PKG_R1" -ErrorAction SilentlyContinue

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

    if(Test-Path "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe")
    {
        $Version = (Get-Item "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe").VersionInfo.FileVersionRaw | Sort-Object -Descending | Select-Object -First 1
        if(!([version]$Version -ge [version]$adtSession.AppVersion))
        {
            Copy-ADTFile -Path "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -Destination "$envProgramFiles\FLS GmbH" -ErrorAction SilentlyContinue
        }
        else{
            Write-ADTLogEntry -Message "A higher or equivalent version of $($adtSession.AppVendor) $($adtSession.AppName) [$Version] is already available on the device. Hence, skipping the installation."
        }
    }
    else{
        Copy-ADTFile -Path "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -Destination "$envProgramFiles\FLS GmbH" -ErrorAction SilentlyContinue
    }

    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>

    ##All user's configuration will be handled only with this if condition
    If($Platform -eq "RAPPS"){
        <#Write-ADTLogEntry -message "Platform - $Platform User configuration is being applied"
        
        ##### RAPPS User config - All the ps1 file should be copied ####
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
    
    if(Test-Path "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe")
    {
        $Version = (Get-Item "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe").VersionInfo.FileVersionRaw | Sort-Object -Descending | Select-Object -First 1
        if([version]$Version -ge [version]$adtSession.AppVersion)
        {
            #Create StartMenu Shortcut for Visitour 
            if(!(Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\FLS GmbH"))
            {
                New-ADTFolder -LiteralPath "$envProgramData\Microsoft\Windows\Start Menu\Programs\FLS GmbH" -ErrorAction SilentlyContinue
            }

            If(Test-Path "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 - $($Version).exe")
            {
                New-ADTShortcut -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\FLS GmbH\VISITOUR Client 3.0 - $($Version).lnk" -TargetPath "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 - $($Version).exe" -IconLocation "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 - $($Version).exe" -Description "FLS Visitour" -WorkingDirectory "$envProgramFiles\FLS GmbH"
            }
            
            #Creating ARP entry:
            Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'DisplayName' -Value "$($adtSession.AppVendor) $($adtSession.AppName)" -Type String
            Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'DisplayVersion' -Value "$($adtSession.AppVersion)" -Type String
            Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'Publisher' -Value "$($adtSession.AppVendor)" -Type String
            Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'UninstallString' -Value "Invoke-AppDeployToolkit.exe Uninstall" -Type String
            Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'NoModify' -Value '1' -Type Dword
            Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'NoRemove' -Value '1' -Type Dword
            Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'NoRepair' -Value '0' -Type Dword
            Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -Name 'DisplayIcon' -Value "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 - $($Version).exe" -Type String

            Branding-Key -Action "Create"
            If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
        }
        else{
            Write-ADTLogEntry -Message "$($adtSession.AppVendor) $($adtSession.AppName) app not found, skipping branding creation."
        }
    }
    else{
        Write-ADTLogEntry -Message "$($adtSession.AppVendor) $($adtSession.AppName) app not found, skipping branding creation."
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
    
    # Close process using command line
    $filteredProcesses = (Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*VISITOUR Client 3.0 -*" }).Name
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $Name = $filteredProcesses -replace '\.exe$',''
            Show-ADTInstallationWelcome -CloseProcesses "$Name" -Silent
            Write-ADTLogEntry -Message "Process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "Process not found or not matching the specific file path [$FilePath]."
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

    if(Test-Path "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe")
    {
        Remove-Item -Path "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe" -Recurse -Force -ErrorAction SilentlyContinue

        if((Get-ChildItem "$envProgramFiles\FLS GmbH\" -Force -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramFiles\FLS GmbH" -ErrorAction SilentlyContinue
        }    

	    Remove-Item -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\FLS GmbH\VISITOUR Client 3.0 -*.lnk" -Recurse -Force -Erroraction SilentlyContinu

        if((Get-ChildItem "$envProgramData\Microsoft\Windows\Start Menu\Programs\FLS GmbH\" -Force -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\FLS GmbH" -ErrorAction SilentlyContinue
        }
    }

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>
    
    ##==========================
    #<Remove Branding Registry>
    ##==========================
    
    if(Test-Path "$envProgramFiles\FLS GmbH\VISITOUR Client 3.0 -*.exe")
    {
        Write-ADTLogEntry -Message "$($adtSession.AppVendor) $($adtSession.AppName) app found, skipping branding deletion."
    }
    else{
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -ErrorAction SilentlyContinue
        Branding-Key -Action "Delete"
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