import { z } from 'zod';

export const id = z.string().regex(/^[1-9]\d{0,9}$/).transform(Number).pipe(z.int().max(2147483647));
const username = z.string().trim().min(3).max(50).regex(/^[a-zA-Z0-9._]+$/);
const password = z.string().min(1).max(128);
const strong = password.min(12).regex(/[A-Z]/).regex(/[a-z]/).regex(/[0-9]/).regex(/[^a-zA-Z0-9]/);
const FullName = z.string().trim().min(2).max(100).regex(/^[A-Za-z][A-Za-z './@-]*$/);
export const roles = ['Admin', 'Doctor', 'Receptionist'];
export const login = z.strictObject({ Username: username, Password: password });
export const change = z.strictObject({ CurrentPassword: password, NewPassword: strong });
export const user = z.strictObject({ Username: username, FullName, Role: z.enum(roles), Password: strong });
export const toggle = z.strictObject({ IsActive: z.boolean() });
export const notes = z.strictObject({ ClinicalNotes: z.string().max(2000).regex(/^[^<>]*$/) });
export const search = z.string().trim().max(100);
const optional = type => type.or(z.literal('')).nullish().transform(v => v || null);
export const patient = z.strictObject({
  FullName,
  Gender: z.enum(['M', 'F']),
  DateOfBirth: z.iso.date().refine(v => v >= '1900-01-01' && v <= new Date().toISOString().slice(0,10))
    .transform(v => new Date(v + 'T00:00:00Z')),
  ICNumber: z.string().regex(/^\d{6}-\d{2}-\d{4}$/),
  Phone: optional(z.string().regex(/^0\d{1,2}-?\d{7,8}$/)),
  Address: optional(z.string().max(300).regex(/^[A-Za-z0-9 ,./#'()-]+$/)),
  BloodType: optional(z.string().regex(/^(A|B|AB|O)[+-]$/)),
  Allergies: optional(z.string().max(200).regex(/^[A-Za-z0-9 ,.()/\-]+$/))
});
