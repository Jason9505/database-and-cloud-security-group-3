import { pbkdf2, randomBytes, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';

const derive = promisify(pbkdf2);
const iterations = 210000;

export async function hashPassword(password) {
  const salt = randomBytes(16);
  const key = await derive(password, salt, iterations, 32, 'sha512');
  return ['PBKDF2-SHA512', iterations, salt.toString('base64'), key.toString('base64')].join('$');
}

export async function verifyPassword(password, stored) {
  const [format, rounds, salt, key] = (stored || '').split('$');
  const expected = Buffer.from(key || '', 'base64');
  const valid = format === 'PBKDF2-SHA512' && Number(rounds) === iterations && expected.length === 32 && !!salt;
  // Do the same amount of work even for a username that does not exist.
  const actual = await derive(password, Buffer.from(salt || '', 'base64'), iterations, 32, 'sha512');
  return valid && timingSafeEqual(actual, expected);
}
