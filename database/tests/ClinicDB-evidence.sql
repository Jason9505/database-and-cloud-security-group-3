-- Run in SSMS on MyServer with an authorized administrator account.
-- Read-only. Each result set corresponds to an evidence item in the report.
-- Missing rows or insufficient visibility are inconclusive. Do not grant the app extra rights.
USE [ClinicDB];
GO
IF DB_NAME() <> N'ClinicDB' THROW 50001, 'Select ClinicDB first.', 1;
SELECT SYSUTCDATETIME() AS captured_utc, DB_NAME() AS db_name,
 SERVERPROPERTY('ProductVersion') AS sql_version, SERVERPROPERTY('Edition') AS edition,
 (SELECT COUNT_BIG(*) FROM dbo.Patients) AS patient_count;

-- E1. Capture after each UI step. No patient names, identifiers or free text.
SELECT TOP (12) AuditId, EventTimeUtc, Action, DbLogin
FROM dbo.AuditLog ORDER BY AuditId DESC;

-- E2. Explicit grants and denials. Additional inherited rights require separate review.
SELECT r.name AS db_role, m.name AS member_name, p.state_desc, p.permission_name,
 CASE p.class WHEN 1 THEN OBJECT_NAME(p.major_id) WHEN 3 THEN SCHEMA_NAME(p.major_id)
 ELSE p.class_desc END AS target_name
FROM sys.database_role_members rm
JOIN sys.database_principals r ON rm.role_principal_id=r.principal_id
JOIN sys.database_principals m ON rm.member_principal_id=m.principal_id
LEFT JOIN sys.database_permissions p ON p.grantee_principal_id=r.principal_id
WHERE m.name LIKE 'clinic[_]%' ORDER BY 1,2,3,5;

-- E3. State 3 means encrypted. Ciphertext lengths alone do not prove encryption.
SELECT d.name, d.is_encrypted, k.encryption_state, k.key_algorithm, k.key_length
FROM sys.databases d LEFT JOIN sys.dm_database_encryption_keys k ON d.database_id=k.database_id
WHERE d.database_id=DB_ID();
SELECT name, algorithm_desc, key_length FROM sys.symmetric_keys WHERE name NOT LIKE '##%';
SELECT COUNT_BIG(*) AS rows_total, COUNT_BIG(ICNumberEnc) AS stored_ic,
 COUNT_BIG(ClinicalNotesEnc) AS stored_notes, MAX(DATALENGTH(ICNumberEnc)) AS max_ic_bytes
FROM dbo.Patients;

-- E4. Open the application immediately before checking pooled connections.
SELECT s.login_name, c.net_transport, c.encrypt_option, COUNT(*) AS connections
FROM sys.dm_exec_connections c JOIN sys.dm_exec_sessions s ON c.session_id=s.session_id
WHERE s.login_name LIKE 'clinic[_]%' GROUP BY s.login_name,c.net_transport,c.encrypt_option;

-- E5. Compare audit status with configured specifications.
SELECT name, status_desc FROM sys.dm_server_audit_status WHERE name=N'ClinicAudit';
SELECT name, is_state_enabled FROM sys.server_audit_specifications WHERE name=N'ClinicServerAuditSpec'
UNION ALL SELECT name, is_state_enabled FROM sys.database_audit_specifications WHERE name=N'ClinicDbAuditSpec';
SELECT name, is_disabled FROM sys.triggers WHERE parent_id=OBJECT_ID(N'dbo.AuditLog');

-- E6. History is evidence of backup jobs, not successful recovery.
SELECT TOP (8) backup_finish_date, type, has_backup_checksums, key_algorithm, is_damaged
FROM msdb.dbo.backupset WHERE database_name=DB_NAME() ORDER BY backup_finish_date DESC;
GO
