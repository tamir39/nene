import { Inject, Injectable, Logger } from '@nestjs/common';
import { ENVIRONMENT } from '../config/config.module.js';
import type { Environment } from '../config/environment.js';

interface MailMessage {
  to: string;
  subject: string;
  text: string;
}

@Injectable()
export class MailService {
  private readonly logger = new Logger(MailService.name);

  constructor(@Inject(ENVIRONMENT) private readonly environment: Environment) {}

  async send(message: MailMessage, id: string): Promise<void> {
    const config = this.environment.accountAccessMail;
    if (!config) return;
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
    };
    let url: string;
    let body: unknown;
    if (config.provider === 'resend') {
      url = 'https://api.resend.com/emails';
      headers.Authorization = `Bearer ${config.apiKey}`;
      headers['Idempotency-Key'] = `nene-account-access/${id}`;
      body = {
        from: config.from,
        to: [message.to],
        subject: message.subject,
        text: message.text,
      };
    } else {
      url = `${config.origin}/api/v1/send`;
      body = {
        From: { Email: 'nene@example.invalid', Name: 'Nene' },
        To: [{ Email: message.to }],
        Subject: message.subject,
        Text: message.text,
      };
    }
    try {
      const response = await fetch(url, {
        method: 'POST',
        headers,
        body: JSON.stringify(body),
        redirect: 'error',
        signal: AbortSignal.timeout(4_000),
      });
      await response.body?.cancel();
      if (response.ok) return;
    } catch {
      // A network timeout may occur after delivery. Keep the code usable.
    }
    this.logger.warn('Account access email could not be confirmed.');
  }
}
