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
    AppProcessesToClose = @('stackbuilder','pgAdmin4','pg_ctl')  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM6284'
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

    ## If there are processes to close, show Welcome Message with a 10 minutes countdown before automatically closing.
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
    ## <Perform Pre-Installation tasks here>

       Get-ChildItem -Path "$($adtSession.DirFiles)" -ErrorAction SilentlyContinue | Unblock-File
        $InstalledVers = (Get-ADTApplication -Name "PostgreSQL*").DisplayVersion
        ForEach($InstalledVer in $InstalledVers)
        {
            if($InstalledVer -lt $adtSession.AppVersion)
            {
                Write-ADTLogEntry -Message "A lower version of PostgreSQL [$InstalledVer] is available on the device. Hence, upgrading it to the latest version [$($adtSession.AppVersion)]."
                
                Uninstall-ADTApplication -Name "PostgreSQL*" -FilterScript { $_.Publisher -match "PostgreSQL Global*"} -ApplicationType "EXE" -ArgumentList "--mode unattended --unattendedmodeui none"

                Start-Sleep -Seconds 30

                 # Remove data folder
                $DataFolders = Get-ChildItem -Path "$envProgramFiles\PostgreSQL" -Directory -Recurse -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -eq "data" }

                foreach ($DataFolder in $DataFolders)
                {
                    Write-ADTLogEntry -Message "Removing data folder: $($DataFolder.FullName)"
                    Remove-ADTFolder -Path $DataFolder.FullName -ErrorAction SilentlyContinue
                }
                If(Test-Path -Path "$envProgramFiles\PostgreSQL\*\data")
                {
                 Remove-ADTFolder -Path "$envProgramFiles\PostgreSQL\*\data" -ErrorAction SilentlyContinue 
                }
                 # Remove Password .txt file
               $PasswordFile = Get-ChildItem -Path "$envProgramFiles\PostgreSQL" -Recurse -Filter "PostgreSQL_Password.txt" -ErrorAction SilentlyContinue |
               Select-Object -First 1
             
              if ($PasswordFile)
               {
               Write-ADTLogEntry -Message "Removing password file: $($PasswordFile.FullName)"
             
               Remove-ADTFile -Path $PasswordFile.FullName -ErrorAction SilentlyContinue
                   }
                     If(Test-Path -Path "$envProgramFiles\PostgreSQL\*\bin")
               {
                 Remove-ADTFolder -Path "$envProgramFiles\PostgreSQL\*\bin" -ErrorAction SilentlyContinue
               }
                If(Test-Path -Path "$envProgramFiles\PostgreSQL\*")
               {
                 Remove-ADTFolder -Path "$envProgramFiles\PostgreSQL\*" -ErrorAction SilentlyContinue
               }
                # Remove PostgreSQL root folder if empty
               If((Get-ChildItem -Path "$envProgramFiles\PostgreSQL" -force -erroraction SilentlyContinue | Measure-Object).Count -eq 0) 
               {
                   Remove-ADTFolder -Path "$envProgramFiles\PostgreSQL"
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

   if((Get-ADTApplication -Name "PostgreSQL*").DisplayVersion -ge $adtSession.AppVersion) 
    {
        Write-ADTLogEntry -message "Higher version or current version of the application is installed in the device. Skipping the installation."
    }
    else
    {
    $CurrentUser = (Get-CimInstance Win32_ComputerSystem).UserName.Split('\')[-1]
    # Generate Random 16 Character Password
    $Chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'

    $PostgresPassword = -join (1..16 | ForEach-Object {
    $Chars[(Get-Random -Minimum 0 -Maximum $Chars.Length)]
    })
    Sleep -seconds 30

    Write-ADTLogEntry -Message "Generated PostgreSQL password."
    # Display prompt and wait for user response
    $PromptResult =Show-ADTInstallationPrompt -Message "The password for your username $CurrentUser is $PostgresPassword. Kindly save this password and click OK to continue with the installation of PostgreSQL." -ButtonRightText 'OK' -ButtonLeftText "Cancel" -Icon Information -Timeout 900

    # Stop installation if OK was not clicked
    if ($PromptResult -ne "OK") {
       Write-ADTLogEntry -Message "User did not click OK. Installation aborted."
       Exit 0
     }

    Write-ADTLogEntry -Message "User clicked OK. Continuing installation."

    # Install PostgreSQL
    Start-ADTProcess -FilePath "$($adtSession.DirFiles)\$($adtSession.InstallerName)" -ArgumentList "--mode unattended --unattendedmodeui none --install_runtimes 0 --superpassword `"$PostgresPassword`" --servicepassword `"$PostgresPassword`" --enable-components server,pgAdmin,stackbuilder,commandlinetools" 
    Start-Sleep -Seconds 10
    
    #Locate psql.exe file
    $PsqlExe = Get-ChildItem "$envProgramFiles\PostgreSQL" -Recurse -Filter "psql.exe" -ErrorAction SilentlyContinue |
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
  
    User Name     : $env:USERNAME
    Password      : $PostgresPassword
    Server Port   : $ServerPort
    Installed On  : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
"@ | Set-Content -Path $PasswordFile -Encoding UTF8 -Force
      }

    If(Test-Path -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation\Installation Notes.url")
        {
            Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation\Installation Notes.url" 
        }
    If(Test-Path -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation\pgAdmin documentation.url")
    {
        Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation\pgAdmin documentation.url" 
    }
     If(Test-Path -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation\PostgreSQL Documentation.url")
    {
        Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation\PostgreSQL Documentation.url" 
    }
     If(Test-Path -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation\PostgreSQL Release Notes.url")
    {
        Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation\PostgreSQL Release Notes.url" 
    }
     If(Test-Path -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation")
    {
    Remove-ADTFolder -Path "$envProgramData\Microsoft\Windows\Start Menu\Programs\PostgreSQL*\Documentation" -ErrorAction SilentlyContinue
    }
    if(Get-ADTApplication -Name "PostgreSQL*")
    {
        #Hiding Remove\Change button in AddRemovePrograms
        $ARP = Get-ADTApplication -Name "PostgreSQL*"
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord
                Remove-ADTRegistryKey -Key "$($ARP.PSPath)" -Name 'URLInfoAbout' -Recurse
                Remove-ADTRegistryKey -Key "$($ARP.PSPath)" -Name 'HelpLink' -Recurse
                Remove-ADTRegistryKey -Key "$($ARP.PSPath)" -Name 'URLUpdateInfo' -Recurse  
            }
    }
    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>

   
     if((Get-ADTApplication -Name "PostgreSQL*").DisplayVersion -ge $adtSession.AppVersion) 
    {
       ##All user's configuration will be handled only with this if condition
        If($Platform -eq "RAPPS"){
        }
        else
        {
        }

        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }
    else
    {
        Write-ADTLogEntry -Message "PostgreSQL app not found, skipping Branding creation"
    }
    Show-ADTInstallationPrompt -Message "The installation of PostgreSQL is completed. Kindly save all your work and reboot your machine for complete install." -ButtonRightText 'OK' -Icon Information -NoWait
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
    
    $saiwParams = @{
        AllowDefer = $true
        DeferTimes = $DeferCount
        CheckDiskSpace = $true
        PersistPrompt = $true
        ForceCountdown = 900
    }
    if ($adtSession.AppProcessesToClose.Count -gt 0)
    {
        Show-ADTInstallationWelcome -CloseProcesses $adtSession.AppProcessesToClose -Silent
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
  
    if(Get-ADTApplication -Name "PostgreSQL*")
    {
        Uninstall-ADTApplication -Name "PostgreSQL*" -FilterScript { $_.Publisher -match "PostgreSQL Global*"} -ApplicationType 'EXE' -ArgumentList "--mode unattended --unattendedmodeui none"
        Start-Sleep -Seconds 30

           # Remove data folder
          $DataFolders = Get-ChildItem -Path "$envProgramFiles\PostgreSQL" -Directory -Recurse -ErrorAction SilentlyContinue |
              Where-Object { $_.Name -eq "data" }

          foreach ($DataFolder in $DataFolders)
          {
              Write-ADTLogEntry -Message "Removing data folder: $($DataFolder.FullName)"
              Remove-ADTFolder -Path $DataFolder.FullName -ErrorAction SilentlyContinue
          }
           If(Test-Path -Path "$envProgramFiles\PostgreSQL\*\data")
          {
            Remove-ADTFolder -Path "$envProgramFiles\PostgreSQL\*\data" -ErrorAction SilentlyContinue 
          }
           # Remove Password .txt file
          $PasswordFile = Get-ChildItem -Path "$envProgramFiles\PostgreSQL" -Recurse -Filter "PostgreSQL_Password.txt" -ErrorAction SilentlyContinue |
          Select-Object -First 1

         if ($PasswordFile)
          {
          Write-ADTLogEntry -Message "Removing password file: $($PasswordFile.FullName)"

          Remove-ADTFile -Path $PasswordFile.FullName -ErrorAction SilentlyContinue
              }
         If(Test-Path -Path "$envProgramFiles\PostgreSQL\*\bin")
          {
            Remove-ADTFolder -Path "$envProgramFiles\PostgreSQL\*\bin" -ErrorAction SilentlyContinue
          }
           If(Test-Path -Path "$envProgramFiles\PostgreSQL\*")
          {
            Remove-ADTFolder -Path "$envProgramFiles\PostgreSQL\*" -ErrorAction SilentlyContinue
          }

         # Remove PostgreSQL root folder if empty
        If((Get-ChildItem -Path "$envProgramFiles\PostgreSQL" -force -erroraction SilentlyContinue | Measure-Object).Count -eq 0) 
        {
            Remove-ADTFolder -Path "$envProgramFiles\PostgreSQL"
        }
  
    }

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

     ##<Remove branding registry>
     if(!(Get-ADTApplication -Name "PostgreSQL*"))
    {
      Branding-Key -Action "Delete"
      Write-ADTLogEntry -Message "PostgreSQL application branding key deleted."
    Show-ADTInstallationPrompt -Message "The uninstallation of PostgreSQL is completed. Kindly save all your work and reboot your machine for complete removal." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30
    }

    else
    {
    Write-ADTLogEntry -Message "PostgreSQL app found, Skipping Branding deletion"
    }

       ## Display a message at the end of the uninstall.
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