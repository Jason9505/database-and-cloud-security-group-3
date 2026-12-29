USE master;
SET NOCOUNT ON;
DBCC CHECKDB ('ClinicDB_Cedar_20261224') WITH NO_INFOMSGS, ALL_ERRORMSGS, MAXDOP=1;
SELECT CONVERT(varchar(19),SYSUTCDATETIME(),120) AS UTC, 'DBCC CHECKDB' AS [Operation], 'Completed' AS [Result];
SELECT 'Source' AS Sample, COUNT(*) AS Patients, (SELECT COUNT(*) FROM ClinicDB.dbo.AppUsers) AS Staff,(SELECT COUNT(*) FROM ClinicDB.dbo.AuditLog) AS Events FROM ClinicDB.dbo.Patients
UNION ALL SELECT 'Restored', COUNT(*),(SELECT COUNT(*) FROM ClinicDB_Cedar_20261224.dbo.AppUsers),(SELECT COUNT(*) FROM ClinicDB_Cedar_20261224.dbo.AuditLog) FROM ClinicDB_Cedar_20261224.dbo.Patients;
SELECT (SELECT COUNT(*) FROM (SELECT * FROM ClinicDB.dbo.Patients EXCEPT SELECT * FROM ClinicDB_Cedar_20261224.dbo.Patients) a) AS SourceOnly,
(SELECT COUNT(*) FROM (SELECT * FROM ClinicDB_Cedar_20261224.dbo.Patients EXCEPT SELECT * FROM ClinicDB.dbo.Patients) b) AS RestoredOnly;
SELECT TOP 1 CAST(Action AS varchar(16)) AS Action,CAST(DbLogin AS varchar(20)) AS DbLogin FROM ClinicDB_Cedar_20261224.dbo.AuditLog WHERE DbLogin='clinic_receptionist' AND Action='ACCESS_DENIED' ORDER BY AuditId DESC;
