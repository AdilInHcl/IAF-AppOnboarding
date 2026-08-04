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
    AppProcessesToClose = @("EXCEL", "POWERPNT")  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM1690'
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

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File

    $InstalledVer = (Get-ADTApplication -Name "think-cell").DisplayVersion
    if([version]$InstalledVer -lt $adtSession.AppVersion)
    {
        Write-ADTLogEntry -Message "A lower version of Think-Cell [$InstalledVer] is available on the device. Hence, upgrading it to the latest version [$($adtSession.AppVersion)]."

        Uninstall-ADTApplication -Name 'think-cell' -FilterScript {$_.Publisher -eq 'think-cell Operations GmbH'}
        Start-Sleep -Seconds 10
    }

    #Cleanup
    If(!(Get-ADTApplication -Name "think-cell"))
    {

        Start-ADTProcess -FilePath "icacls.exe" -ArgumentList "`"$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\*.*`" /grant *S-1-5-18:(F) /T /C" -ErrorAction SilentlyContinue

        Start-Sleep -s 5

        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\.tcidx" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Dashboards, Statistics" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Diagrams" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Infographics" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Maps" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Matrices, SWOT Analyses" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Mental Models, Frameworks, Concepts" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Processes, Flow Charts, Phases" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Quotes" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Tables" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Team Introductions, Contacts, Profiles" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Text Boxes" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Think-cell Charts" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Timelines, Milestones, Project Planning" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Useful Shapes, Devices, Icons" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates" -ErrorAction SilentlyContinue

        Start-Process -FilePath "certutil.exe" -Wait -ArgumentList "-delstore TrustedPublisher ""think-cell Operations GmbH""" -ErrorAction SilentlyContinue
        
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell\stockimages" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell\ribbonxl" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell\ribbonpp" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell" -Name "DisableLibraryAdminMode" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell" -Name "library" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\SOFTWARE\think-cell\features" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\SOFTWARE\think-cell" -Name "licensekey" -Recurse -ErrorAction SilentlyContinue

        if((Get-ChildItem "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\SOFTWARE\think-cell" -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
        {
            Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\SOFTWARE\think-cell" -Recurse
        }

        if((Get-ChildItem "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell" -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
        {
            Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell" -Recurse
        }

        if((Get-ChildItem "$envProgramFilesx86\think-cell" -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramFilesx86\think-cell"
        }
    }

    #Removing previous version branding keys
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\Software\AMC\Packages\0053_Think_Cell_11.0.30.828_EN_R01' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\Software\AMC\Packages\0101_Think_Cell_11.0.32.588_EN_R01' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\Software\AMC\Packages\0207_Think-Cell_11.0.32.940_R01' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\Software\AMC\Packages\0234_Thinkcell_11.0.32.982_EN_R01' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\0262_Thinkcell_11.0.33.20_EN_R01' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\372_Thinkcell_11.0.33.122_PKG_R1' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\372_Thinkcell_11.0.33.122_PKG_R2' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\465_Thinkcell_12.0.35.278_PKG_R1' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\647_Thinkcell_12.0.35.344_PKG_R1' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1690_thinkcell_ThinkCell_13.0.35.722_PKG_R1' -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1690_thinkcell_ThinkCell_13.0.35.722_PKG_R2' -ErrorAction SilentlyContinue
    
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

    $Version = (Get-ADTApplication -Name "think-cell").DisplayVersion
    if(!([version]$Version -ge $adtSession.AppVersion))
    {
        $Licensekey = Get-Content -Path "$($adtSession.DirFiles)\Licence.txt"

        Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "LICENSEKEY=""$Licensekey"" /qn /NoRestart"
    }
    else{
        Write-ADTLogEntry -Message "A higher or equivalent version of Think-Cell [$Version] is already available on the device. Hence, skipping the installation."
    }

    ##*===========================
    ##*Importing certificate
    ##*===========================
    
    Start-ADTProcess -FilePath "certutil.exe" -ArgumentList "-addstore TrustedPublisher `"$($adtSession.DirFiles)\thinkcell.cer`""

    ##*======================
    ##*Changing ARP buttons.
    ##*======================
    
    if(Get-ADTApplication -Name "think-cell")
    {
        #Hiding Remove\Change button in AddRemovePrograms
        $ARPs = Get-ADTApplication -Name "think-cell"
        ForEach ($ARP in $ARPs) {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
        }
    }

    ##*===========================
    ##*Importing registries
    ##*===========================

    Start-ADTProcess -FilePath "$envWinDir\regedit.exe" -ArgumentList "/s `"$($adtSession.DirFiles)\registries\features.reg`""
    Start-ADTProcess -FilePath "$envWinDir\regedit.exe" -ArgumentList "/s `"$($adtSession.DirFiles)\registries\ribbonpp.reg`""
    Start-ADTProcess -FilePath "$envWinDir\regedit.exe" -ArgumentList "/s `"$($adtSession.DirFiles)\registries\ribbonxl.reg`""
    Start-ADTProcess -FilePath "$envWinDir\regedit.exe" -ArgumentList "/s `"$($adtSession.DirFiles)\registries\stockimages.reg`""
    Start-ADTProcess -FilePath "$envWinDir\regedit.exe" -ArgumentList "/s `"$($adtSession.DirFiles)\registries\think-cell.reg`""

    ##*===========================
    ##*Extracting Templates
    ##*===========================
    
    Expand-Archive -Path "$($adtSession.DirFiles)\think-cell Allianz templates.zip" -DestinationPath "$envProgramFilesX86\think-cell\think-cell Allianz templates" -Force

    ##*===========================
    ##*Providing permissions to the extracted folder
    ##*===========================
    $folderPath = "$envProgramFilesX86\think-cell\think-cell Allianz templates"
    $sidString = "S-1-5-32-545"  # Replace with actual SID
    $sidString1 = "S-1-5-11"  # Replace with actual SID
    $sidString2 = "S-1-15-2-1"  # Replace with actual SID
    $rights = [System.Security.AccessControl.FileSystemRights]::FullControl
    $inheritance = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit, [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
    $propagation = [System.Security.AccessControl.PropagationFlags]::None
    $accessType = [System.Security.AccessControl.AccessControlType]::Allow
     
    # Create SID object
    $sid = New-Object System.Security.Principal.SecurityIdentifier($sidString)
    $sid1 = New-Object System.Security.Principal.SecurityIdentifier($sidString1)
    $sid2 = New-Object System.Security.Principal.SecurityIdentifier($sidString2)
     
    # Create FileSystemAccessRule using SID
    $accessRule = New-Object System.Security.AccessControl.FileSystemAccessRule($sid, $rights, $inheritance, $propagation, $accessType)
    $accessRule1 = New-Object System.Security.AccessControl.FileSystemAccessRule($sid1, $rights, $inheritance, $propagation, $accessType)
    $accessRule2 = New-Object System.Security.AccessControl.FileSystemAccessRule($sid2, $rights, $inheritance, $propagation, $accessType)

    # Get current ACL
    $acl = Get-Acl -Path $folderPath
     
    # Add new rule
    $acl.AddAccessRule($accessRule)
     
    # Apply updated ACL
    Set-Acl -Path $folderPath -AclObject $acl
    Write-ADTLogEntry "Permissions granted to SID $sidString on $folderPath"

    # Add new rule
    $acl.AddAccessRule($accessRule1)

    # Apply updated ACL
    Set-Acl -Path $folderPath -AclObject $acl
    Write-ADTLogEntry "Permissions granted to SID $sidString1 on $folderPath"

    # Add new rule
    $acl.AddAccessRule($accessRule2)

    # Apply updated ACL
    Set-Acl -Path $folderPath -AclObject $acl

   #Set-Acl -Path $folderPath -AclObject $ACLRule2  
    Write-ADTLogEntry "Permissions granted to SID $sidString2 on $folderPath"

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

    $ARPs = Get-ADTApplication -Name "think-cell"
    if ([version]$($adtSession.AppVersion) -eq [version]$ARPs.DisplayVersion) 
    {
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
        
        Show-ADTInstallationPrompt -Message "Think-Cell application is installed in your machine. Kindly save all your work and reboot your machine for complete installation." -ButtonRightText 'OK' -Icon Information -NoWait -TimeOut 30
    }
    else{
        Write-ADTLogEntry -Message "Think-Cell app not found, Skipping Branding creation"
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
    if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        Show-ADTInstallationWelcome -CloseProcesses $adtSession.AppProcessesToClose -AllowDefer -DeferTimes $DeferCount -ForceCountdown $DeferTime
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
    
    Uninstall-ADTApplication -Name 'think-cell' -FilterScript {$_.Publisher -eq 'think-cell Operations GmbH'}
    
    Start-Sleep -Seconds 10

    #Cleanup
    If(!(Get-ADTApplication -Name "think-cell"))
    {
        Start-ADTProcess -FilePath "icacls.exe" -ArgumentList "`"$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\*.*`" /grant *S-1-5-18:(F) /T /C" -ErrorAction SilentlyContinue

        Start-Sleep -s 5

        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\.tcidx" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Dashboards, Statistics" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Diagrams" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Infographics" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Maps" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Matrices, SWOT Analyses" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Mental Models, Frameworks, Concepts" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Processes, Flow Charts, Phases" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Quotes" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Tables" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Team Introductions, Contacts, Profiles" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Text Boxes" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Think-cell Charts" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Timelines, Milestones, Project Planning" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates\Useful Shapes, Devices, Icons" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates\think-cell Allianz templates" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFilesx86\think-cell\think-cell Allianz templates" -ErrorAction SilentlyContinue

        Start-Process -FilePath "certutil.exe" -Wait -ArgumentList "-delstore TrustedPublisher ""think-cell Operations GmbH""" -ErrorAction SilentlyContinue
        
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell\stockimages" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell\ribbonxl" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell\ribbonpp" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell" -Name "DisableLibraryAdminMode" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell" -Name "library" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\SOFTWARE\think-cell\features" -Recurse -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\SOFTWARE\think-cell" -Name "licensekey" -Recurse -ErrorAction SilentlyContinue

        if((Get-ChildItem "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\SOFTWARE\think-cell" -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
        {
            Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\SOFTWARE\think-cell" -Recurse
        }

        if((Get-ChildItem "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell" -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
        {
            Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\think-cell" -Recurse
        }

        if((Get-ChildItem "$envProgramFilesx86\think-cell" -ErrorAction SilentlyContinue | Select-Object -First 1 | Measure-Object).Count -eq 0)
        {
            Remove-ADTFolder -Path "$envProgramFilesx86\think-cell"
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
    
    if(Get-ADTApplication -Name "think-cell") 
    {   
        Write-ADTLogEntry -Message "Think-Cell app found, Skipping Branding deletion"
    }
    else{
        Branding-Key -Action "Delete"
    
        Show-ADTInstallationPrompt -Message "Think-Cell application is uninstalled from your machine. Kindly save all your work and reboot your machine for complete installation." -ButtonRightText 'OK' -Icon Information -NoWait -TimeOut 30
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