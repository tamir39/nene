# Nene branding decision

The Open Pocket palette pairs Nene’s teal-and-apricot mark with a neutral Flutter interface. The palette also applies to the Android launcher and supports TR-05 and TR-06. Final wordmark and release artwork review remain open.

## Selected direction

Use **B — Open pocket** from the reference below for the working Nene identity. A — Clarity fold is an unselected comparison, not an alternative approved mark.

![Wallet concept board; B on the right is the selected Open pocket direction](branding/open-pocket-reference.png)

The upright wallet body, raised rear fold, curved opening, and visible insert define the mark. Preserve the gaps and proportions when preparing production artwork.

The intended meaning is **clarity and control over everyday money**:

- The wallet represents everyday money organized in one place.
- The open fold represents seeing and understanding what is available.
- The insert draws attention to one useful detail or next choice.

These are design intentions, not claims about implemented banking capabilities, regulated status, or security guarantees. The insert is a visual metaphor; it does not add payment-card issuance or a separate wallet product to the PDF scope.

## Current palette

| Color | Value | Use |
| --- | --- | --- |
| Soft teal | `#4C929E` | Open Pocket artwork and decorative details |
| Apricot | `#F6C9A5` | Pocket insert and fine decorative accents |
| Deep teal | `#154B53` | Wordmark, home balance card, selected navigation and sign-in action |
| Pale teal | `#EEF6F6` | Featured shortcuts and selected service surfaces |
| Selected teal | `#E4F0EF` | Navigation indicator and avatars |
| Ink | `#1D2526` | Headings, amounts on light surfaces, and routine controls |
| White | `#FFFFFF` | Content panels, forms and navigation surfaces |
| Canvas | `#F3F6F6` | Background behind workspace screens and forms |
| Supporting gray | `#EBF0F0` | Inset details and secondary information |
| Rule | `#DDE5E5` | Row dividers and surface boundaries |
| Transaction teal | `#00685F` | Enabled final confirmations for transfers, cash operations and sandbox checkout |
| Success green | `#1C5741` | Positive status text and completed receipt badge with a white check |

Review, retry and authenticator-only actions use the standard button styles. Success, warning and error colors signal an outcome or required attention. Page titles and amounts lead the visual hierarchy. Service labels use regular weight and group headings use medium weight.

The balance card uses a deep teal gradient and a cropped pocket outline. White summary panels lift off the gray canvas with a soft shadow. The current navigation tab uses a pale teal indicator.

## October palette study

The lighter palette was approved for the October 2026 Flutter foundation. The study below records the earlier treatment of the Open Pocket mark.

![Lighter Open pocket palette study](ui/logo-light.png)

| Color | Value | Intended use |
| --- | --- | --- |
| Soft teal | `#4C929E` | Main mark and study wordmark |
| Light apricot | `#F6C9A5` | Focus detail |
| Ivory | `#F8F7F2` | Light presentation background and reversed mark |
| Action teal | `#286E78` | Companion UI color for readable buttons, links and essential icons |

The original logo colors were deep teal `#164E63` and apricot `#F2BB91`; the lighter version supersedes those. The [three-screen UI study](UI_DIRECTION.md) records measured contrast for its revised pairs. Soft teal is reserved for the logo/large brand lettering; normal UI text and buttons use darker colors. Apricot remains decorative. Flutter uses platform typography; the system-font wordmark is not custom final lettering.

## Reference and visual check

The reference is a raster concept board produced with the built-in image-generation tool during the design discussion. The original output filename is `exec-38edb532-a91a-479a-97e8-7091f175e613.png`. This repository copy preserves the selected idea, not an installable logo or an editable vector master. No specific typeface or font license has been identified from the generated wordmark.

On 2026-10-19, a Google Lens search was narrowed to the main B symbol, excluding the wordmark and the other concept. The first two visible result groups were visually reviewed. A prominent result, [Knip by Altovera](https://play.google.com/store/apps/details?id=nl.altovera.knip), was checked on its official Google Play listing. It shares the wallet/card motif, but its rotated front card and fanned layers differ from Open pocket's upright body, sloping rear fold, curved opening, and apricot insert.

Design judgment: keep the selected direction; no near-duplicate was identified in the results reviewed. Wallet imagery is common, so this is a limited preliminary visual assessment, not proof of originality, name availability, or trademark clearance. No completed trademark registry search establishes availability for this concept or the Nene name.

## App integration and remaining production work

`app/lib/ui/nene_brand.dart` provides the shared palette, light theme and dependency-free vector painter matching the study SVG's three paths. Sign-in, customer/officer workspaces, account/profile views, creation/edit forms, loading and unavailable states use it. Android has a vector legacy icon, an adaptive launcher icon and a matching startup background.

The app bar uses a compact mark, and the Flutter session screen animates the pocket and its insert while a request is pending. It shows a still mark when reduced motion is enabled. The Android launcher and native splash artwork use the same teal-and-apricot paths. The Android adaptive foreground uses a 50 dp mark inside the launcher mask and supplies a monochrome layer for themed launchers.

Customers and officers can switch between English and Vietnamese under Profile → Settings → Language. The choice also applies to sign-in and is stored on the device. Maintain the Vietnamese copy in `app/lib/l10n/vietnamese.dart` when editing interface text. Account data and messages supplied by the server follow their existing contracts.

The app uses account data returned by the API. The first customer flow documents how checking accounts and their opening balances are created. The screen map tracks which banking flows are implemented. [Customer flow](CUSTOMER_FLOW.md) · [Screen map](SCREEN_MAP.md)

- Consolidate and review the app's editable SVG/path geometry as the release master. The concept board's small monochrome sample changes the insert treatment; resolve that discrepancy from the master instead of treating each generated sample as authoritative.
- Produce color, reversed, and single-color variants with the same silhouette. Establish clear space and a minimum size after checking 16, 24, and 48 pixel rendering and Android launcher masks.
- Choose licensed wordmark typography or deliberately drawn lettering; the preview does not identify a production font.
- Review final export/launcher mask variants before publication. Android launcher resources are now integrated; iOS launcher artwork and iOS testing remain outstanding. Preserve future iOS compatibility without adding an iOS release to the assignment.
- Review the final geometry again for visual similarity before public release; the current check applies only to this draft. Name/trademark clearance remains unresolved.

The UI study preserves the original layouts and fictional data used during design. [UI direction study](UI_DIRECTION.md) · [Project scope](../SCOPE.md)
