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
    AppProcessesToClose = @('uedit64', 'uc')  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM2930'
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
   $Defertime = 900
   $saiwParams = @{
   AllowDefer     = $true
   DeferTimes     = $DeferCount
   CheckDiskSpace = $true
   PersistPrompt  = $true
   ForceCountdown = $Defertime
   }

    if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        $saiwParams.Add('CloseProcesses', $adtSession.AppProcessesToClose)
 
        Show-ADTInstallationWelcome @saiwParams
    }

    ## <Perform Pre-Installation tasks here>
	
    if((Get-ADTApplication -Name $adtSession.AppName).DisplayVersion -lt $adtSession.AppVersion)
    {
        Uninstall-ADTApplication -Name "UltraEdit (E)" -ApplicationType 'MSI' -ArgumentList "/QN"
    }

    if(Get-ADTApplication -Name "UltraCompare (E)")
    {
        Uninstall-ADTApplication -Name "UltraCompare (E)" -ApplicationType 'MSI' -ArgumentList "/QN"
    }

       $ObjectPath = "$envProgramFiles\IDM Computer Solutions"
       Remove-ADTFolder -Path "$ObjectPath\UltraEdit"
       Remove-ADTFolder -Path "$ObjectPath\Common"
       If((Test-Path -Path $ObjectPath) -and ((Get-ChildItem $ObjectPath -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)) {Remove-ADTFolder -Path $ObjectPath}


       $ObjectPath1 = "$envProgramData\IDMComp"
       Remove-ADTFolder -Path "$ObjectPath1\UltraEdit"
       Remove-ADTFolder -Path "$ObjectPath1\Common"
       If((Test-Path -Path $ObjectPath1) -and ((Get-ChildItem $ObjectPath1 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)) {Remove-ADTFolder -Path $ObjectPath1}
     

    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\IDM Computer Solutions" -Recurse -ErrorAction SilentlyContinue

    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\2930_IDMComputer_UltraEdit_32.1.32_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\2930_IDMComputer_UltraEdit_32.1.32_PKG_R2" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\309_IDM_UltraEdit_29.0.102_EN_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\IDMComputerSolutions_UltraEdit_PKG" -ErrorAction SilentlyContinue      
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\IDMComputerSolutions_UltraEdit-Global_PKG" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\IDMComputerSolutions_UltraEdit-GlobalN_PKG" -ErrorAction SilentlyContinue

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

    if((Get-ADTApplication -Name "$adtSession.AppName").DisplayVersion -ge $adtSession.AppVersion)
    {
        Write-ADTLogEntry -message "Higher version of the application is installed. Skipping the installation."
    }
    else
    {
      Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\ue_allinone_VL.msi" -ArgumentList 'CLOUD_SERVICES="0" /QN /norestart'
    }
    if(!(Get-ADTApplication -Name "UltraCompare (E)"))
    {
       
      Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\UltraCompare\uc_allinone_VL.msi" -ArgumentList 'CLOUD_SERVICES="0" /QN /norestart'
    }

    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>
    $UltraEditVersion = (Get-ADTApplication -Name $adtSession.AppName).DisplayVersion
    $UltraCompare = (Get-ADTApplication -Name "UltraCompare (E)").DisplayVersion
    $UltraCompareVersion = Get-Content -Path "$($adtSession.DirFiles)\UltraCompareVersion.txt" -ErrorAction SilentlyContinue
    if(([Version]$UltraEditVersion -eq [version]$adtSession.AppVersion) -and ([version]$UltraCompare -eq [version]$UltraCompareVersion))
    {

        ##All user's configuration will be handled only with this if condition
        If($Platform -eq "RAPPS")
        {
        }
        else
        {
            # UltraEdit License
         $UserProfiles = Get-ADTUserProfiles | Select-Object -ExpandProperty ProfilePath
         foreach ($ProfilePath in $UserProfiles)
        {
         if (!(Test-Path "$ProfilePath\AppData\Roaming\IDMComp\UltraEdit\license"))
        {
         New-ADTFolder -Path "$ProfilePath\AppData\Roaming\IDMComp\UltraEdit\license"
        }   
         Copy-ADTFile -Path "$($adtSession.DirFiles)\License\UltraEdit\*.spl" -Destination "$ProfilePath\AppData\Roaming\IDMComp\UltraEdit\license"
        } 

        # UltraCompare License      
        $UserProfiles = Get-ADTUserProfiles | Select-Object -ExpandProperty ProfilePath
         foreach ($ProfilePath in $UserProfiles)
        {
         if (!(Test-Path "$ProfilePath\AppData\Roaming\IDMComp\UltraCompare\license"))
        {
         New-ADTFolder -Path "$ProfilePath\AppData\Roaming\IDMComp\UltraCompare\license"
        }
        Copy-ADTFile -Path "$($adtSession.DirFiles)\License\UltraCompare\*.spl" -Destination "$ProfilePath\AppData\Roaming\IDMComp\UltraCompare\license" 
        }      
        }

    # UltraEdit License
    if (!(Test-Path "$env:ProgramData\IDMComp\UltraEdit"))
    {
         New-ADTFolder -Path "$env:ProgramData\IDMComp\UltraEdit\license"
    }    
    Copy-ADTFile -Path "$($adtSession.DirFiles)\License\UltraEdit\*.spl" -Destination "$env:ProgramData\IDMComp\UltraEdit\license"
    
     # UltraCompare License
     if (!(Test-Path "$env:ProgramData\IDMComp\UltraCompare"))
    {
         New-ADTFolder -Path "$env:ProgramData\IDMComp\UltraCompare\license"
    }
     
    Copy-ADTFile -Path "$($adtSession.DirFiles)\License\UltraCompare\*.spl" -Destination "$env:ProgramData\IDMComp\UltraCompare\license" 

        Remove-ADTFile -Path "$envPublic\Desktop\UltraEdit.lnk" -ErrorAction SilentlyContinue
        Remove-ADTFile -Path "$envPublic\Desktop\UltraCompare.lnk" -ErrorAction SilentlyContinue


    If(Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\UltraEdit\uedit64.lnk")
    {
       Remove-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\UltraEdit\uedit64.lnk" -ErrorAction SilentlyContinue
    }

    If(Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\UltraCompare\uc.lnk")
    {
       Remove-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\UltraCompare\uc.lnk" -ErrorAction SilentlyContinue
    }

    $ARPs = Get-ADTApplication -Name "UltraEdit (E)"
     ForEach ($ARP in $ARPs)
    {
        If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
    }

    $ARPs1 = Get-ADTApplication -Name "UltraCompare (E)"
     ForEach ($ARP in $ARPs1)
    {
         If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
    }

        $UserProfiles = Get-ADTUserProfiles | Select-Object -ExpandProperty 'ProfilePath' 
        foreach($ProfilePath in $UserProfiles)
        {
        Copy-ADTFile -Path "$($adtSession.DirFiles)\ue.ini" -Destination "$ProfilePath\AppData\Roaming\IDMComp\UltraEdit" -Recurse
        Copy-ADTFile -Path "$($adtSession.DirFiles)\volatile" -Destination "$ProfilePath\AppData\Roaming\IDMComp\UltraEdit" -Recurse
        }
          
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\IDM Computer Solutions\UltraEdit\Locks" -Name "Plugins" -Value "1" -Type DWord

        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\IDM Computer Solutions\UltraCompare\Locks" -Name "UltraFinder" -Value "1" -Type DWord
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\IDM Computer Solutions\UltraCompare\Locks" -Name "UltraFTP" -Value "1" -Type DWord

	    Branding-Key -Action "Create"    
    
	    If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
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
    <#if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        Show-ADTInstallationWelcome -CloseProcesses $adtSession.AppProcessesToClose -Silent
    }#>

    ## <Perform Pre-Uninstallation tasks here>

    $Defertime = 900
    $saiwParams = @{
    AllowDefer     = $true
    DeferTimes     = $DeferCount
    CheckDiskSpace = $true
    PersistPrompt  = $true
    ForceCountdown = $Defertime
    }
    if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        Show-ADTInstallationWelcome -CloseProcesses $adtSession.AppProcessesToClose -Silent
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

     Uninstall-ADTApplication -Name "UltraEdit (E)" -ApplicationType 'MSI' -ArgumentList "/qn"
     Uninstall-ADTApplication -Name "UltraCompare (E)" -ApplicationType 'MSI' -ArgumentList "/qn"

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    $UltraEditVersion = (Get-ADTApplication -Name $adtSession.AppName).DisplayVersion
    $UltraCompare = (Get-ADTApplication -Name "UltraCompare (E)").DisplayVersion
    $UltraCompareVersion = Get-Content -Path "$($adtSession.DirFiles)\UltraCompareVersion.txt" -ErrorAction SilentlyContinue
    if(([version]$UltraEditVersion -ne [version]$adtSession.AppVersion) -and ([version]$UltraCompare -ne [version]$UltraCompareVersion))

        {
       Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\IDM Computer Solutions" -Recurse -ErrorAction SilentlyContinue
       
       $ObjectPath = "$envProgramFiles\IDM Computer Solutions"
       Remove-ADTFolder -Path "$ObjectPath\UltraEdit"
       Remove-ADTFolder -Path "$ObjectPath\Common"
       If((Test-Path -Path $ObjectPath) -and ((Get-ChildItem $ObjectPath -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)) {Remove-ADTFolder -Path $ObjectPath}


       $ObjectPath1 = "$envProgramData\IDMComp"
       Remove-ADTFolder -Path "$ObjectPath1\UltraEdit"
       Remove-ADTFolder -Path "$ObjectPath1\Common"
       If((Test-Path -Path $ObjectPath1) -and ((Get-ChildItem $ObjectPath1 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)) {Remove-ADTFolder -Path $ObjectPath1}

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