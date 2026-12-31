// deno test supabase/functions/create-driver/password_test.ts
import assert from 'node:assert/strict';
import { ALPHABET, normalizeEmail, temporaryPassword } from './password.ts';

Deno.test('le mot de passe a la longueur demandée et n\'utilise que l\'alphabet', () => {
  for (let i = 0; i < 1000; i++) {
    const p = temporaryPassword();
    assert.equal(p.length, 14);
    for (const c of p) assert.ok(ALPHABET.includes(c), c);
  }
});

Deno.test('deux mots de passe successifs diffèrent', () => {
  const seen = new Set(Array.from({ length: 1000 }, () => temporaryPassword()));
  assert.equal(seen.size, 1000);
});

Deno.test('les emails sont normalisés ou refusés', () => {
  assert.equal(normalizeEmail('  Conducteur@Alpha.TEST '), 'conducteur@alpha.test');
  assert.equal(normalizeEmail('sans-arobase'), null);
  assert.equal(normalizeEmail('a@b'), null);
  assert.equal(normalizeEmail(42), null);
  assert.equal(normalizeEmail('a'.repeat(250) + '@b.fr'), null);
});
