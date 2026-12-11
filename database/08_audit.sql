/* =====================================================================
   08_audit.sql
   SQL Server Audit: database-engine-level audit trail written to files
   that the application logins cannot touch. Complements the app-level
   dbo.AuditLog table and the app's log files.

   Before running: create the folder C:\SQLAudit and give the SQL Server
   service account (e.g. NT Service\MSSQLSERVER or NT Service\MSSQL$SQLEXPRESS)
   Modify permission on it.
   ===================================================================== */
USE master;
GO

IF NOT EXISTS (SELECT 1 FROM sys.server_audits WHERE name = N'ClinicAudit')
    CREATE SERVER AUDIT ClinicAudit
    TO FILE (FILEPATH = N'C:\SQLAudit\', MAXSIZE = 100 MB, MAX_ROLLOVER_FILES = 20, RESERVE_DISK_SPACE = OFF)
    WITH (QUEUE_DELAY = 1000, ON_FAILURE = CONTINUE);
GO

/* Server-level events: logins, permission and role changes, audit tampering */
IF NOT EXISTS (SELECT 1 FROM sys.server_audit_specifications WHERE name = N'ClinicServerAuditSpec')
    CREATE SERVER AUDIT SPECIFICATION ClinicServerAuditSpec
    FOR SERVER AUDIT ClinicAudit
        ADD (FAILED_LOGIN_GROUP),
        ADD (SUCCESSFUL_LOGIN_GROUP),
        ADD (LOGOUT_GROUP),
        ADD (SERVER_ROLE_MEMBER_CHANGE_GROUP),
        ADD (SERVER_PERMISSION_CHANGE_GROUP),
        ADD (SERVER_PRINCIPAL_CHANGE_GROUP),
        ADD (AUDIT_CHANGE_GROUP),
        ADD (BACKUP_RESTORE_GROUP)
    WITH (STATE = ON);
GO

USE ClinicDB;
GO

/* Database-level events: every procedure call, any direct table access,
   schema and permission changes */
IF NOT EXISTS (SELECT 1 FROM sys.database_audit_specifications WHERE name = N'ClinicDbAuditSpec')
    CREATE DATABASE AUDIT SPECIFICATION ClinicDbAuditSpec
    FOR SERVER AUDIT ClinicAudit
        ADD (EXECUTE ON SCHEMA::dbo BY public),
        ADD (SELECT, INSERT, UPDATE, DELETE ON dbo.Patients BY public),
        ADD (SELECT, INSERT, UPDATE, DELETE ON dbo.AppUsers BY public),
        ADD (DELETE, UPDATE ON dbo.AuditLog BY public),
        ADD (DATABASE_ROLE_MEMBER_CHANGE_GROUP),
        ADD (DATABASE_PERMISSION_CHANGE_GROUP),
        ADD (SCHEMA_OBJECT_CHANGE_GROUP),
        ADD (SCHEMA_OBJECT_PERMISSION_CHANGE_GROUP),
        ADD (DATABASE_PRINCIPAL_CHANGE_GROUP)
    WITH (STATE = ON);
GO

USE master;
GO
ALTER SERVER AUDIT ClinicAudit WITH (STATE = ON);
GO

/* Read the audit trail (screenshot this after using the app): */
SELECT TOP 50 event_time, action_id, succeeded, server_principal_name,
       database_principal_name, object_name, statement
FROM sys.fn_get_audit_file(N'C:\SQLAudit\*.sqlaudit', DEFAULT, DEFAULT)
ORDER BY event_time DESC;
GO
