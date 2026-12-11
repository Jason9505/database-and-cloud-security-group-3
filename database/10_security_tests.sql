/* =====================================================================
   10_security_tests.sql
   Run these in SSMS (as sysadmin) to PROVE the controls work.
   Each block impersonates an app login. Screenshot the results/errors
   for Task 5.
   ===================================================================== */
USE ClinicDB;
GO

/* TEST 1: Receptionist cannot read the table directly
   Expected: Msg 229 "The SELECT permission was denied on the object 'Patients'" */
EXECUTE AS LOGIN = N'clinic_receptionist';
    BEGIN TRY SELECT * FROM dbo.Patients; END TRY
    BEGIN CATCH SELECT 'TEST 1' AS test, ERROR_NUMBER() AS err, ERROR_MESSAGE() AS msg; END CATCH
REVERT;
GO

/* TEST 2: Receptionist cannot read clinical notes / full IC
   Expected: Msg 229 "The EXECUTE permission was denied on the object 'usp_Patient_GetClinical'" */
EXECUTE AS LOGIN = N'clinic_receptionist';
    BEGIN TRY EXEC dbo.usp_Patient_GetClinical @PatientId = 1000; END TRY
    BEGIN CATCH SELECT 'TEST 2' AS test, ERROR_NUMBER() AS err, ERROR_MESSAGE() AS msg; END CATCH
REVERT;
GO

/* TEST 3: Doctor cannot delete patients
   Expected: EXECUTE permission denied on usp_Patient_Delete */
EXECUTE AS LOGIN = N'clinic_doctor';
    BEGIN TRY EXEC dbo.usp_Patient_Delete @PatientId = 1000; END TRY
    BEGIN CATCH SELECT 'TEST 3' AS test, ERROR_NUMBER() AS err, ERROR_MESSAGE() AS msg; END CATCH
REVERT;
GO

/* TEST 4: Doctor CAN read the full decrypted record (allowed) */
EXECUTE AS LOGIN = N'clinic_doctor';
    EXEC dbo.usp_Patient_GetClinical @PatientId = 1000;
REVERT;
GO

/* TEST 5: Data at rest is ciphertext without the key */
SELECT TOP 3 PatientId, FullName, ICNumberEnc, ClinicalNotesEnc FROM dbo.Patients;
GO

/* TEST 6: SQL injection payload is treated as plain data.
   Expected: 0 rows, Patients table still exists. */
EXECUTE AS LOGIN = N'clinic_receptionist';
    EXEC dbo.usp_Patient_List @Search = N''' ; DROP TABLE dbo.Patients; --';
REVERT;
SELECT COUNT(*) AS patients_still_there FROM dbo.Patients;
GO

/* TEST 7: Audit log is append-only. Expected: error 50001 */
BEGIN TRY DELETE FROM dbo.AuditLog; END TRY
BEGIN CATCH SELECT 'TEST 7' AS test, ERROR_NUMBER() AS err, ERROR_MESSAGE() AS msg; END CATCH
GO

/* TEST 8: Passwords are stored as salted hashes */
SELECT Username, Role, LEFT(PasswordHash, 40) + '...' AS PasswordHash FROM dbo.AppUsers;
GO

/* TEST 9: Connection encryption (run while the app is in use).
   encrypt_option = TRUE means the app's connection uses TLS. */
SELECT s.login_name, c.encrypt_option, c.auth_scheme, c.client_net_address
FROM sys.dm_exec_connections c JOIN sys.dm_exec_sessions s ON s.session_id = c.session_id
WHERE s.login_name LIKE N'clinic[_]%';
GO
