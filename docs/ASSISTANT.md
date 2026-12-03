# Activity-linked assistant

Implemented 5 November 2026 for **BR-14**, PDF p. 2, Business 7; extended with [bill/phone links](SANDBOX_PAYMENTS.md), [fictional other-bank transfers](LOCAL_INTERBANK.md) and the [movie-ticket demo](MOVIE_TICKET_DEMO.md). The source requires conversational answers with activity links. No particular AI vendor/model is prescribed. The assistant does not settle services or complete full BR-14 acceptance.

## Implemented behavior

Customer home → **Ask Nene** opens an in-session chat using the existing Flutter identity and palette. Customers can type English or Vietnamese questions; rule-based replies are in English. A small deterministic interpreter in NestJS recognizes supported requests, asks for a missing/ambiguous history month, and returns typed activity descriptors. It is rule-based language handling, not a generative model or unrestricted financial adviser. An [optional AI fallback](#optional-ai-fallback), off by default, interprets only the messages this interpreter does not understand.

| Request | Result |
| --- | --- |
| `Show transactions for October 2026`, `History 2026-10`, `Xem lịch sử tháng 10/2026` | Open history for `2026-10` → choose one of the customer's accounts → existing posted-history screen with that month selected. |
| `Show my history`, then `October 2026` | Ask which month, retain a bounded history-month follow-up context, then offer the correct link. |
| `Transactions this month`, `lịch sử tháng trước` | Resolve the month on the backend using UTC+07, including year rollover. |
| `Transfer money`, `chuyển khoản` | Open the existing local same-bank transfer form after choosing an eligible VND checking account. |
| `Deposit money`, `rút tiền` | Open the existing simulated cash deposit/withdrawal form after choosing an eligible VND checking/saving account. |
| Phone top-up or electricity/water bill request | Open the labelled demo-service screen. Explain that checkout needs configuration and normal review/TOTP, and cannot settle a real bill or credit a phone. |
| Other-bank transfer request | Offer `interbank_transfer`: choose an owned VND checking account, then open the clearly labelled fictional bank/recipient form. The ordinary review/reference/TOTP checks still apply; no real bank receives money. |
| `Buy movie tickets`, `Mua vé xem phim` | Offer `movie_tickets`: open the fictional movie catalogue without selecting an offer. Read-only preview works before VNPay setup; configured checkout requires its ordinary review/TOTP. No real ticket or reservation is issued. |
| Flight, hotel or e-commerce request | Explain that these categories remain unimplemented. Mixed movie/other-category requests need clarification; never silently choose a category or claim a booking. |
| Multiple recognized activities, invalid/full date, missing year, unsupported request | Clarify the activity/month or explain the supported requests. No guessed financial operation. |

Explicit history dates support `YYYY-MM`, `MM/YYYY`, English full/three-letter month plus year and `thang M [nam] YYYY`. Years follow the existing history contract, 2000–2100. Unsupported phrasing may need rewording; this is not a general language model. A bare month without a year is not silently assigned to the current year.

Activity buttons never submit money movement, select a recipient, prefill an amount, seed funds or generate transaction authorization. The customer chooses an account from the backend-owned account list and enters details in the ordinary form. Existing local enablement, funds, reference, threshold, review and transaction-bound TOTP checks still apply. Financial links return to chat through the existing Back action; normal Home history links continue to start with the current month.

Chat has loading/error/retry and clear-conversation states. It retains at most 40 messages in memory while the current customer workspace is active. Retry does not duplicate the failed customer message. Sign-out/session change clears messages and rejects late responses; clearing chat also discards an in-flight result. Returning from an activity retains the current conversation. There is no persistent transcript, background agent, voice feature, investment advice or autonomous payment. An external AI provider is used only by the optional fallback below.

## API and authorization

`POST /api/v1/me/assistant/messages` requires a valid active customer session. Officers are denied. The global Supabase session/profile boundary is unchanged. Responses send `Cache-Control: no-store`.

Request: `{ "message": "history October 2026", "context": "history_month" }`. Context is optional/null and only that enum value is accepted. The server accepts a nonblank message of at most 500 UTF-16 code units; other properties, unsupported context and control characters are rejected with 400. Context is a conversation hint, never permission.

Response: `{ "reply": "...", "actions": [{ "type": "history", "month": "2026-10" }], "context": null }`. The action types are `history`, `transfer`, `interbank_transfer`, `deposit`, `withdrawal`, `bills`, `phone` and `movie_tickets`. Only history has a month. There are no client-selected account IDs, offer IDs, provider URLs, arbitrary paths or financial payloads. Flutter validates the response and action allowlist before rendering plain text and local navigation buttons. Transport disables redirects, bounds responses to 16 KiB and applies a 15-second timeout.

The interpreter has no database/service/provider dependency: after normal session/profile authorization, it cannot read private banking records or mutate anything. The destination APIs still independently enforce ownership and financial rules. Questions about another customer's history and obvious credential/URL/account-number input receive a neutral explanation; this is not a guarantee of detecting every sensitive string. The UI asks users not to enter such data. Messages are not written to application logs or the database. They reach an external AI service only through the optional fallback below, when it is enabled.

## Optional AI fallback

Added 25 November 2026 so BR-14's chatbot can answer phrasing the rules do not cover. The backend can also use an optional OpenAI backup within the same request. Provider calls are **off by default** and use the existing Flutter response contract.

**When it runs.** Only when `ASSISTANT_AI_ENABLED=true` and the rule-based interpreter returns its generic "not understood" reply. Supported intents, month clarifications, multi-activity clarifications, unimplemented-category explanations and sensitive-input/other-customer refusals never reach the model. Messages containing a run of six or more digits or an email address are also kept on the server, so typed codes or contact details are not shared.

**What is sent.** Each provider request carries a fixed prompt with the current month in UTC+07 and the customer's message as the only user turn. The server attaches no banking, profile, sign-in or conversation history. It uses `fetch` without redirects. Keys travel in provider authentication headers. The prompt describes the synthetic course demo and asks for up to three plain-text sentences in the customer's language and at most one of eight allowlisted screens.

**Built-in facts.** The system prompt also carries a short, fixed list of facts about Nene, so the model can answer common how-to questions instead of only naming a screen. The facts cover:
- what every money movement needs (an accepted reference photo plus an authenticator code);
- where the authenticator and reference photo are set up, and the 60-day photo access;
- the below-5,000,000 VND limit and why it exists;
- 12-digit account numbers and fictional other banks;
- simulated cash, and VNPay sandbox demo services;
- officer-set savings rates, the next mortgage payment day and amount for its saved interval, and fictional offices near TDTU;
- who can edit which profile fields.

The model is told to use only these facts and to say it does not know otherwise. The facts are static product information written in [assistant-model.service.ts](../backend/src/assistant/assistant-model.service.ts); they contain no customer data. Keep them in step with the product when behaviour changes.

**Validation.** Both providers receive a JSON schema for `reply` and `actions`. Gemini uses `generationConfig.responseFormat.text` with `mimeType: APPLICATION_JSON`, `thinkingLevel: minimal`, `maxOutputTokens: 1024` and medium-and-above safety blocking for the four adjustable harm categories. OpenAI uses structured output in the Responses API. [Gemini structured outputs](https://aistudio.google.com/docs/structured-output) · [OpenAI structured outputs](https://developers.openai.com/api/docs/guides/structured-outputs)

The server validates both providers' replies with `parseAssistantAnswer`. It accepts a nonblank reply of at most 600 characters with no control or invisible characters, markup, links or runs of nine or more digits. It accepts at most one allowlisted action, with a `YYYY-MM` month in 2000–2100 only for `history`. The model cannot set conversation context. Action descriptors open ordinary forms with their account selection, review and transaction-bound TOTP. [Response validation](../backend/src/assistant/activity-assistant.ts)

**Model sequence.** The primary is `gemini-3.5-flash-lite` unless `GEMINI_MODEL` selects another model. The backend tries `gemini-3.1-flash-lite` after a retryable error such as a missing model, overload, quota exhaustion, connection failure or a slow reply. It uses a single Gemini attempt when both model names are the same. [Gemini models](https://aistudio.google.com/docs/models)

- Leave `OPENAI_API_KEY` blank for the Gemini-only sequence. The first model has up to 6 s with a distinct Gemini backup. The server starts the backup when at least 2.5 s of the 11 s budget remain. If both Gemini models encounter a 5xx or connection failure, the server can retry the primary once after a 0.5 s pause.
- Set `OPENAI_API_KEY` to add one OpenAI `gpt-6-luna` attempt as the final fallback. The first Gemini attempt has up to 3.5 s, and Gemini can use up to 6.5 s total, leaving the rest of the 11 s budget for OpenAI. OpenAI can start sooner if Gemini fails sooner. If a confirmed Gemini credential, service or regional error applies to both Gemini models, the backend can advance directly to OpenAI.

**Failure handling.** A blocked prompt, a rejected prompt or unusable model output returns the built-in reply. The built-in reply also covers unavailable providers, the 32 KiB provider response cap, the limit of four concurrent AI requests and expiry of the 11 s AI budget. The app waits up to 15 s for the whole request.

**Answer cache.** To save free-tier quota and time, a validated answer is reused for the same question in the same month (UTC+07) for up to 6 hours. "Same question" ignores letter case and extra spaces. The cache lives only in the server's memory: it holds at most 500 entries and is cleared on every restart or deploy. Its key is a one-way SHA-256 fingerprint of the month and the normalised message, so the message text itself is never kept. Failures, blocks and invalid output are never cached. Because answers contain no customer data and the key includes the month, a cached answer is the same answer anyone asking that question that month would get. Failures are logged as a short reason (for example `HTTP 429` or `timeout`), and a backup try is logged with both model names. Message text, model output and the API key are never logged or returned.

**Configuration.** `ASSISTANT_AI_ENABLED` defaults to `false`. When enabled it requires a backend `GEMINI_API_KEY` with 20–512 printable characters. The project owner can add the optional `OPENAI_API_KEY` under the API service's **Environment** settings in Render and deploy. Both keys stay on the backend. An absent or malformed OpenAI key keeps the Gemini-only sequence. [Hosted environment example](../backend/hosted.env.example)

**Usage and limits.** In Google AI Studio, select the API key's project to compare usage with the request and token limits for each Gemini model. In the OpenAI API Platform, select the key's project in Analytics to review usage and spend. OpenAI rate-limit response headers cover the active rate window. The organization's billing page shows prepaid balance. Nene does not keep its own usage or quota counters. [Gemini rate limits](https://aistudio.google.com/docs/rate-limits) · [OpenAI usage and costs](https://help.openai.com/en/articles/10478918-reviewing-api-usage-and-costs) · [OpenAI rate limits](https://developers.openai.com/api/docs/guides/rate-limits)

**Provider terms.** These come from the [Gemini API Additional Terms](https://aistudio.google.com/docs/terms), effective 23 March 2026, and must be checked before turning the fallback on for a published build:
- **Free-tier data use.** On unpaid quota, Google uses submitted content and generated responses to provide, improve and develop its products and services. Human reviewers may read, annotate and process API input and output after Google disconnects it from the account, key and project. Google says not to submit sensitive, confidential or personal information. The pricing page marks free-tier content as "used to improve our products" and paid-tier content as not.
- **Paid tier.** Google does not use prompts or responses to improve its products. It logs them for a limited period only to detect policy violations.
- **Age.** The terms require users to be 18 or older and forbid use in a service "directed towards or is likely to be accessed by individuals under the age of 18". Since 25 November 2026 the privacy policy states that Nene is intended for users aged 18 and older.
- **Region.** Only paid services may be used when the app is available to users in the EEA, Switzerland or the UK. The free tier therefore fits only if the Play listing excludes those regions.
- **Logging.** AI Studio's [request logging](https://aistudio.google.com/docs/logs-policy) applies only to billing-enabled projects, where it is on by default for new projects and keeps prompts up to 55 days. Turn it off there so the "Nene does not store messages" statement stays true.

**OpenAI data use.** Nene sends `store: false` to disable response storage for later retrieval. OpenAI does not train on API data by default. Its abuse-monitoring logs may include prompts and replies and are ordinarily retained for up to 30 days. [OpenAI API data controls](https://developers.openai.com/api/docs/guides/your-data)

**Limits.** Validation checks the reply shape and allowlisted actions. Model wording still needs human verification. The fallback sees one message at a time and uses the selected provider's quota and billing. Keep the [privacy policy](PRIVACY_POLICY.md) and Play Data safety answers aligned with the active providers.

## Verification

- Backend lint/build and **113 tests** pass; formatting passes. New pure and HTTP tests cover English/Vietnamese dates, missing/ambiguous/invalid months, UTC+07/year rollover, follow-ups/context switching, unsupported services, sensitive input, forged payloads, session requirements and officer denial. HTTP tests use Auth/profile fakes and reject unexpected banking queries; they are not a real Supabase test.
- Flutter analysis, all **216 tests** and the debug web build pass. The 11 new assistant tests cover action validation, retry, session clearing, bounded memory, history navigation/month preservation, no-account state, large text and all three financial-form handoffs without posting. A 390-pixel synthetic conversation capture was rendered and visually inspected; it is widget evidence, not live Edge/Supabase or Android acceptance.
- No schema/grant or provider configuration changed. No new database fixture is required for the deterministic interpreter; existing account/history/confirmation endpoints retain their prior verification limits.
- The user will test interactively later. No Docker/demo server, emulator or Android Studio was started. Branch PR #29 remains a draft with its database/interactive checks pending. The unavailable shared `D:\Data\Downloads\Policies` bundle was checked again; no compliance claim is made.

- AI fallback, 25 November 2026 (Gemini): backend `npm run check` passes (lint, build, all tests), and Prettier passes. Tests mock the Gemini REST API at the `fetch` boundary, so no network or real key is used. They cover:
  - the exact request: endpoint, key header only, body fields and no sampling parameters;
  - mapped actions, with thought parts ignored, and a Vietnamese reply;
  - invalid JSON, unknown actions or extra fields, bad months, and oversized/markup/link/control-character replies;
  - `SAFETY`/`MAX_TOKENS`/other finish reasons, prompt blocks, empty candidates, HTTP 400/403/429/500/503 and oversized bodies;
  - the timeout and the concurrency cap;
  - no call when disabled, or for supported, clarifying and refusal outcomes;
  - prompt-injection outputs;
  - checks that the key never appears in URLs, logs or responses.

  The [hosted sandbox record](HOSTED_DEMO.md#oregon-api-for-android-build-10) documents the subsequent live Gemini check. Live OpenAI verification requires the project owner's API key and a synthetic test message.

When the user chooses to test, start/restart local `run.bat`, sign in as a customer, choose **Ask Nene** and try the examples above. Check that a history link preserves its month after selecting an account, Back restores the conversation, and sign-out clears it. Financial links only open their ordinary forms; bill/phone links show the labelled demo and disabled checkout while credentials are missing. The launcher remains local-use and uncommitted. The counts above describe the original assistant slice; extension evidence is recorded in [SANDBOX_PAYMENTS.md](SANDBOX_PAYMENTS.md).

## Remaining PDF work

Complete service fulfillment acceptance separately from the implemented demo links. Confirm conversational adequacy during human/lecturer acceptance; a fixed example response or unlinked FAQ alone is not the complete requirement. Full Android, hosted/session and human end-to-end acceptance remain open.

Face comparison itself and AWS stay undecided. Existing high-value posting remains blocked and reference acceptance is not completed eKYC. Branch-map testing stays deferred as requested.
