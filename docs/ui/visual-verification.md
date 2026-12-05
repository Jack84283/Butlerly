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
- the synthetic seed is versioned as `quiet-ledger-v1` and uses fixed January
  2026 records with names beginning with `Synthetic`;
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

## Default matrix

The bounded matrix covers all nine independent appearance/accent resolutions,
all supported locales, large text, the requested widths, and the approved
tablet-landscape promotion. It is defined in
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
| Wide Transactions | 1024×768 | Wide | Dark / Green | Spanish | 1.0 | Populated list |

`System` is not a tenth resolved palette: it follows native Light or Dark and
never chooses Navy. When a change affects System resolution, add a focused
native Light/Dark check to the PR evidence rather than duplicating this fixed
matrix.

## Capture procedure

1. Start from the exact commit under review with a clean working tree. Run the
   repository setup if dependencies are not already available.
2. List targets with `flutter devices`. Use a simulator/emulator or test device;
   do not run this against a personal Butlerly data directory.
3. From the repository root, capture the full matrix on macOS:

   ```sh
   ./tool/capture_visuals.sh macos all
   ```

4. To capture a single scenario on an iOS simulator, pass its device ID and
   scenario ID:

   ```sh
   ./tool/capture_visuals.sh \
     816D3809-5ED6-4D33-8921-A593DCAA012F \
     compact-390-light-blue-transactions-es
   ```

5. An optional third argument chooses the output directory. Otherwise evidence
   is written below `build/visual-verification/<12-character SHA>/<device>/`.
   `build/` is ignored; attach the relevant fresh PNGs and JSON metadata to the
   PR/issue rather than committing a growing screenshot archive.

The command runs `flutter drive` with the integration screenshot driver. The
driver rejects non-PNG results and records, for each capture:

- viewport and resolved layout;
- Flutter target platform and requested device target;
- appearance and accent;
- locale and formatting locale;
- text scale and disabled-animation state;
- normalized system-inset state;
- application route/state and synthetic seed version;
- full commit SHA and PNG filename.

Flutter's `integration_test` package has no macOS native screenshot plugin, so
the SDK may print a non-fatal “integration_test plugin was not detected” warning
after a macOS run. This harness intentionally transports root-render PNGs
through the driver report instead; require the final `All tests passed` line and
the PNG/sidecar/manifest files before accepting the run.

## Review checklist

Inspect the affected screens only, expanding the matrix when a shared token or
component changes.

- Confirm the manifest SHA matches the PR head.
- Confirm PNG dimensions match the JSON logical viewport (device pixel ratio is
  fixed to 1 for this harness).
- Review hierarchy, spacing, alignment, typography, wrapping, status meaning,
  and zero/unavailable distinctions.
- Compare Light, Navy, and Dark plus the affected independent accents.
- Check English, Simplified Chinese, Spanish, and applicable large text.
- Record the target and Flutter version in PR validation evidence.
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
