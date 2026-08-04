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
    AppLang = 'PT'
    AppRevision = '01'
    AppSuccessExitCodes = @(0)
    AppRebootExitCodes = @(1641, 3010)
    AppProcessesToClose = @(@{ Name = 'javaw'; CommandLine = "*$envProgramFilesx86\Arquivos de Programas RFB\Programas SPED\SpedContabil\jre\bin\javaw.exe*"; Description = 'SpedContabil' }) # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM4720'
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
   Show-ADTInstallationWelcome -CloseProcesses "mysqld-nt" -Silent
   
   $Processes = Get-Process
   $targetPath ="$envProgramFilesX86\Arquivos de Programas RFB\Programas SPED"
   
   if(-not($Processes -eq $null)){
       foreach ($process in $Processes){
           if($process.Path -like "$targetPath*"){
            Stop-Process $process.ID -Force -ErrorAction SilentlyContinue
           }
       }
   }

    #Previous version uninstallation
   
    $Reg = @( "HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*" )
    $Find = Get-ItemProperty $Reg -EA 0 | select DisplayName,DisplayVersion | Where { $_.DisplayName -like "Sped Contábil *" }
    $DisplayVer = $Find.DisplayVersion
    If ([version]$DisplayVer -lt [version]$($adtSession.AppVersion))
    {
    Uninstall-ADTApplication -Name "Sped Contábil *" -FilterScript { $_.Publisher -match 'Receita Federal do Brasil' } -ApplicationType "EXE" -ArgumentList "-q -splash"
    Start-Sleep -Seconds 10
    Write-ADTLogEntry -Message "A lower version of Sped Contábil [$InstalledVer] is available on the device. Hence, upgrading it to the latest version [$($adtSession.AppVersion)]."
        
    $serviceName = "EventLog"
    $service = Get-Service $serviceName -ErrorAction SilentlyContinue
    if ($service) {
     
        if ($service.Status -eq "Running") {
            Stop-Service $serviceName -Force -ErrorAction SilentlyContinue
        }
    }

    if(Test-Path -Path "$envProgramFilesx86\Arquivos de Programas RFB\Programas SPED\SpedContabil")
    {
     Remove-ADTFolder -Path "$envProgramFilesx86\Arquivos de Programas RFB\Programas SPED\SpedContabil" -ErrorAction SilentlyContinue
    }
    Start-Sleep -s 10
    if((Get-ChildItem "$envProgramFilesx86\Arquivos de Programas RFB\Programas SPED" -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
    {
    Remove-ADTFolder -Path "$envProgramFilesx86\Arquivos de Programas RFB\Programas SPED" -ErrorAction SilentlyContinue
    } 
    Start-Sleep -s 10
    if((Get-ChildItem "$envProgramFilesx86\Arquivos de Programas RFB" -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
    {
    Remove-ADTFolder -Path "$envProgramFilesx86\Arquivos de Programas RFB" -ErrorAction SilentlyContinue
    } 

    $serviceName = "EventLog"
    $service = Get-Service $serviceName -ErrorAction SilentlyContinue
    if ($service) {
     
        if ($service.Status -eq "Stopped") {
            Start-Service $serviceName -ErrorAction SilentlyContinue
        }
    }

    }
    else
    {
    Write-ADTLogEntry -Message "A higher or equivalent version of Sped Contábil is already available on the platform, so the uninstallation process has been skipped."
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

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File
    $Version = (Get-ADTApplication -Name "Sped Contábil *").DisplayVersion
    if(!([version]$Version -ge $adtSession.AppVersion))
    {
        Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)"  -ArgumentList "-q -overwrite -dir `"C:\Program Files (x86)\Arquivos de Programas RFB\Programas SPED\SpedContabil`""
        
        Start-Sleep -s 10
        $Processes = Get-Process | Where-Object { $_.Name -like "javaw*" }
        $javapath1 ="$envProgramFilesX86\Arquivos de Programas RFB\Programas SPED\SpedContabil\jre\bin\javaw.exe"

        if(-not($Processes -eq $null)){
        foreach ($process in $Processes){
        if($process.Path -eq $javapath1){
        Stop-Process $process.ID -Force
           }
         }
       }

   }
    else{
        Write-ADTLogEntry -Message "A higher or equivalent version of Sped Contábil [$Version] is already available on the device. Hence, skipping the installation."
    }
   
    Start-Sleep -s 10
    if (Test-Path -path "$envCommonDesktop\SpedContabil.lnk")
         {
          Remove-ADTFile -Path "$envCommonDesktop\SpedContabil.lnk" -ErrorAction SilentlyContinue
         }
    if(Test-Path -Path "$envCommonStartMenuPrograms\Programas SPED\Desinstalar SpedContabil.lnk")
        {
         Remove-ADTFile -path "$envCommonStartMenuPrograms\Programas SPED\Desinstalar SpedContabil.lnk" -ErrorAction SilentlyContinue
        }
    if(Test-Path -Path "$envCommonStartMenuPrograms\Programas SPED\Programas SPED\Desinstalar SpedContabil.lnk")
        {
         Remove-ADTFile -path "$envCommonStartMenuPrograms\Programas SPED\Programas SPED\Desinstalar SpedContabil.lnk" -ErrorAction SilentlyContinue
        }

    ##Providing Modify permission to "ProgramFilesX86\Arquivos de Programas RFB\Programas SPED\SpedContabil"
    if (Test-Path "$envProgramFilesX86\Arquivos de Programas RFB\Programas SPED\SpedContabil")
    {
    $Path = "$envProgramFilesX86\Arquivos de Programas RFB\Programas SPED\SpedContabil"

    # Resolve the Users group on the device
    $UsersGroup = (New-Object System.Security.Principal.SecurityIdentifier("S-1-5-32-545")).Translate([System.Security.Principal.NTAccount])

    # Get ACL
    $Acl = Get-Acl -Path $Path

    # Create a Modify allow rule
    $AccessRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
        $UsersGroup,
        "Modify",
        "ContainerInherit,ObjectInherit",
        "None",
        "Allow"
    )

    # Add the rule
    $Acl.SetAccessRule($AccessRule)

    # Apply ACL
    Set-Acl -Path $Path -AclObject $Acl

    Start-Sleep -Seconds 5
    }

    ##*Changing ARP buttons.
    ##*============================================================

    if((Get-ADTApplication -Name "Sped Contábil *").DisplayVersion -eq $adtSession.AppVersion)
    {
        #Hiding Remove\Change button in AddRemovePrograms
        $ARPs = Get-ADTApplication -Name "Sped Contábil *"
        ForEach ($ARP in $ARPs) {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRepair" -Value "0" -Type DWord
            }
        }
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
       <# Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."
        
        ##### User config ###########
        
        ##### For all user related configuration in AMC & AVCC, config should be handled for Default profile also (If it's a Coreapp or It's for Device base Installation)
        #>
		
		
    }

    ##====================
    #<Branding Registry>
    ##====================

   $ARPs = Get-ADTApplication -Name 'Sped Contábil *'
    if (Compare-Version $($adtSession.AppVersion) $ARPs.DisplayVersion "eq") {
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }else{Write-ADTLogEntry -Message "Sped Contábil app not found, Skipping Branding creation"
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
    Show-ADTInstallationWelcome -CloseProcesses "mysqld-nt" -Silent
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
    $Processes = Get-Process
    $targetPath ="$envProgramFilesX86\Arquivos de Programas RFB"
    
    if(-not($Processes -eq $null)){
        foreach ($process in $Processes){
            if($process.Path -like "$targetPath*"){
             Stop-Process $process.ID -Force -ErrorAction SilentlyContinue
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

    if((Get-ADTApplication -Name "Sped Contábil *").DisplayVersion -eq $adtSession.AppVersion)
    {
    Uninstall-ADTApplication -Name "Sped Contábil *" -FilterScript { $_.Publisher -match 'Receita Federal do Brasil' } -ApplicationType "EXE" -ArgumentList "-q -splash"
    Start-Sleep -s 30
    }

    $serviceName = "EventLog"
    $service = Get-Service $serviceName -ErrorAction SilentlyContinue
    if ($service) {
     
        if ($service.Status -eq "Stopped") {
            Start-Service $serviceName -ErrorAction SilentlyContinue
        }
    }

    if(!(Get-ADTApplication -Name "Sped Contábil *"))
    {
     if(Test-Path -Path "$envProgramFilesx86\Arquivos de Programas RFB\Programas SPED\SpedContabil")
    {
     Remove-ADTFolder -Path "$envProgramFilesx86\Arquivos de Programas RFB\Programas SPED\SpedContabil" -ErrorAction SilentlyContinue
    }
    Start-Sleep -s 10
    if((Get-ChildItem "$envProgramFilesx86\Arquivos de Programas RFB\Programas SPED" -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
    {
    Remove-ADTFolder -Path "$envProgramFilesx86\Arquivos de Programas RFB\Programas SPED" -ErrorAction SilentlyContinue
    } 
    Start-Sleep -s 10
    if((Get-ChildItem "$envProgramFilesx86\Arquivos de Programas RFB" -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
    {
    Remove-ADTFolder -Path "$envProgramFilesx86\Arquivos de Programas RFB" -ErrorAction SilentlyContinue
    } 

    $serviceName = "EventLog"
    $service = Get-Service $serviceName -ErrorAction SilentlyContinue
    if ($service) {
     
        if ($service.Status -eq "Stopped") {
            Start-Service $serviceName -Force -ErrorAction SilentlyContinue
        }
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
    
    $ARPs = Get-ADTApplication -Name 'Sped Contábil *'
    if (Compare-Version $($adtSession.AppVersion) $ARPs.DisplayVersion "eq") {Write-ADTLogEntry -Message "Sped Contábil app found, Skipping Branding deletion"}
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
