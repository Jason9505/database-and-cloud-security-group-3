import sql from 'mssql';

const { NVarChar: nv, Int, Date: date, Char, VarChar, Bit } = sql;
const inputs = {
  Auth_GetUser: { Username: nv(50) },
  Auth_RecordLogin: { UserId: Int, Success: Bit },
  Auth_ChangePassword: { UserId: Int, NewPasswordHash: nv(256) },
  User_List: {},
  User_Create: { Username: nv(50), FullName: nv(100), PasswordHash: nv(256), Role: nv(20) },
  User_SetActive: { UserId: Int, IsActive: Bit },
  Patient_List: { Search: nv(100) },
  Patient_GetBasic: { PatientId: Int },
  Patient_GetClinical: { PatientId: Int },
  Patient_Create: {
    FullName: nv(100), Gender: Char(1), DateOfBirth: date, ICNumber: nv(14),
    Phone: nv(20), Address: nv(300), BloodType: VarChar(3), Allergies: nv(200), CreatedBy: Int
  },
  Patient_UpdateClinical: { PatientId: Int, ClinicalNotes: nv(2000), UpdatedBy: Int },
  Patient_Delete: { PatientId: Int },
  Audit_Write: { Username: nv(50), Action: nv(50), EntityId: nv(50), Details: nv(500), IpAddress: nv(45) },
  Audit_List: { Top: Int }
};

export async function connectDatabase(env = process.env) {
  const pools = new Map();
  async function close() {
    await Promise.allSettled(Array.from(pools.values(), p => p.close()));
  }
  try {
    for (const role of ['Auth', 'Receptionist', 'Doctor', 'Admin']) {
      const password = env['SQL_PASSWORD_' + role.toUpperCase()];
      if (!password) throw new Error('Missing SQL_PASSWORD_' + role.toUpperCase());
      const pool = new sql.ConnectionPool({
        server: env.SQL_SERVER || 'localhost',
        port: Number(env.SQL_PORT || 1433),
        database: 'ClinicDB',
        user: 'clinic_' + role.toLowerCase(),
        password,
        options: {
          encrypt: true, trustServerCertificate: env.SQL_TRUST_SERVER_CERTIFICATE === 'true',
          useUTC: true, appName: 'MediCare Node'
        },
        pool: { min: 0, max: 5, idleTimeoutMillis: 30000 }
      });
      pools.set(role, pool);
      pool.on('error', error => console.error('Database pool error', role, error.code));
      await pool.connect();
    }
  } catch (error) {
    await close();
    throw error;
  }
  return {
    close,
    async run(role, operation, values = {}) {
      if (!pools.has(role) || !Object.hasOwn(inputs, operation)) throw new Error('Unknown database operation');
      const request = pools.get(role).request();
      for (const [name, type] of Object.entries(inputs[operation])) {
        request.input(name, type, values[name] ?? null);
      }
      const result = await request.execute('dbo.usp_' + operation);
      return result.recordset || [];
    }
  };
}
