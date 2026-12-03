import 'reflect-metadata';
import assert from 'node:assert/strict';
import { it } from 'node:test';
import {
  demoAccountInput,
  DemoAccountController,
} from '../src/accounts/demo-account.controller.js';
import type { AuthenticatedRequest } from '../src/auth/auth.types.js';
import type { DatabaseService } from '../src/database/database.service.js';
import type { Environment } from '../src/config/environment.js';
const saving = {
  type: 'saving',
  reason: ' demo view ',
  syntheticConfirmed: true,
};
const mortgage = {
  ...saving,
  type: 'mortgage',
  principalMinor: '1000000',
  termMonths: 3,
  firstDueOn: '2026-12-01',
};
const intervalMortgage = {
  ...saving,
  type: 'mortgage',
  principalMinor: '1000000',
  termMonths: 3,
  paymentInterval: 'biweekly',
};
void it('demo inputs normalize reasons and preserve exact integer principal', () => {
  assert.deepEqual(demoAccountInput(saving), {
    ...saving,
    reason: 'demo view',
  });
  assert.deepEqual(demoAccountInput(mortgage), {
    ...mortgage,
    reason: 'demo view',
  });
  assert.equal(
    demoAccountInput({ ...mortgage, firstDueOn: '2028-02-29' }).type,
    'mortgage',
  );
});
void it('demo inputs reject money injection, invalid dates and missing acknowledgement', () => {
  for (const patch of [
    { type: 'checking' },
    { balanceMinor: '1' },
    { syntheticConfirmed: false },
    { reason: 'x' },
    { reason: 'line\nbreak' },
  ])
    assert.throws(() => demoAccountInput({ ...saving, ...patch }));
  for (const patch of [
    { principalMinor: '0' },
    { principalMinor: '1', termMonths: 2 },
    { principalMinor: '01' },
    { principalMinor: 100 },
    { principalMinor: '1000000000001' },
    { principalMinor: '1.2' },
    { termMonths: 0 },
    { termMonths: 361 },
    { termMonths: 1.5 },
    { firstDueOn: '2026-02-29' },
    { firstDueOn: '2026-04-31' },
    { firstDueOn: '1999-12-31' },
    { firstDueOn: '2101-01-01' },
    { firstDueOn: 'bad' },
  ])
    assert.throws(() => demoAccountInput({ ...mortgage, ...patch }));
});
void it('accepts an exact new mortgage interval without changing legacy normalized fields', () => {
  assert.deepEqual(demoAccountInput(intervalMortgage), {
    ...intervalMortgage,
    reason: 'demo view',
  });
  for (const paymentInterval of [
    'weekly',
    ['monthly'],
    null,
    true,
    { toString: 'monthly' },
  ]) {
    assert.throws(() =>
      demoAccountInput({ ...intervalMortgage, paymentInterval }),
    );
  }
  assert.throws(() =>
    demoAccountInput({ ...mortgage, paymentInterval: 'monthly' }),
  );
  assert.throws(() =>
    demoAccountInput({ ...saving, paymentInterval: 'monthly' }),
  );
});
void it('demo endpoint denies customers, production and hosted Auth before touching the database', async () => {
  const db = {
    transaction: () => {
      throw new Error('must not access DB');
    },
  } as unknown as DatabaseService;
  for (const [role, nodeEnv, supabaseUrl] of [
    ['customer', 'development', 'http://127.0.0.1:45321'],
    ['officer', 'production', 'http://localhost:45321'],
    ['officer', 'development', 'https://example.supabase.co'],
  ]) {
    const api = new DemoAccountController(db, {
      nodeEnv,
      supabaseUrl,
    } as Environment);
    await assert.rejects(
      api.create({ user: { role } } as AuthenticatedRequest, 'bad', 'bad', {}),
      (e) => (e as { getStatus(): number }).getStatus() === 403,
    );
  }
});
void it('demo endpoint admits officers on the explicit hosted sandbox only', async () => {
  const db = {
    transaction: () => {
      throw new Error('must not access DB');
    },
  } as unknown as DatabaseService;
  const hosted = {
    nodeEnv: 'production',
    supabaseUrl: 'https://project-ref.supabase.co',
    demoDeployment: 'hosted-sandbox',
  } as Environment;
  const status = (e: unknown) => (e as { getStatus(): number }).getStatus();
  // Past the environment guard, input validation (400) runs before any DB use.
  await assert.rejects(
    new DemoAccountController(db, hosted).create(
      { user: { role: 'officer' } } as AuthenticatedRequest,
      'bad',
      'bad',
      {},
    ),
    (e) => status(e) === 400,
  );
  await assert.rejects(
    new DemoAccountController(db, hosted).create(
      { user: { role: 'customer' } } as AuthenticatedRequest,
      'bad',
      'bad',
      {},
    ),
    (e) => status(e) === 403,
  );
});
