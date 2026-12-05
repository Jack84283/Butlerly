# Butlerly design specification gap analysis and UI audit backlog

Status: documentation-only evidence for [Issue #386](https://github.com/Jack84283/Butlerly/issues/386)

Audited baseline: `main` at `666c0176` on 2026-12-05.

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

No unresolved material conflict was found after applying the user's explicit instruction to verify values against `ButlerlySemanticColors`. V2 does not introduce a new color, typeface, geometry, breakpoint, component, or behavior.

Remaining design-system gaps are narrower: no universal dialog, pagination, specialized numeric/currency field, search-field, or segmented-control abstraction; incomplete adoption of `ButlerlyToast`; some raw feature-owned status/presentation colors; a legacy inactive wide shell; and incomplete rendered/native accessibility evidence.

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
| DS-01 / P2 | Transactions, Analysis, Insights, Statement Review, Master Data, Rules, Settlements and other feature feedback | Use the shared toast for brief semantic feedback; critical failures need persistent context | **Source-confirmed:** raw `SnackBar`/`ScaffoldMessenger` use remains alongside `butlerly_toast.dart` | Audit each occurrence; migrate only equivalent transient feedback, retaining persistent/recovery UI where required | Widget tests for action/message/semantics; rendered Light/Navy/Dark and large-text checks |
| DS-02 / P2 | Transaction, receipt, statement, budget, settlement editors | Inputs use one semantic/theme contract and locale-aware numeric/currency behavior | **Source-confirmed:** themed feature forms exist but no canonical specialized numeric/currency wrapper | Specify a shared contract before extraction; do not change parsing or financial meaning during visual consolidation | Locale parsing/validation tests; keyboard, focus, screen-reader, and all-language checks |
| DS-03 / P2 | Statement Review and desktop Home/Insights | Reusable status and interaction meaning uses semantic roles, not page-owned raw colors | **Source-confirmed:** remaining page-local amber/insight color values exist | Classify as fixed financial/chart identity, semantic status, or documented exception; migrate only reusable semantic meanings | Palette contract tests plus rendered appearance/accent matrix and non-color status check |
| DS-04 / P2 | Add/Edit Transaction on macOS | Controls need verified native accessible names | **Source-confirmed external/native limitation:** issue #439 remains open | Resolve the native macOS VoiceOver bridge/semantics issue without weakening Flutter labels | Native VoiceOver verification on current head, plus widget semantics regression tests |
| DS-05 / P2 | All major pages | UI approval requires rendered evidence; source tests do not prove appearance | **Source-confirmed process gap:** checked-in anchors are narrow and no comprehensive current appearance/form-factor matrix exists | Establish a reproducible seeded capture checklist for affected PRs; do not mass-create brittle goldens without purpose | iPhone/Android/tablet/desktop captures as affected; appearance, locale, scale, focus evidence |
| DS-06 / P3 | Wide shell | One active navigation implementation and breakpoint contract | **Source-confirmed:** active `DesktopPrimaryShell` coexists with legacy `WidePrimaryShell` | Confirm no callers, then remove/archive legacy implementation in a separate code PR | Route/search evidence, shell tests, Compact/Medium/Wide navigation smoke |
| DS-07 / P3 | Analysis charts | Stable category identity and free series palettes are explicit | **Source-confirmed:** chart stable-length contract is 32 while literal palette contains 48 entries | Clarify API policy and tests; no palette value change | Token tests and representative >32-series/category behavior |
| DS-08 / P3 | Tables and long lists | Pagination/range controls follow one anatomy and semantics | **Source-confirmed gap:** no canonical pagination component | Inventory actual paging/bounded-list needs; approve a shared contract only if multiple consumers need it | Keyboard/semantics, boundary/loading, localization, narrow-window checks |

## Page-by-page verification backlog

Each row covers a requested surface. “No source defect” means the code audit did not establish a violation; it does not replace rendered inspection.

| Priority | Page | Applicable rule | Implementation evidence | Proposed correction | Verification requirements |
| --- | --- | --- | --- | --- | --- |
| P2 | Home | Financial dashboard; fixed financial roles; unavailable ≠ zero | **Rendered inspection required.** Device and desktop compositions use centralized tokens; separate production layouts remain | Compare hierarchy, month context, amount formatting, zero/unavailable and metric parity; correct only confirmed divergence | Compact/Medium/Wide; three appearances and accents where relevant; EN/ZH/ES; large text; empty/loading/error/unavailable |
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

## Follow-up issue template

Any backlog item promoted to implementation should include:

1. affected page(s) and current-head source/rendered evidence;
2. exact `DESIGN.md` rule and component source;
3. whether the finding is functional, financial, accessibility, or visual;
4. proposed correction without new design semantics;
5. state/form-factor/appearance/accent/locale/accessibility verification matrix;
6. explicit confirmation that financial calculations, persistence, backup/restore meaning, and user data remain unchanged.

No application change should be inferred from this backlog. Owner approval and a focused implementation issue are required.
