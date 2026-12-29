import test from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { buildApp } from '../src/app.js';
import { createDemo } from '../src/demo.js';

async function fixture(t) {
  let time = Date.now();
  const origin = 'http://127.0.0.1:3000';
  const app = buildApp(await createDemo(), { origin, demo: true, clock: () => time });
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => server.close());
  const url = 'http://127.0.0.1:' + server.address().port + '/api/';
  function client() {
    let cookie = '';
    async function call(path, method = 'GET', data = {}, status = 200, requestOrigin = origin) {
      const response = await fetch(url + path, {
        method, headers: { 'Content-Type': 'application/json', 'X-Clinic-Request': '1', origin: requestOrigin, cookie },
        body: method === 'GET' ? undefined : JSON.stringify(data)
      });
      assert.equal(response.status, status, method + ' ' + path);
      if (response.headers.has('set-cookie')) {
        const header = response.headers.get('set-cookie');
        assert.match(header, /HttpOnly/);
        assert.match(header, /SameSite=Strict/);
        cookie = header.split(';')[0];
      }
      return response.json();
    }
    call.login = (Username, Password = 'PreviewOnly!7', code = 200) => call('login', 'POST', { Username, Password }, code);
    return call;
  }
  return { client, advance: minutes => { time += minutes * 60000; } };
}

test('Patient registration, role checks, note privacy, deletion and audit', async t => {
  const { client } = await fixture(t);
  const admin = client(), doctor = client(), reception = client();
  await admin('patients', 'GET', {}, 401);
  await admin.login('admin');
  await doctor.login('dr.tan');
  await reception.login('recep.aisyah');
  const patient = { FullName: 'Example Patient', Gender: 'F', DateOfBirth: '1999-04-05', ICNumber: '990405-01-1234' };
  await doctor('patients', 'POST', patient, 403);
  await reception('patients', 'POST', { ...patient, CreatedBy: 1 }, 400);
  await reception('patients', 'POST', { ...patient, ICNumber: '123' }, 400);
  const { PatientId } = await reception('patients', 'POST', patient, 201);
  const path = 'patients/' + PatientId;
  const rows = await doctor('patients?search=Example');
  assert.equal(rows.length, 1);
  assert.equal(rows[0].ICMasked, 'XXXXXX-XX-1234');
  assert.equal(rows[0].ICNumber, undefined);
  await doctor(path + '/notes', 'PUT', { ClinicalNotes: 'Check again' });
  assert.equal((await doctor(path)).ClinicalNotes, 'Check again');
  assert.equal((await doctor(path)).ICNumber, patient.ICNumber);
  for (const staff of [admin, reception]) {
    const details = await staff(path);
    assert.equal(details.ClinicalNotes, undefined);
    assert.equal(details.ICNumber, rows[0].ICMasked);
    await staff(path + '/notes', 'PUT', { ClinicalNotes: 'Other' }, 403);
  }
  for (const staff of [doctor, reception]) {
    await staff('users', 'GET', {}, 403);
    await staff('audit', 'GET', {}, 403);
    await staff(path, 'DELETE', {}, 403);
  }
  await admin(path, 'DELETE');
  await admin(path, 'GET', {}, 404);
  const audit = await admin('audit');
  for (const name of ['ACCESS_DENIED','PATIENT_CREATE','PATIENT_DELETE','PATIENT_NOTES_UPDATE']) {
    assert.ok(audit.some(e => e.Action === name));
  }
  assert.ok(!JSON.stringify(audit).includes('Check again'));
});

test('Staff accounts, status changes, password rotation and session expiry', async t => {
  const { client, advance } = await fixture(t);
  const admin = client(), staff = client();
  const me = await admin.login('admin');
  await admin('users/' + me.UserId, 'PATCH', { IsActive: false }, 400);
  const data = { Username: 'test.user', FullName: 'Test User', Role: 'Doctor', Password: 'ExampleOnly!9' };
  await admin('users', 'POST', { ...data, Password: 'weak' }, 400);
  const { UserId } = await admin('users', 'POST', data, 201);
  assert.ok((await admin('users')).every(v => !v.PasswordHash));
  await staff.login(data.Username, data.Password);
  await admin('users/' + UserId, 'PATCH', { IsActive: false });
  await staff('patients', 'GET', {}, 401);
  await admin('users/' + UserId, 'PATCH', { IsActive: true });
  await staff.login(data.Username, data.Password);
  const NewPassword = 'NewExample!99';
  await staff('password', 'POST', { CurrentPassword: data.Password, NewPassword });
  await staff('patients', 'GET', {}, 401);
  await staff.login(data.Username, NewPassword);
  advance(18);
  await staff('patients');
  advance(19);
  await staff('patients');
  advance(21);
  await staff('patients', 'GET', {}, 401);
});

test('Cross-origin form rejection, logout and lockout', async t => {
  const { client } = await fixture(t);
  const call = client();
  await call('login', 'POST', {}, 403, 'https://example.invalid');
  await call.login('admin');
  await call('logout', 'POST');
  await call('patients', 'GET', {}, 401);
  for (let n = 0; n < 5; n++) await call.login('admin', 'incorrect', 401);
  await call.login('admin', 'PreviewOnly!7', 401);
});
