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
    [ValidateRange(0,5)]
    [Int]$DeferCount = 1,

    [Parameter(Mandatory = $false)]
    [ValidateSet('RAPPS')]
    [System.String]$Platform,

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
    AppProcessesToClose = @(@{ Name = 'db2'; Description = 'IBM Data Server Client DB2' },@{ Name = 'db2bp'; Description = 'IBM Data Server Client DB2' },@{ Name = 'db2swtchg'; Description = 'IBM Data Server Client DB2' })  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM3705'
    Platform = 'AMC and AVC'

    # Install Titles (Only set here to override defaults set by the toolkit).
    InstallName = ""
    InstallTitle = " "

    # Script variables.
    DeployAppScriptFriendlyName = $MyInvocation.MyCommand.Name
    DeployAppScriptParameters = $PSBoundParameters
    DeployAppScriptVersion = '4.1.5'
    DeployAppScriptDate = '2025-02-11'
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

     function Uninstall-MSIApplication {
    param(
        [string]$AppName
    )

    $App = Get-ItemProperty `
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*" ,
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*" |
        Where-Object { $_.DisplayName -like "*$AppName*" } |
        Select-Object -First 1
 
    if ($App.WindowsInstaller -eq 1) {
        Start-ADTProcess -FilePath "msiexec.exe" `
            -ArgumentList "/x $($App.PSChildName) /QN /norestart" `
            
    }
}

    Show-ADTInstallationWelcome -CloseProcesses 'db2mgmtsvc' -Silent

    Start-Sleep -Seconds 5

    Show-ADTInstallationWelcome -CloseProcesses 'db2mgmtsvc' -Silent

    Start-Sleep -Seconds 5

    #Previous version uninstallation
        
         
   # Define the path to the cmd.exe file:
    $cmdFilePath = "$envProgramFiles\IBM\SQLLIB"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='cmd.exe'"
    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $commandLine = $_.CommandLine
            $_.Terminate()
            Write-ADTLogEntry -Messag "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "CMD process not found."
    }

    # Define the path to the cmd.exe file:
    $cmdFilePath = "db2setcp.bat"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='cmd.exe'"
    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $commandLine = $_.CommandLine
            $_.Terminate()
            Write-ADTLogEntry -Messag "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "CMD process not found."
    }

    # Define the path to the cmd.exe file:
    $cmdFilePath = "$envProgramFiles\IBM\SQLLIB"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='java.exe'"
    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $commandLine = $_.CommandLine
            $_.Terminate()
            Write-ADTLogEntry -Messag "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "CMD process not found."
    }

    # Define the path to the cmd.exe file:
    $cmdFilePath = "IBM\SQLLIB"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='javaw.exe'"
    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $commandLine = $_.CommandLine
            $_.Terminate()
            Write-ADTLogEntry -Messag "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "CMD process not found."
    }

    $serviceName = "Db2 Management Service(DB2COPY1)"
 
       $service = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
       if ($null -ne $service) {
           if ($service.Status -eq "Running") {
               Stop-Service -Name $serviceName -Force
               Write-Output "$serviceName service has been stopped."
           } else {
               Write-Output "Service '$serviceName' is not running. Skipping..."
           }
       } else {
           Write-Output "Service '$serviceName' not found. Skipping..."
       }

   if(Test-Path "$envProgramFiles\IBM\SQLLIB\BIN\db2idrop.exe")
    {
      Start-ADTProcess -FilePath "$envProgramFiles\IBM\SQLLIB\BIN\db2idrop.exe" -ArgumentList "-f" 
    }

    $InstalledVers = (Get-ADTApplication -Name "IBM Data Server Client*").DisplayVersion
    ForEach($InstalledVer in $InstalledVers)
    {
        if([version]$InstalledVer -lt [version]$adtSession.AppVersion)
        {
            Write-ADTLogEntry -Message "A lower version of $($adtSession.AppVendor) $($adtSession.AppName) [$InstalledVer] is available on the device. Hence, upgrading it to the latest version [$($adtSession.AppVersion)]."   
 
             Uninstall-MSIApplication -AppName "IBM Data Server Client - DB2COPY1"
 
           }}

     if(Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\IBM DB2 DB2COPY1 (Default)")
     {        Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\IBM DB2 DB2COPY1 (Default)" -ErrorAction SilentlyContinue
      }

    ##Removing branding regsitry:
    
   if(Get-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3969_IBM_DataServerClient_12.1.3000.329_PKG_R2")
    {
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\3969_IBM_DataServerClient_12.1.3000.329_PKG_R2"       
    }  

    if(Get-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\5494_IBM_DataServerClient_12.1.5000.434_PKG_R1")
    {
       
        Uninstall-MSIApplication -AppName "IBM Data Server Client - DB2COPY1"
        Remove-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\5494_IBM_DataServerClient_12.1.5000.434_PKG_R1"       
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
     $serviceName = "db2mgmtsvc_db2copy1"
 
       $service = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
       if ($null -ne $service) {
           if ($service.Status -eq "Running") {
               Stop-Service -Name $serviceName -Force
               Write-Output "$serviceName service has been stopped."
           } else {
               Write-Output "Service '$serviceName' is not running. Skipping..."
           }
       } else {
           Write-Output "Service '$serviceName' not found. Skipping..."
       }

  
     $app = Get-ADTApplication -Name "IBM Data Server Client - DB2COPY1"
    if ($null -ne $app.DisplayVersion -and [Version]$app.DisplayVersion -ge [Version]$adtSession.AppVersion){
              Write-ADTLogEntry -Message "IBM DB2 DB2COPY1 is already installed. Hence skipping the installation."

    } 
    Else{
     
     if(!(Test-Path "$envProgramData\IBMDataServerClient"))
     {
       New-ADTFolder -Path "$envProgramData\IBMDataServerClient"
       Copy-ADTFile -Path "$($adtSession.DirFiles)\IBMDataServerClient\ResponseFile.rsp" -Destination "$envProgramData\IBMDataServerClient\" -ErrorAction SilentlyContinue

     }

       Start-ADTProcess -FilePath "$($adtSession.DirFiles)\IBMDataServerClient\CLIENT\db2\Windows\issetup.exe" -ArgumentList "/clone_wait /f3CLIENT /s /v`"RSP_FILE_PATH=$($env:ProgramData)\IBMDataServerClient\ResponseFile.rsp SILENT_MODE=ON /qn`"" 
        Start-Sleep -Seconds 30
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
       # Write-ADTLogEntry -Message "Applying user configuration for AMC/AVCC."
        
       	
    }

    ##====================
    #<Branding Registry>
    ##====================

     $app = Get-ADTApplication -Name "IBM Data Server Client - DB2COPY1"
      if ([version]$($adtSession.AppVersion) -ge [version]$app.DisplayVersion)
       {

       ForEach ($ARP in $app){If ($($ARP.PSPath)) {
        Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
        Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord
        Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRepair" -Value "0" -Type DWord
    }}
       #provide the full permission to Authenticated Users : 
        $FolderPath = "$envProgramData\IBM"      
 
        $usersSID = New-Object System.Security.Principal.SecurityIdentifier("S-1-5-32-545")
        $usersAccount = $usersSID.Translate([System.Security.Principal.NTAccount]).Value
        if($FolderPath) {    
        $Acl = Get-ACL $FolderPath
        $AccessRule= New-Object System.Security.AccessControl.FileSystemAccessRule($usersAccount,"Write","ContainerInherit,Objectinherit","none","Allow")
        $Acl.AddAccessRule($AccessRule)
        Set-Acl $FolderPath $Acl
        Write-ADTLogEntry "Permissions successfully updated for $FolderPath and the 'Users'"
       }

       if(Test-Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\IBM DB2 DB2COPY1 (Default)\Db2 First Steps.lnk")
       {
        Remove-ADTFile -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\IBM DB2 DB2COPY1 (Default)\Db2 First Steps.lnk" -ErrorAction SilentlyContinue
       }

       $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'

        foreach ($var in 'CLASSPATH','INCLUDE','LIB') {
       $value = (Get-ItemProperty -Path $regPath -Name $var -ErrorAction SilentlyContinue).$var

       if ($value) {
        $newValue = $value -replace 'C:\\PROGRA~1\\IBM\\SQLLIB',"$env:ProgramFiles\IBM\SQLLIB"

        Set-ItemProperty -Path $regPath -Name $var -Value $newValue
        }
       }
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    
     Remove-ADTFile -Path "$envProgramData\IBMDataServerClient\ResponseFile.rsp" -ErrorAction SilentlyContinue 
     Remove-ADTFolder -Path "$envProgramData\IBMDataServerClient" -ErrorAction SilentlyContinue 

    }

    
    ## Display a message at the end of the install.
    #Show-ADTInstallationPrompt -Message "The installation of MIDAS_UAT is completed. Kindly save all your work and reboot your machine for complete installation." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30
    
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
      # Define the path to the cmd.exe file:
    $cmdFilePath = "$envProgramFiles\IBM\SQLLIB"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='cmd.exe'"
    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $commandLine = $_.CommandLine
            $_.Terminate()
            Write-ADTLogEntry -Messag "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "CMD process not found."
    }

    # Define the path to the cmd.exe file:
    $cmdFilePath = "db2setcp.bat"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='cmd.exe'"
    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $commandLine = $_.CommandLine
            $_.Terminate()
            Write-ADTLogEntry -Messag "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "CMD process not found."
    }

    # Define the path to the cmd.exe file:
    $cmdFilePath = "$envProgramFiles\IBM\SQLLIB"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='java.exe'"
    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $commandLine = $_.CommandLine
            $_.Terminate()
            Write-ADTLogEntry -Messag "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "CMD process not found."
    }

    # Define the path to the cmd.exe file:
    $cmdFilePath = "IBM\SQLLIB"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='javaw.exe'"
    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }
    # Terminate the filtered process and print command line
    if ($filteredProcesses) {
        $filteredProcesses | ForEach-Object {
            $commandLine = $_.CommandLine
            $_.Terminate()
            Write-ADTLogEntry -Messag "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "CMD process not found."
    }

    Show-ADTInstallationWelcome -CloseProcesses 'db2swtchg','db2','db2bp' -Silent

    Show-ADTInstallationWelcome -CloseProcesses 'db2mgmtsvc' -Silent

    Start-Sleep -Seconds 5

    Show-ADTInstallationWelcome -CloseProcesses 'db2mgmtsvc' -Silent

    Start-Sleep -Seconds 5

    $serviceName = "Db2 Management Service(DB2COPY1)"
 
       $service = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
       if ($null -ne $service) {
           if ($service.Status -eq "Running") {
               Stop-Service -Name $serviceName -Force
               Write-Output "$serviceName service has been stopped."
           } else {
               Write-Output "Service '$serviceName' is not running. Skipping..."
           }
       } else {
           Write-Output "Service '$serviceName' not found. Skipping..."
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

    if(Test-Path "$envProgramFiles\IBM\SQLLIB\BIN\db2idrop.exe")
    {
      Start-ADTProcess -FilePath "$envProgramFiles\IBM\SQLLIB\BIN\db2idrop.exe" -ArgumentList "DB2" 
    }
        
     function Uninstall-MSIApplication {
    param(
        [string]$AppName
    )
 
    $App = Get-ItemProperty `
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*" ,
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*" |
        Where-Object { $_.DisplayName -like "*$AppName*" } |
        Select-Object -First 1
 
    if ($App.WindowsInstaller -eq 1) {
        Start-ADTProcess -FilePath "msiexec.exe" `
            -ArgumentList "/x $($App.PSChildName) /QN /norestart" `
            
    }
  }
 
      Uninstall-MSIApplication -AppName "IBM Data Server Client - DB2COPY1"        

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>
    if(!(Get-ADTApplication -Name "IBM Data Server Client - DB2COPY1"))
    {
        Remove-ADTFolder -Path "$envProgramData\IBM" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFiles\IBM\Client Access" -ErrorAction SilentlyContinue
        Remove-ADTFolder -Path "$envProgramFiles\IBM\SQLLIB" -ErrorAction SilentlyContinue

         $ObjectPath1 = "$envProgramFiles\IBM"
         If((Test-Path -Path $ObjectPath1) -and ((Get-ChildItem $ObjectPath1 -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0))
        {Remove-ADTFolder -Path $ObjectPath1}

    }
    ##==========================
    #<Remove Branding Registry>
    ##==========================

     if(Get-ADTApplication -Name "IBM Data Server Client - DB2COPY1") 
      {Write-ADTLogEntry -Message "IBM Data Server Client - DB2COPY1 app found, Skipping Branding deletion"}
    else{     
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