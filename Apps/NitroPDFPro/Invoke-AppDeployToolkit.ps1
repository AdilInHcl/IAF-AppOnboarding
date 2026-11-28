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
    AppProcessesToClose = @('NitroPDF','EXCEL','WINWORD','POWERPNT','OUTLOOK') # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM3544'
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

    #Previous version uninstallation
    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File

    if((Get-ADTApplication -Name "Nitro PDF Pro").DisplayVersion -lt $adtSession.AppVersion)
    {
    Uninstall-ADTApplication -Name 'Nitro PDF Pro' -ApplicationType "MSI"
    }

    $ObjectPath1 = "$envProgramFiles\Nitro\Pro"
         If((Test-Path -Path $ObjectPath1) -and ((Get-ChildItem $ObjectPath1 -Force -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-Item -Path $ObjectPath1}
         Start-Sleep -Seconds 10

    $ObjectPath2 = "$envProgramFiles\Nitro\PDF Pro"
         If((Test-Path -Path $ObjectPath2) -and ((Get-ChildItem $ObjectPath2 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath2}
         Start-Sleep -Seconds 10

    $ObjectPath3 = "$envProgramFiles\Nitro"
         If((Test-Path -Path $ObjectPath3) -and ((Get-ChildItem $ObjectPath3 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath3}
         Start-Sleep -Seconds 10

    $ObjectPath4 = "$envProgramData\Nitro\Pro\13"
         If((Test-Path -Path $ObjectPath4) -and ((Get-ChildItem $ObjectPath4 -Force -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-Item -Path $ObjectPath4}
         Start-Sleep -Seconds 10

    $ObjectPath5 = "$envProgramData\Nitro\Pro"
         If((Test-Path -Path $ObjectPath5) -and ((Get-ChildItem $ObjectPath5 -Force -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-Item -Path $ObjectPath5}
         Start-Sleep -Seconds 10

     $ObjectPath6 = "$envProgramData\Nitro\PDF Pro\14"
         If((Test-Path -Path $ObjectPath6) -and ((Get-ChildItem $ObjectPath6 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath6}
         Start-Sleep -Seconds 10

     $ObjectPath7 = "$envProgramData\Nitro\PDF Pro"
         If((Test-Path -Path $ObjectPath7) -and ((Get-ChildItem $ObjectPath7 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath7}
         Start-Sleep -Seconds 10

    $ObjectPath8 = "$envProgramData\Nitro"
         If((Test-Path -Path $ObjectPath8) -and ((Get-ChildItem $ObjectPath8 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath8}     
         Start-Sleep -Seconds 10

     if(Get-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\534_Nitro_Pro_13.67.0.45_PKG_R1"){
        Remove-ADTRegistrykey -key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\534_Nitro_Pro_13.67.0.45_PKG_R1"
        }

     if(Get-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3544_Nitro_PDFPro_14.42.0.34_PKG_R1"){
        Remove-ADTRegistrykey -key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3544_Nitro_PDFPro_14.42.0.34_PKG_R1"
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

   
      if(!((Get-ADTApplication -Name "Nitro PDF Pro").DisplayVersion -ge $adtSession.AppVersion))
        {
           Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/qn /norestart ALLUSERS=1 ISCHECKFORUPDATES=0 ROOTDRIVE=C:\ ARPNOREMOVE=1 ARPNOMODIFY=1 REBOOT=ReallySuppress"   
           Start-Sleep -s 10

        }
    else
        {
           Write-ADTLogEntry -Message "A higher or equivalent version of Nitro PDF Pro is already available on the device. Hence, skipping the installation."
        }

    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>

     $ARPs = Get-ADTApplication -Name "Nitro PDF Pro"
    if ([version]$($adtSession.AppVersion) -ge [version]$ARPs.DisplayVersion) {

            ##All user's configuration will be handled only with this if condition
        If($Platform -eq "RAPPS"){
        }
        else
        {

          Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."
        
         ##### for File Copying ######## 

         Invoke-ADTAllUsersRegistryAction{
                Set-ADTRegistryKey -Key 'HKEY_CURRENT_USER\SOFTWARE\Nitro\PDF Pro\14\Settings\CloudStorage' -Name 'SharePoint 365 URL' -Value '' -Type String -SID $_.SID
                Set-ADTRegistryKey -Key 'HKEY_CURRENT_USER\SOFTWARE\Nitro\PDF Pro\14\Settings\nls' -Name 'skip_until' -Value '0' -Type String -SID $_.SID
                Set-ADTRegistryKey -Key 'HKEY_CURRENT_USER\SOFTWARE\Nitro\PDF Pro\14\Settings\Preferences\kPreferences' -Name 'kFirstBuildRun' -Value '/i -1' -Type String -SID $_.SID
                Set-ADTRegistryKey -Key 'HKEY_CURRENT_USER\SOFTWARE\Nitro\PDF Pro\14\Settings\Preferences\kPreferences' -Name 'kPrefOCRLanguage' -Value '/i 0' -Type String -SID $_.SID
                Set-ADTRegistryKey -Key 'HKEY_CURRENT_USER\Software\Nitro\PDF Pro\14\Updates' -Name 'CheckForUpdates' -Value '0' -Type String -SID $_.SID
     }  
         
        }

        if (Test-Path "$envProgramFiles\Nitro\PDF Pro\14\ActivateSN.exe")
        {
            Start-ADTProcess -FilePath "$envProgramFiles\Nitro\PDF Pro\14\ActivateSN.exe" -ArgumentList "-e false -s eyJQYXlsb2FkIjp7IkN1c3RvbWVyTmFtZSI6IkcuSS5FLiBBbGxpYW56IEluZm9ybWF0aXF1ZSIsIkV4cGlyYXRpb25EYXRlIjoiMjAyOS0wMS0wMSIsIkxpY2Vuc2VVdWlkIjoiNzY4ZmFiMTYtZTFhZS00NmU4LTkxMTctYjBkN2VlZjllZTA3IiwiUHJvZHVjdE5hbWUiOiJwcm8xNCJ9LCJTaWduYXR1cmUiOiJBUlVWZTU2WTNyQW54dWc4Qmkrc2owT1Z6NU1BakdvRGJhSE9nWUc0cHdIZ1JFdFUrSXBsY1FPVXFkRXpVVEhqQU5hN3lIR204VUtha2dUeDRyYytJZmpTQUszRlpNdkxmTUFoYk5INHFkOTdkVHFqQ3VwT2dkNWYyVGhQQWw3RmxzcHZaTzI5VW1LOStTNTBTV2FrOU5MbTg4SW4wd1piUnZrNWtNZXcyVXdcL2N4Q2wifQ==" -WindowStyle 'Hidden'
            }
         #Desktop Shortcut removal
         Remove-ADTFile -Path "$envSystemdrive\Users\Public\Desktop\Nitro PDF Pro.lnk" -ErrorAction SilentlyContinue

         If(Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Nitro PDF Pro.lnk")
         {
          New-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Nitro PDF Pro"
          Copy-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Nitro PDF Pro.lnk" -Destination "$envProgramData\Microsoft\Windows\Start Menu\Programs\Nitro PDF Pro\"
          Remove-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Nitro PDF Pro.lnk"
         }

        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }
    else
    {
        Write-ADTLogEntry -Message "Nitro PDF Pro app not found, skipping Branding creation"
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

    ## <Perform Pre-Uninstallation tasks here>
    #Define the path to the file
    $cmdFilePath = "$envProgramFiles\Databricks"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='databricks.exe'"

    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $commandLine = $_.CommandLine
            $_.Terminate()
            Write-ADTLogEntry -Message "Process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "Process not found or not matching the specific file path."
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
     if((Get-ADTApplication -Name "Nitro PDF Pro").DisplayVersion -eq $adtSession.AppVersion)
    {
    Uninstall-ADTApplication -Name 'Nitro PDF Pro' -ApplicationType "MSI" 
    }  
    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    if(!(Get-ADTApplication -Name "Nitro PDF Pro")){
         $ObjectPath1 = "$envProgramFiles\Nitro\PDF Pro"
         If((Test-Path -Path $ObjectPath1) -and ((Get-ChildItem $ObjectPath1 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath1}

         $ObjectPath2 = "$envProgramFiles\Nitro"
         If((Test-Path -Path $ObjectPath2) -and ((Get-ChildItem $ObjectPath2 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath2}

         if(Test-Path "$envProgramData\Nitro\PDF Pro\14\Nalpeiron")
         {
          Remove-ADTFolder -Path "$envProgramData\Nitro\PDF Pro\14\Nalpeiron"
         }
          
         $ObjectPath3 = "$envProgramData\Nitro\PDF Pro\14"
         If((Test-Path -Path $ObjectPath3) -and ((Get-ChildItem $ObjectPath3 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath3}

         $ObjectPath4 = "$envProgramData\Nitro\PDF Pro"
         If((Test-Path -Path $ObjectPath4) -and ((Get-ChildItem $ObjectPath4 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath4}

         $ObjectPath5 = "$envProgramData\Nitro"
         If((Test-Path -Path $ObjectPath5) -and ((Get-ChildItem $ObjectPath5 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath5}

         if(Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Nitro PDF Pro\Nitro PDF Pro.lnk")
         {
           Remove-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Nitro PDF Pro\Nitro PDF Pro.lnk"
         }
         $ObjectPath6 = "$envProgramData\Microsoft\Windows\Start Menu\Programs\Nitro PDF Pro"
         If((Test-Path -Path $ObjectPath6) -and ((Get-ChildItem $ObjectPath6 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
         {Remove-ADTFolder -Path $ObjectPath6}

         }

    ##==========================
    #<Remove Branding Registry>
    ##==========================
 
     if(Get-ADTApplication -Name "Nitro PDF Pro"){Write-ADTLogEntry -Message "Nitro PDF Pro app found, Skipping Branding deletion"}
      else{     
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