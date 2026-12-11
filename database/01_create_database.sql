/* =====================================================================
   01_create_database.sql
   Creates the ClinicDB database.
   Run as a sysadmin (e.g. your Windows admin account in SSMS).
   ===================================================================== */
USE master;
GO

IF DB_ID(N'ClinicDB') IS NULL
BEGIN
    CREATE DATABASE ClinicDB;
END
GO

-- FULL recovery model so we can take transaction log backups
-- (point-in-time recovery, see scripts/backup-clinicdb.ps1)
ALTER DATABASE ClinicDB SET RECOVERY FULL;
GO

-- Do not allow anyone to accidentally make this DB trustworthy
-- (TRUSTWORTHY ON is a known privilege-escalation path).
ALTER DATABASE ClinicDB SET TRUSTWORTHY OFF;
GO

PRINT 'ClinicDB created.';
GO
