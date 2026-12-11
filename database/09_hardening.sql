/* =====================================================================
   09_hardening.sql
   Server hardening. Run as sysadmin AFTER you have confirmed that your
   own Windows admin account can log in (it is a sysadmin).
   ===================================================================== */
USE master;
GO

-- 1. Disable and rename the well-known 'sa' account (brute-force target)
ALTER LOGIN sa DISABLE;
GO
IF SUSER_ID(N'sa') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'clinic_sa_disabled')
    ALTER LOGIN sa WITH NAME = clinic_sa_disabled;
GO

-- 2. Turn off risky surface-area features
EXEC sp_configure 'show advanced options', 1; RECONFIGURE;
EXEC sp_configure 'xp_cmdshell', 0;                  RECONFIGURE;
EXEC sp_configure 'Ole Automation Procedures', 0;    RECONFIGURE;
EXEC sp_configure 'Ad Hoc Distributed Queries', 0;   RECONFIGURE;
EXEC sp_configure 'clr enabled', 0;                  RECONFIGURE;
EXEC sp_configure 'remote access', 0;                RECONFIGURE;
EXEC sp_configure 'show advanced options', 0;        RECONFIGURE;
GO

-- 3. Remove guest access from the application database
USE ClinicDB;
GO
REVOKE CONNECT FROM guest;
GO

-- 4. Revoke default PUBLIC permissions that are not needed
USE master;
GO
REVOKE VIEW ANY DATABASE FROM public;
GO

/* Also do these in SQL Server Configuration Manager (see README):
   - Protocols for MSSQLSERVER > Force Encryption = Yes (TLS for all connections)
   - Disable Named Pipes if not used; keep TCP only on localhost
   - Run the service under its default virtual account (NT Service\...),
     never as LocalSystem or a domain admin
   And keep SQL Server patched with the latest Cumulative Update. */

SELECT @@VERSION AS sql_server_version;   -- screenshot to show patch level
GO
