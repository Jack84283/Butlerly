# Butlerly transient-feedback inventory

Status: current implementation inventory for [Issue #467](https://github.com/Jack84283/Butlerly/issues/467) and [PR #482](https://github.com/Jack84283/Butlerly/pull/482)

This inventory records the Design V2 DS-01 source audit. It is implementation
evidence, not a second notification specification. `DESIGN.md` remains the
authority. The audit covered production Dart under `apps/butlerly/lib` and
searched for `SnackBar`, `ScaffoldMessenger`, `showSnackBar`,
`hideCurrentSnackBar`, `clearSnackBars`, `ButlerlyToast`, feature banners,
dialogs/sheets, recovery surfaces, overlays, and confirmation-sound calls.

The baseline contained 38 `showSnackBar` calls: one inside the shared
`ButlerlyToast` adapter and 37 direct feature-level calls. All 37 feature-level
calls were classified before migration. The implementation retains the single
adapter call; no production feature now calls `showSnackBar` directly.

## Direct feature-call classification

Durations in this table are the pre-migration Flutter defaults unless stated.
Shared transient feedback now defaults to five seconds. The four-second
duration is explicitly retained for retry actions whose availability was
behaviorally significant. “None” under Sound means the notification never
owned playback before or after migration.

| # | Feature | Source location / method | Trigger | Before → current component | Severity | Classification | Duration | Actions | Sound | Lifecycle | Disposition |
| ---: | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Analysis | `analysis_page.dart` `_reload` | Refresh/invalidation failure; previous content retained | raw SnackBar → `ButlerlyToast.transientError` | Error | Transient failure | 4s → 5s | None | None | Mounted Analysis route; generation checked | Migrate |
| 2 | Analysis | `analysis_page.dart` `_changePeriod` | Period load fails and prior period is restored | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted route; obsolete generations rejected | Migrate |
| 3 | Analysis | `analysis_page.dart` `_finishRecurringDecision` | Recurring-pattern decision fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted Analysis route | Migrate |
| 4 | Financial Profile | `financial_profile_page.dart` `_save` | Save fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted profile route | Migrate |
| 5 | Financial Profile | `financial_profile_page.dart` `_save` | Completed profile saved | raw SnackBar → success toast | Success | Confirmation | 4s → 5s | None | None | Non-onboarding route only | Migrate |
| 6 | Financial Profile | `financial_profile_page.dart` `_clearProfile` | Clear fails after confirmation | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted route; destructive confirmation retained | Migrate |
| 7 | Financial Profile | `financial_profile_page.dart` `_clearProfile` | Profile cleared | raw SnackBar → success toast | Success | Confirmation | 4s → 5s | None | None | Mounted profile route | Migrate |
| 8 | Financial Profile | category selector callback | Selection exceeds approved maximum | raw SnackBar → warning toast | Warning | Validation | 4s → 5s | None | None | Owning editor route | Migrate; selection remains unchanged |
| 9 | Add / CSV | `contextual_pages.dart` `_downloadTemplate` | Synthetic/template file saved or shared | raw SnackBar → success toast | Success | Confirmation | 4s → 5s | None | None | Mounted Add route | Migrate; failure sheet retained |
| 10 | Master Data | `master_data_page.dart` `_accepted` | Create/update/archive application failure | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted Master Data route | Migrate |
| 11 | Master Data | `master_data_page.dart` `_showFailure` | List-owned mutation failure | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Caller context must remain mounted | Migrate |
| 12 | Payment Sources | `payment_sources_page.dart` `_showMessage` | Card scan/parse failure or invalid last four | raw SnackBar → error/warning toast by cause | Error / Warning | Transient failure / validation | 4s → 5s | None | None | Mounted Payment Sources route | Migrate and classify |
| 13 | Payment Sources | archive callback | Archive fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Callback context checked after await | Migrate |
| 14 | Review | `review_page.dart` `_resolveDuplicate` | Duplicate resolution fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted Review route | Migrate; review item remains |
| 15 | Review | `review_page.dart` `_resolveStatementDuplicate` | Required payment source is absent | raw SnackBar → warning toast | Warning | Validation | 4s → 5s | None | None | Mounted Review route | Migrate; no financial mutation occurs |
| 16 | Review | `review_page.dart` `_resolveStatementDuplicate` | Link/create/defer/skip fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted Review route | Migrate; data-preserved meaning retained |
| 17 | Review | `review_page.dart` `_repairStatementDuplicateGroup` | Duplicate repair fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted Review route | Migrate; repair UI remains available |
| 18 | Review | `review_page.dart` `_close` | Review/reconciliation decision fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted Review route | Migrate; issue remains unresolved |
| 19 | Statement Capture | `statement_capture_page.dart` capture-list `_message` | Capture, processing, recovery, deletion and retry results | raw SnackBar helper → typed shared toast helper | Success / Info / Warning / Error | Confirmation / transient failure / recovery result | 4s; retry stays 4s | Retry where previously present | None | Retry toast is owned by the mounted capture route and dismissed on disposal; busy state cleared first | Migrate and classify; preserved evidence/recovery cards retained |
| 20 | Statement Review | `statement_capture_page.dart` review `_message` | Assessment, import, source, duplicate, settlement and retry results | raw SnackBar helper → typed shared toast helper | Info / Warning / Error | Transient failure / validation / recovery result | 4s; retry stays 4s | Retry where previously present | None | Retry toast is owned by the mounted review route and its callback checks the route context before work | Migrate and classify; reconciliation sheets and decision UI retained |
| 21 | Transactions | `transactions_page.dart` `_refresh` | Refresh fails while existing list remains | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted route; generation checked | Migrate |
| 22 | Transactions | editor save callback | Save/update fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | Success sound remains at save boundary only | Mounted editor route | Migrate; failed operation never plays success sound |
| 23 | Transactions | `_showMasterDataError` | Inline tag creation fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted editor route | Migrate |
| 24 | Transaction Detail | `_delete` | Transaction deleted but evidence cleanup remains | raw SnackBar → warning toast | Warning | Recovery message | 4s retained | Retry when pending IDs exist | None | Root messenger intentionally survives detail close | Migrate; route ownership preserved |
| 25 | Transaction Detail | `_showEvidenceCleanupFailure` | Delete/evidence cleanup fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Detail route still mounted | Migrate |
| 26 | Transaction Detail | `_retryEvidenceCleanupAfterTransaction` | Cleanup retry succeeds or remains pending | raw SnackBar → success/warning toast | Success / Warning | Recovery result | 4s retained when Retry exists | Retry while pending | None | Uses mounted root messenger after detail route closes | Migrate; legitimate retry results replace stale result |
| 27 | Transaction Evidence | `_remove` | Evidence removed from transaction but file cleanup remains | raw SnackBar → warning toast | Warning | Recovery message | 4s retained | Retry | None | Owned by the evidence route; immutable transaction/evidence IDs and service are captured, disposal removes only this toast | Migrate |
| 28 | Transaction Evidence | `_remove` | Evidence removal fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted evidence route | Migrate |
| 29 | Transaction Evidence | `_retryEvidenceRemoval` | Retry fails or succeeds | raw SnackBar → owned transient error or success toast | Error / Success | Recovery result | 4s retained while Retry exists | Retry while pending | None | Mounted evidence route; state is checked before action and after await; success refreshes evidence | Migrate |
| 30 | Transaction Evidence | `_preview` | Evidence file is missing | raw SnackBar → warning toast | Warning | Availability warning | 4s → 5s | None | None | Mounted evidence route | Migrate; no record deletion |
| 31 | Insights | `insights_page.dart` `_reload` | Refresh/invalidation fails | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted route; generation checked | Migrate |
| 32 | Insights | `insights_page.dart` `_changePeriod` | Period load fails and prior period is restored | raw SnackBar → transient error toast | Error | Transient failure | 4s → 5s | None | None | Mounted route; obsolete generations rejected | Migrate |
| 33 | Payment Settlements | list `_showMessage` | Settlement created | raw SnackBar helper → success toast | Success | Confirmation | 4s → 5s | None | None | List route after editor sheet closes | Migrate |
| 34 | Payment Settlements | detail `_showMessage` | Save/status/remove result | raw SnackBar helper → success/error toast by outcome | Success / Error | Confirmation / transient failure | 4s → 5s | None | None | Mounted detail route; destructive confirmation retained | Migrate and classify |
| 35 | Rules | list `_showMessage` | Save/toggle/delete result | raw SnackBar helper → success/error toast by outcome | Success / Error | Confirmation / transient failure | 4s → 5s | None | None | Mounted Rules route | Migrate and classify |
| 36 | Rules | editor `_save` | Required name/condition/action is missing | raw SnackBar → warning toast | Warning | Validation | 4s → 5s | None | None | Editor remains open | Migrate; draft remains unchanged |
| 37 | Rules | editor `_testRule` | Condition/action is missing | raw SnackBar → warning toast | Warning | Validation | 4s → 5s | None | None | Editor remains open | Migrate; no rule execution occurs |

## Shared component and lifecycle contract

`ButlerlyToast` now provides success, information, warning, and transient-error
variants, plus the pre-existing persistent error/details variant. All variants
use `ButlerlySemanticColors`, distinct icons, localized live-region severity
labels, natural multiline text, and replacement rather than stacking. A newer
transient result invalidates an older route-owned dismissal token. Optional
actions and durations preserve retry behavior; swipe/dismissal changes no
application state. Route-owned action handles dismiss only the notification
they created and callbacks verify their originating context before accessing
state. Results that legitimately outlive a detail route capture immutable IDs
and services, then target the retained root messenger explicitly.

Compact and Medium primary shells register their actual measured
floating-navigation inset only while their `ModalRoute` is current. A covering
secondary route removes that clearance even though the primary shell remains
mounted; pop, breakpoint, safe-area, and text-scale changes restore or update
the active inset. A notification intentionally surviving the transition is
re-presented with its remaining duration and the active geometry. Wide and
secondary routes retain Flutter's existing floating placement.

Transient notifications continue to replace obsolete or duplicate transient
results. An unresolved persistent actionable error has higher priority:
unrelated success, information, warning, and transient-error requests are
suppressed rather than queued, keeping Details and Close accessible. Explicit
Close or the matching owned handle resolves that persistent notification. A
stale owner token cannot dismiss newer feedback; dismissal never mutates
application or financial state.

The component does not play audio. Transaction create/update and Receipt
Capture keep confirmation sound ownership at their successful operation
boundaries. The More preference and enable-time preview are unchanged. Failed
operations never call those success-sound boundaries, so migration cannot
duplicate playback.

## Retained durable feedback and recovery boundaries

There are no retained direct feature-level SnackBar exceptions. The audit did
retain these non-transient surfaces because replacing them would hide required
context or change a user decision:

- inline form validation and field error text;
- `ButlerlyErrorState`, error cards, banners, loading/empty/error pages, and
  retry controls for persistent load or operation failures;
- statement evidence, duplicate, reconciliation, repair, and recovery
  interfaces;
- backup/restore, encryption/decryption, privacy/data-management details,
  retry and destructive confirmation sheets;
- confirmation dialogs/sheets for destructive actions; and
- the existing shared persistent `ButlerlyToast.error` / `ownedError` cases in
  Privacy & Data and Receipt Capture, which remain explicitly dismissible and
  expose Details rather than disappearing automatically.

No financial calculation, transaction/reconciliation decision, SQLite schema,
backup/restore operation, stored value, navigation outcome, or sound asset is
owned by this presentation migration.
