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
    AppProcessesToClose = @('Acrobat','acrodist')  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = '###FAMILYID###'
    Platform = 'AMC and AVC'

    # Install Titles (Only set here to override defaults set by the toolkit).
    InstallName = ""
    InstallTitle = " "

    # Script variables.
    DeployAppScriptFriendlyName = $MyInvocation.MyCommand.Name
    DeployAppScriptParameters = $PSBoundParameters
    DeployAppScriptVersion = '4.1.5'
    DeployAppScriptDate = '2025-10-10'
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


    #Cleanup
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\417_Adobe_AcrobatProDC_2023.006.20380_PKG_R1' 
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\639_Adobe_Acrobat_2024.002.20759_PKG_R1' 
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\639_Adobe_Acrobat_2024.002.20759_PKG_R2' 
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\810_Adobe_Acrobat_24.003.20112_PKG_R1' 
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\810_Adobe_Acrobat_24.003.20112_PKG_R2' 
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\810_Adobe_Acrobat_24.003.20112_PKG_R3'
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\810_Adobe_Acrobat_24.003.20112_PKG_R4' 
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\999_Adobe_Acrobat_24.005.20320_PKG_R1'
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\999_Adobe_Acrobat_24.005.20320_PKG_R2'
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1242_Adobe_Acrobat_25.001.20432_PKG_R1'
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1242_Adobe_Acrobat_25.001.20432_PKG_R2'
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1242_Adobe_Acrobat_25.001.20432_PKG_R3'
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1707_Adobe_Acrobat_25.001.20531_PKG_R1'

    Remove-ADTFolder -Path "$envProgramdata\810_Adobe_Acrobat_24.003.20112_PKG_R1" 
    Remove-ADTFolder -Path "$envProgramdata\810_Adobe_Acrobat_24.003.20112_PKG_R2" 
    Remove-ADTFolder -Path "$envProgramdata\810_Adobe_Acrobat_24.003.20112_PKG_R3" 
    Remove-ADTFolder -Path "$envProgramdata\810_Adobe_Acrobat_24.003.20112_PKG_R4" 
    Remove-ADTFolder -Path "$envProgramdata\999_Adobe_Acrobat_24.005.20320_PKG_R1"
    Remove-ADTFolder -Path "$envProgramdata\999_Adobe_Acrobat_24.005.20320_PKG_R2"
    Remove-ADTFolder -Path "$envProgramdata\1242_Adobe_Acrobat_25.001.20432_PKG_R1"
    Remove-ADTFolder -Path "$envProgramdata\1242_Adobe_Acrobat_25.001.20432_PKG_R2"
    Remove-ADTFolder -Path "$envProgramdata\1242_Adobe_Acrobat_25.001.20432_PKG_R3"
    Remove-ADTFolder -Path "$envProgramdata\1707_Adobe_Acrobat_25.001.20531_PKG_R1"

    Start-ADTProcess -FilePath "certutil.exe" -ArgumentList "-delstore ""TrustedPublisher"" ""045296f8fcd829a75dc94294f5a415a4""" -WindowStyle "Hidden" -IgnoreExitCodes '*'
    Start-ADTProcess -FilePath "certutil.exe" -ArgumentList "-delstore ""TrustedPublisher"" ""0d1a340f78d7d000e089fdbaad6522df""" -WindowStyle "Hidden" -IgnoreExitCodes '*'
    Start-ADTProcess -FilePath "$($adtSession.DirFiles)\adobepdf.inf_amd64_b7f4492e18ad270b\DPInst64.exe" -ArgumentList "/S /U ""$($adtSession.DirFiles)\adobepdf.inf_amd64_b7f4492e18ad270b\adobepdf.inf""" -WindowStyle "Hidden" -IgnoreExitCodes '*'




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

    
    $FullInstallationRequired = $False
    $FullUninstallationRequired = $False
    $MSPSetupFileName = Get-ChildItem -Path "$($adtSession.DirFiles)" -File -Recurse | Where-Object { $PSItem.Extension -like ".msp"} | Where-Object { $PSItem.Name -like "AcrobatDCUpd*"} | Sort-Object -Property "LastModified" -Descending | Select-Object -First 1
    If ($null -ne $MSPSetupFileName){Write-ADTLogEntry -Message "MSP Patch file: $($MSPSetupFileName.FullName)"}
    Else {Write-ADTLogEntry -Message "MSP Patch file NOT FOUND! Terminating..." -Severity 3 ; Close-ADTSession -ExitCode 9999}
        
    $ARP = Get-ADTApplication -Name @("Adobe Acrobat DC", "Adobe Acrobat") -NameMatch 'Exact'
    If ($null -ne $ARP){
        If ($($ARP.DisplayVersion) -lt $($adtSession.AppVersion)) {
            Write-ADTLogEntry -Message "Currently installed version: $($ARP.DisplayVersion) is lower than expected version: $($adtSession.AppVersion). Proceeding with Patch installation."
            If(Test-Path -Path "$($MSPSetupFileName.FullName)") {Start-ADTMsiProcess -Action 'Patch' -FilePath "$($MSPSetupFileName.FullName)" -IgnoreExitCodes *}
            $ARP = Get-ADTApplication -Name "Adobe Acrobat" -NameMatch 'Exact' #To verify if Patch has been correctly applied
            If ($($ARP.DisplayVersion) -eq $($adtSession.AppVersion)) {Write-ADTLogEntry -Message "Patch to version: $($ARP.DisplayVersion) successfully applied."}
            Else {Write-ADTLogEntry -Message "Error applying patch. Proceeding with full reinstallation..." -Severity 3 ; $FullUninstallationRequired = $True ; $FullInstallationRequired = $True} 
        }Else {Write-ADTLogEntry -Message "Currently installed version: $($ARP.DisplayVersion) is greater than or equal to expected version: $($adtSession.AppVersion)."}
    }Else{Write-ADTLogEntry -Message "Application is NOT installed. Proceeding with full installation." ; $FullInstallationRequired = $True}

    If ($FullUninstallationRequired) {Uninstall-ADTApplication -Name @("Adobe Acrobat DC", "Adobe Acrobat") -NameMatch 'Exact' -ApplicationType 'MSI'}
    If ($FullInstallationRequired) {Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\AcroPro.msi" -Patches "$($MSPSetupFileName.FullName)" -Transforms "$($adtSession.DirFiles)\AcroPro.mst" }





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

        #User config
        Copy-ADTFileToUserProfiles -Path "$($adtSession.DirFiles)\UserData\Roaming\Adobe" -Destination "AppData\Roaming\" -Recurse


		Start-ADTProcess -FilePath "powershell.exe" -ArgumentList "-ExecutionPolicy Bypass -File ""$($adtSession.DirSupportFiles)\Import-Registry.ps1"" -RegFile ""$($adtSession.DirFiles)\HKCU.reg"" -CurrentUser -AllUsers -DefaultProfile" -WindowStyle "Hidden"
		
    }


    Remove-ADTFile -Path "$envCommonDesktop\Adobe Acrobat.lnk"

    
    #Certificate installation
    Start-ADTProcess -FilePath "certutil.exe" -ArgumentList "-f -v -Addstore ""TrustedPublisher"" ""$($adtSession.DirFiles)\AdobeCertificate.cer""" -WindowStyle "Hidden"

    #Registry configs - Always consolidate all HKLM and HKCU registries into those files - to avoid mess by running multiple import actions
    Start-ADTProcess -FilePath "powershell.exe" -ArgumentList "-ExecutionPolicy Bypass -File ""$($adtSession.DirSupportFiles)\Import-Registry.ps1"" -RegFile ""$($adtSession.DirFiles)\HKLM.reg""" -WindowStyle "Hidden"
    #Start-ADTProcess -FilePath "powershell.exe" -ArgumentList "-ExecutionPolicy Bypass -File ""$($adtSession.DirSupportFiles)\Import-Registry.ps1"" -RegFile ""$($adtSession.DirFiles)\HKCU.reg"" â€“CurrentUser â€“AllUsers â€“DefaultProfile" -WindowStyle "Hidden"

    Set-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown' -Name 'bMIPExternalAuthAdmin' -Type 'DWord' -Value '0'
    Set-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Adobe\Adobe Acrobat\Trunk\FeatureLockDown' -Name 'bEnableDKEAdmin' -Type 'DWord' -Value '1'
    Set-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown' -Name 'bDisableHarmonyInstallationFeature' -Type 'DWord' -Value '1'
    #addin keys removal 

    Set-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Office\Outlook\Addins\AdobeAcroOutlook.SendAsLink' -Name 'LoadBehavior' -Type 'DWord' -Value '0'
    Set-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Office\Outlook\Addins\AdobeAcroOutlook.SendAsLink' -Name 'LoadBehavior' -Type 'DWord' -Value '0'
    Invoke-ADTAllUsersRegistryAction -ScriptBlock {
    Set-ADTRegistryKey -SID $_.SID -LiteralPath 'HKCU\Software\Microsoft\Office\Outlook\Addins\AdobeAcroOutlook.SendAsLink' -Name 'LoadBehavior' -Value '0' -Type 'DWord'
    }

    Remove-ADTRegistryKey -Key "HKLM\Software\WOW6432Node\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown" -Name "bProtectedMode"
    Remove-ADTRegistryKey -Key "HKLM\Software\WOW6432Node\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown" -Name "bEnhancedSecurityInBrowser"
    Remove-ADTRegistryKey -Key "HKLM\Software\WOW6432Node\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown" -Name "bEnhancedSecurityStandalone"
    Remove-ADTRegistryKey -Key "HKLM\Software\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown" -Name "bProtectedMode"
    Remove-ADTRegistryKey -Key "HKLM\Software\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown" -Name "bEnhancedSecurityInBrowser"
    Remove-ADTRegistryKey -Key "HKLM\Software\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown" -Name "bEnhancedSecurityStandalone"

    

    
    ##====================
    #<Branding Registry>
    ##====================

    $ARPs = Get-ADTApplication -Name 'Adobe Acrobat' -NameMatch 'Exact'
    if (Compare-Version $($adtSession.AppVersion) $ARPs.DisplayVersion "eq") {
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }else{Write-ADTLogEntry -Message "Adobe Acrobat Pro app not found, Skipping Branding creation"}

       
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

    Show-ADTInstallationWelcome -CloseProcesses @{Name ="Acrobat"}, @{Name ="acrodist"} -Silent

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

    Uninstall-ADTApplication -Name @("Adobe Acrobat DC", "Adobe Acrobat") -NameMatch 'Exact' -ApplicationType 'MSI'

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    
    #Certificate uninstallation
    Start-ADTProcess -FilePath "certutil.exe" -ArgumentList "-delstore ""TrustedPublisher"" ""0d1a340f78d7d000e089fdbaad6522df""" -WindowStyle "Hidden" -IgnoreExitCodes '*' 

    #Driver uninstallation
    Start-ADTProcess -FilePath "$($adtSession.DirFiles)\adobepdf.inf_amd64_b7f4492e18ad270b\DPInst64.exe" -ArgumentList "/S /U ""$($adtSession.DirFiles)\adobepdf.inf_amd64_b7f4492e18ad270b\adobepdf.inf""" -WindowStyle "Hidden" -IgnoreExitCodes '*' 

    #Registry Cleanup
    Start-ADTProcess -FilePath "powershell.exe" -ArgumentList "-ExecutionPolicy Bypass -File ""$($adtSession.DirSupportFiles)\Import-Registry.ps1"" -RegFile ""$($adtSession.DirFiles)\HKLM_Uninstall.reg""" -WindowStyle "Hidden" 

    #Folder Cleanup
    $ObjectPath = "$envProgramFilesX86\Adobe"
    Remove-ADTFolder -Path "$ObjectPath\Acrobat DC\Acrobat"
    If((Test-Path -Path "$ObjectPath\Acrobat DC") -and ((Get-ChildItem $ObjectPath -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)) {Remove-ADTFolder -Path "$ObjectPath\Acrobat DC"}
    If((Test-Path -Path $ObjectPath) -and ((Get-ChildItem $ObjectPath -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)) {Remove-ADTFolder -Path $ObjectPath}

    $ARPs = Get-ADTApplication -Name 'Adobe Acrobat' -NameMatch 'Exact'
    if (Compare-Version $($adtSession.AppVersion) $ARPs.DisplayVersion "eq") {Write-ADTLogEntry -Message "Adobe Acrobat Pro app found, Skipping Branding deletion"}
    else{Branding-Key -Action "Delete"}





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