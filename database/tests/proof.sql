SELECT CONVERT(varchar(19),SYSUTCDATETIME(),120) AS UTC, DB_NAME() AS DB, CAST(SERVERPROPERTY('ProductVersion') AS varchar(25)) AS Build, CAST(SERVERPROPERTY('Edition') AS varchar(60)) AS Edition;
SELECT DB_NAME(database_id) AS DB,encryption_state AS TDE_state,key_algorithm,key_length FROM sys.dm_database_encryption_keys WHERE database_id=DB_ID();
SELECT PatientId,ICLast4, DATALENGTH(ICNumberEnc) AS IC_bytes, DATALENGTH(PhoneEnc) AS Phone_bytes, DATALENGTH(AddressEnc) AS Address_bytes FROM dbo.Patients WHERE FullName IN ('Clinic QA Cedar Alpha','Clinic QA Cedar Bravo');
SELECT s.login_name,c.net_transport,c.encrypt_option FROM sys.dm_exec_connections c JOIN sys.dm_exec_sessions s ON c.session_id=s.session_id WHERE s.login_name LIKE 'clinic[_]%';
SELECT name,status_desc FROM sys.dm_server_audit_status WHERE name='ClinicAudit';
SELECT name,is_state_enabled FROM sys.server_audit_specifications WHERE name='ClinicServerAuditSpec' UNION ALL SELECT name,is_state_enabled FROM sys.database_audit_specifications WHERE name='ClinicDbAuditSpec';
SELECT name,is_disabled FROM sys.triggers WHERE parent_id=OBJECT_ID('dbo.AuditLog');
SELECT TOP 10 AuditId,CONVERT(varchar(19),EventTimeUtc,120) AS UTC,Action,DbLogin FROM dbo.AuditLog ORDER BY AuditId DESC;
SELECT TOP 3 backup_finish_date,type,has_backup_checksums,key_algorithm,is_damaged FROM msdb.dbo.backupset WHERE database_name=DB_NAME() ORDER BY backup_finish_date DESC;
