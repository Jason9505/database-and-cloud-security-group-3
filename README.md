# MediCare Clinic – Secure Patient Records System

CCS6344 Database & Cloud Security – Assignment 1

A small web application for a clinic to register patients and keep their records, built to show **database security** on a traditional SQL database.

| Layer | Technology |
|---|---|
| Server OS | Windows Server 2022 |
| Web server | IIS 10 + ASP.NET Core Module V2 |
| Application | ASP.NET Core 8 (Razor Pages, C#) |
| Database | Microsoft SQL Server 2022 **Developer** edition (Express also works, without TDE and encrypted backups) |

## 1. What the app does

| Role | Can do |
|---|---|
| **Receptionist** | Register patients, view the patient list and contact details (IC number masked). Cannot see clinical notes or delete. |
| **Doctor** | View full patient record (decrypted IC number), read and write clinical notes. Cannot register users or delete. |
| **Admin** | Manage staff accounts, register and **delete** patients, read the audit log. Cannot see clinical notes (least privilege). |

Demo accounts (created by `database/06_seed_data.sql`, change the passwords after first login):

| Username | Password | Role |
|---|---|---|
| admin | Admin@Clinic2026 | Admin |
| dr.tan | Doctor@Clinic2026 | Doctor |
| recep.aisyah | Recep@Clinic2026 | Receptionist |

## 2. Security features (Task 5 map)

| # | Control | Where it is implemented |
|---|---|---|
| 1 | **Password hashing** – PBKDF2-HMAC-SHA512, 210,000 iterations, 128-bit random salt, constant-time compare | `src/ClinicApp/Security/PasswordHasher.cs`, `AppUsers.PasswordHash` |
| 2 | **Password policy** – 12+ chars, upper/lower/digit/symbol | `PasswordHasher.PolicyError` |
| 3 | **Account lockout** – 5 wrong passwords → locked 15 min; generic error message; timing-safe for unknown usernames | `usp_Auth_RecordLogin`, `Pages/Account/Login.cshtml.cs` |
| 4 | **Rate limiting** – 10 login POSTs/min per IP (HTTP 429) | `Program.cs` |
| 5 | **SQL injection protection** – stored procedures only, typed `SqlParameter`s, no dynamic SQL | `Data/SqlClinicStore.cs`, `database/04_procedures.sql` |
| 6 | **Input validation** – whitelist regex + length on every field (app), CHECK constraints + IC format check (DB) | `Models/Models.cs`, `03_schema.sql`, `usp_Patient_Create` |
| 7 | **App-level RBAC** – authorization policies per page, server-side checks on every POST | `Program.cs`, `Pages/Patients/Details.cshtml.cs` |
| 8 | **DB-level RBAC / least privilege** – one SQL login + DB role per app role; `DENY` on all tables; `GRANT EXECUTE` only on needed procedures | `database/05_roles_and_logins.sql` |
| 9 | **Encryption at rest (column)** – IC number, phone, address, clinical notes encrypted with AES-256 symmetric key → certificate → DMK | `02_encryption_keys.sql`, `04_procedures.sql` |
| 10 | **Encryption at rest (TDE)** – whole database and backups encrypted (AES-256) | `07_tde.sql` |
| 11 | **Encryption in transit** – HTTPS only + HSTS in IIS; `Encrypt=True` on SQL connections + Force Encryption on SQL Server | `Program.cs`, `scripts/deploy-iis.ps1`, section 5.6 |
| 12 | **Data masking** – IC number shown as `XXXXXX-XX-1234` to non-doctors | `usp_Patient_List`, `usp_Patient_GetBasic` |
| 13 | **Audit logging (app)** – every login, failed login, view, create, delete, access-denied → `AuditLog` table (append-only, trigger blocks UPDATE/DELETE) + daily log file `logs/clinic-YYYYMMDD.log` | `Services/AuditService.cs`, `03_schema.sql` |
| 14 | **Audit logging (SQL Server Audit)** – logins, failed logins, every procedure execution, permission/schema changes → `C:\SQLAudit\*.sqlaudit` | `database/08_audit.sql` |
| 15 | **Backup & recovery** – encrypted, compressed, checksummed FULL + LOG backups, verify, 14-day retention, scheduled | `scripts/backup-clinicdb.ps1`, `scripts/restore-clinicdb-test.sql` |
| 16 | **Secure credential storage** – no passwords in code or GitHub: `dotnet user-secrets` (dev) and IIS app-pool environment variables (prod); backup script uses Windows auth | `scripts/deploy-iis.ps1`, `.gitignore` |
| 17 | **Session security** – `__Host-` cookie, HttpOnly, Secure, SameSite=Strict, 20-min idle timeout, logout via POST | `Program.cs` |
| 18 | **CSRF protection** – anti-forgery token on every form | Razor Pages default + `Program.cs` |
| 19 | **Security headers** – CSP, X-Frame-Options, nosniff, Referrer-Policy, no-store cache; IIS removes `Server`/`X-Powered-By` | `Program.cs`, `web.config` |
| 20 | **Server hardening** – `sa` disabled and renamed, xp_cmdshell/CLR/OLE off, guest revoked, firewall closes 1433 | `database/09_hardening.sql`, section 5.7 |

Proof queries for screenshots: `database/10_security_tests.sql`.

## 3. Project structure

```
database/            SQL scripts, run in order 01 → 10
scripts/             backup, restore test, IIS deployment (PowerShell)
src/ClinicApp/       ASP.NET Core web app
  Data/              SqlClinicStore (real), DemoClinicStore (UI preview only)
  Security/          password hashing, roles
  Services/          audit logging
  Pages/             Account, Patients, Admin
database/tests/      SQL checks for permissions, encryption, audit and recovery
```

---

## 4. Run on your own Windows PC (development)

1. Install **SQL Server 2022 Developer** (https://www.microsoft.com/sql-server/sql-server-downloads) → *Basic* install is fine. During/after setup enable **Mixed Mode** authentication (section 5.3).
2. Install **SQL Server Management Studio (SSMS)**.
3. Install the **.NET 8 SDK** (https://dotnet.microsoft.com/download/dotnet/8.0).
4. In SSMS, connect with *Windows Authentication*, open and execute `database/01` to `06` in order (and `07`, `08`, `09` once you are ready). **Change every `CHANGE_ME_...` password first.**
5. Store the connection strings as user-secrets (kept in your Windows profile, not in the project folder):
   ```powershell
   cd src\ClinicApp
   dotnet user-secrets set "ConnectionStrings:Auth"         "Server=localhost;Database=ClinicDB;User Id=clinic_auth;Password=<pw>;Encrypt=True;TrustServerCertificate=True"
   dotnet user-secrets set "ConnectionStrings:Receptionist" "Server=localhost;Database=ClinicDB;User Id=clinic_receptionist;Password=<pw>;Encrypt=True;TrustServerCertificate=True"
   dotnet user-secrets set "ConnectionStrings:Doctor"       "Server=localhost;Database=ClinicDB;User Id=clinic_doctor;Password=<pw>;Encrypt=True;TrustServerCertificate=True"
   dotnet user-secrets set "ConnectionStrings:Admin"        "Server=localhost;Database=ClinicDB;User Id=clinic_admin;Password=<pw>;Encrypt=True;TrustServerCertificate=True"
   ```
   For SQL Express use `Server=localhost\SQLEXPRESS`.
6. Run:
   ```powershell
   dotnet dev-certs https --trust
   dotnet run --launch-profile https
   ```
   Open https://localhost:7201 and sign in as `admin`.

> **UI preview without SQL Server:** `$env:UseDemoStore="true"; dotnet run --launch-profile https` uses an in-memory store (Development only, refused in Production). It has **none** of the database controls, so do not use it for the report screenshots.

---

## 5. Deploy on Windows Server 2022 (screenshot each step for Task 2)

### 5.1 Prepare the VM
- Windows Server 2022, 2 vCPU, 4 GB RAM (8 GB recommended), 60 GB disk.
- Run **Windows Update** until no updates remain (patch management).
- Set a strong local Administrator password; rename the VM, e.g. `CLINIC-SRV01`.

### 5.2 Install IIS
Server Manager → **Add roles and features** → Role-based → **Web Server (IIS)**. Under *Role Services* keep defaults and add **Security → Request Filtering** (already on) and **Health and Diagnostics → HTTP Logging**. Or in PowerShell (Admin):
```powershell
Install-WindowsFeature Web-Server, Web-Http-Logging, Web-Filtering, Web-Mgmt-Console
```
Browse http://localhost → IIS welcome page. 📸

### 5.3 Install SQL Server 2022 Developer
1. Run the installer → **Custom** → *New SQL Server standalone installation*.
2. Edition: **Developer**. Feature: **Database Engine Services** only.
3. Instance: *Default instance* (MSSQLSERVER).
4. Server Configuration: leave the service account as `NT Service\MSSQLSERVER` (virtual account – least privilege).
5. Database Engine Configuration → **Mixed Mode**; set a strong `sa` password (it will be disabled later); **Add Current User** as administrator. 📸
6. Install **SSMS** and connect with Windows Authentication. 📸

### 5.4 Create the database
Create folders first (PowerShell Admin):
```powershell
New-Item -ItemType Directory C:\SQLKeys, C:\SQLAudit, D:\SQLBackups\ClinicDB -Force
icacls C:\SQLAudit /grant "NT Service\MSSQLSERVER:(OI)(CI)M"
icacls D:\SQLBackups /grant "NT Service\MSSQLSERVER:(OI)(CI)M"
icacls C:\SQLKeys  /inheritance:r /grant:r "Administrators:(OI)(CI)F" "NT Service\MSSQLSERVER:(OI)(CI)M"
```
(No D: drive? Use `C:\SQLBackups\ClinicDB` and pass `-BackupDir` to the backup script.)

In SSMS open and **Execute** each script, screenshotting the output:

| Script | Result to screenshot |
|---|---|
| `01_create_database.sql` | ClinicDB in Object Explorer |
| `02_encryption_keys.sql` | ClinicDataKey, AES_256 |
| `03_schema.sql` | Tables AppUsers, Patients, AuditLog |
| `04_procedures.sql` | Stored procedures list |
| `05_roles_and_logins.sql` | Permission matrix result grid |
| `06_seed_data.sql` | Encrypted columns shown as `0x00...` binary |
| `07_tde.sql` | `encryption_state = 3 (Encrypted)` |
| `08_audit.sql` | Security → Audits → ClinicAudit enabled |
| `09_hardening.sql` | `sa` disabled / renamed |

### 5.5 Deploy the web app to IIS
1. Install the **ASP.NET Core 8 Hosting Bundle** (https://dotnet.microsoft.com/download/dotnet/8.0 → *Hosting Bundle*), then `iisreset`.
2. On your dev PC (or the VM with the SDK) publish:
   ```powershell
   cd src\ClinicApp
   dotnet publish -c Release -o C:\inetpub\ClinicApp
   ```
   (Copy the folder to the VM if you published elsewhere.)
3. Run (PowerShell **as Administrator**):
   ```powershell
   .\scripts\deploy-iis.ps1 -HostName clinic.local
   ```
   It creates the app pool + site, a self-signed HTTPS certificate, NTFS permissions and asks for each SQL login password, which it stores as **app-pool environment variables** in `applicationHost.config` (not in the web folder, not in Git). Avoid the `'` character in these passwords. 📸 IIS Manager → Application Pools → ClinicApp → Advanced Settings / Configuration Editor.
4. Add `127.0.0.1 clinic.local` to `C:\Windows\System32\drivers\etc\hosts`.
5. Browse **https://clinic.local** → login page with the padlock. 📸

### 5.6 Encrypt SQL Server connections (TLS)
SQL Server Configuration Manager → *SQL Server Network Configuration* → **Protocols for MSSQLSERVER** → Properties → **Force Encryption = Yes** (Certificate tab: pick a certificate if you have one, otherwise SQL uses a self-signed one) → restart the SQL Server service. Disable **Named Pipes**. While using the app, run TEST 9 in `10_security_tests.sql` → `encrypt_option = TRUE`. 📸

### 5.7 Firewall
App and DB are on the same VM, so SQL Server must not be reachable from outside:
```powershell
New-NetFirewallRule -DisplayName "Block SQL 1433 inbound" -Direction Inbound -Protocol TCP -LocalPort 1433 -Action Block
New-NetFirewallRule -DisplayName "Allow HTTPS" -Direction Inbound -Protocol TCP -LocalPort 443 -Action Allow
```
📸 Windows Defender Firewall → Inbound Rules.

### 5.8 Backups
```powershell
.\scripts\backup-clinicdb.ps1 -Setup          # once: creates + exports backup certificate
.\scripts\backup-clinicdb.ps1 -Type Full      # test it 📸
```
Schedule (Task Scheduler → Create Task, *Run whether user is logged on or not*, *Run with highest privileges*), or in PowerShell:
```powershell
$a = New-ScheduledTaskAction -Execute powershell.exe -Argument '-ExecutionPolicy Bypass -File C:\ClinicApp\scripts\backup-clinicdb.ps1 -Type Full'
Register-ScheduledTask -TaskName 'ClinicDB Full Backup' -Action $a -Trigger (New-ScheduledTaskTrigger -Daily -At 1am) -User SYSTEM -RunLevel Highest
$a = New-ScheduledTaskAction -Execute powershell.exe -Argument '-ExecutionPolicy Bypass -File C:\ClinicApp\scripts\backup-clinicdb.ps1 -Type Log'
Register-ScheduledTask -TaskName 'ClinicDB Log Backup' -Action $a -Trigger (New-ScheduledTaskTrigger -Once -At 0am -RepetitionInterval (New-TimeSpan -Hours 1)) -User SYSTEM -RunLevel Highest
```
(Running as SYSTEM needs `NT AUTHORITY\SYSTEM` to be a SQL login with backup rights: `CREATE LOGIN [NT AUTHORITY\SYSTEM] FROM WINDOWS; ALTER SERVER ROLE [sysadmin] ADD MEMBER [NT AUTHORITY\SYSTEM];` – or run the task as your admin account.)
Prove recovery with `scripts/restore-clinicdb-test.sql`. 📸
Copy `C:\SQLKeys\*` and the backups to separate storage – **without the certificates the encrypted backups cannot be restored.**

---

## 6. Test plan for the report (Task 2 + Task 5)

**Task 2 – insert / delete / insert** (sign in as `admin`):
1. Patients list (before). 📸
2. *Register patient* → fill the form → Save → new row appears. 📸
3. *Delete* an old patient → confirm → row gone. 📸
4. Register another patient → appears. 📸
5. In SSMS: `EXEC ClinicDB.dbo.usp_Patient_List;` to show the same rows in the DB, and `SELECT * FROM ClinicDB.dbo.Patients` to show the encrypted columns. 📸

**Task 5 – security tests:**

| Test | How | Expected |
|---|---|---|
| SQL injection | Search box: `' OR 1=1 --` ; name field: `x'; DROP TABLE Patients;--` | No extra rows; form rejected; table still exists |
| Wrong password ×5 | Login as `dr.tan` with a wrong password 5 times | "Account temporarily locked"; `LOGIN_FAILED` rows in Audit log |
| Brute force | 11 login POSTs within a minute | HTTP 429 |
| App RBAC | As `recep.aisyah` open `/Admin/Audit` or `/Patients/Delete/1000` | 403 Access denied, logged |
| Clinical data | As `admin` and `recep.aisyah` open a patient | "Restricted" notes, masked IC |
| DB RBAC | Run `10_security_tests.sql` | Permission denied errors (Msg 229) |
| Encryption at rest | `SELECT * FROM Patients` | `0x00...` ciphertext |
| TDE | `07_tde.sql` last query | encryption_state = 3 |
| HTTPS | Browser padlock, http:// redirects to https:// | Certificate shown |
| Audit | Admin → Audit log; SSMS → `08_audit.sql` last query | Events listed |
| Password storage | TEST 8 | Only PBKDF2 hashes |
| Backup/restore | backup script + restore test | Verified OK, rows restored |

## 7. Notes
- All sample patient data is fictional.
- Keep the real passwords, `C:\SQLKeys` files and backups out of GitHub (see `.gitignore`).
