---
name: Butlerly
document: Design specification
version: 2
status: Current
identity: The Quiet Ledger
description: Calm, precise, local-first personal finance for clear daily decisions.
sourceOfTruth:
  colors: apps/butlerly/lib/design_system/theme/butlerly_semantic_colors.dart
  typography: apps/butlerly/lib/design_system/tokens/butlerly_typography.dart
  geometry: apps/butlerly/lib/design_system/tokens/butlerly_tokens.dart
  responsive: apps/butlerly/lib/design_system/theme/butlerly_responsive_design_tokens.dart
appearances:
  light: {background: "#F2F3F7", card: "#FFFFFF", elevated: "#FFFFFF", text: "#151E2B", border: "#D5DEE9"}
  navy: {background: "#0C1118", card: "#17212E", elevated: "#202D3B", text: "#E8EEF6", border: "#2B394B"}
  dark: {background: "#0D0D0D", card: "#181818", elevated: "#292B2D", text: "#FFFFFF", border: "#282C30"}
  system: Follows the operating system Light or Dark preference; never selects Navy.
accents: {butlerRed: "#7A1E3A", skyBlue: "#315B82", green: "#246B57"}
typography:
  editorial: Times New Roman, Times, Noto Serif, serif
  operational: platform-native sans-serif
spacing: [0, 2, 3, 4, 6, 8, 12, 16, 24, 32, 48, 64]
radii: {small: 6, medium: 12, card: 16, overlay: 18, pill: 999}
breakpoints: {compact: "<801", medium: "801-1023", wide: ">=1024"}
components: {buttonHeight: 32, minimumInteractiveTarget: 44, preferredPrimaryTarget: 48, cardElevation: 2, navigationHeight: 56}
---

# Butlerly Design Specification V2

This document is the authoritative description of what Butlerly looks and feels like. It records approved decisions and the current Flutter implementation; it is not a redesign proposal. `UI_GUIDELINES.md` explains how to implement and evaluate UI, `AGENTS.md` governs engineering work, and `PRODUCT.md` defines product behavior.

Unless a rule is explicitly marked **Gap** or **Proposed — approval required**, it is the current design contract. A proposal is never implementation authority. Source paths are repository-relative.

## 1. Design philosophy — The Quiet Ledger

Butlerly is a quiet-premium financial workspace: restrained, trustworthy, and useful before it is decorative. It should feel like a carefully kept ledger translated into a modern native application.

1. **Financial meaning leads.** Amounts, periods, provenance, status, and next actions receive the strongest hierarchy.
2. **Calm surfaces support concentration.** Coordinated canvas, card, inner-card, and elevated tones establish depth without ornamental noise.
3. **Editorial interpretation meets operational precision.** Serif type introduces pages and emphasizes interpretation; native sans-serif type carries controls, dense records, and instructions.
4. **Consistency earns trust.** Existing semantic tokens, shared components, and page patterns take precedence over page-local invention.
5. **Responsive, local, and accessible are the same product.** Compact, medium, and wide layouts preserve meaning and capability rather than becoming separate designs.

Apple's simplicity and hierarchy, Ramp's financial clarity, Mercury's coordinated surfaces, and Linear's operational density informed the audit. Their branding, fonts, assets, frameworks, and proprietary component systems are not Butlerly requirements.

Deliberate Butlerly signatures include the burgundy Butler Red identity, editorial serif headings, restrained pill controls, tabular financial values, compact desktop workspaces, and the compact navigation's existing gold selection frame. These are not licenses to add unrelated ornament.

## 2. Appearance and accent system

### 2.1 Independent settings

- **Light** uses a cool gray canvas and white surfaces.
- **Navy** uses a blue-black canvas with coordinated navy surfaces and dark brightness behavior.
- **Dark** uses a neutral near-black canvas with charcoal surfaces.
- **System** follows the operating system's Light or Dark preference. It must never automatically select Navy.
- **Butler Red**, **Sky Blue**, and **Green** independently select brand and interaction roles without changing financial status meanings.

The implementation authority is `apps/butlerly/lib/design_system/theme/butlerly_semantic_colors.dart`. `apps/butlerly/lib/app/theme/app_theme.dart` maps resolved roles into Flutter themes. Do not substitute raw colors in feature code.

### 2.2 Appearance foundations

| Semantic role | Light | Navy | Dark |
| --- | --- | --- | --- |
| Page background | `#F2F3F7` | `#0C1118` | `#0D0D0D` |
| Card/general surface | `#FFFFFF` | `#17212E` | `#181818` |
| Inner-card/subtle surface | `#EBEFF5` | `#101722` | `#222222` |
| Elevated surface | `#FFFFFF` | `#202D3B` | `#292B2D` |
| Navigation/footer surface | `#F2F3F7` | `#17212E` | `#181818` |
| Dialog/bottom-sheet surface | `#FFFFFF` | `#202D3B` | `#222222` |
| Primary text | `#151E2B` | `#E8EEF6` | `#FFFFFF` |
| Secondary text | `#516278` | `#A5B4C7` | `#B4B4B4` |
| Tertiary text | `#516278` | `#8498AE` | `#9A9A9A` |
| Border/divider | `#D5DEE9` | `#2B394B` | `#282C30` |
| Input border | `#A8BACD` | `#436B92` | `#282C30` |
| Secondary control surface | `#E3EBF6` | `#202F46` | `#181818` |

Cards, navigation, dialogs, and sheets use their named semantic surface even when two roles currently share a value. This allows a role to evolve centrally without changing page composition.

### 2.3 Accent combinations

These are exact resolved roles from `ButlerlySemanticColors`. “Primary/secondary control” gives fill/foreground. Focus also supplies visible keyboard focus; selection is a low-emphasis selected surface.

#### Light

| Accent | Brand / deep | Interactive / strong | Focus | Nav selected | Primary control | Secondary control | Selection | Review |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Butler Red | `#7A1E3A` / `#541127` | `#7A1E3A` / `#64162F` | `#7A1E3A` | `#7A1E3A` | `#7A1E3A` / `#FFFFFF` | `#E3EBF6` / `#151E2B` | `#F0E2E6` | `#64162F` |
| Sky Blue | `#315B82` / `#234563` | `#315B82` / `#284E70` | `#225DA2` | `#315B82` | `#234563` / `#FFFFFF` | `#E3EBF6` / `#151E2B` | `#E2EAF1` | `#284E70` |
| Green | `#246B57` / `#16483B` | `#1D5B4B` / `#1D5B4B` | `#225DA2` | `#246B57` | `#16483B` / `#FFFFFF` | `#E3EBF6` / `#151E2B` | `#E1EEE9` | `#175241` |

#### Navy

| Accent | Brand / deep | Interactive / strong | Focus | Nav selected | Primary control | Secondary control | Selection | Review |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Butler Red | `#7A1E3A` / `#541127` | `#CF7F9A` / `#D58DA5` | `#CF7F9A` | `#CF7F9A` | `#813353` / `#FFFFFF` | `#202F46` / `#E8EEF6` | `#2F1723` | `#DBE9FF` |
| Sky Blue | `#315B82` / `#1E3E5C` | `#7DB7E8` / `#4F82AF` | `#8CC1FF` | `#6686A3` | `#1E3E5C` / `#DBE9FF` | `#202F46` / `#E8EEF6` | `#111F2B` | `#A9D5FF` |
| Green | `#246B57` / `#16483B` | `#66C7A0` / `#3B8E73` | `#8CC1FF` | `#618B7C` | `#16483B` / `#DBE9FF` | `#202F46` / `#E8EEF6` | `#10251F` | `#A0E8C8` |

#### Dark

| Accent | Brand / deep | Interactive / strong | Focus | Nav selected | Primary control | Secondary control | Selection | Review |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Butler Red | `#7A1E3A` / `#541127` | `#CF7F9A` / `#D58DA5` | `#CF7F9A` | `#CF7F9A` | `#C76F8B` / `#000000` | `#181818` / `#FFFFFF` | `#24141A` | `#FFFFFF` |
| Sky Blue | `#315B82` / `#1E3E5C` | `#7DB7E8` / `#4F82AF` | `#7DB7E8` | `#6686A3` | `#1E3E5C` / `#FFFFFF` | `#181818` / `#FFFFFF` | `#111F2B` | `#A9D5FF` |
| Green | `#246B57` / `#16483B` | `#66C7A0` / `#3B8E73` | `#66C7A0` | `#618B7C` | `#16483B` / `#FFFFFF` | `#181818` / `#FFFFFF` | `#10251F` | `#A0E8C8` |

### 2.4 Status, disabled, and financial roles

| Role | Light | Navy | Dark | Meaning |
| --- | --- | --- | --- | --- |
| Success | `#287A52` | `#4DBA7A` | `#4DBA7A` | Completed or healthy |
| Warning | `#916814` | `#D4A85B` | `#D4A85B` | Attention without failure |
| Error | `#B5444C` | `#E16C72` | `#E16C72` | Failure, destructive, or invalid |
| Information | `#356F9F` | `#8CC1FF` | `#6DA7D8` | Neutral guidance/information |

Disabled control backgrounds use tertiary text at 16% alpha in Light and 24% in Navy/Dark. Disabled foregrounds remain opaque tertiary text; component borders follow the implemented disabled style. A disabled control must remain distinct without implying selection.

Financial roles do not change with the accent: Home income is `#287A52`, spending `#B5444C`, transactions `#4B5563`, and net `#356F9F`. Reconciliation/review uses semantic status and review roles plus explicit text or iconography. Category/chart palettes come from `butlerly_category_colors.dart` and `butlerly_spending_trend_colors.dart`; do not reuse them as status colors.

## 3. Design tokens

### 3.1 Typography

Typography authority is `apps/butlerly/lib/design_system/tokens/butlerly_typography.dart`, with theme wiring in `apps/butlerly/lib/app/theme/app_theme.dart`.

- **Editorial serif:** `Times New Roman`, then `Times`, `Noto Serif`, and generic serif. It is not a bundled proprietary font. Use for page titles, interpretive headings, and prominent financial metrics—not controls or dense data.
- **Platform-native sans-serif:** Flutter's platform default. Use for body, navigation, labels, fields, buttons, tables, statuses, and instructions.
- **Localization:** platform fallback renders missing localized glyphs. Do not force Latin metrics on Chinese or Spanish text; allow wrapping and test translations.

| Role | Size / line height | Weight | Tracking | Use |
| --- | --- | --- | --- | --- |
| Display small | 36 / 1.12 | 500 | -0.35 | Rare editorial display |
| Headline large | 30 / 1.20 | 500 | -0.35 | Major page hierarchy |
| Headline medium | 24 / 1.25 | 500 | -0.35 | Section interpretation |
| Title large | 20 / 1.30 | 500 | -0.35 | Card/page title |
| Title medium | 16 / 1.45 | 600 | default | Operational title |
| Body large | 16 / 1.45 | 400 | default | Primary prose/input |
| Body medium | 14 / 1.45 | 400 | default | Standard body/row |
| Body small | 12 / 17px | 400 | default | Supporting metadata |
| Label large | 14 / 20px | 500 | default | Controls/labels |

Operational roles include page hero 32/1.12/700, home greeting 24/1.15/700, page intro 16/1.30/400, brand 20, card title 18, compact card title 16, card subtitle 14, and metric value 24 with tabular figures. Wide mode increases selected hierarchy roles modestly—generally 2px for headlines/titles and 1px for smaller roles—through `ButlerlyResponsiveDesignTokens`; page code must not invent its own desktop scale.

All financial amounts and aligned numeric columns use tabular figures. Use locale-aware formatting; keep sign, currency symbol/code, grouping, precision, and unavailable state together. Never align with spaces.

### 3.2 Spacing and sizing

The centralized spacing scale is `0, 2, 3, 4, 6, 8, 12, 16, 24, 32, 48, 64` logical pixels in `butlerly_tokens.dart`.

| Use | Token/rule |
| --- | --- |
| Page gutter | 12px minimum; responsive containers may add centered outer space |
| Standard outer card padding | 16px |
| Inset transaction-card horizontal gutter | 8px |
| Transaction inner-card padding | 4px |
| Card-to-card / field gap | 12–16px |
| Section gap | 24px |
| Major structural separation | 32–64px |
| Button visual size | 32px high; 12px horizontal/4px vertical padding; text buttons at least 120px wide |
| Compact icon | 18px icon in 32px visual control, padded to a 44px target |
| Standard field | 16px horizontal/vertical content padding, 12px radius, 1px enabled border, 1.5px focus border |
| Page toolbar | 48px standard; 40px compact where the shared compact-toolbar token is used |
| Compact navigation | 56px nominal; may grow for safe area or localized labels |
| Wide rail | 188px expanded, 72px collapsed |

Interactive targets are at least 44×44 logical pixels. Prefer 48×48 for primary actions, transaction-row actions, and touch-heavy workflows. The 32px button token is visual height, not permission for a 32px target.

### 3.3 Shape, borders, elevation, and motion

| Token | Value | Use |
| --- | --- | --- |
| Radius small | 6px | Small indicators/tight controls |
| Radius medium | 12px | Fields/supporting containers |
| Radius card | 16px | Primary and nested card families |
| Radius overlay | 18px | Dialogs and sheet top corners |
| Radius pill | 999px | Buttons, chips, segmented controls |
| Dense-table divider | 0.5px | Compact desktop table rows |
| Standard border | 1px | Dividers, inputs, and component outlines |
| Focused input border | 1.5px | Visible field focus |
| Compact navigation selection frame | 2px | Existing gold selected frame |
| Base/raised elevation | 0 | Flat and tonal surfaces |
| Card elevation | 2 | Standard card separation |
| Overlay/floating elevation | 4 | Menus and floating overlays |
| Modal/dialog/sheet elevation | 8 | Modal surfaces |

Prefer tonal surfaces and borders to shadows. Shadows communicate elevation, not decoration, and come from shared theme/components. Motion tokens are 120ms quick, 200ms standard, and 300ms emphasized with the shared ease-in-out curve. When Flutter reports disabled animations, shared duration resolves to zero. No workflow depends on animation completion for data integrity.

## 4. Responsive layouts

`butlerly_responsive_design_tokens.dart` defines exactly three modes:

- **Compact:** below 801 logical pixels.
- **Medium:** 801–1023 logical pixels.
- **Wide:** 1024 logical pixels and above.

Do not add a breakpoint without approval. Approved tablet-landscape exceptions may choose a denser existing composition, but may not create a fourth mode.

- The page background fills the window; card/inner-card surfaces sit on it consistently.
- Reading, settings, and editorial content is normally centered and capped at 760px.
- Wide task grids may extend to 1280px. Tables, Analysis, Review, and list/detail workspaces may use available width.
- Compact is normally single-column. Medium may use a wider column or approved two-region layout. Wide may use multi-column/list-detail composition when useful.
- Independent scrolling is permitted for persistent list/detail panes and fixed action footers; focus order and scroll ownership stay apparent.
- Compact/medium use `PrimaryBottomNavigation` for Home, Transactions, Add, Tools, and More. Wide uses `DesktopPrimaryShell` with 188px/72px rail and the same destination model.
- A mobile sheet becomes a constrained sheet, dialog, or detail panel on wide only where an existing production pattern does so. Fields, validation, actions, and escape paths remain equivalent.
- Keyboard traversal follows visible order; focus is contained by modals and returned on close. Escape closes dismissible overlays; Enter/Space follows platform conventions.
- Text scaling overrides fixed height. Labels wrap or containers grow; fitted financial values must remain legible. Test all supported languages, large text, and narrow/short windows.

## 5. Component registry

This registry records current shared components. File-level traceability is in `docs/ui/component-inventory.md`. Every component uses semantic colors, named type/geometry tokens, visible focus, localized labels, and adequate targets. Unless stated otherwise, variants work across all layout modes and expose meaningful screen-reader names.

### 5.1 Foundation components

| Component | Purpose and anatomy | Flutter source | Variants, states, responsive/accessibility rules | Restrictions |
| --- | --- | --- | --- | --- |
| Page container | Semantic canvas, safe area, gutter, optional width constraint and scroll body | `butlerly_components.dart` (`ButlerlyPage`); `butlerly_responsive_body.dart` | Centered reading body or full-width workspace; state content stays in page hierarchy | No page-local scaffold colors/gutters |
| Page header | Editorial title, optional subtitle/back/help/action | `butlerly_components.dart`; `butlerly_context_help.dart` | Compact stacks/wraps; wide aligns title/actions; labelled actions and logical focus | One primary header per page |
| Cards/nested cards | Surface, optional header/body/footer; 16px radius, 16px standard padding, elevation 2 | `butlerly_components.dart`; `butlerly_transaction_inner_card.dart`; `butlerly_content_surface.dart` | Standard, inset transaction, inner, content; normal/selected/disabled | Nest only for meaningful hierarchy; no decorative stacks |
| Divider | 1px semantic divider separating peers | Theme/shared card compositions | Horizontal/vertical where implemented; omit when spacing suffices | Never use a raw neutral color |
| Icons | Semantic leading/action/status glyph, normally 18–24px | `butlerly_brand_icon.dart`, `butlerly_category_icon.dart`, `butlerly_payment_source_icon.dart`, `butlerly_budget_scope_icon.dart` | Brand/category/source/scope; selected/disabled; actionable icons labelled | Decorative icons excluded from semantics |
| Section header | Section title plus optional supporting copy/action | `butlerly_components.dart` | Standard/compact; wraps on narrow and large text | Must not compete with page header |
| Buttons | Primary, secondary, tertiary, destructive text actions; 32px visual pill/44px target | `butlerly_components.dart`; `butlerly_action_group.dart`; `butlerly_button.dart`; `butlerly_button_palette.dart` | Default/hover/focus/pressed/loading/disabled; text buttons min-width 120 | One dominant action per group; destructive is explicit |
| Compact icon button | 18px glyph, 32px visible circle/pill, 44px padded target | Shared components and shell/panel controls | Default/hover/focus/pressed/disabled; desktop tooltip | Never icon-only without label/tooltip |
| Segmented control | Mutually exclusive compact choice with pill geometry | `butlerly_compact_section_selector.dart`; feature period selectors | Selected/unselected/hover/focus/disabled; responsive wrapping only where implemented | **Gap:** no universal public abstraction; reuse closest shared selector |

### 5.2 Input components

| Family | Implementation/anatomy | Variants and requirements | Status/restrictions |
| --- | --- | --- | --- |
| Text, numeric, currency fields | Theme-owned field with label, value, help/error, optional prefix/suffix; feature forms | Empty/filled/focused/error/disabled; localized parsing; error announced | Implemented via theme/features. **Gap:** no canonical specialized numeric/currency wrapper |
| Date selectors | Visible localized value plus picker affordance | Keyboard/touch; compact sheet vs appropriate desktop surface | `butlerly_transaction_controls.dart`, `butlerly_month_picker.dart`; never expose storage date |
| Merchant/category/payment-source selectors | Field, current value, searchable/list selection, optional clear/create | Loading/empty/error/selected/disabled; announce selection; wrap names | Shared transaction controls, issuer autocomplete, icons and feature sheets; do not duplicate master-data logic |
| Search fields | Query, search icon, clear action, results relationship | Debounced/loading/no-results; Escape/clear; label identifies searched content | Feature-owned themed fields. **Gap:** no canonical wrapper |
| Filter chips | Pill label, optional count/icon | Selected/unselected/focus/disabled; count textual; overflow operable | Shared filters and feature filter sheets; color alone cannot show selection |
| Checkboxes/switches | Theme-native control plus tappable label/supporting text | Checked/unchecked/indeterminate where supported, focus, disabled | Switches apply an immediate setting; checkboxes select for later action |

### 5.3 Financial components

| Component | Purpose/anatomy | Source | Variants, states, responsive/accessibility | Restrictions |
| --- | --- | --- | --- | --- |
| Financial metric card | Label, tabular amount, period/context, optional comparison/status | Home/desktop Home compositions; `butlerly_visualization_primitives.dart` | Income/spending/net/transactions; unavailable/zero/loading; grid collapses | State period/currency; missing is not zero |
| Transaction row | Merchant/description, date/context, signed amount, category/source, optional actions | `butlerly_components.dart`, `butlerly_desktop_transaction_table.dart`, transaction-item tokens | Card/list/table; selected/review/disabled; semantics include amount/direction | Never infer merchant specificity without evidence |
| Statement row | Extracted description/date/amount/direction/status, evidence/action | `features/foundation/presentation/review_page.dart` plus shared review components | Pending/confirmed/skipped/duplicate/missing-context; compact card/wide row | Preserve source evidence and explicit state |
| Payment settlement row | Payment, candidate match/funding source, dates/amounts, action | `features/tools/presentation/payment_settlements_page.dart` | Unmatched/matched/confirmed/error; responsive list/table | Match and funding source visible before save |
| Comparison indicator | Value/delta, direction icon/word, period label | `butlerly_visualization_primitives.dart` and Analysis/Home | Positive/negative/neutral/unavailable | “Positive” is contextual; never color-only |
| Review status indicator | Text/icon/chip for lifecycle/reconciliation | Shared status chips in `butlerly_components.dart`; Review | Success/warning/error/info/pending/disabled | Accent and status remain separate |
| Data table | Labelled columns, tabular values, rows/actions, optional footer | `butlerly_desktop_table_body.dart`, `butlerly_desktop_transaction_table.dart` | Empty/loading/error/selected; compact card alternative | Numbers align end; headers/actions labelled |
| Charts | Plot/series, axes/labels, legend, tooltip, text alternative | `butlerly_visualization_primitives.dart`; Analysis widgets | Trend/breakdown/activity; loading/empty/unavailable; responsive density | Chart cannot be sole material representation |
| Pagination controls | Range/page and previous/next actions | Feature-local bounded collections | Disabled boundaries/loading/focus/localized labels | **Gap:** no canonical shared component |

### 5.4 Navigation and feedback components

| Component | Source/anatomy | Variants/responsive behavior | Accessibility, localization, restrictions |
| --- | --- | --- | --- |
| Bottom navigation | `app/shell/shared/primary_bottom_navigation.dart` (`PrimaryBottomNavigation`): five labelled destinations, icon, selected frame | Compact/medium; 56px nominal and grows | Selected uses color plus frame/semantics; labels visible/localized |
| Desktop rail | `features/desktop/presentation/desktop_primary_shell.dart`: brand, destinations, collapse | Wide; 188px expanded/72px collapsed | Keyboard reachable; selected announced; legacy `app/shell/wide/wide_primary_shell.dart` is not active pattern |
| Desktop detail panel | Header/close, independently scrolling body, fixed action footer | `butlerly_desktop_panel_footer.dart` and shared close/header | Focus enters predictably and returns on close |
| Bottom sheet | Handle/header/body/actions/safe-area container | `butlerly_modal_sheet.dart`; selection/filter/form/confirmation | Title, escape path, keyboard insets, labelled controls required |
| Dialog | Theme-owned modal title/content/actions | Flutter dialog theme and confirmation helpers | **Gap:** no universal Butlerly wrapper; prefer existing confirmation/sheet patterns |
| Toast | Brief semantic message, optional action | `butlerly_toast.dart`; success/warning/error/info | Not sole record of critical failure. **Gap:** raw feature snack bars remain |
| Tooltip | Short localized explanation for compact/icon controls | Flutter tooltip through shared controls | Hover/focus/long press; supplements accessible name |
| Loading | Progress/skeleton with stable context | `butlerly_components.dart`; `analysis_skeleton.dart` | Initial/inline/action processing; announce meaningful long work |
| Empty/error/confirmation | Title, explanation, next/retry action | Shared components and recovery pages | Empty is not error; unavailable is not zero; consequences explicit |

## 6. Page composition patterns

These patterns describe production behavior. They do not require pages to become visually identical.

| Pattern / reference | Structure and hierarchy | Responsive/navigation behavior | Shared components/states |
| --- | --- | --- | --- |
| Financial dashboard — Home | Greeting/header, period context, metric summary, recent/priority information | Compact vertical flow; wide metric grid/workspace cards | Header, metric cards, rows; skeleton/empty/unavailable/error |
| Transaction workspace — Transactions | Search/filter/actions, transaction collection, contextual detail/edit | Compact list/sheets; wide table or list-detail | Rows/table, filters, selectors, sheets, feature pagination |
| Financial visualization — Analysis | Period selector, summary, trend, breakdown, derived-pattern cards | Single flow compact; wider grids without changing evidence | Visualization primitives, breakdown cards, skeleton/data-quality states |
| Derived information — Insights | Context, derived finding groups, evidence/lifecycle actions | Cards stack compact; wide columns/panels | Status chips, evidence rows, acknowledge/dismiss; derived state explicit |
| Exception-first review — Statement Review | Reconciliation summary, filters/counts, exceptions, decisions | Compact cards/sheets; wide list-detail | Review statuses/rows/selectors/confirmation; evidence visible |
| Record management — Master Data | Add action, type/search/filter, list, editor | Compact editor sheet; wide list-detail/constrained editor | Header, fields/selectors, destructive confirmation/states |
| List/detail — Payment Settlements, Statements | Collection plus selected details/fixed actions | Compact route/sheet; wide retains list context | Table/list, panel footer, statuses/states |
| Creation task selection — Add | Explanation and prominent capture/create choices | Single-column compact; shared action-card grid wide | Desktop action cards, local-protection banner, action descriptions |
| Operational task selection — Tools | Grouped operational destinations/status | Stacked compact; shared action-card grid wide | Action cards, section headers, protection/status indicators |
| Preferences/configuration — More | Grouped settings, appearance/accent, data/privacy/help | Centered reading width; platform selectors/sheets | Settings rows, switches/selectors, banners, recovery states |
| Editorial reading — Help/Legal | Title, navigable headings, readable prose, links/version | 760px readable width in all modes | Page/header/content surface/section header; wrapping/selectable text |

Budget, Rules, Financial Calendar, Backup/Restore, and Receipt Capture compose these patterns rather than defining new global patterns. Proposed improvements from rendered audits stay in `docs/ui/ui-consistency-audit.md` until approved.

## 7. Financial visualization

1. Format currencies, numbers, percentages, and dates with the active locale while preserving recorded precision and currency identity.
2. Income, expense, and net state direction through sign, label, or wording. Color may reinforce but never define meaning.
3. Percentage changes identify the comparison period and whether the direction is favorable, unfavorable, or merely directional in context.
4. Comparison periods are independently resolved and explicitly labelled; a baseline is not silently truncated to the primary period.
5. Missing/unavailable data is localized unavailable—not `0`, `0%`, or an empty chart. A measured zero is labelled as a valid zero/empty period.
6. Original and normalized currencies remain distinguishable. Do not add values when normalization is unavailable.
7. Actual records remain visually and verbally distinct from estimates, predictions, recurring projections, and other derived information.
8. Charts use approved semantic/category palettes. Axes include unit/time; legends name series; tooltips repeat date/category, amount, currency, and status in text.
9. Date-range controls show the active range. Drill-through carries exact evidence IDs and cannot silently narrow them with a route default.
10. Tables right-align tabular numbers, identify currencies, and provide meaningful headers/actions.
11. Breakdown totals and evidence agree or show data-quality/unavailable explanation. Visualization never alters calculation.
12. Material chart values/states have an accessible text summary or equivalent table/list.

New semantic meanings, chart palettes, or interpretations of positive/negative outcomes require owner approval.

## 8. Interaction and feedback

- **Create/Edit:** show necessary fields, preserve input across recoverable errors, and use an explicit primary action.
- **Save/Cancel:** show processing and prevent duplicate submission. Cancel/back does not silently discard material edits where the existing confirmation pattern applies.
- **Delete/Archive/Restore:** use the real lifecycle verb. Destructive actions name record/consequence and confirm when not readily reversible; archive is not delete.
- **Back/Close:** Back follows history; Close dismisses an overlay/panel. Icons have localized labels/tooltips and return focus.
- **Selection/Focus:** selected, focused, hovered, and pressed are distinct. Visible focus uses the semantic focus role.
- **Disabled:** explain a non-obvious disabled action nearby or in a tooltip; disabled never looks selected.

Use inline validation for field errors, status/banner/card feedback for persistent conditions, toast for brief completed actions, and error/recovery surfaces for failures requiring decisions. Loading appears at the scope processed; do not block a page for a row action.

Statement Review/reconciliation keeps evidence, suggested defaults, matching/funding-source choices, and final consequences visible before confirmation. Duplicate or stale-relationship repair never implies source records are deleted.

Backup, restore, import, export, and evidence-deletion warnings state scope, destination, overwrite/merge behavior, and recoverability using current behavior. Copy must not promise cloud storage or automatic recovery.

Successful create/update may play the existing optional local WAV at volume 0.65 on supported mobile platforms while mixing with other audio. Sound failure never reverses save and critical meaning never depends on sound.

Use shared 120/200/300ms motion for state/spatial continuity. Respect reduced/disabled animation settings where Flutter exposes them. Avoid looping decoration, parallax, or delays to financial work.

## 9. Accessibility and localization

Butlerly supports English, Simplified Chinese, and Spanish.

- Allow translated text to expand/wrap; never encode meaning in English widths or truncate financial context.
- Use locale-aware currency, number, percentage, and date formatting while preserving currency identity/precision.
- Maintain 44×44 minimum targets; prefer 48×48 for primary/touch-heavy actions.
- Meet applicable WCAG contrast for text, controls, status, focus, and disabled distinctions in affected appearance/accent combinations.
- Provide logical keyboard traversal, visible focus, modal containment, and focus restoration.
- Give controls, icons, rows, charts, statuses, and values concise screen-reader labels. State amount direction, currency, period, selection, and availability in words.
- Provide textual chart alternatives and never depend on color, position, sound, or motion alone.
- Support large text without clipped labels, inaccessible actions, or hidden values; prefer growth/wrapping.
- Respect reduced/disabled motion and ensure zero-duration behavior remains functional.

Accessibility claims require evidence. Source semantics and widget tests do not prove native assistive-technology behavior. [Issue #439](https://github.com/Jack84283/Butlerly/issues/439) tracks unresolved macOS native VoiceOver naming for Add/Edit `AXTextField` elements even though Flutter widget semantics exist. Do not describe macOS VoiceOver as verified until native testing closes that gap.

## 10. Design implementation contract

1. This document defines the design; centralized Flutter tokens and shared production widgets implement it.
2. Read `UI_GUIDELINES.md` before user-facing UI work and use its audit/visual verification workflow.
3. Reuse an existing component/page pattern before creating one. A registry gap requires documentation and approval, not a page-local competitor.
4. Use semantic roles, named tokens, and the three approved responsive modes—not raw colors, arbitrary geometry, or new breakpoints.
5. Preserve one coherent experience across appearances, accents, modes, languages, keyboard/touch, text scale, and loading/empty/error/unavailable/offline states.
6. A token, identity, navigation, shared component contract, or financial visual meaning change requires approved documentation plus code/test updates.
7. Approved-but-pending work is labelled and tied to an issue. **Proposed — approval required** is never implementation authority.
8. Update this document, `docs/ui/component-inventory.md`, and `.impeccable/design.json` together when shared facts change. The sidecar is derived context, not authority.
9. Superseded specifications/evidence leave the active tree; Git history provides auditability.

UI changes require applicable token traceability, formatting/static analysis, focused tests, and rendered checks across affected appearances, accents, modes, languages, large text, keyboard/focus, and assistive technology. Follow `AGENTS.md`; never claim an untested platform/state is verified.

Documentation-only changes validate front matter/structured files, cross-references, documentation tooling, and `git diff --check`, and confirm that no runtime file, bundled asset, behavior, or app version changed.

The source audit/backlog is `docs/ui/ui-consistency-audit.md`; component traceability is `docs/ui/component-inventory.md`. These support but cannot override this specification.

