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
    AppProcessesToClose = @("PBIDesktop","PowerBIReportBuilder","TabularEditor","DaxStudio")  # Example: @('excel', @{ Name = 'winword'; Description = 'Microsoft Word' })
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM3477'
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
    
   ##* Removing Previous version of PowerBi
    $Reg = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )

    $Find = Get-ItemProperty $Reg -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "Microsoft Power BI Desktop*" }
    
    foreach ($app in $Find) {
        try {
            if ([version]$app.DisplayVersion -lt [version]$adtSession.AppVersion) {
                Uninstall-ADTApplication -Name 'DAX Studio*' -FilterScript {$_.Publisher -eq 'DAX Studio'} -ApplicationType EXE -ArgumentList "/VERYSILENT"
                Uninstall-ADTApplication -Name 'Power BI Report Builder' -FilterScript {$_.Publisher -eq 'Microsoft Corporation'} -ApplicationType MSI
                Uninstall-ADTApplication -Name 'Microsoft Analysis Services OLE DB Provider' -FilterScript {$_.Publisher -eq 'Microsoft Corporation'} -ApplicationType MSI
                Uninstall-ADTApplication -Name 'Tabular Editor*' -FilterScript {$_.Publisher -eq 'Tabular Editor ApS'} -ApplicationType MSI
                Start-Sleep -Seconds 5
                Uninstall-ADTApplication -Name $app.DisplayName -FilterScript { $_.Publisher -match 'Microsoft Corporation' } -ApplicationType MSI
                $ARPs = Get-ADTApplication -Name 'Microsoft PowerBI Desktop (x64)' | Where-Object { $_.SystemComponent -like "False" }
                foreach ($app in $ARPs){
             
                If([version]$app.DisplayVersion -lt [version]$($adtSession.AppVersion)){
                 $uninstallCommand = $app.QuietUninstallString
                 Start-ADTProcess -FilePath "cmd.exe" -ArgumentList "/c `"$uninstallCommand`"" -CreateNoWindow 
                 }                                           
              }          
            }
        }
        catch {
            Write-ADTLogEntry -Message "Skipping invalid version: $($app.DisplayVersion)"
        }
    }  
 
    Remove-ADTRegistryKey -Key 'HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\4792_Microsoft_MSPowerBIDesktop_2.155.756.0_PKG_R1' -ErrorAction SilentlyContinue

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
   if(!([version](Get-ADTApplication -Name "Microsoft Power BI Desktop*").DisplayVersion -ge [version]$adtSession.AppVersion)) 
        {
          ##Microsoft Power BI Desktop (x64)
          Start-ADTProcess -FilePath "$($adtSession.DirFiles)\PBIDesktopSetup_x64.exe" -ArgumentList "-s -norestart ACCEPT_EULA=1 INSTALLDESKTOPSHORTCUT=0 DISABLE_UPDATE_NOTIFICATION=1"
          Start-Sleep -Seconds 5
          Invoke-ADTAllUsersRegistryAction -ScriptBlock {
          Set-ADTRegistryKey -Key 'HKCU\Software\Microsoft\Microsoft Power BI Desktop' -Name 'EnableCustomerExperienceProgram' -Type 'DWord' -Value '0' -SID $_.SID       
           }
          ##Microsoft Analysis Services OLE DB Provider
          Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\x64_18.0.326.0_SQL_AS_OLEDB.msi" -AdditionalArgumentList "IACCEPTMSOLEDBSQLLICENSETERMS=YES"
          ##Power BI Report Builder
          Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\PowerBIReportBuilder.msi"
          ##DAX Studio
          Start-ADTProcess -FilePath "$($adtSession.DirFiles)\DaxStudio_3_6_1_setup.exe" -ArgumentList "/LOADINF=""$($adtSession.DirFiles)\DaxStudio.inf"" /VERYSILENT /ALLUSERS /NORESTART" -WindowStyle 'Hidden'
          ##Tabular Editor
          Start-ADTMsiProcess -Action 'Install' -FilePath "$($adtSession.DirFiles)\TabularEditor.2.22.0.Installer.msi"  
          }
    else
        {
           Write-ADTLogEntry -Message "A higher or equivalent version of Microsoft PowerBI Desktop is already available on the device. Hence, skipping the installation."
        }
  
    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>

    ##All user's configuration will be handled only with this if condition
    If($Platform -eq "RAPPS"){
        <#Write-ADTLogEntry -message "Platform - $Platform User configuration is being applied"
        
        ##### RAPPS User config - All the ps1 file should be copied ####
        If(Test-Path "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"){}
        else{
            New-ADTFolder -LiteralPath "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"
        }

        Copy-ADTFile -Path "$($adtSession.DirFiles)\RAPPS\*" -Destination "$envProgramdata\RAPPS_userconfig\$($adtSession.APPID_Short)\"#>
    }
    else{
        ##====================================================================================================================
        ##Coping user config files to each user
            $defusr = "$env:Systemdrive\Users\Default"
            $ProfilePaths = Get-ADTUserProfiles | Select-Object -ExpandProperty 'ProfilePath'
            ForEach ($Path in $ProfilePaths)
            {
                If($Path -ne $defusr){
                #copy config files
                $testPath = Test-Path "$Path\AppData\Local\Microsoft\Power BI Report Builder\15.7"
                if ($testpath)
                {
		            Copy-ADTFile -path "$($adtSession.DirFiles)\user.config" -Destination "$Path\AppData\Local\Microsoft\Power BI Report Builder\15.7\" -Recurse
                }
                else
                {
                    New-ADTFolder -Path "$Path\AppData\Local\Microsoft\Power BI Report Builder"
                    New-ADTFolder -Path "$Path\AppData\Local\Microsoft\Power BI Report Builder\15.7"
		            Copy-ADTFile -path "$($adtSession.DirFiles)\user.config" -Destination "$Path\AppData\Local\Microsoft\Power BI Report Builder\15.7\" -recurse
                }
 
                ##copy settings.xml
                $testPath1 = Test-Path "$Path\AppData\Local\Microsoft\Power BI Desktop"
                if ($testpath1)
                {
		            Copy-ADTFile -path "$($adtSession.DirFiles)\User.zip" -Destination "$Path\AppData\Local\Microsoft\Power BI Desktop\" -recurse
                }
                else
                {
                    New-ADTFolder -Path "$Path\AppData\Local\Microsoft\Power BI Desktop"
		            Copy-ADTFile -path "$($adtSession.DirFiles)\User.zip" -Destination "$Path\AppData\Local\Microsoft\Power BI Desktop\" -recurse -ErrorAction SilentlyContinue
                }

             }
            }
    }
            Start-Sleep -Seconds 5

   If(Test-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Tabular Editor*.lnk")
    {
        Remove-Item -Path "$env:ProgramData\Microsoft\Windows\Start Menu\Tabular Editor*.lnk" -Recurse -ErrorAction SilentlyContinue
    }
 
    If(Test-Path "$envCommonStartMenuPrograms\Microsoft Power BI Report Builder\Power BI Report Builder Help.lnk")
    {
        Remove-ADTFile -Path "$envCommonStartMenuPrograms\Microsoft Power BI Report Builder\Power BI Report Builder Help.lnk" -Recurse -ErrorAction SilentlyContinue
    }

    ##====================
    #<Branding Registry>
    ##====================
     $ARPs = Get-ADTApplication -Name 'Microsoft Power BI Desktop*'
    if([version]$ARPs.DisplayVersion -ge [version]$adtSession.AppVersion)
    {
      $ARPs = Get-ADTApplication -Name 'Microsoft PowerBI Desktop (x64)'
        ForEach ($ARP in $ARPs)
        {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
        }

        $ARPs = Get-ADTApplication -Name 'DAX Studio*'
        ForEach ($ARP in $ARPs)
        {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
        }

        $ARPs = Get-ADTApplication -Name 'Microsoft OLE DB Driver*'
        ForEach ($ARP in $ARPs)
        {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
        }
        $ARPs = Get-ADTApplication -Name 'Power BI Report Builder'
        ForEach ($ARP in $ARPs)
        {
            If ($($ARP.PSPath)) 
            {
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoModify" -Value "1" -Type DWord  
                Set-ADTRegistryKey -Key "$($ARP.PSPath)" -Name "NoRemove" -Value "1" -Type DWord
            }
        }

        $ARPs = Get-ADTApplication -Name 'Tabular Editor*'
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
    }
    else{
        Write-ADTLogEntry -Message "PowerBIDesktop app not found, Skipping Branding creation"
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
   
   $ARPs = Get-ADTApplication -Name "Microsoft PowerBI Desktop (x64)"
      foreach ($app in $ARPs){
       $uninstallCommand = $app.QuietUninstallString
       Start-ADTProcess -FilePath "cmd.exe" -ArgumentList "/c `"$uninstallCommand`"" -CreateNoWindow 
       }                                           
   
     if(Get-ADTApplication -Name "Microsoft Power BI Desktop*")
    {
        Uninstall-ADTApplication -Name "Microsoft Power BI Desktop*"  -FilterScript { $_.Publisher -match 'Microsoft Corporation' }
        Start-Sleep -Seconds 5
    }
      

    if(!(Get-ADTApplication -Name "Microsoft Power BI Desktop*"))
    {
        Uninstall-ADTApplication -Name "Microsoft OLE DB Driver*"  -FilterScript { $_.Publisher -match 'Microsoft Corporation' }
        Start-Sleep -Seconds 5
        
        Uninstall-ADTApplication -Name "Power BI Report Builder"  -FilterScript { $_.Publisher -match 'Microsoft Corporation' }
        Start-Sleep -Seconds 5
        
        Uninstall-ADTApplication -Name 'DAX Studio*' -FilterScript {$_.Publisher -eq 'DAX Studio'} -ApplicationType EXE -ArgumentList "/VERYSILENT"
    
        Uninstall-ADTApplication -Name "Tabular Editor*"  -FilterScript { $_.Publisher -match 'Tabular Editor ApS' }
        Start-Sleep -Seconds 5
    }

    ##================================================
    ## MARK: Post-Uninstallation
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Uninstallation tasks here>

    ##==========================
    #<Remove Branding Registry>
    ##==========================  
    
    if(!(Get-ADTApplication -Name "Microsoft Power BI Desktop*"))
    {   
        ##*  Remove files folder
        ##*=========================================================================================================
           Remove-ADTFileFromUserProfiles -Path "AppData\Local\Microsoft\Power BI Report Builder\15.7" -Recurse
           Remove-ADTFileFromUserProfiles -Path "AppData\Local\Microsoft\Power BI Desktop\User.zip"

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