USE master;
SET NOCOUNT ON;
DECLARE @f nvarchar(4000)=CONVERT(nvarchar(3000),SERVERPROPERTY('InstanceDefaultBackupPath'))+N'\ClinicDB_Lab_20261224_Cedar.bak';
IF EXISTS(SELECT 1 FROM sys.dm_os_file_exists(@f) WHERE file_exists=1) THROW 50100,'Backup path already exists',1;
BACKUP DATABASE [ClinicDB] TO DISK=@f WITH COPY_ONLY, CHECKSUM, COMPRESSION, ENCRYPTION(ALGORITHM=AES_256,SERVER CERTIFICATE=ClinicTDECert);
RESTORE VERIFYONLY FROM DISK=@f WITH CHECKSUM;
SELECT TOP 1 database_name AS [Database],type AS [Type],is_copy_only AS CopyOnly,has_backup_checksums AS Checksums,key_algorithm AS Cipher,compressed_backup_size AS Bytes FROM msdb.dbo.backupset WHERE database_name='ClinicDB' AND is_copy_only=1 ORDER BY backup_set_id DESC;
SELECT CONVERT(varchar(19),SYSUTCDATETIME(),120) AS UTC,'RESTORE VERIFYONLY WITH CHECKSUM' AS [Operation],'Completed' AS [Result];
