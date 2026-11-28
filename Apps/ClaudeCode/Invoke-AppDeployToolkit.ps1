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
    AppProcessesToClose = @('Claude') # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM5728'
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

    ## Show Welcome Message, close processes if specified, allow up to 1 deferrals, verify there is enough disk space to complete the install, and persist the prompt.
    $Defertime = 900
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


    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File

    If (Test-Path "$envProgramFiles\ClaudeCode\managed-settings.json")
    {

        Try
        {

        #remove deny permissions

        $system = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-18')

        function Clear-AllDenyAces {
            param([Parameter(Mandatory)][string]$Path)
        
            $isContainer = (Get-Item -LiteralPath $Path -Force).PSIsContainer
        
            if ($isContainer) {
                $acl = New-Object System.Security.AccessControl.DirectorySecurity
                $acl = Get-Acl -LiteralPath $Path
            } else {
                $acl = Get-Acl -LiteralPath $Path
            }
        
            $acl.SetOwner($system)
            $acl.SetAccessRuleProtection($true, $true)
        
            $denies = @($acl.Access | Where-Object { $_.AccessControlType -eq 'Deny' })
            foreach ($rule in $denies) {
                [void]$acl.RemoveAccessRuleSpecific($rule)
            }
        
            # Keep SYSTEM at Full Control. Use enum flags, not strings.
            if ($isContainer) {
                $inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit,ObjectInherit'
            } else {
                $inherit = [System.Security.AccessControl.InheritanceFlags]::None
            }
            $prop = [System.Security.AccessControl.PropagationFlags]::None
        
            $systemRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
                $system, 'FullControl', $inherit, $prop, 'Allow')
            $acl.SetAccessRule($systemRule)
        
            Set-Acl -LiteralPath $Path -AclObject $acl
            Write-Output "Cleared $($denies.Count) deny entries on $Path"
        }
        
        $folder = "$env:ProgramFiles\ClaudeCode"
        $file   = Join-Path $folder "managed-settings.json"
        
        $item = Get-Item -LiteralPath $file -Force
        if ($item.IsReadOnly) { $item.IsReadOnly = $false }
        
        Clear-AllDenyAces -Path $file
        Clear-AllDenyAces -Path $folder





        Remove-ADTFile -Path "$envProgramFiles\ClaudeCode\managed-settings.json"

        Write-ADTLogEntry -Message "Old managed-settings.json file present proceeding with the file removal"
        }

        catch
        {

        Write-ADTLogEntry -Message "Error occured while removing old managed-settings.json file"

        }

    }

    else

    {

    Write-ADTLogEntry -Message "No managed-settings.json file present proceeding with the installation"

    }

    $UserProfiles = Get-ADTUserProfiles | Select-Object -ExpandProperty 'ProfilePath' 
    foreach($ProfilePath in $UserProfiles)
    {
    if (Test-Path "$ProfilePath\.claude\settings.json")

    {
        try
        {
        $date = Get-Date -Format "MM-dd-yyyy-HH-mm"
        Rename-Item -Path "$ProfilePath\.claude\settings.json" -NewName "settings-$($date).json" -Force 
        Write-ADTLogEntry -Message "settings.json file present proceeding with the backup of the file"
        }

        catch
        {
        Write-ADTLogEntry -Message "Error occured during renaming settings.json file"
        }
    }

    else
    {

    Write-ADTLogEntry -Message "No settings.json file present proceeding with the installation"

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
    if(!(Test-Path "$envProgramFiles\ClaudeCode\managed-settings.json"))
        {

        Try
        {
        Copy-ADTFile -Path "$($adtSession.DirFiles)\managed-settings.json" -Destination "$envProgramFiles\ClaudeCode" -Recurse

        Write-ADTLogEntry -Message "managed-settings.json copied successfully, setting file "

        
        $file = Get-Item -LiteralPath "$env:ProgramFiles\ClaudeCode\managed-settings.json"
        
        $system = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-18')      
        $admins = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')  
        $users  = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-545')  
        
        $acl = New-Object System.Security.AccessControl.FileSecurity        
        $acl.SetAccessRuleProtection($true, $false)
        $acl.SetOwner($system)        
        $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            $system, 'FullControl', 'Allow')))
        $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            $admins, 'ReadAndExecute', 'Allow')))
        $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            $users, 'ReadAndExecute', 'Allow')))

        $writeRights = 'Write, Delete, ChangePermissions, TakeOwnership'
        foreach($principal in @($admins, $users)){
            $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            $principal, $writeRights, 'Deny')))

        }
        
        Set-Acl -LiteralPath $file.FullName -AclObject $acl



        $folder = Split-Path -Path "$env:ProgramFiles\ClaudeCode\managed-settings.json" -Parent
        $folderAcl = New-Object System.Security.AccessControl.DirectorySecurity
        $folderAcl.SetAccessRuleProtection($true, $false)
        $folderAcl.SetOwner($system)
        
        $inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit,ObjectInherit'
        $prop    = [System.Security.AccessControl.PropagationFlags]::None
        $folderAcl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            $system, 'FullControl', $inherit, $prop, 'Allow')))
        $folderAcl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            $admins, 'ReadAndExecute', $inherit, $prop, 'Allow')))
        $folderAcl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            $users, 'ReadAndExecute', $inherit, $prop, 'Allow')))
        $denyRights = 'DeleteSubdirectoriesAndFiles, Write, Delete, ChangePermissions, TakeOwnership'
        foreach ($principal in @($admins, $users)) {
            $folderAcl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
                $principal, $denyRights, $inherit, $prop, 'Deny')))
        }
        
        Set-Acl -LiteralPath $folder -AclObject $folderAcl



        }

        Catch{

        Write-ADTLogEntry -Message "Error occured while copying file or setting permissions"

        exit 1

        }

        }
    else
        {
           Write-ADTLogEntry -Message "managed-settings.json file is already available on the device. Hence, skipping the installation."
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
    $UserProfiles = Get-ADTUserProfiles | Select-Object -ExpandProperty 'ProfilePath' 
    foreach($ProfilePath in $UserProfiles)
    {
    if (!(Test-Path "$ProfilePath\.claude\settings.json"))

    {

    Try
    {
    Copy-ADTFile -Path "$($adtSession.DirFiles)\settings.json" -Destination "$ProfilePath\.claude" -Recurse
    }

    Catch
    {
    Write-ADTLogEntry -Message "Error occured while copying file"
    }

    }
        
    }

    }
    
    ##====================
    #<Branding Registry>
    ##====================
    
    If (Test-Path "$envProgramFiles\ClaudeCode\managed-settings.json")
    {

      Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayName' -Value "$($adtSession.AppName)" -Type String
      Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayVersion' -Value "$($adtSession.AppVersion)" -Type String
      Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'Publisher' -Value "$($adtSession.AppVendor)" -Type String
      Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'UninstallString' -Value "Invoke-AppDeployToolkit.exe Uninstall" -Type String
      Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoModify' -Value '1' -Type Dword
      Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoRemove' -Value '1' -Type Dword
      Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoRepair' -Value '0' -Type Dword        
        
        
      Branding-Key -Action "Create"
      If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }
    else
    {
    Write-ADTLogEntry -Message "Claude Code app not found, Skipping Branding creation"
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
    $Defertime = 900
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
       If (Test-Path "$envProgramFiles\ClaudeCode\managed-settings.json")
    {
        Try
        {


                #remove deny permissions

        $system = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-18')

        function Clear-AllDenyAces {
            param([Parameter(Mandatory)][string]$Path)
        
            $isContainer = (Get-Item -LiteralPath $Path -Force).PSIsContainer
        
            if ($isContainer) {
                $acl = New-Object System.Security.AccessControl.DirectorySecurity
                $acl = Get-Acl -LiteralPath $Path
            } else {
                $acl = Get-Acl -LiteralPath $Path
            }
        
            $acl.SetOwner($system)
            $acl.SetAccessRuleProtection($true, $true)
        
            $denies = @($acl.Access | Where-Object { $_.AccessControlType -eq 'Deny' })
            foreach ($rule in $denies) {
                [void]$acl.RemoveAccessRuleSpecific($rule)
            }
        
            # Keep SYSTEM at Full Control. Use enum flags, not strings.
            if ($isContainer) {
                $inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit,ObjectInherit'
            } else {
                $inherit = [System.Security.AccessControl.InheritanceFlags]::None
            }
            $prop = [System.Security.AccessControl.PropagationFlags]::None
        
            $systemRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
                $system, 'FullControl', $inherit, $prop, 'Allow')
            $acl.SetAccessRule($systemRule)
        
            Set-Acl -LiteralPath $Path -AclObject $acl
            Write-Output "Cleared $($denies.Count) deny entries on $Path"
        }
        
        $folder = "$env:ProgramFiles\ClaudeCode"
        $file   = Join-Path $folder "managed-settings.json"
        
        $item = Get-Item -LiteralPath $file -Force
        if ($item.IsReadOnly) { $item.IsReadOnly = $false }
        
        Clear-AllDenyAces -Path $file
        Clear-AllDenyAces -Path $folder

        Remove-ADTFile -Path "$envProgramFiles\ClaudeCode\managed-settings.json"

        Write-ADTLogEntry -Message "managed-settings.json file present proceeding with the file removal"
        }

        catch
        {

        Write-ADTLogEntry -Message "Error occured while removing old managed-settings.json file"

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
    If (Test-Path "$envProgramFiles\ClaudeCode\managed-settings.json")
    {
    Write-ADTLogEntry -Message "Claude app found, Skipping Branding deletion"
    }
    else
    {
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)"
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