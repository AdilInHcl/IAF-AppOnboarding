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
    AppProcessesToClose = @(@{ Name = 'bash'; Description = 'Rtools Bash' }) 
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM5613'
    Platform = 'AMC and AVC'

    # Install Titles (Only set here to override defaults set by the toolkit).
    InstallName = ""
    InstallTitle = " "

    # Script variables.
    DeployAppScriptFriendlyName = $MyInvocation.MyCommand.Name
    DeployAppScriptParameters = $PSBoundParameters
    DeployAppScriptVersion = '4.1.5'
    DeployAppScriptDate = '2026-02-11'     # Do not modify the DATE here, it should be 2026-2-11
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

    $InstalledVers = (Get-ADTApplication -Name "Rtools*").DisplayVersion
    ForEach($InstalledVer in $InstalledVers)
    {
        if([version]$InstalledVer -lt [version]$adtSession.AppVersion)
        {
            Write-ADTLogEntry -Message "A lower version of $($adtSession.AppName) [$InstalledVer] is available on the device. Hence, upgrading it to the latest version [$($adtSession.AppVersion)]."

            Uninstall-ADTApplication -Name "Rtools*" -ApplicationType "EXE" -ArgumentList "/SP- /VERYSILENT /ALLUSERS /SUPPRESSMSGBOXES /NORESTART /LOG=`"$envProgramData\AZMDM\AppLogs\$($adtSession.AppVendor)_$($adtSession.AppName)_$($InstalledVer)_PKG_Uninstall.log`""

            Start-Sleep -Seconds 10
        }
    }

    if(!(Get-ADTApplication -Name "Rtools*"))
    { 
        #Cleanup of junction folder
        if (Test-Path "$envProgramData\RTools") {
            Remove-ADTFolder -Path "$envProgramData\RTools" -ErrorAction SilentlyContinue
        } 

        # Get Machine PATH variable value
        $currentPath = [System.Environment]::GetEnvironmentVariable('Path', 'Machine')

        # RTools PATH entries to remove
        $rToolsPaths = @(
            "$envProgramData\RTools"
            "$envProgramData\RTools\mingw64\bin"
            "$envProgramData\RTools\mingw32\bin"
            "$envProgramData\RTools\x86_64-w64-mingw32.static.posix\bin"
            "$envProgramData\RTools\usr\bin"
        )

        # Check and remove RTools PATH entries
        if ($currentPath) 
        {
            $pathEntries = $currentPath -split ';'
            foreach ($rToolsPath in $rToolsPaths) {
                if ($pathEntries -contains $rToolsPath) {
                    $pathEntries = $pathEntries | Where-Object {
                        $_ -ne $rToolsPath
                    }

                    Write-ADTLogEntry -Message "Removed PATH entry: $rToolsPath"
                }
                else {
                    Write-ADTLogEntry -Message "PATH entry not found: $rToolsPath"
                }
            }

            # Create new Machine PATH
            $newPath = ($pathEntries | Where-Object { $_ }) -join ';'

            # Update only if a change is required
            if ($currentPath -ne $newPath) {
                [System.Environment]::SetEnvironmentVariable('Path', $newPath, 'Machine')

                Write-ADTLogEntry -Message "Removed RTools PATH entries from Machine PATH successfully."
            }
            else {
                Write-ADTLogEntry -Message "No RTools PATH entries found in Machine PATH."
            }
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
    
    $MajVer = (($adtSession.AppVersion -split '\.')[0..1] -join '')
    $Version = (Get-ADTApplication -Name "Rtools*").DisplayVersion

    if(!([version]$Version -ge [version]$adtSession.AppVersion))
    {
        Write-ADTLogEntry -Message "Installing Rtools version [$($adtSession.AppVersion)] at [$envProgramFiles\rtools$MajVer]."

        $Arguments = "/DIR=`"$envProgramFiles\rtools$MajVer`" /SP- /VERYSILENT /ALLUSERS /SUPRESSMSGBOXES /NORESTART /LOG=`"$envProgramData\AZMDM\AppLogs\$($adtSession.AppVendor)_$($adtSession.AppName)_$($adtSession.AppVersion)_PKG_Install.log`""
        Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList $Arguments
    }
    else
    {
        Write-ADTLogEntry -Message "A higher or equivalent version of Rtool [$($Version)] is already available on the device. Hence, skipping the installation."
    }

    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>

    ##All user's configuration will be handled only with this if condition
    If($Platform -eq "RAPPS"){
        <#Write-ADTLogEntry -message "Platform - $Platform User configuration is being applied"
        
        ##### RAPPS User config - All the ps1 file should be copied####
        If(Test-Path "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"){}
        else{
            New-ADTFolder -LiteralPath "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"
        }

        Copy-ADTFile -Path "$($adtSession.DirFiles)\RAPPS\*" -Destination "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"#>
    }
    else{
        #Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."
    }
    
    $ARPs = Get-ADTApplication -Name "Rtools*"
    if([version]$ARPs.DisplayVersion -ge [version]$($adtSession.AppVersion)) 
    {
        #Create Junction: C:\ProgramData\RTools -> C:\Program Files\rtools
        
        $MajVer = (($adtSession.AppVersion -split '\.')[0..1] -join '')
        if(Test-Path "$env:ProgramFiles\rtools$MajVer")
        {
            New-Item -Path "$env:ProgramData\RTools" -ItemType Junction -Target "$env:ProgramFiles\rtools$MajVer" | Out-Null

            Write-ADTLogEntry -Message "Created junction: [$envProgramData\RTools] -> [$envProgramFiles\rtools$MajVer]"
        }

        # Find installed Rtools version
        $RtoolFolder = Get-ChildItem -Path "$envProgramData\RTools" -Directory | Sort-Object Name -Descending | Select-Object -First 1
   
        if ($RtoolFolder)   
        {
            $EnvPaths = @(
                "$envProgramData\RTools"
                "$envProgramData\RTools\mingw64\bin"
                "$envProgramData\RTools\mingw32\bin"
                "$envProgramData\RTools\x86_64-w64-mingw32.static.posix\bin"
                "$envProgramData\RTools\usr\bin"
            )

            $CurrentPath = [System.Environment]::GetEnvironmentVariable("Path", "Machine")
            foreach ($EnvPath in $EnvPaths)
            {
                if ((Test-Path $EnvPath) -and ($CurrentPath -notlike "*$EnvPath*"))
                {
                    $CurrentPath = "$EnvPath;$CurrentPath"
                    Write-ADTLogEntry -Message "Added PATH entry: $EnvPath"
                }
                elseif ($CurrentPath -like "*$EnvPath*")
                {
                    Write-ADTLogEntry -Message "PATH entry already exists: $EnvPath"
                }
                else
                {
                    Write-ADTLogEntry -Message "PATH does not exist and was not added: $EnvPath"
                }
            }

            [System.Environment]::SetEnvironmentVariable("Path",$CurrentPath,"Machine")
            
            Write-ADTLogEntry -Message "Machine PATH environment variable updated successfully for Rtools."   
        }
        else{   
            Write-ADTLogEntry -Message "RTools installation folder not found."   
        }

        ## Suppressing Uninstall and Change button in ARP
        $ARPs = Get-ADTApplication -Name "Rtools*"
        ForEach ($ARP in $ARPs) 
        {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord -ErrorAction SilentlyContinue
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord -ErrorAction SilentlyContinue
            }
        }
    
        ## Removing Uninstall shortcut
        Get-ChildItem -Path $EnvCommonStartMenuPrograms -Directory -Filter "Rtools*" -ErrorAction SilentlyContinue |
        ForEach-Object {
            Remove-ADTFile -Path "$($_.FullName)\Uninstall Rtools.lnk" -ErrorAction SilentlyContinue            
        }
    }

    ##====================
    #<Branding Registry>
    ##====================
    
    $ARPs = Get-ADTApplication -Name "Rtools*"
    if([version]$ARPs.DisplayVersion -ge [version]$($adtSession.AppVersion)) 
    {
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }
    else{
        Write-ADTLogEntry -Message "Rtools app not found, skipping branding creation."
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

    if (Get-ADTApplication -Name "Rtools*")
    { 
        Uninstall-ADTApplication -Name "Rtools*" -ApplicationType "EXE" -ArgumentList "/SP- /VERYSILENT /ALLUSERS /SUPPRESSMSGBOXES /NORESTART /LOG=`"$envProgramData\AZMDM\AppLogs\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG_Uninstall.log`""  
    }

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>
 
        
    ##====================
    #<Branding Registry>
    ##====================

    if(Get-ADTApplication -Name "Rtools*")
    {
        Write-ADTLogEntry -Message "Rtools app found, skipping branding deletion."
    }
    else{
        # Remove RTools folder if it exists
        if (Test-Path "$envProgramData\RTools") {
            Remove-ADTFolder -Path "$envProgramData\RTools" -ErrorAction SilentlyContinue
        }

        # Get Machine PATH
        $currentPath = [System.Environment]::GetEnvironmentVariable('Path', 'Machine')

        # RTools PATH entries to remove
        $rToolsPaths = @(
            "$envProgramData\RTools"
            "$envProgramData\RTools\mingw64\bin"
            "$envProgramData\RTools\mingw32\bin"
            "$envProgramData\RTools\x86_64-w64-mingw32.static.posix\bin"
            "$envProgramData\RTools\usr\bin"
        )

        # Check and remove RTools PATH entries
        if ($currentPath) {
            $pathEntries = $currentPath -split ';'
            foreach ($rToolsPath in $rToolsPaths) {
                if ($pathEntries -contains $rToolsPath) {
                    $pathEntries = $pathEntries | Where-Object {
                        $_ -ne $rToolsPath
                    }

                    Write-ADTLogEntry -Message "Removed PATH entry: $rToolsPath"
                }
                else {
                    Write-ADTLogEntry -Message "PATH entry not found: $rToolsPath"
                }
            }

            # Create new Machine PATH
            $newPath = ($pathEntries | Where-Object { $_ }) -join ';'

            # Update only if a change is required
            if ($currentPath -ne $newPath) 
            {
                [System.Environment]::SetEnvironmentVariable('Path', $newPath, 'Machine')

                Write-ADTLogEntry -Message 'Removed RTools PATH entries from Machine PATH successfully.'
            }
            else {
                Write-ADTLogEntry -Message 'No RTools PATH entries found in Machine PATH environment variable.'
            }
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

