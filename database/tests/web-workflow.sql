-- Read-only checks for the web test on 30 December 2026 (Malaysia).
-- Run using an authorised DBA account. Dates in AuditLog use UTC.
USE ClinicDB;
SET NOCOUNT ON;
SELECT COUNT(*) AS Total,
       COUNT(CASE WHEN FullName = N'Web Trial Baseline' THEN 1 END) AS Baseline,
       COUNT(CASE WHEN FullName = N'Web Trial Alpha' THEN 1 END) AS Alpha,
       COUNT(CASE WHEN FullName = N'Web Trial Bravo' THEN 1 END) AS Bravo
FROM dbo.Patients;

SELECT AuditId, EventTimeUtc, Username, Action, EntityId, Details, DbLogin
FROM dbo.AuditLog
WHERE EntityId IN (N'2010', N'2011', N'2012')
   OR (Action = N'ACCESS_DENIED' AND EventTimeUtc >= '2026-12-29T22:24:00'
       AND EventTimeUtc < '2026-12-29T22:25:00')
ORDER BY AuditId;

SELECT COUNT_BIG(*) AS backup_history_rows
FROM msdb.dbo.backupset WHERE database_name = DB_NAME();
