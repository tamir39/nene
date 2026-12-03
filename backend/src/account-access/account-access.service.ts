import {
  BadRequestException,
  HttpException,
  HttpStatus,
  Inject,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';
import {
  createHmac,
  randomInt,
  randomUUID,
  timingSafeEqual,
} from 'node:crypto';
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
const requestCodeMessage =
  'If an eligible customer account matches that email, a six-digit code will be sent.';

interface CodeRow {
  id: string;
  email: string;
  code_id: string;
  code_hash: string;
}

@Injectable()
export class AccountAccessService {
  private requestBudget = { until: 0, count: 0 };
  private completionBudget = { until: 0, count: 0 };

  constructor(
    private readonly database: DatabaseService,
    private readonly admin: SupabaseAdminService,
    private readonly mail: MailService,
    @Inject(ENVIRONMENT) private readonly environment: Environment,
  ) {}

  isEnabled(): boolean {
    return Boolean(
      this.environment.accountAccessMail && this.environment.supabaseSecretKey,
    );
  }

  async requestCode(input: RequestCodeInput): Promise<{ message: string }> {
    this.assertEnabled();
    const response = { message: requestCodeMessage };
    if (!this.takeRequest(this.requestBudget, 10)) return response;
    const challenge = randomUUID();
    const code = randomInt(0, 1_000_000).toString().padStart(6, '0');
    const account = await this.database.transaction(async (client) => {
      // Legacy provisioning still runs with delivery off and may predate the migration.
      await client.query(
        `INSERT INTO bank.customer_account_access (customer_id, password_set_at)
         SELECT id, now() FROM bank.user_profiles
         WHERE email = $1 AND role = 'customer' AND status = 'active'
         ON CONFLICT (customer_id) DO NOTHING`,
        [input.email],
      );
      const selected = await client.query<{ id: string; email: string }>(
        `SELECT p.id, p.email
         FROM bank.user_profiles p
         JOIN bank.customer_account_access a ON a.customer_id = p.id
         WHERE p.email = $1 AND p.role = 'customer' AND p.status = 'active'
           AND ($2 = 'reset' OR a.password_set_at IS NULL)
           AND (a.last_requested_at IS NULL OR a.last_requested_at <= now() - interval '1 minute')
           AND (a.request_window_start IS NULL OR a.request_window_start <= now() - interval '1 hour'
                OR a.request_count < 5)
           AND (a.code_used_at IS NULL OR a.code_used_at <= now() - interval '20 seconds')
         FOR UPDATE OF p, a`,
        [input.email, input.purpose],
      );
      const target = selected.rows[0];
      if (!target) return undefined;

      await client.query(
        `UPDATE bank.customer_account_access
         SET code_id = $2, code_hash = $3, code_purpose = $4,
             code_expires_at = now() + interval '10 minutes',
             code_sent_at = now(), last_requested_at = now(), failed_attempts = 0, code_used_at = NULL,
             request_count = CASE WHEN request_window_start > now() - interval '1 hour'
               THEN request_count + 1 ELSE 1 END,
             request_window_start = CASE WHEN request_window_start > now() - interval '1 hour'
               THEN request_window_start ELSE now() END
         WHERE customer_id = $1`,
        [
          target.id,
          challenge,
          this.hashCode(target.id, challenge, input.purpose, code),
          input.purpose,
        ],
      );
      return target;
    });
    if (!account) return response;

    const activation = input.purpose === 'activate';
    const action = activation ? 'activate your account' : 'reset your password';
    await this.mail.send(
      {
        to: account.email,
        subject: activation
          ? 'Your Nene account activation code'
          : 'Your Nene password reset code',
        text:
          `Use this six-digit code to ${action}: ${code}\n\n` +
          'The code expires in 10 minutes and can be used once. ' +
          'If you did not request this, you can ignore this email.',
      },
      challenge,
    );
    return response;
  }

  async complete(input: CompleteAccessInput): Promise<{ message: string }> {
    this.assertEnabled();
    if (!this.takeRequest(this.completionBudget, 60))
      throw new HttpException(
        'Too many requests. Try again shortly.',
        HttpStatus.TOO_MANY_REQUESTS,
      );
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
       SET password_set_at = COALESCE(password_set_at, now()), code_id = NULL,
           code_hash = NULL, code_purpose = NULL, code_expires_at = NULL, code_sent_at = NULL,
           failed_attempts = 0, code_used_at = NULL
       WHERE customer_id = $1 AND code_id = $2`,
      [target.id, target.code_id],
    );
    return { message: 'Password saved. You can now sign in.' };
  }

  private async consumeCode(
    client: PoolClient,
    input: CompleteAccessInput,
  ): Promise<CodeRow | undefined> {
    const selected = await client.query<CodeRow>(
      `SELECT p.id, p.email, a.code_id, a.code_hash
       FROM bank.user_profiles p
       JOIN bank.customer_account_access a ON a.customer_id = p.id
       WHERE p.email = $1 AND p.role = 'customer' AND p.status = 'active'
         AND ($2 = 'reset' OR a.password_set_at IS NULL)
         AND a.code_purpose = $2 AND a.code_used_at IS NULL
         AND a.code_expires_at > now() AND a.failed_attempts < 5
       FOR UPDATE OF p, a`,
      [input.email, input.purpose],
    );
    const account = selected.rows[0];
    if (!account) return undefined;
    const expected = Buffer.from(
      this.hashCode(account.id, account.code_id, input.purpose, input.code),
      'hex',
    );
    if (!timingSafeEqual(expected, Buffer.from(account.code_hash, 'hex'))) {
      await client.query(
        `UPDATE bank.customer_account_access SET failed_attempts = failed_attempts + 1
         WHERE customer_id = $1`,
        [account.id],
      );
      return undefined;
    }
    // A failed or uncertain external update requires a fresh code on retry.
    await client.query(
      `UPDATE bank.customer_account_access SET code_used_at = now() WHERE customer_id = $1`,
      [account.id],
    );
    return account;
  }

  private hashCode(
    customerId: string,
    challenge: string,
    purpose: AccountAccessPurpose,
    code: string,
  ): string {
    return createHmac('sha256', this.environment.supabaseSecretKey!)
      .update(`${customerId}:${challenge}:${purpose}:${code}`)
      .digest('hex');
  }

  private assertEnabled(): void {
    if (!this.isEnabled())
      throw new ServiceUnavailableException(
        'Customer account access is not configured for this environment.',
      );
  }

  private takeRequest(
    budget: { until: number; count: number },
    limit: number,
  ): boolean {
    const now = Date.now();
    if (budget.until <= now) {
      budget.until = now + 60_000;
      budget.count = 0;
    }
    if (budget.count >= limit) return false;
    budget.count += 1;
    return true;
  }
}
