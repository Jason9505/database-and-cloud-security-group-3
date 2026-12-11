/* Restore test: restores the latest full backup as ClinicDB_RestoreTest
   to prove backups are usable (screenshot for the report), then drops it.
   Edit the file path first. If restoring on ANOTHER server, first restore
   the TDE + backup certificates there:
     CREATE CERTIFICATE ClinicTDECert FROM FILE='C:\SQLKeys\ClinicTDECert.cer'
       WITH PRIVATE KEY (FILE='C:\SQLKeys\ClinicTDECert.pvk', DECRYPTION BY PASSWORD='...'); */
USE master;
GO
RESTORE FILELISTONLY FROM DISK = N'D:\SQLBackups\ClinicDB\ClinicDB_Full_YYYYMMDD_HHMMSS.bak';
GO
RESTORE DATABASE ClinicDB_RestoreTest
FROM DISK = N'D:\SQLBackups\ClinicDB\ClinicDB_Full_YYYYMMDD_HHMMSS.bak'
WITH MOVE N'ClinicDB'     TO N'D:\SQLData\ClinicDB_RestoreTest.mdf',
     MOVE N'ClinicDB_log' TO N'D:\SQLData\ClinicDB_RestoreTest_log.ldf',
     CHECKSUM, RECOVERY, STATS = 10;
GO
SELECT COUNT(*) AS patients_in_restored_copy FROM ClinicDB_RestoreTest.dbo.Patients;
GO
DROP DATABASE ClinicDB_RestoreTest;
GO
