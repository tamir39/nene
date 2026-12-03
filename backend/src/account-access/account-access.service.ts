import {
  BadRequestException,
  Inject,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';
import { createHmac, randomInt, timingSafeEqual } from 'node:crypto';
import type { PoolClient } from 'pg';
import { SupabaseAdminService } from '../auth/supabase-admin.service.js';
import { ENVIRONMENT } from '../config/config.module.js';
import type { Environment } from '../config/environment.js';
import { DatabaseService } from '../database/database.service.js';
import { MailService } from '../mail/mail.service.js';
import type {
  AccountAccessPurpose,
  CompleteAccessInput,
  RequestCodeInput,
} from './account-access.validation.js';

const invalidCodeMessage = 'The code or request is invalid or expired.';
const resendDelayMs = 60_000;
const requestCodeMessage =
  'If an eligible customer account matches that email, a six-digit code will be sent.';

type RequestCodeDiagnostic =
  | 'smtp_accepted'
  | 'not_eligible'
  | 'rate_limited';

interface AccessRow {
  id: string;
  email: string;
  password_set_at: Date | null;
  code_hash: string | null;
  code_purpose: AccountAccessPurpose | null;
  code_expires_at: Date | null;
  code_sent_at: Date | null;
  failed_attempts: number;
  code_used_at: Date | null;
}

interface PasswordTarget {
  id: string;
  email: string;
}

@Injectable()
export class AccountAccessService {
  constructor(
    private readonly database: DatabaseService,
    private readonly admin: SupabaseAdminService,
    private readonly mail: MailService,
    @Inject(ENVIRONMENT) private readonly environment: Environment,
  ) {}

  async requestCode(input: RequestCodeInput): Promise<{
    message: string;
    diagnostic?: RequestCodeDiagnostic;
  }> {
    this.assertConfigured();
    await this.mail.verify();
    const code = randomInt(0, 1_000_000).toString().padStart(6, '0');
    const diagnostic = await this.database.transaction(async (client) => {
      const selected = await client.query<AccessRow>(
        `SELECT p.id, p.email, a.password_set_at, a.code_sent_at
         FROM bank.user_profiles p
         JOIN bank.customer_account_access a ON a.customer_id = p.id
         WHERE lower(p.email) = $1 AND p.role = 'customer' AND p.status = 'active'
         FOR UPDATE OF p, a`,
        [input.email],
      );
      const account = selected.rows[0];
      if (!account) return 'not_eligible' as const;
      if (input.purpose === 'activate' && account.password_set_at)
        return 'not_eligible' as const;
      if (
        account.code_sent_at &&
        Date.now() - new Date(account.code_sent_at).getTime() < resendDelayMs
      )
        return 'rate_limited' as const;

      await client.query(
        `UPDATE bank.customer_account_access
         SET code_hash = $2, code_purpose = $3,
             code_expires_at = now() + interval '10 minutes',
             code_sent_at = now(), failed_attempts = 0, code_used_at = NULL
         WHERE customer_id = $1`,
        [
          account.id,
          this.hashCode(account.id, input.purpose, code),
          input.purpose,
        ],
      );
      const action =
        input.purpose === 'activate'
          ? 'activate your account'
          : 'reset your password';
      await this.mail.sendMail({
        to: account.email,
        subject:
          input.purpose === 'activate'
            ? 'Your Nene account activation code'
            : 'Your Nene password reset code',
        text:
          `Use this six-digit code to ${action}: ${code}\n\n` +
          'The code expires in 10 minutes and can be used once. ' +
          'If you did not request this, you can ignore this email.',
      });
      return 'smtp_accepted' as const;
    });
    return {
      message: requestCodeMessage,
      ...(this.environment.localAccountAccessDiagnosticsEnabled
        ? { diagnostic }
        : {}),
    };
  }

  async complete(input: CompleteAccessInput): Promise<{ message: string }> {
    this.assertConfigured();
    const target = await this.database.transaction((client) =>
      this.consumeCode(client, input),
    );
    if (!target) throw new BadRequestException(invalidCodeMessage);

    await this.admin.setCustomerPassword(
      target.id,
      target.email,
      input.newPassword,
    );
    await this.database.query(
      `UPDATE bank.customer_account_access
       SET password_set_at = COALESCE(password_set_at, now()),
           code_hash = NULL, code_purpose = NULL, code_expires_at = NULL,
           code_sent_at = NULL, failed_attempts = 0, code_used_at = NULL
       WHERE customer_id = $1`,
      [target.id],
    );
    return { message: 'Password saved. You can now sign in.' };
  }

  private async consumeCode(
    client: PoolClient,
    input: CompleteAccessInput,
  ): Promise<PasswordTarget | null> {
    const selected = await client.query<AccessRow>(
      `SELECT p.id, p.email, a.password_set_at, a.code_hash, a.code_purpose,
              a.code_expires_at, a.code_sent_at, a.failed_attempts, a.code_used_at
       FROM bank.user_profiles p
       JOIN bank.customer_account_access a ON a.customer_id = p.id
       WHERE lower(p.email) = $1 AND p.role = 'customer' AND p.status = 'active'
       FOR UPDATE OF p, a`,
      [input.email],
    );
    const account = selected.rows[0];
    if (
      !account ||
      !account.code_hash ||
      account.code_purpose !== input.purpose ||
      account.code_used_at ||
      !account.code_expires_at ||
      new Date(account.code_expires_at).getTime() <= Date.now() ||
      account.failed_attempts >= 5 ||
      (input.purpose === 'activate' && account.password_set_at)
    )
      return null;

    const expected = Buffer.from(
      this.hashCode(account.id, input.purpose, input.code),
      'hex',
    );
    const actual = Buffer.from(account.code_hash, 'hex');
    if (
      expected.length !== actual.length ||
      !timingSafeEqual(expected, actual)
    ) {
      await client.query(
        `UPDATE bank.customer_account_access
         SET failed_attempts = failed_attempts + 1,
             code_used_at = CASE WHEN failed_attempts + 1 >= 5 THEN now() ELSE code_used_at END
         WHERE customer_id = $1`,
        [account.id],
      );
      return null;
    }

    await client.query(
      `UPDATE bank.customer_account_access SET code_used_at = now()
       WHERE customer_id = $1`,
      [account.id],
    );
    return { id: account.id, email: account.email };
  }

  private hashCode(
    customerId: string,
    purpose: AccountAccessPurpose,
    code: string,
  ): string {
    const key = this.environment.supabaseSecretKey;
    if (!key)
      throw new ServiceUnavailableException(
        'Customer account access is not configured for this environment.',
      );
    return createHmac('sha256', key)
      .update(`${customerId}:${purpose}:${code}`)
      .digest('hex');
  }

  private assertConfigured(): void {
    if (!this.environment.supabaseSecretKey || !this.mail.isEnabled())
      throw new ServiceUnavailableException(
        'Customer account access is not configured for this environment.',
      );
  }
}
