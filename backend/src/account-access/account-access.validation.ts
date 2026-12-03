import { BadRequestException } from '@nestjs/common';

export type AccountAccessPurpose = 'activate' | 'reset';

export interface RequestCodeInput {
  email: string;
  purpose: AccountAccessPurpose;
}

export interface CompleteAccessInput extends RequestCodeInput {
  code: string;
  newPassword: string;
}

function object(body: unknown, keys: string[]): Record<string, unknown> {
  if (!body || typeof body !== 'object' || Array.isArray(body))
    throw new BadRequestException('A JSON object is required.');
  const value = body as Record<string, unknown>;
  if (
    Object.keys(value).some((key) => !keys.includes(key)) ||
    keys.some((key) => !Object.hasOwn(value, key))
  )
    throw new BadRequestException(
      'The request contains unsupported or missing fields.',
    );
  return value;
}

function email(value: unknown): string {
  if (
    typeof value !== 'string' ||
    value.trim().length > 254 ||
    /\p{Cc}/u.test(value) ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value.trim())
  )
    throw new BadRequestException('Enter a valid email address.');
  return value.trim().toLowerCase();
}

function purpose(value: unknown): AccountAccessPurpose {
  if (value !== 'activate' && value !== 'reset')
    throw new BadRequestException(
      'Choose account activation or password reset.',
    );
  return value;
}

export function requestCodeInput(body: unknown): RequestCodeInput {
  const value = object(body, ['email', 'purpose']);
  return { email: email(value.email), purpose: purpose(value.purpose) };
}

export function completeAccessInput(body: unknown): CompleteAccessInput {
  const value = object(body, ['email', 'purpose', 'code', 'newPassword']);
  if (typeof value.code !== 'string' || !/^\d{6}$/.test(value.code))
    throw new BadRequestException('Enter the six-digit email code.');
  if (
    typeof value.newPassword !== 'string' ||
    value.newPassword.length < 12 ||
    value.newPassword.length > 128 ||
    /\p{Cc}/u.test(value.newPassword)
  )
    throw new BadRequestException(
      'Password must contain 12 to 128 characters without control characters.',
    );
  return {
    email: email(value.email),
    purpose: purpose(value.purpose),
    code: value.code,
    newPassword: value.newPassword,
  };
}
