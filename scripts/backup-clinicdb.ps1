<#
  backup-clinicdb.ps1
  Encrypted, verified backups of ClinicDB with retention.

  - FULL backup (run daily) or LOG backup (run hourly) via -Type
  - Backup ENCRYPTION with AES-256 using the server certificate ClinicBackupCert
    (create it once with -Setup). Encryption/compression need Developer/Standard
    edition; on Express run with -NoEncryption.
  - CHECKSUM + RESTORE VERIFYONLY to prove the file is restorable
  - Deletes backups older than -RetentionDays
  - Writes a log file next to the backups

  Uses Windows authentication (no password in this script).
  Schedule with Task Scheduler, see README section 8.

  Examples:
    .\backup-clinicdb.ps1 -Setup                      # one-time: create backup certificate
    .\backup-clinicdb.ps1 -Type Full
    .\backup-clinicdb.ps1 -Type Log
    .\backup-clinicdb.ps1 -Type Full -NoEncryption    # SQL Server Express
#>
param(
    [ValidateSet('Full','Log')] [string]$Type = 'Full',
    [string]$Server = 'localhost',
    [string]$Database = 'ClinicDB',
    [string]$BackupDir = 'D:\SQLBackups\ClinicDB',
    [int]$RetentionDays = 14,
    [switch]$NoEncryption,
    [switch]$Setup
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
$log = Join-Path $BackupDir 'backup.log'
function Log($m) { $line = "$(Get-Date -Format s)  $m"; Write-Host $line; Add-Content -Path $log -Value $line }
function Sql($q) {
    # -E = Windows auth, -b = fail on error, -C = trust server cert (self-signed), -N = encrypt connection
    & sqlcmd -S $Server -E -b -C -N -Q $q
    if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE)" }
}

if ($Setup) {
    $pw = Read-Host "Password to protect the backup certificate's private key file" -AsSecureString
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($pw))
    Sql @"
USE master;
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name='ClinicBackupCert')
    CREATE CERTIFICATE ClinicBackupCert WITH SUBJECT='ClinicDB backup encryption', EXPIRY_DATE='2030-12-31';
BACKUP CERTIFICATE ClinicBackupCert TO FILE='C:\SQLKeys\ClinicBackupCert.cer'
  WITH PRIVATE KEY (FILE='C:\SQLKeys\ClinicBackupCert.pvk', ENCRYPTION BY PASSWORD='$($plain.Replace("'","''"))');
"@
    Log "Backup certificate created and exported to C:\SQLKeys. Copy these files OFF the server."
    return
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$ext   = if ($Type -eq 'Full') { 'bak' } else { 'trn' }
$file  = Join-Path $BackupDir "$($Database)_$($Type)_$stamp.$ext"
$kind  = if ($Type -eq 'Full') { 'DATABASE' } else { 'LOG' }
$opts  = if ($NoEncryption) { 'CHECKSUM, INIT' }
         else { 'CHECKSUM, INIT, COMPRESSION, ENCRYPTION (ALGORITHM = AES_256, SERVER CERTIFICATE = ClinicBackupCert)' }

try {
    Log "Starting $Type backup of $Database -> $file"
    Sql "BACKUP $kind [$Database] TO DISK = N'$file' WITH $opts, NAME = N'$Database $Type $stamp';"
    Sql "RESTORE VERIFYONLY FROM DISK = N'$file' WITH CHECKSUM;"
    Log "Backup verified OK ($([math]::Round((Get-Item $file).Length/1KB)) KB)"

    Get-ChildItem $BackupDir -File | Where-Object { $_.Extension -in '.bak','.trn' -and $_.LastWriteTime -lt (Get-Date).AddDays(-$RetentionDays) } |
        ForEach-Object { Remove-Item $_.FullName; Log "Removed old backup $($_.Name)" }
}
catch {
    Log "BACKUP FAILED: $_"
    exit 1
}
