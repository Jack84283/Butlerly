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
8. Monitor required current-head GitHub checks and repair failures on the same branch.
9. Once CI is green, post the standardized independent ChatGPT review handoff and wait for the outcome.
10. Address actionable findings, run affected local checks, push and repeat the CI/review gate until approved on the current head.

Do not stop with known consequential defects. Stop for material ambiguity affecting financial meaning, persisted compatibility, privacy, security or destructive behavior, or genuine external blockers.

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

## Mandatory post-PR CI repair loop

Creating or updating a pull request does not complete a Codex implementation task. Codex owns the PR through required-check completion and independent review approval.

After every push to an implementation PR branch, Codex must:

1. Monitor the PR until all required GitHub checks for the new head commit reach a terminal state. Do not rely on stale checks from an earlier commit.
2. Confirm that every required check actually ran. A missing expected check, missing check suite, or workflow that failed to start is itself an item to diagnose when it is caused by the PR or repository configuration.
3. If all required checks pass, record the green CI state on the PR/issue and proceed to the independent post-PR review gate below.
4. If any required check fails, inspect the failing job, step, and logs before stopping.
5. Classify the failure as one of:
   - **in-scope implementation/repository failure** — code, tests, formatting, generated files, dependency configuration, workflow configuration, platform build, validation script, or another defect introduced/exposed by the PR;
   - **transient CI/infrastructure failure** — runner outage, service outage, rate limit, temporary network failure, or another failure not caused by repository content;
   - **material decision/blocker** — requires a human product/architecture/security decision or credentials/permissions Codex cannot obtain.
6. For every in-scope implementation/repository failure, fix the root cause on the **same PR branch**, add or improve regression coverage when appropriate, rerun the relevant local validation/self-review, push the correction, and return to step 1.
7. For a likely transient CI/infrastructure failure, retry the failed job/run when permitted. If the same failure repeats and appears repository-related, treat it as an in-scope failure and repair it rather than repeatedly rerunning unchanged code.
8. Do not declare the PR ready, do not stop merely because a PR exists, and do not ask the human owner to initiate ordinary CI repair while any required in-scope check is red.
9. Continue the repair loop until **all required checks pass on the current PR head**.
10. Stop before green CI only when a genuine material decision, external infrastructure outage, or unavailable credential/permission prevents further progress. Report the exact blocker, evidence, and required human action.

## Mandatory independent post-PR review gate

Green CI is necessary but not sufficient for merge readiness. After current-head CI is green, Codex must request an independent ChatGPT review on the PR and must not consider the task complete until that review produces an explicit merge outcome.

### Requesting review

When CI is green, Codex must post a concise top-level PR comment using this state label:

`READY FOR INDEPENDENT CHATGPT REVIEW`

The comment must include:

- the current PR head SHA;
- confirmation that all required GitHub checks are green on that head;
- a short summary of implemented scope;
- links or references to the issue and validation evidence;
- any known P3-only deferred cleanup;
- a statement that no known P1/P2 issue remains.

This comment is the formal handoff point. It does not itself constitute approval.

### Accepted independent review outcomes

The independent ChatGPT reviewer should record one of these top-level PR outcomes:

`INDEPENDENT REVIEW: APPROVED FOR MERGE`

or

`INDEPENDENT REVIEW: CHANGES REQUIRED`

An approval should identify the reviewed head SHA and confirm that no consequential finding remains and current-head CI is green.

A changes-required response should identify each actionable finding, severity where applicable, and the evidence/path needed for repair.

### Required response to CHANGES REQUIRED

If the PR receives `INDEPENDENT REVIEW: CHANGES REQUIRED`, Codex must:

1. Acknowledge pickup of the findings on the PR.
2. Fix all actionable in-scope findings on the **same PR branch**.
3. Add or improve regression coverage where appropriate.
4. Rerun affected self-review and local validation.
5. Push the fix.
6. Restart the mandatory post-PR CI repair loop for the new head.
7. After current-head CI is green again, post a new `READY FOR INDEPENDENT CHATGPT REVIEW` comment referencing the new head and prior findings.
8. Repeat until the independent review outcome is `APPROVED FOR MERGE` on the current head.

A previous approval does not carry forward after any subsequent push. Every code-changing push invalidates prior merge approval and requires current-head CI plus a fresh independent review outcome.

### Review pickup limitation

The repository workflow cannot assume that ChatGPT will be automatically awakened by GitHub events. Codex must create the standardized review-request comment and leave the PR in that explicit state. The human owner may need to prompt ChatGPT to perform the independent review. Once the review outcome is posted, Codex owns all subsequent repair/CI/re-review work until approval.

## Post-PR completion criteria

Codex may report implementation complete only when all of the following are true on the **current PR head**:

- all required GitHub checks have run and passed;
- no known actionable P1/P2 review finding remains;
- the PR contains impact-based validation and self-review evidence, plus fresh pre-PR review evidence when performed;
- a `READY FOR INDEPENDENT CHATGPT REVIEW` handoff was posted after the latest green CI state;
- the PR received `INDEPENDENT REVIEW: APPROVED FOR MERGE` for the same current head;
- no material blocker or unresolved decision remains.

Until all conditions are satisfied, the task is still active. Only the human owner performs the final merge unless explicitly instructed otherwise.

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
