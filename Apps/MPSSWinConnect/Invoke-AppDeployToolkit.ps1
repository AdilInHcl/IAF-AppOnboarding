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
    AppLang = 'DE'
    AppRevision = '01'
    AppSuccessExitCodes = @(0)
    AppRebootExitCodes = @(1641, 3010)
    AppProcessesToClose = @('mpss_startcenter')  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM2487'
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
    if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        $saiwParams.Add('CloseProcesses', $adtSession.AppProcessesToClose)
 
        Show-ADTInstallationWelcome @saiwParams
    }

    ## <Perform Pre-Installation tasks here>

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File
  

  $Version = Get-Content -Path "$($adtSession.DirFiles)\Version.txt"

    #Previous version uninstallation

  $Apps = @(
    @{
        Name         = "MPSS WinConnect*"
        VersionFile  = "Version.txt"
        InstalledFile = "$env:ProgramFiles\mpssRoot\mpss\dllProd\mpss_Startcenter.exe"
    }
   )
    
   foreach ($App in $Apps)
   {
    $RequiredVersion = (Get-Content -Path (Join-Path $adtSession.DirFiles $App.VersionFile) -ErrorAction Stop).Trim()
 
    Write-ADTLogEntry -Message "Required version from Version.txt : [$RequiredVersion]"
 
    $InstalledApps = Get-ADTApplication -Name $App.Name
 
    if (-not $InstalledApps)
    {
        Write-ADTLogEntry -Message "[$($App.Name)] not found in ARP. Proceeding with installation."
        continue
    }
 
    if (-not (Test-Path $App.InstalledFile))
    {
        Write-ADTLogEntry -Message "Installed file not found [$($App.InstalledFile)]. Uninstalling existing application."
        $PerformUninstall = $true
    }
    else
    {
        $InstalledFileVersion = ([System.Diagnostics.FileVersionInfo]::GetVersionInfo($App.InstalledFile)).FileVersion
 
        Write-ADTLogEntry -Message "Installed File Version : [$InstalledFileVersion]"
        Write-ADTLogEntry -Message "Required Version       : [$RequiredVersion]"
 
        $PerformUninstall = ([version]$InstalledFileVersion -lt [version]$RequiredVersion)
    }
 
    if ($PerformUninstall)
    {
        Write-ADTLogEntry -Message "Installed file version is older than required version. Starting uninstall."
 
        if (Test-Path "$env:ProgramFiles\mpssRoot\uninst_winConnect.exe")
        {
            Start-ADTProcess `
                -FilePath "$env:ProgramFiles\mpssRoot\uninst_winConnect.exe" `
                -ArgumentList "/S" `
                -PassThru
        }
 
        # Cleanup files
        @(
            "$env:ProgramFiles\mpssRoot\mpss\dllProd\mpss_Startcenter.exe"
            "$env:ProgramFiles\mpssRoot\uninst_winConnect.exe"
            "$env:ProgramFiles\mpssRoot\mpss_client.Prod.properties"
            "$env:ProgramFiles\mpssRoot\mpss_client.Prod2.properties"
        ) | ForEach-Object {
            Remove-Item -Path $_ -Force -Recurse -ErrorAction SilentlyContinue
        }
 
        Remove-ADTFolder -Path "$env:ProgramFiles\mpssRoot\mpss" -ErrorAction SilentlyContinue
 
        if (
            (Test-Path "$env:ProgramFiles\mpssRoot") -and
            -not (Get-ChildItem "$env:ProgramFiles\mpssRoot" -Force -ErrorAction SilentlyContinue)
        )
        {
            Remove-ADTFolder -Path "$env:ProgramFiles\mpssRoot" -ErrorAction SilentlyContinue
        }
    }
    else
    {
        Write-ADTLogEntry -Message "Installed file version is equal to or higher than required version. No uninstall required."
    }
  }
   
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\2487_MsgSystems_MPSSWinconnect_5.10.13.3.0_PKG_R1" -ErrorAction SilentlyContinue 
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4749_MsgSystems_MPSSWinconnect_5.10.14.6.0_PKG_R1" -ErrorAction SilentlyContinue 
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4749_MsgSystems_MPSSWinconnect_5.10.14.6.0_PKG_R2" -ErrorAction SilentlyContinue 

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
    $Installers = @(
    @{
        FolderName = 'Client_MPSS_5.10.14.6.0_VC16_AZV'
        FileName   = 'setup_MpssWinConnect_silence.exe'
        ConfigFile = 'mpss_client_silent.properties'
    },
    @{
        FolderName = 'Client_MPSS_5.11.0.3.0_VC16_AZV'
        FileName   = 'setup_MpssWinConnect_silence.exe'
        ConfigFile = 'mpss_client_silent.properties'
    }
   )

   foreach ($Installer in $Installers) {

    $InstallerFolder = Join-Path `
        $adtSession.DirFiles `
        $Installer.FolderName

    $InstallerPath = Join-Path `
        $InstallerFolder `
        $Installer.FileName

    $ConfigPath = Join-Path `
        $InstallerFolder `
        $Installer.ConfigFile

    if (-not (Test-Path -LiteralPath $InstallerPath)) {
        throw "Installer was not found: $InstallerPath"
    }

    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        throw "Properties file was not found: $ConfigPath"
    }

    Write-ADTLogEntry -Message "Starting installer: $InstallerPath"
    Write-ADTLogEntry -Message "Working directory: $InstallerFolder"
    Write-ADTLogEntry -Message "Properties file: $ConfigPath"

    try {
        $Result = Start-ADTProcess -FilePath $InstallerPath -ArgumentList "/S /File=mpss_client_silent.properties" -WorkingDirectory $InstallerFolder -SuccessExitCodes @(0, 3010) -PassThru

        Write-ADTLogEntry -Message "Installer completed with exit code [$($Result.ExitCode)]."
    }
    catch {
        Write-ADTLogEntry `
            -Message "Installation failed for '$InstallerPath'. $($_.Exception.Message)" `
            -Severity 3

        throw
    }
 }
    Start-Sleep -s 10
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

   ##====================
    #<Branding Registry>
    ##====================

 if (Test-Path "$envProgramFiles\mpssRoot\mpss\dllProd\mpss_Startcenter.exe")
  {
    Get-ADTApplication -Name "MPSS WinConnect *" | ForEach-Object {
 
        if ($_.PSPath)
        {
            Set-ADTRegistryKey -Key $_.PSPath -Name "NoModify"    -Value 1 -Type DWord -ErrorAction SilentlyContinue
            Set-ADTRegistryKey -Key $_.PSPath -Name "NoRemove"    -Value 1 -Type DWord -ErrorAction SilentlyContinue
            Set-ADTRegistryKey -Key $_.PSPath -Name "DisplayIcon" -Value "$envProgramFiles\mpssRoot\mpss\dllProd\mpss_Startcenter.exe" -Type String -ErrorAction SilentlyContinue
        }
    }
 
    # Remove shortcuts
    @(
        "$envPUBLIC\Desktop\Startcenter (Prod).lnk"
        "$envProgramData\Microsoft\Windows\Start Menu\Programs\mpss\Dokumentation (Prod).lnk"
        "$envProgramData\Microsoft\Windows\Start Menu\Programs\mpss\Dokumentation (Prod2).lnk"
    ) | ForEach-Object {
        Remove-ADTFile -Path $_ -ErrorAction SilentlyContinue
    }
 
    # Create branding
    Branding-Key -Action "Create"
 
    if ($Platform -eq "RAPPS")
    {
        Set-ADTRegistryKey -Key "HKLM\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String 
    }
  }
  else
  {
      Write-ADTLogEntry -Message "$($adtSession.AppName) not found. Skipping branding creation."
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
 
    if(Test-Path "$envProgramFiles\mpssRoot\mpss\dllProd\mpss_Startcenter.exe")
    {
      Start-ADTProcess -FilePath "$envProgramFiles\mpssRoot\uninst_winConnect.exe" -ArgumentList "/S"
    }
    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    ##==========================
    #<Remove Branding Registry>
    ##==========================

    if(Get-ADTApplication -Name "MPSS WinConnect *")
    {
        Write-ADTLogEntry -Message "$($adtSession.AppName) app found, skipping branding deletion."
    }
    else{

       Remove-Item -Path "$envProgramFiles\mpssRoot\mpss\dllProd\mpss_Startcenter.exe" -Recurse -Force -ErrorAction SilentlyContinue
       Remove-Item -Path "$envProgramFiles\mpssRoot\uninst_winConnect.exe" -Recurse -Force -ErrorAction SilentlyContinue
       Remove-ADTFolder -Path "$envProgramFiles\mpssRoot\mpss" -ErrorAction SilentlyContinue
       Remove-Item -Path "$envProgramFiles\mpssRoot\mpss_client.Prod.properties" -Recurse -Force -ErrorAction SilentlyContinue
       Remove-Item -Path "$envProgramFiles\mpssRoot\mpss_client.Prod2.properties" -Recurse -Force -ErrorAction SilentlyContinue

        if((Get-ChildItem "$envProgramFiles\mpssRoot" -Force -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramFiles\mpssRoot" -ErrorAction SilentlyContinue
        }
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