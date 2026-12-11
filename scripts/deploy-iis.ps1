<#
  deploy-iis.ps1  (run in an ELEVATED PowerShell on the Windows Server 2022 VM)
  Creates the IIS site + app pool for ClinicApp with HTTPS and stores the
  database connection strings as app-pool environment variables
  (inside applicationHost.config, outside the web root - never in the repo).

  Prerequisites: IIS installed, .NET 8 Hosting Bundle installed,
  app published to $SitePath (see README section 6).
#>
param(
    [string]$SiteName = 'ClinicApp',
    [string]$SitePath = 'C:\inetpub\ClinicApp',
    [string]$HostName = 'clinic.local',
    [string]$SqlServer = 'localhost'
)
$ErrorActionPreference = 'Stop'
Import-Module WebAdministration

# 1. App pool: No Managed Code (ASP.NET Core runs its own runtime), own identity
if (-not (Test-Path "IIS:\AppPools\$SiteName")) { New-WebAppPool -Name $SiteName | Out-Null }
Set-ItemProperty "IIS:\AppPools\$SiteName" -Name managedRuntimeVersion -Value ''
Set-ItemProperty "IIS:\AppPools\$SiteName" -Name processModel.identityType -Value ApplicationPoolIdentity

# 2. HTTPS certificate (self-signed for the lab; use a CA certificate in production)
$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq "CN=$HostName" } | Select-Object -First 1
if (-not $cert) {
    $cert = New-SelfSignedCertificate -DnsName $HostName, 'localhost' -CertStoreLocation Cert:\LocalMachine\My -NotAfter (Get-Date).AddYears(2)
}

# 3. Site with HTTPS binding only on 443 (plus HTTP 80 that the app redirects to HTTPS)
if (-not (Test-Path "IIS:\Sites\$SiteName")) {
    New-Website -Name $SiteName -PhysicalPath $SitePath -ApplicationPool $SiteName -Port 80 -HostHeader $HostName | Out-Null
    New-WebBinding -Name $SiteName -Protocol https -Port 443 -HostHeader $HostName -SslFlags 1
}
(Get-WebBinding -Name $SiteName -Protocol https).AddSslCertificate($cert.Thumbprint, 'My')

# 4. Folder permissions: app pool identity can read the site and write only to logs
$identity = "IIS AppPool\$SiteName"
New-Item -ItemType Directory -Force -Path "$SitePath\logs" | Out-Null
icacls $SitePath /inheritance:r /grant:r "Administrators:(OI)(CI)F" "SYSTEM:(OI)(CI)F" "${identity}:(OI)(CI)RX" | Out-Null
icacls "$SitePath\logs" /grant:r "${identity}:(OI)(CI)M" | Out-Null

# 5. Connection strings as environment variables of the app pool (secure credential storage)
function Read-Plain($prompt) {
    $s = Read-Host $prompt -AsSecureString
    [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
}
$appcmd = "$env:windir\system32\inetsrv\appcmd.exe"
foreach ($pair in @(@('Auth','clinic_auth'), @('Receptionist','clinic_receptionist'), @('Doctor','clinic_doctor'), @('Admin','clinic_admin'))) {
    $name = $pair[0]; $login = $pair[1]
    $pw = Read-Plain "Password for SQL login $login"
    $cs = "Server=$SqlServer;Database=ClinicDB;User Id=$login;Password=$pw;Encrypt=True;TrustServerCertificate=True;Application Name=ClinicApp"
    & $appcmd set config -section:system.applicationHost/applicationPools "/-[name='$SiteName'].environmentVariables.[name='ConnectionStrings__$name']" /commit:apphost 2>$null | Out-Null
    & $appcmd set config -section:system.applicationHost/applicationPools "/+[name='$SiteName'].environmentVariables.[name='ConnectionStrings__$name',value='$cs']" /commit:apphost | Out-Null
}
& $appcmd set config -section:system.applicationHost/applicationPools "/-[name='$SiteName'].environmentVariables.[name='ASPNETCORE_ENVIRONMENT']" /commit:apphost 2>$null | Out-Null
& $appcmd set config -section:system.applicationHost/applicationPools "/+[name='$SiteName'].environmentVariables.[name='ASPNETCORE_ENVIRONMENT',value='Production']" /commit:apphost | Out-Null

Restart-WebAppPool -Name $SiteName
Write-Host "Done. Add '127.0.0.1  $HostName' to C:\Windows\System32\drivers\etc\hosts and browse https://$HostName"
