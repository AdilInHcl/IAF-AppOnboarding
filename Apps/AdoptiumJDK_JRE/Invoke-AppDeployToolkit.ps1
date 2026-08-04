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
    AppArch = 'x64'
    AppLang = 'EN'
    AppRevision = '01'
    AppSuccessExitCodes = @(0)
    AppRebootExitCodes = @(1641, 3010)
    AppProcessesToClose = @('itweb-settings','java','javaw','javaws','itw','keytool','klist','ktab','pack200','unpack200','jabswitch','acslaunch_win-64')  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM1954'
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
    
    Get-ChildItem -Path "$PSScriptRoot\Files" -Recurse -ErrorAction SilentlyContinue | Unblock-File
    
    Copy-Item -Path "$PSScriptRoot\Files\strings.psd1" -Destination "$PSScriptRoot\Strings\" -Force -ErrorAction SilentlyContinue
    Copy-Item -Path "$PSScriptRoot\Files\config.psd1" -Destination "$PSScriptRoot\Config\" -Force -ErrorAction SilentlyContinue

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
	
    ##=========================
	## Stop background process
	##=========================
    
    $pattern = "itweb-settings.exe"
    Get-WmiObject Win32_Process | Where-Object {
            $_.CommandLine -like "*$pattern*"
        } | ForEach-Object {
            $_.Terminate() | Out-Null
            Write-Host "Terminated PID $($_.ProcessId): $($_.CommandLine)"
        }   

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File

    ##===============================
	## Uninstalling Previous Version
	##===============================

    if(Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x64)") 
    {
        Uninstall-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x64)" -FilterScript { $_.Publisher -match 'Eclipse Adoptium' }
        Start-Sleep -s 10
    }

    if(Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x86)") 
    {
        Uninstall-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x86)" -FilterScript { $_.Publisher -match 'Eclipse Adoptium' }
        Start-Sleep -s 10
    }
        
    if(Get-ADTApplication -Name "IcedTea-Web 1.8.8")
    {
        Start-ADTMsiProcess -Action 'Uninstall' -ProductCode "{07A0AAE5-9F0A-4306-91C0-DB20789710B9}"
        Start-Sleep -s 10
    }

    $jars1 = ('access-bridge-64.jar','cldrdata.jar','dnsns.jar','jaccess.jar','localedata.jar','nashorn.jar','sunec.jar','sunjce_provider.jar','sunmscapi.jar','sunpkcs11.jar','zipfs.jar')
    # Check if all files exist and remove
    foreach ($jar1 in $jars1) {
        if (-not (Test-Path "$envProgramFiles\Java\JRE8\lib\ext\$jar1")) {
            Write-ADTLogEntry -Message "File not found: $jar1"
        }
        else {
            Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\ext\$jar1" -ErrorAction SilentlyContinue
            Write-ADTLogEntry -Message "Deleted: $jar1"
        }
    } 

    $jars2 = @('charsets.jar','jce.jar','jfr.jar','jsse.jar','management-agent.jar','resources.jar','rt.jar')
    # Check if all files exist and remove
    foreach ($jar2 in $jars2) {
        if (-not (Test-Path "$envProgramFiles\Java\JRE8\lib\$jar2")) {
            Write-ADTLogEntry -Message "File not found: $jar2"
        }
        else {
            Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\$jar2" -ErrorAction SilentlyContinue
            Write-ADTLogEntry -Message "Deleted: $jar2"
        }
    }

    ## Removing Uninstall Hive if present after uninstallation
    $ARPx86 = Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x86)"
    $Hivex86 = ($ARPx86).PSPath
    if($ARPx86)
    {
        Write-ADTLogEntry -Message "Uninstall Hive is present for Adoptium JDK_JRE (x86) after uninstallation, removing it."
        Remove-Item -Path "$Hivex86" -Recurse -ErrorAction SilentlyContinue
    }

    $ARPx64 = Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x64)"
    $Hivex64 = ($ARPx64).PSPath
    if($ARPx64)
    {
        Write-ADTLogEntry -Message "Uninstall Hive is present for Adoptium JDK_JRE (x64) after uninstallation, removing it."
        Remove-Item -Path "$Hivex64" -Recurse -ErrorAction SilentlyContinue
    }

    $ARPITW = Get-ADTApplication -Name "IcedTea-Web 1.8.8"
    $HiveITW = ($ARPITW).PSPath
    if($ARPITW)
    {
        Write-ADTLogEntry -Message "Uninstall Hive is present for IcedTea-Web after uninstallation, removing it."
        Remove-Item -Path "$HiveITW" -Recurse -ErrorAction SilentlyContinue
    }

    if (!(Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x64)") -and
        !(Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x86)") -and
        !(Get-ADTApplication -Name "IcedTea-Web 1.8.8")
    )
    {
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" -Name "ICEDTEA_WEB_PLUGIN_SPLASH" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" -Name "ICEDTEA_WEB_SPLASH" -ErrorAction SilentlyContinue

        ## Removing JAVA_HOME variable if it is tagetting to 32-Bit Java:
        $valS = Get-ADTEnvironmentVariable -Variable JAVA_HOME -Target Machine
        if($valS -match "(x86)")
        { 
            Write-ADTLogEntry -Message "JAVA_HOME System variable is for 32-bit. Removing it."
            Remove-ADTEnvironmentVariable -Variable JAVA_HOME -Target Machine
        }
        else {
            Write-ADTLogEntry -Message "JAVA_HOME System variable is for 64-bit. No action required."
        }

        $valU = Get-ADTEnvironmentVariable -Variable JAVA_HOME -Target User
        if($valU -match "(x86)")
        { 
            Write-ADTLogEntry -Message "JAVA_HOME User variable is for 32-bit. Removing it."
            Remove-ADTEnvironmentVariable -Variable JAVA_HOME -Target User
        }
        else {
            Write-ADTLogEntry -Message "JAVA_HOME User variable is for 64-bit. No action required."
        }

        ## Removing JAVA 32-Bit value from PATH variable:
        $path = [System.Environment]::GetEnvironmentVariable('PATH','Machine')
        $path = ($path.Split(';') | Where-Object { $_ -ne ${Env:Systemdrive} + "\Program Files (x86)\Java\JRE8\bin" }) -join ';'
        [System.Environment]::SetEnvironmentVariable('PATH',$path,'Machine')

        ## Removing JAVA 32-Bit entry from registry:
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\JavaSoft\Java Runtime Environment" -Recurse -ErrorAction SilentlyContinue

        ## Removing files/folders:
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\deployment.properties" -ErrorAction SilentlyContinue  
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\deployment.config" -ErrorAction SilentlyContinue 
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\security\trusted.certs" -ErrorAction SilentlyContinue
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\security\java.policy" -ErrorAction SilentlyContinue 
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\security\cacerts" -ErrorAction SilentlyContinue
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\icedtea-web.1.8.8.ico" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\AdoptOpenJDK" -ErrorAction SilentlyContinue

        Start-Sleep -s 10

        If(Test-Path "$envProgramFiles\Java\JRE8") 
        {
            Remove-ADTFolder -Path "$envProgramFiles\Java\JRE8" 
        }

        ##Check empty folder
        If((Get-ChildItem -Path "$envProgramFiles\Java" -Force -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0) 
        {
            Remove-ADTFolder -Path "$envProgramFiles\Java" -ErrorAction SilentlyContinue
        }

        Remove-ADTFolder -Path "$envProgramFilesx86\Java" -ErrorAction SilentlyContinue

        Start-Sleep -Seconds 10
    }

    ##==================================
	## Removing Old Branding Registries
	##==================================

    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\301_Adoptium_JRE_8.0.372.7_x64_EN_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\301_Adoptium_JRE_8.0.372.7_x86_EN_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\301_IcedTeaWeb_Webstart_1.8.8_EN_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\353_Adoptium_JRE_8.0.382.5_x64_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\353_Adoptium_JRE_8.0.382.5_x86_PKG_R1"	-ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\353_IcedTeaWeb_Webstart_1.8.8_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\402_Adoptium_JRE_8.0.392.8_x64_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\402_Adoptium_JRE_8.0.392.8_x86_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\402_IcedTeaWeb_Webstart_1.8.8_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\460_EclipseTemurin_AdoptiumOpenJDK_JRE_8.0.402.6_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\563_EclipseTemurin_AdoptOpenJDKJRE_8.0.412.8_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\723_EclipseTemurin_AdoptOpenJDKJRE_8.0.422.5_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\723_EclipseTemurin_AdoptOpenJDKJRE_8.0.422.5_PKG_R1_Fix" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AMC\Packages\880_EclipseTemurin_AdoptOpenJDKJRE_8.0.432.6_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1054_EclipseTemur_AdoptiumOpenJRE_8.0.442.6_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1343_EclipseAdoptium_TermurinJRE_8.0.452.9_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\1954_EclipseAdoptium_TermurinJRE_8.0.462.8_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3036_EclipseAdoptium_TermurinJRE_8.0.472.8_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3382_EclipseAdoptium_TermurinJRE_8.0.472.8_PKG_R1" -ErrorAction SilentlyContinue
    Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3867_EclipseAdoptium_TermurinJRE_8.0.482.8_PKG_R1" -ErrorAction SilentlyContinue
	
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

    #Main Installation
    #$AppSetupFileName = Get-ChildItem -Path $($adtSession.DirFiles) -File -Recurse | Where-Object { $PSItem.Extension -like ".msix"} | Sort-Object -Property "LastModified" -Descending | Select-Object -First 1
    
	Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "/qn INSTALLLEVEL=3 ALLUSERS=1 ISCHECKFORUPDATES=0 ROOTDRIVE=C:\ ARPNOREMOVE=1 ARPNOMODIFY=1 REBOOT=ReallySuppress INSTALLDIR=`"$envProgramFiles\Java\JRE8\`""
    Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\IcedTeaWeb\icedtea-web-1.8.8.msi" -ArgumentList "/qn ALLUSERS=1 ISCHECKFORUPDATES=0 ROOTDRIVE=C:\ ARPNOREMOVE=1 ARPNOMODIFY=1 REBOOT=ReallySuppress INSTALLDIR=`"$envProgramFiles\Java\JRE8\`"" -LogFileName "IcedTeaOpen_IcedTeaWeb_1.8.8_PKG"
	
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
        # Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."
    }

    if((Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x64)").DisplayVersion -eq $adtSession.AppVersion)
    {
        Start-ADTProcess -FilePath "$envSystemRoot\regedit.exe" -ArgumentList "/s `"$($adtSession.DirFiles)\Post_configuration\Add_env_variable.reg`"" -WindowStyle 'Hidden'

        Copy-ADTFile -Path "$($adtSession.DirFiles)\Post_configuration\cacerts" -Destination "$envProgramFiles\Java\JRE8\lib\security\" -ErrorAction SilentlyContinue

        Copy-ADTFile -Path "$($adtSession.DirFiles)\Post_configuration\java.policy" -Destination "$envProgramFiles\Java\JRE8\lib\security\" -ErrorAction SilentlyContinue

        Copy-ADTFile -Path "$($adtSession.DirFiles)\Post_configuration\trusted.certs" -Destination "$envProgramFiles\Java\JRE8\lib\security\" -ErrorAction SilentlyContinue

        Copy-ADTFile -Path "$($adtSession.DirFiles)\Post_configuration\deployment.config" -Destination "$envProgramFiles\Java\JRE8\lib\" -ErrorAction SilentlyContinue

        Copy-ADTFile -Path "$($adtSession.DirFiles)\Post_configuration\deployment.properties" -Destination "$envProgramFiles\Java\JRE8\lib\" -ErrorAction SilentlyContinue

        if(!(Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\AdoptOpenJDK"))
        {
            New-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\AdoptOpenJDK" -ErrorAction SilentlyContinue
        }
        
        Copy-ADTFile -Path "$($adtSession.DirFiles)\IcedTeaWeb\icedtea-web.1.8.8.ico" -Destination "$envProgramFiles\Java\JRE8" -ErrorAction SilentlyContinue

        Copy-ADTFile -Path "$($adtSession.DirFiles)\Java Control Panel.lnk" -Destination "$envProgramData\Microsoft\Windows\Start Menu\Programs\AdoptOpenJDK" -ErrorAction SilentlyContinue
    }

    ##=====================
    ## Create Branding Key
    ##=====================
    
    $JREPath = "$envProgramFiles\Java\JRE8"
    $RequiredFiles = @('access-bridge-64.jar','cldrdata.jar','dnsns.jar','jaccess.jar','localedata.jar','nashorn.jar','sunec.jar','sunjce_provider.jar','sunmscapi.jar','sunpkcs11.jar','zipfs.jar','charsets.jar','jce.jar','jfr.jar','jsse.jar','management-agent.jar','resources.jar','rt.jar')

    $AllFilesExist = $true

    foreach ($file in $RequiredFiles) {
        $Found = Get-ChildItem -Path $JREPath -Recurse -File -Filter $file -ErrorAction SilentlyContinue

        if (-not $Found) {
            Write-ADTLogEntry -Message "Missing: $file"
            $AllFilesExist = $false
        }
        else{
            Write-ADTLogEntry -Message "File found: $file"   
        }
    }

    if ($AllFilesExist) {
        
        if((Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x64)").DisplayVersion -eq $adtSession.AppVersion)
        {
            Write-ADTLogEntry -Message "All 18 files and application found. Create branding key."

            # Branding key creation
            Branding-Key -Action "Create"
            If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }

            ## Display a message at the end of the install.
            Show-ADTInstallationPrompt -Message "Eclipse Temurin JRE with Hotspot $($adtSession.AppVersion) application is installed in your machine. Kindly save all your work and reboot your machine for complete installation." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30
        }
    }
    else {
        Write-ADTLogEntry -Message "One or more files are missing. Branding key will NOT be created."
        Exit 1
    }

}
    
    # Copy-Item -Path "$PSScriptRoot\Files\strings.psd1" -Destination "$PSScriptRoot\Strings\" -Force -ErrorAction SilentlyContinue
    # Copy-Item -Path "$PSScriptRoot\Files\config.psd1" -Destination "$PSScriptRoot\Config\" -Force -ErrorAction SilentlyContinue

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

    ##=========================
	## Stop background process
	##=========================
    
    $pattern = "itweb-settings.exe"
    Get-WmiObject Win32_Process | Where-Object {
            $_.CommandLine -like "*$pattern*"
        } | ForEach-Object {
            $_.Terminate() | Out-Null
            Write-Host "Terminated PID $($_.ProcessId): $($_.CommandLine)"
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

    Uninstall-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x64)" -FilterScript { $_.Publisher -match 'Eclipse Adoptium' }
    Start-ADTMsiProcess -Action 'Uninstall' -ProductCode "{07A0AAE5-9F0A-4306-91C0-DB20789710B9}" -LogFileName "IcedTeaOpen_IcedTeaWeb_1.8.8_PKG"

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    $jars1 = ('access-bridge-64.jar','cldrdata.jar','dnsns.jar','jaccess.jar','localedata.jar','nashorn.jar','sunec.jar','sunjce_provider.jar','sunmscapi.jar','sunpkcs11.jar','zipfs.jar')
    # Check if all files exist and remove
    foreach ($jar1 in $jars1) {
        
        if (-not (Test-Path "$envProgramFiles\Java\JRE8\lib\$jar1")) {
            Write-ADTLogEntry -Message "File not found: $jar1"
        }
        else {
            Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\$jar1" -ErrorAction SilentlyContinue
            Write-ADTLogEntry -Message "Deleted: $jar1"
        }
    } 

    $jars2 = @('charsets.jar','jce.jar','jfr.jar','jsse.jar','management-agent.jar','resources.jar','rt.jar')
    # Check if all files exist and remove
    foreach ($jar2 in $jars2) {
        if (-not (Test-Path "$envProgramFiles\Java\JRE8\lib\$jar2")) {
            Write-ADTLogEntry -Message "File not found: $jar2"
        }
        else {
            Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\$jar2" -ErrorAction SilentlyContinue
            Write-ADTLogEntry -Message "Deleted: $jar2"
        }
    }


    if (!(Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x64)") -and
        !(Get-ADTApplication -Name "IcedTea-Web 1.8.8")
    )
    {
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" -Name "ICEDTEA_WEB_PLUGIN_SPLASH" -ErrorAction SilentlyContinue
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" -Name "ICEDTEA_WEB_SPLASH" -ErrorAction SilentlyContinue
        
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\deployment.properties" -ErrorAction SilentlyContinue  
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\deployment.config" -ErrorAction SilentlyContinue 
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\security\trusted.certs" -ErrorAction SilentlyContinue
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\security\java.policy" -ErrorAction SilentlyContinue 
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\lib\security\cacerts" -ErrorAction SilentlyContinue
        Remove-ADTFile -Path "$envProgramFiles\Java\JRE8\icedtea-web.1.8.8.ico" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\AdoptOpenJDK" -ErrorAction SilentlyContinue

        If(Test-Path "$envProgramFiles\Java\JRE8") 
        {
            Remove-ADTFolder -Path "$envProgramFiles\Java\JRE8" 
        }

        ##Check empty folder
        If((Get-ChildItem -Path "$envProgramFiles\Java" -Force -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0) 
        {
            Remove-ADTFolder -Path "$envProgramFiles\Java" -ErrorAction SilentlyContinue
        }
    }

    ##=====================
    ## Remove Branding Key
    ##=====================
    
    if(!((Get-ADTApplication -Name "Eclipse Temurin JRE with Hotspot*(x64)").DisplayVersion -eq $adtSession.AppVersion))
    {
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