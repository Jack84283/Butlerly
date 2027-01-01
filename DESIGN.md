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
  light: {background: "#E2E7EF", card: "#F2F4F8", elevated: "#FFFFFF", text: "#151E2B", border: "#D5DEE9"}
  navy: {background: "#0C1118", card: "#1B2838", elevated: "#34465A", text: "#E8EEF6", border: "#2B394B"}
  dark: {background: "#0D0D0D", card: "#202020", elevated: "#404040", text: "#F2F2F2", border: "#282C30"}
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
| Page background | `#E2E7EF` | `#0C1118` | `#0D0D0D` |
| Card/general surface | `#F2F4F8` | `#1B2838` | `#202020` |
| Inner-card/subtle surface | `#FFFFFF` | `#2A394B` | `#333333` |
| Elevated surface | `#FFFFFF` | `#34465A` | `#404040` |
| Navigation/footer surface | `#E2E7EF` | `#1B2838` | `#202020` |
| Dialog/bottom-sheet surface | `#FFFFFF` | `#34465A` | `#404040` |
| Primary text | `#151E2B` | `#E8EEF6` | `#F2F2F2` |
| Secondary text | `#516278` | `#B4C4D6` | `#B4B4B4` |
| Tertiary text | `#59697F` | `#AABBD0` | `#ACACAC` |
| Border/divider | `#D5DEE9` | `#2B394B` | `#282C30` |
| Input border | `#748294` | `#7899B9` | `#858585` |
| Secondary control surface | `#E3EBF6` | `#202F46` | `#222222` |

Background (L0), card (L1), inner card (L2), and elevated overlay (L3) follow increasing luminance; Light shares white between L2 and L3 and uses borders/elevation to distinguish overlays. Inputs, tertiary actions, chips, segmented controls and destructive controls resolve their dedicated semantic roles instead of using elevated surfaces. Cards, navigation, dialogs, and sheets use their named semantic surface even when two roles currently share a value. This allows a role to evolve centrally without changing page composition.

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
| Butler Red | `#7A1E3A` / `#541127` | `#E6A4B9` / `#F0B5C8` | `#E6A4B9` | `#E6A4B9` | `#813353` / `#FFFFFF` | `#202F46` / `#E8EEF6` | `#2F1723` | `#DBE9FF` |
| Sky Blue | `#315B82` / `#1E3E5C` | `#7DB7E8` / `#8CC1FF` | `#8CC1FF` | `#6686A3` | `#1E3E5C` / `#DBE9FF` | `#202F46` / `#E8EEF6` | `#111F2B` | `#A9D5FF` |
| Green | `#246B57` / `#16483B` | `#66C7A0` / `#81D9B5` | `#8CC1FF` | `#618B7C` | `#16483B` / `#DBE9FF` | `#202F46` / `#E8EEF6` | `#10251F` | `#A0E8C8` |

#### Dark

| Accent | Brand / deep | Interactive / strong | Focus | Nav selected | Primary control | Secondary control | Selection | Review |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Butler Red | `#7A1E3A` / `#541127` | `#E6A4B9` / `#F0B5C8` | `#E6A4B9` | `#E6A4B9` | `#C76F8B` / `#000000` | `#222222` / `#F2F2F2` | `#24141A` | `#FFFFFF` |
| Sky Blue | `#315B82` / `#1E3E5C` | `#7DB7E8` / `#8CC1FF` | `#7DB7E8` | `#6686A3` | `#1E3E5C` / `#FFFFFF` | `#222222` / `#F2F2F2` | `#111F2B` | `#A9D5FF` |
| Green | `#246B57` / `#16483B` | `#66C7A0` / `#81D9B5` | `#66C7A0` | `#618B7C` | `#16483B` / `#FFFFFF` | `#222222` / `#F2F2F2` | `#10251F` | `#A0E8C8` |

### 2.4 Status, disabled, and financial roles

| Role | Light | Navy | Dark | Meaning |
| --- | --- | --- | --- | --- |
| Success | `#226D48` | `#62CD90` | `#62CD90` | Completed or healthy |
| Warning | `#805B10` | `#DFB76C` | `#D4A85B` | Attention without failure |
| Error | `#A53C45` | `#F49DA1` | `#F49DA1` | Failure, destructive, or invalid |
| Information | `#2D638F` | `#8CC1FF` | `#82B9E8` | Neutral guidance/information |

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

Operational roles include page hero 32/1.12/700, home greeting 24/1.15/700, page intro 16/1.30/400, brand 20, card title 18, compact card title 16, card subtitle 14, and metric value 24 with tabular figures. `ButlerlyHomeTypographyTokens` resolves Home sizes by mode; `DesktopPrimaryShell` applies the implemented desktop text-theme lift only inside the Wide shell: +2px for `headlineLarge`, `headlineMedium`, and `titleLarge`, and +1px for `headlineSmall`, `titleMedium`, `titleSmall`, body, and label roles. Page code must not invent another desktop scale.

| Responsive role | Compact | Medium | Wide |
| --- | --- | --- | --- |
| Home brand / greeting / description | 24 / 20 / 13 | 32 / 24 / 14 | 32 / 16 / 14; greeting is in the desktop toolbar |
| Home card title / summary label / summary amount | 18 / 14 / 20 | 18 / 14 / 24 | 18 / 14 / 24 |
| Home trend amount / comparison / chart label | 20 / 13 / 12 | 24 / 14 / 13 | 24 / 14 / 13 |
| Home category / metadata | 13 / 12 | 14 / 13 | 14 / 13 |
| Transaction title / amount | 15 / 15px | 15 / 16px | 15 / 16px |
| Transaction metadata | 13px at 17/13 | 14px at 18/14 | 14px at 18/14 |
| Transaction badge | 11px at 15/11 | 12px at 16/12 | 12px at 16/12 |

The Home values come from `ButlerlyHomeTypographyTokens`; transaction values come from `ButlerlyTransactionTypographyTokens`. Transaction geometry and anatomy adapt to compact and accessibility layouts; touch targets and semantic colors remain consistent.

All financial amounts and aligned numeric columns use tabular figures. Use locale-aware formatting; keep sign, currency symbol/code, grouping, precision, and unavailable state together. Never align with spaces.

### 3.2 Spacing and sizing

The centralized spacing scale is `0, 2, 3, 4, 6, 8, 12, 16, 24, 32, 48, 64` logical pixels in `butlerly_tokens.dart`.

| Use | Token/rule |
| --- | --- |
| Page gutter | `ButlerlySpacing.pagePadding` / `ButlerlySize.contentGutter`: exactly 12px inside the content surface; centering may add outer canvas space |
| Card-to-card spacing | `ButlerlySpacing.cardGap`: exactly 12px |
| Standard outer card padding | 16px |
| Inset transaction-card horizontal gutter | 8px |
| Transaction inner-card padding | 4px |
| Standard stacked field spacing | `ButlerlySpacing.modalItem` / `standard`: 16px; a documented dense feature composition may use `small` (12px) without redefining the standard |
| Transaction amount/currency inline gap | `ButlerlySpacing.compact`: 8px; when stacked below 280px, use 16px |
| Header action trailing spacing | `ButlerlySpacing.headerActionTrailing`: 16px; adjacent Add-to-Help visual gap: 12px |
| Section gap | 24px |
| Major structural separation | 32–64px |
| Button visual size | 32px high; 12px horizontal/4px vertical padding; text buttons at least 120px wide |
| Compact icon | 18px icon in 32px visual control, padded to a 44px target |
| Standard field | 16px horizontal/vertical content padding, 12px radius, 1px enabled border, 1.5px focus border |
| Page toolbar | 48px standard; 40px compact where the shared compact-toolbar token is used |
| Compact navigation | 56px nominal; may grow for safe area or localized labels |
| Wide rail | 188px expanded, 72px collapsed |
| Bottom sheet | 16px horizontal/bottom padding; 24px title-to-content and content-to-actions; 8px action gap; 32×4px handle with 8px vertical padding; 90% viewport maximum height |
| Desktop detail panel | 36% of available workspace width, clamped to 350–520px, separated by a 1px divider; fixed footer padding is 12px |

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

Do not add a breakpoint without approval. `effectiveButlerlyLayoutMode` and `ButlerlyResponsiveDesignTokens.of` promote a viewport to the existing Wide mode below 1024px only when all three conditions are true: width is greater than height, shortest side is at least 500 logical pixels, and width is at least 801 logical pixels. This is the approved tablet-landscape exception; it creates no fourth mode. A promoted viewport mounts `DesktopPrimaryShell`, whose rail defaults collapsed while the viewport remains below 1024px.

- The page background fills the window; card/inner-card surfaces sit on it consistently.
- Reading, settings, and editorial content is normally centered and capped at 760px.
- Wide task grids may extend to 1280px. Tables, Analysis, Review, and list/detail workspaces may use available width.
- Compact is normally single-column. Medium may use a wider column or approved two-region layout. Wide may use multi-column/list-detail composition when useful.
- Independent scrolling is permitted for persistent list/detail panes and fixed action footers; focus order and scroll ownership stay apparent. `DesktopTransactionDetailSplitView` keeps results mounted and independently scrollable while a 350–520px detail pane occupies 36% of the available workspace. `ButlerlyDesktopPanelFooter` remains fixed outside the detail scroll body.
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

#### 5.1.1 Action-control contract

`AppTheme`, `ButlerlyButtonPalette`, and `ButlerlyButtonTokens` jointly own the following mappings. Text actions use a 32px visual pill, 120px minimum visual width, 12px horizontal/4px vertical padding, centered 14px/500 button-label typography with 1.0 line height and even leading, and Flutter's padded Material target; the canonical transparent icon action exposes a 44px target around an 18px glyph. Hover, pressed, and keyboard-focus state layers come from the themed Material control and must not be replaced by page-local colors. Focus must remain visible; the current button palette does not define a second custom focus-ring token. A loading action disables repeat submission, preserves its footprint and accessible name, and substitutes progress in place without changing semantic role; **Gap:** no universal loading-button wrapper exists.

| Variant | Fill | Foreground | Border | Selected/interaction and disabled state |
| --- | --- | --- | --- | --- |
| Primary | `controlPrimary` / `ButlerlyButtonPalette.primaryFill` | `controlPrimaryText` through `ColorScheme.onPrimary` | none | Material hover/pressed/focus layers over the same semantic fill; disabled background is tertiary text at 16% Light or 24% Navy/Dark, with opaque tertiary foreground |
| Secondary | `secondaryActionSurface` | `primaryText` | `border` | Same Material state treatment; disabled mapping matches Primary |
| Tertiary | `elevatedSurface` in Navy/Dark, `subtleSurface` in Light | `primaryText` | none | `ButlerlySecondaryTextAction` is the transparent, secondary-text presentation-only variant; disabled mapping matches Primary |
| Destructive | semantic `error` at 9% Light or 20% Navy/Dark alpha-blended over card/elevated surface | `error` | `error` | Same 32px/120px pill geometry; disabled error fill at 8% and tertiary foreground; never style a non-destructive action this way |
| Compact text/icon action | `cardSurface` for `ButlerlyCompactActionButton`; transparent for `ButlerlyTransparentIconButton` | `primaryText`, or `interactive` when selected and `secondaryText` otherwise | `border` for compact outlined; none for transparent | Compact text keeps shared text-button geometry; transparent icon uses a 44×44 target and tooltip/semantic label. Existing density exceptions are `ButlerlyHeaderAddButton` at 32×32 and desktop-only `ButlerlyDesktopTableIconAction` at 24×24; they are not reusable minimum-target precedents and require keyboard/semantics plus surrounding spacing verification |
| Filter chip | palette `chipFill`; selected `selection` | `primaryText` plus icon/count/text | palette `chipBorder` | `ButlerlyFilterButton` delegates hover/pressed/focus/disabled to `FilterChip`; selected must remain textual/semantic, not color-only |
| Segmented choice | palette `segmentFill` container with `segmentBorder`; unselected option transparent | selected option `primaryFill` with the implemented contrasting label; unselected `primaryText` | one outer pill border | `ButlerlyDirectionSelector` is two-option; `ButlerlyCompactSectionSelector` is a horizontally scrolling section selector with selected semantics. Neither is a universal segmented-control API |

### 5.2 Input components

| Family | Implementation/anatomy | Variants and requirements | Status/restrictions |
| --- | --- | --- | --- |
| Text, numeric, currency fields | Theme-owned field with label, value, help/error, optional prefix/suffix; feature forms | Empty/filled/focused/error/disabled; localized parsing; error announced | Shared amount and editable currency wrappers in `butlerly_financial_input.dart`; other input policies stay feature-owned. Runtime acceptance pending #485. |
| Date selectors | Visible localized value plus picker affordance | Keyboard/touch; compact sheet vs appropriate desktop surface | `butlerly_transaction_controls.dart`, `butlerly_month_picker.dart`; never expose storage date |
| Merchant/category/payment-source selectors | Field, current value, searchable/list selection, optional clear/create | Loading/empty/error/selected/disabled; announce selection; wrap names | Shared transaction controls, issuer autocomplete, icons and feature sheets; do not duplicate master-data logic |
| Search fields | Query, search icon, clear action, results relationship | Debounced/loading/no-results; Escape/clear; label identifies searched content | Shared `ButlerlyTransactionSearchControls` for transaction search; isolate internal search input decoration from standard form-field height and padding. |
| Filter chips | Pill label, optional count/icon | Selected/unselected/focus/disabled; count textual; overflow operable | Shared filters and feature filter sheets; color alone cannot show selection |
| Checkboxes/switches | Theme-native control plus tappable label/supporting text | Checked/unchecked/indeterminate where supported, focus, disabled | Switches apply an immediate setting; checkboxes select for later action |

#### 5.2.1 Financial input presentation contract (DS-02 / #469)

Owner-approved presentation contract; initial extraction is implemented in PR
#486 for Transactions, Receipt Capture and Payment Settlements. Runtime
verification remains pending #485. Existing financial semantics and feature-specific input policies are
authoritative until a separate behavior change is approved.

- **Amount:** use themed native text/form fields, persistent localized label,
  optional caller-supplied help/error, decimal keyboard and financial typography.
  The feature owns its controller/initial value, accepted input grammar,
  validation timing, precision, sign, defaults, and submit mapping.
- **Currency:** preserve the caller's existing editable code field or selection
  control, available codes, validation, capitalization, and default policy.
  Display currency identity explicitly; do not infer or replace a recorded code.
- **Amount and currency composition:** the Transaction Editor is the reference:
  inline at available content width of at least 280 logical pixels, with an
  8px gap and 112px currency field; stack with a 16px gap below that threshold.
  Scale the 280px minimum and 112px currency width upward using the effective
  text scaler at 16 logical pixels (never below normal geometry); stack when
  insufficient. Preserve existing stacked feature compositions.
  Do not force unrelated editors to adopt a new layout.
- **Other numeric fields:** years and counts use the feature's integer policy;
  last-four identifiers are strings, preserving leading zeros, exact-length
  and type-specific optionality. Do not apply money formatting to identifiers.
- **States and interactions:** preserve required/optional, empty versus zero,
  disabled versus read-only, save-in-flight and error behavior. Keep visible
  focus, logical traversal, keyboard/paste/IME editing, localized accessible
  label and associated error/help where already supplied. A wrapper must not
  change submission timing, introduce new validation rules, or own controllers.
- **Localization and storage:** localized display is distinct from editable
  input grammar. Retain each feature's existing parsing and normalization
  path, OCR-extracted and user-corrected values, recorded precision, and exact
  saved values. No automatic rounding, filtering, separator conversion,
  currency restriction changes, or universal localized parser substitution.
  Any expanded input grammar or newly surfaced validation behavior requires
  separate explicit approval.
- **Extraction boundary:** reuse the existing theme, native fields and shared
  selectors. Evaluate amount/currency presentation wrappers first in
  Transactions, Receipt Capture and Payment Settlements, where reuse is
  demonstrated. Budget selectors, identifiers, year fields, and general Master
  Data editing retain their distinct policies. No new dependency or financial
  logic in the design system.

**Verification before extraction/merge:** characterize existing accepted and
rejected inputs and saved values (empty, zero, sign, precision, whitespace,
malformed/grouped input, optional balance, currency, OCR/paste and identifiers).
Verify EN/ZH/ES labels and actual per-feature input grammar (including Spanish
decimal comma as characterization, not a new capability), Compact/Medium/Wide,
large text, focus/keyboard, error semantics, disabled/read-only, save/reload,
and unchanged persistence. Use synthetic rendered evidence for the exact
implementation head; native accessibility remains subject to issue #439.
See the source audit in `docs/ui/ui-consistency-audit.md` and issue #469.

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

#### 5.3.1 Financial and operational component contracts

- **Transaction rows:** `ButlerlyTransactionListItem` is the canonical list/card row. Compact uses three lines: merchant/amount, category · subcategory as plain secondary text without a badge, and payment source (including its payment mark)/date. Classification and payment source align to the merchant's leading edge. Compact type is 15/15/12/12px (title/amount/metadata/badge), category icon 40px, glyph 24px, minimum height 72px. Compact row padding is 8px top and 8px bottom (except the existing first-row top inset); classification-to-payment/date spacing is 6px when classification is present. The compact row keeps a common leading and trailing edge, with a 3:2 identity/financial split for merchant/amount and payment source/date; classification uses the full content width and may wrap. Omit absent optional lines. No vertical separator follows the category icon. Canonical rows use theme-derived gradient surfaces, 12px corner radii, 6px inter-row gaps, and rounded-square gradient category icons; typography retains the centralized responsive roles. Large accessibility text reflows to a stacked layout with complete merchant, category, subcategory, payment source, date and financial amount wrapping. Medium/Wide use 15/16/14/12px and the existing 48px leading container and 72px minimum. Preserve tags, review/duplicate indicators, selection, and navigation. Desktop tables retain their separate dense layout.
- **Statement Review rows:** the existing feature composition in `review_page.dart` combines source description, sale/posting date where available, amount/currency/direction, review status, matched transaction/evidence, and explicit decision actions inside shared cards, nested cards, statuses, selectors, and button bars. Permitted states are pending, missing context, possible duplicate, confirmed, skipped/deferred, stale, incomplete, and repair-required. Compact keeps evidence and decisions in the same readable flow; Wide may use list/detail. Source evidence and repair meaning may not be hidden for density.
- **Financial metric cards:** Home and Analysis compose the current metric-card contract; there is no single generic metric-card widget. Anatomy is label, tabular amount/count, explicit period/currency context, optional comparison, and text/icon state. Variants are income, expense/spending, net, transaction count, valid zero, unavailable, loading, and error. Grid/row geometry may reflow, but labels, period, currency, and availability remain equivalent.
- **Status indicators:** `ButlerlyStatusChip` supports success, warning, error, information, neutral, and review. It uses the named semantic color at 14% fill and 65% border, pill radius, 12px horizontal/8px vertical padding, 44px minimum height, optional 16px icon, 14px semibold label, and an explicit semantics label. Status meaning always remains in text and/or icon.
- **Filter chips:** `ButlerlyFilterButton` uses the theme chip contract above; domain-specific review, status, direction, currency, category, payment-source, date, and tag filters live in `butlerly_transaction_controls.dart`. Counts and active criteria remain readable in text; narrow layouts use the existing sheet/scroll behavior rather than truncating meaning.
- **Data tables:** `ButlerlyDesktopTransactionTable` and `ButlerlyDesktopTableBody` use 12px outer/inner horizontal spacing, 16px column spacing, 32px heading/row reference heights, 7px row vertical padding, 12px header-to-rows gap, and 0.5px dividers. Numeric columns align to the logical end and use tabular figures. Payment source labels wrap rather than hiding stored card identifiers; amount-column sizing and horizontal scrolling remain unchanged. Narrow Wide workspaces horizontally scroll where required; selected rows, headers, actions, empty/loading/error states, keyboard activation, and semantics remain operable.
- **Shared selectors:** `ButlerlySelectField` and the merchant, category, subcategory, payment-source, direction, currency, status, date-range, tag, issuer, and month controls expose localized current value, optional clear/create behavior, and sheet/menu selection. States are loading, empty, selected, focused, disabled, and error as applicable. They reuse master-data/application behavior and may not create a second source of financial meaning.
- **Desktop detail panels:** `DesktopTransactionDetailSplitView` keeps the originating results mounted, separates it with a 1px semantic divider, and sizes the detail pane to 36% clamped to 350–520px. Detail body and results scroll independently; `ButlerlyDesktopPanelFooter` keeps actions fixed with 12px padding. Close returns to the retained list context; replacing the panel must not reset unrelated list state.

### 5.4 Navigation and feedback components

| Component | Source/anatomy | Variants/responsive behavior | Accessibility, localization, restrictions |
| --- | --- | --- | --- |
| Bottom navigation | `app/shell/shared/primary_bottom_navigation.dart` (`PrimaryBottomNavigation`): five labelled destinations, icon, selected frame | Compact/medium; 56px nominal and grows | Selected uses color plus frame/semantics; labels visible/localized |
| Desktop rail | `features/desktop/presentation/desktop_primary_shell.dart`: brand, destinations, collapse | Wide; 188px expanded/72px collapsed | Keyboard reachable; selected announced |
| Desktop detail panel | Header/close, independently scrolling body, fixed action footer | `butlerly_desktop_panel_footer.dart` and shared close/header | Focus enters predictably and returns on close |
| Bottom sheet | Handle/header/body/actions/safe-area container | `butlerly_modal_sheet.dart`; selection/filter/form/confirmation | Title, escape path, keyboard insets, labelled controls required |
| Dialog | Theme-owned modal title/content/actions | Flutter dialog theme and confirmation helpers | **Gap:** no universal Butlerly wrapper; prefer existing confirmation/sheet patterns |
| Toast | Brief semantic message, optional action | `butlerly_toast.dart`; success/warning/transient error/information; persistent error/details only where already approved; active Compact/Medium primary routes clear the measured floating navigation and surviving notifications reflow when route geometry changes | Not sole record of critical failure. Feature code uses the shared component; durable validation, error, recovery, and confirmation surfaces remain outside transient feedback |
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

More omits the Optional features group in device layouts and the equivalent
Operation features card in desktop mode while Assistant is unavailable.
On supported iOS and Android devices, App Lock belongs in the Privacy & data group in More. It starts Off in regular builds and remains available there after users decline the first-use offer or turn it off. Use the shared sheet, switches, and selector for the on/off setting, idle delay (1, 5, 15, or 30 minutes), and background lock. Keep Lock Butlerly now in the same group. An enrolled cold launch covers the workspace and makes one foreground system authentication request. A failed or cancelled request leaves the neutral lock screen with an explicit retry. The lock screen does not present financial content.

Show the current App Lock state in More. When device credentials are missing, explain how to configure them and retry. When foreground verification is unavailable, keep the workspace covered and offer Try again on the lock surface. A normal foreground transition needs no recovery control.

On native mobile foreground return, show the launch mark, app name, and localized tagline in the current appearance on an opaque privacy surface while the workspace reconciles. Keep the surface in place until a composited Flutter frame for that foreground attempt is available. The interactive lock screen reuses the launch page’s mark, app name, and “Your money. Your device. Your control.” tagline. It presents Unlock Butlerly below the launch branding for enrolled locked workspaces. An authorized resume returns directly to the existing screen. Use native device verification and keep a retry available when the foreground handoff cannot complete.

Offer App Lock once on the first eligible Home visit after initial setup or upgrade. Use the existing sheet to explain device verification and offer Enable App Lock and Not now. Skipping or cancelling leaves App Lock off. Users can set it up later from Privacy & data. When the backup picker crosses a lock, retain only the selection in the current process. Ask for the password and restore confirmation after unlock.
On macOS, Windows, and Linux, Home's Category Breakdown and Recent Transactions
View all actions omit the extra Material hit padding so their headers align with
Spending Trend. Wide Home on iPad and other touch platforms uses the existing
header insets for the padded hit area so the titles and card content align with
Spending Trend while both actions retain at least 44×44 logical pixels.

Budget, Rules, Financial Calendar, Backup/Restore, and Receipt Capture compose these patterns rather than defining new global patterns. Proposed improvements from rendered audits stay in `docs/ui/ui-consistency-audit.md` until approved.

### 6.1 Preserved production composition contracts

- **Compact Home monthly summary:** the heading and comparison-period subtitle align to the 12px page gutter and sit outside the metric tiles. Compact has no enclosing summary card; Medium and Wide retain the outer card. Four metrics use a two-by-two grid. The compact tile contract is 4px horizontal/bottom and 8px top padding, 4px icon-to-label spacing, zero label-to-value and value-to-comparison gaps, 18px label and 24px value boxes, and a 4px inter-tile gap. Comparison text wraps naturally at 1.1 line height rather than being scaled into one line. PR #481 aligns the production implementation with this approved contract while preserving Medium and Wide composition.
- **Home and transaction spacing:** Home uses exactly 12px page gutters and 12px card-to-card spacing from `ButlerlyGeometryTokens`. Nested record groups use `ButlerlyInsetTransactionCard` for the 8px outer-to-inner gutter and `ButlerlyTransactionInnerCard` for 4px inner padding; pages do not reproduce those values locally.
- **Responsive transaction rows:** every list/card transaction presentation uses the shared row and the Compact/Medium/Wide typography values in section 3.1. Row geometry adapts by mode; minimum touch targets, direction/category/status meaning, and semantics remain consistent. Desktop tables may use their documented dense table contract but do not redefine record semantics.
- **Analysis composition:** headings remain inside their cards. Category, subcategory, merchant, and recurring-pattern sections use shared Analysis cards, spacing, typography, localization, and responsive behavior. Derived recurring patterns never visually merge with actual totals.
- **Statement Review:** the extracted reconciliation result precedes the rows; filters show classification counts; sale and posting dates, original/normalized description, currency, amount, direction, and review status remain visible. Shared missing-context sheets may prefill base currency as an editable suggestion that takes effect only on confirmation. Confirmed card payments move through Payment Settlements with match and funding-source selection visible before save.
- **Existing interaction details:** preserve localized full dates in Add/Edit Transaction, the textual image-view action in Transaction Detail, and right-aligned Review decisions, import-restoration actions, and Create New Payment Source actions.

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

### 7.1 Presentation obligations for approved financial behavior

`PRODUCT.md` and the finance/application contracts own calculation, persistence, canonical-selection, duplicate, and reconciliation behavior. This design specification only states how their resolved results and actions remain comprehensible; it does not redefine them.

- Analysis breakdown drill-through uses the metric's authoritative evidence transaction IDs, including occurrence-only and older records. When IDs exist, route or list date defaults must not narrow the evidence set.
- A valid empty period is a measured zero/no-spending state. Insufficient currency normalization or another unavailable grouped amount uses the shared localized unavailable treatment, never zero. Unavailable breakdown rows are non-interactive until evidence exists; malformed duplicate decisions remain visible as data-quality limitations.
- Recurring patterns are detected/derived information. A next occurrence is displayed only when cadence is consistently recognized within the approved calendar-jitter window and amount evidence is stable; otherwise prediction is explicitly unavailable. Recurring predictions remain separate from actual records and totals.
- Financial Calendar selected-day summaries display the application-resolved canonical calendar expense metric and its currency-normalization availability. Presentation must not rebuild the amount by summing raw drill-through rows with potentially different currencies or directions.
- Resolving a duplicate or repairing a stale relationship invalidates materialized Analysis and Insights results before their next read, so presentation cannot retain stale totals, breakdowns, or findings.

New semantic meanings, chart palettes, or interpretations of positive/negative outcomes require owner approval.

## 8. Interaction and feedback

- **Create/Edit:** show necessary fields, preserve input across recoverable errors, and use an explicit primary action.
- **Save/Cancel:** show processing and prevent duplicate submission. Cancel/back does not silently discard material edits where the existing confirmation pattern applies.
- **Delete/Archive/Restore:** use the real lifecycle verb. Destructive actions name record/consequence and confirm when not readily reversible; archive is not delete.
- **Back/Close:** Back follows history; Close dismisses an overlay/panel. Icons have localized labels/tooltips and return focus.
- **Selection/Focus:** selected, focused, hovered, and pressed are distinct. Visible focus uses the semantic focus role.
- **Disabled:** explain a non-obvious disabled action nearby or in a tooltip; disabled never looks selected.

Use inline validation for field errors, status/banner/card feedback for persistent conditions, toast for brief completed actions and temporary failures, and error/recovery surfaces for failures requiring decisions. Success, information, warning, and transient-error toasts use semantic color plus distinct icon and localized live-region meaning; they wrap naturally, replace stale transient feedback instead of stacking, may retain an operation-owned action, and clear only the currently visible Compact/Medium primary navigation. Route-owned actions are dismissed when their route is disposed, while explicitly retained operation results use the mounted root messenger and captured immutable identifiers. An unresolved persistent actionable error keeps Details and Close available and suppresses unrelated transient toasts until explicit dismissal or owner resolution. Loading appears at the scope processed; do not block a page for a row action.

Bottom-positioned toast feedback is the global transient-notification standard. Compact centers it above the visible floating navigation and device safe area; when navigation is hidden it uses only the active page and system safe area. Medium follows the same measured navigation geometry in either orientation. Wide constrains the toast to the shared readable-width boundary and centers it within the page content area, excluding the expanded or collapsed navigation rail. Active notifications reflow when the window, responsive mode, orientation, safe-area inset, or navigation geometry changes.

Every successful user-initiated persistence operation uses one concise, localized, operation-specific result after persistence completes: create, update, delete, archive, restore/reactivate, repair, import, export, backup, and restore where those operations are supported. The editor or sheet closes before retained feedback is published when the workflow returns to another page. Failed, cancelled, and unchanged operations never publish success; batch work publishes one accurate success/partial/failure summary rather than one toast per item. Navigation, search/filter changes, background refresh, intermediate progress, and automatically persisted display preferences do not produce success toasts. Feature and application layers must not duplicate the same result or trigger notification sound from generic toast rendering.

Statement Review/reconciliation keeps evidence, suggested defaults, matching/funding-source choices, and final consequences visible before confirmation. Possible Duplicates preserves the existing Review cards, buttons, spacing, type, and semantic status treatment for canonical transaction groups and pending statement-row candidates. Statement evidence remains paired with the matched transaction and source text, with explicit Link, Create New, Skip, and Review Later actions.

Stale resolved groups reopen after duplicate-key edits and expose the localized **Clear stale duplicate relationship** repair action instead of ordinary Keep Both/Consolidate controls. Incomplete transaction-only groups expose the existing repair action rather than an unusable decision card. Repair retires only obsolete derived relationship metadata: it preserves transactions, provenance, source evidence, prior repair context, and valid overlapping groups. Stale or incomplete context remains recoverable through local backup/restore. These sentences describe the existing interaction and preservation contract; financial and persistence semantics remain authoritative in `PRODUCT.md` and implementation tests.

Backup, restore, import, export, and evidence-deletion warnings state scope, destination, overwrite/merge behavior, and recoverability using current behavior. Copy must not promise cloud storage or automatic recovery.

Successful create/update may play the existing optional local WAV at volume 0.65 on supported mobile platforms while mixing with other audio. Sound remains owned by the successful operation boundary, never by generic toast rendering, so one operation cannot produce duplicate playback. Sound failure never reverses save and critical meaning never depends on sound.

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

### 10.1 New-screen implementation gate

These requirements apply to every new function or surface, including Budget-related work:

1. Reuse production widgets first: `ButlerlyPage`, `ButlerlyHeaderAddButton`, `ButlerlySheet`/`showButlerlyBottomSheet`, shared cancel/primary/destructive actions, cards, fields, selectors, loading/empty/error states, and the active adaptive shell. Add a component only when no shared contract fits, and record/approve the gap first.
2. Use centralized tokens for field gaps, outer/inner card geometry, sheet spacing, radii, type, colors, and responsive modes. Compare against the closest production reference; do not copy isolated pixels into a feature.
3. Choose a reference pattern by purpose: Master Data for management/Add/editor flows, Add for creation-task destinations, and Analysis for spending visualization. Do not introduce floating Add actions, one-off app bars, or raw modal patterns for those purposes.
4. Preserve the same feature meaning, hierarchy, actions, validation, localization, keyboard access, and large-text behavior across Compact, Medium, and Wide. Responsive adaptation may change composition, never capability or financial meaning.
5. Before review, validate affected appearance/accent combinations and mobile/tablet/desktop compositions, compare form spacing with the reference sheet, and run the applicable formatting, analysis, widget, navigation, accessibility, persistence, and rendered checks. Green automated tests alone are not visual approval.
6. Place features intentionally: Add owns creation workflows; More owns preferences/administration; Analysis owns financial performance and insights. A duplicate navigation entry requires a distinct documented task.

Butlerly is Flutter. CSS, Tailwind, HTML previews, and external UI frameworks are not production implementation systems.

### 10.2 Previous-specification reconciliation

The V2 restructuring retains active earlier requirements at their current authoritative locations:

| Earlier contract | V2 authority |
| --- | --- |
| Compact Home summary, exact 12px gutters/card gaps, nested transaction geometry, responsive transaction type | Sections 3.1, 3.2, 5.3.1, and 6.1 |
| Analysis evidence IDs, zero/unavailable distinction, recurring prediction availability, calendar metric | Sections 7 and 7.1; financial behavior remains in `PRODUCT.md` |
| Statement Review, reconciliation, stale duplicate repair, record/evidence preservation, Analysis/Insights invalidation | Sections 6.1, 7.1, and 8; product/persistence authority remains in `PRODUCT.md` and tests |
| New-screen requirements and placement | Section 10.1 |

The old two-appearance palette, 48px shared-button visual geometry, and previous Wide rail dimensions are not restored: approved PRs #406, #327, and #407 respectively replaced them with the current Light/Navy/Dark/System palettes, 32px visual controls inside accessible targets, and the 188px/72px active rail. PR #481 resolves the Compact Home source mismatch recorded in section 6.1 without changing the retained design contract or introducing a new design decision.

UI changes require applicable token traceability, formatting/static analysis, focused tests, and rendered checks across affected appearances, accents, modes, languages, large text, keyboard/focus, and assistive technology. Follow `AGENTS.md`; never claim an untested platform/state is verified.

Documentation-only changes validate front matter/structured files, cross-references, documentation tooling, and `git diff --check`, and confirm that no runtime file, bundled asset, behavior, or app version changed.

The source audit/backlog is `docs/ui/ui-consistency-audit.md`; component traceability is `docs/ui/component-inventory.md`. These support but cannot override this specification.



## Payment-source identity

All payment sources use a shared white plate in every appearance, with original
bundled brand artwork and gold (`#946B24`) generic symbols. The canonical
geometry and per-brand insets live in `ButlerlyPaymentSourceTokens`.
All transaction rows, desktop tables, source lists, issuer selection and form
selectors use 32 × 16 logical pixels (radius 3). Venmo uses 30 logical pixels
of artwork width. Card and debit-card sources prioritize the card network. Constrained
hosts scale the entire plate proportionally rather than distorting it.
