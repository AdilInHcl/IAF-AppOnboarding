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
    AppArch = 'x86'
    AppLang = 'EN'
    AppRevision = '01'
    AppSuccessExitCodes = @(0)
    AppRebootExitCodes = @(1641, 3010)
    AppProcessesToClose = @('POWERPNT','WINWORD','EXCEL','OUTLOOK','Bloomberg Terminal','wintrv','bxladiag','bbconfig','bbcomm','mkroute','BBAddIn','serverconfig','apidown') # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM2114'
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


    #Previous Version Uninstallation

    ####Removeing 473 version package########
            if ((Test-Path "HKLM:\SOFTWARE\AMC\Packages\473_Bloomberg_Terminal_136.5.80_PKG_R1") -or (Test-Path "HKLM:\SOFTWARE\AMC\Packages\473_Bloomberg_Terminal_144.1.81_PKG_R1")) 
            {
                if (Test-Path "$envProgramData\{5F1D9941-DAA5-423E-8B8F-0C883CEAC8A0}\UninstallOT.exe") {
                Start-ADTProcess -FilePath "$envProgramData\{5F1D9941-DAA5-423E-8B8F-0C883CEAC8A0}\UninstallOT.exe" -ArgumentList '/s MODIFY=FALSE REMOVE=TRUE' -WindowStyle 'Hidden'
                }

                if (Test-Path -Path "$envProgramData\{D82FB535-3AF9-4AEF-877A-A310FD18F090}\sotrt.exe"){
                Start-ADTProcess -FilePath "$envProgramData\{D82FB535-3AF9-4AEF-877A-A310FD18F090}\sotrt.exe" -ArgumentList '/s MODIFY=FALSE REMOVE=TRUE' -WindowStyle 'Hidden'
                Start-Sleep -Seconds 60
                }
                                                                    
                if (Test-Path "$envProgramData\{15F9E507-074D-4047-8305-EE901322940C}\UninstallOT.exe") {
                    Start-ADTProcess -FilePath "$envProgramData\{15F9E507-074D-4047-8305-EE901322940C}\UninstallOT.exe" -ArgumentList "/s MODIFY=FALSE REMOVE=TRUE"
                }
                if (Test-Path -Path "$envProgramData\{F7D64D23-3754-4F52-A0EA-6808453DA7A5}\sotrt.exe"){
		            Start-ADTProcess -FilePath "$envProgramData\{F7D64D23-3754-4F52-A0EA-6808453DA7A5}\sotrt.exe" -ArgumentList "/s REMOVE=TRUE MODIFY=FALSE"
                }

                ##<Remove previous version files/folders>
                If (Test-Path -Path "$envProgramFiles\Bloomberg"){
                    Remove-ADTFolder -Path "$envProgramFiles\Bloomberg"
                }
                If (Test-Path -Path "$envProgramData\~0"){
                    Remove-ADTFolder -Path "$envProgramData\~0"
                }
                If (Test-Path -Path "$envProgramData\~1"){
                    Remove-ADTFolder -Path "$envProgramData\~1"
                }
                # Removing Previous version Public Desktop Icon
                if ((Test-Path "$envPublic\Desktop\Bloomberg.lnk") -eq "True") 
                { 
                    Remove-ADTFile -Path "$envPublic\Desktop\Bloomberg.lnk" 
                }

                Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Bloomberg Office Tools (64-bit)' 
                Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\473_Bloomberg_Terminal_136.5.80_PKG_R1'
                Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\473_Bloomberg_Terminal_144.1.81_PKG_R1' 

            }


            ##<Remove 1269_BloombergLP_Terminal_2.0_PKG_R1 and 2114_BloombergLP_Terminal_2.0_PKG_R1 if present>
              
            if((Test-Path "HKLM:\SOFTWARE\AllianzPackages\1269_BloombergLP_Terminal_2.0_PKG_R1") -or (Test-Path "HKLM:\SOFTWARE\AllianzPackages\1269_BloombergLP_Terminal_2.0_PKG_R2") -or (Test-Path "HKLM:\SOFTWARE\AllianzPackages\2114_BloombergLP_Terminal_2.0_PKG_R1"))
            {
                
            
            $value = Get-ItemProperty "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Bloomberg Terminal_is1"
            $uninst = $value.UninstallString
            $uninstall = $uninst.Trim('"')
           
            Write-ADTLogEntry -Message "Found uninstall string: $uninst. Proceeding with uninstallation of $($adtSession.AppName)."
           
            if(Test-Path "$uninstall")
            {
                Start-ADTProcess -FilePath "$uninstall" -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /LOG=`"$envProgramData\AZMDM\AppLogs\2114_BloombergLP_Terminal_2.0_PKG_R1_Uninstall.log`"" -WindowStyle 'Hidden' -IgnoreExitCode "1"
                start-sleep -Seconds 30
            
            }           
	          
                if(Get-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Bloomberg Terminal_is1")
                {
                    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Bloomberg Terminal_is1'  
	            }
                if(Get-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Bloomberg Terminal")
                {
                    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Bloomberg Terminal'  
	            }
                if(Get-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Bloomberg Office Tools (64-bit)")
                {
                    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Bloomberg Office Tools (64-bit)'  
	            }

             ##<Remove files/folders>
                if (Test-Path -Path "$envProgramFilesx86\blp" ){
                    Remove-ADTFolder -Path "$envProgramFilesx86\blp"
                }
                if (Test-Path -Path "$envProgramData\~0" ){
                    Remove-ADTFolder -Path "$envProgramData\~0" 
                }
                if (Test-Path -Path "$envProgramData\{C6D102B3-67C5-4B0C-9F79-A034E3F9E69B}" ){
                    Remove-ADTFolder -Path "$envProgramData\{C6D102B3-67C5-4B0C-9F79-A034E3F9E69B}"
                }

                if (Test-Path -Path "$envProgramData\BLP" ){
                    Remove-ADTFolder -Path "$envProgramData\BLP"
                }
                if (Test-Path -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Bloomberg" ){
                    Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\Bloomberg"
                }
            
    
       

        ##<Removing Certificates>
        Get-ChildItem Cert:\LocalMachine\TrustedPublisher | Where-Object { $_.SerialNumber -match '0fe093017a3b93e96f40f849b061db0e' } | Remove-Item -ErrorAction SilentlyContinue
        Get-ChildItem Cert:\LocalMachine\TrustedPublisher | Where-Object { $_.SerialNumber -match '0e70be1d79ebf13c06541a3e73a1b774' } | Remove-Item -ErrorAction SilentlyContinue
        Get-ChildItem Cert:\LocalMachine\TrustedPublisher | Where-Object { $_.SerialNumber -match '036d45519b07c1988d3c83e8d30d1579' } | Remove-Item -ErrorAction SilentlyContinue

        }

    if(((Get-ADTApplication -Name "Bloomberg Terminal").DisplayVersion -lt $adtSession.AppVersion) -and ($null -ne (Get-ADTApplication -Name "Bloomberg Terminal").DisplayVersion))
    {
        Uninstall-ADTApplication -Name "Bloomberg Terminal" -ApplicationType 'EXE' -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES"
    }
    else 
    {
        Write-ADTLogEntry "No previous version removal required."
    }


    #Removing Branding of the Previous Versions

    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1269_BloombergLP_Terminal_2.0_PKG_R1"
                               
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1269_BloombergLP_Terminal_2.0_PKG_R2"
                               
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\2114_BloombergLP_Terminal_2.0_PKG_R1"

    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3703_BloombergLP_Terminal_2.0_PKG_R1"


    Start-Sleep -Seconds 30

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

    if ((Get-ADTApplication -Name "Bloomberg Terminal").DisplayVersion -ge $adtSession.AppVersion) 
    {
        Write-ADTLogEntry -message "Higher version or current version of the application is installed in the device. Skipping the installation."
    }
    else
    {
        Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/VERYSILENT /DIR=`"$envProgramFilesx86`" " -WindowStyle 'Hidden'
    }

    Start-Sleep -Seconds 60


    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>
        
    if ((Get-ADTApplication -Name "Bloomberg Terminal").DisplayVersion -eq $adtSession.AppVersion) 
    {
    ##All user's configuration will be handled only with this if condition
    If($Platform -eq "RAPPS"){
    }
    else
    {
    } 

          
        $ARPs = Get-ADTApplication -Name "Bloomberg Terminal"
    foreach ($ARP in $ARPs)
    {
    if ([version]$($adtSession.AppVersion) -ge [version]$ARP.DisplayVersion) {
    ForEach ($ARP in $ARPs){If ($($ARP.PSPath)) {
        Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
        Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
        Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRepair" -Value "0" -Type DWord

        #For Powerpoint Addin
        #Set-AdtRegistrykey -key "HKEY_CURRENT_USER\Software\Microsoft\Office\16.0\PowerPoint\AddIns\BloombergUIPPT" -Name "AutoLoad" -Value "0" -Type Dword

        Invoke-ADTAllUsersRegistryAction { 
        Set-ADTRegistryKey -SID $_.SID -LiteralPath 'HKEY_CURRENT_USER\Software\Microsoft\Office\16.0\PowerPoint\AddIns\BloombergUIPPT' -Name 'AutoLoad' -Value 0 -Type DWord
        }
 
        if(Test-path "$envPublic\Desktop\Bloomberg.lnk")
        {
            Remove-ADTFile -Path "$envPublic\Desktop\Bloomberg.lnk"
        }

        if(Test-Path -Path "$envCommonStartMenuPrograms\Bloomberg\Excel Tools Help.lnk")
        {
         Remove-ADTFile -Path "$envCommonStartMenuPrograms\Bloomberg\Excel Tools Help.lnk" -Recurse 
        }

        if(Test-Path -Path "$envCommonStartMenuPrograms\Bloomberg\Uninstall Bloomberg.lnk")
        {
         Remove-ADTFile -Path "$envCommonStartMenuPrograms\Bloomberg\Uninstall Bloomberg.lnk" -Recurse 
        }

        $folderPath = "$envProgramFilesx86\blp"
        $folderPath1 = "$envProgramData\BLP"
        $sidString = "S-1-5-32-545"  
        $rights = [System.Security.AccessControl.FileSystemRights]::FullControl
        $inheritance = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit, [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
        $propagation = [System.Security.AccessControl.PropagationFlags]::None
        $accessType = [System.Security.AccessControl.AccessControlType]::Allow
        $sid = New-Object System.Security.Principal.SecurityIdentifier($sidString)
        $accessRule = New-Object System.Security.AccessControl.FileSystemAccessRule($sid, $rights, $inheritance, $propagation, $accessType)
        $acl = Get-Acl -Path $folderPath
        $acl.AddAccessRule($accessRule)
        Set-Acl -Path $folderPath -AclObject $acl
        Write-ADTLogEntry "Permissions granted to SID $sidString on $folderPath"

        Set-Acl -Path $folderPath1 -AclObject $acl
        Write-ADTLogEntry "Permissions granted to SID $sidString on $folderPath1"

        $regPath = "HKLM:\SOFTWARE\WOW6432Node\Bloomberg L.P."
        $sidString = "S-1-5-32-545" 
        $sid = New-Object System.Security.Principal.SecurityIdentifier($sidString)
        $rule = New-Object System.Security.AccessControl.RegistryAccessRule(
            $sid,
            "FullControl",
            "ContainerInherit,ObjectInherit",
            "None",
            "Allow"
        )
        $acl = Get-Acl -Path $regPath
        $acl.AddAccessRule($rule)
        Set-Acl -Path $regPath -AclObject $acl
        Write-ADTLogEntry "FullControl granted to SID $sidString on $regPath"
 
    }
    }
    }
    }

        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }
    else
    {
        Write-ADTLogEntry -Message "Bloomberg app not found, skipping Branding creation"
    }
    


    ## Display a message at the end of the install.
    ## Show-ADTInstallationPrompt -Message "The installation of Application is completed. Kindly save all your work and reboot your machine for complete installation." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30
    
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

    if(Get-ADTApplication -Name "Bloomberg Terminal")
    {
        Uninstall-ADTApplication -Name "Bloomberg Terminal" -ApplicationType 'EXE' -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES" -IgnoreExitCode "1"
    }

    Start-Sleep -Seconds 60

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

      ##<Remove files/folders>
    if (Test-Path -Path "$envProgramFilesx86\blp" ){
       Remove-ADTFolder -Path "$envProgramFilesx86\blp" -ErrorAction SilentlyContinue
    }


    if(!(Get-ADTApplication -Name "Bloomberg Terminal"))
    {

        Branding-Key -Action "Delete"                                                                  
    }
        
    ## Display a message at the end of the uninstall.
    ##Show-ADTInstallationPrompt -Message "The uninstallation of $($adtSession.AppName) is completed. Kindly save all your work and reboot your machine for complete removal." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30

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