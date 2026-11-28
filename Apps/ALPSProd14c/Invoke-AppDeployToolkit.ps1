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
    AppProcessesToClose = @('')  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM5870'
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
        Show-ADTInstallationWelcome -CloseProcesses $adtSession.AppProcessesToClose -Silent
    }

    ## <Perform Pre-Installation tasks here>

    Get-ChildItem -Path "$($adtSession.DirFiles)" -Recurse -ErrorAction SilentlyContinue | Unblock-File
    ############################################ Allianz ALPS Prod 14c Variables Declaration for Installation ###################################################################

    $ALPSEnv = "Prod"
    $ALPSVer = "14c"

    ############################################################### End ########################################################################################
    
    #Close app prompt for filtered process via commandline
    #Define the path to the file
    $cmdFilePath = "$envsystemdrive\ALPS_$ALPSVer"

    # Get all cmd processes
    $cmdProcesses = Get-WmiObject Win32_Process -Filter "Name='java.exe'"

    # Filter processes based on the .cmd file path in the command line
    $filteredProcesses = $cmdProcesses | Where-Object {
        $_.CommandLine -like "*$cmdFilePath*"
    }

    $dynamicCloseProcesses = @()
    if ($filteredProcesses) {
        Write-ADTLogEntry "Matching Java process found. Preparing CloseProcesses..."
        $dynamicCloseProcesses += @{
            Name = 'javaw'
            Description = 'Alps Prod 14c'
        }
    }
    if ($dynamicCloseProcesses.Count -gt 0)
    {
        $saiwParams.Add('CloseProcesses', $dynamicCloseProcesses)
        Show-ADTInstallationWelcome @saiwParams
    }
    else
    {
        Write-ADTLogEntry "No matching Java process found"
    }
    

    # old version Removal
    $app = Get-ADTApplication -Name "$($adtSession.AppName)"
    if($null -ne $app.DisplayVersion -and [Version]$app.DisplayVersion -lt [Version]$adtSession.AppVersion)
    {
        if(Test-Path "$envProgramFiles\ALPS $ALPSEnv $ALPSVer")
            {
                Write-ADTLogEntry -Message "Found previous ALPS $ALPSEnv $ALPSVer installation." 

                Try{
                    Remove-ADTFolder -Path "$envProgramFiles\ALPS $ALPSEnv $ALPSVer" -ErrorAction SilentlyContinue
                    Write-ADTLogEntry -Message "Removed previous version InstallDIR."
                }
                catch{
                    Write-ADTLogEntry -Message "Failed to remove previous version InstallDIR." 
                }
            }

            if(Test-Path "$envProgramdata\Microsoft\Windows\Start Menu\Programs\ALPS $ALPSEnv $ALPSVer")
            {
                Write-ADTLogEntry -Message "Found previous version Shortcuts." 

                Try{
                    Remove-ADTFolder -Path "$envProgramdata\Microsoft\Windows\Start Menu\Programs\ALPS $ALPSEnv $ALPSVer" -ErrorAction SilentlyContinue
                    Write-ADTLogEntry -Message "Removed previous version Shortcuts." 
                }
                catch{
                    Write-ADTLogEntry -Message "Failed to remove previous version Shortcuts." 
                }
            }

            if(Test-Path "$envProgramFiles\ALPS $ALPSEnv $ALPSVer")
            {
                Write-ADTLogEntry -Message "Found ALPS $ALPSEnv $ALPSVer installation." 

                Try{
                    Remove-ADTFolder -Path "$envProgramFiles\ALPS $ALPSEnv $ALPSVer" -ErrorAction SilentlyContinue
                    Write-ADTLogEntry -Message "Removed InstallDIR."
                }
                catch{
                    Write-ADTLogEntry -Message "Failed to remove InstallDIR." 
                }
            }

            if(Test-Path "$envProgramdata\Microsoft\Windows\Start Menu\Programs\ALPS $ALPSEnv $ALPSVer")
            {
                Write-ADTLogEntry -Message "Found ALPS $ALPSEnv $ALPSVer Shortcuts." 

                Try{
                    Remove-ADTFolder -Path "$envProgramdata\Microsoft\Windows\Start Menu\Programs\ALPS $ALPSEnv $ALPSVer" -ErrorAction SilentlyContinue
                    Write-ADTLogEntry -Message "Removed Shortcuts." 
                }
                catch{
                    Write-ADTLogEntry -Message "Failed to remove Shortcuts." 
                }
            }

            if(Test-Path "$envsystemdrive\ALPS_$ALPSVer")
            {
                Write-ADTLogEntry -Message "Found folder [`"$envsystemdrive\ALPS_$ALPSVer`"]." 

                Try{
                    $directoryInfo = "$envSystemDrive\ALPS_$ALPSVer\frmsal\PROD"
                    if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                    {
                        Remove-ADTFolder -Path "$envSystemDrive\ALPS_$ALPSVer\frmsal\PROD" 
                    }  
                
                    $directoryInfo = "$envSystemDrive\ALPS_$ALPSVer\frmsal"
                    if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                    {
                        Remove-ADTFolder -Path "$envSystemDrive\ALPS_$ALPSVer\frmsal" 
                    }  
                
                    $directoryInfo = "$envSystemDrive\ALPS_$ALPSVer"
                    if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                    {
                        Remove-ADTFolder -Path "$envSystemDrive\ALPS_$ALPSVer" 
                    }
                    Write-ADTLogEntry -Message "Removed folder [`"$envsystemdrive\ALPS_$ALPSVer`"]." 
                }
                catch{
                    Write-ADTLogEntry -Message "Failed to remove folder [`"$envsystemdrive\ALPS_$ALPSVer`"]." 
                }
            }

            if(Test-Path "$envsystemdrive\Edi")
            {
                Write-ADTLogEntry -Message "Found folder [`"$envsystemdrive\Edi`"]." 

                Try{
                    $directoryInfo = "$envSystemDrive\Edi"
                    if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                    {
                        Remove-ADTFolder -Path "$envSystemDrive\Edi" 
                    } 
                    Write-ADTLogEntry -Message "Removed folder [`"$envsystemdrive\Edi`"]." 
                }
                catch{
                    Write-ADTLogEntry -Message "Failed to remove folder [`"$envsystemdrive\Edi`"]." 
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
    $app = Get-ADTApplication -Name "$($adtSession.AppName)"
    if($null -ne $app.DisplayVersion -and [Version]$app.DisplayVersion -ge [Version]$adtSession.AppVersion)
    {
        Write-ADTLogEntry -Message "Higher or equal version of the application $($adtSession.AppName) is installed."

    }
    else{
        Try{
            Write-ADTLogEntry -Message "Copying source files to installation directory."

            Copy-ADTFile -Path "$($adtSession.DirFiles)\ALPS $ALPSEnv $ALPSVer" -Destination "$envProgramFiles" -Recurse -ErrorAction SilentlyContinue
            Copy-ADTFile -Path "$($adtSession.DirFiles)\Allianz_ICON.ico" -Destination "$envProgramFiles\ALPS $ALPSEnv $ALPSVer" -ErrorAction SilentlyContinue

            if(!(Test-Path -Path "$envProgramdata\Microsoft\Windows\Start Menu\Programs\ALPS $ALPSEnv $ALPSVer"))
            {
                New-ADTFolder -Path "$envProgramdata\Microsoft\Windows\Start Menu\Programs\ALPS $ALPSEnv $ALPSVer" -ErrorAction SilentlyContinue
            }

            Copy-ADTFile -Path "$($adtSession.DirFiles)\Shortcuts\*" -Destination "$envProgramdata\Microsoft\Windows\Start Menu\Programs\ALPS $ALPSEnv $ALPSVer" -Recurse -ErrorAction SilentlyContinue

            #Creating Folders
            if(!(Test-Path "$envSystemDrive\Edi"))
            {
                New-ADTFolder -Path "$envSystemDrive\Edi"
            }
            if(!(Test-Path "$envSystemDrive\ALPS_$ALPSVer"))
            {
                New-ADTFolder -Path "$envSystemDrive\ALPS_$ALPSVer"
            }
            if(!(Test-Path "$envSystemDrive\ALPS_$ALPSVer\frmsal\PROD"))
            {
                New-ADTFolder -Path "$envSystemDrive\ALPS_$ALPSVer\frmsal\PROD"
            }

            # Setting Permissions
            Set-ADTItemPermission -Path "$envSystemDrive\Edi" -User "*S-1-5-32-545" -Permission "FullControl" -Inheritance ObjectInherit,ContainerInherit     
            Set-ADTItemPermission -Path "$envSystemDrive\ALPS_$ALPSVer" -User "*S-1-5-32-545" -Permission "FullControl" -Inheritance ObjectInherit,ContainerInherit     

            Start-ADTProcess -FilePath "Cmd.exe" -ArgumentList "/c $($adtSession.DirFiles)\Install.bat" -WindowStyle 'Hidden' -IgnoreExitCodes 1,4,6

            Write-ADTLogEntry -Message "Copying source files to installation directory completed."
        }
        Catch{
            Write-ADTLogEntry -Message "Copying source files to installation directory failed."
            Exit 1
        }
    }    

    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>
    if(Test-Path "$envProgramFiles\ALPS $ALPSEnv $ALPSVer\ukalpsp.bat") 
    {
        ##All user's configuration will be handled only with this if condition
        If($Platform -eq "RAPPS")
        {
        }
        else
        {
        }
        
        #Creating ARP entry:
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayName' -Value "$($adtSession.AppName)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayVersion' -Value "$($adtSession.AppVersion)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'Publisher' -Value "$($adtSession.AppVendor)" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'UninstallString' -Value "Invoke-AppDeployToolkit.exe Uninstall" -Type String
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoModify' -Value '1' -Type Dword
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoRemove' -Value '1' -Type Dword
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'NoRepair' -Value '0' -Type Dword        
        Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppName)" -Name 'DisplayIcon' -Value "$envProgramFiles\ALPS $ALPSEnv $ALPSVer\Allianz_ICON.ico" -Type String
        
        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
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
    ############################################ Allianz ALPS Prod 14c Variables Declaration for Uninstallation ###################################################################

    $ALPSEnv = "Prod"
    $ALPSVer = "14c"

    ############################################################### End ########################################################################################

    #Define the path to the file
    $cmdFilePath = "$envsystemdrive\ALPS_$ALPSVer"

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
            Write-ADTLogEntry -Message "Process with ID $($_.ProcessId) terminated. Command line: $commandLine"
        }
    } else {
        Write-ADTLogEntry -Message "Process not found or not matching the specific file path."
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
    if(Get-ADTApplication -Name "$($adtSession.AppName)")
    {
       Remove-ADTFile -Path "$envSystemDrive\ALPS_$ALPSVer\frmsal\PROD\frmsal.jar" 
       if(Test-Path "$envProgramFiles\ALPS $ALPSEnv $ALPSVer")
        {
            Write-ADTLogEntry -Message "Found ALPS $ALPSEnv $ALPSVer installation." 
            
            Try{
                Remove-ADTFolder -Path "$envProgramFiles\ALPS $ALPSEnv $ALPSVer" -ErrorAction SilentlyContinue
                Write-ADTLogEntry -Message "Removed InstallDIR."
            }
            catch{
                Write-ADTLogEntry -Message "Failed to remove InstallDIR." 
            }
        }

        if(Test-Path "$envProgramdata\Microsoft\Windows\Start Menu\Programs\ALPS $ALPSEnv $ALPSVer")
        {
            Write-ADTLogEntry -Message "Found ALPS $ALPSEnv $ALPSVer Shortcuts." 
            
            Try{
                Remove-ADTFolder -Path "$envProgramdata\Microsoft\Windows\Start Menu\Programs\ALPS $ALPSEnv $ALPSVer" -ErrorAction SilentlyContinue
                Write-ADTLogEntry -Message "Removed Shortcuts." 
            }
            catch{
                Write-ADTLogEntry -Message "Failed to remove Shortcuts." 
            }
        }

        if(Test-Path "$envsystemdrive\ALPS_$ALPSVer")
        {
            Write-ADTLogEntry -Message "Found folder [`"$envsystemdrive\ALPS_$ALPSVer`"]." 
            
            Try{
                $directoryInfo = "$envSystemDrive\ALPS_$ALPSVer\frmsal\PROD"
                if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                {
                    Remove-ADTFolder -Path "$envSystemDrive\ALPS_$ALPSVer\frmsal\PROD" 
                }  
            
                $directoryInfo = "$envSystemDrive\ALPS_$ALPSVer\frmsal"
                if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                {
                    Remove-ADTFolder -Path "$envSystemDrive\ALPS_$ALPSVer\frmsal" 
                }  
            
                $directoryInfo = "$envSystemDrive\ALPS_$ALPSVer"
                if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                {
                    Remove-ADTFolder -Path "$envSystemDrive\ALPS_$ALPSVer" 
                }
                Write-ADTLogEntry -Message "Removed folder [`"$envsystemdrive\ALPS_$ALPSVer`"]." 
            }
            catch{
                Write-ADTLogEntry -Message "Failed to remove folder [`"$envsystemdrive\ALPS_$ALPSVer`"]." 
            }
        }

        if(Test-Path "$envsystemdrive\Edi")
        {
            Write-ADTLogEntry -Message "Found folder [`"$envsystemdrive\Edi`"]." 
            
            Try{
                $directoryInfo = "$envSystemDrive\Edi"
                if((Get-ChildItem $directoryInfo -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0)
                {
                    Remove-ADTFolder -Path "$envSystemDrive\Edi" 
                } 
                Write-ADTLogEntry -Message "Removed folder [`"$envsystemdrive\Edi`"]." 
            }
            catch{
                Write-ADTLogEntry -Message "Failed to remove folder [`"$envsystemdrive\Edi`"]." 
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

    if(!(Test-Path "$envProgramFiles\ALPS $ALPSEnv $ALPSVer"))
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
