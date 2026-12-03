import 'reflect-metadata';
import assert from 'node:assert/strict';
import { it, mock } from 'node:test';
import {
  BadRequestException,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import type { PoolClient } from 'pg';
import { AccountAccessService } from '../src/account-access/account-access.service.js';
import type { SupabaseAdminService } from '../src/auth/supabase-admin.service.js';
import { readEnvironment } from '../src/config/environment.js';
import type { DatabaseService } from '../src/database/database.service.js';
import { MailService } from '../src/mail/mail.service.js';

const email = 'test-customer@example.invalid';
const reset = { email, purpose: 'reset' as const };
const environment = readEnvironment({
  NODE_ENV: 'test',
  SUPABASE_URL: 'http://127.0.0.1:54321',
  SUPABASE_PUBLISHABLE_KEY: 'test-public',
  SUPABASE_SECRET_KEY: 'test-secret',
  DATABASE_URL: 'postgresql://nene_api:test@127.0.0.1:54322/postgres',
  DATABASE_SSL_MODE: 'disable',
  ACCOUNT_ACCESS_ENABLED: 'true',
  LOCAL_MAILPIT_URL: 'http://127.0.0.1:45324',
});

void it('consumes a correct code once, even if the Auth result is uncertain', async () => {
  const customer = { id: 'synthetic-id', email };
  let inTransaction = false;
  let sentCode = '';
  let verification: { code_id: string; code_hash: string } | undefined;
  let attempts = 0;
  let used = false;
  const database = {
    transaction: async <T>(work: (client: PoolClient) => Promise<T>) => {
      inTransaction = true;
      try {
        return await work({
          query: (sql: string, values: unknown[]) => {
            if (sql.includes('SELECT p.id, p.email, a.code_id'))
              return {
                rows:
                  verification && !used && attempts < 5
                    ? [{ ...customer, ...verification }]
                    : [],
              };
            if (sql.includes('SELECT p.id, p.email'))
              return { rows: values[0] === email ? [customer] : [] };
            if (sql.includes('SET code_id = $2')) {
              verification = {
                code_id: values[1] as string,
                code_hash: values[2] as string,
              };
              attempts = 0;
              used = false;
            }
            if (sql.includes('SET failed_attempts = failed_attempts + 1'))
              attempts++;
            if (sql.includes('SET code_used_at = now()')) used = true;
            return { rows: [] };
          },
        } as unknown as PoolClient);
      } finally {
        inTransaction = false;
      }
    },
  } as DatabaseService;
  const setPassword = mock.fn(() => {
    assert.equal(inTransaction, false);
    assert.equal(used, true);
    return Promise.reject(new ServiceUnavailableException());
  });
  const admin = {
    setCustomerPassword: setPassword,
  } as unknown as SupabaseAdminService;
  const send = mock.fn(({ text }: { text: string }) => {
    assert.equal(inTransaction, false);
    assert.match(verification?.code_hash ?? '', /^[a-f0-9]{64}$/);
    sentCode = text.match(/\b\d{6}\b/)![0];
    return Promise.resolve();
  });
  const mail = { send } as unknown as MailService;
  const service = new AccountAccessService(database, admin, mail, environment);
  const unknown = await service.requestCode({
    ...reset,
    email: 'unknown@example.invalid',
  });
  assert.equal(send.mock.callCount(), 0);
  assert.deepEqual(await service.requestCode(reset), unknown);
  assert.deepEqual(Object.keys(unknown), ['message']);
  const newPassword = 'Synthetic-new-password';
  await assert.rejects(
    service.complete({
      ...reset,
      newPassword,
      code: sentCode === '000000' ? '111111' : '000000',
    }),
    BadRequestException,
  );
  assert.equal(attempts, 1);
  assert.equal(setPassword.mock.callCount(), 0);
  await assert.rejects(
    service.complete({ ...reset, newPassword, code: sentCode }),
    ServiceUnavailableException,
  );
  await assert.rejects(
    service.complete({ ...reset, newPassword, code: sentCode }),
    BadRequestException,
  );
  assert.equal(setPassword.mock.callCount(), 1);
  assert.deepEqual(setPassword.mock.calls[0]?.arguments, [
    customer.id,
    email,
    newPassword,
  ]);
});

void it('sends through the hosted HTTPS endpoint without retrying or exposing provider details', async (context) => {
  const config = {
    provider: 'resend' as const,
    apiKey: 'synthetic-resend-key',
    from: 'demo@example.invalid',
  };
  const accessMail = new MailService({
    ...environment,
    accountAccessMail: config,
  });
  const message = {
    to: email,
    subject: 'Code request',
    text: 'Synthetic message',
  };
  const warn = context.mock.method(Logger.prototype, 'warn', () => undefined);
  const fetch = context.mock.method(
    globalThis,
    'fetch',
    async (url: string, init: RequestInit) => {
      assert.equal(url, 'https://api.resend.com/emails');
      assert.equal(init.method, 'POST');
      assert.equal(init.redirect, 'error');
      assert.ok(init.signal instanceof AbortSignal);
      const headers = new Headers(init.headers);
      assert.equal(headers.get('authorization'), `Bearer ${config.apiKey}`);
      assert.equal(
        headers.get('idempotency-key'),
        'nene-account-access/synthetic-id',
      );
      assert.deepEqual(JSON.parse(init.body as string), {
        from: config.from,
        to: [message.to],
        subject: message.subject,
        text: message.text,
      });
      return Response.json(
        { message: 'private provider details' },
        { status: 422 },
      );
    },
  );
  await accessMail.send(message, 'synthetic-id');
  assert.equal(fetch.mock.callCount(), 1);
  assert.deepEqual(warn.mock.calls[0]?.arguments, [
    'Account access email could not be confirmed.',
  ]);
});
