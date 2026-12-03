import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { ServiceUnavailableException } from '@nestjs/common';
import type { SendMailOptions } from 'nodemailer';
import { readEnvironment } from '../src/config/environment.js';
import { MailService, type MailTransport } from '../src/mail/mail.service.js';

const baseEnv = {
  NODE_ENV: 'test',
  SUPABASE_URL: 'http://127.0.0.1:54321',
  SUPABASE_PUBLISHABLE_KEY: 'test-public-key',
  DATABASE_URL: 'postgresql://nene_api:test-password@127.0.0.1:54322/postgres',
  DATABASE_SSL_MODE: 'disable',
};

const smtpEnv = {
  ...baseEnv,
  SMTP_ENABLED: 'true',
  SMTP_USER: 'nene.demo@gmail.com',
  SMTP_PASS: 'test-app-password',
  SMTP_SENDER_NAME: 'Nene',
};

void describe('MailService', () => {
  void it('fails closed when SMTP is not configured', async () => {
    const service = new MailService(readEnvironment(baseEnv));
    assert.equal(service.isEnabled(), false);
    await assert.rejects(() => service.verify(), ServiceUnavailableException);
    await assert.rejects(
      () =>
        service.sendMail({
          to: 'customer@example.com',
          subject: 'Test',
          text: 'Hello',
        }),
      ServiceUnavailableException,
    );
  });

  void it('verifies and delivers mail through the configured transport', async () => {
    const sent: SendMailOptions[] = [];
    let verified = false;
    const transport: MailTransport = {
      verify: async () => {
        verified = true;
        return true;
      },
      sendMail: async (options) => {
        sent.push(options);
        return {
          messageId: '<msg-1@gmail.com>',
          envelope: { from: 'nene.demo@gmail.com', to: ['user@example.com'] },
          accepted: ['user@example.com'],
          rejected: [],
          pending: [],
          response: '250 2.0.0 OK',
          envelopeTime: 1,
          messageTime: 1,
          messageSize: 42,
        };
      },
    };
    const service = new MailService(readEnvironment(smtpEnv), transport);
    assert.equal(service.isEnabled(), true);
    await service.verify();
    assert.equal(verified, true);

    const result = await service.sendMail({
      to: 'user@example.com',
      subject: 'Welcome to Nene',
      text: 'Hello from Nene',
      html: '<p>Hello from Nene</p>',
    });
    assert.deepEqual(result, { messageId: '<msg-1@gmail.com>' });
    assert.equal(sent.length, 1);
    assert.deepEqual(sent[0], {
      from: '"Nene" <nene.demo@gmail.com>',
      to: 'user@example.com',
      subject: 'Welcome to Nene',
      text: 'Hello from Nene',
      html: '<p>Hello from Nene</p>',
    });
  });

  void it('wraps transport errors without exposing credentials', async () => {
    const secret = 'secret-gmail-app-pass';
    const transport: MailTransport = {
      verify: async () => {
        throw new Error(`auth failed for ${secret}`);
      },
      sendMail: async () => {
        throw new Error(`smtp error with ${secret}`);
      },
    };
    const service = new MailService(
      readEnvironment({ ...smtpEnv, SMTP_PASS: secret }),
      transport,
    );
    await assert.rejects(
      () => service.verify(),
      (error: unknown) =>
        error instanceof ServiceUnavailableException &&
        !error.message.includes(secret),
    );
    await assert.rejects(
      () =>
        service.sendMail({
          to: 'user@example.com',
          subject: 'Subject',
          text: 'Body',
        }),
      (error: unknown) =>
        error instanceof ServiceUnavailableException &&
        !error.message.includes(secret),
    );
  });
});
