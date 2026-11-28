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
    AppProcessesToClose = @('horizon-client','vmware-view','horizon-eucusbarbitrator64','hznsprrdpwks') # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM1037'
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

    #Previous version uninstallation
    
    $serviceNames = @(
        "ws1etlm",
        "client_service",
        "ftnlsv3hv",
        "ftscanmgrhv",
        "hznsprrdpwks",
        "hznsprdpkws",
        "OmnKsmNotifier",
        "USBArbService"
    )
    foreach ($serviceName in $serviceNames) {
        $svc = Get-WmiObject Win32_Service -Filter "Name='$serviceName'" -ErrorAction SilentlyContinue
    
        if ($svc -and $svc.ProcessId -ne 0) {
            for ($i = 1; $i -le 3; $i++) {
                Write-Output "Attempt $i to stop $serviceName"
    
                Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
                Start-Sleep -Seconds 2
    
                $svc = Get-WmiObject Win32_Service -Filter "Name='$serviceName'"
    
                if ($svc.State -eq "Stopped") {
                    Write-Output "$serviceName stopped successfully."
                    break
                }
    
                if ($svc.ProcessId -ne 0) {
                    Write-Output "Killing PID $($svc.ProcessId)"
                    Stop-Process -Id $svc.ProcessId -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }

     $partialCommandLine = "$envCommonProgramFiles\Omnissa"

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
    
    $Reg = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    $Find = Get-ItemProperty $Reg -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "Omnissa Horizon Client*" -and $_.SystemComponent -ne 1 }
    foreach ($app in $Find) {
        try {
           $InstalledVersion = ($app.DisplayVersion -split '\.')[0..2] -join '.'

            if ([version]$InstalledVersion -lt [version]$adtSession.AppVersion) {
                Uninstall-ADTApplication -Name $app.DisplayName -FilterScript { $_.Publisher -match 'Omnissa*' -and $_.SystemComponent -ne 1 } -ArgumentList "/silent /uninstall /norestart" -WindowStyle 'Hidden'
                Start-Sleep -Seconds 5
            }
        }
        catch {
            Write-ADTLogEntry -Message "Skipping invalid version: $($app.DisplayVersion)"
        }
    }
    
    if((Get-ChildItem "$envProgramData\Omnissa" -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
            {
                Remove-ADTFolder -Path "$envProgramData\Omnissa" -ErrorAction SilentlyContinue
            }
        Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Omnissa Horizon Client" -ErrorAction SilentlyContinue
        
        
    
    ## Remove registry branding

    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1037_Omnissa_OmnissaHorizonClient_8.14.0_PKG_R1" -Recurse -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4518_Omnissa_HorizonClient_8.18.0.51429_PKG_R1" -Recurse -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4518_Omnissa_HorizonClient_8.18.0.51429_PKG_R2" -Recurse -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4518_Omnissa_HorizonClient_8.18.0.51429_PKG_R3" -Recurse -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4518_Omnissa_HorizonClient_8.18.0.51429_PKG_R4" -Recurse -ErrorAction SilentlyContinue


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

     $app = Get-ADTApplication -Name "Omnissa Horizon Client*" -ErrorAction SilentlyContinue | Select-Object -First 1
    
    if (!$app)
    {
        Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/silent /install /norestart SKIP_DOTNET_RUNTIME_INSTALL=1 IGNORE_DOTNET_CHECK=1 VDM_SERVER=GHO-VMS INSTALL_SFB=0 INSTALL_HTML5MMR=0 AUTO_UPDATE_ENABLED=0"
    }
    else
    {
        $InstalledVersion = ($app.DisplayVersion -split '\.')[0..2] -join '.'
    
        if ([version]$InstalledVersion -lt [version]$adtSession.AppVersion)
        {
            Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/silent /install /norestart SKIP_DOTNET_RUNTIME_INSTALL=1 IGNORE_DOTNET_CHECK=1 VDM_SERVER=GHO-VMS INSTALL_SFB=0 INSTALL_HTML5MMR=0 AUTO_UPDATE_ENABLED=0"
        }
        else
        {
            Write-ADTLogEntry -Message "A higher or equal version is already installed."
        }
    }
   
    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>

    ##All user's configuration will be handled only with this if condition
   If($Platform -eq "RAPPS")
        {
        }
        else
        {
            $UserProfiles = Get-ADTUserProfiles | Select-Object -ExpandProperty 'ProfilePath' 
            foreach($ProfilePath in $UserProfiles)
            {
                if(!(Test-Path "$ProfilePath\AppData\Roaming\Omnissa\Omnissa Horizon Client"))
                {
                    New-ADTFolder -LiteralPath "$ProfilePath\AppData\Roaming\Omnissa\Omnissa Horizon Client"
                }
                Copy-ADTFile -Path "$($adtSession.DirFiles)\prefs.txt" -Destination "$ProfilePath\AppData\Roaming\Omnissa\Omnissa Horizon Client"
            }
        }

        

    ##====================
    #<Branding Registry>
    ##====================
    
        $app = Get-ADTApplication -Name "Omnissa Horizon Client*" -ErrorAction SilentlyContinue | Select-Object -First 1
        $InstalledVersion = ($app.DisplayVersion -split '\.')[0..2] -join '.'

    if([version]$InstalledVersion -ge [version]$adtSession.AppVersion)
    {
       $ARPs = Get-ADTApplication -Name "Omnissa Horizon Client" 
        ForEach ($ARP in $ARPs)
        {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
         Remove-ADTFile -Path "$envPublic\Desktop\Omnissa Horizon Client.lnk" 
        if(!(Test-path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Omnissa Horizon Client"))
        {
            New-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Omnissa Horizon Client"
        }
        if(Test-path -path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Omnissa Horizon Client.lnk")
        {
            Move-Item -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Omnissa Horizon Client.lnk" -Destination "$envProgramData\Microsoft\Windows\Start Menu\Programs\Omnissa Horizon Client\"
        }
        }
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }
    ## Display a message at the end of the install.
   Show-ADTInstallationPrompt -Message "The installation of Omnissa Horizon Client is completed. Kindly save all your work and reboot your machine for complete installation." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30
    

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
    
    $serviceNames = @(
        "ws1etlm",
        "client_service",
        "ftnlsv3hv",
        "ftscanmgrhv",
        "hznsprrdpwks",
        "hznsprdpkws",
        "OmnKsmNotifier",
        "USBArbService"
    )
    foreach ($serviceName in $serviceNames) {
        $svc = Get-WmiObject Win32_Service -Filter "Name='$serviceName'" -ErrorAction SilentlyContinue
    
        if ($svc -and $svc.ProcessId -ne 0) {
            for ($i = 1; $i -le 3; $i++) {
                Write-Output "Attempt $i to stop $serviceName"
    
                Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
                Start-Sleep -Seconds 2
    
                $svc = Get-WmiObject Win32_Service -Filter "Name='$serviceName'"
    
                if ($svc.State -eq "Stopped") {
                    Write-Output "$serviceName stopped successfully."
                    break
                }
    
                if ($svc.ProcessId -ne 0) {
                    Write-Output "Killing PID $($svc.ProcessId)"
                    Stop-Process -Id $svc.ProcessId -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }
     $partialCommandLine = "$envCommonProgramFiles\Omnissa"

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

    if(Get-ADTApplication -Name "Omnissa Horizon Client*")
    {
    Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/uninstall /silent /norestart" -WindowStyle 'Hidden'
    }


    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>
    
    
    ##==========================
    #<Remove Branding Registry>
    ##==========================

    if (!(Get-ADTApplication -Name 'Omnissa Horizon Client*'))
    {
       Remove-ADTFolder -Path "$envProgramData\Omnissa\Horizon" -ErrorAction SilentlyContinue

    If((Get-ChildItem -Path "$envProgramData\Omnissa" -ErrorAction SilentlyContinue).Count -eq 0) 
      {
      #Delete the folder
      Remove-ADTFolder -Path "$envProgramData\Omnissa" -ErrorAction SilentlyContinue
      }
      Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Omnissa Horizon Client" -ErrorAction SilentlyContinue

        Branding-Key -Action "Delete"
    }

    ## Display a message at the end of the uninstall.
    Show-ADTInstallationPrompt -Message "The uninstallation of Omnissa Horizon Client is completed. Kindly save all your work and reboot your machine for complete removal." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30

 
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