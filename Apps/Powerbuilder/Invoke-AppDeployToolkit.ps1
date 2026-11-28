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
    AppArch = 'x86'
    AppLang = 'EN'
    AppRevision = '01'
    AppSuccessExitCodes = @(0)
    AppRebootExitCodes = @(1641, 3010)
    AppProcessesToClose = @("pbresmon190","PB190","pbpack190") 
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM1325'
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
 
        #Show-ADTInstallationWelcome @saiwParams
    }

    ## <Perform Pre-Installation tasks here>

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File

    #Close processes and services:
 
       $partialCommandLine = "${env:ProgramFiles(x86)}\Appeon"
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

    #Previous version(APPID - 1325) uninstallation:

    if(Get-ADTRegistryKey -Key 'HKLM:SOFTWARE\AllianzPackages\1325_Appeon_Powerbuilder_19.2.0.2797_PKG_R1'){
    if(Get-ADTRegistryKey -Key 'HKLM:SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\{14F97D54-D310-4984-A11F-D1A10D6EADC9}')
    {
    Start-ADTMsiProcess -Action 'Uninstall' -ProductCode '{14F97D54-D310-4984-A11F-D1A10D6EADC9}' -ArgumentList "-qn"
    }

    if(Get-ADTRegistryKey -Key 'HKLM:SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\{E8004319-4BA9-4D0D-B478-69CD67BE0E59}')
    {
    Start-ADTProcess -FilePath "$($adtSession.DirFiles)\1325_old\IDE\setup.exe" -ArgumentList "-runfromtemp -l0x0409  -removeonly /S /f1`"$($adtSession.DirFiles)\1325_old\IDE\setupUninstall.iss`"" -WindowStyle 'Hidden'
    }

    if(Get-ADTRegistryKey -Key 'HKLM:SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\{94B0EA72-98B1-4C04-95AC-74B243B83A7B}')
    {
    Start-ADTProcess -FilePath "$($adtSession.DirFiles)\1325_old\Compiler\PowerBuilderCompiler.exe" -ArgumentList "-runfromtemp -l0x0409  -removeonly /S /f1`"$($adtSession.DirFiles)\1325_old\Compiler\PowerBuilderCompilerUninstall.iss`"" -WindowStyle 'Hidden'
    }
    
    if(Get-ADTRegistryKey -Key 'HKLM:SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\{F6855912-30E5-49A1-B219-8F7F353829DF}')
    {
    Start-ADTProcess -FilePath "$($adtSession.DirFiles)\1325_old\Runtime\PowerBuilderRuntime.exe" -ArgumentList "-runfromtemp -l0x0409  -removeonly /S /f1`"$($adtSession.DirFiles)\1325_old\Runtime\PowerBuilderRuntimeUninstall.iss`"" -WindowStyle 'Hidden'
    }

    Start-Sleep -Seconds 90

    #cleanup:
    if (Test-Path "${env:ProgramFiles(x86)}\InstallShield Installation Information\{F6855912-30E5-49A1-B219-8F7F353829DF}")
    {
    Remove-Item -Path "${env:ProgramFiles(x86)}\InstallShield Installation Information\{F6855912-30E5-49A1-B219-8F7F353829DF}" -Recurse -Force
    }

    if (Test-Path "${env:ProgramFiles(x86)}\InstallShield Installation Information\{94B0EA72-98B1-4C04-95AC-74B243B83A7B}")
    {
    Remove-Item -Path "${env:ProgramFiles(x86)}\InstallShield Installation Information\{94B0EA72-98B1-4C04-95AC-74B243B83A7B}" -Recurse -Force
    }

    if (Test-Path "${env:ProgramFiles(x86)}\InstallShield Installation Information\{E8004319-4BA9-4D0D-B478-69CD67BE0E59}")
    {
    Remove-Item -Path "${env:ProgramFiles(x86)}\InstallShield Installation Information\{E8004319-4BA9-4D0D-B478-69CD67BE0E59}" -Recurse -Force
    }

    $installShieldPath = "${env:ProgramFiles(x86)}\InstallShield Installation Information"
    $childItems = Get-ChildItem -Path $installShieldPath -Force -ErrorAction SilentlyContinue

    if ((Test-Path $installShieldPath) -and ($childItems.Count -eq 0))
    {
    Remove-Item -Path "${env:ProgramFiles(x86)}\InstallShield Installation Information" -Recurse -Force
    }
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1325_Appeon_Powerbuilder_19.2.0.2797_PKG_R1'
    }

    ## <Removing previous version:

    $App = Get-ADTApplication -Name "PowerBuilder Runtime *" | Select-Object -First 1
    If ([version]$App.DisplayVersion -eq [version]$($adtSession.AppVersion))
    {
    $App = Get-ADTApplication -Name "PowerBuilder Runtime *"
    If ($App.UninstallString) {
    Uninstall-ADTApplication -Name $App.DisplayName -FilterScript { $_.Publisher -match 'Appeon Inc.' -and $_.SystemComponent -ne 1 } -ArgumentList "-runfromtemp -l0x0409  -removeonly -s -f1`"$($adtSession.DirFiles)\Uninstall.iss`""
    Start-Sleep -Seconds 60
    }
    Else {
    Write-ADTLogEntry -Message 'PowerBuilder Runtime not found.'
    }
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

    if(!((Get-ADTApplication -Name "PowerBuilder Runtime *").DisplayVersion -ge $adtSession.AppVersion))
        {
            Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/S /NoRestart"
            Start-Sleep -Seconds 5
        }
    else
        {
           Write-ADTLogEntry -Message "A higher or equivalent version of PowerBuilder Runtime is already available on the device. Hence, skipping the installation."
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

    ##*Changing ARP buttons.
    ##*============================================================

    $ARPs = Get-ADTApplication -Name "PowerBuilder Runtime *"
    if ([version]$($adtSession.AppVersion) -ge [version]$ARPs.DisplayVersion) 
    {
        #Hiding Remove\Change button in AddRemovePrograms
        $ARPs = Get-ADTApplication -Name "PowerBuilder Runtime *"
        ForEach ($ARP in $ARPs) {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
        }
    }
    ##====================
    #<Branding Registry>
    ##====================

    $ARPs = Get-ADTApplication -Name "PowerBuilder Runtime *"
    if ([version]$($adtSession.AppVersion) -ge [version]$ARPs.DisplayVersion) 
    {
    Branding-Key -Action "Create"
    If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }else{Write-ADTLogEntry -Message "PowerBuilder Runtime app not found, Skipping Branding creation"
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

    $App = Get-ADTApplication -Name "PowerBuilder Runtime *" | Select-Object -First 1
    If ([version]$App.DisplayVersion -eq [version]$($adtSession.AppVersion))
    {
    $App = Get-ADTApplication -Name "PowerBuilder Runtime *"
    If ($App.UninstallString) {
    Uninstall-ADTApplication -Name $App.DisplayName -FilterScript { $_.Publisher -match 'Appeon Inc.' -and $_.SystemComponent -ne 1 } -ArgumentList "-runfromtemp -l0x0409  -removeonly -s -f1`"$($adtSession.DirFiles)\Uninstall.iss`""
    Start-Sleep -Seconds 60
    }
    Else {
    Write-ADTLogEntry -Message 'PowerBuilder Runtime not found.'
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
    
    $ARP = Get-ADTApplication -Name "PowerBuilder Runtime *"    
    if(!($ARP)){   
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
