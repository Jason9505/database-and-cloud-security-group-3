# MediCare Clinic

Staff use this site to register patients, look up records and review access. The browser runs HTML and plain JavaScript. Express on Node.js calls stored procedures in SQL Server. Only the files in public/ are served to the browser.

## Local preview

Install Node.js 24 LTS. Open this directory in VS Code and run the following commands in PowerShell.

    npm.cmd ci
    npm.cmd run demo

Open http://127.0.0.1:3000 and choose a demo role. This mode only uses fictional records in memory. Restarting clears the changes. It cannot be used to verify SQL Server. Keep the preview on your own computer.

## Connect to ClinicDB

1. Use the existing ClinicDB instance on MyServer. If preparing an empty lab, review database/01 through 09 in numerical order with the database administrator. Set the required passwords, certificate destinations, audit paths and server settings first. Never rerun provisioning or hardening on an existing server without reviewing it.
2. Enable TCP for the instance. From the application machine, allow only the required SQL connection. Do not expose SQL Server to the public internet.
3. Run npm.cmd ci, copy .env.example to .env and set the server, port and four SQL passwords. Use clinic_auth, clinic_admin, clinic_doctor and clinic_receptionist respectively. These SQL credentials are separate from the web accounts. Use a certificate trusted by Node.js and a matching DNS name. Keep the .env file private.
4. Run npm.cmd start. The default local development address is http://127.0.0.1:3443. The database must be reachable from the machine running Node.js. The browser must use the exact APP_ORIGIN. With a remote VM, localhost on the host PC is not the SQL instance inside the VM.
5. For HTTPS set TLS_CERT and TLS_KEY to the PEM files outside public/, set APP_ORIGIN to the HTTPS address and set NODE_ENV=production. A PFX and TLS_PASSPHRASE can be used instead. Change HOST only for a controlled deployment. The app requires TLS outside local development. Replace any sample credentials before using real data.

## Roles and testing

- Receptionist registers patients and reads basic details with masked IC numbers.
- Doctor reads the full IC and updates clinical notes.
- Admin registers and deletes patients, manages accounts and reviews the audit log. Clinical notes stay restricted to doctors.

Run npm.cmd test for the local API tests. They use an isolated in-memory store. To verify a live deployment, use fictional patients and check the SQL audit trail. The scripts in database/tests include evidence queries and a dated backup/restore exercise for the original lab. Review database names, existing files, permissions and paths before using these scripts. They do not run at startup.

The server stores sessions in memory. A restart signs everyone out. The session timeout is 20 minutes of inactivity. The login procedure applies a 15-minute lockout after five failures. Use a shared session store before running multiple server processes. Never put real patient data in the demo.

## Files

- server.js starts the local preview or SQL-backed server.
- public/ contains the website: one HTML page, app.js for the pages and design.js for the layout.
- src/ contains API routes, server-side validation, password handling and the two data stores.
- database/ contains SQL Server setup, role grants and tests.
- scripts/ contains the backup script.
- test/ contains automated API tests.
For the Node.js test in the report, run database/tests/web-workflow.sql in SSMS. The names and audit timestamps identify the December test. The earlier backup predates the two new records. For the SQL injection test, run database/tests/injection.sql with sqlcmd. The command is at the top of the file.
