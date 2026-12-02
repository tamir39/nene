# Nene UI direction study

The current Flutter direction uses teal-and-apricot Open Pocket branding with neutral forms and detail pages. The layout references and HTML study below document earlier iterations. The HTML study uses fictional identities, references, dates, amounts and rates. [Current brand palette](BRANDING.md)

## Build 10 styling, 3 December 2026

Profile uses the Services row layout and spacing for contact details and settings. The account identity sits on a white card. At large text sizes, the identity text takes priority over the decorative avatar. Payments, activity, transfer, security, identity, assistant and branch screens share more of the same typography, panel surfaces and spacing. Text fields offer a clear action when they contain text, including both sign-in fields. The password visibility toggle remains beside the clear action. On Android, the status inset uses the white header surface with dark system icons.

Build 12 combines bills and phone top-up into one **Bills and top-ups** entry in Services. The shared screen still offers each payment type. Movies stays a separate destination. Profile gives labels and values more room in its two-line rows.

## Open Pocket branding, 1 December 2026

Home puts the available balance on a compact deep-teal card with an outline of the Open Pocket mark. Transfer, History and Bills appear below it when available. The checking-account row opens account details and has its own copy control. Services highlights Transfer in pale teal and groups the remaining actions into regular-weight rows. The active tab uses deep teal. Most controls use ink, and enabled final transfer, cash and checkout buttons use transaction teal. This pass applies the hierarchy to screens supporting BR-01–BR-13 and TR-06.

Assistant opens with a short explanation and a list of suggested questions above a single message field. During a conversation, the same suggestions are available from the header. Payment confirmations remain in the relevant banking screens. The privacy reminder stays below the message field.

## Flutter layout revision, 1 December 2026

The second Flutter pass applies the surface, typography and navigation choices to the inner screens for BR-01–BR-13 and TR-06. Transfer and cash forms group the source account, recipient and amount. Review and receipt surfaces lead with the amount and outcome. Activity groups posted entries by Vietnam date and brings the account and month controls together. Customers can expand an entry to see its full reference. Payments distinguish service selection, bill amounts and ticket details. Security, identity and officer forms use a short page introduction and a focused surface for the current step. Profile, offices and the assistant use layouts specific to those tasks.

The design references were the recipient and confirmation screens in [Techcombank’s transfer guide](https://techcombank.com/thong-tin/thong-bao/ra-mat-tinh-nang-dat-lich-chuyen-tien-tren-techcombank-mobile), the review sequence in [Wise’s transfer guide](https://wise.com/help/articles/2977959/how-do-i-send-money), the date controls in [Starling’s Spending Insights](https://www.starlingbank.com/features/spending-insights/), and Monzo’s [account activity](https://monzo.com/blog/2019/09/20/the-monzo-app-is-changing) and [security setup](https://monzo.com/blog/introducing-our-industry-first-security-tools) screens. Nene uses its own Open pocket artwork, teal and apricot palette and Vietnamese typography.

This revision reorganizes the Flutter screens for BR-01, BR-05–BR-11, BR-13 and TR-06. The balance sits on a raised surface against the Open pocket artwork. Home shows the checking balance, transfer and history shortcuts, and compact summaries. Accounts lets customers switch between their account details. Services puts transfers first and groups cash, bills, tickets and offices below. The officer home puts customer search first. Customer and officer sign-out opens a confirmation.

The layout draws on [Techcombank Mobile’s published 2026 screens](https://techcombank.com/thong-tin/thong-bao/techcombank-ra-mat-giao-dien-hoan-toan-moi-nang-tam-trai-nghiem-tai-chinh-so) for branded surfaces and task destinations, and [Monzo’s Home design notes](https://monzo.com/blog/how-we-built-the-new-home-screen) for balance and activity hierarchy. The artwork is drawn from Nene's own pocket mark. The HTML study below remains a historical reference.

[Open the interactive study](ui/index.html) · [Complete screen map](SCREEN_MAP.md) · [Brand reference](BRANDING.md)

![Sign-in, customer home and officer workspace proposals](ui/overview.png)

The HTML is a self-contained, local design artifact, not a new web banking product. Open `docs/ui/index.html` in a browser. It loads only local CSS, JavaScript and an SVG. It has no API access, analytics, remote fonts or persistence; its content security policy disables connections and form submission. Do not enter real credentials. Screen actions open planning notes, not implemented financial flows.

## Three representative screens

| Screen | Direction and scope | Review artifact |
| --- | --- | --- |
| Shared sign-in | Large Open pocket mark, short welcome, persistent email/password labels, one primary sign-in action and officer-provisioning guidance. Role comes from authenticated server data; no role picker or self-signup. BR-01/BR-03. | [Sign-in](ui/index.html#signin) |
| Customer home | Checking balance first, common actions next, separate saving/mortgage summaries, recent history and a branch shortcut below. Five destinations: Home, Accounts, Services, Assistant, Profile. No asset/debt aggregation or financial analytics. BR-05–BR-09/BR-11/BR-13. | [Customer home](ui/index.html#home) |
| Officer workspace | Create customer as the main action; find a customer, continue incomplete identification, access savings-rate management. Four destinations: Workspace, Customers, Rates, Profile. One mobile app, with a distinct officer interface. BR-01–BR-03/BR-06. | [Officer workspace](ui/index.html#officer) |

Phone frames are approximately 390 × 844 CSS pixels on the desktop board. Content scrolls within them; bottom navigation stays reachable. Some secondary content is intentionally below the first viewport. Small displays stack the three studies vertically. The customer account summary is not the complete account-detail layout: saving details must show monthly monetary profit, and mortgage details must show the chosen repayment convention and due amount.

## Visual direction and implementation status

- **Surfaces:** warm ivory page, white form/account surfaces including the checking summary, pale teal supporting surfaces, and limited action-teal controls. Use open spacing and modest rounding, not a card around every paragraph.
- **Apricot:** retain the logo insert and small emphasis details. Do not use apricot text on ivory or rely on an apricot outline to identify an essential control. Officer/customer avatar tints are decorative.
- **Typography:** use a familiar system sans for the study, with 23–25px screen titles, 32px balance, 16px inputs, 14–16px main copy and 12px secondary copy. Compact navigation labels are 11px. Browser rendering uses Segoe UI/Arial; Flutter uses platform typography with text-scaling checks for the implemented forms. No font package is added. The plain `nene` text beside the mark is a study lockup, not approved production wordmark lettering.
- **Numbers and language:** separate amounts by account type and write status in words. English is the current UI language. The first Flutter account uses VND and integer grouping without fractional units; the HTML's nonzero amounts remain fixtures. Other currency and savings/mortgage calculation policies remain open. These choices do not add multilingual or multi-currency requirements.
- **Controls:** consistent outline icons, labeled actions, visible keyboard focus, neutral secondary actions and action-teal (`#286E78`) primary controls. The lighter logo teal (`#4C929E`) is not used behind white button text or for small UI text. Proposed Flutter touch targets should be at least 48 logical pixels. Final platform accessibility must be verified in the implementation.
- **Tone:** short, calm instructions. Missing data is not zero; uncertain financial outcomes are not success. Errors explain a next action without exposing provider or database internals.

The code-authored [study SVG](ui/open-pocket-study.svg) follows the selected main B reference: upright body, rising rear fold, curved opening and apricot insert. It is used to keep the mockups consistent. It is not a finalized production master, launcher asset, approved wordmark, or a new trademark assessment. Production geometry, clear space, small-size and launcher-mask checks remain on the roadmap.

## Preview interactions

- Each screen's **Preview state** selector exposes default/loading/error; customer and officer also expose empty states. They are manual fixtures and do not call services.
- Sign-in provides a password visibility toggle. Submitting displays a preview-only message and does not authenticate or transmit/store input.
- Customer home can hide/show the checking amount. Account, service, history, branch and assistant actions open requirement-linked notes.
- Officer search in the HTML filters two synthetic examples. Flutter's separate first flow now calls NestJS for authorized customer search and local synthetic provisioning; the HTML does not connect to it.
- Planning-note dialogs support Escape and restore focus to the initiating control. The state “Try again” action returns to the default fixture; it does not imply server recovery.

## Verification record

Initial interaction/layout checks on 2026-10-19 used a temporary headless Microsoft Edge browser and local files. Those checks are retained for unchanged behavior. Revision 02 was visually reviewed and captured through the in-app browser, with rendered color inspection and recalculated contrast:

- Reviewed all three original PDF pages visually and extracted their text; mapped all BR-01–BR-14 to destinations/journeys in [SCREEN_MAP.md](SCREEN_MAP.md). No original assessment file was modified.
- Rendered and visually inspected the three default screens, error/empty examples and narrow layout. Loading states and all selector changes were exercised. No page JavaScript errors or external requests occurred.
- At 1440, 768, 390 and 320px viewport widths, neither the page nor phone content areas had horizontal overflow. At 390px, a 200% text-size stress check had no horizontal overflow in the scrollable content regions, but crowded/clipped the fixed bottom-navigation labels. An adaptive large-text navigation treatment is required before app implementation; this study does not pass a full 200% accessibility review.
- Exercised search match/no-match/reset, hide/show balance, password visibility, loading submit disablement, screen-map dialog opening, Escape closure and focus restoration. All buttons had visible text or accessible labels.
- Revision 02 solid-color text pairs, using WCAG relative luminance: white/action teal **5.85:1**, action teal/ivory **5.45:1**, balance ink/white **14.00:1**, secondary ink/white **6.41:1**, secondary ink/pale teal **5.89:1**, action teal/avatar tint **4.86:1**. These text pairs exceed 4.5:1. Unchanged error text/ivory remains **6.67:1** and input border/white **3.99:1**. Soft logo teal on ivory is **3.31:1** and on pale teal **3.26:1**; use it only for the mark and large brand lettering, not small text. Light apricot/ivory is **1.42:1**, so apricot is decoration, not an essential icon or text color.
- Reviewed Markdown links and Git diff before publishing. No application tests were needed for this isolated design/documentation change; no application behavior changed.

Flutter verification is recorded in [SETUP.md](SETUP.md). The first customer flow passes analysis and 54 mobile tests, including sign-in/creation at 200% text with keyboard insets on a small phone, role boundaries, protected-page clearing, exact creation retries and background/resume preservation. The backend and database checks are recorded separately there. Flutter displays actual API-backed checking accounts and provides local officer provisioning and permitted edits. The HTML's fixed bottom navigation, sample balances/history, saving/mortgage summaries and financial controls remain unimplemented. Reference assistance/review is now implemented separately in the Flutter workspace; see REFERENCE_FLOW.md. Still to verify: remaining screen layouts, final wordmark, full screen-reader traversal, large-text navigation once implemented, and actual financial/security behavior. Banking/provider choices and lecturer interpretations remain in [SCREEN_MAP.md](SCREEN_MAP.md) and [SCOPE.md](../SCOPE.md).

## Next implementation boundary

The [first local officer-to-customer journey](CUSTOMER_FLOW.md) is implemented. The [identity verification map](IDENTITY_VERIFICATION.md), simplified 2026-10-27, details customer reference enrollment/status and officer assistance/review using this approved palette. It adds no rendered screens or application behavior.

The [reference foundation](REFERENCE_FLOW.md) now implements provider-neutral photo selection/capture, private storage, clear status and officer acceptance/correction in the same Flutter workspace. Its local demo notice and retention defaults are documented there. It uses “Reference accepted,” not “Verified” or “eKYC complete.” The sequence follows `not_started`, `draft`, `submitted`, `needs_changes` and `reference_accepted`; it does not depend on liveness, a native provider bridge or an AWS decision. The web demo is the interactive review target; native camera behavior remains to validate.

The later high-value flow still needs an actual server-side one-to-one comparison against the accepted reference, with honest replay/spoof limits and a separate result for the operation. Its implementation/provider remains undecided. Every financial transaction also requires transaction-bound 2FA. Hosted activation and the remaining account types stay open. Keep all later PDF features in the roadmap.

## Planned transaction confirmation and 2FA

[TRANSACTION_FLOW.md](TRANSACTION_FLOW.md), mapped on 2026-10-27, defines shared review, conditional high-value identity check, transaction 2FA and result/recovery content for S02–S05. It adds no rendered financial screen or app behavior. Keep the approved lighter colors and show the server-reviewed amount/destination through confirmation; do not introduce fictional balances or success receipts as real data.

Supabase authenticator TOTP remains the working candidate after the isolated provider and backend-safeguard experiments; customer integration and factor selection remain open. The [authenticator lifecycle plan](AUTHENTICATOR_LIFECYCLE.md) details one Profile → Transaction security feature: status, fresh password, QR/manual key, first-code check, replacement, conditional one-time backup codes and blocked/help states. Backup codes passed an [isolated provider capability check](RECOVERY_SESSION_COMPATIBILITY.md) but remain experimental/unconfigured in the demo; Nene must restrict their use to restoring an authenticator. No rendered S06 layout is added by this plan.

A successful setup, recovery or `aal2` login is not transaction authorization. Wrong/expired proof, changed details and uncertain replies need clear recovery; **Check status** refers to the same server-owned request/operation. TOTP has no resend action. Mask secrets while backgrounded so same-phone authenticator setup can resume safely; clear them on cancellation, expiry, logout or customer change. Keep the existing lighter palette, labels and keyboard/large-text behavior. The session probe reproduced unsafe peer broadcasts, so browser session ownership and refresh coordination must be proved before these screens are integrated. The user starts the Edge demo with `run.bat`; no Android Studio/emulator launch is part of this planning work.
