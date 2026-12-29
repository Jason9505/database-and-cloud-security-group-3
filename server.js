import { createServer } from 'node:https';
import { readFileSync } from 'node:fs';
import { buildApp } from './src/app.js';

const demo = process.argv.includes('--demo');
const env = process.env;
if (demo && env.NODE_ENV === 'production') throw new Error('Demo disabled in production');
const host = demo ? '127.0.0.1' : env.HOST || '127.0.0.1';
const port = Number(env.PORT || (demo ? 3000 : 3443));
const secure = !demo && !!(env.TLS_PFX || env.TLS_CERT || env.TLS_KEY);
if (!secure && (host !== '127.0.0.1' || env.NODE_ENV === 'production')) {
  throw new Error('Configure TLS before starting outside local development.');
}
const origin = demo ? 'http://127.0.0.1:' + port :
  new URL(env.APP_ORIGIN || (secure ? 'https://' : 'http://') + host + ':' + port).origin;
if (!origin.startsWith(secure ? 'https://' : 'http://')) throw new Error('Check APP_ORIGIN and TLS settings.');
const tls = !secure ? null : env.TLS_PFX ?
  { pfx: readFileSync(env.TLS_PFX), passphrase: env.TLS_PASSPHRASE } :
  { cert: readFileSync(env.TLS_CERT), key: readFileSync(env.TLS_KEY) };
const db = demo ? await (await import('./src/demo.js')).createDemo() :
  await (await import('./src/database.js')).connectDatabase();
const app = buildApp(db, { origin, demo });
const server = secure ? createServer(tls, app).listen(port, host) : app.listen(port, host);
server.on('listening', () => console.log(demo ? 'Local demo' : 'ClinicDB', origin));
function stop() {
  server.close(async () => { await db.close(); process.exit(0); });
}
process.once('SIGINT', stop);
process.once('SIGTERM', stop);
