import { readFileSync } from 'node:fs';
import type { PoolConfig } from 'pg';

export interface Environment {
  nodeEnv: 'development' | 'test' | 'production';
  host: string;
  port: number;
  supabaseUrl: string;
  supabasePublishableKey: string;
  supabaseSecretKey?: string;
  accountAccessMail?:
    | { provider: 'resend'; apiKey: string; from: string }
    | { provider: 'mailpit'; origin: string };
  localTransfersEnabled?: boolean;
  localCashEnabled?: boolean;
  localInterbankEnabled?: boolean;
  /** Explicit opt-in for the hosted course demo; see docs/HOSTED_DEMO.md. */
  demoDeployment?: 'hosted-sandbox';
  vnpaySandbox?: {
    terminalCode: string;
    hashSecret: string;
    returnUrl: string;
  };
  /** Optional AI fallback for unrecognised assistant messages; see docs/ASSISTANT.md. */
  assistantAi?: { apiKey: string; model?: string; openAiApiKey?: string };
  /** Cosine-similarity threshold for high-value transfer face checks; see docs/LOCAL_TRANSFERS.md. */
  faceMatchThreshold?: number;
  /**
   * Whether Supabase Auth issues MFA recovery codes. Off by default on the
   * hosted sandbox, whose Auth project does not enable them; see
   * docs/AUTHENTICATOR_MANAGEMENT.md.
   */
  recoveryCodesEnabled?: boolean;
  database: PoolConfig;
}

function required(env: NodeJS.ProcessEnv, name: string): string {
  const value = env[name]?.trim();
  if (!value) throw new Error(`${name} is required.`);
  return value;
}

const assistantApiKeyPattern = /^[\x21-\x7e]{20,512}$/;

function parseUrl(value: string, name: string): URL {
  try {
    return new URL(value);
  } catch {
    throw new Error(`${name} must be a valid URL.`);
  }
}

function isLoopback(hostname: string): boolean {
  return ['localhost', '127.0.0.1', '[::1]'].includes(hostname);
}

/**
 * Synthetic demo provisioning and simulated money movement run only against
 * non-production loopback Auth, or on a deployment explicitly marked as the
 * hosted sandbox demo. Hosted mode still uses synthetic data, sandbox
 * providers and every ordinary authorization check.
 */
export function allowsSyntheticDemo(
  env: Pick<Environment, 'nodeEnv' | 'supabaseUrl' | 'demoDeployment'>,
): boolean {
  return (
    env.demoDeployment === 'hosted-sandbox' ||
    (env.nodeEnv !== 'production' &&
      isLoopback(new URL(env.supabaseUrl).hostname))
  );
}

export function readEnvironment(env: NodeJS.ProcessEnv): Environment {
  const nodeEnv = env.NODE_ENV ?? 'development';
  if (!['development', 'test', 'production'].includes(nodeEnv)) {
    throw new Error('NODE_ENV must be development, test, or production.');
  }
  const port = Number(env.PORT ?? 3000);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('PORT must be an integer between 1 and 65535.');
  }
  const supabaseUrl = parseUrl(required(env, 'SUPABASE_URL'), 'SUPABASE_URL');
  if (
    supabaseUrl.protocol !== 'https:' &&
    !(
      supabaseUrl.protocol === 'http:' &&
      isLoopback(supabaseUrl.hostname) &&
      nodeEnv !== 'production'
    )
  ) {
    throw new Error('SUPABASE_URL requires HTTPS, except local development.');
  }
  if (
    supabaseUrl.username ||
    supabaseUrl.password ||
    supabaseUrl.search ||
    supabaseUrl.hash
  ) {
    throw new Error(
      'SUPABASE_URL must not contain credentials, a query, or a fragment.',
    );
  }

  const connectionString = required(env, 'DATABASE_URL');
  const databaseUrl = parseUrl(connectionString, 'DATABASE_URL');
  if (!['postgres:', 'postgresql:'].includes(databaseUrl.protocol)) {
    throw new Error('DATABASE_URL must use postgres or postgresql.');
  }
  if (!/^nene_api(?:\.[A-Za-z0-9-]+)?$/.test(databaseUrl.username)) {
    throw new Error('DATABASE_URL must use the restricted nene_api role.');
  }
  if (databaseUrl.search) {
    // pg gives query parameters precedence over the authority and pool options.
    throw new Error(
      'DATABASE_URL must not contain query parameters. Put the user and host in the URL authority; configure TLS with DATABASE_SSL_MODE and DATABASE_SSL_CA_FILE.',
    );
  }
  const sslMode = required(env, 'DATABASE_SSL_MODE');
  if (!['verify-full', 'disable'].includes(sslMode)) {
    throw new Error('DATABASE_SSL_MODE must be verify-full or disable.');
  }
  if (
    sslMode === 'disable' &&
    (!isLoopback(databaseUrl.hostname) || nodeEnv === 'production')
  ) {
    throw new Error(
      'PostgreSQL TLS may be disabled only for local development.',
    );
  }
  let ca: string | undefined;
  const demoDeployment = env.DEMO_DEPLOYMENT?.trim() || undefined;
  if (demoDeployment !== undefined && demoDeployment !== 'hosted-sandbox')
    throw new Error('DEMO_DEPLOYMENT must be hosted-sandbox when set.');
  // Production mode already forces HTTPS Auth and verified PostgreSQL TLS.
  if (demoDeployment && nodeEnv !== 'production')
    throw new Error(
      'DEMO_DEPLOYMENT=hosted-sandbox requires NODE_ENV=production.',
    );
  const hostedSandbox = demoDeployment === 'hosted-sandbox';
  const localServices =
    nodeEnv !== 'production' &&
    isLoopback(supabaseUrl.hostname) &&
    isLoopback(databaseUrl.hostname);
  const accessEnabled = env.ACCOUNT_ACCESS_ENABLED?.trim();
  if (accessEnabled && !['true', 'false'].includes(accessEnabled))
    throw new Error('ACCOUNT_ACCESS_ENABLED must be true or false when set.');
  let accountAccessMail: Environment['accountAccessMail'];
  if (accessEnabled === 'true') {
    required(env, 'SUPABASE_SECRET_KEY');
    if (localServices) {
      const mailpit = parseUrl(
        required(env, 'LOCAL_MAILPIT_URL'),
        'LOCAL_MAILPIT_URL',
      );
      if (
        mailpit.protocol !== 'http:' ||
        !isLoopback(mailpit.hostname) ||
        mailpit.username ||
        mailpit.password ||
        mailpit.pathname !== '/' ||
        mailpit.search ||
        mailpit.hash
      )
        throw new Error('LOCAL_MAILPIT_URL must be a loopback HTTP origin.');
      accountAccessMail = { provider: 'mailpit', origin: mailpit.origin };
    } else if (hostedSandbox) {
      const apiKey = required(env, 'RESEND_API_KEY');
      const from = required(env, 'RESEND_FROM');
      if (!/^[\x21-\x7e]{12,512}$/.test(apiKey))
        throw new Error('RESEND_API_KEY must be a valid API key.');
      if (
        from.length > 254 ||
        !/^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]+$/.test(from)
      )
        throw new Error('RESEND_FROM must be a single sender email address.');
      accountAccessMail = { provider: 'resend', apiKey, from };
    } else {
      throw new Error(
        'Account access email requires non-production loopback Auth and database, or DEMO_DEPLOYMENT=hosted-sandbox.',
      );
    }
  }
  if (
    env.LOCAL_TRANSFERS_ENABLED &&
    !['true', 'false'].includes(env.LOCAL_TRANSFERS_ENABLED)
  )
    throw new Error('LOCAL_TRANSFERS_ENABLED must be true or false.');
  const localTransfersEnabled = env.LOCAL_TRANSFERS_ENABLED === 'true';
  if (
    env.LOCAL_CASH_ENABLED &&
    !['true', 'false'].includes(env.LOCAL_CASH_ENABLED)
  )
    throw new Error('LOCAL_CASH_ENABLED must be true or false.');
  const localCashEnabled = env.LOCAL_CASH_ENABLED === 'true';
  if (
    env.LOCAL_INTERBANK_ENABLED &&
    !['true', 'false'].includes(env.LOCAL_INTERBANK_ENABLED)
  )
    throw new Error('LOCAL_INTERBANK_ENABLED must be true or false.');
  const localInterbankEnabled = env.LOCAL_INTERBANK_ENABLED === 'true';
  if (
    (localTransfersEnabled || localCashEnabled || localInterbankEnabled) &&
    !localServices &&
    !hostedSandbox
  )
    throw new Error(
      'Local transfers require non-production loopback Auth and database, or DEMO_DEPLOYMENT=hosted-sandbox.',
    );
  if (
    env.VNPAY_SANDBOX_ENABLED &&
    !['true', 'false'].includes(env.VNPAY_SANDBOX_ENABLED)
  )
    throw new Error('VNPAY_SANDBOX_ENABLED must be true or false.');
  let vnpaySandbox: Environment['vnpaySandbox'];
  if (env.VNPAY_SANDBOX_ENABLED === 'true') {
    if (!localServices && !hostedSandbox)
      throw new Error(
        'VNPay sandbox demo requires non-production loopback Auth and database, or DEMO_DEPLOYMENT=hosted-sandbox.',
      );
    const terminalCode = required(env, 'VNPAY_TMN_CODE');
    const hashSecret = required(env, 'VNPAY_HASH_SECRET');
    if (!/^[A-Za-z0-9]{8}$/.test(terminalCode))
      throw new Error('VNPAY_TMN_CODE must contain eight letters or digits.');
    if (!/^[\x21-\x7e]{16,256}$/.test(hashSecret))
      throw new Error(
        'VNPAY_HASH_SECRET must contain 16-256 printable characters.',
      );
    const returnUrl = parseUrl(
      required(env, 'VNPAY_RETURN_URL'),
      'VNPAY_RETURN_URL',
    );
    if (
      returnUrl.protocol !== 'https:' ||
      returnUrl.username ||
      returnUrl.password ||
      returnUrl.port ||
      returnUrl.search ||
      returnUrl.hash ||
      returnUrl.href.length > 255 ||
      returnUrl.pathname !== '/api/v1/payments/vnpay/return' ||
      !/^[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,}$/i.test(returnUrl.hostname) ||
      /(?:^|\.)(localhost|local|internal|invalid|test)$/i.test(
        returnUrl.hostname,
      )
    )
      throw new Error(
        'VNPAY_RETURN_URL must be the public HTTPS /api/v1/payments/vnpay/return endpoint without credentials, query or fragment.',
      );
    vnpaySandbox = { terminalCode, hashSecret, returnUrl: returnUrl.href };
  }
  if (
    env.ASSISTANT_AI_ENABLED &&
    !['true', 'false'].includes(env.ASSISTANT_AI_ENABLED)
  )
    throw new Error('ASSISTANT_AI_ENABLED must be true or false.');
  let assistantAi: Environment['assistantAi'];
  if (env.ASSISTANT_AI_ENABLED === 'true') {
    const apiKey = required(env, 'GEMINI_API_KEY');
    if (!assistantApiKeyPattern.test(apiKey))
      throw new Error(
        'GEMINI_API_KEY must contain 20-512 printable characters without spaces.',
      );
    const model = env.GEMINI_MODEL?.trim();
    if (model && !/^gemini-[a-z0-9][a-z0-9.-]{0,62}$/.test(model))
      throw new Error(
        'GEMINI_MODEL must be a Gemini model code such as gemini-3.5-flash-lite.',
      );
    const openAiApiKey = env.OPENAI_API_KEY?.trim();
    assistantAi = {
      apiKey,
      ...(model ? { model } : {}),
      // An optional backup key with invalid formatting must not block startup.
      ...(openAiApiKey && assistantApiKeyPattern.test(openAiApiKey)
        ? { openAiApiKey }
        : {}),
    };
  }
  const recoveryText = env.MFA_RECOVERY_CODES_ENABLED?.trim();
  if (
    recoveryText !== undefined &&
    recoveryText !== '' &&
    !['true', 'false'].includes(recoveryText)
  )
    throw new Error(
      'MFA_RECOVERY_CODES_ENABLED must be true or false when set.',
    );
  const recoveryCodesEnabled = recoveryText
    ? recoveryText === 'true'
    : !hostedSandbox;
  const thresholdText = env.FACE_MATCH_THRESHOLD?.trim() || '0.40';
  if (!/^0\.\d{1,3}$/.test(thresholdText) || Number(thresholdText) <= 0)
    throw new Error(
      'FACE_MATCH_THRESHOLD must be a decimal above 0 and below 1 with up to three places, such as 0.40.',
    );
  if (env.DATABASE_SSL_CA_FILE?.trim()) {
    if (sslMode !== 'verify-full')
      throw new Error('A PostgreSQL CA requires verify-full TLS.');
    try {
      ca = readFileSync(env.DATABASE_SSL_CA_FILE.trim(), 'utf8');
    } catch {
      throw new Error('DATABASE_SSL_CA_FILE could not be read.');
    }
  }

  return {
    nodeEnv: nodeEnv as Environment['nodeEnv'],
    host: env.HOST?.trim() || '127.0.0.1',
    port,
    localTransfersEnabled,
    localCashEnabled,
    localInterbankEnabled,
    ...(hostedSandbox ? { demoDeployment: 'hosted-sandbox' as const } : {}),
    ...(vnpaySandbox ? { vnpaySandbox } : {}),
    ...(assistantAi ? { assistantAi } : {}),
    ...(accountAccessMail ? { accountAccessMail } : {}),
    faceMatchThreshold: Number(thresholdText),
    recoveryCodesEnabled,
    supabaseUrl: supabaseUrl.toString().replace(/\/$/, ''),
    supabasePublishableKey: required(env, 'SUPABASE_PUBLISHABLE_KEY'),
    ...(env.SUPABASE_SECRET_KEY?.trim()
      ? { supabaseSecretKey: env.SUPABASE_SECRET_KEY.trim() }
      : {}),
    database: {
      connectionString,
      ssl:
        sslMode === 'disable'
          ? false
          : { rejectUnauthorized: true, ...(ca ? { ca } : {}) },
      max: 5,
      connectionTimeoutMillis: 5000,
      idleTimeoutMillis: 30000,
      statement_timeout: 5000,
      application_name: 'nene-api',
    },
  };
}
