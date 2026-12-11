/* =====================================================================
   02_encryption_keys.sql
   Column (cell-level) encryption keys for sensitive personal data.

   Key hierarchy:
     Service Master Key (created by SQL Server, protected by Windows DPAPI)
       -> Database Master Key (DMK) in ClinicDB
         -> Certificate  ClinicDataCert
           -> Symmetric key ClinicDataKey (AES-256)  -> encrypts columns

   Works on ALL editions, including Express.
   CHANGE THE PASSWORD BELOW before running, and keep it somewhere safe
   (e.g. a password manager). Never commit the real password to GitHub.
   ===================================================================== */
USE ClinicDB;
GO

IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = N'##MS_DatabaseMasterKey##')
    CREATE MASTER KEY ENCRYPTION BY PASSWORD = N'CHANGE_ME_Dmk!Str0ngPassw0rd#2026';
GO

IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = N'ClinicDataCert')
    CREATE CERTIFICATE ClinicDataCert
        WITH SUBJECT = N'ClinicDB column encryption certificate',
             EXPIRY_DATE = '2030-12-31';
GO

IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = N'ClinicDataKey')
    CREATE SYMMETRIC KEY ClinicDataKey
        WITH ALGORITHM = AES_256
        ENCRYPTION BY CERTIFICATE ClinicDataCert;
GO

/* Back up the DMK. Without it (or the cert) encrypted columns cannot be
   read after restoring to another server. Store the file OFF the server. */
-- BACKUP MASTER KEY TO FILE = N'C:\SQLKeys\ClinicDB_DMK.key'
--     ENCRYPTION BY PASSWORD = N'CHANGE_ME_KeyBackup!Passw0rd';
-- GO

SELECT name, algorithm_desc, key_length FROM sys.symmetric_keys;
GO
