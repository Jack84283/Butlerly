# Butlerly component-to-source traceability

Status: current supporting inventory for [Issue #386](https://github.com/Jack84283/Butlerly/issues/386)

Updated for PR #503 on 2026-12-10; rendered acceptance remains pending.

`DESIGN.md` is authoritative. This inventory makes its tokens and component families discoverable; it does not create additional requirements. A **gap** means no canonical shared abstraction was found, not that a new widget is automatically approved.

## Central token and theme inventory

| Contract | Central source | Current coverage |
| --- | --- | --- |
| Appearance, accents, surfaces, text, borders, focus, selection, controls, disabled, status, review | `apps/butlerly/lib/design_system/theme/butlerly_semantic_colors.dart` | Light, Navy, Dark; System resolves to Light/Dark; Butler Red, Sky Blue, Green |
| Material theme assembly | `apps/butlerly/lib/app/theme/app_theme.dart` | Text, input, button, dialog, sheet, navigation, checkbox/switch and other Material defaults |
| Spacing, radii, elevation, targets, navigation, content widths | `apps/butlerly/lib/design_system/tokens/butlerly_tokens.dart` | Shared scales and component geometry |
| Button geometry | `apps/butlerly/lib/design_system/tokens/butlerly_button.dart` | 32px visual height, 120px text minimum, 12px/4px padding, 18px icon, 44px icon target |
| Button semantic palette | `apps/butlerly/lib/design_system/theme/butlerly_button_palette.dart` | Primary, secondary, tertiary and destructive state mapping |
| Typography | `apps/butlerly/lib/design_system/tokens/butlerly_typography.dart` | Editorial/native roles, tabular values, compact/wide role resolution, centered 14px/500 button labels and 15px form values |
| Responsive modes | `apps/butlerly/lib/design_system/theme/butlerly_responsive_design_tokens.dart`; `apps/butlerly/lib/app/shell/adaptive_shell.dart` | Compact `<801`, Medium `801–1023`, Wide `>=1024`; promote to Wide only when width > height, shortest side >=500, and width >=801 |
| Transaction item geometry | `apps/butlerly/lib/design_system/tokens/butlerly_transaction_item.dart` | Compact 40px icon, 80px minimum row, two-column layout; Medium/Wide retain existing list geometry; desktop table separate |
| Category identity | `apps/butlerly/lib/design_system/tokens/butlerly_category_colors.dart` | Stable category colors independent from status/accent |
| Financial trend series | `apps/butlerly/lib/design_system/theme/butlerly_spending_trend_colors.dart` | Analysis trend roles independent from brand accent |

### Exact responsive geometry map

| Semantic role | Exact implemented value | Source |
| --- | --- | --- |
| Page content gutter | 12px | `ButlerlySpacing.pagePadding`; `ButlerlySize.contentGutter`; `ButlerlyGeometryTokens.pageGutter` |
| Card-to-card gap | 12px | `ButlerlySpacing.cardGap`; `ButlerlyGeometryTokens.cardGap` |
| Standard card padding | 16px | `ButlerlySpacing.cardPadding`; `ButlerlyGeometryTokens.cardPadding`; `ButlerlyCard` default |
| Nested transaction gutter/padding | 8px outer horizontal / 4px inner | `ButlerlyGeometryTokens.innerCardGutter` / `innerCardPadding`; `butlerly_transaction_inner_card.dart` |
| Standard stacked form-item gap | 16px | `ButlerlySpacing.modalItem` / `standard`; current forms may declare an evidence-backed dense 12px composition explicitly |
| Transaction amount/currency gap | 8px inline; 16px when stacked below 280px | `transactions_page.dart` editor composition |
| Header/action spacing | 16px trailing; 12px between adjacent Add and Help; pinned header/body gaps 3/12px | `ButlerlySpacing.headerActionTrailing`, `small`, `pinnedPage*`; `ButlerlyPage` |
| Bottom sheet | 16px horizontal/bottom; 24px title-content and content-actions; 8px actions; 32×4px handle with 8px vertical padding; 90% max height | `ButlerlySheetTokens`; `butlerly_modal_sheet.dart` |
| Detail panel | 36% of workspace, clamped 350–520px; 1px divider; fixed-footer padding 12px | `desktop_transaction_detail_split_view.dart`; `butlerly_desktop_panel_footer.dart` |
| Page/compact toolbar | 48px / 40px | `ButlerlySize.pageToolbarHeight` / `compactPageToolbarHeight` |
| Bottom navigation | 56px nominal; safe area/localized labels may increase effective height | `ButlerlySize.navigationBarHeight`; `PrimaryBottomNavigation` |
| Wide rail | 188px expanded / 72px collapsed; 44px items; promoted sub-1024 Wide defaults collapsed | `ButlerlySize.wideNavigation*`; `DesktopPrimaryShell` |

Responsive typography is centralized in `ButlerlyHomeTypographyTokens` and `ButlerlyTransactionTypographyTokens`: Home brand/greeting/description is 24/20/13 Compact, 32/24/14 Medium, and 32/16/14 Wide; summary label/amount is 14/20 Compact and 16/24 Medium/Wide. Transaction title/amount/metadata/badge is 14/14/13/11 Compact and 15/15/14/12 Medium/Wide, with the exact line heights recorded in `DESIGN.md`. `DesktopPrimaryShell` separately applies the documented +2px/+1px Wide text-theme lift.

## Shared component registry

All paths below are under `apps/butlerly/lib/design_system/components/` unless otherwise stated.

### Foundation, action, and input

| DESIGN.md family | Flutter widget/source | Variants and known consumers | Status |
| --- | --- | --- | --- |
| Page container/header/cards/section header/buttons/status/filter/state views | `butlerly_components.dart` barrel and definitions | Used across foundation, Analysis, Insights, Review, Tools, Help | Canonical shared family |
| Responsive centered/full-width body | `butlerly_responsive_body.dart` | Readable content and workspace compositions | Canonical |
| Content surface | `butlerly_content_surface.dart` | Editorial/settings and grouped content | Canonical |
| Nested transaction card | `butlerly_transaction_inner_card.dart` | Compact transaction/review nesting | Canonical |
| Action group | `butlerly_action_group.dart` | Settings/task destinations | Canonical |
| Desktop action card | `butlerly_desktop_action_card.dart` | Add and Tools wide grids; consolidated in PR #444 | Canonical |
| Local-protection banner | `butlerly_local_protection_banner.dart` | Add/Tools/More/privacy contexts; consolidated in PR #445 | Canonical |
| Context help | `butlerly_context_help.dart` | Page/section explanatory actions | Canonical |
| Compact section selector | `butlerly_compact_section_selector.dart` | Master Data/Review sections | Canonical for this pattern; not a universal segmented control |
| Transaction controls/select fields/filter/tag picker | `butlerly_transaction_controls.dart` | Transaction create/edit/filter workflows | Canonical domain controls |
| Issuer autocomplete/catalog | `butlerly_issuer_autocomplete.dart`, `butlerly_issuer_catalog.dart` | Payment-source issuer selection | Canonical domain controls |
| Month picker | `butlerly_month_picker.dart` | Home and Analysis period selection | Canonical; callers supply resolved financial boundary |
| Modal sheet/selection/date/confirmation helpers | `butlerly_modal_sheet.dart` | Forms, selectors, filters, confirmations | Canonical overlay family |

Text, numeric, currency, search, checkbox, and switch controls use centralized Flutter theme plus feature forms. `butlerly_financial_input.dart` defines `ButlerlyAmountField` and `ButlerlyCurrencyField` (Transactions, Receipt Capture, Payment Settlements) and `ButlerlyMoneyField` (Transaction Editor responsive pair). The wrappers delegate controllers, validators, labels, state and persistence to callers; they do not parse or format editable values. The pair scales its width threshold and currency width for large text. Implementation is tracked by #485 / PR #486; runtime and rendered acceptance remain pending. Generic search and universal segmented-control abstractions remain gaps, not instructions to introduce competing wrappers.

#### Action-control source contracts

| Variant | Widget/source | Anatomy and token mapping | States, responsive/accessibility, restrictions |
| --- | --- | --- | --- |
| Primary | Flutter `FilledButton`; `app/theme/app_theme.dart`; `butlerly_button_palette.dart`; `butlerly_button.dart` | `controlPrimary` fill, `controlPrimaryText`, no border; 32px visual pill, 120px minimum width, 12×4px padding, label-large type | Material hover/pressed/focus layers; disabled tertiary fill at 16% Light/24% Navy-Dark plus opaque tertiary text; loading disables repeat action and preserves footprint/name; no universal loading wrapper |
| Secondary | Flutter `OutlinedButton`; same theme/token sources; `ButlerlyCancelButton` | `secondaryActionSurface`, `primaryText`, semantic `border`; same text-button geometry | Same interactive/disabled state policy; Cancel uses this role and explicit localized label |
| Tertiary | Flutter `TextButton`; `ButlerlySecondaryTextAction` | `subtleSurface` Light or `elevatedSurface` Navy/Dark, `primaryText`, no border; transparent/secondary-text subvariant for presentation actions | Same Material states; do not promote a tertiary action to primary through page-local color |
| Destructive | `ButlerlyDestructiveButton` | error at 9% Light/20% dark alpha-blended over semantic surface; error text/border; shared pill geometry | Explicit destructive wording/confirmation by consequence; disabled error fill 8% and tertiary text |
| Compact/icon | `ButlerlyCompactActionButton`, `ButlerlyTransparentIconButton`, `ButlerlyHeaderAddButton`, `ButlerlyDesktopTableIconAction` | Compact outlined uses card surface/primary text/border; transparent icon uses selected interactive or secondary text; standard glyph 18px and canonical target 44px. Header Add is 32×32 with a 24px glyph; desktop table action is 24×24 with a 16px glyph | Tooltip and semantic label required; selected exposed semantically. The 32px header and 24px desktop-table controls are implemented density exceptions, not reusable target precedents; verify keyboard/semantics and surrounding spacing before retaining them in an affected PR |
| Filter chip | `ButlerlyFilterButton`; `AppTheme.chipTheme`; domain filters in `butlerly_transaction_controls.dart` | chip/tertiary fill, semantic border, selection fill, primary text, pill shape, optional 18px icon/count | Selected/unselected/focus/hover/pressed/disabled delegated to `FilterChip`; selection/count stays textual and semantic |
| Segmented | `ButlerlyDirectionSelector`; `ButlerlyCompactSectionSelector` | Direction: segment fill/border outer pill and primary-fill selected option. Section selector: 44px-high horizontal scroller, 32px minimum visual option, selection fill | Selected semantics required; keyboard/touch operable; overflow indicators for long section labels. These are purpose-specific, not a universal segmented-control API |

### Identity and financial components

| DESIGN.md family | Flutter widget/source | Variants/consumers | Status |
| --- | --- | --- | --- |
| Brand icon | `butlerly_brand_icon.dart` | Navigation/identity | Canonical |
| Category icon | `butlerly_category_icon.dart` | Rows, editors, Analysis | Canonical; identity is not color-only |
| Payment-source icon | `butlerly_payment_source_icon.dart` | Rows, selectors, settlements | Canonical |
| Budget-scope icon | `butlerly_budget_scope_icon.dart` | Budget summaries/editors | Canonical |
| Visualization primitives | `butlerly_visualization_primitives.dart` | Metrics, comparisons, chart helpers, unavailable states | Canonical base |
| Analysis breakdown | `features/analysis/presentation/widgets/analysis_breakdown_card.dart` and dimension adapters | Category, subcategory, merchant; consolidated in PR #446 | Canonical Analysis composition |
| Analysis trend/activity/summary/recurring/data quality | `features/analysis/presentation/widgets/analysis_*.dart` | Analysis report cards and evidence states | Feature-shared compositions using design tokens |
| Desktop transaction table | `butlerly_desktop_transaction_table.dart` | Transactions and related wide records | Canonical transaction table |
| Desktop table body | `butlerly_desktop_table_body.dart` | Wide structured datasets | Canonical table body/layout helper |
| Statement review rows/status/actions | `features/foundation/presentation/review_page.dart` plus shared components | Pending, missing-context, duplicate, confirmed/skipped | Feature composition; source evidence/status must remain visible |
| Payment settlement rows/actions | `features/tools/presentation/payment_settlements_page.dart` plus shared table/controls | Unmatched, matched, confirmed, error | Feature composition; no separate shared row widget |

There is no canonical generic pagination component. Feature-owned bounded collections must follow the pagination contract in `DESIGN.md` until a shared abstraction is approved.

#### Priority financial and operational contracts

| Component | Exact implementation/source | Anatomy, geometry, typography | Variants, states, responsive/accessibility, restrictions |
| --- | --- | --- | --- |
| Transaction row | `butlerly_components.dart` (`ButlerlyTransactionListItem`, `ButlerlyTransactionRowVariant`); `butlerly_transaction_item.dart`; `butlerly_responsive_design_tokens.dart` | 48px leading identity, 8px leading/title-amount gaps, 8px horizontal and 12px vertical row padding, 72px minimum height; Compact 14/14/13/11 type, Medium/Wide 15/15/14/12 | Standard/dashboard; selected, review, duplicate, disabled, navigation, selection; semantics state signed amount/currency/classification/status; desktop table preserves meaning with dense geometry |
| Statement Review row | `features/foundation/presentation/review_page.dart` plus `ButlerlyReviewCard`, nested cards, status chips, selectors, and button bars | Source description/evidence, sale/posting date, amount/currency/direction, match/status, decision actions | Pending, missing-context, possible duplicate, confirmed, skipped/deferred, stale, incomplete, repair-required; compact card/Wide list-detail; evidence and repair consequences remain visible |
| Financial metric card | Home summary compositions in `features/foundation/presentation/home_page.dart`; desktop Home; Analysis widgets; visualization primitives | Label, tabular amount/count, period/currency, optional comparison and text/icon state. `ButlerlyHomeSummaryGeometryTokens` centralizes the exact Compact and retained Medium/Wide Home geometry implemented by PR #481 | Income/spending/net/count; valid zero, unavailable, loading, error; grid reflows without losing context. **Gap:** no single generic shared metric-card widget |
| Status indicator | `butlerly_components.dart` (`ButlerlyStatusChip`, `ButlerlyStatus`) | Semantic color at 14% fill/65% border; 12×8px padding; 44px minimum height; pill; optional 16px icon; label-large semibold | Success/warning/error/info/neutral/review; label/semantics carries meaning, never color alone |
| Filter chips | `ButlerlyFilterButton`; Review and transaction filters in `butlerly_transaction_controls.dart` | Theme chip anatomy plus localized label, optional icon/count/active criteria | Domain variants for review, status, direction, currency, category, payment source, date, tag; narrow compositions scroll or use existing sheet |
| Data table | `butlerly_desktop_transaction_table.dart`; `butlerly_desktop_table_body.dart`; `ButlerlyTableTokens` | 12px outer/inner horizontal, 16px columns, 32px heading/row references, 7px row vertical, 12px header gap, 0.5px dividers; numbers end-aligned/tabular | Empty/loading/error/selected; horizontal scroll in constrained Wide panes; localized headers, keyboard row activation, semantics. No compact table forced into phone layouts |
| Shared selectors | `ButlerlySelectField`; merchant/category/subcategory/payment-source/direction/currency/status/date/tag controls in `butlerly_transaction_controls.dart`; issuer and month controls | Localized label/current value, optional clear/create, selection surface/menu/sheet; theme field and button tokens | Loading/empty/selected/focused/disabled/error; announce selection; preserve master-data identity and application validation; do not duplicate domain logic |
| Desktop detail panel | `features/desktop/presentation/desktop_transaction_detail_split_view.dart`; `butlerly_desktop_panel_footer.dart`; `butlerly_context_help.dart` close control | Results plus 1px divider plus 36% detail pane clamped 350–520px; independent scroll; fixed 12px-padded footer | Open/replace/close; results stay mounted and retain state/scroll; focus enters/restores predictably; Compact uses the existing route/sheet equivalent |

### Navigation and feedback

| DESIGN.md family | Flutter widget/source | Status/notes |
| --- | --- | --- |
| Compact/medium bottom navigation | `apps/butlerly/lib/app/shell/shared/primary_bottom_navigation.dart` (`PrimaryBottomNavigation`) | Canonical five-destination shell; existing gold selected frame is an implemented exception |
| Wide navigation rail | `apps/butlerly/lib/features/desktop/presentation/desktop_primary_shell.dart` | Active canonical wide shell, 188px/72px |
| Desktop panel footer | `butlerly_desktop_panel_footer.dart` | Canonical fixed action footer |
| Toast | `butlerly_toast.dart` | Canonical bottom-positioned success, information, warning, and transient-error feedback with optional action/duration, localized live-region semantics, multiline wrapping, latest-transient replacement, owned actions, retained-messenger targets, and active-route shell geometry that reflows surviving notifications across push/pop and responsive changes. Compact/Medium clears the measured floating navigation and safe area; Wide uses the shared readable width centered in active content outside the rail. Persistent error/details remains for approved recovery callers and has priority over unrelated transients. PR #482 implements the DS-01 inventory in `docs/ui/transient-feedback-inventory.md`; feature-level raw SnackBars are no longer present |
| Loading/empty/error/review/offline states | `butlerly_components.dart`, `features/analysis/presentation/widgets/analysis_skeleton.dart`, recovery pages | Canonical shared states plus feature-specific recovery surfaces |
| Dialog | Material dialog theme and confirmation helpers in `butlerly_modal_sheet.dart` | Gap: no universal Butlerly dialog widget |
| Tooltip | Flutter `Tooltip` through shared compact/icon controls | Canonical behavior; label remains required independently |

`ButlerlyToast` owns presentation and notification lifecycle only. It never
owns create/update confirmation sound playback or application state. Inline
validation, persistent `ButlerlyErrorState`/banner/card/page recovery,
destructive confirmation, statement reconciliation/repair, and backup/restore
details remain outside transient feedback. Retry actions that previously had a
four-second availability window retain that duration; other transient variants
use the shared five-second contract. Route-owned action handles dismiss only
their own notification on disposal; captured-ID cleanup operations that
intentionally survive navigation target the retained messenger. Persistent
actionable errors keep Details and Close available until explicit dismissal or
owner resolution, suppressing unrelated transient feedback rather than
creating a stale queue.

## Component use contract

Before adding a UI primitive:

1. Search this inventory and `butlerly_components.dart`.
2. Compare the closest production page pattern in `DESIGN.md`.
3. Reuse or extend the shared component only when the behavior remains coherent for existing consumers.
4. If no component fits, record the gap and proposed contract in the issue before implementation.
5. Verify appearances, relevant accents, Compact/Medium/Wide, English/Chinese/Spanish, large text, focus/keyboard, semantics, and loading/empty/error/unavailable states in proportion to impact.

Do not infer implementation completeness from the existence of a widget. Actual adoption and rendered parity are tracked in `docs/ui/ui-consistency-audit.md`.


### Payment-source identity

- `ButlerlyPaymentSourceTokens`: canonical compact-only plate geometry,
  white background, generic gold and network-specific insets.
- `ButlerlyPaymentMarkIcon`, `ButlerlyPaymentSourceIcon`,
  `ButlerlyIssuerIcon` and `ButlerlyTransactionPaymentMark`: shared plate
  rendering for network, source, issuer and transaction contexts.
- New payment-source displays must consume these components rather than
  reproduce their colors or geometry.
