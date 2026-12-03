import 'reflect-metadata';
import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { Test } from '@nestjs/testing';
import type { INestApplication } from '@nestjs/common';
import type { PoolClient, QueryResultRow } from 'pg';
import type { Server } from 'node:http';
import request from 'supertest';
import { BadRequestException } from '@nestjs/common';
import type { SupabaseAdminService } from '../src/auth/supabase-admin.service.js';
import { AccountAccessController } from '../src/account-access/account-access.controller.js';
import { AccountAccessService } from '../src/account-access/account-access.service.js';
import {
  completeAccessInput,
  requestCodeInput,
} from '../src/account-access/account-access.validation.js';
import { ENVIRONMENT } from '../src/config/config.module.js';
import { readEnvironment } from '../src/config/environment.js';
import { configureApp } from '../src/configure-app.js';
import type { DatabaseService } from '../src/database/database.service.js';
import type { MailService, SendMailInput } from '../src/mail/mail.service.js';

const customerId = 'c7100000-0000-4000-8000-000000000001';
const customerEmail = 'customer@example.test';
const secret = 'local-test-supabase-admin-key';
const environment = readEnvironment({
  NODE_ENV: 'test',
  SUPABASE_URL: 'http://127.0.0.1:54321',
  SUPABASE_PUBLISHABLE_KEY: 'test-publishable-key',
  SUPABASE_SECRET_KEY: secret,
  DATABASE_URL: 'postgresql://nene_api:test@127.0.0.1:54322/postgres',
  DATABASE_SSL_MODE: 'disable',
});

interface FakeAccessState {
  id: string;
  email: string;
  password_set_at: Date | null;
  code_hash: string | null;
  code_purpose: 'activate' | 'reset' | null;
  code_expires_at: Date | null;
  code_sent_at: Date | null;
  failed_attempts: number;
  code_used_at: Date | null;
}

void describe('customer email-code account access', () => {
  let state: FakeAccessState;
  let sent: SendMailInput[];
  let passwords: { id: string; email: string; password: string }[];
  let service: AccountAccessService;
  let database: DatabaseService;
  let admin: SupabaseAdminService;
  let mail: MailService;

  beforeEachForTests();

  function beforeEachForTests(): void {
    beforeEach(async () => {
      state = {
        id: customerId,
        email: customerEmail,
        password_set_at: null,
        code_hash: null,
        code_purpose: null,
        code_expires_at: null,
        code_sent_at: null,
        failed_attempts: 0,
        code_used_at: null,
      };
      sent = [];
      passwords = [];
      const query = async <T extends QueryResultRow>(
        sql: string,
        values: unknown[] = [],
      ): Promise<{ rows: T[] }> => {
        if (sql.includes('FOR UPDATE OF p, a')) {
          const matches = values[0] === state.email.toLowerCase();
          return {
            rows: (matches ? [{ ...state }] : []) as unknown as T[],
          };
        }
        if (sql.includes('SET code_hash = $2')) {
          state.code_hash = values[1] as string;
          state.code_purpose = values[2] as 'activate' | 'reset';
          state.code_expires_at = new Date(Date.now() + 10 * 60_000);
          state.code_sent_at = new Date();
          state.failed_attempts = 0;
          state.code_used_at = null;
          return { rows: [] };
        }
        if (sql.includes('SET failed_attempts = failed_attempts + 1')) {
          state.failed_attempts += 1;
          if (state.failed_attempts >= 5) state.code_used_at = new Date();
          return { rows: [] };
        }
        if (sql.includes('SET code_used_at = now()')) {
          state.code_used_at = new Date();
          return { rows: [] };
        }
        throw new Error(`Unexpected account-access query: ${sql}`);
      };
      database = {
        query: async (sql: string) => {
          if (sql.includes('SET password_set_at = COALESCE')) {
            state.password_set_at = new Date();
            state.code_hash = null;
            state.code_purpose = null;
            state.code_expires_at = null;
            state.code_sent_at = null;
            state.failed_attempts = 0;
            state.code_used_at = null;
            return [];
          }
          throw new Error(`Unexpected database query: ${sql}`);
        },
        transaction: async <T>(
          work: (client: PoolClient) => Promise<T>,
        ): Promise<T> =>
          work({
            query: async <R extends QueryResultRow>(
              sql: string,
              values: unknown[] = [],
            ) => query<R>(sql, values),
          } as unknown as PoolClient),
      } as unknown as DatabaseService;
      admin = {
        setCustomerPassword: async (
          id: string,
          email: string,
          password: string,
        ) => {
          passwords.push({ id, email, password });
        },
      } as unknown as SupabaseAdminService;
      mail = {
        isEnabled: () => true,
        verify: async () => {},
        sendMail: async (input: SendMailInput) => {
          sent.push(input);
          return { messageId: 'message-id' };
        },
      } as unknown as MailService;
      service = new AccountAccessService(database, admin, mail, environment);
    });
  }

  void it('returns the same request message and delivers only eligible codes', async () => {
    const requestBody = { email: customerEmail, purpose: 'activate' as const };
    const accepted = await service.requestCode(requestBody);
    assert.match(accepted.message, /If an eligible customer account matches/);
    assert.equal(accepted.diagnostic, 'smtp_accepted');
    const code = /\b\d{6}\b/.exec(sent[0]!.text)?.[0];
    assert.ok(code);
    assert.notEqual(state.code_hash, code);

    const result = await service.complete({
      ...requestBody,
      code,
      newPassword: 'new-password-long',
    });
    assert.deepEqual(result, {
      message: 'Password saved. You can now sign in.',
    });
    assert.deepEqual(passwords, [
      {
        id: customerId,
        email: customerEmail,
        password: 'new-password-long',
      },
    ]);
    assert.ok(state.password_set_at);
    await assert.rejects(
      service.complete({
        ...requestBody,
        code,
        newPassword: 'another-password-long',
      }),
      BadRequestException,
    );
    assert.equal(passwords.length, 1);
  });

  void it('allows reset after activation but limits each code to five attempts', async () => {
    state.password_set_at = new Date();
    await service.requestCode({ email: customerEmail, purpose: 'activate' });
    assert.equal(sent.length, 0);

    await service.requestCode({ email: customerEmail, purpose: 'reset' });
    const code = /\b\d{6}\b/.exec(sent[0]!.text)?.[0];
    assert.ok(code);
    const wrongCode = code === '111111' ? '222222' : '111111';
    for (let attempt = 0; attempt < 5; attempt++) {
      await assert.rejects(
        service.complete({
          email: customerEmail,
          purpose: 'reset',
          code: wrongCode,
          newPassword: 'new-password-long',
        }),
        BadRequestException,
      );
    }
    assert.equal(state.failed_attempts, 5);
    assert.ok(state.code_used_at);
    await assert.rejects(
      service.complete({
        email: customerEmail,
        purpose: 'reset',
        code,
        newPassword: 'new-password-long',
      }),
      BadRequestException,
    );
    assert.equal(passwords.length, 0);
  });

  void it('returns generic acceptance for unknown email and validates payloads', async () => {
    const accepted = await service.requestCode({
      email: 'unknown@example.test',
      purpose: 'reset',
    });
    assert.match(accepted.message, /If an eligible customer account matches/);
    assert.equal(accepted.diagnostic, 'not_eligible');
    assert.equal(sent.length, 0);
    assert.throws(
      () => requestCodeInput({ email: customerEmail, purpose: 'other' }),
      BadRequestException,
    );
    assert.throws(
      () =>
        completeAccessInput({
          email: customerEmail,
          purpose: 'reset',
          code: '12345',
          newPassword: 'new-password-long',
        }),
      BadRequestException,
    );
  });

  void it('keeps the public response generic outside loopback development', async () => {
    const publicService = new AccountAccessService(database, admin, mail, {
      ...environment,
      localAccountAccessDiagnosticsEnabled: false,
    });
    const accepted = await publicService.requestCode({
      email: 'unknown@example.test',
      purpose: 'reset',
    });
    assert.deepEqual(accepted, {
      message:
        'If an eligible customer account matches that email, a six-digit code will be sent.',
    });
  });

  void it('reports the local resend cooldown without exposing it in the public message', async () => {
    state.code_sent_at = new Date();
    const accepted = await service.requestCode({
      email: customerEmail,
      purpose: 'reset',
    });
    assert.match(accepted.message, /If an eligible customer account matches/);
    assert.equal(accepted.diagnostic, 'rate_limited');
    assert.equal(sent.length, 0);
  });
});

void describe('public account-access HTTP contract', () => {
  let app: INestApplication;
  let server: Server;
  let requested: unknown;

  before(async () => {
    const module = await Test.createTestingModule({
      controllers: [AccountAccessController],
      providers: [
        {
          provide: AccountAccessService,
          useValue: {
            requestCode: async (input: unknown) => {
              requested = input;
              return {
                message: 'If an eligible account matches, a code is sent.',
                diagnostic: 'smtp_accepted',
              };
            },
            complete: async () => ({
              message: 'Password saved. You can now sign in.',
            }),
          },
        },
        { provide: ENVIRONMENT, useValue: environment },
      ],
    }).compile();
    app = module.createNestApplication();
    app.useLogger(false);
    configureApp(app);
    await app.init();
    server = app.getHttpServer() as Server;
  });

  after(async () => {
    await app.close();
  });

  void it('allows unauthenticated code requests without revealing email matches', async () => {
    const response = await request(server)
      .post('/api/v1/account-access/codes')
      .send({ email: ' CUSTOMER@example.test ', purpose: 'reset' })
      .expect(202);
    assert.equal(response.headers['cache-control'], 'no-store');
    assert.deepEqual(requested, {
      email: customerEmail,
      purpose: 'reset',
    });
    assert.match(response.body.message, /eligible account/);
    assert.equal(response.body.diagnostic, 'smtp_accepted');
  });

  void it('validates public completion inputs before calling the service', async () => {
    await request(server)
      .post('/api/v1/account-access/complete')
      .send({
        email: customerEmail,
        purpose: 'activate',
        code: '123',
        newPassword: 'new-password-long',
      })
      .expect(400);
  });
});
