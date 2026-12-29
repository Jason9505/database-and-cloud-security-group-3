-- SQL injection check for the patient search on MyServer, run on 30 December 2026 (Malaysia).
-- Run using an authorised DBA account:
--   sqlcmd -S localhost -E -C -d ClinicDB -b -l 60 -i injection.sql
-- It only searches. Patient records are not changed.
-- Expected: Node Trial finds 2 patients, both injection strings find 0
-- and PatientsBefore equals PatientsAfter.
SET NOCOUNT ON;
SELECT CAST(@@SERVERNAME AS varchar(12)) AS Server, CAST(DB_NAME() AS varchar(12)) AS DB,
 CONVERT(varchar(19), SYSUTCDATETIME(), 120) AS UTC;
DECLARE @t TABLE (Id int, Name nvarchar(100), Gender char(1), DOB date, IC nvarchar(20), Blood varchar(3), Made datetime2(0));
DECLARE @r TABLE (n int IDENTITY, Login varchar(20), SearchText varchar(34), RowsFound int);
DECLARE @before int = (SELECT COUNT(*) FROM dbo.Patients);
EXECUTE AS LOGIN = N'clinic_receptionist';
INSERT @t EXEC dbo.usp_Patient_List @Search = N'Node Trial';
INSERT @r SELECT SUSER_SNAME(), 'Node Trial', COUNT(*) FROM @t; DELETE @t;
INSERT @t EXEC dbo.usp_Patient_List @Search = N''' OR 1=1 --';
INSERT @r SELECT SUSER_SNAME(), ''' OR 1=1 --', COUNT(*) FROM @t; DELETE @t;
INSERT @t EXEC dbo.usp_Patient_List @Search = N'''; DROP TABLE dbo.Patients; --';
INSERT @r SELECT SUSER_SNAME(), '''; DROP TABLE dbo.Patients; --', COUNT(*) FROM @t;
REVERT;
SELECT Login, SearchText, RowsFound FROM @r ORDER BY n;
SELECT @before AS PatientsBefore, COUNT(*) AS PatientsAfter FROM dbo.Patients;
