# Butlerly design specification gap analysis and UI audit backlog

Status: documentation-only evidence for [Issue #386](https://github.com/Jack84283/Butlerly/issues/386)

Audited review baseline: PR head `ff7326b3` on 2026-12-05. Application sources at that head are unchanged from base `main` at `666c0176`.

This report distinguishes **source-confirmed** findings from **rendered inspection required** follow-ups. A source-confirmed item is supported by current code/tests. An inspection item is a verification task, not a claim that the UI is defective. This change does not modify application code.

## Concise gap analysis

Before V2, `DESIGN.md` mixed old and current palettes, documented only Light/Dark, treated a 48px preferred target as button visual height, duplicated implementation guidance, and lacked a current component/page-pattern registry. The repository already had a stronger runtime system than the document described: four persisted appearances, three independent accents, centralized semantic colors/type/geometry, three responsive modes, and a substantial shared component library.

The audit reconciled documentation to current implementation and approved merged work:

- PR #406 established Light, Navy, Dark, System and independent accents; System resolves only to Light/Dark.
- PR #327 established 32px visual buttons with 44px minimum targets and 120px text-button width.
- PR #407 established current desktop header/panel geometry and the 188px/72px rail.
- PRs #444, #445, and #446 consolidated desktop action cards, local-protection banners, and Analysis breakdowns.
- PR #455 refined Statement Review filtering/currency handling.
- Current semantic tokens replace the older palette values discussed early in issue #386.

No unresolved financial, persistence, privacy, or destructive-behavior conflict was found after applying the user's explicit instruction to verify values against `ButlerlySemanticColors`. PR #481 resolves the approved Compact Home bottom-padding, inter-tile-spacing, and comparison-wrapping mismatch without changing financial meaning or Medium/Wide composition. V2 introduces no new color, typeface, geometry, breakpoint, component, or runtime behavior beyond that approved correction.

Remaining design-system gaps are narrower: no universal dialog, pagination, search-field, or segmented-control abstraction; some raw feature-owned status/presentation colors; and incomplete rendered/native accessibility evidence. Issue #467 / PR #482 completes the source-confirmed DS-01 shared-toast adoption work without changing persistent recovery surfaces.

## Evidence and severity

- **P1:** functional, accessibility, or financial-comprehension problem.
- **P2:** design-system or interaction inconsistency.
- **P3:** minor visual/refactoring/documentation refinement.
- **Source-confirmed:** code/test evidence establishes the condition.
- **Rendered inspection required:** source review cannot establish visual quality; capture and inspect before proposing a correction.

No source-confirmed P1 defect was identified in this documentation audit. That is not a claim that all P1 states were manually verified.

## Cross-cutting backlog

| ID / priority | Affected page(s) | Applicable V2 rule | Evidence | Proposed correction | Verification required |
| --- | --- | --- | --- | --- | --- |
| DS-01 / P2 | Transactions, Analysis, Insights, Statement Review, Master Data, Rules, Settlements and other feature feedback | Use the shared toast for brief semantic feedback; critical failures need persistent context | **Implemented for #467:** 37 direct feature-level calls were classified and migrated; only the shared adapter calls `showSnackBar`. Active-route placement, owned Retry actions, retained cleanup results, and persistent-error priority are covered on PR #482 | Keep `docs/ui/transient-feedback-inventory.md` synchronized; retain durable validation/error/recovery/confirmation surfaces | Shared and feature widget tests, actual Navigator push/pop, production cleanup/retry paths, plus bounded rendered Light/Navy/Dark, locale, large-text, action and persistent-error evidence |
| DS-02 / P2 | Transaction, receipt, statement, budget, settlement editors | Inputs use one semantic/theme contract and locale-aware numeric/currency behavior | **Implemented in PR #486:** scoped native amount/currency wrappers; acceptance pending #485 | Specify a shared contract before extraction; do not change parsing or financial meaning during visual consolidation | Locale parsing/validation tests; keyboard, focus, screen-reader, and all-language checks |
| DS-03 / P2 | Statement Review and desktop Home/Insights | Reusable status and interaction meaning uses semantic roles, not page-owned raw colors | **Source-confirmed:** remaining page-local amber/insight color values exist | Classify as fixed financial/chart identity, semantic status, or documented exception; migrate only reusable semantic meanings | Palette contract tests plus rendered appearance/accent matrix and non-color status check |
| DS-04 / P2 | Add/Edit Transaction on macOS | Controls need verified native accessible names | **Source-confirmed external/native limitation:** issue #439 remains open | Resolve the native macOS VoiceOver bridge/semantics issue without weakening Flutter labels | Native VoiceOver verification on current head, plus widget semantics regression tests |
| DS-05 / P2 | All major pages | UI approval requires rendered evidence; source tests do not prove appearance | **Infrastructure implemented in #465, pending PR acceptance:** an isolated production-widget integration harness defines a bounded responsive/appearance/accent/locale/text-scale matrix and validates per-capture evidence | Accept only current-head clean-source runs; keep native platform acceptance and selective stable-component goldens separate | iPhone/Android/tablet/desktop captures as affected; appearance, locale, scale, focus evidence |
| DS-06 / P3 | Wide shell | One active navigation implementation and breakpoint contract | **Removal in PR #490:** fresh tracked-source search found only a stale explanatory comment outside the obsolete definition | Remove obsolete file and comment; preserve active shell | Final analyzer/build and responsive shell CI required |
| DS-07 / P3 | Analysis charts | Stable category identity and free series palettes are explicit | **Source-confirmed:** chart stable-length contract is 32 while literal palette contains 48 entries | Clarify API policy and tests; no palette value change | Token tests and representative >32-series/category behavior |
| DS-08 / P3 | Tables and long lists | Pagination/range controls follow one anatomy and semantics | **Source-confirmed gap:** no canonical pagination component | Inventory actual paging/bounded-list needs; approve a shared contract only if multiple consumers need it | Keyboard/semantics, boundary/loading, localization, narrow-window checks |

### Actionable evidence at reviewed commit `ff7326b3`

Source links below are pinned to the reviewed commit so a later refactor does not erase the evidence. Line references identify representative call sites; an absence claim also records the repository search boundary used.

#### DS-01 — Raw transient-feedback calls (P2 confirmed adoption gap)

**Implementation update for Issue #467 / PR #482:** the pinned evidence below describes
the pre-migration baseline. The current audit classified all 37 direct
feature-level display sites and migrated them to `ButlerlyToast`; the only
remaining `showSnackBar` call is the shared Flutter adapter. Warning and
temporary-error variants, optional action/duration support, multiline text,
localized live-region severity, active-route geometry, route-owned actions,
retained-messenger results, and priority-aware replacement are covered by
focused tests. Inline validation, persistent error/recovery pages/cards/sheets,
reconciliation and destructive confirmations were retained. See
`docs/ui/transient-feedback-inventory.md` for the complete classification and
retained-boundary record.

- **Affected paths and representative locations:** `features/tools/presentation/payment_settlements_page.dart` [lines 178–180](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/tools/presentation/payment_settlements_page.dart#L178-L180) and 579–581; `rules_page.dart` [lines 303–305](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/tools/presentation/rules_page.dart#L303-L305), 925–926, and 1032–1033; `features/analysis/presentation/analysis_page.dart` [lines 303–304](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/analysis/presentation/analysis_page.dart#L303-L304), 357–358, and 535–536; `features/insights/presentation/insights_page.dart` [lines 224–225](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/insights/presentation/insights_page.dart#L224-L225) and 263–264; `features/foundation/presentation/master_data_page.dart` [lines 98–100](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/foundation/presentation/master_data_page.dart#L98-L100) and 410–412; `contextual_pages.dart` 306–307; `statement_capture_page.dart` 1008–1009 and 1975–1976; `transactions_page.dart` 240–241, 1056–1057, 1589–1591, 1766–1809, and 2307–2357; `payment_sources_page.dart` 180–182 and 752–753; `review_page.dart` 285–386; and `features/financial_profile/presentation/financial_profile_page.dart` 153–218 and 1197–1198.
- **Baseline behavior:** these called `ScaffoldMessenger.showSnackBar` directly, bypassing the shared duration, semantic color, replacement/ownership, close, and details behavior implemented by [`ButlerlyToast`](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/design_system/components/butlerly_toast.dart#L30-L168).
- **Applicable rule:** DESIGN.md sections 5.4 and 8 require `ButlerlyToast` for brief semantic completion feedback and persistent contextual recovery for consequential failure.
- **Implemented correction:** PR #482 classifies every direct feature call, migrates the equivalent transient cases, preserves route-owned/persistent behavior and error details, and keeps Compact/Medium toasts clear of the measured floating primary navigation.
- **Verification:** widget-test message, action, duration/ownership, route pop, screen-reader announcement, and no duplicate queue; render Light/Navy/Dark, large text, and narrow layouts. Financial/persistence behavior must remain unchanged.

#### DS-02 — Numeric and currency fields (P2 implementation; acceptance pending)

- **Affected paths and representative locations:** transaction amount/currency fields in [`transactions_page.dart` 1186–1228](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/foundation/presentation/transactions_page.dart#L1186-L1228); receipt amount/currency/editor fields in [`receipt_capture_page.dart` 1526–1557](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/foundation/presentation/receipt_capture_page.dart#L1526-L1557); statement missing-context and correction fields in [`statement_capture_page.dart` 793–810](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/foundation/presentation/statement_capture_page.dart#L793-L810) and 1841–1862; budget currency/amount fields in [`budgets_page.dart` 250–293](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/budgets/presentation/budgets_page.dart#L250-L293); settlement amount/currency/balance fields in [`payment_settlements_page.dart` 1997–2085](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/tools/presentation/payment_settlements_page.dart#L1997-L2085). Payment-source editors own last-four identifiers and editable currency fields; these retain their distinct policies.
- **Current behavior:** fields share `AppTheme.inputDecorationTheme`, but each feature owns controllers, decimal keyboard choice, validation, parsing, normalization, and layout. PR #486 introduces `design_system/components/butlerly_financial_input.dart` for amount and editable currency fields in Transactions, Receipt Capture and Payment Settlements; the existing Transaction Editor pair is extracted with text-scale-aware geometry. Other feature policies remain unchanged. Issue #485 retains runtime characterization and exact-head rendered acceptance.
- **Applicable rule:** DESIGN.md sections 3.2 and 5.2 require semantic field geometry and localized financial meaning while treating the missing abstraction as a gap.
- **Proposed correction:** first specify a narrow shared presentation contract; only then evaluate extraction. Do not centralize or alter parsing, rounding, currency-code validation, sign, persistence, or financial calculations under a visual refactor.
- **Verification:** existing production-path validators plus EN/ZH/ES decimal/currency input, paste, invalid/empty/negative values, IME/keyboard, focus traversal, screen-reader label/error, large text, Compact/Wide form spacing, save/reload, and unchanged stored values.

#### DS-03 — Feature-owned status/presentation colors (P2 confirmed classification task)

- **Affected paths and locations:** two duplicate-warning icons use `Colors.amber.shade800` in [`review_page.dart` 1331–1345](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/foundation/presentation/review_page.dart#L1331-L1345) and [1608–1620](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/foundation/presentation/review_page.dart#L1608-L1620). Desktop Home action tints are selected by icon at [`desktop_home_page.dart` 1720–1735](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/desktop/presentation/desktop_home_page.dart#L1720-L1735), and insight-group tints are literal values at [2158–2168](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/desktop/presentation/desktop_home_page.dart#L2158-L2168).
- **Current behavior:** Review warning meaning bypasses `ButlerlySemanticColors.warning`; desktop Home literals may represent presentation-group identity rather than reusable status. Source alone cannot decide whether every desktop tint is a defect.
- **Applicable rule:** DESIGN.md sections 2.4, 5.3.1, and 7 separate status, category/series identity, accent, and presentation grouping, and prohibit color-only meaning.
- **Proposed correction:** migrate the confirmed reusable warning meaning to the semantic role. For desktop action/insight tints, obtain owner classification as stable presentation identity, chart/category identity, or semantic status before centralizing; document an approved exception if it is intentionally feature-owned.
- **Verification:** palette/token tests; rendered nine appearance/accent combinations where relevant; text/icon non-color cue; contrast and screen-reader state; no change to insight grouping or action behavior.

**Issue #468 implementation classification (PR #483, partial):**

| Source / role | Classification | Disposition |
| --- | --- | --- |
| Statement Review duplicate group warning icons (transaction and statement variants) | Semantic status | Use existing `context.colors.warning`; retain warning icon and localized group title. |
| Desktop Home review/copy, upload, payment and fallback action tints | Proposed presentation grouping, not operation-result status | Preserve literal values and icon mapping pending owner approval. |
| Desktop Home unusual, large purchase, category, subcategory, tag, merchant, payment source and other insight tints | Proposed presentation grouping, not financial status or chart series | Preserve existing mapping and values pending owner approval. |
| Desktop Home summary income, spending, net and transaction-count roles | Existing financial/presentation roles | Preserve existing `homeColors` tokens and meanings. |
| Desktop Home chart category and spending trend colors | Existing chart/category identity | Preserve `ButlerlyChartColors` and `ButlerlySpendingTrendColors`. |
| Desktop Home transparent surfaces and white foreground/overlay treatment | Presentation styling | Preserve; not status colors. |
| Shared brand, selected accents, focus, controls and selection | Brand / interactive | Preserve current palette resolution; do not substitute status colors. |
| Shared success, warning, error and info | Semantic status | Preserve approved appearance values independently of accents. |

This classification covers the source-confirmed DS-03 hotspots and existing
shared roles, not a claim of a complete repository-wide literal inventory.
Desktop Home classification is proposed, not approved; no centralization or
palette change is authorized until the owner approves it.

Regression coverage exercises the two production duplicate card paths across
all nine appearance/accent combinations and pins the existing status palette.
Rendered verification is still required: use synthetic duplicate transaction
and statement-row groups, inspect both warning icons and localized titles
across Light/Navy/Dark × Butler Red/Sky Blue/Green, and include a large-text
Compact case and a Wide case. Record actual clean-head evidence per
`docs/ui/visual-verification.md`; widget tests are not screenshot evidence.

#### DS-04 — Native macOS VoiceOver names (P2 confirmed external/native limitation)

- **Affected source:** Add/Edit fields expose localized Flutter `InputDecoration.labelText`, including amount/currency in [`transactions_page.dart` 1186–1221](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/foundation/presentation/transactions_page.dart#L1186-L1221), while [issue #439](https://github.com/Jack84283/Butlerly/issues/439) records that the underlying macOS `AXTextField` may omit `AXTitle`, `AXDescription`, and `AXPlaceholderValue` because of Flutter engine issue #197101.
- **Current behavior:** Flutter widget semantics and localized labels exist; actual native macOS VoiceOver naming remains unverified/unresolved. This is not evidence that labels are absent on iOS/Android, and adding more Dart `Semantics` wrappers without native evidence is not an accepted fix.
- **Applicable rule:** DESIGN.md section 9 prohibits native accessibility claims without device/Accessibility Inspector evidence.
- **Proposed correction:** follow issue #439: establish a real macOS baseline, test an official fixed Flutter version when available, or evaluate a minimal native workaround only if required and maintainable.
- **Verification:** real macOS VoiceOver plus Accessibility Inspector/native AX attributes for EN/ZH/ES, empty/populated fields, keyboard editing/focus, and regression tests on other platforms. This documentation PR performed no native verification.

#### DS-05 — Rendered evidence coverage (P2 infrastructure, not a visual defect)

- **Affected evidence paths:** [`docs/ui/evidence/README.md`](https://github.com/Jack84283/Butlerly/blob/ff7326b3/docs/ui/evidence/README.md#L1-L12) identifies only `apps/butlerly/test/app/goldens/home_dark_390x844.png` and `apps/butlerly/test/features/analysis/goldens/analysis_empty_390x844.png`; [`receipt_capture_page_test.dart` 1388](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/test/features/foundation/receipt_capture_page_test.dart#L1388) consumes the Analysis PNG as image input, not a golden assertion.
- **Current behavior:** issue #465 and its implementation PR add `integration_test/visual_verification_test.dart`, a versioned synthetic fixture, an explicit nine-resolution scenario registry, a screenshot driver, and `tool/capture_visuals.sh`; the infrastructure remains pending PR acceptance until its required CI and independent review gates complete. The harness mounts `ButlerlyApp` with production services/repositories and isolated temporary SQLite storage, verifies scenario-specific financial/rendered readiness and actual runtime configuration, and records platform/target, source/toolchain, seed, full commit SHA, and validated PNG evidence. The two checked-in PNGs remain historical anchors, not current approval evidence. No rendered defect is asserted and no broad golden suite is introduced.
- **Applicable rule:** UI_GUIDELINES.md and DESIGN.md section 10 require fresh affected-state evidence and prohibit treating source/widget tests as rendered or native verification.
- **Ongoing correction:** use the bounded harness for affected PR evidence and expand it only when shared impact requires another representative state. Native assistive-technology and device acceptance remain separate evidence; selective stable-component goldens remain Phase 5 work.
- **Verification:** capture only affected representative states on actual Flutter targets, recording platform/device, head SHA, appearance/accent, viewport, locale, text scale, focus, and data seed. Never use personal financial data.

#### DS-06 — Legacy Wide shell (removal in PR #490)

- **Affected paths:** active routing imports `DesktopPrimaryShell` in [`adaptive_shell.dart` 1–5](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/app/shell/adaptive_shell.dart#L1-L5) and mounts it at [lines 134–158](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/app/shell/adaptive_shell.dart#L134-L158); the active shell is [`features/desktop/presentation/desktop_primary_shell.dart`](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/desktop/presentation/desktop_primary_shell.dart#L9-L86). The separate [`app/shell/wide/wide_primary_shell.dart`](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/app/shell/wide/wide_primary_shell.dart#L1-L29) defined `WidePrimaryShell` at the historical audit baseline.
- **Fresh evidence:** CI run [#4905](https://github.com/Jack84283/Butlerly/actions/runs/48218122432) checked PR merge checkout `e2aaba5763ee9d119c4be1b50c1a1f9a8f8d3bab` (preflight head `7bf7acb6` based on `17ee9d19`). The fail-closed tracked-source search reported exactly one match outside the obsolete definition and temporary workflow: the explanatory comment at `desktop_primary_shell.dart:10`. The preflight exited 1 on that textual match; source inspection confirmed it was not a caller. Markdown references were reviewed separately. No executable caller was found in the searched tracked text.
- **Applicable rule:** DESIGN.md sections 4 and 5.4 define `DesktopPrimaryShell` as the active Wide contract and prohibit competing shells.
- **Correction in PR #490:** remove the unused file and stale explanatory comment, update the active registry, and restore the original CI workflow. No active routing, shell behavior, test, or design contract changes. Final current-head build and regression evidence remains required.
- **Verification:** analyzer/build, route search, responsive shell tests, Compact/Medium/Wide plus promoted tablet-landscape navigation smoke, rail expand/collapse, localization, keyboard/focus.

#### DS-07 — Chart palette length discrepancy (P3 confirmed contract ambiguity)

- **Affected source:** [`ButlerlyChartColors` declares a stable length of 32 at line 86 while listing 48 colors at lines 88–137](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/design_system/tokens/butlerly_tokens.dart#L84-L137). Stable category hashing/collision resolution uses the first 32, while `distinctSeriesColors` iterates the full literal palette at [lines 143–166](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/design_system/tokens/butlerly_tokens.dart#L143-L166).
- **Current behavior:** stable category identity and free-series fallback have different effective palette lengths, but their intended public contract is undocumented. No palette value or rendered defect is asserted.
- **Applicable rule:** DESIGN.md sections 2.4 and 7 require stable category/series identity, textual alternatives, and owner approval for palette/meaning changes.
- **Proposed correction:** document and test whether 32 is intentionally the stable hashing set while all 48 are available to free series. Change neither values nor algorithm without owner approval and compatibility review.
- **Verification:** token tests for deterministic IDs/order, collision behavior through and beyond 32 categories, distinct requested/fallback series through 48+, legends/text alternatives, appearance contrast.

#### DS-08 — Pagination availability (P3 confirmed abstraction gap)

- **Affected paths/representative consumers:** Transactions filters the full loaded collection and passes it to `TransactionRecordList` in [`transactions_page.dart` 447–451 and 538–574](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/foundation/presentation/transactions_page.dart#L447-L574). Payment Settlements uses a custom indexed virtualized sliver in [`payment_settlements_page.dart` 1345–1418](https://github.com/Jack84283/Butlerly/blob/ff7326b3/apps/butlerly/lib/features/tools/presentation/payment_settlements_page.dart#L1345-L1418). `butlerly_desktop_transaction_table.dart` renders table rows but no range/page controller.
- **Current behavior:** repository search across `lib/design_system/components` and production features found no `PaginatedDataTable`, paginator, page-size/range control, or shared previous/next component. Virtualization and full-collection scrolling solve different problems and are not pagination defects by themselves.
- **Applicable rule:** DESIGN.md section 5.3 records pagination as a gap; it does not approve a new component.
- **Proposed correction:** collect real bounded/paged data requirements first. Approve a shared contract only if multiple consumers need page/range navigation; otherwise preserve virtualization or continuous scrolling.
- **Verification:** first/last/empty/loading/error boundaries, repeat retry, focus/keyboard, screen-reader page/range announcements, EN/ZH/ES labels, narrow split-pane behavior, and unchanged query/persistence semantics.

## Page-by-page verification backlog

Each row covers a requested surface. “No source defect” means the code audit did not establish a violation; it does not replace rendered inspection.

| Priority | Page | Applicable rule | Implementation evidence | Proposed correction | Verification requirements |
| --- | --- | --- | --- | --- | --- |
| P2 | Home | Financial dashboard; exact Compact summary geometry; fixed financial roles; unavailable ≠ zero | **Resolved by PR #481:** Compact uses centralized 8px top and 4px horizontal/bottom tile padding, 4px tile/icon-label gaps, zero label/value/comparison gaps, 18px/24px label/value boxes, and naturally wrapping comparison text at 1.1 line height. Medium/Wide retain their prior composition | Before/after production-widget captures verify the approved Compact correction without an unrelated redesign; focused tests preserve financial data/formatting and zero/unavailable meaning | Compact 320/390; Light/Navy/Dark; Butler Red/Sky Blue/Green; EN/ZH/ES; 1.3× text; Medium/promoted/Wide regression; focused widget regression |
| P2 | Transactions | Transaction workspace; table/card equivalence; input/toast contracts | **Source-confirmed:** shared rows/tables/controls coexist with feature feedback/forms covered by DS-01/02 | Audit form and feedback adoption without changing transaction behavior | Populated/empty/filter/error; keyboard table path; field validation; localized amount/date and large text |
| P2 | Add | Creation-task pattern; shared action cards/protection banner | **Rendered inspection required:** PRs #444/#445 consolidated source components | Confirm action priority, wrapping, target size, and parity rather than redesigning cards | Compact/Wide, EN/ZH/ES, large text, keyboard/focus, offline/local-only message |
| P2 | Tools | Operational-task pattern; shared action cards and explicit status | **Rendered inspection required:** shared desktop action card is present | Verify grouping, destination descriptions, icons, status and Add/Tools parity | Compact/Wide, localization, large text, keyboard/focus, unavailable tools |
| P2 | More | Preferences pattern; semantic appearance/accent selections; local-data messaging | **Rendered inspection required:** current settings and shared protection banner sources exist | Verify all appearance/accent combinations, selection indicators, grouping, and destructive/data actions | 9 appearance/accent resolutions plus System Light/Dark; locales; large text; focus/screen reader |
| P2 | Analysis | Financial visualization; textual alternatives; derived/actual distinction | **Source-confirmed:** shared breakdown card exists; DS-03/07 cover remaining token-policy questions | Verify chart labels/tooltips/text alternatives and breakdown drill-through; correct confirmed gaps only | Valid zero, unavailable normalization, no history, loading/error, evidence drill-through, all modes/locales |
| P2 | Insights | Derived information is explicit and lifecycle is durable | **Rendered inspection required;** source uses derived finding composition and lifecycle actions | Confirm derived labels, evidence association, acknowledge/dismiss visibility and non-color status | Empty/loading/error, acknowledged/dismissed, recalculation, keyboard/semantics, all modes |
| P2 | Statement Review | Exception-first review; evidence and decisions visible; reconciliation not color-only | **Source-confirmed:** page-local status colors fall under DS-03; PR #455 updated filters/currency | Map residual raw colors to semantic meaning if reusable; otherwise document exception. Preserve review behavior | Counts/filters, missing context, duplicate, payment settlement, currencies, long OCR, all modes/locales |
| P2 | Receipt Capture | Capture workflow; permission/loading/recovery; fields follow input contract | **Rendered inspection required:** production page and OCR/error paths exist | Verify clear capture/source evidence, permission recovery, editable results and no false success | Camera/file paths, permission denied, OCR loading/failure/partial, large text, screen reader, locales |
| P2 | Payment Settlements | List/detail workspace; match/funding source visible before save | **Rendered inspection required:** shared table/panel and feature composition exist | Verify responsive list/table equivalence, long data, selection and fixed footer; correct confirmed divergence | Empty/large dataset/matched/unmatched/error, Compact/Wide, keyboard, currency/date localization |
| P2 | Master Data | Record management; Add/editor/destructive confirmation consistency | **Source-confirmed:** DS-01/02 may affect feature feedback/forms; no page-specific defect asserted | Audit fields, selection sheets, duplicate validation and destructive wording against shared patterns | Merchant/category/payment source variants, empty/duplicate/error, all modes/locales, focus restoration |
| P2 | Rules | Operational table/editor; declarative status and unsupported semantics visible | **Rendered inspection required:** feature table/form code exists | Verify table density, enabled status, validation/error hierarchy, and responsive alternative | Empty/populated/invalid/disabled, Compact/Wide, keyboard, large text, localization |
| P2 | Budget | Record management plus financial amounts; actual/estimated distinction | **Rendered inspection required:** production Budget page uses current tokens/features | Verify currency input, scope icon/labels, progress meaning, overflow and missing-data language | Create/edit/delete, no activity/over budget/unavailable normalization, all modes/locales |
| P2 | Financial Calendar | Financial visualization; selected-day metric uses canonical expense and unavailable state | **Rendered inspection required:** calendar composition exists in contextual pages | Confirm day selection, month navigation, amount direction/currency, drill-through and unavailable/zero distinction | Month boundaries, no activity/mixed currencies, keyboard, large text, Compact/Wide/locales |
| P1 | Backup and Restore | Warnings state scope, overwrite/merge and recoverability; destructive behavior explicit | **Rendered inspection required:** recovery pages and import/export behavior are high-risk, but no source design defect established | Conduct a focused acceptance audit before any visual correction; preserve behavior and data semantics | Valid/corrupt/incompatible backup, conflict/recovery, cancellation, offline, keyboard/screen reader, all locales |
| P2 | Help and Legal | Editorial reading; 760px width; readable/localized/selectable content; version from manifest | **Rendered inspection required:** Help and Legal pages exist; no source defect asserted | Verify heading hierarchy, links, wrapping, version visibility, licenses and long localized prose | Compact/Wide, Light/Navy/Dark, EN/ZH/ES, large text, keyboard/link focus, screen reader |

Backup/Restore is prioritized P1 for verification because errors could impair comprehension of destructive or recovery consequences; the row does not assert a defect or authorize behavior changes.

## Confirmed resolutions since the prior audit

The following old findings must not be reopened without new evidence:

- Light/Navy/Dark foundation colors and System behavior are current in `ButlerlySemanticColors` and PR #406.
- Button visual height versus interactive target is resolved by PR #327 and documented in V2.
- Current wide rail is 188px expanded/72px collapsed; PR #407 and active tokens are the contract.
- Compact/Medium/Wide thresholds are `<801`, `801–1023`, and `>=1024`.
- Add/Tools desktop action-card duplication was consolidated by PR #444.
- Local-only protection banners were consolidated by PR #445.
- Analysis category/subcategory/merchant breakdown duplication was consolidated by PR #446.

## Prioritized migration and regression roadmap

This roadmap replaces the removed `docs/ui/design-system-plan.md` without restoring its obsolete requirements. Every phase requires a separately approved issue and independently reviewable PR; no phase is authorized by this document alone.

### Recommended first implementation PR

PR #481 implements the first approved V2 code correction: **Compact Home summary contract alignment**. It remains limited to one production composition, centralized responsive geometry, focused Home/widget tests, and synthetic visual evidence, with no financial, persistence, navigation, or dependency change. The exact approved padding/gaps/wrapping now pass at Compact widths; Medium/Wide remain unchanged; long EN/ZH/ES comparison text stays readable; and valid-zero/unavailable meaning is preserved.

### Phases and independently reviewable boundaries

| Phase | Focus and separate PR boundaries | Dependencies | Expected outcome / acceptance |
| --- | --- | --- | --- |
| 0 — Design specification approval | Approve DESIGN.md V2, component inventory, evidence backlog, and sidecar; no runtime change | None | Owner and independent review accept current authority, retained requirements, gaps, and evidence limits |
| 1 — Baseline visual verification | PR/issue A: deterministic synthetic data and capture checklist; B only if approved: internal debug-only component/screen preview route using existing dependencies | Phase 0 | Reproducible current-head captures for representative shared components and Home/Transactions/Analysis/Review across affected modes/states; no claim of defect without evidence |
| 2 — High-reuse component consistency | Separate PRs: Compact Home alignment; transient feedback classification/adoption; semantic Review warning; numeric/currency field contract before any extraction; selector/status/button gaps only when evidence supports them | Phase 1 evidence for visual changes; field extraction depends on an approved contract | High-reuse inconsistencies are corrected without behavior drift; every PR has focused widget/semantic/rendered evidence and remains reversible |
| 3 — Financial and operational workspaces | Separate feature PRs for Transactions/table, Statement Review, Payment Settlements, Analysis/Insights, chart-palette contract, and pagination need assessment | Relevant Phase 2 primitives; financial changes require product/domain evidence first | Workspace parity improves without changing canonical selection, calculations, duplicate/reconciliation behavior, evidence, or persistence |
| 4 — Secondary screens and cleanup | Independently scoped PRs for Add/Tools/More, Receipt Capture, Master Data/Rules/Budget/Calendar, Backup/Restore/Help/Legal, legacy Wide shell removal addressed in PR #490 | Phase 2 shared primitives; Phase 1 evidence | Confirmed inconsistencies resolved; unused implementation removed only with search/build proof; render-only tasks remain verification until confirmed |
| 5 — Regression prevention | PR A: stable shared-component golden harness; B: representative responsive/semantic widget matrix; C: CI policy after runtime/cost review | Stable Phase 2–4 components and deterministic fonts/data/platform | Sustainable, reviewable coverage catches geometry, wrapping, semantics, and state regressions without making every page a brittle golden |

### Risk controls and regression strategy

- **Financial/persistence:** UI consolidation must not alter amount parsing, currency normalization, signs, canonical transaction selection, duplicate decisions, reconciliation, transaction/evidence preservation, SQLite, backup/restore, or Analysis/Insights invalidation. Reuse production-path tests for every affected workflow; add regression coverage before moving financial logic.
- **Widget/interaction:** test variant/state contracts—default, selected, hover where supported, pressed, focus, disabled, loading, empty, error, unavailable, and destructive confirmation. Verify target sizes, focus return, keyboard activation, route/back behavior, retry, and duplicate-submission prevention.
- **Responsive:** test the exact `<801`, `801–1023`, `>=1024` boundaries plus tablet-landscape promotion conditions; include short/narrow windows, independent list/detail scrolling, fixed panel actions, and text scale. Do not add breakpoints.
- **Accessibility/localization:** run EN/ZH/ES with long labels, localized currency/date/number formats, keyboard traversal, semantics, non-color statuses, and reduced motion. Native VoiceOver claims require the device/AX process in #439.
- **Rendered verification:** compare fresh affected-state captures in Light/Navy/Dark and applicable accents at representative Compact/Medium/Wide sizes. Record platform, head, seed, locale, scale, and state; do not retain personal data or call source inspection a render review.
- **Goldens:** add goldens only for stable, high-reuse components and a small set of representative compositions. Keep semantic/interaction assertions beside pixels; mask or control dates, fonts, animations, and platform variance. Review intentional updates explicitly. Avoid broad full-page goldens whose churn obscures meaningful changes.

### Component preview options

| Approach | Advantages | Limitations / maintenance cost | Recommendation |
| --- | --- | --- | --- |
| Internal Flutter debug-only preview route | Uses real production widgets/theme/localizations and current dependencies; easy state/viewport matrix; can seed synthetic data | Must be excluded from release navigation, maintained with constructors, and tested so it cannot leak into production | **Preferred first evaluation** after Phase 0: a small, debug-only registry for stable shared primitives and representative states, approved in its own tooling/UI PR |
| Widgetbook or equivalent dependency | Purpose-built catalog, knobs, device/theme scenarios, discoverability | New dependency/build surface, version maintenance, duplicate configuration, and potential divergence from production navigation/provider setup | Do not add now. Re-evaluate only if the internal route cannot support the required matrix and owner approves the dependency cost |
| Existing widget-test fixtures | Already exercise real widgets, semantics, interactions, and exact geometry; low new infrastructure | Less browsable; setup can be verbose; does not itself provide human visual comparison | Continue as the primary behavioral/semantic regression layer and refactor reusable fixture builders where it reduces duplication |
| Golden tests for stable components | Precise visual regression for tokens, wrapping, state, and responsive composition | Platform/font/rendering sensitivity, intentional-update review burden, storage and CI cost | Add selectively in Phase 5 after components stabilize; pair with semantics/widget assertions and avoid blanket page snapshots |

The recommended stack is: production widget-test fixtures for behavior and semantics, a bounded internal debug preview for human inspection, fresh target screenshots for PR evidence, and selective goldens for stable high-reuse components. Widgetbook is not justified at the current scale without a later evidence-backed proposal.

## Follow-up issue template

Any backlog item promoted to implementation should include:

1. affected page(s) and current-head source/rendered evidence;
2. exact `DESIGN.md` rule and component source;
3. whether the finding is functional, financial, accessibility, or visual;
4. proposed correction without new design semantics;
5. state/form-factor/appearance/accent/locale/accessibility verification matrix;
6. explicit confirmation that financial calculations, persistence, backup/restore meaning, and user data remain unchanged.

No application change should be inferred from this backlog. Owner approval and a focused implementation issue are required.

## Task 7 / #471 — Home audit preparation (2026-12-08 Pacific)

Baseline: `f02b2c992161cdd55a43396d63adc1976411e6c7` (merged #488; app 1.0.488). This is the first increment in the approved page sequence, not a completed rendered audit. No screenshots inspected; no UI defect or redesign is asserted. All paths below are relative to apps/butlerly/lib unless specified.

| ID | Source evidence at baseline | Exact design rule | Disposition / required inspection |
| --- | --- | --- | --- |
| HOME-01 | features/foundation/presentation/home_page.dart:947–1119 | DESIGN.md §6.1: outside heading, 2×2 Compact summary, 12px page gutter; Medium/Wide retain enclosing card | Source corroborates summary structure and conditional outer surface. Inspect title/subtitle alignment, four tiles, wrapping, exact geometry and contrast at 320 and 390 logical widths. No change proposed without rendered evidence. |
| HOME-02 | features/foundation/presentation/home_page.dart:968–971,1039–1066,1089–1098; features/desktop/presentation/desktop_home_page.dart:528–552 | §5.3.1: period/currency explicit; valid zero distinct from unavailable/loading/error | Source has separate conditional availability branches; inspect actual populated, zero, unavailable and recovery states against service results. Verify comparison denominators and periods, do not infer from color. |
| HOME-03 | features/desktop/presentation/desktop_home_page.dart:503–509,1603–1714 | §3.2 and §6.1: 12px gutters/card gaps; §9: translated text and large text must remain readable, prefer growth/wrapping | Inspection lead only: Wide outer padding uses separate bottom spacing; metric title/value/comparison use FittedBox.scaleDown, comparison has fixed 16px height. Assess effective rendered geometry and readability at 1024, 1280, 1440 and promoted tablet, particularly Spanish 1.3×. No confirmed violation from source alone. |
| HOME-04 | features/desktop/presentation/desktop_home_page.dart:633–635,716–721,776–781,932–937,1095–1100; features/foundation/presentation/home_page.dart:2740–2748 | §8: scope-local loading, persistent recovery; §9: accessible meaning | SC-01: verify five Wide loading sites and loaded/error transitions. Compact fixed-height loading remains distinct. CI #4899 passed Home loading regression, not rendered acceptance. |
| HOME-05 | features/desktop/presentation/desktop_home_page.dart:315–469,1716–1806; features/foundation/presentation/home_page.dart:792–925 | §2.4 financial/semantic roles independent of accent; §9 targets/focus/non-color meaning | Inspect toolbar actions, period navigation, selected accents, presentation identities deferred from #468. Record hit target and visual geometry separately; native accessibility belongs to #473/#439. No new palette or interaction decision authorized. |

### Optional automated capture coverage and infrastructure gaps

Existing registry in `apps/butlerly/integration_test/support/visual_verification_scenarios.dart` supports these clean populated Compact Home scenarios:

| Scenario ID | Viewport | Appearance/accent | Locale / scale |
| --- | --- | --- | --- |
| compact-320-light-red-home-en | 320×700 | Light/Butler Red | EN / 1.0 |
| compact-390-dark-blue-home-zh-large | 390×844 | Dark/Sky Blue | ZH / 1.3 |
| compact-390-navy-green-home-es | 390×844 | Navy/Green | ES / 1.0 |

If automated capture is useful for a targeted regression, run the following from a clean checkout of the exact reviewed commit on a Flutter-enabled macOS machine:

```sh
./tool/capture_visuals.sh macos \
  compact-320-light-red-home-en,compact-390-dark-blue-home-zh-large,compact-390-navy-green-home-es
```

For automated captures only, require a complete schema-2 manifest, clean-authoritative exact SHA, verified financial/rendered state, PNGs and sidecars; attach evidence to #471, not the repository. Manual simulator/device verification does not require this manifest or an automated capture. Inspect the actual images before classifying findings. The Medium Home feedback scenario is not a clean populated Home reference because it includes a notification.

**Capture infrastructure gaps:** The existing Home readiness path in `apps/butlerly/integration_test/support/visual_verification_app_state.dart:72–97,233–299,751–802` verifies HomePage and its metric keys and a fixed January 2026 service period; Wide Home uses distinct desktop keys and reads DateTime.now() (features/desktop/presentation/desktop_home_page.dart:124–133). Simply adding a Wide Home scenario would not provide authoritative verification. No test-harness expansion is required to complete #471 through owner manual verification. If automated Wide Home capture is later needed for targeted regression evidence, that optional increment would need deterministic Wide Home date selection, independent verification of actual localized rendered desktop values/period against the synthetic service state, clean Medium/Wide scenarios and separate loading/error readiness without weakening populated readiness. Preserve production clock defaults and local-first financial behavior. No new external dependencies.

Latest merged #488 CI run #4899 has no workflow artifacts. The current review environment is Linux without Flutter/Dart or macOS target; no rendered evidence or Impeccable workflow was available. No screenshots, runtime test or visual pass is claimed here.

### Sequenced next evidence

1. Owner performs visual inspection on simulator or physical device, including the three existing Compact Home scenarios or equivalent manually verified states. Record device, build/commit, viewport, locale, appearance, text scale, observed state and actual evidence for reported defects. Record each confirmed violation, usability problem, proposal or no-change result with severity, source and exact design rule.
2. Owner covers Medium/Wide Home, loading/zero/unavailable/error states and promoted tablet manually. The existing DS-05 harness remains available for targeted regressions; expanding screenshot automation is not a prerequisite for this manual audit. If a future automated Wide capture is needed, address the deterministic readiness gaps above without weakening verification.
3. Continue Transactions/Detail (SC-01 and #486 inputs), Analysis (reproduce the earlier #465 overflow lead at 1.3×), Statement Review (#468 warnings), Payment Settlements (SC-03), then Insights and the remaining #471 page sequence. Carry SC-02/SC-04 and owner-decision dependencies to #472/#473. Do not implement unapproved redesigns.

#471 remains open for owner manual verification; no page is signed off until actual rendered evidence is inspected. Source investigation and preparation may proceed independently; no approval-dependent redesign is authorized.

### Owner manual verification and remaining source investigation

Owner elected simulator/physical-device verification on 2026-12-08. Record findings and observed configuration on #471; screenshots are required for confirmed visual defects where applicable, and manual interaction evidence for behavior. No screenshot automation expansion is required solely to complete this audit. No native accessibility sign-off is implied.

Remaining source inspection leads (not rendered findings), at the same merged #488 baseline:

| Area | Source location | Rule and verification focus |
| --- | --- | --- |
| Transactions and detail | features/foundation/presentation/transactions_page.dart:432–535; design_system/components/butlerly_desktop_transaction_table.dart:82–149 | §5.3.1, §6.1, §9: filter summary, empty vs no-match states, group selection and heading ellipsis; inspect narrow split pane, long localized month labels and complete financial context. |
| Analysis | features/analysis/presentation/analysis_page.dart:558–569; prior #465 report in #471 | §6.1, §7, §9: chart legend and breakdown large-text overflow lead; reproduce on device, no unverified defect claim. |
| Statement Review | features/foundation/presentation/review_page.dart:953; existing SC-01/SC-02 and #468 handoff | §6.1, §8, §9: verify preserved evidence, duplicate warning and decision/recovery states. |
| Payment Settlements | features/tools/presentation/payment_settlements_page.dart:226,861,1884; shared-component audit SC-03 | §5.3.1, §8–9: inspect status meaning, focus restoration, funding source and optional balance without changing semantics. |
| Receipt Capture | features/foundation/presentation/receipt_capture_page.dart:1526–1966 | §5.2.1, §8–9: verify OCR/paste, amount/currency, save-in-flight and scroll/keyboard; no grammar change. |
| Budget | features/budgets/presentation/budgets_page.dart:455–486 | §5.3.1 and §8: inspect loaded/empty/error, amount and period meaning. |
| Search/Rules/Import | features/foundation/presentation/search_page.dart:236–260,620–657; features/tools/presentation/rules_page.dart:609–635; features/foundation/presentation/contextual_pages.dart:728–743 | §5.3, §8–9: preserve full evidence totals and row actions; distinguish internal batch, preview cap and actual pagination. |

Remaining source coverage and all device findings still need recording; no audit completion claim. The later roadmap decision gates remain in force.

## PR #490 — consolidated UI engineering follow-ups

Owner requested consolidated compatible UI work in PR #490 on 2026-12-08. This does not approve new chart values, financial meanings, visual redesign, a paginator, or new tooling. The application version remains 1.0.490. Source inspection and test additions below do not establish runtime or rendered acceptance. Owner manual device verification under #471 remains open.

### DS-07 / #475 — observed chart compatibility contract (decision pending)

At the merged #489 baseline, `apps/butlerly/lib/design_system/tokens/butlerly_tokens.dart:84–201` implements the following existing behavior. The recommended decision is to retain it unchanged:

- Single category hashing uses the first 32 literal entries, the existing 31-multiplier UTF-16 code-unit hash masked to 31 bits, and modulo 32. Group assignment sorts unique IDs, probes linearly within those 32 slots until exhausted, and then reuses each subsequent ID's base color. Group assignments are deterministic for the same set, not guaranteed invariant when membership changes.
- Free-series allocation prefers a sufficiently separated explicit requested color, then a separated unused entry among all 48 literals, then any unused literal, then cycles by resolved index modulo 48. For all-null requests, all 48 literals are used once before cycling. Explicit colors may be outside the palette; this is not a universal 48-series limit.
- No color value, ordering, hash, collision behavior, or chart painter changed. Tests now cover 31/32/33/48/49/64 category and series boundaries, reversed/duplicate IDs, the post-exhaustion fallback, and explicit requested color handling. Existing visualization tests cover fixed legacy IDs, duplicate/near-duplicate colors, textual chart alternatives and 40 distinct slices. Production donut legend and painter use the same resolved colors (visualization primitives:287–365); actual appearance checks remain manual. Owner approval of the documented compatibility policy is still required before changing the authoritative DESIGN.md contract or closing #475.

### DS-08 / #476 — bounded collection consumer inventory

Source references below are relative to `apps/butlerly/lib` at merged #489. No actual performance measurement or user page-navigation requirement is claimed.

| Consumer | Source | Existing collection strategy / constraint |
| --- | --- | --- |
| Transactions / Search | features/foundation/presentation/transactions_page.dart:447–454; search_page.dart:236–260,620–657; transaction_record_list.dart:64–143 | Filter loaded values; eager row construction and grouped collapsible months. Search batches evidence queries internally and recombines/sorts all results. Preserve authoritative evidence IDs, full totals, selection, month grouping and navigation. Largest likely virtualization candidate; measure first. |
| Statement list / review | features/foundation/presentation/statement_capture_page.dart:1453,1502–1546,3161–3291 | Mobile statement list uses ListView.builder; desktop table and review list construct rows. Preserve classification counts, exception-first confirmation, row identities and evidence. Internal batch is not a page control. |
| Payment Settlements | features/tools/presentation/payment_settlements_page.dart:286,739 | Settlement rows and related transactions are feature-owned collections; preserve selected detail, funding source and reconciliation state. |
| Master Data / Rules | features/foundation/presentation/master_data_page.dart:418–495,599; features/tools/presentation/rules_page.dart:609–635 | Eager feature-owned rows and table body; keep edit/status controls and search/filter meaning. |
| Import preview | features/foundation/presentation/contextual_pages.dart:728–743 | First eight preview rows; preview cap is not page navigation and must not truncate confirmation scope. |
| Shared desktop tables / page | design_system/components/butlerly_desktop_table_body.dart:6–25; butlerly_components.dart:184 | Table body constructs row widgets; outer page uses SliverList.list. Scrolling is not equivalent to lazy row construction or paging. |

Recommendation: do not introduce a shared paginator now. No demonstrated multiple consumers requiring numbered/range navigation. Measure synthetic 100/1,000/10,000-row transaction/search scenarios on actual target hardware (load, first meaningful frame, scroll frame timing and memory, selection/scroll restoration); compare eager construction with targeted lazy rendering before changing query behavior. Preserve totals, complete evidence, keyboard access, selection, and locale; any new page-navigation contract needs explicit owner approval. Measurements and remaining consumer review are not complete.

### DS-04 / #473 and regression prevention / #477

- Shared loading state already declares live-region and caller-supplied label (`design_system/components/butlerly_components.dart:2068–2096`). Added widget configuration/visible-text regression for EN/ZH/ES sample messages in Light/Navy/Dark; this tests Flutter widget semantics configuration, not native announcement or production translation completeness.
- Existing shared motion policy (`design_system/tokens/butlerly_tokens.dart:296–305`) returns zero duration for disabled animations. Added regression for all three durations and preference restoration; does not verify every animation or interaction.
- Added effective viewport promotion boundary tests (801 logical width, 500 short-side, orientation and 1024 wide breakpoint), using production `effectiveButlerlyLayoutMode` rather than duplicating policy. Existing responsive shell tests cover mounted destinations and rail behavior.
- Existing tests cover contrast across all nine appearance/accent combinations, transaction and financial-input geometry, status/feedback semantics and chart alternatives. No new golden PNG is invented or generated without Flutter rendering. Selective pixel baselines and native #439 evidence remain open.
- Source inspection candidates: 32px Header Add shrinkWrap and 24px desktop-only table controls (`butlerly_components.dart:416–494`), donut legend amount wrapping and interactive semantics (`butlerly_visualization_primitives.dart:303–372`). Header Add and desktop table target exceptions remain unchanged. Chart legend and Analysis breakdown production fixes are described below; actual keyboard, target and native reading verification remains owner work.

CI monitoring intentionally deferred at owner's request; tests newly added but not executed in this environment. No issue closure, independent approval, visual/native sign-off or performance improvement claimed.

### PR #490 production fixes and review corrections

- `butlerly_visualization_primitives.dart`: interactive donut legend entries now expose one explicit semantic container with category, formatted amount, button role and tap callback. InkWell retains pointer and keyboard interaction while its duplicate gesture semantics and descendant text semantics are suppressed. Non-interactive charts retain the existing consolidated text summary.
- `ButlerlyResponsiveLabelAmount` measures both text strings with the inherited font, locale, direction and text scale against actual row constraints. It retains the existing inline label/amount presentation when it fits and places the full formatted amount on a separate right-aligned line otherwise. Both donut legends and Analysis dimension breakdown rows reuse this layout; their leading marker/icon and existing tap eligibility remain unchanged. No fixed half-width amount constraint, new palette, calculation or evidence selection rule.
- Applied the three exact formatter corrections reported by CI #4915 to the chart legend call and two test files. Newly edited Dart code still requires formatting/static analysis and regression execution; no current-head CI or native accessibility result is claimed.

Owner elected to perform validation; no CI retry or rendered verification was performed for this correction. Keep #471/#473/#439 open for actual manual/native evidence and #475/#476/#477 open for their remaining acceptance criteria.
