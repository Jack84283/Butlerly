# Issue #386 evidence boundary

This directory records the visual evidence boundary for the documentation-only V2 audit. Source inspection supports token/component traceability but is not rendered visual verification.

Checked-in rendered PNG anchors (not currently wired through `matchesGoldenFile`):

- [Home dark, 390×844](../../../apps/butlerly/test/app/goldens/home_dark_390x844.png)
- [Analysis empty, 390×844](../../../apps/butlerly/test/features/analysis/goldens/analysis_empty_390x844.png)

These files are historical anchors, not current V2 approval evidence and not comprehensive golden coverage. This documentation PR does not claim a new rendered inspection. Follow-up implementation work should seed deterministic local data, navigate to known routes, and capture only affected states across relevant appearances, accents, Compact/Medium/Wide modes, supported languages, text scales, keyboard/focus paths, and native accessibility targets. Never use personal financial data.

Source-confirmed findings and render-required checks are separated in `../ui-consistency-audit.md`. Do not convert a render-required row into a defect without actual inspection evidence.

The reproducible production-widget capture harness and current evidence
procedure are documented in [`../visual-verification.md`](../visual-verification.md).
Fresh captures are generated below ignored `build/visual-verification/` output;
they are attached to the affected PR/issue with their JSON metadata rather than
added here as permanent current-state screenshots.
