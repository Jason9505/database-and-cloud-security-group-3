const $ = (query, root = document) => root.querySelector(query);
const view = $('#view');
const header = $('header');
const status = $('#message');
let user, demo, pageVersion = 0;

function el(tag, text, cls) {
  const element = document.createElement(tag);
  if (text != null) element.textContent = text;
  if (cls) element.className = cls;
  return element;
}
function link(label, path, cls) {
  const a = el('a', label, cls);
  a.href = '#' + path;
  return a;
}
function notify(message, error = false) {
  status.textContent = message;
  status.hidden = !message;
  status.className = error ? 'error' : '';
  if (message) window.scrollTo(0, 0);
}
function failure(err) {
  if (err.expired) {
    user = null;
    render();
  }
  notify(err.message, true);
}
async function api(path, method = 'GET', data = {}) {
  const options = { method };
  if (method !== 'GET') {
    options.headers = { 'Content-Type': 'application/json', 'X-Clinic-Request': '1' };
    options.body = JSON.stringify(data);
  }
  const res = await fetch('/api/' + path, options);
  const result = await res.json();
  if (!res.ok) throw Object.assign(new Error(result.error), { expired: res.status === 401 && path !== 'login' });
  return result;
}
function action(button, fn) {
  button.onclick = async () => {
    button.disabled = true;
    try { await fn(); } catch (e) { failure(e); } finally { button.disabled = false; }
  };
  return button;
}
function submit(form, fn) {
  form.onsubmit = async event => {
    event.preventDefault();
    const button = $('button', form);
    if (button.disabled) return;
    button.disabled = true;
    notify('');
    try { await fn(Object.fromEntries(new FormData(form))); }
    catch (err) { failure(err); } finally { button.disabled = false; }
  };
}
function go(page, message) {
  history.pushState(null, '', '#' + page);
  render();
  if (message) notify(message);
}
function title(parent, heading, extra) {
  const bar = el('div', null, 'title');
  bar.append(el('h1', heading));
  if (extra) bar.append(extra);
  parent.append(bar);
}
function table(parent, labels, rows, empty = 'No results found.') {
  const panel = el('div', null, 'grid');
  const t = el('table');
  const tr = t.createTHead().insertRow();
  for (const label of labels) tr.append(el('th', label));
  const body = t.createTBody();
  for (const values of rows) {
    const row = body.insertRow();
    for (const v of values) row.insertCell().append(v || '—');
  }
  panel.append(t);
  if (!rows.length) panel.append(el('p', empty, 'empty'));
  parent.append(panel);
}
const date = value => value ? new Date(value).toLocaleDateString('en-GB', {
  day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC'
}) : '—';
const badge = text => el('span', text, 'badge');
const template = id => $('#' + id).content.firstElementChild.cloneNode(true);

function login() {
  const panel = template('login');
  const form = $('#credentials', panel);
  $('#preview', panel).hidden = !demo;
  if (demo) {
    for (const b of panel.querySelectorAll('[data-account]')) {
      b.onclick = () => {
        form.elements.Username.value = b.dataset.account;
        form.elements.Password.value = 'PreviewOnly!7';
        form.requestSubmit();
      };
    }
  }
  submit(form, async data => {
    user = await api('login', 'POST', data);
    go('patients');
  });
  view.replaceChildren(panel);
}
action($('#logout'), async () => {
  await api('logout', 'POST');
  user = null;
  go('login');
});

async function directory(parent) {
  const canCreate = ['Admin', 'Receptionist'].includes(user.Role);
  title(parent, 'Patients', canCreate ? link('+ Register patient', 'register', 'button') : null);
  const tools = el('form', null, 'tools');
  const field = el('input');
  field.placeholder = 'Search by patient name';
  field.setAttribute('aria-label', 'Patient name');
  field.type = 'search';
  field.maxLength = 100;
  const count = el('span');
  tools.append(field, el('button', 'Search', 'outline'), count);
  const results = el('div');
  parent.append(tools, results);
  async function search() {
    const list = await api('patients?search=' + encodeURIComponent(field.value));
    count.textContent = list.length + (list.length === 1 ? ' patient' : ' patients');
    results.replaceChildren();
    table(results, ['Patient', 'ID', 'Gender', 'Date of birth', 'IC number', 'Blood type', ''], list.map(p => {
      const name = link(p.FullName, 'patient/' + p.PatientId, 'name');
      const initials = p.FullName.split(/\s+/).slice(0, 2).map(s => s[0]).join('');
      name.prepend(el('span', initials.toUpperCase(), 'avatar'));
      return [name, String(p.PatientId), p.Gender === 'F' ? 'Female' : 'Male', date(p.DateOfBirth),
        p.ICMasked, p.BloodType && badge(p.BloodType), link('View →', 'patient/' + p.PatientId)];
    }), 'No matching patients. Try another name.');
  }
  submit(tools, search);
  field.onsearch = () => { if (!field.value) tools.requestSubmit(); };
  await search();
}
async function detail(parent, id) {
  const p = await api('patients/' + id);
  parent.append(link('← All patients', 'patients'));
  title(parent, p.FullName, badge('Patient ' + id));
  const dl = el('dl', null, 'panel');
  for (const [key, value] of Object.entries({
    'IC number': p.ICNumber, 'Date of birth': date(p.DateOfBirth), Gender: p.Gender === 'F' ? 'Female' : 'Male',
    Phone: p.Phone, Address: p.Address, 'Blood type': p.BloodType, Allergies: p.Allergies, 'Registered by': p.CreatedBy
  })) {
    const pair = el('div');
    pair.append(el('dt', key), el('dd', value || '—'));
    dl.append(pair);
  }
  parent.append(dl);
  if (user.Role === 'Doctor') {
    const form = el('form', null, 'panel');
    const label = el('label', 'Clinical notes');
    const notes = el('textarea');
    notes.name = 'ClinicalNotes';
    notes.maxLength = 2000;
    notes.value = p.ClinicalNotes || '';
    label.append(notes);
    form.append(label, el('button', 'Save notes'));
    submit(form, async data => {
      await api('patients/' + id + '/notes', 'PUT', data);
      notify('Clinical notes saved.');
    });
    parent.append(form);
  } else {
    parent.append(el('p', 'Only doctors can view clinical notes and full IC numbers.'));
  }
  if (user.Role === 'Admin') {
    const dialog = $('dialog');
    parent.append(action(el('button', 'Delete patient', 'danger'), async () => {
      $('#confirm-text').textContent = 'This permanently removes ' + p.FullName + ' (ID ' + id + ') from the patient list.';
      dialog.returnValue = '';
      dialog.showModal();
      await new Promise(resolve => dialog.addEventListener('close', resolve, { once: true }));
      if (dialog.returnValue === 'delete') {
        await api('patients/' + id, 'DELETE');
        go('patients', 'Patient ' + id + ' deleted.');
      }
    }));
  }
}
async function accounts(parent) {
  title(parent, 'Staff accounts', link('+ Add staff', 'new-user', 'button'));
  const list = await api('users');
  table(parent, ['Name', 'Username', 'Role', 'Status', 'Last login', ''], list.map(u => [
    u.FullName, u.Username, u.Role, u.IsActive ? badge('Active') : 'Disabled', date(u.LastLoginUtc),
    u.UserId === user.UserId ? 'You' : action(el('button', u.IsActive ? 'Disable' : 'Enable', 'outline'), async () => {
      await api('users/' + u.UserId, 'PATCH', { IsActive: !u.IsActive });
      go('users', 'Staff account updated.');
    })
  ]));
}
async function page(parent, route, id) {
  if (route === 'patients') return directory(parent);
  if (route === 'patient' && /^\d+$/.test(id)) return detail(parent, id);
  if (route === 'users' && user.Role === 'Admin') return accounts(parent);
  if (route === 'audit' && user.Role === 'Admin') {
    title(parent, 'Audit log', el('small', 'Latest 200 events'));
    const events = await api('audit');
    table(parent, ['Time (UTC)', 'Username', 'Action', 'Record ID', 'Database login'], events.map(e =>
      [new Date(e.EventTimeUtc).toISOString().slice(0, 19).replace('T', ' '), e.Username, e.Action, e.EntityId, e.DbLogin]));
    return;
  }
  if (route === 'register' && user.Role !== 'Doctor') {
    title(parent, 'Register patient');
    const form = template(route);
    form.elements.DateOfBirth.max = new Date().toISOString().slice(0, 10);
    submit(form, async data => {
      const result = await api('patients', 'POST', data);
      go('patients', 'Registered ' + data.FullName + ' with patient ID ' + result.PatientId + '.');
    });
    parent.append(form);
    return;
  }
  if (route === 'new-user' && user.Role === 'Admin') {
    title(parent, 'Add staff');
    const form = template(route);
    submit(form, async data => {
      await api('users', 'POST', data);
      go('users', 'Staff account created.');
    });
    parent.append(form);
    return;
  }
  if (route === 'password') {
    title(parent, 'Change password');
    const form = template(route);
    submit(form, async ({ Confirm, ...data }) => {
      if (Confirm !== data.NewPassword) throw new Error('The new passwords do not match.');
      await api('password', 'POST', data);
      user = null;
      go('login', 'Password changed. Sign in again.');
    });
    parent.append(form);
    return;
  }
  parent.append(el('h1', 'Page unavailable'), link('Return to patients', 'patients'));
}
async function render() {
  const version = ++pageVersion;
  notify('');
  header.hidden = $('footer').hidden = !user;
  view.replaceChildren();
  if (!user) return login();
  const [route, id] = (location.hash.slice(1) || 'patients').split('/');
  $('#identity').replaceChildren(user.Username, badge(user.Role));
  $('#mode').textContent = demo ? 'Local demo · Fictional records' : 'ClinicDB · Access is logged';
  const nav = $('nav');
  nav.replaceChildren(link('Patients', 'patients'));
  if (user.Role === 'Admin') nav.append(link('Users', 'users'), link('Audit log', 'audit'));
  nav.append(link('Change password', 'password'));
  const selected = ({ register: 'patients', patient: 'patients', 'new-user': 'users' })[route] || route;
  for (const a of nav.children) if (a.hash === '#' + selected) a.setAttribute('aria-current', 'page');
  const section = el('section');
  try {
    await page(section, route, id);
    if (version === pageVersion) view.replaceChildren(section);
  } catch (err) {
    if (version === pageVersion) failure(err);
  }
}
window.addEventListener('hashchange', render);
window.addEventListener('pageshow', event => { if (event.persisted) location.reload(); });
try {
  ({ user, demo } = await api('session'));
  await render();
} catch (err) { view.replaceChildren(); failure(err); }
