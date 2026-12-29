import express from 'express';
import helmet from 'helmet';
import { rateLimit } from 'express-rate-limit';
import { randomBytes } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { ZodError } from 'zod';
import { verifyPassword, hashPassword } from './password.js';
import * as schema from './validation.js';

const publicDir = fileURLToPath(new URL('../public/', import.meta.url));
const idle = 20 * 60 * 1000;
const deny = (res, status, error) => res.status(status).json({ error });
const token = () => randomBytes(32).toString('base64url');

export function buildApp(db, { origin, demo = false, clock = Date.now }) {
  const app = express();
  const secure = origin.startsWith('https://');
  const cookieName = secure ? '__Host-Clinic' : 'ClinicLocal';
  const cookie = { httpOnly: true, sameSite: 'strict', secure, path: '/' };
  const sessions = new Map();
  const sweep = setInterval(() => {
    for (const [key, s] of sessions) if (s.expires <= clock()) sessions.delete(key);
  }, 60000);
  sweep.unref();
  function revoke(userId) {
    for (const [key, s] of sessions) if (s.user.UserId === userId) sessions.delete(key);
  }
  app.disable('x-powered-by');
  app.use(helmet({
    strictTransportSecurity: secure,
    contentSecurityPolicy: { directives: {
      defaultSrc: ["'self'"], frameAncestors: ["'none'"], objectSrc: ["'none'"],
      scriptSrc: ["'self'"], styleSrc: ["'self'"], upgradeInsecureRequests: secure ? [] : null
    }}
  }));
  app.use(express.static(publicDir, { dotfiles: 'deny', maxAge: 0 }));
  const api = express.Router();
  app.use('/api', api);
  api.use((req, res, next) => {
    res.set('Cache-Control', 'no-store');
    if (req.method !== 'GET' && (req.get('origin') !== origin ||
        req.get('X-Clinic-Request') !== '1' || !req.is('application/json'))) {
      return deny(res, 403, 'Please use the clinic website to submit this form.');
    }
    req.key = req.headers.cookie?.split(/; */).find(c => c.startsWith(cookieName + '='))?.slice(cookieName.length + 1);
    req.session = sessions.get(req.key);
    if (req.session?.expires <= clock()) {
      sessions.delete(req.key);
      req.session = null;
    }
    req.user = req.session?.user;
    req.audit = (Action, id, Details, username = req.user?.Username) => db.run(req.user?.Role || 'Auth',
      'Audit_Write', { Username: username, Action, EntityId: id == null ? null : String(id), Details, IpAddress: req.ip });
    next();
  });
  api.use(express.json({ limit: '16kb' }));
  api.get('/session', (req, res) => res.json({ user: req.user || null, demo }));
  const limit = rateLimit({ windowMs: 60000, limit: 10, standardHeaders: true, legacyHeaders: false,
    message: { error: 'Too many attempts. Please wait one minute.' } });
  api.post('/login', limit, async (req, res) => {
    const { Username, Password } = schema.login.parse(req.body);
    const [staff] = await db.run('Auth', 'Auth_GetUser', { Username });
    const matches = await verifyPassword(Password, staff?.PasswordHash);
    const blocked = staff && (!staff.IsActive || !schema.roles.includes(staff.Role) ||
      new Date(staff.LockoutEndUtc || 0).getTime() > clock());
    if (staff && !blocked) {
      await db.run('Auth', 'Auth_RecordLogin', { UserId: staff.UserId, Success: matches });
    }
    if (!matches || blocked) {
      await req.audit(blocked ? 'LOGIN_BLOCKED' : 'LOGIN_FAILED', staff?.UserId, null, Username);
      return deny(res, 401, 'Sign-in failed. Check your credentials or contact an administrator.');
    }
    const { UserId, FullName, Role } = staff;
    const user = { UserId, Username: staff.Username, FullName, Role };
    await req.audit('LOGIN_SUCCESS', UserId, Role, staff.Username);
    sessions.delete(req.key);
    const key = token();
    sessions.set(key, { user, expires: clock() + idle });
    res.cookie(cookieName, key, cookie).json(user);
  });
  api.use((req, res, next) => {
    if (!req.user) return deny(res, 401, 'Please sign in again.');
    req.session.expires = clock() + idle;
    req.run = (name, args) => db.run(req.user.Role, name, args);
    next();
  });
  const allow = (...roles) => async (req, res, next) => {
    if (roles.includes(req.user.Role)) return next();
    await req.audit('ACCESS_DENIED', null, req.method + ' ' + req.route.path);
    deny(res, 403, 'Your role does not allow this action.');
  };
  const admin = allow('Admin');
  api.post('/logout', async (req, res) => {
    sessions.delete(req.key);
    res.clearCookie(cookieName, cookie);
    await req.audit('LOGOUT');
    res.json({ ok: true });
  });
  api.post('/password', limit, async (req, res) => {
    const { CurrentPassword, NewPassword } = schema.change.parse(req.body);
    const { Username, UserId } = req.user;
    const [staff] = await db.run('Auth', 'Auth_GetUser', { Username });
    if (!staff?.IsActive || !await verifyPassword(CurrentPassword, staff.PasswordHash)) {
      await req.audit('PASSWORD_CHANGE_FAILED', UserId);
      return deny(res, 400, 'Current password is incorrect.');
    }
    await db.run('Auth', 'Auth_ChangePassword', { UserId, NewPasswordHash: await hashPassword(NewPassword) });
    revoke(UserId);
    res.clearCookie(cookieName, cookie);
    await req.audit('PASSWORD_CHANGED', UserId);
    res.json({ ok: true });
  });
  api.get('/patients', async (req, res) => {
    const Search = schema.search.parse(req.query.search ?? '') || null;
    const rows = await req.run('Patient_List', { Search });
    await req.audit('PATIENT_LIST');
    res.json(rows);
  });
  api.post('/patients', allow('Receptionist', 'Admin'), async (req, res) => {
    const fields = schema.patient.parse(req.body);
    const [created] = await req.run('Patient_Create', { ...fields, CreatedBy: req.user.UserId });
    await req.audit('PATIENT_CREATE', created.PatientId);
    res.status(201).json(created);
  });
  api.get('/patients/:id', async (req, res) => {
    const PatientId = schema.id.parse(req.params.id);
    const clinical = req.user.Role === 'Doctor';
    const [row] = await req.run(clinical ? 'Patient_GetClinical' : 'Patient_GetBasic', { PatientId });
    if (!row) return deny(res, 404, 'Patient not found.');
    if (!clinical) {
      delete row.ClinicalNotes;
      row.ICNumber = 'XXXXXX-XX-' + row.ICNumber.slice(-4);
    }
    await req.audit(clinical ? 'PATIENT_VIEW_CLINICAL' : 'PATIENT_VIEW', PatientId);
    res.json(row);
  });
  api.put('/patients/:id/notes', allow('Doctor'), async (req, res) => {
    const PatientId = schema.id.parse(req.params.id);
    const { ClinicalNotes } = schema.notes.parse(req.body);
    const [found] = await req.run('Patient_GetBasic', { PatientId });
    if (!found) return deny(res, 404, 'Patient not found.');
    await req.run('Patient_UpdateClinical', { PatientId, ClinicalNotes, UpdatedBy: req.user.UserId });
    await req.audit('PATIENT_NOTES_UPDATE', PatientId);
    res.json({ ok: true });
  });
  api.delete('/patients/:id', admin, async (req, res) => {
    const PatientId = schema.id.parse(req.params.id);
    const [result] = await req.run('Patient_Delete', { PatientId });
    if (!result.RowsDeleted) return deny(res, 404, 'Patient not found.');
    await req.audit('PATIENT_DELETE', PatientId);
    res.json({ ok: true });
  });
  api.get('/users', admin, async (req, res) => res.json(await req.run('User_List')));
  api.post('/users', admin, async (req, res) => {
    const { Password, ...fields } = schema.user.parse(req.body);
    const [created] = await req.run('User_Create', { ...fields, PasswordHash: await hashPassword(Password) });
    await req.audit('USER_CREATE', created.UserId, fields.Role);
    res.status(201).json(created);
  });
  api.patch('/users/:id', admin, async (req, res) => {
    const UserId = schema.id.parse(req.params.id);
    const { IsActive } = schema.toggle.parse(req.body);
    if (UserId === req.user.UserId) return deny(res, 400, 'You cannot disable your own account.');
    if (!(await req.run('User_List')).some(row => row.UserId === UserId)) return deny(res, 404, 'User not found.');
    await req.run('User_SetActive', { UserId, IsActive });
    revoke(UserId);
    await req.audit(IsActive ? 'USER_ENABLE' : 'USER_DISABLE', UserId);
    res.json({ ok: true });
  });
  api.get('/audit', admin, async (req, res) => res.json(await req.run('Audit_List', { Top: 200 })));
  api.use((_req, res) => deny(res, 404, 'Unknown operation.'));
  app.use((err, _req, res, _next) => {
    if (err instanceof ZodError) {
      const field = err.issues[0].path[0] || 'input';
      return deny(res, 400, 'Check the value for ' + field + '.');
    }
    if (err.status === 400 || err.status === 413) return deny(res, err.status, 'Invalid request.');
    if ([2601, 2627].includes(err.number)) return deny(res, 409, 'That username is already taken.');
    console.error('Request failed:', err.code || err.name);
    deny(res, 500, 'The request could not be completed. Check the current record before retrying.');
  });
  return app;
}
