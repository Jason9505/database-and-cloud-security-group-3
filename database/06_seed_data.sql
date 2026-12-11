/* =====================================================================
   06_seed_data.sql
   Demo staff accounts and sample (fictional) patients.

   Demo logins (CHANGE these passwords after first login via
   "Change password" in the app):
     admin         / Admin@Clinic2026    (Admin)
     dr.tan        / Doctor@Clinic2026   (Doctor)
     recep.aisyah  / Recep@Clinic2026    (Receptionist)

   Only the salted PBKDF2-SHA512 hashes (210,000 iterations) are stored,
   never the passwords themselves.
   ===================================================================== */
USE ClinicDB;
GO

IF NOT EXISTS (SELECT 1 FROM dbo.AppUsers)
BEGIN
    INSERT dbo.AppUsers (Username, FullName, PasswordHash, Role) VALUES
    (N'admin',        N'System Administrator', N'PBKDF2-SHA512$210000$LRrEvSf06uI5SvvY1oJhIw==$omBlkV5lUYDOikd7Uo1zMbrNSClVWKyZqkyCByQkTYg=', N'Admin'),
    (N'dr.tan',       N'Dr. Tan Wei Ming',     N'PBKDF2-SHA512$210000$9o34JWocUIrpEP5zQA2dTA==$01DFmgRedEK+mANehfRDAlVSd95crYWR99vs/LLAHLY=', N'Doctor'),
    (N'recep.aisyah', N'Nur Aisyah Binti Ali', N'PBKDF2-SHA512$210000$6Z0ThuU3odFcwsUfFQ3ojg==$DgzAF3wU22XoDsRL782h9cD9/pXxKX3BLQq5GL8g/YY=', N'Receptionist');
END
GO

/* Sample patients are inserted through the stored procedure so the
   sensitive columns are encrypted exactly as in normal use. */
IF NOT EXISTS (SELECT 1 FROM dbo.Patients)
BEGIN
    DECLARE @recep INT = (SELECT UserId FROM dbo.AppUsers WHERE Username = N'recep.aisyah');
    EXEC dbo.usp_Patient_Create N'Lim Mei Ling',       'F', '1990-04-12', N'900412-14-5562', N'012-3456789', N'12, Jalan Ampang, 50450 Kuala Lumpur', 'O+', N'Penicillin', @recep;
    EXEC dbo.usp_Patient_Create N'Muhammad Hafiz Bin Rahman', 'M', '1985-11-03', N'851103-10-6671', N'013-9876543', N'45, Jalan SS2/24, 47300 Petaling Jaya', 'A+', NULL, @recep;
    EXEC dbo.usp_Patient_Create N'Priya a/p Subramaniam', 'F', '2001-07-21', N'010721-08-1234', N'016-2223344', N'8, Persiaran Multimedia, 63100 Cyberjaya', 'B-', N'Peanuts', @recep;
    EXEC dbo.usp_Patient_Create N'Wong Kah Seng',      'M', '1972-02-28', N'720228-07-4419', N'017-5550101', N'3, Lorong Bukit Bintang, 55100 Kuala Lumpur', 'AB+', NULL, @recep;

    DECLARE @doc INT = (SELECT UserId FROM dbo.AppUsers WHERE Username = N'dr.tan');
    DECLARE @first INT = (SELECT MIN(PatientId) FROM dbo.Patients);
    EXEC dbo.usp_Patient_UpdateClinical @first, N'Mild hypertension. Prescribed amlodipine 5mg OD. Review in 4 weeks.', @doc;
END
GO

/* Proof that personal data is encrypted at rest (screenshot this): */
SELECT TOP 4 PatientId, FullName, ICNumberEnc, PhoneEnc, ClinicalNotesEnc FROM dbo.Patients;
GO
