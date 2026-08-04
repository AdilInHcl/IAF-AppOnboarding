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
    AppProcessesToClose = @('pgAdmin4','stackbuilder')  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM5004'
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
    $cmdFilePath = "$envProgramFiles\PostgreSQL\"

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
                Write-ADTLogEntry -Message "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
            }
        } else {
            Write-ADTLogEntry -Message "CMD process not found or not matching the specific .cmd file path."
        }

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File

    #Previous version uninstallation
     # Detect PostgreSQL
$app = Get-ADTApplication -Name "PostgreSQL*"

if ($app)
{
    Write-ADTLogEntry -Message "PostgreSQL installation detected."

    # Locate psql.exe
    $PsqlExe = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Recurse -Filter "psql.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if ($PsqlExe)
    {
        try
        {
            # Get installed version
            $InstalledVersion = (Get-Item $PsqlExe.FullName).VersionInfo.ProductVersion
            $TargetVersion    = [version]$adtSession.AppVersion

            Write-ADTLogEntry -Message "Installed PostgreSQL Version: $InstalledVersion"
            Write-ADTLogEntry -Message "Target PostgreSQL Version: $TargetVersion"

            if ($InstalledVersion -lt $TargetVersion)
            {
                Write-ADTLogEntry -Message "Installed version [$InstalledVersion] is less than target version [$TargetVersion]. Proceeding with uninstall."

                # Locate uninstaller
                $Uninstaller = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Recurse -Filter "uninstall-postgresql.exe" -ErrorAction SilentlyContinue |
                    Select-Object -First 1

                if ($Uninstaller)
                {
                    Write-ADTLogEntry -Message "Launching PostgreSQL uninstaller: $($Uninstaller.FullName)"

                    Start-ADTProcess -FilePath $Uninstaller.FullName -ArgumentList "--mode unattended --unattendedmodeui none"

                    Start-Sleep -Seconds 120
                }

                # Remove data folder
                $DataFolders = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Directory -Recurse -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -eq "data" }

                foreach ($DataFolder in $DataFolders)
                {
                    Write-ADTLogEntry -Message "Removing data folder: $($DataFolder.FullName)"

                    Remove-ADTFolder -Path $DataFolder.FullName -ErrorAction SilentlyContinue
   
                }
                # Remove version folder
                $VersionFolder = Split-Path (Split-Path $PsqlExe.FullName -Parent) -Parent

                if (Test-Path $VersionFolder)
                 {
                Write-ADTLogEntry -Message "Removing PostgreSQL version folder: $VersionFolder"
                Remove-ADTFolder -Path $VersionFolder -ErrorAction SilentlyContinue
                   }

                # Remove PostgreSQL root folder if empty
                $PostgreSQLRoot = "C:\Program Files\PostgreSQL"

                if ((Test-Path $PostgreSQLRoot) -and
                    -not (Get-ChildItem -Path $PostgreSQLRoot -Force -ErrorAction SilentlyContinue))
                {
                    Write-ADTLogEntry -Message "Removing empty PostgreSQL root folder."

                    Remove-ADTFolder -Path $PostgreSQLRoot -ErrorAction SilentlyContinue
                }

                Write-ADTLogEntry -Message "PostgreSQL version [$InstalledVersion] successfully removed."
            }
          
             else            
             {                
             Write-ADTLogEntry -Message "Installed PostgreSQL version [$InstalledVersion] is equal to or greater than target version [$TargetVersion]. No removal required."            
             }

          }
           catch
              {           
              Write-ADTLogEntry -Message "Failed to determine PostgreSQL version. Error: $($_.Exception.Message)" -Severity 2        
           }    
        }    
        else   
         {       
         Write-ADTLogEntry -Message "psql.exe not found. PostgreSQL installation may be incomplete." -Severity 2    
         }
       }
        else
      {    
      Write-ADTLogEntry -Message "PostgreSQL not installed. Proceeding with installation."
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
    if(!($PsqlExe = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Recurse -Filter "psql.exe" -ErrorAction SilentlyContinue))
    {
    # Generate Random 16 Character Password
    $Chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'

    $PostgresPassword = -join (1..16 | ForEach-Object {
    $Chars[(Get-Random -Minimum 0 -Maximum $Chars.Length)]
    })

    Write-ADTLogEntry -Message "Generated PostgreSQL password."

    # Install PostgreSQL
    Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "--mode unattended --unattendedmodeui none --install_runtimes 0 --superpassword `"$PostgresPassword`" --servicepassword `"$PostgresPassword`" --enable-components server,pgAdmin,stackbuilder,commandlinetools" 
    Start-Sleep -Seconds 10
    
    #Locate psql.exe file
    $PsqlExe = Get-ChildItem "C:\Program Files\PostgreSQL" -Recurse -Filter "psql.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if ($PsqlExe)
    {
       Write-ADTLogEntry -Message "PostgreSQL installation completed successfully."

    # Save Password File
    $PasswordFile = Join-Path $PsqlExe.DirectoryName "PostgreSQL_Password.txt"
      }
    
    @"
    PostgreSQL Installation Details
    ================================

    Computer Name : $env:COMPUTERNAME
    Password      : $PostgresPassword
    Server Port   : $ServerPort
    Installed On  : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
"@ | Set-Content -Path $PasswordFile -Encoding UTF8 -Force
     
  }
     else
    {
        Write-ADTLogEntry -Message "A higher or equivalent version of PostgreSQL is already available on the device. Hence, skipping the installation."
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

    #Remove shortcut:
    Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL 15\Documentation" -ErrorAction SilentlyContinue

    ##====================
    #<Branding Registry>
    ##====================
   $ARPs = Get-ADTApplication -Name 'PostgreSQL*'
   if ($ARPs)
     {
   $PsqlExe = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Recurse -Filter "psql.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if ($PsqlExe)
      {
        ForEach ($ARP in $ARPs)
        {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
        }
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }}else{Write-ADTLogEntry -Message "PostgreSQL app not found, Skipping Branding creation"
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
    
    #if($NoDefer){
      #$Defertime = 900
      #$DeferCount = 0   
    #}else{
       # $Defertime = 900
        #$DeferCount = 1
    #}
    #if ($adtSession.AppProcessesToClose.Count -gt 0)
    #{
        #Show-ADTInstallationWelcome -CloseProcesses $adtSession.AppProcessesToClose -Silent
    #}

    ## <Perform Pre-Uninstallation tasks here> 
    $cmdFilePath = "$envProgramFiles\PostgreSQL"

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
                Write-ADTLogEntry -Message "CMD process with ID $($_.ProcessId) terminated. Command line: $commandLine"
            }
        } else {
            Write-ADTLogEntry -Message "CMD process not found or not matching the specific .cmd file path."
        }
     Show-ADTInstallationWelcome -CloseProcesses @{Name ="pgAdmin4"}, @{Name ="stackbuilder"} -Silent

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
   # Detect PostgreSQL
$app = Get-ADTApplication -Name "PostgreSQL*"

   if ($app)
    {
    # Locate psql.exe
    $PsqlExe = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Recurse -Filter "psql.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if ($PsqlExe)
      {
               # Locate uninstaller
                $Uninstaller = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Recurse -Filter "uninstall-postgresql.exe" -ErrorAction SilentlyContinue |
                    Select-Object -First 1

                if ($Uninstaller)
                {
                    Start-ADTProcess -FilePath $Uninstaller.FullName -ArgumentList "--mode unattended --unattendedmodeui none"
                }
                Start-Sleep -Seconds 120
           
                # Remove data folder
                $DataFolders = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Directory -Recurse -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -eq "data" }

                foreach ($DataFolder in $DataFolders)
                {
                    Write-ADTLogEntry -Message "Removing data folder: $($DataFolder.FullName)"

                    Remove-ADTFolder -Path $DataFolder.FullName -ErrorAction SilentlyContinue
   
                }
                #Start-Sleep -Seconds 20

                # Remove Password .txt file
                $PasswordFile = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Recurse -Filter "PostgreSQL_Password.txt" -ErrorAction SilentlyContinue |
                Select-Object -First 1

                if ($PasswordFile)
                 {
                 Write-ADTLogEntry -Message "Removing password file: $($PasswordFile.FullName)"

                 Remove-ADTFile -Path $PasswordFile.FullName -ErrorAction SilentlyContinue
                     }
                # Remove version folder
                $VersionFolder = Split-Path (Split-Path $PsqlExe.FullName -Parent) -Parent

                if (Test-Path $VersionFolder)
                 {
                Write-ADTLogEntry -Message "Removing PostgreSQL version folder: $VersionFolder"
                Remove-ADTFolder -Path $VersionFolder -ErrorAction SilentlyContinue
                   }
                
                # Remove PostgreSQL root folder if empty
                $PostgreSQLRoot = "C:\Program Files\PostgreSQL"

                if ((Test-Path $PostgreSQLRoot) -and
                    -not (Get-ChildItem -Path $PostgreSQLRoot -Force -ErrorAction SilentlyContinue))
                {
                    Write-ADTLogEntry -Message "Removing empty PostgreSQL root folder."

                    Remove-ADTFolder -Path $PostgreSQLRoot -ErrorAction SilentlyContinue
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
    
    if(!(Get-ADTApplication -Name "PostgreSQL*"))
    {if(!($PsqlExe = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Recurse -Filter "psql.exe" -ErrorAction SilentlyContinue))
    {Branding-Key -Action "Delete"}}
    else{Write-ADTLogEntry -Message "PostgreSQL app found, Skipping Branding deletion"}
 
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