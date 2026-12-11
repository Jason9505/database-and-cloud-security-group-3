/* =====================================================================
   03_schema.sql
   Tables for the Clinic Patient Records System.
   Sensitive personal data (IC number, phone, address, clinical notes)
   is stored ENCRYPTED (VARBINARY) using ClinicDataKey.
   ===================================================================== */
USE ClinicDB;
GO

/* ---------- Users of the application (staff) ---------- */
IF OBJECT_ID(N'dbo.AppUsers', N'U') IS NULL
CREATE TABLE dbo.AppUsers
(
    UserId            INT IDENTITY(1,1) CONSTRAINT PK_AppUsers PRIMARY KEY,
    Username          NVARCHAR(50)  NOT NULL CONSTRAINT UQ_AppUsers_Username UNIQUE,
    FullName          NVARCHAR(100) NOT NULL,
    PasswordHash      NVARCHAR(256) NOT NULL,      -- PBKDF2-SHA256, salted (never plain text)
    Role              NVARCHAR(20)  NOT NULL
        CONSTRAINT CK_AppUsers_Role CHECK (Role IN (N'Admin', N'Doctor', N'Receptionist')),
    IsActive          BIT           NOT NULL CONSTRAINT DF_AppUsers_IsActive DEFAULT (1),
    FailedLoginCount  INT           NOT NULL CONSTRAINT DF_AppUsers_Failed DEFAULT (0),
    LockoutEndUtc     DATETIME2(0)  NULL,
    LastLoginUtc      DATETIME2(0)  NULL,
    CreatedAtUtc      DATETIME2(0)  NOT NULL CONSTRAINT DF_AppUsers_Created DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT CK_AppUsers_Username CHECK (Username NOT LIKE N'%[^a-zA-Z0-9._]%' AND LEN(Username) >= 3)
);
GO

/* ---------- Patients (main entity) ---------- */
IF OBJECT_ID(N'dbo.Patients', N'U') IS NULL
CREATE TABLE dbo.Patients
(
    PatientId         INT IDENTITY(1000,1) CONSTRAINT PK_Patients PRIMARY KEY,
    FullName          NVARCHAR(100) NOT NULL,
    Gender            CHAR(1)       NOT NULL CONSTRAINT CK_Patients_Gender CHECK (Gender IN ('M','F')),
    DateOfBirth       DATE          NOT NULL,
    ICNumberEnc       VARBINARY(256)  NOT NULL,    -- encrypted MyKad number
    ICLast4           CHAR(4)       NOT NULL,      -- for masked display only
    PhoneEnc          VARBINARY(256)  NULL,        -- encrypted
    AddressEnc        VARBINARY(1024) NULL,        -- encrypted
    BloodType         VARCHAR(3)    NULL
        CONSTRAINT CK_Patients_Blood CHECK (BloodType IN ('A+','A-','B+','B-','AB+','AB-','O+','O-')),
    Allergies         NVARCHAR(200) NULL,
    ClinicalNotesEnc  VARBINARY(4000) NULL,        -- encrypted, doctors only
    CreatedBy         INT           NOT NULL CONSTRAINT FK_Patients_CreatedBy REFERENCES dbo.AppUsers(UserId),
    CreatedAtUtc      DATETIME2(0)  NOT NULL CONSTRAINT DF_Patients_Created DEFAULT (SYSUTCDATETIME()),
    UpdatedBy         INT           NULL CONSTRAINT FK_Patients_UpdatedBy REFERENCES dbo.AppUsers(UserId),
    UpdatedAtUtc      DATETIME2(0)  NULL,
    CONSTRAINT CK_Patients_DOB CHECK (DateOfBirth BETWEEN '1900-01-01' AND CAST(SYSUTCDATETIME() AS DATE)),
    CONSTRAINT CK_Patients_ICLast4 CHECK (ICLast4 NOT LIKE '%[^0-9]%')
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Patients_FullName')
    CREATE INDEX IX_Patients_FullName ON dbo.Patients(FullName);
GO

/* ---------- Application audit log (append-only) ---------- */
IF OBJECT_ID(N'dbo.AuditLog', N'U') IS NULL
CREATE TABLE dbo.AuditLog
(
    AuditId       BIGINT IDENTITY(1,1) CONSTRAINT PK_AuditLog PRIMARY KEY,
    EventTimeUtc  DATETIME2(3)  NOT NULL CONSTRAINT DF_AuditLog_Time DEFAULT (SYSUTCDATETIME()),
    Username      NVARCHAR(50)  NULL,
    Action        NVARCHAR(50)  NOT NULL,   -- LOGIN_SUCCESS, LOGIN_FAILED, PATIENT_CREATE, PATIENT_VIEW, PATIENT_DELETE ...
    EntityId      NVARCHAR(50)  NULL,
    Details       NVARCHAR(500) NULL,
    IpAddress     NVARCHAR(45)  NULL,
    DbLogin       NVARCHAR(128) NOT NULL CONSTRAINT DF_AuditLog_DbLogin DEFAULT (ORIGINAL_LOGIN())
);
GO

/* Make the audit log tamper-resistant: nobody (not even the app's admin
   login) can UPDATE or DELETE rows through normal permissions, and this
   trigger blocks it even for db_owner unless the trigger is dropped
   (which is itself captured by SQL Server Audit, see 08_audit.sql). */
CREATE OR ALTER TRIGGER dbo.trg_AuditLog_NoChange
ON dbo.AuditLog
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50001, N'AuditLog is append-only. UPDATE/DELETE is not allowed.', 1;
END
GO

PRINT 'Schema created.';
GO
