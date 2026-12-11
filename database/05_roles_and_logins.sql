/* =====================================================================
   05_roles_and_logins.sql
   Database-level RBAC with least privilege.

   SQL login            DB role             Used for
   -------------------  ------------------  -------------------------------
   clinic_auth          role_auth           Login page only (verify password)
   clinic_receptionist  role_receptionist   App requests by Receptionists
   clinic_doctor        role_doctor         App requests by Doctors
   clinic_admin         role_clinicadmin    App requests by Admins
   clinic_auditor       role_auditor        Compliance officer (read audit only)

   The web app picks the connection (login) that matches the signed-in
   user's role, so even if the app had a bug, a Receptionist request
   physically cannot read clinical notes or delete patients in SQL Server.

   None of these logins can read or write tables directly: only EXECUTE
   on specific stored procedures. DENY is used explicitly on tables.

   CHANGE ALL PASSWORDS before running. Put the same passwords into the
   app's connection strings using environment variables / user-secrets
   (see README) - never into appsettings.json or GitHub.
   Requires SQL Server "Mixed Mode" authentication.
   ===================================================================== */
USE master;
GO

-- CHECK_POLICY = ON enforces the Windows password policy (complexity,
-- lockout) on the SQL logins themselves.
IF SUSER_ID(N'clinic_auth') IS NULL
    CREATE LOGIN clinic_auth WITH PASSWORD = N'CHANGE_ME_Auth#2026!x',
        CHECK_POLICY = ON, CHECK_EXPIRATION = OFF, DEFAULT_DATABASE = ClinicDB;
IF SUSER_ID(N'clinic_receptionist') IS NULL
    CREATE LOGIN clinic_receptionist WITH PASSWORD = N'CHANGE_ME_Recep#2026!x',
        CHECK_POLICY = ON, CHECK_EXPIRATION = OFF, DEFAULT_DATABASE = ClinicDB;
IF SUSER_ID(N'clinic_doctor') IS NULL
    CREATE LOGIN clinic_doctor WITH PASSWORD = N'CHANGE_ME_Doctor#2026!x',
        CHECK_POLICY = ON, CHECK_EXPIRATION = OFF, DEFAULT_DATABASE = ClinicDB;
IF SUSER_ID(N'clinic_admin') IS NULL
    CREATE LOGIN clinic_admin WITH PASSWORD = N'CHANGE_ME_Admin#2026!x',
        CHECK_POLICY = ON, CHECK_EXPIRATION = OFF, DEFAULT_DATABASE = ClinicDB;
IF SUSER_ID(N'clinic_auditor') IS NULL
    CREATE LOGIN clinic_auditor WITH PASSWORD = N'CHANGE_ME_Auditor#2026!x',
        CHECK_POLICY = ON, CHECK_EXPIRATION = OFF, DEFAULT_DATABASE = ClinicDB;
GO

USE ClinicDB;
GO

IF USER_ID(N'clinic_auth')         IS NULL CREATE USER clinic_auth         FOR LOGIN clinic_auth;
IF USER_ID(N'clinic_receptionist') IS NULL CREATE USER clinic_receptionist FOR LOGIN clinic_receptionist;
IF USER_ID(N'clinic_doctor')       IS NULL CREATE USER clinic_doctor       FOR LOGIN clinic_doctor;
IF USER_ID(N'clinic_admin')        IS NULL CREATE USER clinic_admin        FOR LOGIN clinic_admin;
IF USER_ID(N'clinic_auditor')      IS NULL CREATE USER clinic_auditor      FOR LOGIN clinic_auditor;
GO

IF DATABASE_PRINCIPAL_ID(N'role_auth')         IS NULL CREATE ROLE role_auth;
IF DATABASE_PRINCIPAL_ID(N'role_receptionist') IS NULL CREATE ROLE role_receptionist;
IF DATABASE_PRINCIPAL_ID(N'role_doctor')       IS NULL CREATE ROLE role_doctor;
IF DATABASE_PRINCIPAL_ID(N'role_clinicadmin')  IS NULL CREATE ROLE role_clinicadmin;
IF DATABASE_PRINCIPAL_ID(N'role_auditor')      IS NULL CREATE ROLE role_auditor;
GO

ALTER ROLE role_auth         ADD MEMBER clinic_auth;
ALTER ROLE role_receptionist ADD MEMBER clinic_receptionist;
ALTER ROLE role_doctor       ADD MEMBER clinic_doctor;
ALTER ROLE role_clinicadmin  ADD MEMBER clinic_admin;
ALTER ROLE role_auditor      ADD MEMBER clinic_auditor;
GO

/* ---- Explicitly deny direct table access to every app role ---- */
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.AppUsers TO role_auth, role_receptionist, role_doctor, role_clinicadmin, role_auditor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.Patients TO role_auth, role_receptionist, role_doctor, role_clinicadmin, role_auditor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.AuditLog TO role_auth, role_receptionist, role_doctor, role_clinicadmin, role_auditor;
DENY VIEW DEFINITION TO role_auth, role_receptionist, role_doctor, role_clinicadmin, role_auditor;
GO

/* ---- role_auth: only what the login page needs ---- */
GRANT EXECUTE ON dbo.usp_Auth_GetUser        TO role_auth;
GRANT EXECUTE ON dbo.usp_Auth_RecordLogin    TO role_auth;
GRANT EXECUTE ON dbo.usp_Auth_ChangePassword TO role_auth;
GRANT EXECUTE ON dbo.usp_Audit_Write         TO role_auth;

/* ---- role_receptionist: register & look up patients, no clinical data, no delete ---- */
GRANT EXECUTE ON dbo.usp_Patient_List     TO role_receptionist;
GRANT EXECUTE ON dbo.usp_Patient_GetBasic TO role_receptionist;
GRANT EXECUTE ON dbo.usp_Patient_Create   TO role_receptionist;
GRANT EXECUTE ON dbo.usp_Audit_Write      TO role_receptionist;

/* ---- role_doctor: read full record & write clinical notes, no delete ---- */
GRANT EXECUTE ON dbo.usp_Patient_List           TO role_doctor;
GRANT EXECUTE ON dbo.usp_Patient_GetBasic       TO role_doctor;
GRANT EXECUTE ON dbo.usp_Patient_GetClinical    TO role_doctor;
GRANT EXECUTE ON dbo.usp_Patient_UpdateClinical TO role_doctor;
GRANT EXECUTE ON dbo.usp_Audit_Write            TO role_doctor;

/* ---- role_clinicadmin: manage users & records, read audit; NO clinical notes ---- */
GRANT EXECUTE ON dbo.usp_Patient_List     TO role_clinicadmin;
GRANT EXECUTE ON dbo.usp_Patient_GetBasic TO role_clinicadmin;
GRANT EXECUTE ON dbo.usp_Patient_Create   TO role_clinicadmin;
GRANT EXECUTE ON dbo.usp_Patient_Delete   TO role_clinicadmin;
GRANT EXECUTE ON dbo.usp_User_List        TO role_clinicadmin;
GRANT EXECUTE ON dbo.usp_User_Create      TO role_clinicadmin;
GRANT EXECUTE ON dbo.usp_User_SetActive   TO role_clinicadmin;
GRANT EXECUTE ON dbo.usp_Audit_List       TO role_clinicadmin;
GRANT EXECUTE ON dbo.usp_Audit_Write      TO role_clinicadmin;

/* ---- role_auditor: read-only audit trail ---- */
GRANT EXECUTE ON dbo.usp_Audit_List TO role_auditor;
GO

/* Show the resulting permission matrix (good for a report screenshot) */
SELECT pr.name AS role_name, pe.state_desc, pe.permission_name,
       OBJECT_NAME(pe.major_id) AS object_name
FROM sys.database_permissions pe
JOIN sys.database_principals pr ON pr.principal_id = pe.grantee_principal_id
WHERE pr.name LIKE N'role[_]%'
ORDER BY pr.name, pe.state_desc, object_name;
GO
