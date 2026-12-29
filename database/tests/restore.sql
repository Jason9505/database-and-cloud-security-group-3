USE master;
SET NOCOUNT ON;
DECLARE @f nvarchar(4000)=CONVERT(nvarchar(3000),SERVERPROPERTY('InstanceDefaultBackupPath'))+N'\ClinicDB_Lab_20261224_Cedar.bak',
@d nvarchar(4000)=CONVERT(nvarchar(3000),SERVERPROPERTY('InstanceDefaultDataPath'))+N'ClinicDB_Cedar_20261224.mdf',
@l nvarchar(4000)=CONVERT(nvarchar(3000),SERVERPROPERTY('InstanceDefaultLogPath'))+N'ClinicDB_Cedar_20261224.ldf',
@start datetime2=SYSUTCDATETIME();
IF DB_ID('ClinicDB_Cedar_20261224') IS NOT NULL THROW 50101,'Restore destination already exists',1;
RESTORE DATABASE [ClinicDB_Cedar_20261224] FROM DISK=@f WITH MOVE 'ClinicDB' TO @d, MOVE 'ClinicDB_log' TO @l, CHECKSUM, RECOVERY, RESTRICTED_USER;
SELECT name,state_desc,user_access_desc,is_encrypted,DATEDIFF(second,@start,SYSUTCDATETIME()) AS Seconds FROM sys.databases WHERE name='ClinicDB_Cedar_20261224';
