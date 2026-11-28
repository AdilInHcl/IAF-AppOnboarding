function Check-WSL2Prerequisites {
    $prerequisitesMet = $true

    # Check if the system is running Windows 11 Pro or higher
    function Check-WindowsEdition {
        $osVersion = [System.Environment]::OSVersion.Version
        $edition = (Get-WmiObject -Class Win32_OperatingSystem).Caption
        $isWindows11ProOrHigher = $osVersion.Major -ge 10 -and $osVersion.Build -ge 22000 -and ($edition -match "Pro|Enterprise|Education")
        
        if ($isWindows11ProOrHigher) {
            Write-Output "Windows edition check: PASSED"
        } else {
            Write-Output "Windows edition check: FAILED. You need Windows 11 Pro or higher."
            $global:prerequisitesMet = $false
        }
    }

    # Check if Virtual Machine Platform is enabled
    function Check-VirtualMachinePlatform {
        $feature = Get-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform
        if ($feature.State -eq 'Enabled') {
            Write-Output "Virtual Machine Platform check: PASSED"
        } else {
            Write-Output "Virtual Machine Platform check: FAILED. Feature not enabled."
            $global:prerequisitesMet = $false
        }
    }

    # Check if WSL is enabled
    function Check-WSLFeature {
        $feature = Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux
        if ($feature.State -eq 'Enabled') {
            Write-Output "WSL feature check: PASSED"
        } else {
            Write-Output "WSL feature check: FAILED. Feature not enabled."
            $global:prerequisitesMet = $false
        }
    }

    # Check if virtualization is enabled in BIOS/UEFI
    function Check-VirtualizationSupport {
        try {
            $vmSupported = (Get-WmiObject -Class Win32_Processor).VirtualizationFirmwareEnabled
            if ($vmSupported) {
                Write-Output "Virtualization support check: PASSED"
            } else {
                Write-Output "Virtualization support check: FAILED. Virtualization might not be enabled in BIOS/UEFI."
                $global:prerequisitesMet = $false
            }
        }
        catch {
            Write-Error "Failed to check virtualization support. Error: $_"
            $global:prerequisitesMet = $false
        }
    }

    Write-Output "Checking WSL2 prerequisites..."

    Check-WindowsEdition
    Check-VirtualMachinePlatform
    Check-WSLFeature
    Check-VirtualizationSupport

    Write-Output "WSL2 prerequisite check completed."

    return $prerequisitesMet
}

function Enable-WSL2 {
    if (Check-WSL2Prerequisites) {
        Write-Output "Prerequisites met. Enabling WSL2..."

        try {
            # Enable the Windows Subsystem for Linux feature
            Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux -NoRestart -ErrorAction Stop

            # Enable the Virtual Machine Platform feature
            Enable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform -NoRestart -ErrorAction Stop

            # Set WSL2 as the default version
            wsl --set-default-version 2 -ErrorAction Stop

            Write-Output "WSL2 has been successfully enabled and configured."

            # Prompt the user to restart if necessary
            if (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\SessionsPending") {
                Write-Output "A restart is required to complete the installation. Please restart your computer."
            }
            else {
                Write-Output "No restart is required."
            }
        }
        catch {
            Write-Error "Failed to enable WSL2. Error: $_"
        }
    } else {
        Write-Output "Prerequisites not met. WSL2 installation aborted."
    }
}

# Run the function to enable WSL2
Enable-WSL2
#########Enable Allow trusted App#######################
try {
    Set-ItemProperty -Path HKLM:\SOFTWARE\Policies\Microsoft\Windows\Appx -Name AllowAllTrustedApps -Value 1 -Force -ErrorAction Stop
    Write-Host "Registry key updated successfully."
} catch {
    Write-Host "Failed to update registry key. Error: $_"
    
}
#######Deploy WSL 2.2.4.0 on the device##############
#Start-Process Msiexec -ArgumentList "/i ""$PSSCriptRoot\wsl.2.6.2.0.x64.msi"" /qn /L*v C:\ProgramData\AZMDM\AppLogs\WSL.log"
#######Task Scheduler################################
$taskName ="AMC_WSLUpdate"
#Create the Event source
if (!([System.Diagnostics.EventLog]::SourceExists("AMC_WSLUpdate") -eq $True)) {
    Write-Output 'Creating Event Source'
    New-EventLog -LogName AMC -Source 'AMC_WSLUpdate'

 }

$taskxml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Date>2024-10-01T16:49:12.0986971</Date>
    <Author>AMC Intune</Author>
    <URI>\Microsoft\WSL Update</URI>
  </RegistrationInfo>
  <Triggers>
    <CalendarTrigger>
      <StartBoundary>2024-10-01T15:00:00+05:30</StartBoundary>
      <Enabled>true</Enabled>
      <ScheduleByWeek>
        <DaysOfWeek>
          <Monday />
          <Tuesday />
          <Wednesday />
          <Thursday />
          <Friday />
        </DaysOfWeek>
        <WeeksInterval>1</WeeksInterval>
      </ScheduleByWeek>
    </CalendarTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>S-1-5-18</UserId>
      <RunLevel>HighestAvailable</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <IdleSettings>
      <StopOnIdleEnd>true</StopOnIdleEnd>
      <RestartOnIdle>false</RestartOnIdle>
    </IdleSettings>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <RunOnlyIfIdle>false</RunOnlyIfIdle>
    <WakeToRun>false</WakeToRun>
    <ExecutionTimeLimit>PT1H</ExecutionTimeLimit>
    <Priority>7</Priority>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>wsl.exe</Command>
      <Arguments>--update</Arguments>
      <WorkingDirectory>C:\Windows\System32</WorkingDirectory>
    </Exec>
  </Actions>
</Task>
"@
$taskxml | Out-File -FilePath 'C:\ProgramData\AzMdm\Scripts\WSLUpdate.xml' -Force

Register-ScheduledTask -TaskName $taskName -Xml (Get-Content 'C:\ProgramData\AzMdm\Scripts\WSLUpdate.xml' |Out-String ) -Force

Write-EventLog -LogName "AMC" -Source 'AMC_WSLUpdate' -EventID 085 -EntryType Information -Message "Successfully Created the Task" -Category 1 -RawData 10,20


