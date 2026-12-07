# Butlerly Flutter visual verification

This procedure creates reproducible, review-only screenshots from production
Flutter widgets backed by an isolated SQLite database. It never opens a user's
Butlerly database and never requires personal financial data.

The capture harness is intentionally not a golden-test suite. It produces fresh
evidence for an affected pull request; stable shared-component goldens remain a
separate, selective regression-prevention task.

## Reproducibility boundary

The harness launches `ButlerlyApp` with the production router, themes,
localizations, application services, repositories, and SQLite implementation.
It changes only test-owned conditions:

- a temporary database and evidence directory are created and deleted for the
  run;
- the synthetic seed is versioned as `quiet-ledger-v2` and uses fixed December
  2025 and January 2026 records with names beginning with `Synthetic`;
- Compact Home's existing test clock is fixed at 2026-01-15;
- the logical viewport and text scale are set by the Flutter test binding;
- system padding/insets are normalized to zero so the requested logical
  viewport is comparable across platforms; native safe-area evidence is a
  separate supplemental capture;
- animations are disabled through the platform accessibility test value so a
  capture cannot land on a transitional frame;
- every PNG has a JSON sidecar, and the run has a `manifest.json`.

Platform rendering, Flutter engine changes, and platform fonts can legitimately
change pixels. Compare captures made on the same platform and recorded
toolchain before treating a difference as a product regression.

The harness verifies readiness before every screenshot. It first queries the
production application services for the scenario-specific financial state.
Independently, it reads localized financial values, periods, representative
transactions, review scope, and applicable accessibility semantics from the
rendered production widgets. A present widget is not sufficient: stale, zero,
unavailable, or incorrectly formatted output fails readiness when it disagrees
with the verified synthetic service state. Loading, progress, and error
surfaces are also rejected. The bounded wait reports the scenario, financial
field, expected value, and observed output on failure. It then reads the
effective viewport, responsive mode, promoted-tablet state,
theme/appearance/accent, locale, formatting locale, text scale,
accessibility-animation setting, normalized insets, and route from the mounted
application. Requested configuration, verified runtime configuration,
financial service state, and rendered application state are recorded as four
separate metadata objects. Feedback scenarios additionally verify the expected
production notification component, semantic type, action state, painted
content bounds, and Compact/Medium primary-navigation clearance. The persistent
actionable-error case verifies painted error-state bounds and the absence of a
transient toast before capture.

## Default matrix

The bounded matrix covers all nine independent appearance/accent resolutions,
all supported locales, large text, the requested widths, and the approved
tablet-landscape promotion. A focused Compact Home scenario supplements the
core matrix for Design V2 Task 2 (PR #481) without introducing another
appearance/accent resolution. It is defined in
`apps/butlerly/integration_test/support/visual_verification_scenarios.dart`.

| Scenario | Logical viewport | Layout | Appearance / accent | Locale | Text scale | State |
| --- | ---: | --- | --- | --- | ---: | --- |
| Compact Home | 320×700 | Compact | Light / Butler Red | English | 1.0 | Populated Home |
| Compact Transactions | 390×844 | Compact | Light / Sky Blue | Spanish | 1.0 | Populated list |
| Medium Analysis | 834×1112 | Medium | Light / Green | Simplified Chinese | 1.0 | January 2026 |
| Promoted Review | 834×600 | promoted Wide | Navy / Butler Red | English | 1.0 | Uncategorized review |
| Wide Transactions | 1024×768 | Wide | Navy / Sky Blue | Simplified Chinese | 1.0 | Populated list |
| Wide Transactions | 1280×800 | Wide | Navy / Green | Spanish | 1.3 | Populated list |
| Wide Review | 1440×900 | Wide | Dark / Butler Red | English | 1.0 | Uncategorized review |
| Compact Home | 390×844 | Compact | Dark / Sky Blue | Simplified Chinese | 1.3 | Populated Home |
| Compact Home (Task 2) | 390×844 | Compact | Navy / Green | Spanish | 1.0 | Populated Home |
| Wide Transactions | 1024×768 | Wide | Dark / Green | Spanish | 1.0 | Populated list |

Issue #467 / PR #482 adds a bounded feedback subset rather than multiplying every
notification across the full Cartesian matrix:

| Feedback state | Logical viewport | Layout | Appearance / accent | Locale | Text scale |
| --- | ---: | --- | --- | --- | ---: |
| Success | 320×700 | Compact | Light / Butler Red | English | 1.0 |
| Information | 390×844 | Compact | Navy / Green | Spanish | 1.0 |
| Warning | 834×1112 | Medium | Dark / Green | Simplified Chinese | 1.0 |
| Transient error | 1024×768 | Wide | Navy / Sky Blue | English | 1.0 |
| Warning with Retry | 1280×800 | Wide | Dark / Green | Spanish | 1.0 |
| Multiline transient error | 390×844 | Compact | Dark / Sky Blue | Simplified Chinese | 1.3 |
| Persistent actionable error outside toast | 1440×900 | Wide | Light / Butler Red | English | 1.0 |
| Persistent actionable toast protected from unrelated success | 1024×768 | Wide | Dark / Butler Red | English | 1.0 |

These scenarios mount the production app and routed synthetic Home state for
Compact/Medium or Transactions state for Wide, then trigger the production
`ButlerlyToast` component deterministically after page and financial readiness.
Readiness waits for the notification's keyed content to be painted on-screen;
a merely mounted Snackbar or an entrance frame cannot satisfy capture. Where
the floating Compact/Medium navigation is present, the harness also compares
the painted content bounds with the navigation bounds and fails on overlap.
The persistent case renders the production
`ButlerlyErrorState` in the shared sheet composition and verifies that no
`SnackBar` exists. The synthetic financial seed remains `quiet-ledger-v2`.

PR #482 lifecycle verification preserves the original seven-state matrix and
adds one lifecycle-focused auxiliary capture proving that an unrelated success
does not replace a persistent actionable toast or hide its Details and Close
controls. Actual Navigator push/pop widget coverage verifies that an active
Compact/Medium primary
route supplies its measured inset, a covering secondary route removes that
clearance without disposing the shell, pop restores it, and a surviving
notification is re-presented with the active geometry. Focused production-path
tests separately cover route-owned Retry disposal, retained transaction-cleanup
Retry, and persistent actionable-error priority. These behavioral checks do
not change the synthetic seed or multiply the screenshot matrix.

`System` is not a tenth resolved palette: it follows native Light or Dark and
never chooses Navy. When a change affects System resolution, add a focused
native Light/Dark check to the PR evidence rather than duplicating this fixed
matrix.

## Capture procedure

1. Start from the exact commit under review with a clean working tree, including
   no staged, unstaged, or untracked files. Run the repository setup if
   dependencies are not already available. The command rejects a dirty tree for
   authoritative evidence.
2. List targets with `flutter devices`. Use a simulator/emulator or test device;
   do not run this against a personal Butlerly data directory.
3. From the repository root, capture the full matrix on macOS:

   ```sh
   ./tool/capture_visuals.sh macos all build/visual-verification
   ```

4. To capture a single scenario on an iOS simulator, pass its device ID and
   scenario ID:

   ```sh
   ./tool/capture_visuals.sh \
     816D3809-5ED6-4D33-8921-A593DCAA012F \
     compact-390-light-blue-transactions-es
   ```

5. An optional third argument chooses an output **root**. Every invocation
   creates a new absolute run directory below that root named with the current
   12-character SHA, target, and a unique suffix. A run never reuses or clears
   earlier evidence. Without the argument, the root is
   `build/visual-verification/`. `build/` is ignored; attach the relevant fresh
   PNGs and JSON metadata to the PR/issue rather than committing a growing
   screenshot archive.

During local development only, `BUTLERLY_ALLOW_DIRTY=1` permits a dirty-tree
capture and records `sourceStatus: dirty-development`. Such output is useful for
debugging but is not PR acceptance evidence. Do not use the override for the
final capture.

The command queries the selected `flutter` executable before launch and records
both its Flutter version and its bundled Dart SDK version from the same SDK
metadata. It then runs `flutter drive` with the integration screenshot driver.
It creates a `.capture-incomplete` marker first. Only after the host driver
validates the entire run and publishes `manifest.json` does the command replace
that marker with `.capture-complete`. A failed or interrupted run remains
isolated and incomplete.

The driver rejects an empty, malformed, duplicate, unknown, missing, or
unexpected scenario selection. It also rejects duplicate capture identifiers,
invalid/truncated PNG structure or CRCs, missing metadata, unverified
application state, and PNG dimensions that do not match the verified viewport.
It records, for each capture:

- requested configuration separately from verified runtime configuration;
- logical viewport, device/capture pixel ratios, PNG dimensions, resolved
  layout, and tablet-landscape promotion;
- Flutter target platform and requested device target;
- appearance and accent;
- locale and formatting locale;
- text scale and disabled-animation state;
- normalized system-inset state;
- application route/state and synthetic seed version;
- expected and rendered feedback type, semantic status, action state, painted
  bounds, and applicable navigation-clearance result for feedback scenarios;
- independently verified financial service results and the localized financial
  values and periods actually observed in production widgets;
- full commit SHA, clean/development source status, Flutter and Dart versions,
  PNG filename, and completion status.

Flutter's `integration_test` package has no macOS native screenshot plugin, so
the SDK may print a non-fatal “integration_test plugin was not detected” warning
after a macOS run. This harness intentionally transports root-render PNGs
through the driver report instead; require the final `All tests passed` line and
the PNG/sidecar/manifest files before accepting the run.

## Run acceptance and review checklist

Accept a run as authoritative PR evidence only when all of the following hold:

- the repository was clean and every capture reports
  `sourceStatus: clean-authoritative`;
- the run directory contains `.capture-complete`, not
  `.capture-incomplete`, and `manifest.json` reports schema 2 with
  `captureCompletionStatus: complete`;
- the manifest full SHA matches the current PR head and records non-empty
  Flutter and Dart versions plus the intended platform/target;
- `requestedScenarioIds`, capture metadata identifiers, PNG filenames, and JSON
  sidecars are the same exact non-empty set, in registry order;
- every capture reports `applicationCaptureStatus: verified`, ready financial
  and rendered application state, verified runtime configuration, and complete
  capture status;
- every PNG passes structural/CRC validation and its dimensions equal the
  verified expected PNG dimensions; and
- a reviewer actually inspects the rendered PNGs. Automated readiness and
  metadata checks do not establish visual quality.

For repeatability evidence, invoke the same representative scenario twice from
the same clean commit, target, and toolchain. Preserve both unique run
directories, compare their manifests and PNGs, and record whether pixels match.
If hashes differ, inspect the images and explain any platform-rendering
difference rather than silently choosing one run.

Inspect the affected screens only, expanding the matrix when a shared token or
component changes.

- Confirm the manifest SHA matches the PR head.
- Confirm PNG dimensions match the JSON logical viewport (device pixel ratio is
  fixed to 1 for this harness).
- Review hierarchy, spacing, alignment, typography, wrapping, status meaning,
  and zero/unavailable distinctions.
- Compare Light, Navy, and Dark plus the affected independent accents.
- Check English, Simplified Chinese, Spanish, and applicable large text.
- For feedback evidence, confirm the icon and localized severity label carry
  meaning without color, actions remain readable, multiline text is not
  ellipsized, Compact/Medium notifications clear floating navigation, and the
  persistent-error capture contains no transient toast. Confirm source/widget
  evidence separately for secondary-route placement, primary-route restoration,
  and suppression of unrelated transients while a persistent error is active.
- Record the target, Flutter and Dart versions, source status, run directory,
  and repeatability result in PR validation evidence.
- Treat a source-only concern as unverified until rendered evidence establishes
  it. Treat screenshots as visual evidence, not native assistive-technology
  evidence.

For platform acceptance, supplement the matrix with native screenshots on the
affected shipped device classes. Use `xcrun simctl io <UDID> screenshot` on an
iOS/iPadOS simulator or `adb -s <serial> exec-out screencap -p` on Android when
the PR needs device-level chrome/inset evidence. Real VoiceOver/TalkBack claims
still require the native accessibility procedure tracked separately.

## Debug-only preview route evaluation

Task 1 evaluated an internal component/screen preview route and did not add one.
The integration harness already renders real routed application screens with
production services and a controllable state matrix. A second in-app registry
would duplicate constructors, require release-exclusion safeguards, and risk
drifting from production navigation before stable shared-component previews
have demonstrated that need.

Re-evaluate a small preview registry under the regression-prevention issue only
when multiple stable shared components need interactive state inspection that
the routed matrix cannot provide. Any future implementation must use existing
dependencies, be unavailable in profile/release builds, have no production
navigation entry, and include a test proving the release router cannot resolve
the preview path. Widgetbook or another dependency still requires explicit
owner approval.
