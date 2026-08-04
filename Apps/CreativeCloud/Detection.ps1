$SoftwareName = "Creative Cloud" 
$Version = "###VERSION###"
$RegistryPaths = @(
    "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
)


foreach ($Path in $RegistryPaths) {
    $InstalledSoftware = Get-ItemProperty -Path $Path -ErrorAction SilentlyContinue | Where-Object {
        $_.DisplayName -like "*$SoftwareName"
       
    }   
}
if($InstalledSoftware){
$versionInstalled = $InstalledSoftware.DisplayVersion
$versionsplit = $versionInstalled.Split(".")
if($versionsplit.Count -ge 5){
    $versiontrimmed = "$($versionsplit[0]).$($versionsplit[1]).$($versionsplit[2]).$($versionsplit[3])"
}else{
    $versiontrimmed = $InstalledSoftware.DisplayVersion 
}

 If ([version]$versiontrimmed -ge [version]$Version){
    Write-Output "Higher version Application already installed, Skipping installation"
    Exit 0
   }
 else{
    Write-Output "Proceeding with Installation"
    Exit 1
   }
   }else{
        Write-Output "Proceeding with Installation"
        Exit 1
   }