# DS shared component audit — #470

Source baseline: `dfcb7aa6567148fadda1bd3db104b385ae68ef77` (merged PR #486). Authority: DESIGN.md sections 3, 5 and 8; component-inventory.md. This is a targeted source audit, not a repository-wide or rendered audit. Line numbers below refer to that baseline; paths relative to apps/butlerly/lib.

| Family | Evidence | Classification and disposition |
| --- | --- | --- |
| Buttons | design_system/components/butlerly_components.dart:416–494, 966–1055; features/foundation/presentation/review_page.dart:1706–1736 | Shared button bar and Material theme already own geometry. Review duplicate actions repeat standard size; no demonstrated defect, defer removing redundant overrides until tooltip/wrap behavior verified. Preserve 32px visual height and applicable padded target. Header Add 32px and desktop table action 24px are documented density exceptions, not new touch-target precedents. |
| Cards/headers | features/foundation/presentation/transactions_page.dart:1571–1592 and 2791–2812; design_system/components/butlerly_components.dart:284–370 | Confirmed identical private header implementations (icon/color/type/gap/wrapping). Consolidate into one feature-private header, preserving all ten call sites and exact behavior. Existing general ButlerlyCardHeader has a different title/action layout; do not force it into this pattern. |
| Segmented controls | design_system/components/butlerly_compact_section_selector.dart:9–108; features/foundation/presentation/review_page.dart:659; master_data_page.dart:326 | Existing shared section selector has demonstrated reuse. Direction selector is a separate domain contract. No universal abstraction authorized; no change. |
| Selectors | design_system/components/butlerly_transaction_controls.dart; features/foundation/presentation/master_data_page.dart:250–279 | Existing domain selectors and shared sheets preserve identity/clear/create policies. No change without a demonstrated duplicate contract. |
| Search and filters | design_system/components/butlerly_transaction_controls.dart:20–152; features/foundation/presentation/transactions_page.dart:388–400,467–470 | Canonical transaction search/filter controls already adapt at narrow widths. Do not turn this domain-specific control into generic search without evidence of equivalent consumers. Broader search inventory pending. |
| Overlays | design_system/components/butlerly_modal_sheet.dart:23–123,290–354; features/foundation/presentation/payment_sources_page.dart:282,338; master_data_page.dart:153,250,279 | Shared sheets, selection and confirmation helpers in use. No universal dialog extraction justified by this sample. |
| Status | features/tools/presentation/payment_settlements_page.dart:1660–1687; design_system/components/butlerly_components.dart:825–883 | Settlement status uses a compact native Chip with localized label/icon; shared status chip has distinct semantic color and 44px minimum. Candidate for owner classification/visual review, not interchangeable without checking density and financial meaning. Preserve current presentation. |
| Detail panels | features/foundation/presentation/transactions_page.dart:654–678,1131,1859; features/tools/presentation/payment_settlements_page.dart:619–649; features/budgets/presentation/budgets_page.dart:365 | Existing shared panel footer used across domains. Do not change split-view route ownership or focus policy under duplication cleanup. |
| Loading/empty/error | design_system/components/butlerly_components.dart:1976–2096; features/foundation/presentation/review_page.dart:420–441,677–690; transactions_page.dart:426–439; payment_settlements_page.dart:190–205 | Shared state family already broadly used. Review's inline editor-loading spinner/data-preserved fallback has different footprint and recovery context; candidate for inspection, not a confirmed violation. No replacement without checking state behavior. |

## First focused correction

Consolidate the identical transaction editor/detail card header into a single private widget within transactions_page.dart. The two original bodies are identical after renaming the class; the shared implementation retains the 22px icon, existing icon color function, compact gap, expanded localized title and bold titleMedium style. No public API, dependency, palette, behavior, data or layout change is intended. This is a local refactor of demonstrated multi-use code, not a new design contract.

## Acceptance and remaining work

- Run current-head CI and existing transaction editor/detail tests; inspect affected synthetic Compact and Wide editor/detail screenshots before claiming visual parity.
- Review remaining sampled candidates with actual rendered evidence under #471 and accessibility #473, including documented target exceptions. Native platform evidence remains separate under #439.
- Continue the source inventory across remaining pages and families; distinguish confirmed violations, usability defects, proposals and no-change cases. No usability defect asserted from source alone.
- Owner approval required before any new component contract or change to settlement status classification/density or Desktop Home presentation colors (deferred #468).
- This first correction does not complete #470. No rendered evidence, local Flutter execution or Impeccable inspection is claimed.
