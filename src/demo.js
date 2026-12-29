import { hashPassword } from './password.js';

// Synthetic data, discarded on restart. Never loaded in SQL mode.
export async function createDemo() {
  const users = [];
  const patients = new Map();
  const events = [];
  const password = await hashPassword('PreviewOnly!7');
  const now = () => new Date();
  const addUser = data => {
    const UserId = users.length + 1;
    users.push({ UserId, IsActive: true, CreatedAtUtc: now(), FailedLoginCount: 0, ...data });
    return [{ UserId }];
  };
  for (const [Username, FullName, Role] of [
    ['admin', 'System Administrator', 'Admin'], ['dr.tan', 'Dr. Tan Wei Ming', 'Doctor'],
    ['recep.aisyah', 'Nur Aisyah', 'Receptionist']
  ]) addUser({ Username, FullName, Role, PasswordHash: password });
  let next = 1000;
  function register(data) {
    const PatientId = next++;
    patients.set(PatientId, { PatientId, ...data, CreatedBy: users[data.CreatedBy - 1].Username, CreatedAtUtc: now() });
    return [{ PatientId }];
  }
  for (const [FullName, Gender, DateOfBirth, BloodType, suffix] of [
    ['Lim Mei Ling','F','1990-04-12','O+','5562'], ['Amir Hakim','M','1988-09-25','B+','2381'],
    ['Priya Devi','F','1995-06-07','A+','7468'], ['Daniel Wong','M','2001-12-19','AB+','1533'],
    ['Siti Hana','F','1997-10-11','O-','9264'], ['Kavitha Raj','F','1985-02-05','A-','6160']
  ]) register({ FullName, Gender, DateOfBirth: new Date(DateOfBirth), BloodType,
    ICNumber: DateOfBirth.slice(2).replaceAll('-', '') + '-14-' + suffix, CreatedBy: 3,
    ClinicalNotes: suffix === '5562' ? 'Follow-up in two weeks.' : null });
  const find = name => users.find(u => u.Username.toLowerCase() === name.toLowerCase());
  const masked = p => 'XXXXXX-XX-' + p.ICNumber.slice(-4);
  return {
    async close() {},
    async run(role, operation, args = {}) {
      const u = users[args.UserId - 1];
      const p = patients.get(args.PatientId);
      switch (operation) {
        case 'Auth_GetUser': return [find(args.Username)];
        case 'Auth_RecordLogin':
          if (args.Success) {
            u.LockoutEndUtc = null;
            u.FailedLoginCount = 0;
            u.LastLoginUtc = now();
          } else if (++u.FailedLoginCount >= 5) u.LockoutEndUtc = new Date(Date.now() + 900000);
          break;
        case 'Auth_ChangePassword': u.PasswordHash = args.NewPasswordHash; break;
        case 'User_Create':
          if (find(args.Username)) throw Object.assign(new Error('Duplicate'), { number: 2627 });
          return addUser(args);
        case 'User_List': return users.map(({ PasswordHash, ...row }) => row);
        case 'User_SetActive': Object.assign(u, { IsActive: args.IsActive, FailedLoginCount: 0, LockoutEndUtc: null }); break;
        case 'Patient_Create': return register(args);
        case 'Patient_List': return Array.from(patients.values()).reverse()
          .filter(row => row.FullName.toLowerCase().includes((args.Search || '').toLowerCase()))
          .map(row => ({ PatientId: row.PatientId, FullName: row.FullName, Gender: row.Gender,
            DateOfBirth: row.DateOfBirth, ICMasked: masked(row), BloodType: row.BloodType, CreatedAtUtc: row.CreatedAtUtc }));
        case 'Patient_GetBasic': return p ? [{ ...p, ICNumber: masked(p), ClinicalNotes: null }] : [];
        case 'Patient_GetClinical': return p ? [{ ...p }] : [];
        case 'Patient_UpdateClinical': p.ClinicalNotes = args.ClinicalNotes; break;
        case 'Patient_Delete': return [{ RowsDeleted: Number(patients.delete(args.PatientId)) }];
        case 'Audit_Write':
          events.unshift({ ...args, AuditId: events.length + 1, DbLogin: 'Demo ' + role, EventTimeUtc: now() });
          break;
        case 'Audit_List': return events.slice(0, args.Top);
        default: throw new Error('Unknown operation');
      }
      return [];
    }
  };
}
