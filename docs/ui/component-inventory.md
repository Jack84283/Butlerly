# Butlerly component-to-source traceability

Status: current supporting inventory for [Issue #386](https://github.com/Jack84283/Butlerly/issues/386)

Audited baseline: `main` at `666c0176` on 2026-12-05.

`DESIGN.md` is authoritative. This inventory makes its tokens and component families discoverable; it does not create additional requirements. A **gap** means no canonical shared abstraction was found, not that a new widget is automatically approved.

## Central token and theme inventory

| Contract | Central source | Current coverage |
| --- | --- | --- |
| Appearance, accents, surfaces, text, borders, focus, selection, controls, disabled, status, review | `apps/butlerly/lib/design_system/theme/butlerly_semantic_colors.dart` | Light, Navy, Dark; System resolves to Light/Dark; Butler Red, Sky Blue, Green |
| Material theme assembly | `apps/butlerly/lib/app/theme/app_theme.dart` | Text, input, button, dialog, sheet, navigation, checkbox/switch and other Material defaults |
| Spacing, radii, elevation, targets, navigation, content widths | `apps/butlerly/lib/design_system/tokens/butlerly_tokens.dart` | Shared scales and component geometry |
| Button geometry | `apps/butlerly/lib/design_system/tokens/butlerly_button.dart` | 32px visual height, 120px text minimum, 12px/4px padding, 18px icon, 44px icon target |
| Button semantic palette | `apps/butlerly/lib/design_system/theme/butlerly_button_palette.dart` | Primary, secondary, tertiary and destructive state mapping |
| Typography | `apps/butlerly/lib/design_system/tokens/butlerly_typography.dart` | Editorial/native roles, tabular values, compact/wide role resolution |
| Responsive modes | `apps/butlerly/lib/design_system/theme/butlerly_responsive_design_tokens.dart` | Compact `<801`, Medium `801–1023`, Wide `>=1024`, approved tablet-landscape behavior |
| Transaction item geometry | `apps/butlerly/lib/design_system/tokens/butlerly_transaction_item.dart` | Shared list/card/table row dimensions |
| Category identity | `apps/butlerly/lib/design_system/tokens/butlerly_category_colors.dart` | Stable category colors independent from status/accent |
| Financial trend series | `apps/butlerly/lib/design_system/theme/butlerly_spending_trend_colors.dart` | Analysis trend roles independent from brand accent |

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

Text, numeric, currency, search, checkbox, and switch controls currently use centralized Flutter theme plus feature forms. No canonical specialized numeric/currency field, generic search wrapper, or universal segmented-control widget exists. This is recorded as a gap, not an instruction to introduce page-local wrappers.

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

### Navigation and feedback

| DESIGN.md family | Flutter widget/source | Status/notes |
| --- | --- | --- |
| Compact/medium bottom navigation | `apps/butlerly/lib/app/shell/shared/primary_bottom_navigation.dart` (`PrimaryBottomNavigation`) | Canonical five-destination shell; existing gold selected frame is an implemented exception |
| Wide navigation rail | `apps/butlerly/lib/features/desktop/presentation/desktop_primary_shell.dart` | Active canonical wide shell, 188px/72px |
| Legacy wide shell | `apps/butlerly/lib/app/shell/wide/wide_primary_shell.dart` | Not the active adaptive-shell pattern; cleanup candidate only |
| Desktop panel footer | `butlerly_desktop_panel_footer.dart` | Canonical fixed action footer |
| Toast | `butlerly_toast.dart` | Canonical transient feedback; raw feature snack bars remain a migration gap |
| Loading/empty/error/review/offline states | `butlerly_components.dart`, `features/analysis/presentation/widgets/analysis_skeleton.dart`, recovery pages | Canonical shared states plus feature-specific recovery surfaces |
| Dialog | Material dialog theme and confirmation helpers in `butlerly_modal_sheet.dart` | Gap: no universal Butlerly dialog widget |
| Tooltip | Flutter `Tooltip` through shared compact/icon controls | Canonical behavior; label remains required independently |

## Component use contract

Before adding a UI primitive:

1. Search this inventory and `butlerly_components.dart`.
2. Compare the closest production page pattern in `DESIGN.md`.
3. Reuse or extend the shared component only when the behavior remains coherent for existing consumers.
4. If no component fits, record the gap and proposed contract in the issue before implementation.
5. Verify appearances, relevant accents, Compact/Medium/Wide, English/Chinese/Spanish, large text, focus/keyboard, semantics, and loading/empty/error/unavailable states in proportion to impact.

Do not infer implementation completeness from the existence of a widget. Actual adoption and rendered parity are tracked in `docs/ui/ui-consistency-audit.md`.
