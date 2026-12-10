# Butlerly — UI Development and Visual Quality Guidelines

## Authority

Follow PRODUCT.md for product requirements and DESIGN.md for the authoritative UX, appearance, token, component, responsive, page-pattern, financial-visualization and interaction contracts. Use `docs/ui/component-inventory.md` only for source traceability and `docs/ui/ui-consistency-audit.md` only for the verification backlog; neither overrides DESIGN.md. Use the installed Impeccable skill as specialized design and evaluation guidance, not as a replacement for approved Butlerly decisions. Follow the authority order in AGENTS.md.

## When to use Impeccable

For user-facing UI changes, locate and read the installed Impeccable skill instructions and invoke the applicable workflow. Do not merely claim to have used it. If unavailable, report that limitation and perform the applicable checks below manually. Do not install or fetch a replacement without approval. Do not invoke it for unrelated backend, database, infrastructure or documentation work.

## Before implementation

For new screens or significant layout or interaction changes, identify the closest page-composition pattern and component-registry entries in DESIGN.md, then review the user workflow, existing production pattern and proposed change using Impeccable. Remove redundant information and unnecessary controls; prefer existing components and tokens. A registry gap is not permission to create a page-local competing component. For minor changes, skip broad design exploration and focus on the affected components.

## After implementation

Use Impeccable to review actual rendered screens or screenshots of affected states where the environment permits. Check:

- Visual hierarchy, spacing, alignment, typography and readability.
- Redundant labels, cards, controls and interactions.
- Editable, sensible input defaults from application preferences where applicable; preserve recognized and user-entered values and financial meaning.
- Consistent canvas/content backgrounds, shared components and design-system spacing tokens.
- Responsive Compact/Medium/Wide layouts, relevant Light/Navy/Dark appearances and independent accents, System behavior when affected, supported localization and accessibility.
- Interaction efficiency, error and empty states where affected, and preservation of existing financial behavior and user control.

Use [`docs/ui/visual-verification.md`](docs/ui/visual-verification.md) for the
production-widget synthetic-data capture matrix, metadata contract, and native
supplement procedure. Keep captures scoped to affected states.

Fix consequential findings within scope. Do not introduce unrelated redesigns. If rendering is unavailable, report the limitation; source inspection is not rendered visual verification.

## Validation efficiency

Review only affected screens and relevant states, expanding coverage when shared components or design tokens change. Run targeted widget and interaction tests according to AGENTS.md. Repeat only affected visual checks after corrections. Do not audit the whole app for isolated changes or duplicate equivalent full CI validation locally.

## Completion evidence

Before requesting PR review, record the Impeccable workflow used, affected screens/states inspected, consequential findings and fixes, targeted test results and any unavailable skill or rendering capabilities. Use synthetic or redacted data for screenshots; never commit personal financial data or historical screenshots to the repository. Passing automated tests does not substitute for visual review. Never claim skill execution or visual verification that did not occur.

## Shared control and visual-token contract

Use centralized appearance, typography, spacing, radius, size, opacity, elevation and motion roles for presentation. Compact transaction rows use the shared two-column layout and reflow for accessibility; do not fork per page. Shared button labels are centered, 14px/500 with 1.0 line height and even leading. Search controls isolate their internal decoration from standard form fields. Validate actual rendered alignment, long amounts, localization and text scaling; do not claim native verification from theme assertions alone. Document any component-specific visual exception and its rationale in DESIGN.md.
