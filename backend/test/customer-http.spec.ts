import 'reflect-metadata';
import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { Test } from '@nestjs/testing';
import type { INestApplication } from '@nestjs/common';
import type { Server } from 'node:http';
import type { PoolClient } from 'pg';
import request from 'supertest';
import { AppModule } from '../src/app.module.js';
import { configureApp } from '../src/configure-app.js';
import { ENVIRONMENT } from '../src/config/config.module.js';
import { readEnvironment } from '../src/config/environment.js';
import { DatabaseService } from '../src/database/database.service.js';
import { SupabaseAuthService } from '../src/auth/supabase-auth.service.js';
import type { UserProfileRow } from '../src/profiles/profiles.repository.js';

const id = 'b3000000-0000-4000-8000-000000000001';
const targetId = 'b3000000-0000-4000-8000-000000000002';
const validCreate = {
  email: 'new@example.invalid',
  displayName: 'New Customer',
  phone: null,
  address: null,
  initialPassword: 'Synthetic-initial-password',
};

void describe('customer HTTP permission/input boundaries (database/Auth fakes)', () => {
  let app: INestApplication;
  let server: Server;
  let profile: UserProfileRow;
  let mutations: { sql: string; values: unknown[] }[];
  let searches: unknown[][];

  before(async () => {
    const module = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(ENVIRONMENT)
      .useValue(
        readEnvironment({
          NODE_ENV: 'test',
          SUPABASE_URL: 'http://127.0.0.1:54321',
          SUPABASE_PUBLISHABLE_KEY: 'test',
          DATABASE_URL: 'postgresql://nene_api:test@127.0.0.1:54322/postgres',
          DATABASE_SSL_MODE: 'disable',
        }),
      )
      .overrideProvider(SupabaseAuthService)
      .useValue({
        verifyAccessToken: () => ({ id, email: 'self@example.invalid' }),
      })
      .overrideProvider(DatabaseService)
      .useValue({
        query: (sql: string, values: unknown[]) => {
          if (sql.startsWith('SELECT id, display_name, role')) return [profile];
          if (sql.includes('FROM bank.banking_accounts')) {
            assert.deepEqual(values, [id]);
            return [
              {
                id: targetId,
                accountNumber: '100000000001',
                type: 'checking',
                currency: 'VND',
                balanceMinor: '0',
                status: 'active',
              },
              {
                id: 'b3000000-0000-4000-8000-000000000003',
                accountNumber: '100000000002',
                type: 'mortgage',
                currency: 'VND',
                balanceMinor: '0',
                status: 'active',
                principalRemainingMinor: '51000000',
                monthlyDueMinor: '4250000',
                nextDueOn: '2026-12-01',
              },
            ];
          }
          if (sql.includes('FROM bank.user_profiles')) {
            assert.ok(sql.includes("role = 'customer'"));
            assert.ok(sql.includes("status = 'active'"));
            assert.ok(
              sql.includes('ORDER BY display_name, id LIMIT $2 OFFSET $3'),
            );
            searches.push(values);
            return [
              {
                id: targetId,
                email: 'other@example.invalid',
                displayName: 'Other Customer',
                phone: null,
                address: null,
              },
            ];
          }
          throw new Error('Unexpected query');
        },
        transaction: async <T>(work: (client: PoolClient) => Promise<T>) =>
          work({
            query: async (sql: string, values: unknown[]) => {
              mutations.push({ sql, values });
              if (sql.startsWith('UPDATE bank.user_profiles')) {
                assert.ok(sql.includes("role = 'customer'"));
                if (values[0] === targetId) return { rows: [] };
                return {
                  rows: [
                    {
                      displayName: profile.display_name,
                      phone: values[1],
                      address: values[2],
                    },
                  ],
                };
              }
              if (sql.includes('INSERT INTO bank.profile_edit_audit'))
                return { rows: [] };
              if (sql.includes('FROM bank.user_profiles')) return { rows: [] };
              throw new Error('Unexpected mutation');
            },
          } as unknown as PoolClient),
      })
      .compile();
    app = module.createNestApplication();
    app.useLogger(false);
    configureApp(app);
    await app.init();
    server = app.getHttpServer() as Server;
  });
  beforeEach(() => {
    profile = {
      id,
      display_name: 'Self Customer',
      role: 'customer',
      status: 'active',
      phone: null,
      address: null,
    };
    mutations = [];
    searches = [];
  });
  after(async () => {
    await app.close();
  });
  const auth = { Authorization: 'Bearer verified-test-session' };

  void it('history is protected and rejects invalid filters before reading', async () => {
    const path = `/api/v1/me/accounts/${targetId}/history`;
    await request(server)
      .get(path + '?month=2026-11')
      .expect(401);
    await request(server)
      .get(path + '?month=2026-13')
      .set(auth)
      .expect(400);
    await request(server)
      .get(path + '?month=2026-11&month=2026-12')
      .set(auth)
      .expect(400);
    profile.role = 'officer';
    await request(server)
      .get(path + '?month=2026-11')
      .set(auth)
      .expect(403);
    assert.equal(mutations.length, 0);
  });

  void it('protects the demo provisioning route and validates its request key', async () => {
    const path = `/api/v1/officer/customers/${targetId}/demo-accounts`;
    const body = {
      type: 'saving',
      reason: 'Synthetic demo',
      syntheticConfirmed: true,
    };
    await request(server).post(path).send(body).expect(401);
    await request(server)
      .post(path)
      .set(auth)
      .set('Idempotency-Key', id)
      .send(body)
      .expect(403);
    profile.role = 'officer';
    await request(server).post(path).set(auth).send(body).expect(400);
    await request(server)
      .post(path)
      .set(auth)
      .set('Idempotency-Key', id)
      .send({ ...body, balanceMinor: '100' })
      .expect(400);
    assert.equal(mutations.length, 0);
  });

  void it('blocks customer access to every officer operation', async () => {
    await request(server)
      .post('/api/v1/officer/customers')
      .set(auth)
      .send(validCreate)
      .expect(403);
    await request(server)
      .get('/api/v1/officer/customers?query=test')
      .set(auth)
      .expect(403);
    await request(server)
      .get(`/api/v1/officer/customers/${targetId}`)
      .set(auth)
      .expect(403);
    await request(server)
      .patch(`/api/v1/officer/customers/${targetId}`)
      .set(auth)
      .send({})
      .expect(403);
    assert.equal(mutations.length, 0);
  });

  void it('returns own accounts with string money and disables caching', async () => {
    const result = await request(server)
      .get('/api/v1/me/accounts')
      .set(auth)
      .expect(200);
    assert.equal(result.body.accounts[0].balanceMinor, '0');
    assert.equal('biweeklyDueMinor' in result.body.accounts[0], false);
    assert.equal(result.body.accounts[1].monthlyDueMinor, '4250000');
    assert.equal(result.body.accounts[1].biweeklyDueMinor, '1961539');
    assert.equal(result.headers['cache-control'], 'no-store');
    profile.role = 'officer';
    await request(server).get('/api/v1/me/accounts').set(auth).expect(403);
  });

  void it('updates only the verified customer contact and writes the audit atomically', async () => {
    const result = await request(server)
      .patch('/api/v1/me/contact')
      .set(auth)
      .send({ phone: '+84 900 123 456', address: 'Demo address' })
      .expect(200);
    assert.equal(result.body.id, id);
    assert.equal(result.body.email, 'self@example.invalid');
    assert.equal(result.body.phone, '+84 900 123 456');
    assert.equal(result.headers['cache-control'], 'no-store');
    assert.equal(mutations.length, 2);
    assert.equal(mutations[0]?.values[0], id);
    assert.equal(mutations[1]?.values[0], id);
  });

  void it('rejects customer attempts to set IDs, roles, names, email or balance', async () => {
    for (const key of [
      'id',
      'customerId',
      'role',
      'displayName',
      'email',
      'balanceMinor',
    ]) {
      await request(server)
        .patch('/api/v1/me/contact')
        .set(auth)
        .send({ phone: null, address: null, [key]: 'unauthorized' })
        .expect(400);
    }
    assert.equal(mutations.length, 0);
  });

  void it('permits clearing contact and rejects malformed or overlong fields', async () => {
    await request(server)
      .patch('/api/v1/me/contact')
      .set(auth)
      .send({ phone: null, address: null })
      .expect(200);
    for (const body of [
      { phone: 'abc', address: null },
      { phone: null, address: 'x'.repeat(301) },
      { phone: null },
      { phone: null, address: '\nDemo' },
      [],
    ]) {
      await request(server)
        .patch('/api/v1/me/contact')
        .set(auth)
        .send(body)
        .expect(400);
    }
  });

  void it('requires exact creation fields, a request UUID and valid initial password', async () => {
    profile.role = 'officer';
    await request(server)
      .post('/api/v1/officer/customers')
      .set(auth)
      .send(validCreate)
      .expect(400);
    for (const body of [
      { ...validCreate, role: 'officer' },
      { ...validCreate, currency: 'USD' },
      { ...validCreate, initialPassword: 'short' },
      { ...validCreate, initialPassword: null },
      { ...validCreate, initialPassword: 'x'.repeat(129) },
      { ...validCreate, email: 'bad-email' },
      { ...validCreate, displayName: '' },
    ]) {
      await request(server)
        .post('/api/v1/officer/customers')
        .set(auth)
        .set('Idempotency-Key', targetId)
        .send(body)
        .expect(400);
    }
    await request(server)
      .post('/api/v1/officer/customers')
      .set(auth)
      .set('Idempotency-Key', targetId)
      .send(validCreate)
      .expect(503);
  });

  void it('exposes the disabled account access status without an authenticated session', async () => {
    await request(server)
      .get('/api/v1/account-access/status')
      .expect('Cache-Control', 'no-store')
      .expect(200, { enabled: false });
    await request(server)
      .post('/api/v1/account-access/codes')
      .send({ email: 'synthetic@example.invalid', purpose: 'reset' })
      .expect(503);
    assert.equal(mutations.length, 0);
  });

  void it('requires an officer edit reason and rejects changes to sign-in email', async () => {
    profile.role = 'officer';
    const body = {
      displayName: 'Changed',
      phone: null,
      address: null,
      requestReason: 'Customer requested correction',
    };
    await request(server)
      .patch(`/api/v1/officer/customers/${targetId}`)
      .set(auth)
      .send({ ...body, requestReason: '' })
      .expect(400);
    await request(server)
      .patch(`/api/v1/officer/customers/${targetId}`)
      .set(auth)
      .send({ ...body, email: 'other@example.invalid' })
      .expect(400);
    await request(server)
      .patch(`/api/v1/officer/customers/${targetId}`)
      .set(auth)
      .send(body)
      .expect(404);
    await request(server)
      .get(`/api/v1/officer/customers/${targetId}`)
      .set(auth)
      .expect(404);
  });

  void it('lists active customers for officers and validates query, offset and ID', async () => {
    await request(server)
      .get('/api/v1/officer/customers')
      .set(auth)
      .expect(403);
    profile.role = 'officer';
    const first = await request(server)
      .get('/api/v1/officer/customers')
      .set(auth)
      .expect(200);
    assert.equal(first.body.customers[0].id, targetId);
    assert.equal(first.body.nextOffset, null);
    await request(server)
      .get('/api/v1/officer/customers?query=%20demo%20&offset=20')
      .set(auth)
      .expect(200);
    assert.deepEqual(searches, [
      ['', 21, 0],
      ['demo', 21, 20],
    ]);
    await request(server)
      .get(`/api/v1/officer/customers?query=${'x'.repeat(101)}`)
      .set(auth)
      .expect(400);
    for (const offset of ['-1', '2.5', '1&offset=2', '9007199254740992']) {
      await request(server)
        .get(`/api/v1/officer/customers?offset=${offset}`)
        .set(auth)
        .expect(400);
    }
    assert.equal(searches.length, 2);
    await request(server)
      .get('/api/v1/officer/customers/not-a-uuid')
      .set(auth)
      .expect(400);
  });
});
