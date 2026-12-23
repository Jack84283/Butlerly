# Butlerly agent guide

## Authority order

When requirements conflict, use this precedence:

1. Butlerly Company Constitution
2. User Bill of Rights
3. Version 1 MVP definition
4. Product requirements
5. Architecture documents and accepted ADRs
6. UX specifications and design system
7. Engineering standards
8. Implementation specifications
9. Individual task instructions

Stop and request human review for a material conflict; do not silently choose a lower-level instruction.

## App versioning

- Every PR that changes application code, UI, behavior, bundled runtime assets, or other shipped application content must increase the displayed app version to `1.0.<PR number>`, including minor fixes. After GitHub assigns the PR number, update `apps/butlerly/pubspec.yaml` on the same PR branch and commit and push the change before requesting independent review or merge. Do not duplicate the PR number in a `+build` suffix.
- Documentation-only or repository-tooling-only PRs that do not change shipped application content do not require an app version bump. If the assigned PR number would not increase the version already on `main`, stop and resolve the release ordering before merge.
- Verify the manifest version against the actual PR number on the current head before the CI/review handoff and after rebasing or resolving conflicts. For a version-only correction, verify the manifest and diff locally; rely on required current-head CI rather than rerunning the full local suite.
- Legal & Licenses displays the version from `pubspec.yaml`, e.g. `1.0.425`.
- iOS and Android native build identifiers are separate from the displayed app version. For distributed builds, assign an increasing numeric build identifier using the appropriate release-build argument (for Flutter, `--build-number`) or release pipeline configuration. Do not rely on the pubspec default for consecutive store submissions, and resolve out-of-order releases before publishing.

## Core constraints

- Keep core operation local-first, offline-capable, and account-free.
- Treat SQLite on the user device as the Version 1 system of record.
- Keep AI optional, assistive, and behind provider abstractions.
- Keep domain logic independent of Flutter, SQLite, provider SDKs, and operating-system APIs.
- Put presentation, application, domain, and infrastructure responsibilities in their proper layers.
- Do not add future Life OS modules or speculative platform systems.
- Never commit secrets or personal user data.

## Authoritative implementation sources

Google Drive may contain working drafts, but only current approved product, design and engineering decisions belong in active repository documentation. `AGENTS.md`, `PRODUCT.md`, and `DESIGN.md` describe the current requirements; task issues reference the approved version of these files at implementation time.

Approved requirements are pinned by a reviewed commit SHA and GitHub issue references. Do not maintain duplicated snapshots or obsolete documentation in the working tree.

Do not implement documents marked Draft, Proposed, Superseded, or Pending Decision. When repository documents conflict, follow the authority order above and report material conflicts.

## UI development

For any task that introduces or modifies user-facing UI, read and follow [UI_GUIDELINES.md](UI_GUIDELINES.md) before implementation and use the installed Impeccable skill as directed there. Complete the applicable visual quality checks before requesting PR review. For non-UI tasks, do not load UI-specific instructions or invoke Impeccable unnecessarily.

## Task completion contract

For a `codex-ready` issue:

1. Synchronize with latest main and create or reuse a task branch.
2. Read applicable authoritative sources and map acceptance criteria to implementation and tests.
3. Inspect affected dependencies and persisted compatibility where relevant.
4. Implement all in-scope work and run impact-based local validation below.
5. Review the final diff and fix consequential defects; repeat only affected checks.
6. Commit and push; create or update the PR with scope, test evidence and limitations.
7. For application-changing PRs, set and verify `apps/butlerly/pubspec.yaml` to `1.0.<PR number>` after PR creation; push the version update before the CI/review handoff.
8. Record the PR URL, current head SHA, local validation results and any known blockers. Take at most one immediate, non-blocking CI status snapshot if available.
9. End the turn after the push and handoff. Do not wait for CI, poll GitHub, or wait for independent review.
10. Resume CI diagnosis, repairs or review findings only in a separately requested, bounded follow-up turn on the same branch.

Fix consequential defects discovered during the in-scope implementation and local validation before handoff where practical. If a defect remains unresolved, report it as a merge blocker; never claim the PR is ready to merge. Stop for material ambiguity affecting financial meaning, persisted compatibility, privacy, security or destructive behavior, genuine external blockers, or when the bounded execution limits below are reached.

## Impact-based local testing and review

Choose validation by functional impact and dependencies, not the number of edited files.

- For isolated UI, spacing, labels, localization or documentation changes, run relevant widget or documentation checks, applicable formatting and static analysis. Do not run unrelated package suites or platform builds.
- For application behavior, run affected application, widget and integration tests, including regression coverage for changed defaults and error paths.
- For shared components, trace callers and downstream consumers and expand testing to affected packages.
- For high-risk changes (financial calculations, transaction lifecycle, reconciliation, duplicate prevention, persistence, migrations, backup/restore, security, privacy or shared architecture), run comprehensive affected regression and production-path tests. Use full local validation when impact cannot be bounded, equivalent CI coverage is unavailable, or release preparation requires it.
- Use existing validation commands and targeted test entry points. Do not weaken tests, CI workflows or required checks.
- After a correction, rerun only checks affected by the correction unless broader impact warrants more. Reuse passing evidence for unchanged scope; never represent earlier results as current-head CI.
- Perform one proportionate final self-review of requirements, production integration, architecture, edge cases and regressions. For high-risk or complex work, perform additional focused review or a fresh independent pre-PR review when warranted. Do not mandate multiple complete review cycles or separate reviewer contexts for routine changes.
- Fix every actionable consequential finding and add regression coverage where appropriate. Passing tests alone do not establish correctness.
- Before pushing, run applicable formatting, static analysis, targeted tests and `git diff --check`; ensure no unintended generated or test-induced changes. Record tool versions when relevant to reproducibility.
- Report changed scope, affected dependencies, executed checks and results, omitted checks and justification, and any blockers. Never claim full validation from targeted tests.

## CI and release validation

GitHub CI is the mandatory comprehensive automated regression gate before merge. Do not routinely duplicate equivalent full CI validation locally, including on PR review iterations. Run `./tool/validate.sh` in full locally only when justified by risk, unavailable equivalent CI coverage, release preparation or an explicit task requirement. Run platform-specific checks locally when affected and not equivalently covered in CI, if the toolchain permits; disclose unavailable checks.

Before production release, perform comprehensive automated validation and applicable manual desktop/mobile platform acceptance, including checks skipped by CI. The independent post-PR ChatGPT review remains mandatory on the current head.

## Bounded Codex execution and CI handoff

This policy applies to all Codex implementation, CI repair, and review-fix turns, including release preparation. It separates active agent work from asynchronous GitHub Actions and independent review. It replaces any instruction to keep an agent running until CI or review passes. Release quality and merge gates remain mandatory.

### Per-turn execution limits

- Implement only the requested scope, run impact-based local validation, perform a proportionate self-review, commit and push, and then stop.
- Prefer targeted checks over repeated full suites. Do not repeat an unchanged failing command without a reason supported by evidence. For a persistent local failure, make at most one focused repair attempt per failing check and rerun the affected check once; report any remaining failure rather than starting an unbounded investigation. If the scope is inherently larger, split the work and ask the owner to authorize the next bounded task.
- After the final push, do not sleep, wait, repeatedly poll CI, stream remote logs, automatically rerun workflows, or automatically fix and push additional commits in response to asynchronous results. If readily available, one immediate CI status snapshot is permitted; otherwise report CI as pending or unverified.
- Do not keep a turn active waiting for an independent review or continuously check for review comments. No background monitoring, scheduled continuation, or agent delegation may be used to bypass these limits.
- Do not assume access to remaining token allowance. Stop promptly when no actionable in-scope work remains, or when the work would require repeated investigation. Additional CI monitoring or repair cycles require an explicit new request from the owner.

### Handoff and follow-up

Report the PR link, current head SHA, changed scope, executed local checks and their results, omitted checks and justification, known failures and blockers, and CI/review status (including pending or unverified). Mark the implementation handoff complete when the requested changes are pushed; distinguish this from merge readiness. If implementation is incomplete, say so and describe the next focused action.

When the owner requests investigation of a failed CI job, inspect the current-head failing job, step and logs. Classify the failure as an implementation/repository defect, transient infrastructure failure, or material decision/blocker. Repair only the requested in-scope root cause, add applicable regression coverage, run affected local checks, and push to the same PR branch. Stop after that push. If a failure needs a runner retry rather than a code correction, explain the evidence; rerun at most once only when explicitly requested. Do not monitor the rerun.

Pending, missing, skipped (when required to run), failed or cancelled required checks block merge readiness. Earlier-head checks are not current-head evidence. Do not weaken checks or tests to obtain green CI.

## Mandatory independent post-PR review gate

Green current-head CI and independent ChatGPT approval remain mandatory before merge. The owner coordinates the asynchronous handoff. Neither Codex nor the reviewer should remain active while waiting for the other.

### Requesting review

When current-head CI is confirmed green during an explicitly requested review/handoff turn or an immediate status snapshot, post a concise top-level PR comment with this state label:

`READY FOR INDEPENDENT CHATGPT REVIEW`

Include the current PR head SHA, confirmation that all required checks ran and passed on that head, implementation scope, issue and validation references, any P3-only deferred cleanup, and whether any known P1/P2 issue remains. Do not post the ready label while any merge blocker remains. If CI is pending or unverified, report the handoff status without the ready label and end the turn. A ready comment is not approval.

### Accepted independent review outcomes

The independent ChatGPT reviewer should record one of these top-level PR outcomes:

`INDEPENDENT REVIEW: APPROVED FOR MERGE`

or

`INDEPENDENT REVIEW: CHANGES REQUIRED`

Approval must identify the reviewed head SHA and confirm that no consequential finding remains and current-head CI is green. Changes required must identify actionable findings, their severity, and the supporting evidence or file paths.

When the owner requests review fixes, address the requested actionable in-scope findings on the same PR branch, add relevant regression coverage, rerun affected local checks, and push. Report any unresolved findings as blockers and stop. Do not automatically restart CI monitoring or request another review while checks are pending.

Every subsequent push invalidates prior approval. Required checks and independent approval must apply to the same current head.

## Merge readiness and release completion

A Codex implementation turn can end with CI or independent review pending, but the PR is not ready to merge until all of the following are true on the current head:

- all required GitHub checks have run and passed;
- no known actionable P1/P2 finding or other material blocker remains;
- the PR contains impact-based validation and self-review evidence, plus fresh pre-PR review evidence when performed;
- the standardized review handoff has been posted following current-head green CI;
- independent review explicitly approved the same head.

Only the human owner performs the final merge unless explicitly instructed otherwise. Production release still requires comprehensive automated validation and applicable manual platform acceptance; agent time limits do not waive release acceptance criteria.

## Clarification protocol

When blocked:

1. Continue all unaffected work.
2. Add a structured question to the issue.
3. Identify the conflicting sources.
4. List the available choices and consequences.
5. Recommend one choice.
6. Apply the `needs-decision` label.
7. Do not silently choose a financial or migration meaning.

## Code Review Rules

### Rule immutability

- Flag bundled definitions changed without a rule-version increment.
- Require upgrade tests when an installed rule definition changes.
- Preserve historical versions referenced by findings.

### Merchant classification

- Preserve the domain rule `Merchant → Subcategory → Category`: each merchant has one deterministic built-in default classification.
- Keep broad merchant identities when adding specific service/business-context variants. For example, adding `Costco Gas` must not replace or repurpose `Costco`.
- Prefer the most specific merchant identity supported by source evidence; otherwise fall back to the broad merchant. Never infer a specific variant without supporting descriptor, receipt, OCR, import, or user evidence.
- Treat formatting/store-number variations as aliases or normalization inputs, not new merchants, unless the variation represents a materially different and stable financial context.
- Built-in defaults remain user-overridable. Prefer broad-but-correct classification over precise-but-guessed classification.
- Do not rely on `INSERT OR IGNORE` to change existing built-in merchant meaning on installed databases. Changes to an existing built-in merchant's name, status, category, or subcategory require an explicit catalog upgrade/migration path and production-path migration tests.
- See the consolidated Merchant Classification Contract below.

### Financial periods

- Primary and baseline calculations must use independently resolved windows.
- Use `transaction_date` and the persisted financial IANA timezone.
- Do not silently fall back from unsupported period types.

### Derived findings

- Recalculation must not reset acknowledged or dismissed lifecycle.
- Deleting derived results must never delete financial records.

### Declarative behavior

- Flag rule-ID-specific production branches.
- Parsed and SQLite-reconstructed definitions must behave identically.
- Unsupported YAML semantics must fail validation rather than be ignored.

### Test quality

- Require production-path tests for persistence and migration behavior.
- Manually constructed engine fixtures do not replace repository integration tests.

## Required verification

Follow the impact-based local testing policy above. Run applicable formatting, static analysis and relevant tests; build affected targets locally when equivalent CI coverage is unavailable and the toolchain permits it. Report omitted or unavailable checks and the reason.


## Consolidated repository documentation rules

### Implementation documentation policy

Keep only current approved guidance in `AGENTS.md`, `PRODUCT.md`, `DESIGN.md`, and the conditionally loaded `UI_GUIDELINES.md`. Development tasks link the relevant approved commit and issue acceptance criteria. Working drafts may be maintained externally but are not implementation authority. When requirements change, revise the affected current guide and update the linked issue; Git history provides traceability. Do not recreate historical snapshot directories or retain obsolete milestone documentation.

### Merchant Classification Contract

Status: Active Butlerly domain/engineering contract

## Purpose

Keep merchant-driven transaction classification simple, deterministic, and scalable while allowing explicit service or business-context variants such as Costco Gas or AT&T Wireless.

## Core classification rule

Butlerly uses one default financial classification per merchant:

**Merchant → Subcategory → Category**

A merchant record does not own multiple simultaneous category mappings. A transaction may still be corrected by the user, but the built-in merchant default remains singular and deterministic.

## Broad merchants remain valid

Broad merchants such as AT&T, Safeway, Costco, CVS, Walmart, Amazon, and Target remain valid merchant identities and must not be replaced merely because more specific variants are introduced.

When only the broad merchant can be identified, Butlerly uses that merchant's broad default classification.

## Specific merchant variants

Create a separate built-in merchant identity when the transaction descriptor represents a materially different and stable financial context with a predictable classification.

Examples:

- AT&T Internet → Utilities → Internet
- AT&T Wireless → Utilities → Mobile Phone
- Safeway Pharmacy → Health → Pharmacy & Prescriptions
- CVS Pharmacy → Health → Pharmacy & Prescriptions
- Costco Pharmacy → Health → Pharmacy & Prescriptions
- Costco Gas → Transportation → Fuel
- Walmart Pharmacy → Health → Pharmacy & Prescriptions

Do not create merchant variants solely for store numbers, locations, terminal identifiers, or inconsequential descriptor formatting.

Examples that should normalize to the same merchant rather than become separate merchants:

- Costco #1234
- COSTCO WHSE 1234
- Costco Wholesale Store 1234

## Matching precedence

When transaction evidence supports more than one merchant identity, use the most specific reliable identity:

1. Specific merchant variant
2. Broad merchant
3. Uncategorized / unresolved merchant

Examples:

- COSTCO GAS #0123 → Costco Gas → Fuel → Transportation
- COSTCO PHARMACY #0123 → Costco Pharmacy → Pharmacy & Prescriptions → Health
- COSTCO WHSE #0123 → Costco → its broad default classification

Specificity must come from source evidence. Butlerly must not invent a specific merchant variant when the descriptor, receipt, or user input does not support it.

## Descriptor aliases and normalization

A merchant identity may have multiple raw statement, receipt, or OCR descriptors. Those strings are aliases or normalized matches, not additional merchant records unless their financial meaning is materially different.

Conceptual pipeline:

**Raw descriptor → normalized merchant identity → subcategory → category**

Examples:

- AT T WIRELESS / ATT MOBILITY → AT&T Wireless
- COSTCO GAS #0123 → Costco Gas
- SAFEWAY PHARMACY 1234 → Safeway Pharmacy

Alias/descriptor matching may be implemented separately from the merchant table. It must preserve the single-default-classification rule above.

## User control

Built-in merchant classifications are defaults, not immutable truth.

- Users may change the merchant or category on a transaction.
- User-created merchants remain supported.
- Butlerly must not silently overwrite user-created master data.
- Broad-but-correct is preferred over precise-but-guessed.

## Built-in catalog ownership and upgrades

The packaged database catalog remains the runtime source of truth for Butlerly-owned built-in merchant records.

Adding a new merchant row is compatible with idempotent seeding. However, changing an existing built-in merchant's name, status, category, or subcategory must not rely on `INSERT OR IGNORE` to update already-installed databases.

Any future change to an existing built-in merchant must use an explicit catalog upgrade or database migration path with production-path migration tests.

## Non-goals

This contract does not introduce:

- many-to-many merchant/category mappings;
- split transactions;
- automatic allocation of one transaction across multiple categories;
- merchant identities for every physical store location;
- a requirement to enumerate every restaurant or small business in the seed catalog.

Long-tail merchants should be learned or created from user data when encountered.

## Current-state documentation hygiene

- Do not retain historical design PDFs, old UI screenshots, completed milestone reports, or superseded specifications in the active repository.
- Document each accepted UI redesign in `DESIGN.md` and update `PRODUCT.md` if user-visible workflows or requirements change.
- Keep design decisions separate from implementation status; verify code, tokens, tests, and screenshots before describing a decision as implemented.
- Remove superseded assets and references in the same change that replaces a design; keep needed audit history in Git commits, not additional current documentation files.
- Preserve operational README files, legal assets, and CI automation inputs while those files are used.

## Shared control and visual-token contract

Use centralized appearance, typography, spacing, radius, size, opacity, elevation and motion roles for presentation. Compact transaction rows use the shared two-column layout and reflow for accessibility; do not fork per page. Shared button labels are centered, 14px/500 with 1.0 line height and even leading. Search controls isolate their internal decoration from standard form fields. Validate actual rendered alignment, long amounts, localization and text scaling; do not claim native verification from theme assertions alone. Document any component-specific visual exception and its rationale in DESIGN.md.
