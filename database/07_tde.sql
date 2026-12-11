/* =====================================================================
   07_tde.sql
   Transparent Data Encryption (TDE): encrypts the whole database files
   (.mdf/.ldf) and backups at rest.

   EDITION NOTE: TDE needs SQL Server Developer, Standard (2019+) or
   Enterprise. It is NOT available in Express. If you must use Express,
   skip this script: the column encryption from 02/04 still protects the
   sensitive columns at rest.

   CHANGE THE PASSWORDS and back up the certificate to a safe place
   OFF the server. Without the certificate backup you cannot restore the
   database anywhere else.
   ===================================================================== */
USE master;
GO

IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = N'##MS_DatabaseMasterKey##')
    CREATE MASTER KEY ENCRYPTION BY PASSWORD = N'CHANGE_ME_MasterDmk!2026#Strong';
GO

IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = N'ClinicTDECert')
    CREATE CERTIFICATE ClinicTDECert WITH SUBJECT = N'ClinicDB TDE certificate', EXPIRY_DATE = '2030-12-31';
GO

-- Back up the TDE certificate + private key (create C:\SQLKeys first and
-- restrict its NTFS permissions to Administrators and the SQL service account)
BACKUP CERTIFICATE ClinicTDECert
    TO FILE = N'C:\SQLKeys\ClinicTDECert.cer'
    WITH PRIVATE KEY (FILE = N'C:\SQLKeys\ClinicTDECert.pvk',
                      ENCRYPTION BY PASSWORD = N'CHANGE_ME_CertBackup!2026#Strong');
GO

USE ClinicDB;
GO

IF NOT EXISTS (SELECT 1 FROM sys.dm_database_encryption_keys WHERE database_id = DB_ID(N'ClinicDB'))
    CREATE DATABASE ENCRYPTION KEY
        WITH ALGORITHM = AES_256
        ENCRYPTION BY SERVER CERTIFICATE ClinicTDECert;
GO

ALTER DATABASE ClinicDB SET ENCRYPTION ON;
GO

/* Verify (screenshot): encryption_state 3 = encrypted */
SELECT DB_NAME(database_id) AS database_name, encryption_state,
       CASE encryption_state WHEN 2 THEN 'Encryption in progress'
                             WHEN 3 THEN 'Encrypted' ELSE 'Other' END AS state_desc,
       key_algorithm, key_length, percent_complete
FROM sys.dm_database_encryption_keys;
GO
