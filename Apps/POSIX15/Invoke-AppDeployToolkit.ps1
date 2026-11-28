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
    AppLang = 'DE'
    AppRevision = '01'
    AppSuccessExitCodes = @(0)
    AppRebootExitCodes = @(1641, 3010)
    AppProcessesToClose = @('')
    AppScriptVersion = '1.0.0'
    AppScriptDate = '###DATETIME###'
    AppScriptAuthor = 'IntuneAppFactory'
    RequireAdmin = $true
    APPID_Short = ""
	InstallerName = '###SETUPFILENAME###'
    AppID = '###APPID###'
    FamilyID = 'FAM6359'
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
        
    $TargetInf      = 'PRISMAdriver_PDF.inf'
    $TargetCatalog  = 'prismadriver_pdf.cat'
    $NewDriverPath  = "$($adtSession.DirFiles)\PRISMAdriver_PDF\PRISMAdriver_PDF.inf"

    # Getting source driver version
    $DriverVerLine = Get-Content $NewDriverPath |
        Where-Object { $_ -match '^DriverVer\s*=' } |
        Select-Object -First 1  

    if (-not $DriverVerLine) {
        throw "DriverVer entry not found in [$NewDriverPath]"
    }   

    if ($DriverVerLine -match '^DriverVer\s*=\s*[^,]+,\s*(.+)$') {
        try {
            $TargetVersion = [Version]$Matches[1].Trim()
        }
        catch {
            throw "Unable to parse version from DriverVer line: [$DriverVerLine]"
        }
    }
    else {
        throw "Unexpected DriverVer format: [$DriverVerLine]"
    }

    $Drivers = Get-WindowsDriver -Online -All -ErrorAction SilentlyContinue |
        Where-Object {
            $_.ProviderName -eq 'Canon Production Printing' -and
            $_.ClassName    -eq 'Printer'
        }

    $InfFound            = $false
    $MatchingCatalog     = $false
    $MatchingVersion     = $false
    $HigherVersionFound  = $false
    $ExactMatchFound     = $false

    $LowerVersionDrivers = @()
    foreach ($drv in @($Drivers)) {

        $InfName = Split-Path $drv.OriginalFileName -Leaf
        if ($InfName -ne $TargetInf) { continue }

        $InfFound = $true
        $Version  = [Version]$drv.Version

        # Read CatalogFile from INF
        $InfPath = "C:\Windows\INF\$($drv.Driver)"
        if (-not (Test-Path $InfPath)) { continue }

        $CatalogFile = Get-Content $InfPath |
            Where-Object { $_ -match '^CatalogFile.*=' } |
            ForEach-Object { ($_ -split '=')[1].Trim() }

        if ($CatalogFile -ieq $TargetCatalog) {
            $MatchingCatalog = $true
        }

        if ($Version -eq $TargetVersion) {
            $MatchingVersion = $true
        }
        elseif ($Version -lt $TargetVersion) {
            $LowerVersionDrivers += $drv
        }

        if ($Version -gt $TargetVersion) {
            $HigherVersionFound = $true
        }

        if ($CatalogFile -ieq $TargetCatalog -and $Version -eq $TargetVersion) 
        {
            $ExactMatchFound = $true
        }
    }

    ## Setting ARP details
    function Set-POSIX15ARP {
        Copy-ADTFile -Path "$($adtSession.DirFiles)\POSIX15_Icon.ico" -Destination "$envProgramData\$($adtSession.FamilyID)_$($adtSession.AppVendor)_$($adtSession.AppName)\"
        $ARPKey = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)"
        Set-ADTRegistryKey -Key $ARPKey -Name 'DisplayName' -Value "$($adtSession.AppVendor) $($adtSession.AppName)" -Type String
        Set-ADTRegistryKey -Key $ARPKey -Name 'DisplayVersion' -Value $adtSession.AppVersion -Type String
        Set-ADTRegistryKey -Key $ARPKey -Name 'Publisher' -Value $adtSession.AppVendor -Type String
        Set-ADTRegistryKey -Key $ARPKey -Name 'UninstallString' -Value 'Invoke-AppDeployToolkit.exe Uninstall' -Type String
        Set-ADTRegistryKey -Key $ARPKey -Name 'NoModify' -Value 1 -Type DWord
        Set-ADTRegistryKey -Key $ARPKey -Name 'NoRemove' -Value 1 -Type DWord
        Set-ADTRegistryKey -Key $ARPKey -Name 'NoRepair' -Value 0 -Type DWord
        Set-ADTRegistryKey -Key $ARPKey -Name 'DisplayIcon' -Value "$envProgramData\$($adtSession.FamilyID)_$($adtSession.AppVendor)_$($adtSession.AppName)\POSIX15_Icon.ico" -Type String
    }

     # ---------------------------------------------------
    # SCENARIO 1:
    # INF same, Version same, Catalog different
    # ---------------------------------------------------
    if ($InfFound -and $MatchingVersion -and -not $MatchingCatalog) {
        Write-ADTLogEntry -Message "INF and version match but catalog differs. Installing $($adtSession.AppVendor) $($adtSession.AppName) driver."

        $Install = Start-ADTProcess -FilePath "$envWinDir\System32\pnputil.exe" -ArgumentList "/add-driver $NewDriverPath /install" -WindowStyle 'Hidden' -PassThru
        if($Install.ExitCode -eq "0")
        {
            Set-POSIX15ARP
        }
    }

    # ---------------------------------------------------
    # SCENARIO 2:
    # INF + Catalog same, Version lower
    # ---------------------------------------------------
    elseif ($LowerVersionDrivers.Count -gt 0 -and $MatchingCatalog) {

        Write-ADTLogEntry -Message "Older version detected. Removing old driver and installing updated version."
        

        foreach ($oldDrv in $LowerVersionDrivers) {
            
            Write-ADTLogEntry -Message "Driver path [$($oldDrv.OriginalFileName)]"
            
            Start-ADTProcess -FilePath "$envWinDir\System32\pnputil.exe" -ArgumentList "/delete-driver `"$($oldDrv.Driver)`" /uninstall /force" -WindowStyle Hidden
        }

        $Install = Start-ADTProcess -FilePath "$envWinDir\System32\pnputil.exe" -ArgumentList "/add-driver $NewDriverPath /install" -WindowStyle 'Hidden' -PassThru
        if($Install.ExitCode -eq "0")
        {
            Set-POSIX15ARP        
        }
    }

    # ---------------------------------------------------
    # SCENARIO 3:
    # INF not present at all
    # ---------------------------------------------------
    elseif (-not $InfFound) {

        Write-ADTLogEntry -Message "Driver not found. Installing $($adtSession.AppVendor) $($adtSession.AppName) driver."

        $Install = Start-ADTProcess -FilePath "$envWinDir\System32\pnputil.exe" -ArgumentList "/add-driver $NewDriverPath /install" -WindowStyle 'Hidden' -PassThru
        if($Install.ExitCode -eq "0")
        {
            Set-POSIX15ARP    
        }
    }

    # ---------------------------------------------------
    # SCENARIO 4:
    # Higher Version found
    # ---------------------------------------------------

    elseif ($HigherVersionFound) {
        Write-ADTLogEntry -Message "Installed driver version is newer than package version. Skipping installation."
    }


    # ---------------------------------------------------
    # SCENARIO 5:
    # INF + Catalog + Version all match
    # ---------------------------------------------------
    elseif ($ExactMatchFound) 
    {
        Write-ADTLogEntry -Message "INF, catalog, and version match. Skipping installation."
        Set-POSIX15ARP
    }


    ##================================================
    ## MARK: Post-Install
    ##================================================
    $adtSession.InstallPhase = "Post-$($adtSession.DeploymentType)"

    ## <Perform Post-Installation tasks here>
     $ARPs = Get-ADTApplication -Name "$($adtSession.AppVendor) $($adtSession.AppName)"
     if ([version]$ARPs.DisplayVersion -ge [version]$($adtSession.AppVersion))

      {
        ##All user's configuration will be handled only with this if condition
        If($Platform -eq "RAPPS"){
        }
        else
        {
        }

        ##Adding Driver
        if (-not (Get-PrinterDriver -Name "PRISMAsync Remote Printer Driver PDF" -ErrorAction SilentlyContinue))
        {
            Add-PrinterDriver -Name "PRISMAsync Remote Printer Driver PDF"
        }
        
        ##Adding Port
        if (-not (Get-PrinterPort -Name "poseinzelblatt1.muc.allianz" -ErrorAction SilentlyContinue))
        {
            Add-PrinterPort -Name "poseinzelblatt1.muc.allianz" -PrinterHostAddress "poseinzelblatt1.muc.allianz"
        }
        
        ##Adding Printer
        if (-not (Get-Printer -Name "POS_IX15" -ErrorAction SilentlyContinue))
        {
            Add-Printer -Name "POS_IX15" -DriverName "PRISMAsync Remote Printer Driver PDF" -PortName "poseinzelblatt1.muc.allianz"
        }

        ##Adding Printer Permissions
        $PrinterName = "POS_IX15"

        # Built-in Users group SID
        $SID = New-Object System.Security.Principal.SecurityIdentifier("S-1-5-32-545")
        
        $Printer = Get-Printer -Name $PrinterName -Full
        
        $SD = New-Object System.Security.AccessControl.CommonSecurityDescriptor(
            $true,
            $false,
            $Printer.PermissionSDDL
        )
        
        # 1. Print (131080) -bor Manage Printers (983052) = 983068
        $PrinterAccessMask = 131080 -bor 983052
        
        $SD.DiscretionaryAcl.AddAccess(
            [System.Security.AccessControl.AccessControlType]::Allow,
            $SID,
            $PrinterAccessMask,
            [System.Security.AccessControl.InheritanceFlags]::None,
            [System.Security.AccessControl.PropagationFlags]::None
        )
        
        # 2. Manage Documents (983088) requires ObjectInherit + InheritOnly
        $DocumentAccessMask = 983088
        
        $SD.DiscretionaryAcl.AddAccess(
            [System.Security.AccessControl.AccessControlType]::Allow,
            $SID,
            $DocumentAccessMask,
            [System.Security.AccessControl.InheritanceFlags]::ObjectInherit,
            [System.Security.AccessControl.PropagationFlags]::InheritOnly
        )
        
        Set-Printer -Name $PrinterName -PermissionSDDL $SD.GetSddlForm('All')
        


        Branding-Key -Action "Create"
        If($Platform -eq "RAPPS"){ Set-ADTRegistryKey -Key "HKEY_LOCAL_MACHINE\SOFTWARE\AllianzPackages\$($adtSession.AppVendor)_$($adtSession.AppName)_PKG" -Name "Platform" -Value "AMC & AVC & RAPPS" -Type String }
    }
    else
    {
        Write-ADTLogEntry -Message "POSIX15 app not found, skipping Branding creation"
    }
    ## Display a message at the end of the install.
    #Show-ADTInstallationPrompt -Message "$($adtSession.AppVendor) $($adtSession.AppName) $($adtSession.AppVersion) application is installed in your device. Kindly save all your work and reboot your device for complete installation." -ButtonRightText 'OK' -Icon Information -NoWait -Timeout 30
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
    
    $TargetInf      = 'PRISMAdriver_PDF.inf'
    $TargetCatalog  = 'prismadriver_pdf.cat'
    $Drivers = Get-WindowsDriver -Online -All -ErrorAction SilentlyContinue |
        Where-Object {
            $_.ProviderName -eq 'Canon Production Printing' -and
            $_.ClassName    -eq 'Printer'
        }

    foreach ($drv in @($Drivers)) {

        # Check INF name
        $InfName = Split-Path $drv.OriginalFileName -Leaf
        if ($InfName -ne $TargetInf) {
            continue
        }

        # Resolve actual INF file path
        $InfPath = "C:\Windows\INF\$($drv.Driver)"
        if (-not (Test-Path $InfPath)) {
            continue
        }

        # Read CatalogFile from INF
        $CatalogFile = Get-Content $InfPath |
            Where-Object { $_ -match '^CatalogFile.*=' } |
            ForEach-Object { ($_ -split '=')[1].Trim() }

        # Uninstall ONLY if catalog matches and POSIX15 do not exist
        if ($CatalogFile -ieq $TargetCatalog) {

            Write-ADTLogEntry -Message "Uninstalling driver with INF=$InfName and Catalog=$CatalogFile"
            Write-ADTLogEntry -Message "Driver path [$($drv.OriginalFileName)]"
           
            # Remove Printer
            if (Get-Printer -Name "POS_IX15" -ErrorAction SilentlyContinue) {
                Remove-Printer -Name "POS_IX15"
            }

            # Remove Printer Port
            try
            {
                Remove-PrinterPort -Name "poseinzelblatt1.muc.allianz" -ErrorAction Stop
            }
            catch
            {
                Write-ADTLogEntry -Message "Port removal skipped: $($_.Exception.Message)"
            }


            $POSIX25Printer = Get-Printer -Name "POS_IX25*" -ErrorAction SilentlyContinue

            if (-not $POSIX25Printer)
            {
                try
                {
                    Remove-PrinterDriver -Name "PRISMAsync Remote Printer Driver PDF" -ErrorAction SilentlyContinue

                    $spooler = Get-Service -Name Spooler
    
                    if ($spooler.Status -eq 'Running') {
                        Write-ADTLogEntry "Print Spooler is already running. No action needed."
                    }
                    else {
                        $startMode = (Get-WmiObject -Class Win32_Service -Filter "Name='Spooler'").StartMode
                    
                        if ($startMode -eq 'Disabled') {
                            Write-ADTLogEntry "Print Spooler is disabled. Changing to Manual..."
                            Set-Service -Name Spooler -StartupType Manual 
                        }
                    
                        Write-ADTLogEntry "Starting Print Spooler service..."
                        Start-Service -Name Spooler 
                    
                        Write-ADTLogEntry "Setting Print Spooler startup type to Automatic..."
                        Set-Service -Name Spooler -StartupType Automatic
                    }

                    Start-Sleep -Seconds 5
            
                    $Uninstall = Start-ADTProcess -FilePath "$envWinDir\System32\pnputil.exe" -ArgumentList "/delete-driver `"$($drv.OriginalFileName)`" /uninstall /force" -WindowStyle Hidden -PassThru
            
                    $DriverRemoved = ($Uninstall.ExitCode -eq 0)
                }
                catch
                {
                    $DriverRemoved = $false
                }
            }
            else
            {
                Write-ADTLogEntry "POS_IX25 exists. Skipping driver removal."
                $DriverRemoved = $true
            }
            
            if ($DriverRemoved)
            {
                Remove-ADTRegistryKey -Key "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$($adtSession.AppVendor)_$($adtSession.AppName)" -ErrorAction SilentlyContinue
            
                Remove-ADTFolder -Path "$env:ProgramData\$($adtSession.FamilyID)_$($adtSession.AppVendor)_$($adtSession.AppName)" -ErrorAction SilentlyContinue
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
      if(Get-ADTApplication -Name "$($adtSession.AppVendor) $($adtSession.AppName)") 
    {   
        Write-ADTLogEntry -Message "$($adtSession.AppVendor) $($adtSession.AppName) app found, skipping Branding deletion."
    }
    else{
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