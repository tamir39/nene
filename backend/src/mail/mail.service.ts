import {
  Inject,
  Injectable,
  Logger,
  Optional,
  ServiceUnavailableException,
} from '@nestjs/common';
import nodemailer, { type SendMailOptions } from 'nodemailer';
import type SMTPTransport from 'nodemailer/lib/smtp-transport/index.js';
import { ENVIRONMENT } from '../config/config.module.js';
import type { Environment, SmtpConfig } from '../config/environment.js';

export const MAIL_TRANSPORT = Symbol('MAIL_TRANSPORT');

export interface SendMailInput {
  to: string;
  subject: string;
  text: string;
  html?: string;
}

export interface MailDeliveryResult {
  messageId: string;
}

export interface MailTransport {
  verify(): Promise<true>;
  sendMail(options: SendMailOptions): Promise<SMTPTransport.SentMessageInfo>;
}

export function createSmtpTransport(smtp: SmtpConfig): MailTransport {
  return nodemailer.createTransport({
    host: smtp.host,
    port: smtp.port,
    secure: smtp.secure,
    auth: {
      user: smtp.user,
      pass: smtp.pass,
    },
    connectionTimeout: 10_000,
    greetingTimeout: 10_000,
    socketTimeout: 15_000,
  });
}

@Injectable()
export class MailService {
  private readonly logger = new Logger(MailService.name);
  private readonly transport?: MailTransport;

  constructor(
    @Inject(ENVIRONMENT) private readonly environment: Environment,
    @Optional() @Inject(MAIL_TRANSPORT) injectedTransport?: MailTransport,
  ) {
    if (environment.smtp) {
      this.transport =
        injectedTransport ?? createSmtpTransport(environment.smtp);
    }
  }

  isEnabled(): boolean {
    return !!this.environment.smtp && !!this.transport;
  }

  async verify(): Promise<void> {
    if (!this.environment.smtp || !this.transport) {
      throw new ServiceUnavailableException(
        'Email delivery is not configured for this environment.',
      );
    }
    try {
      await this.transport.verify();
    } catch {
      this.logger.warn('SMTP transport verification failed.');
      throw new ServiceUnavailableException(
        'Email delivery is temporarily unavailable.',
      );
    }
  }

  async sendMail(input: SendMailInput): Promise<MailDeliveryResult> {
    if (!this.environment.smtp || !this.transport) {
      throw new ServiceUnavailableException(
        'Email delivery is not configured for this environment.',
      );
    }
    const { senderName, from } = this.environment.smtp;
    try {
      const info = await this.transport.sendMail({
        from: `"${senderName}" <${from}>`,
        to: input.to,
        subject: input.subject,
        text: input.text,
        ...(input.html ? { html: input.html } : {}),
      });
      return { messageId: info.messageId };
    } catch {
      this.logger.warn('SMTP email delivery failed.');
      throw new ServiceUnavailableException(
        'Email delivery is temporarily unavailable.',
      );
    }
  }
}
