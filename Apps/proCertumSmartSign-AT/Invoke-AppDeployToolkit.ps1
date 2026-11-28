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
    AppLang = 'PL'
    AppRevision = '01'
    AppSuccessExitCodes = @(0)
    AppRebootExitCodes = @(1641, 3010)
    AppProcessesToClose = @('proCertumSmartSign','SimplySignDesktop', @{Name='Javaw';CommandLine="*${evn:ProgramFiles}\Certum\SimplySign Desktop\proCertum SmartSign\jre\bin"})  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM2467'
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
     if (Test-Path -Path "$envProgramFilesx86\InstallShield Installation Information\{9766A015-4A97-44A5-9B87-318FA95203AE}\setup.exe")
        {
         Start-ADTProcess -FilePath "$envProgramFilesx86\InstallShield Installation Information\{9766A015-4A97-44A5-9B87-318FA95203AE}\setup.exe"  -ArgumentList "/s /f1`"$($adtSession.DirFiles)\Uninstall.iss`"" -WindowStyle 'Hidden'
         If(Test-Path -Path "$envProgramFiles\Certum\SimplySign Desktop")
       {
        Remove-ADTFolder -Path "$envProgramFiles\Certum\SimplySign Desktop" -ErrorAction SilentlyContinue
       }

        If(Test-Path -Path "$envProgramFiles\Certum")
       {
        Remove-ADTFolder -Path "$envProgramFiles\Certum" -ErrorAction SilentlyContinue
       }

        If(Test-Path -Path "$envProgramFilesx86\InstallShield Installation Information\{9766A015-4A97-44A5-9B87-318FA95203AE}")
       {
        Remove-ADTFolder -Path "$envProgramFilesx86\InstallShield Installation Information\{9766A015-4A97-44A5-9B87-318FA95203AE}" -ErrorAction SilentlyContinue
       }

       $directoryInfo = "$envProgramFilesx86\InstallShield Installation Information"
     if( (Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue| Measure-Object).Count -eq 0)
     {
        Remove-ADTFolder -Path "$envProgramFilesx86\InstallShield Installation Information" -ErrorAction SilentlyContinue
     } 
        
        }
       
       Start-Sleep -Seconds 10

       Get-ChildItem -Path "$($adtSession.DirFiles)" -ErrorAction SilentlyContinue | Unblock-File
        $InstalledVers = (Get-ADTApplication -Name "proCertum SmartSign*").DisplayVersion
        ForEach($InstalledVer in $InstalledVers)
        {
            if([version]$InstalledVer -lt [Version]$adtSession.AppVersion)
            {
                Write-ADTLogEntry -Message "A lower version of proCertum SmartSign [$InstalledVer] is available on the device. Hence, upgrading it to the latest version [$($adtSession.AppVersion)]."
                
                Uninstall-ADTApplication -Name "proCertum SmartSign*" -FilterScript { $_.Publisher -match "Certum*"} -ApplicationType "MSI"
      If(Test-Path -Path "$envProgramFiles\Certum\SimplySign Desktop")
       {
        Remove-ADTFolder -Path "$envProgramFiles\Certum\SimplySign Desktop" -ErrorAction SilentlyContinue
       }

        If(Test-Path -Path "$envProgramFiles\Certum")
       {
        Remove-ADTFolder -Path "$envProgramFiles\Certum" -ErrorAction SilentlyContinue
       }
                Start-Sleep -Seconds 10
            }
        }

        

     ##*  Remove files folder
          ##*=========================================================================================================

           Remove-ADTFileFromUserProfiles -Path "AppData\Roaming\Unizeto\proCertum\SmartSign"
           Remove-ADTFileFromUserProfiles -Path "AppData\Roaming\Unizeto"
           Remove-ADTRegistrykey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4704_Certum_ProCertumSmartSign_9.4.3.90_PKG_R1"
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

   if([Version](Get-ADTApplication -Name "proCertum SmartSign*)").DisplayVersion -ge [Version]$adtSession.AppVersion) 
    {
        Write-ADTLogEntry -message "Higher version or current version of the application is installed in the device. Skipping the installation."
    }
    else
    {
          Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/qn ALLUSERS=1 AgreeToLicense=Yes ISCHECKFORUPDATES=0 ROOTDRIVE=C:\ ARPNOREMOVE=1 ARPNOMODIFY=1 REBOOT=ReallySuppress"
    }
    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>
    
    ##All user's configuration will be handled only with this if condition
     ##====================================================================================================================
       ##Coping user config files to each user
            $defusr = "$env:Systemdrive\Users\Default"
            $ProfilePaths = Get-ADTUserProfiles | Select-Object -ExpandProperty 'ProfilePath'
            ForEach ($Path in $ProfilePaths)
            {
                If($Path -ne $defusr){
                #copy config files
                $testPath = Test-Path "$Path\AppData\Roaming\Unizeto\proCertum\SmartSign"
                if ($testpath)
                {
		            Copy-ADTFile -path "$($adtSession.DirFiles)\proCertumSmartSign.xml" -Destination "$Path\AppData\Roaming\Unizeto\proCertum\SmartSign\"
                }
                else
                {
                    New-ADTFolder -Path "$Path\AppData\Roaming\Unizeto"
                    New-ADTFolder -Path "$Path\AppData\Roaming\Unizeto\proCertum"
                    New-ADTFolder -Path "$Path\AppData\Roaming\Unizeto\proCertum\SmartSign"
		            Copy-ADTFile -path "$($adtSession.DirFiles)\proCertumSmartSign.xml" -Destination "$Path\AppData\Roaming\Unizeto\proCertum\SmartSign\"
                }
               
             }
            }

            Start-Sleep -Seconds 5


      If(Test-Path -Path "$envPublic\Desktop\proCertum SmartSign.lnk")
        {
            Remove-Item -Path "$envPublic\Desktop\proCertum SmartSign.lnk" -Force
        }

    If(Test-Path -Path "$envPublic\Desktop\SimplySign Desktop.lnk")
    {
        Remove-Item -Path "$envPublic\Desktop\SimplySign Desktop.lnk" -Force
    }

   
    ##All user's configuration will be handled only with this if condition
     if([Version](Get-ADTApplication -Name "proCertum SmartSign*").DisplayVersion -ge [Version]$adtSession.AppVersion) 
    {
        ##All user's configuration will be handled only with this if condition
        If($Platform -eq "RAPPS"){
        }
        else
        {
        }

        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }

    }
    else
    {
        Write-ADTLogEntry -Message "proCetrum SmartSign app not found, skipping Branding creation"
    }
        Show-ADTInstallationPrompt -Message 'proCertum SmartSign SimplySign Desktop application is installed on your machine. Kindly save all your work and Reboot your machine for complete installation.' -ButtonRightText 'OK' -Icon Information -NoWait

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
    
    $saiwParams = @{
        AllowDefer = $true
        DeferTimes = $DeferCount
        CheckDiskSpace = $true
        PersistPrompt = $true
        ForceCountdown = 900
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
    if(Get-ADTApplication -Name "proCertum SmartSign*")
    {
        Uninstall-ADTApplication -Name "proCertum SmartSign*" -FilterScript { $_.Publisher -match "Certum*"} -ApplicationType 'MSI'
    }

    ##*  Remove files folder
    ##*=========================================================================================================

       Remove-ADTFileFromUserProfiles -Path "AppData\Roaming\Unizeto\proCertum\SmartSign" 
       Remove-ADTFileFromUserProfiles -Path "AppData\Roaming\Unizeto"

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

     ##<Remove branding registry>
      if(!(Get-ADTApplication -Name "proCertum SmartSign*"))
    {
        If((Get-ChildItem -Path "$envProgramFiles\Certum\SimplySign Desktop" -force -erroraction SilentlyContinue | Measure-Object).Count -eq 0) 
        {
            Remove-ADTFolder -Path "$envProgramFiles\Certum\SimplySign Desktop" 
        }
        Branding-Key -Action "Delete"
        Show-ADTInstallationPrompt -Message 'proCertum SmartSign SimplySign Desktop application is uninstalled from your machine. Kindly save all your work and Reboot your machine for complete removal.' -ButtonRightText 'OK' -Icon Information -NoWait

    }

    else
    {
    Write-ADTLogEntry -Message "proCertum SmartSign bits app found, Skipping Branding deletion"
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
        Get-ChildItem -LiteralPath "$PSScriptRoot\PSAppDeployToolkit" -File | Unblock-File -ErrorAction Ignore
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
                Get-ChildItem -LiteralPath $_.FullName -File | Unblock-File -ErrorAction Ignore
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