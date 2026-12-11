/* =====================================================================
   04_procedures.sql
   ALL data access goes through these stored procedures.
   The application logins have NO direct SELECT/INSERT/UPDATE/DELETE
   rights on tables; they can only EXECUTE the procedures granted to
   their role (see 05_roles_and_logins.sql). Every procedure uses typed
   parameters, so user input is never concatenated into SQL text
   (protection against SQL injection).

   Procedures that touch encrypted columns use EXECUTE AS OWNER so that
   callers never need permission on the certificate or key themselves.
   ===================================================================== */
USE ClinicDB;
GO

/* ============================ AUTH ================================== */

CREATE OR ALTER PROCEDURE dbo.usp_Auth_GetUser
    @Username NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT UserId, Username, FullName, PasswordHash, Role, IsActive,
           FailedLoginCount, LockoutEndUtc
    FROM dbo.AppUsers
    WHERE Username = @Username;
END
GO

/* Records a login attempt. 5 failed attempts => locked for 15 minutes. */
CREATE OR ALTER PROCEDURE dbo.usp_Auth_RecordLogin
    @UserId  INT,
    @Success BIT
AS
BEGIN
    SET NOCOUNT ON;
    IF @Success = 1
        UPDATE dbo.AppUsers
           SET FailedLoginCount = 0, LockoutEndUtc = NULL, LastLoginUtc = SYSUTCDATETIME()
         WHERE UserId = @UserId;
    ELSE
        UPDATE dbo.AppUsers
           SET FailedLoginCount = FailedLoginCount + 1,
               LockoutEndUtc = CASE WHEN FailedLoginCount + 1 >= 5
                                    THEN DATEADD(MINUTE, 15, SYSUTCDATETIME())
                                    ELSE LockoutEndUtc END
         WHERE UserId = @UserId;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Auth_ChangePassword
    @UserId          INT,
    @NewPasswordHash NVARCHAR(256)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.AppUsers SET PasswordHash = @NewPasswordHash WHERE UserId = @UserId;
END
GO

/* ============================ USERS (Admin) ========================= */

CREATE OR ALTER PROCEDURE dbo.usp_User_List
AS
BEGIN
    SET NOCOUNT ON;
    SELECT UserId, Username, FullName, Role, IsActive, FailedLoginCount,
           LockoutEndUtc, LastLoginUtc, CreatedAtUtc
    FROM dbo.AppUsers ORDER BY Username;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_User_Create
    @Username     NVARCHAR(50),
    @FullName     NVARCHAR(100),
    @PasswordHash NVARCHAR(256),
    @Role         NVARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.AppUsers (Username, FullName, PasswordHash, Role)
    VALUES (@Username, @FullName, @PasswordHash, @Role);
    SELECT CAST(SCOPE_IDENTITY() AS INT) AS UserId;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_User_SetActive
    @UserId INT, @IsActive BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.AppUsers
       SET IsActive = @IsActive, FailedLoginCount = 0, LockoutEndUtc = NULL
     WHERE UserId = @UserId;
END
GO

/* ============================ PATIENTS ============================== */

/* List view: no sensitive columns are returned at all. */
CREATE OR ALTER PROCEDURE dbo.usp_Patient_List
    @Search NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT PatientId, FullName, Gender, DateOfBirth,
           N'XXXXXX-XX-' + ICLast4 AS ICMasked, BloodType, CreatedAtUtc
    FROM dbo.Patients
    WHERE @Search IS NULL
       OR FullName LIKE N'%' + @Search + N'%'   -- @Search is a parameter: safe, not dynamic SQL
    ORDER BY PatientId DESC;
END
GO

/* Basic details (Receptionist/Admin): contact data decrypted, IC masked,
   clinical notes NOT returned. */
CREATE OR ALTER PROCEDURE dbo.usp_Patient_GetBasic
    @PatientId INT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    OPEN SYMMETRIC KEY ClinicDataKey DECRYPTION BY CERTIFICATE ClinicDataCert;

    SELECT p.PatientId, p.FullName, p.Gender, p.DateOfBirth,
           N'XXXXXX-XX-' + p.ICLast4 AS ICNumber,
           CONVERT(NVARCHAR(20),  DECRYPTBYKEY(p.PhoneEnc))   AS Phone,
           CONVERT(NVARCHAR(300), DECRYPTBYKEY(p.AddressEnc)) AS Address,
           p.BloodType, p.Allergies,
           CAST(NULL AS NVARCHAR(2000)) AS ClinicalNotes,
           c.Username AS CreatedBy, p.CreatedAtUtc,
           u.Username AS UpdatedBy, p.UpdatedAtUtc
    FROM dbo.Patients p
    JOIN dbo.AppUsers c ON c.UserId = p.CreatedBy
    LEFT JOIN dbo.AppUsers u ON u.UserId = p.UpdatedBy
    WHERE p.PatientId = @PatientId;

    CLOSE SYMMETRIC KEY ClinicDataKey;
END
GO

/* Full record (Doctor only): IC number and clinical notes decrypted. */
CREATE OR ALTER PROCEDURE dbo.usp_Patient_GetClinical
    @PatientId INT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    OPEN SYMMETRIC KEY ClinicDataKey DECRYPTION BY CERTIFICATE ClinicDataCert;

    SELECT p.PatientId, p.FullName, p.Gender, p.DateOfBirth,
           CONVERT(NVARCHAR(14),   DECRYPTBYKEY(p.ICNumberEnc))      AS ICNumber,
           CONVERT(NVARCHAR(20),   DECRYPTBYKEY(p.PhoneEnc))         AS Phone,
           CONVERT(NVARCHAR(300),  DECRYPTBYKEY(p.AddressEnc))       AS Address,
           p.BloodType, p.Allergies,
           CONVERT(NVARCHAR(2000), DECRYPTBYKEY(p.ClinicalNotesEnc)) AS ClinicalNotes,
           c.Username AS CreatedBy, p.CreatedAtUtc,
           u.Username AS UpdatedBy, p.UpdatedAtUtc
    FROM dbo.Patients p
    JOIN dbo.AppUsers c ON c.UserId = p.CreatedBy
    LEFT JOIN dbo.AppUsers u ON u.UserId = p.UpdatedBy
    WHERE p.PatientId = @PatientId;

    CLOSE SYMMETRIC KEY ClinicDataKey;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Patient_Create
    @FullName    NVARCHAR(100),
    @Gender      CHAR(1),
    @DateOfBirth DATE,
    @ICNumber    NVARCHAR(14),
    @Phone       NVARCHAR(20)  = NULL,
    @Address     NVARCHAR(300) = NULL,
    @BloodType   VARCHAR(3)    = NULL,
    @Allergies   NVARCHAR(200) = NULL,
    @CreatedBy   INT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    -- Server-side validation (defence in depth; the app validates too)
    IF @ICNumber NOT LIKE N'[0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][0-9][0-9]'
        THROW 50010, N'Invalid IC number format.', 1;

    OPEN SYMMETRIC KEY ClinicDataKey DECRYPTION BY CERTIFICATE ClinicDataCert;

    INSERT dbo.Patients (FullName, Gender, DateOfBirth, ICNumberEnc, ICLast4,
                         PhoneEnc, AddressEnc, BloodType, Allergies, CreatedBy)
    VALUES (@FullName, @Gender, @DateOfBirth,
            ENCRYPTBYKEY(KEY_GUID(N'ClinicDataKey'), @ICNumber),
            RIGHT(@ICNumber, 4),
            ENCRYPTBYKEY(KEY_GUID(N'ClinicDataKey'), @Phone),
            ENCRYPTBYKEY(KEY_GUID(N'ClinicDataKey'), @Address),
            @BloodType, @Allergies, @CreatedBy);

    CLOSE SYMMETRIC KEY ClinicDataKey;
    SELECT CAST(SCOPE_IDENTITY() AS INT) AS PatientId;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Patient_UpdateClinical
    @PatientId     INT,
    @ClinicalNotes NVARCHAR(2000),
    @UpdatedBy     INT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    OPEN SYMMETRIC KEY ClinicDataKey DECRYPTION BY CERTIFICATE ClinicDataCert;
    UPDATE dbo.Patients
       SET ClinicalNotesEnc = ENCRYPTBYKEY(KEY_GUID(N'ClinicDataKey'), @ClinicalNotes),
           UpdatedBy = @UpdatedBy, UpdatedAtUtc = SYSUTCDATETIME()
     WHERE PatientId = @PatientId;
    CLOSE SYMMETRIC KEY ClinicDataKey;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Patient_Delete
    @PatientId INT
AS
BEGIN
    SET NOCOUNT ON;
    DELETE FROM dbo.Patients WHERE PatientId = @PatientId;
    SELECT @@ROWCOUNT AS RowsDeleted;
END
GO

/* ============================ AUDIT ================================= */

CREATE OR ALTER PROCEDURE dbo.usp_Audit_Write
    @Username  NVARCHAR(50)  = NULL,
    @Action    NVARCHAR(50),
    @EntityId  NVARCHAR(50)  = NULL,
    @Details   NVARCHAR(500) = NULL,
    @IpAddress NVARCHAR(45)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.AuditLog (Username, Action, EntityId, Details, IpAddress)
    VALUES (@Username, @Action, @EntityId, @Details, @IpAddress);
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Audit_List
    @Top INT = 200
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (@Top) AuditId, EventTimeUtc, Username, Action, EntityId, Details, IpAddress, DbLogin
    FROM dbo.AuditLog ORDER BY AuditId DESC;
END
GO

PRINT 'Procedures created.';
GO
