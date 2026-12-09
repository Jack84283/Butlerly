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

## Second source-audit increment

Baseline: `7788ae224bd749eefd6c44830a91d82da505b2a0` (merged PR #487). Paths below relative to apps/butlerly/lib. This extends the targeted inventory, not a claim of exhaustive or rendered review.

| Area | Source evidence | Classification / disposition |
| --- | --- | --- |
| Compact Home | features/foundation/presentation/home_page.dart:973,1374,1690,2096,2238,2383,2740–2748 | Shared card headers and loading state already used. Retain 320px loading composition; not equivalent to unconstrained Wide loading. No change. |
| Wide Home | features/desktop/presentation/desktop_home_page.dart:633,714,770,922,1079,1497–1503 | Confirmed redundant private loading wrapper delegates directly to ButlerlyLoadingState with identical localized message. Replace five call sites with canonical component; preserve placement and state. |
| Analysis | features/analysis/presentation/analysis_page.dart:569,865 | Shared error state and card header in use; no demonstrated duplicate needing extraction. |
| Insights | features/insights/presentation/insights_page.dart:299–323,457–476,625 | Raw centered spinner and shared error/empty/card headers. Spinner replacement would add padding and semantics; inspect rendered loading state before changing. |
| Search | features/foundation/presentation/search_page.dart:507,578–615 | Shared transaction search controls reused by dedicated Search; locked evidence criteria and retry routing are distinct. Preserve. |
| Help | features/help/presentation/help_faq_page.dart:120–164 | TextField with search/clear, draft/committed query and catalog retry. Not equivalent to transaction search; preserve behavior. Loading indicators are separate catalog/debounce states. |
| More / privacy | features/foundation/presentation/settings_page.dart:342; privacy_data_page.dart:1191,1250,1365 | Existing protection banner and shared loading states; preserve recovery and security boundaries. |
| Tools / Rules | features/tools/presentation/tools_page.dart:234; rules_page.dart:331–368,483,1428 | Existing desktop action cards, state views and panel footers; no demonstrated duplicate requiring new API. |
| Statement Capture | features/foundation/presentation/statement_capture_page.dart:1293,3150 | Shared loading state and desktop footer in use; preserve import and reconciliation state ownership. |
| Legal | features/foundation/presentation/legal_licenses_page.dart:212,357 | Existing shared loading state. No change. |

### Second focused correction

Remove the Wide Home pass-through loading widget only. All five replacement sites retain the same localized homeLoading message and canonical ButlerlyLoadingState behavior. Compact Home keeps its distinct fixed-height composition. No new design contract, dependency, financial logic, asynchronous state or persistence change. Existing Home loading regression and current-head CI are required; actual rendered parity remains unverified.

### Next review candidates

Settlement status Chip vs shared semantic status chip, Insights/Review/Help raw loading states, documented button target exceptions and Desktop Home presentation identities remain inspection or owner-decision candidates. No source-only claim of a usability defect. Remaining route/state coverage and rendered evidence are incomplete; keep #470 open. Coordinate with #471/#473, rather than forcing common abstractions across different workflows.

## Combined #487/#488 acceptance handoff

Issue #470 is closed in GitHub as of 2026-12-09 01:11 UTC; this status does not establish completed rendered acceptance. The two focused refactors cover ten transaction card-header call sites and five Wide Home loading-state call sites. PR #487 merged with CI #4894 (1,563 Flutter tests); #488 must pass its own exact-head CI before merging. Source equivalence is not rendered evidence.

The following outstanding requirements are assigned to existing open follow-up issues rather than additional speculative component abstractions. Each follow-up must retain the original acceptance criteria; no new appearance or behavior decision is implied.

| ID | Receiving issue | Required evidence / completion condition |
| --- | --- | --- |
| SC-01 | #471 | Inspect synthetic Compact/Medium/Wide transaction editor/detail/evidence headers and Wide Home summary, trend, recent transactions, action center and insights loading-to-loaded/error states. Compare against approved design rules; record actual clean-head screenshot/manifest, source locations and classification. No screenshot parity claim without inspection. |
| SC-02 | #471 | Finish route/state inventory for all nine #470 families across the approved page sequence, including Add/Receipt, Financial Profile/Calendar, Master Data, Budget, Backup/Restore and contextual surfaces. Review Insights/Review/Help loading and recovery states; retain distinct workflows and classify each result as confirmed design violation, confirmed usability defect, proposal or no change. Record concrete source references and screenshot evidence. |
| SC-03 | #471 → #472 | Inspect Payment Settlement open/reconciled/needs-review compact native Chip versus shared semantic status chip; assess label/icon meaning, density and large-text layout. Inspect Desktop Home presentation identity candidates from #468. Submit explicit mappings or retain-as-is alternatives to owner under #472. No palette/density/financial status changes without approval and a focused issue/PR. |
| SC-04 | #473 | Verify applicable accessible targets, focus, keyboard and labels, including 32px header Add and 24px desktop-only table actions documented as density exceptions; distinguish visual size from hit target. Preserve 32px standard visual button geometry. Check EN/ZH/ES, large text, non-color status and loading live-region semantics; actual native platform evidence coordinated with #439. |

GitHub handoff comments on #471, #472 and #473 are the tracked outstanding work. The #470 closure is not represented as full verification. No rendered screenshot, manual accessibility inspection or independent review was performed in these two source-refactor increments. Do not claim #470 acceptance complete unless the receiving issues supply the evidence or owner explicitly accepts remaining limitations.
