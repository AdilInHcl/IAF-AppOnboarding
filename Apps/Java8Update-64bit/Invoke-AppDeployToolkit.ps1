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
    [System.Management.Automation.SwitchParameter]$SuppressRebootPassThru,

    [Parameter(Mandatory = $false)]
    [System.Management.Automation.SwitchParameter]$TerminalServerMode,

    [Parameter(Mandatory = $false)]
    [System.Management.Automation.SwitchParameter]$DisableLogging,

    [Parameter(Mandatory = $false)]
    [ValidateRange(0,5)]
    [Int]$DeferCount = 1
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
    AppProcessesToClose = @() # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM3717'
    Platform = 'AMC and AVC'

    # Install Titles (Only set here to override defaults set by the toolkit).
    InstallName = ""
    InstallTitle = " "

    # Script variables.
    DeployAppScriptFriendlyName = $MyInvocation.MyCommand.Name
    DeployAppScriptParameters = $PSBoundParameters
    DeployAppScriptVersion = '4.1.5'
    DeployAppScriptDate = '2026-2-11'     # Do not modify the DATE here, it should be 2026-2-11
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

    ## <Perform Pre-Installation tasks here>

    ## Show Welcome Message, close processes if specified, allow up to 1 deferrals, verify there is enough disk space to complete the install, and persist the prompt.
    $Defertime = 900
    $saiwParams = @{
        AllowDefer = $true
        DeferTimes = $DeferCount
        CheckDiskSpace = $true
        PersistPrompt = $true
        ForceCountdown = $Defertime
    }
       

    #Close app prompt for filtered process via commandline
    $jarFilePath = "$envProgramFiles\Java\jre1.8*\"
    $javaProcesses = Get-CimInstance Win32_Process -Filter "Name='javaw.exe'"
    $filteredProcesses = $javaProcesses | Where-Object {
        $_.CommandLine -like "*$jarFilePath*"
    }
    $dynamicCloseProcesses = @()
    if ($filteredProcesses) {
        Write-ADTLogEntry -Message "Matching Java process found. Preparing CloseProcesses..."
        $dynamicCloseProcesses += @{
            Name = 'javaw'
            Description = 'Java 8 Update'
        }
    }
    if ($dynamicCloseProcesses.Count -gt 0)
    {
        $saiwParams.Add('CloseProcesses', $dynamicCloseProcesses)
        Show-ADTInstallationWelcome @saiwParams
    }
    else
    {
        Write-ADTLogEntry -Message "No matching Java process found"
    }


    $partialCommandLine = "$envProgramFiles\Java\latest\jre-1.8"
    $processes = Get-WmiObject Win32_Process | Where-Object { $_.CommandLine -like "*$partialCommandLine*" }
    if ($processes) {
        foreach ($process in $processes) {
            Write-ADTLogEntry "Found process: $($process.Name) with ID: $($process.ProcessId) and CommandLine: $($process.CommandLine)"
            
            # Attempt to kill the process
            try {
                Stop-Process -Id $process.ProcessId -Force
                Write-ADTLogEntry "Successfully killed process with ID: $($process.ProcessId)"
            }
            catch {
                Write-ADTLogEntry "Failed to kill process with ID: $($process.ProcessId). Error: $_"
            }
        }
    }
    else {
        Write-ADTLogEntry "No process matching the partial command line '$partialCommandLine' found."
    } 
    

    $InstalledVers = (Get-ADTApplication -Name "Java 8 Update*(64-bit)").DisplayVersion
    ForEach($InstalledVer in $InstalledVers)
    {
        if([version]$InstalledVer -lt [version]$adtSession.AppVersion)
        {
            Write-ADTLogEntry -Message "A lower version of $($adtSession.AppName) [$InstalledVer] is available on the device. Hence, upgrading it to the latest version [$($adtSession.AppVersion)]."

            Uninstall-ADTApplication -Name "Java 8 Update*(64-bit)" -FilterScript { $_.Publisher -match "Oracle Corporation" } -ApplicationType "MSI"

            Start-Sleep -Seconds 10
        }
    }

    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\2901_Oracle_Java8Update_8.0.4710.9_PKG_R1" -ErrorAction SilentlyContinue 
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3717_Oracle_Java8Update_8.0.4810.10_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4530_Oracle_Java8Update_8.0.4910.10_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\5217_Oracle_Java8Update_8.0.5010.8_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\5342_Oracle_Java8Update_8.0.5030.1_PKG_R1" -ErrorAction SilentlyContinue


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
    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File
    
    $Version = (Get-ADTApplication -Name "Java 8 Update*(64-bit)").DisplayVersion
    if(!([version]$Version -ge $adtSession.AppVersion))
    {
        Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" 
        
    }
    else
    {
        Write-ADTLogEntry -Message "A higher or equivalent version of $($adtsession.AppName) [$Version] is already available on the device. Hence, skipping the installation."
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
        Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."
        
        ##### User config ###########
       if([version](Get-ADTApplication -Name "Java 8 Update*(64-bit)").DisplayVersion -ge [version]$adtSession.AppVersion)
    {
        ##### for File Copying to User Profile ########
         $UserProfiles = Get-ADTUserProfiles | Select-Object -ExpandProperty 'ProfilePath' 
         foreach($ProfilePath in $UserProfiles)
         {
         #Remove old version appdata:
         if(Test-Path "$ProfilePath\AppData\LocalLow\Sun")
            {
                Remove-ADTFolder -Path "$ProfilePath\AppData\LocalLow\Sun" -ErrorAction SilentlyContinue
            }

         if(!(Test-Path "$ProfilePath\AppData\LocalLow\Sun\Java\Deployment\security"))
            {
                New-ADTFolder -Path "$ProfilePath\AppData\LocalLow\Sun\Java\Deployment\security"
            }

                Copy-ADTFile -Path "$($adtSession.DirFiles)\exception.sites" -Destination "$ProfilePath\AppData\LocalLow\Sun\Java\Deployment\security" -ErrorAction SilentlyContinue
         }
         Start-Sleep -Seconds 5
    }

    }
    
    ##====================
    #<Branding Registry>
    ##====================
    
    if((Get-ADTApplication -Name "Java 8 Update*(64-bit)").DisplayVersion -ge [version]$adtSession.AppVersion)
    {
        $dir = (Get-ADTApplication -Name "Java 8 Update*(64-bit)").InstallLocation

        $installdir = Join-Path $dir "lib" -ErrorAction SilentlyContinue

        if (Test-Path -Path "$installdir")
        {
            Copy-ADTFile -Path "$($adtSession.DirFiles)\fontconfig.properties" -Destination "$installdir" -ErrorAction SilentlyContinue
        }

        $ARPs = Get-ADTApplication -Name "Java 8 Update*(64-bit)"
        ForEach ($ARP in $ARPs)
        {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord -ErrorAction SilentlyContinue
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord -ErrorAction SilentlyContinue
            }
        }

        Remove-ADTFile -Path "$envCommonStartMenuPrograms\Java\About Java.lnk" -ErrorAction SilentlyContinue
        Remove-ADTFile -Path "$envCommonStartMenuPrograms\Java\Check For Updates.lnk" -ErrorAction SilentlyContinue
        Remove-ADTFile -Path "$envCommonStartMenuPrograms\Java\Visit Java.com.url" -ErrorAction SilentlyContinue
        Remove-ADTFile -Path "$envCommonStartMenuPrograms\Java\Get Help.url" -ErrorAction SilentlyContinue

        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppID)" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }
    else
    {
    Write-ADTLogEntry -Message "$($adtsession.AppName) app not found, Skipping Branding creation"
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


    ## <Perform Pre-Uninstallation tasks here>

    #Kill java process:
      $partialCommandLine = "$envProgramFiles\Java\latest\jre-1.8"
    $processes = Get-WmiObject Win32_Process | Where-Object { $_.CommandLine -like "*$partialCommandLine*" }
    if ($processes) {
        foreach ($process in $processes) {
            Write-ADTLogEntry "Found process: $($process.Name) with ID: $($process.ProcessId) and CommandLine: $($process.CommandLine)"
            
            # Attempt to kill the process
            try {
                Stop-Process -Id $process.ProcessId -Force
                Write-ADTLogEntry "Successfully killed process with ID: $($process.ProcessId)"
            }
            catch {
                Write-ADTLogEntry "Failed to kill process with ID: $($process.ProcessId). Error: $_"
            }
        }
    }
    else {
        Write-ADTLogEntry "No process matching the partial command line '$partialCommandLine' found."
    } 
    
    $partialCommandLine = "$envProgramFiles\Java\jre1.8*\"
    $processes = Get-WmiObject Win32_Process | Where-Object { $_.CommandLine -like "*$partialCommandLine*" }
    if ($processes) {
        foreach ($process in $processes) {
            Write-ADTLogEntry "Found process: $($process.Name) with ID: $($process.ProcessId) and CommandLine: $($process.CommandLine)"
            
            # Attempt to kill the process
            try {
                Stop-Process -Id $process.ProcessId -Force
                Write-ADTLogEntry "Successfully killed process with ID: $($process.ProcessId)"
            }
            catch {
                Write-ADTLogEntry "Failed to kill process with ID: $($process.ProcessId). Error: $_"
            }
        }
    }
    else {
        Write-ADTLogEntry "No process matching the partial command line '$partialCommandLine' found."
    } 
    
    Start-Sleep -Seconds 5
   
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
    if(Get-ADTApplication -Name "Java 8 Update*(64-bit)")
    {

    Uninstall-ADTApplication -Name "Java 8 Update*(64-bit)" -ApplicationType "MSI"
    
    }

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    ##==========================
    #<Remove Branding Registry>
    ##==========================
    If (Get-ADTApplication -Name "Java 8 Update*(64-bit)")
    {
    Write-ADTLogEntry -Message "$($adtsession.AppName) found, Skipping Branding deletion"
    }
    else
    {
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