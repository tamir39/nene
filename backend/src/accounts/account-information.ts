/** Simple monthly estimate, nearest minor unit, half up. No interest posting. */
export function monthlyProfit(balance: string, annualBps: number): string {
  if (
    !/^\d+$/.test(balance) ||
    !Number.isInteger(annualBps) ||
    annualBps < 0 ||
    annualBps > 2000
  )
    throw new Error('Invalid savings calculation inputs.');
  return ((BigInt(balance) * BigInt(annualBps) + 60000n) / 120000n).toString();
}

/**
 * Two-week equivalent of a monthly repayment: the same yearly total spread
 * over 26 payments, `ceil(monthly × 12 / 26)` in whole minor units using
 * BigInt. A display equivalent only, not a separate biweekly schedule.
 */
export function biweeklyDue(monthlyDue: string): string {
  if (!/^\d+$/.test(monthlyDue))
    throw new Error('Invalid repayment calculation input.');
  return ((BigInt(monthlyDue) * 12n + 25n) / 26n).toString();
}

export type MortgagePaymentInterval = 'monthly' | 'biweekly';

/** First sample due date on the Vietnam (UTC+07) calendar. */
export function firstMortgageDueOn(
  createdAt: Date,
  interval: MortgagePaymentInterval,
): string {
  const vietnamDate = new Date(createdAt.getTime() + 7 * 60 * 60 * 1000);
  const year = vietnamDate.getUTCFullYear();
  const month = vietnamDate.getUTCMonth();
  const day = vietnamDate.getUTCDate();
  if (interval === 'biweekly')
    return new Date(Date.UTC(year, month, day + 14)).toISOString().slice(0, 10);

  const lastDay = new Date(Date.UTC(year, month + 2, 0)).getUTCDate();
  return new Date(Date.UTC(year, month + 1, Math.min(day, lastDay)))
    .toISOString()
    .slice(0, 10);
}

export const informationColumns = `
  case when type='saving' then (select annual_rate_bps from bank.savings_policy where id) end as "annualRateBps",
  case when type='saving' then (select revision from bank.savings_policy where id) end as "rateRevision",
  case when type='mortgage' then (select principal_remaining_minor::text from bank.mortgage_schedule where account_id=banking_accounts.id) end as "principalRemainingMinor",
  case when type='mortgage' then (select monthly_due_minor::text from bank.mortgage_schedule where account_id=banking_accounts.id) end as "monthlyDueMinor",
  case when type='mortgage' then (select payment_interval from bank.mortgage_schedule where account_id=banking_accounts.id) end as "paymentInterval",
  case when type='mortgage' then (select to_char(next_due_on,'YYYY-MM-DD') from bank.mortgage_schedule where account_id=banking_accounts.id) end as "nextDueOn"`;

export function withInformation<
  T extends {
    type: string;
    balanceMinor: string;
    annualRateBps?: number | null;
    monthlyDueMinor?: string | null;
  },
>(account: T) {
  if (account.type === 'saving' && account.annualRateBps != null)
    return {
      ...account,
      monthlyProfitMinor: monthlyProfit(
        account.balanceMinor,
        account.annualRateBps,
      ),
    };
  if (account.type === 'mortgage')
    return {
      ...account,
      biweeklyDueMinor:
        account.monthlyDueMinor == null
          ? null
          : biweeklyDue(account.monthlyDueMinor),
    };
  return account;
}
