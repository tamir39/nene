// Branded page shown after VNPay sends the customer back. It is a fixed
// document: no request values are ever interpolated, and the strict CSP set
// by the controller blocks scripts, external loads, forms and framing.

const logo = `<svg class="logo" viewBox="0 0 320 320" aria-hidden="true">
<path fill="#4C929E" d="M8 92Q8 68 34 61L239 7Q278-3 278 39L278 78L155 118Q55 86 8 92Z"/>
<path fill="#F6C9A5" d="M168 125L282 86Q306 78 306 102L306 145Q236 143 168 125Z"/>
<path fill="#4C929E" d="M4 120Q4 102 25 107C98 115 173 156 302 159Q320 159 320 181L320 267Q320 320 269 320L55 320Q4 320 4 269Z"/>
</svg>`;

const receiptIcon = `<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" d="M6 3h12v18l-3-2-3 2-3-2-3 2V3Zm3 5h6m-6 4h6"/></svg>`;
const infoIcon = `<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" stroke-width="2"/><path fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" d="M12 11v5.5M12 7.6v.1"/></svg>`;

// The Android browser fallback points to the same public page, with no order data.
const appReturn =
  'intent://payments/return#Intent;scheme=nene;package=vn.nene.bank;S.browser_fallback_url=https%3A%2F%2Fnene-43ej.onrender.com%2Fapi%2Fv1%2Fpayments%2Fvnpay%2Freturn%23switch-back;end';

const styles = `
:root {
  color-scheme: light;
  --canvas: #F3F6F6;
  --surface: #FFF;
  --ink: #1D2526;
  --muted: #526062;
  --line: #DDE5E5;
  --brand-deep: #154B53;
  --brand-tint: #EEF6F6;
}
* { box-sizing: border-box; }
body {
  margin: 0;
  background: var(--canvas);
  color: var(--ink);
  font-family: "Be Vietnam Pro", system-ui, sans-serif;
  line-height: 1.55;
  overflow-wrap: anywhere;
}
.shell {
  max-width: 32.5rem;
  margin-inline: auto;
  padding-inline: 1.25rem;
}
header {
  background: var(--surface);
  border-bottom: 1px solid var(--line);
}
.brand {
  display: flex;
  align-items: center;
  gap: .55rem;
  padding-block: .7rem;
  color: var(--brand-deep);
  font-size: 1.65rem;
  font-weight: 750;
  letter-spacing: -.04em;
}
.logo { flex: none; width: 1.75rem; height: 1.75rem; }
main { padding-block: 1.5rem 2rem; }
.card {
  padding: clamp(1rem, 5vw, 1.5rem);
  background: var(--surface);
  border: 1px solid var(--line);
  border-radius: 1rem;
  box-shadow: 0 2px 4px #152C3010, 0 7px 20px #152C300A;
}
.status-mark {
  display: grid;
  place-items: center;
  width: 2.75rem;
  height: 2.75rem;
  margin-bottom: .75rem;
  border-radius: .8rem;
  background: var(--brand-tint);
  color: var(--brand-deep);
}
.status-mark svg { width: 1.5rem; height: 1.5rem; }
h1, p { margin: 0; }
h1 { font-size: 1.625rem; line-height: 1.2; letter-spacing: -.02em; }
.lead { margin-top: .45rem; color: var(--muted); }
.handoff {
  margin-top: 1.25rem;
  scroll-margin-block-start: 1rem;
}
.return-link {
  display: block;
  min-block-size: 3rem;
  padding: .7rem 1rem;
  background: var(--brand-deep);
  color: var(--surface);
  border-radius: .625rem;
  text-align: center;
  text-decoration: none;
  font-weight: 650;
}
.return-link:focus-visible {
  outline: 2px solid var(--brand-deep);
  outline-offset: 3px;
}
.return-link:hover { text-decoration: underline; }
.hint { margin-top: .75rem; color: var(--muted); font-size: .875rem; }
.handoff:target .return-link { display: none; }
.handoff:target .hint { margin-top: 0; }
.footnote { margin-top: 1rem; color: var(--muted); font-size: .875rem; }
`;

function page(title: string, lead: string, icon: string): string {
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${title} · Nene</title>
<style>${styles}</style>
</head>
<body>
<header><div class="shell brand">${logo}<span>nene</span></div></header>
<main class="shell">
<article class="card">
<div class="status-mark">${icon}</div>
<h1>${title}</h1>
<p class="lead">${lead}</p>
<div class="handoff" id="switch-back" tabindex="-1">
<a class="return-link" href="${appReturn}">Back to Nene</a>
<p class="hint">If Nene stays closed, switch back to the app and choose <strong>Check payment status</strong>.</p>
</div>
</article>
<footer class="footnote">VNPay sandbox · Test payments only</footer>
</main>
</body>
</html>`;
}

/** Shown when VNPay's signed result was verified and recorded (or already was). */
export const RETURN_PAGE_RECEIVED = page(
  'Payment result received',
  'Nene recorded an update from VNPay.',
  receiptIcon,
);

/** Shown for every other visit: no query, tampered or unverifiable values. */
export const RETURN_PAGE_DEFAULT = page(
  'Return to Nene',
  'Nene records payment results only after verifying VNPay’s signature.',
  infoIcon,
);
