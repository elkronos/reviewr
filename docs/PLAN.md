# One workspace for evidence, writing and coding

**reviewr · Development plan · 26 December 2026**<br>
Based on harnessr 0.9.0 at `f35d9e67`. The [Gate 13 offline report](../../harnessr/_plan/GATE13_OFFLINE.md) covers harnessr 0.9.0.9000 at `0e674df8`. The reviewr 0.0.1.9037 prototype includes start screen shortcuts for papers, metadata, code and workflows, import recovery, decision history checks, drafts from selected passages, local writing prompts, an offline provider rehearsal, a source library, a workflow inspector, linked workflow revisions, offline R and CSV patch review, local questions, settings previews, a manuscript editor, resumable local imports, separate claim and finding reviews, versioned citation corrections, local evidence exports and a shared budget simulation. Earlier reader archives remain read-only. The owner completed the sample walkthrough without issues and chose a local citation trial. External calls and spending remain disabled. The [user guide](GUIDE.md) lists the features you can try now. The sections below describe the full intended product. The local build covers gates 1 to 12 and the offline portions of gates 14 and 15. Gate 16 has automated checks and a [first-time session kit](ACCEPTANCE.md). Human acceptance remains open. Gate 13 is blocked pending prerequisites and separate approval. Gate 17 has a [local installer and recovery guide](RELEASE.md). Section 9 lists the evidence still needed before release.

## 1. What the person sees

**Open where I left off. Let me check something without losing my place. Ask before changing my work or spending money.** These are the three promises the interface should make.

Use **one plan for two repositories**. The reviewr application owns the experience, including projects, the workflow diagram and the editor. The public harnessr package runs the underlying work. One application can support literature and coding without requiring the person to choose a mode.

| When I am… | What I see first | My next choice |
|---|---|---|
| Starting | “What would you like to review?” opens on Papers. Metadata, Code, Workflows and Recent reviews are visible alongside it. | Add papers, inspect a saved project or review a proposed patch. Choosing a repository directly is future work. |
| Returning | The exact draft, claim, page, metadata row or test I left open. A small message if anything changed while away. | Continue where I stopped. |
| Planning | A short proposed sequence, sources, expected outputs, data destination and budget. | Start, adjust the plan or stay in chat. |
| Reading or writing | My text with a compact source reference. Opening the reference places the relevant PDF page beside it. | Check the wording, record a judgment or go back. |
| Watching a run | The live sequence, the current step and any decision that needs me. | Inspect, pause at a boundary or request a stop. |
| Reviewing code | The exact change and a short statement of what the tests found. | Inspect a failure, ask for a correction or review a tested patch. |

**Keep one main work area and at most one companion open.** Never fill the window with a permanent project tree, diagram, PDF, inspector and chat. Open the project outline on demand. The companion can show a source, conversation, settings or test evidence. When it changes, preserve the displaced view. At narrow widths use one surface with a named return action.

### An example of the intended experience

> **Results · paragraph 3**<br>
> “All outcomes improved after six months.”<br>
> **Report 7 · page 12**<br>
> “The primary outcome improved. Secondary outcomes were unchanged.”<br>
> **Reviewing how paragraph 3 uses this source**<br>
> The wording was located. The sentence overstates the finding.

The person can flag the sentence, leave a note, or ask for a narrower version. The extracted result can stay verified. **Back to Results** restores the cursor. The example is illustrative. No automatic verdict is applied.

## 2. Navigation and choices

### One conversation, with a clear target

A simple question gets a simple answer within the authorized chat allowance. A task that needs a workflow first produces a plan. The default is to review the plan, then let it run within the agreed limits until a decision or the final review. A person can request an extra pause after any step. The person can still open evidence, edit text and inspect completed work locally without configuring a model. Someone can say “Help me outline this review” or “Explain this failing test” without naming a pipeline.

- Keep one visible **Ask about…** action beside the selected object. Before sending, name the target, such as “Paragraph 3 · Report 7 · p. 12” or “Test run 8 · empty input”. Allow viewing and removing context. Pin the question to that version, even if selection changes while typing.
- Open a brief question field at the selection. Expand into the project conversation only on request. Preserve the evidence page and unsent draft when switching back. A linked side discussion can be reopened from the same object.
- Do not move focus when a job finishes. Show a quiet update. Interrupt only for a decision that prevents safe continuation. Keep **Stop**, spend against the cap and pending approvals directly accessible during work.
- Show one emphasized next action. Local inspection, a provider request, saving a change and starting a run use different verbs. Routine navigation and reversible local notes need no confirmation dialog. Confirm data transmission outside the approved scope, running a task, changing limits and publishing separately.

### What the workflow looks like

When work starts, show a live connected diagram beside the conversation if space permits. Selecting a step previews its outcome. **Open step**, double-click, Enter or tap opens it in the main area. The diagram contracts to a linked strip above the result. **Expand workflow** restores the last zoom, position and selected attempt. Provide pan, zoom, Fit and an equivalent keyboard-accessible list. Zoom reveals more detail. A minimap appears only when useful on a large diagram.

| Level | Visible information | What stays folded away |
|---|---|---|
| Overview | Step name, state, one useful count and any exception. State includes text or an icon. | Functions, timings, call details and advanced settings. |
| Selected step | What it did, what changed, the main exception and a link to the affected records. | Raw input, full statistics, prior attempts and configuration. |
| Details on request | Inputs, outputs, parameters, version, comparisons, event history and redacted logs. | Raw sensitive content requires separate authorization. |

> **Screening · 24 papers**<br>
> 18 included · 4 excluded · 2 undecided<br>
> **Review 2 undecided papers**<br>
> Exclusions and reasons remain available. Screening continues under the agreed rule unless an answer is required.

Use the same pattern for a coding failure. Show what failed, whether the same case failed before, and the first relevant line. Keep the full trace behind **Details**. Show the denominator, units, comparison version and missing data with each statistic. An unavailable value stays unknown. Never turn an absent metric into zero.

### Getting back safely

- Back or Escape closes one layer at a time. Label the destination, such as **Back to claim 18**. Restore project, work item, draft, selection, caret, filters, queue position, scroll, page, zoom and keyboard focus. Closing the window restores the same work on reopening.
- Never intercept editing keys, Escape during text composition, or shortcuts reserved by a focused control. Give every pointer action an equivalent button or keyboard action. Use visible focus, readable contrast, generous touch targets, accessible status announcements and text equivalents for page highlights and graphs.
- On small screens keep the quoted sentence available above the PDF and return in one action. At high zoom, text and controls reflow. Only the page or diagram itself needs pan controls.
- An interrupted save shows **Saving**, **Saved**, **Saved locally · export pending**, or **Save failed · Retry** as applicable. Retain recoverable local drafts. If a change conflicts, show both versions and offer Compare. Never replace a newer note silently.

## 3. Reading and reviewing evidence

**Larger reviews.** The offline prototype now saves completed uploads one at a time. Each review can use up to 100 files, 50 MB per file and 512 MB combined across batches. PDFs can have up to 500 pages and each document can contain up to 16 million extracted characters. Resume by selecting the unfinished files again. Find in papers searches one paper or the full review, including papers awaiting manual review. Search results open at the selected occurrence in the shared reader. The synthetic check covers 100 sources, large inputs, page changes, reopen, backup and restore. These provisional limits still need validation on representative libraries and slower machines. Measure memory, disk space and navigation at the combined limit before recommending a production size.

**Use one reusable PDF viewer.** A citation opens the exact cited file and page. Highlight the matching span. Offer Previous page, Next page, Jump to page and Return to quote. Keep Next claim distinct from Next page. Where the numerical result and quoted wording appear on different pages, keep a separate **View result** jump. A citation with several sources keeps the same viewer.

- Keep the sentence or claim in view. The [current matcher](../../harnessr/_research/CodingHarness/_library/reader/reader.py#L137) selects the first occurrence on the named page or pair of pages. A long quote may cross multiple pages. Locate each marked page. If wording repeats, show candidate passages and let the reviewer choose. Label normalized matches and missing or image-only text. Do not silently choose the first occurrence.
- Cache a bounded set of rendered pages by file revision, page and scale. Cancel superseded requests and ignore late results. Replacing a file, even at the same path, invalidates its cached pages and matches. Preserve the review if a file is missing. Offer relinking with identity checks.
- Show what is being judged. **Wording located** is a system observation. **Is the extracted fact correct?** and **Does it support this sentence?** are different review targets. Automated checks are advisory. Keep the verdict, actor, reason, evidence version and date for each.
- Offer **Verified**, **Incorrect**, **Needs investigation**, and a note. A note can stand alone. Clearing the verdict restores **Unreviewed** and preserves history. Undo records a new revision. Keep the person on the same item until they choose Next. Freeze a filtered review queue while working through it. On return show the next unresolved item or a completion message.
- At the end show **Checked**, **Partly checked** or **Not checked**, with a count and scope. Include excluded and unclear papers, unsupported assertions, inaccessible sources and unresolved notes. Use the human verdict alongside this coverage summary.

**Metadata example.** When the imported publication year differs from a report's working-paper year, show both values and their provenance. Let the person correct the relevant edition, explain why and preview affected references. Revisit screening only if it used the year. Retain unchanged quote judgments. Merging duplicates requires a preview, reversible aliases and separate handling of conflicting fields. Keep the original import immutable.

## 4. Writing with an assistant

Use a structured, autosaved manuscript with stable blocks, range anchors and revision history. Preserve links between paragraphs, claims, findings, extracted values, editions and exact source spans in both directions. A sentence can use several sources and a source can support many sentences.

1. **Think.** Discuss theses, alternative outlines, disagreements, gaps and possible directions. Brainstorming stays in the conversation until inserted.
2. **Draft.** Write directly or request a passage using selected evidence. Show which sources were used and where support is absent. An assistant suggestion remains separate until accepted.
3. **Review changes.** Keep tracking active for people and assistants. The clean working view has one **Review changes (n)** entry. Opening it reveals the current edit, attribution, reason, evidence, Accept, Reject and Next. Allow groups and partial acceptance where edits are independent. Keep original, marked and accepted views available on demand.
4. **Rework.** Preserve insertions, deletions, replacements, moves, formatting, citations, unresolved proposals and rejected suggestions. A moved paragraph retains its links. An overlapping change requires review against the latest text. Undo creates a revision. Keep the complete history when reopening.
5. **Validate and export.** Recheck changed assertions and links. Show quote, number, sign, unit, citation and contradiction issues separately. Identify checks that could not run. Export clean Markdown and the review record. Defer full Word tracked-change interchange until round-trip tests preserve edits and anchors.

The editor stores a snapshot per saved change and uses Unicode ranges inside stable blocks. Local rules offer planning questions, working theses, outlines, wording changes and quotations with citations. Only selected excerpts enter a reply. Checks flag possible mismatches in wording, numbers, signs, units and direction. A person decides whether the evidence supports the claim.

**Offline quotation review.** When a number differs, map [one cited sentence](../R/editorial.R) to a temporary section and one checked passage. A fixed local reply supplies the exact quotation. [Recheck the synthesis](../../harnessr/R/doc-synth-recheck.R) on harnessr 0.9.0. On builds with [selected repairs](../../harnessr/R/doc-synth-accept.R), also bind the proposed row to its revision and apply it to the temporary section only after the reader chooses **Accept**. Rebuild from current evidence and compare wording, paragraph, citation, check method and proposal before saving. Keep the original citation ID. Never use a synthesis sentence number to locate manuscript text.

Compare passages shows the cited text beside the original excerpt and each linked page. It flags numbers spread across passages. Follow the page links and return to the same words. The reader decides whether the sources agree and what they support. Automatic quotation suggestions still require one unambiguous sentence and one passage. Live assistance, semantic checks, Word interchange and large-manuscript performance tests remain open.

## 5. Changing a workflow or its code

### Make the scope obvious

| What I mean | Where it changes | What happens next |
|---|---|---|
| “This paper was published in 2022.” | One metadata field on one edition | Show affected references and eligibility decisions. |
| “Look at eight passages here.” | This retrieval step only | Show 6 → 8. Preserve earlier segmentation if its inputs still match. Recheck dependent reading and writing. |
| “Use this setting everywhere.” | Compatible steps in this workflow | List affected steps and leave manual overrides intact unless explicitly included. |
| “Allow only one repair attempt.” | The coding run configuration | Show 3 → 1 and the cost implications. A running job keeps its original configuration. |
| “Fix how this function handles missing values.” | A proposed code patch at a specific repository revision | Open an isolated coding task, show the diff, run independent regression checks and require approval before adoption. |

Use one validation path for the settings controls and chat. Plain local checks run without a model. A check requiring a paid call or code execution first shows its destination, scope and limits. A proposed change names the object, old and new values, reason, affected results, cost or uncertainty, and whether it needs another run. **Save revision** records an accepted change. **Run revised steps** is separate. Only a person can explicitly change permitted budget limits in settings. Never weaken protected safety settings through automation.

### Settings that people can understand

Place **Workflow settings** on the diagram and **Step settings** on the opened step. Show inherited and overridden values. Start with a small set of relevant choices, normally no more than five. Reveal common options next and provide a searchable complete list for specialists. A locked field explains why it is fixed.

| Location | First choices to test with people | In details |
|---|---|---|
| Workflow | Source scope, model, spending ceiling, effort if supported, pauses | Data destinations, allowed effects, time and token limits, advanced defaults |
| Evidence step | Papers to include, selection rule, passages to read, evidence required | Exported function, type, units, defaults, resolved arguments and version |
| Coding task | Pinned repository revision, task, test command, repair limit, patch delivery | Isolation, allowed tools, approvals, configuration diff and checkpoints |

These are proposed labels. Before enabling general editing, review each control's purpose, authority, valid range, application time and plain-language name with the owner. Do not expose every catalogue row automatically.

### What can run again

A completed run is immutable. Each step has a stable identity independent of its function name. Save actual dependencies, typed inputs and outputs, settings and attempts. Show repeated calls and nested repairs separately. Use known sequence for older logs with missing links. Avoid implying dependencies from timestamps.

The current template has a fixed sequence. Revisions can remove papers, change the question or adjust approved settings. Adding papers requires a new review. The following rules apply to future editable graphs. Display implicit operations explicitly. Support a pause, bypass, replacement or reorder only where required inputs, output types, limits and policy remain valid. An in-flight call finishes under its existing settings. Apply edits to eligible unstarted steps only after approval. Starting over uses a linked run with a new identity.

Recompute affected descendants. Reuse only complete artifacts with matching source bytes, function version, effective settings, prompt and model version, and compatible policy. Unknown dependencies make reuse unsafe. Show a priced full rerun if a narrower restart is unsupported. Explain what was reused, repeated and left stale. Undo restores the prior definition. It cannot recover spent money.

**A useful comparison.** For retrieval show selected passages and their sources, for extraction show missing fields and page links, and for drafting show claims still awaiting review. A coding comparison shows files changed and individual test outcomes. Where a prior run is comparable, show the change next to the current measure and let the person open the underlying records. Offer recall or agreement only with a defined reference set and sample.

### Reviewing code

**Available offline in gate 15.** [Register a local proposal](GUIDE.md#register-a-local-proposal) with a trusted case manifest. A saved harnessr result can open the registered patch. The original run status cannot authorize delivery. The macOS runner handles restricted numeric R functions and plain CSV lookups. The reviewer can request a repair, restore files that introduced failures or supply a replacement diff. A repair keeps the base and all required cases in a new task. Approval and download are separate. Reviewr never executes the repository's test scripts.

**Future coding assistance.** A live coding task needs separate authorization and a supported runner. The following requirements apply before that work can ship.

Choose the repository and pin the exact revision. Inspect the task, test plan, allowed effects and budget. A read-only inspection uses saved data. Both built-in coding tool sets can run commands. [Configuration preview](../../harnessr/R/agent-preview.R#L1) alone cannot validate a repository, resolve a commit, prove isolation or authorize execution.

The app requests a patch with automatic application off. Show the base, candidate, touched files, hunks, test outcomes, repair attempts and warnings. Ask about a failure from its location. The assistant can explain, check, suggest a change or prepare a separate coding task. No answer or suggestion changes files by itself. Preserve the test context while viewing a hunk. A changed configuration requires a fresh linked run. Do not carry a partially completed patch forward silently.

> **Two new failures · one existing failure · three checks unavailable**<br>
> **Inspect the first new failure**<br>
> The patch remains available for inspection. Acceptance is blocked.

A person can decline it, request a repair, or review changes individually. A partially selected patch becomes a new candidate. Only an independently checked final candidate can be accepted. Creating a local branch is a separate explicit action. The app never pushes, publishes or silently modifies the original checkout.

## 6. Regression protection for every code change

**A test result belongs to the exact code that was tested.** This rule covers changes to harnessr, the app, scripts, migrations and dependencies, and code produced for a user's repository. It applies equally to human and assistant edits. It starts with the first implementation change.

### Bug sweep after every milestone

After completing each milestone, pause before starting the next one. This applies to every gate in section 9, including offline prototypes and shared changes in either repository. The sweep may run in a separate turn. Leave the milestone marked “Sweep pending” with its commit and check records until the sweep finishes.

1. Pin the completed build and run its existing tests. Read the previous sweep, open issues, local defect register and earlier reader tests. Select related failure modes even when the original issue was fixed elsewhere.
2. Inspect the changed code and the neighboring paths that share data or state. Exercise normal use, invalid input, rapid navigation, conflicting saves, interrupted work, recovery and export where relevant. Use offline fixtures.
3. Reproduce each confirmed defect on the affected build. Preserve a failing regression before the fix. Repair it, compare individual cases with the baseline and rerun the complete applicable checks on the final tree. Check the rendered interface whenever user behavior changed.
4. Record the tested revisions, results, remaining gaps and decisions in the sweep log. A missing check, unexplained regression, unresolved confirmed defect or incomplete retest keeps the milestone open. Recheck any subsequent edit before proceeding. Separate human and spending approvals still apply.

See the [sweep log and regression cases](BUG-SWEEPS.md).

### From an edit to a decision

1. **Pin the comparison.** Record the repository, base commit, proposed patch and resulting tree, test manifest and fixture versions, toolchain, dependencies, platform, options and seed where applicable. Resolve the actual source revision and validate isolation before execution. Identify any local work the pinned commit excludes.
2. **Protect the tests.** A trusted runner outside the editable workspace supplies stable case IDs, expected outcomes and required checks. A coding agent cannot weaken tests, hidden checks, budgets or graders. Keep hidden results out of model feedback. A maintainer reviews changes to a test or its expected outcome separately, with equivalent coverage demonstrated.
3. **Test each saved candidate.** Mark it **Checking**. In a clean disposable environment run the affected suites, relevant historical regressions and core invariants. During typing group changes into a saved revision. A superseded check cannot certify a later edit. If scope is uncertain, run the complete suite. Keep the editor responsive.
4. **Compare like with like.** Evaluate the pinned base and exact candidate in separate fresh environments with the same trusted tests. Reuse a baseline only on an exact match of inputs, environment and manifest. Compare individual outcomes, including unchanged failures, newly failing tests, fixed cases, missing tests, skips, timeouts and failures to run. A fixed test cannot cancel a different new failure.
5. **Run the full required suite before acceptance.** Check the final patch bytes and resulting tree, including after repair, restoration of an earlier attempt, partial acceptance, manual editing, merging, rebasing or a dependency change. Invalidate old evidence immediately. Repeat checks for the resulting revision. Record the runner result, visible comparison, hidden gate outcome where applicable and delivery decision separately.
6. **Fail safely.** Any required failure blocks acceptance, including a pre-existing one. If no appropriate tests exist, a required suite discovers zero cases, a case disappears, a required job skips, a result is flaky or environments differ, show **Checks incomplete**. Keep the work inspectable and isolated. Show the missing prerequisite and allow a retry. Preserve the original failure even if a retry succeeds. A user can reject an untested proposal without running it.

For projects with no adequate suite, the maintainer defines a reviewed minimum test contract and defect reproducer before a patch can qualify. A deliberately failing reproducer on the base is expected for a fix. It must pass on the candidate. No claim of comprehensive coverage follows from a green test summary.

### Protecting previously found defects

Start with the [116-entry historical register](../../harnessr/_plan/analysis/ERROR-REGISTER.csv) and [earlier review](../../harnessr/_plan/analysis/ERROR-REVIEW.md). The register includes historical fixes, confirmed reports, scope limits and refuted leads. Reconcile each against the current revision. Record a responsible repository, case ID, affected versions, minimal fixture, expected behavior, test location, last result and any gap. Cross-link duplicate reports. Keep unresolved reproductions visible. Do not count a historical entry as tested without a current test result.

For each confirmed bug, reproduce the problem on the affected version where available. Add a failing regression before repairing it, demonstrate the fixed outcome and keep the case in future runs. If the old version cannot run, document why and independently verify that the new test detects the defect. New incidents from trials and support follow the same process. Review any proposed removal, weakening, changed fixture or renamed case. Protect required cases against accidental exclusion by a test filter.

| Risk to protect | Starting evidence | Regression to require |
|---|---|---|
| Edited paper or stale cache | E01, E08 and [reading tests](../../harnessr/tests/testthat/test-reading-experiment.R#L431) | Replace bytes at the same path and length. No stale match, verdict, score or cached answer. |
| Truncated records or lost exclusions | E02–E06 and [import tests](../../harnessr/tests/testthat/test-records-round6.R#L390) | Damaged text cannot silently merge records or remove an exclusion. |
| Interrupted or unknown spend | E28–E30, E53, E70–E76 and [resume tests](../../harnessr/tests/testthat/test-agent-resume.R#L120) | Never double-dispatch after a lost receipt. Keep unknown usage separate from known totals. |
| Incorrect measurement or citation | E86–E88 and [number tests](../../harnessr/tests/testthat/test-signed-formats.R#L1) | Rewrites must expose changed signs, units, values and broken references. |
| Misleading test verdict | E89–E91 and [terminal-state tests](../../harnessr/tests/testthat/test-agent-e2e.R) | One new failure with one old failure fixed is still a regression. No tests cannot yield a verified patch. |
| Lost review or stale suggestion | [Reader storage tests](../../harnessr/_research/CodingHarness/_library/reader/test_reviews.py) | Crash during a write, retry, concurrent notes, stale revision and undo preserve history. |
| Navigation and background races | New app scenarios | Rapidly switch PDF pages, finish a job mid-edit and reopen a pending note. No wrong page, target, focus loss or duplicate job. |

### Which checks run where

- **Public package.** Install the candidate package before testing. Run affected testthat files, the complete offline suite, boundary, API, configuration, help, guide and [CI grouping checks](../../harnessr/.github/workflows/tests.yaml#L85). Retain the [wider dependency jobs](../../harnessr/.github/workflows/wider-checks.yaml#L85), sandbox checks and release matrix. A missing optional environment must have a designated job that exercises the feature before claiming coverage. Follow [contributor rules](../../harnessr/CONTRIBUTING.md) for behavior, public exports and record changes.
- **Application.** Test R functions and adapters, browser interaction, keyboard and touch, rendering, autosave, saved project migration, offline launch, worker failures and recovery. Include screenshots for layout regressions alongside functional assertions. Run the supported package versions against the same synthetic fixtures. No real credentials, papers or provider calls in CI.
- **User project.** Use its separately reviewed test manifest and appropriate build, unit, integration and acceptance checks inside isolation. Preserve the approved base and tests independently of the candidate. Record the exact revision, evidence, coverage gaps and reviewer decision. An untrusted repository cannot authorize its own execution.

## 7. Projects, records and recovery

### One source of truth per kind of data

Run locally first. Use an R package with a Shiny shell and browser-based editing and diagram components. The app manages a project manifest, versioned SQLite records, immutable input and output artifacts, and a durable job journal. A local worker continues separately from the interface. On close, show whether a job continues and how to reconnect. A close action is never a second launch. Existing harnessr traces and run results remain authoritative for what the runner recorded.

| Record | Keep for recovery and review |
|---|---|
| Source and evidence | Work, edition, file digest, page index and printed label, quote, match method, result location, source version and dependent uses. |
| Decision and note | Project, target type, stable ID, reviewed revision, status, reviewer or automated actor, note, timestamp, reason and prior revision. |
| Manuscript and conversation | Document and range IDs, accepted and proposed revisions, evidence links, author, permitted context, thread and target version. |
| Workflow and run | Versioned recipe, step and attempt IDs, effective arguments, dependencies, parent run, inputs, events, outputs, costs, errors, approvals and checkpoints. |
| Code verification | Base and resulting tree identity, patch, runner and test versions, per-case verdicts, coverage gaps, decision and reviewer. |

**Make the records usable by an LLM.** Keep the existing current-review JSONL format readable. Add versioned, scoped exports for history, evidence links, accepted edits, unresolved items, run summaries and test results. Publish a manifest with project identity, schema version and last committed revision. Allow local, read-only queries by target, version and status. Verify the snapshot independently after reopening. Keep personal notes, unrelated records, credentials, raw prompts, outputs and errors out of provider context by default. Local access does not authorize external transmission.

Migrate a backup of the [reader database](../../harnessr/_research/CodingHarness/_library/reader/reviews.py#L47), including the full SQLite history. Its JSONL snapshot contains only current reviews. Compare counts, IDs, notes, old verdicts and links before switching the writer. Prevent two applications from writing divergent histories. Publish exports atomically after the database commit and retry after interruption. Keep the prior reader and a verified rollback copy until migration and restore pass.

### Running work without surprises

- Save job intent before dispatch. Give each job, attempt, watch and request its own identity. The worker can restart without silently submitting a second request. Store watch files separately from the coding run directory. Deduplicate progress by job, attempt, watch and sequence.
- [A watch](../../harnessr/R/core-run-watch.R#L76) writes a start event immediately. [A new coding run](../../harnessr/R/agent-run.R#L1198) requires an empty directory. A normally returned watch can contain a stopped or failed job. Confirm the terminal status from the runner. Mark partial, delayed and unavailable evidence explicitly.
- Pause after planning and before final delivery. The person can add a pause to any step. Approval questions still pause the run. **Stop requested** remains visible until acknowledged. An issued call or parallel batch may finish. A stopped reading batch can retry unfinished work with compatible inputs and store. A compatible coding checkpoint can resume with the remaining limits. Show unsupported recovery actions as unavailable with a reason.
- Before real use, show the model, destination, selected files, planned effects, expected cost range if known and maximum exposure. Enforce a shared project allowance across chat, jobs, retries and linked tasks, in addition to per-run caps. Reserve before dispatch, settle exactly once, and hold an unresolved reservation for reconciliation. No blind resend or further paid work against uncertain funds. If the ceiling cannot be enforced, keep the paid action unavailable.
- Validate approved file roots, current permissions and versions again at the point of use. Use session-only credentials. Keep untrusted content separate from instructions. No secrets in browser storage, traces, exports, project files or child environments. Test denial, expiry, redaction and revocation offline.

## 8. Two repositories and one delivery plan

**Keep the app in its own public repository.** A single repository would make some changes easier to land together. It would also couple browser dependencies, editor releases and workflow development to the public R package. The existing [layer rules](../../harnessr/CONTRIBUTING.md#the-agent-layer) and [agreed scope](../../harnessr/_plan/discussion/chat-app-brainstorm.md#L94) favor separation. Keep one coordinated roadmap and release checklist to avoid two competing descriptions of the same work.

### Public harnessr work

| Work | What to do | Completion evidence |
|---|---|---|
| H1 · Existing commitments | Follow the [master package plan](../../harnessr/_plan/PLAN.md). P5.11 is implemented on the offline package branch. Keep checks and test mapping P7.06–07, long-task work C0.5 and the pre-spend review S1.08 open. Preserve the agreed study order and separate approvals. | Current test and compliance results, reproducible inputs and recorded decisions. No unapproved trial or default change. |
| H2 · Existing APIs | Keep progress, stopping, document processing, agent execution, configuration, policy, cost, audit and report logic in their current layers. Preserve the bundled Shiny app during transition. | Public offline examples and tests remain usable without reviewr. No package UI rewrite is required to start the scripted workflow. |
| H3 · Proven gaps only | When a synthetic app fixture demonstrates a missing reusable capability, first try an adapter. If inadequate, propose a narrow package change with a failing test, documented contract, compatible default and migration notes. | Public tests, release notes and documentation pass. Recheck the reviewr adapter against the candidate. No private dependency enters public CI. |
| H4 · Ongoing regression work | Maintain relevant known-defect tests, synthetic contract fixtures and release evidence. Keep unrelated release work on its existing schedule. | A tested public version is available and the supported app and package pair is recorded. |

### Application work in reviewr

The app owns the shell, navigation, worker, recipes and dependencies, project migrations, reader, annotation history, editor, conversation, forms, impact previews, regression comparison, review queue and user support. Reading and coding remain separate runners. The app coordinates their public interfaces. A model does not register a new function or execute arbitrary R supplied through chat.

- Use [document step constructors](../../harnessr/R/doc-steps.R#L88) for the operations they support. Give screening, extraction and synthesis their own adapters. Keep typed settings in the recipe. Use [hr_set](../../harnessr/R/core-compose-step.R#L476) for schema-backed arguments and [hr_config_diff](../../harnessr/R/core-run-config.R#L1191) to compare coding configurations. A fixed argument needs a validated rebuild. [Chain checks](../../harnessr/R/core-compose-step.R#L198) may permit implicit preparation. Show these operations in the plan. The [module diagram](../../harnessr/R/core-ui-module-graph.R#L41) is static and cannot supply execution history.
- Read only declared summary fields from run stores. Use [progress](../../harnessr/R/core-run-watch.R#L31), [trace summaries](../../harnessr/R/core-ui-events.R#L35), [saved results](../../harnessr/R/agent-run.R#L297) and recorded decisions according to their own scopes. Avoid double-counting parallel totals, nested work or resumed attempts. Never expose raw store rows to chat by default.
- For coding request `deliver = "patch"` with `safety.apply_patch = FALSE`. [Branch delivery](../../harnessr/R/agent-run.R#L1695) can occur inside the runner before an external check. [Earlier attempts](../../harnessr/R/agent-loop.R#L539) can be restored. Compare the actual returned patch. The [optional baseline](../../harnessr/R/agent-run.R#L1074) is [off by default](../../harnessr/R/core-run-config.R#L235) and aggregate. [Exit-code tests](../../harnessr/R/agent-run.R#L233) can report one synthetic assertion. A [submitted result](../../harnessr/R/agent-run.R#L326) can have no tests. None establishes case-by-case regression safety.

### How the repositories stay compatible

Start by testing against the audited 0.9.0 build. Declare supported versions only after checks pass. Pin dependencies and version the app schema and package adapter independently. The package's [internal module contract](../../harnessr/CONTRACT.md#L3) is a different interface.

Run compatibility tests against the minimum supported package, latest supported release and proposed upgrade. Use synthetic cases for a stopped job, repeated attempts, missing trace, unknown cost, changed PDF, saved annotations and a rejected configuration. Unsupported combinations open safely for inspection and block affected actions. Back up before upgrading, test restore and keep the last known working pair available.

The reviewr repository owns this plan and its implementation backlog. Keep the package backlog and a versioned dependency pointer in harnessr. Each cross-repository change links its matching fixture, version requirement and counterpart change. The current [local plan](../../harnessr/_plan/PLAN.md) is excluded from Git. Source and audit links assume the two repositories are sibling folders. The historical audit files stay local to harnessr.

### Work shared across gates

Try the reviewr adapter first. A gap needs a minimal synthetic example that fails through a public interface before it warrants a package change. Run the sweep on each changed repository and repeat the shared fixture on the selected version pair.

| Delivery | reviewr work | harnessr work and checks |
|---|---|---|
| 10 · Run map | Map recorded progress and attempts to stable node IDs. Keep raw logs behind the inspector. | Exercise hr_watch, hr_request_stop, hr_set and hr_config_diff on public fixtures. Preserve missing IDs, implicit steps and stop boundaries. A static module diagram cannot stand in for a run. |
| 11 and 14 · Evidence and writing | Own source editions, page anchors, review notes, corrections, manuscript history and decisions on suggestions. | P5.11 checks selected edits against a synthesis and its evidence, flags suspect figures and contradictions, and records proposal costs. The offline adapter covers one replacement quotation on both versions. Exercise multi-sentence and multi-source edits separately before extending it. |
| 12 and 13 · Trial safeguards | Own the permission screen, per-project ledger, outbound selection, reconciliation and trial report. | Exercise governor stops, session isolation, trace redaction, retries and cost records. Preserve tighten-only controls. Complete S1.08 and approved C7 and M1 studies before the live trial. |
| 15 · Coding | Connect saved results to registered checks. Keep attempts, repairs and human delivery decisions separate. | The offline fixture uses patch delivery with automatic application off. Verify live stop, resume and audit evidence separately. Retain C0.5 as a separate benchmark obligation. |
| 16 and 17 · Release | Measure the human tasks, publish the tested app and package pairs, and own installation and migration drills. | Finish P7.06 and P7.07. Keep P8 release checks on the package schedule. Approve each repository’s release separately. |

## 9. Delivery sequence and acceptance

Gates 1 to 12 are complete within their offline scope. The offline part of gate 14 uses local rules and includes a [checked quotation exercise](GUIDE.md#review-a-number-against-the-source). Its live evaluation still depends on gate 13. The owner finished the walkthrough and chose local papers. Gate 5 was a citation exercise. A1.02 remains blocked until gate 13. Gate 7 covers the approved pause settings, minimum word count and local questions. Gate 8 covers trusted scalar R proposals. Gate 15 extends the offline checker to positional arguments, script files, CSV lookups and linked repairs. Gate 9 covers one ordered workflow. Gate 17 covers release work previously grouped in gate 10.

Gate 10 adds an inspector for actual reading attempts, coding replays and registered R patch checks. The only editable controls are the approved pause and screening settings. Imported coding records expose known labels and counts. Rewiring, editing arbitrary function arguments and running code from a log remain outside this scope. Gate 11 adds a project library, reversible edition groups, metadata corrections, passage and result links and versioned exports. Gate 12 exercises explicit selection, masking, one-use approvals, revocation, recovery and shared ceilings against a local script. No provider key or external dispatch is available.

A1.01 depends on the delivered S1.09 and S1.10 interfaces. The earlier paid-study prerequisites now attach to A1.02. Keep S1.08, C7.0, C7.1 and M1.01 through M1.11 on the package schedule with their existing dependencies and separate approvals. Passing the local exercises never authorizes sending data or spending. Gate 13 needs the package prerequisites, gate 12 evidence and a new owner decision. If it stays blocked, continue offline fixtures and usability work. Leave live acceptance and release open.

**Completed owner walkthrough.** Try the sample review. Check the Harbor figures and distinguish visits from unique visitors. Record two separate judgments, undo one, reopen it and compare the notes. Check the unmatched paper. Preview a corrected year, then export with notes off and check the contents. Close the app with a simulated cost outstanding. Reopen it, record the final cost and confirm the remaining balance. Record confusion, missing evidence and any loss of place or work. Resolve those issues before choosing a provider, data scope and budget.

**Milestone completion.** After each row below, complete the bug sweep in section 6 before beginning the next row or releasing the final build. The first recorded sweep covers the original offline work through gate 4. The larger import extension has a separate sweep recorded in the log. The owner reported no issues in the gate 4 walkthrough. The gate 5 trial uses the fictional reports, with a separate local check of three already-coded papers. The offline sweep is recorded in the log. Only people can record verdicts.

| Gate and owner | Build | Evidence needed to proceed |
|---|---|---|
| 1 · reviewr · A1.01 · Offline prototype | A working, scripted literature review in the background. Plan, gather supplied papers, screen, extract and draft. Include one conversation, live diagram, scope, pauses, Stop and minimal saved identities. | Run from question to one cited paragraph and save one judgment. Inspect a step, stop and recover without losing work or spending. This tests the riskiest interaction first. |
| 2 · reviewr · A1.01 · Offline prototype | Reusable viewer, return history and accessible step list. | Follow a citation, switch pages, view a separate result and return to the exact text position. One window throughout. |
| 3 · reviewr · A1.01 · Offline prototype | Project migration, durable worker, job reconciliation, backup and restoration. Include a read-only fixture with repeated coding attempts. | Reopen after simulated interruption with complete history, the correct attempt and no duplicate submission. Restore to a clean folder. |
| 4 · reviewr · A1.01 · Offline prototype, walkthrough complete | Review controls, metadata corrections, exports and a simulated project budget. Live provider selection, consent and enforced limits still need implementation and testing. | Confirm offline that an independent reader can recover decisions. Test stale saves and cost recovery. Owner completes the scripted walkthrough before any live trial. |
| 5 · Owner and app · A1.01 · Offline citation exercise complete | Check supplied claim and finding pairs against the original pages. Keep assessments separate from human decisions. The formal live trial still requires provider safeguards, data scope and separate approval. | Trace any sampled claim unaided. Include a correctly located quote that fails to support the sentence. Review exclusions, uncertainty, omissions, cost, errors, time and friction. Correct critical issues before proceeding. |
| 6 · App · A1.03 · Offline editor complete | Local paragraph editor with versioned direct edits, independent manual suggestions, movable evidence links, history and Markdown export. Live assistance remains separate. | Move a citation, accept part of a suggestion, reject another, resolve an overlapping edit and reopen with links and decisions intact. |
| 7 · Owner and app · A1.03 · Offline controls complete | Workflow settings control the default pause. Step settings override it for Gather, Screen and Extract. Minimum matching words applies only to uncoded papers in Screen. Local questions use a pinned step or paragraph and the excerpts the person includes. Review notes stay private. | Verify equivalent previews and saved overrides. Confirm the run stays fixed after starting. Reopen a question and decide a wording change separately. Models, spending and external access stay locked. |
| 8 · App · A1.03 · Offline R checks complete | Replay saved attempts, pin Git commits and compare selected changes twice in restricted processes. Check required scalar R cases independently. Keep failed attempts and human decisions. No branch creation or automatic application. | Detect a new failure even when totals match. Reject a stale receipt after partial selection. Deliver only the tested patch with explicit approval. |
| 9 · App · A1.03 · Offline revisions complete | Revise the question, input subset or approved settings. Preview reuse or force an earlier restart. Compare steps and evidence, reopen the parent and use linked step discussions. Templates save steps and settings. | A changed threshold repeats Screen, Extract and Draft. Removing a paper repeats Gather onward. Unknown versions repeat all steps. Refuse invalid wiring and stale saves. Share the simulated balance across revisions. |
| 10 · reviewr · A1.03 · Offline inspector complete | Expand the workflow into a zoomable map of actual attempts. Start with recorded reading and coding runs. Give each step an inspector for inputs, function, effective settings, outputs, statistics, warnings and logs. Offer only validated edits with an impact preview. | Open a failed or repeated step by keyboard, double-click or tap, then return to the same page or hunk. Trace an implicit operation to its input. Refuse incompatible connections. A missing metric reads unavailable. Show the identical change from a form or local question. |
| 11 · reviewr · A1.03 · Offline library complete | Review missing metadata and suggested duplicates. Group editions or copies without losing their original files. Preview field changes with affected statements and saved paragraphs. Link passages or results across papers, record values and units, and review changes in the library history. | Resolve conflicting editions, a quote spanning two pages and a changed PDF. Preserve the old source and decision history. Mark affected links for review. Undo a batch and verify a versioned machine-readable export with private notes excluded by default. |
| 12 · Both · A1.03 · Offline rehearsal complete | Exercise review and chat adapters with a session-only test credential and local mock. Choose exact excerpts and source files. Mask sensitive patterns, preview one request and approve, deny or revoke. Apply run limits and one shared allowance to attempts and retries. Keep external dispatch disabled. | Simulate denial, expiry, a price change, parallel requests, a timeout after dispatch and restart. Enforce a ceiling before dispatch and settle once. Hold unknown costs for reconciliation. Prove that secrets and excluded text stay out of requests, records, exports and child environments. |
| 13 · Owner and reviewr · A1.02 · Blocked | After the package prerequisites and gate 12 pass, seek separate approval for named papers, permitted text, provider, model and maximum total cost. Run one small, capped literature review. Preserve the scripted baseline. | Record support errors, omitted and unmatched evidence, review time, actual cost and usability problems. Have the owner trace sampled claims and reject a plausible unsupported one. Compare with the baseline. Fix critical issues and record the owner’s decision before expanding live use. |
| 14 · reviewr · A1.03 · Offline writing tools | Choose passages, brainstorm, compare theses or outlines and propose a cited draft. Check selected words against each linked passage. Offer an exact quotation for eligible number warnings. Track edits, moves, citations and decisions by author. Use the gate 13 results to evaluate live assistance separately. | A person can apply part of an edit, reject another, resolve an overlap, undo and reopen without losing links. Recheck a moved citation against its own passage. Reject stale inputs. Keep private notes out of replies. Proposals cannot set verdicts or change source files. Live use needs its own scope and allowance. |
| 15 · Both · A1.03 · Offline repository workflows | Open a registered run from its saved result. Check restricted R and CSV projects on macOS. Follow failures to files and hunks, request a repair in isolation and compare trusted per-case outcomes on the exact selected patch. Keep live generation, full package tests and other platforms open. | Test a clean and dirty checkout, a missing case, swapped failures, interrupted checks, stale selection and a partial patch. Preserve the working tree. Require a fresh full check and a separate human delivery decision. Publish supported runners and exclusions. |
| 16 · reviewr · A1.03 · Human acceptance | Measure navigation, large projects, recovery, keyboard and screen-reader access on declared devices. Observe first-time researchers and developers using the tasks in section 10. Simplify the interface where users lose their place or misread a choice. | Record completion, errors, timings and memory against section 10. Run at least five first-time sessions per group. Fix and retest critical failures. Keep raw observations separate from simulated tests and the owner walkthrough. |
| 17 · Both · A1.03 · Release candidate | Package the app, launcher, dependency checks and rollback tools. Record each supported app and harnessr pair, platform, maintainer, license and support route. Keep public package checks independent. | Install on clean supported systems, migrate a real-format backup, interrupt the migration, recover and roll back. Run the supported version matrix and full release sweep. Publish known limits and obtain a release decision on the exact candidate. |

### Gate 17 release checks

**Available locally.** The owner chose the harnessr maintainer contact and MIT license. The [Mac build](RELEASE.md) uses a committed revision and a versioned private R library. It requires a prepared Apple silicon Mac. The small ZIP contains no R installation or third-party package binaries. A separate private installer copies the required packages for offline use on the same Mac. The Mac backup menu checks a closed workspace and restores it separately. It keeps linked workflows, budgets, code reviews and drafts together. One server reserves the projects folder. Older builds must be closed separately.

**Repeat for each candidate.** Use the [paired release check](RELEASE.md#build-and-verify-the-bundle) to test one ZIP on the pinned harnessr release and the development snapshot. Recheck the resulting `release.json` before a decision. Keep the exact ZIP, checksum, app revision, tool versions, package results, case comparison and browser observations together. Exercise missing dependencies, failed installs, competing launches, an interrupted upgrade and both forms of restore. Compare the original-format copy against every file in the backup. Edit and reopen a recovered workspace and confirm the original is unchanged. Keep private logs outside the repository.

**Before publication.** Verify installation and updates on clean supported systems, including what a user sees when macOS checks a downloaded file. Decide how to supply prerequisites and sign the distribution. Repeat recovery on a representative backup with permission. Finish gate 16 with people, review the paired harnessr release evidence for P7.06, P7.07 and P8, then approve or reject each exact artifact separately. A prepared local machine cannot establish clean-system support.

**Later decisions.** Defer arbitrary drag-and-drop wiring, automatic repeat reviews, online discovery, metadata lookup, custom agents, cross-runner delegation, database access, shared hosting and full Word interchange. If delegation is added, require the agreed first handoff permission per project, preserve each runner's approvals, limit nesting and share the budget. Optional article scoring stays off until its purpose and rubric are defined. Preserve the agreed independent scoring and human resolution of disagreements, with the large-review sampling rule in the [decision record](../../harnessr/_plan/discussion/chat-app-brainstorm.md#L94).

## 10. Proving the interface works for people

These are **proposed acceptance targets**, to be measured on the actual build. The owner completed the sample walkthrough. First-time user sessions remain outstanding. Before release, recruit at least five first-time research users and five first-time coding users. Include less technical users and people who use keyboard or assistive navigation. Give them tasks without naming any controls.

| Ask the participant to… | Observe |
|---|---|
| Find the support for a sentence and return to writing | They select the right edition and page, distinguish wording from support and return to the original cursor. |
| Flag a claim, add a note, close and reopen | The correct target, note, status, queue and position return. The person can tell whether it saved. |
| Correct a year and handle a changed PDF | They understand which references or decisions will be reconsidered and which stay intact. |
| Review two suggested edits, accept one and undo it | The person can explain the current text, pending change, author and source. |
| Find why a test failed and request a fix | They can tell a new failure from a pre-existing one, find the relevant change and explain what still blocks acceptance. |
| Change one setting and stop a running job | They can predict which work repeats, what may cost money and whether a stop has completed. |

### Evidence for gate 16

Run [the moderator guide](ACCEPTANCE.md) on one tested revision. Count the support, note, edits and year tasks for researchers, the repair task for developers and the stop task separately for both groups. Keep the owner walkthrough and synthetic results out of the participant counts.

The [browser checks](../dev/check-acceptance.mjs) exercise keyboard focus, a browser accessibility tree, composition, touch emulation, reflow and rapid changes on a synthetic 100-source project. They record timing and memory for inspection. The session cache keeps at most three page renders within 12 MiB. This limit covers the cached R objects only. Observed usability, screen reader output, physical devices, representative libraries and recovery drills still need review before gate 17.

### Release criteria

- **Understandability.** At least four of five participants per relevant group complete each assigned task without help. Record the first wrong turn, time, assistance and whether they can explain the decision. This small trial can reveal friction. It cannot establish universal usability.
- **Critical mistakes.** Zero lost drafts or notes, wrong-target saves, unintended external transmissions, accidental paid starts, silent file edits or false test passes. Reproduce each critical issue, add a permanent fixture, fix it and repeat with fresh participants.
- **Accessible operation.** Complete every core journey using keyboard alone. Check a screen reader, text composition, touch, a narrow viewport and 200% browser zoom. Verify restored focus and readable alternatives for evidence and diagrams.
- **Speed and memory.** On a recorded reference laptop and representative library, target visible feedback within 100 ms, 95th percentile warm page changes within 500 ms and cold local opens within two seconds. Exercise 100 rapid citation changes. Require zero extra windows or stale page paints. Start with at most eight cached page images plus a byte ceiling. Compare retained memory after repeated passes and reject continuing growth. Report measurements and adjust targets explicitly if needed.
- **Resilience.** Restart while editing a note, proposing a change, dispatching work and publishing an export. Verify complete recovery or a clear unresolved state. Simulate delays, duplicate clicks, revoked permissions, missing records, unsupported versions and offline operation.

## 11. Review decisions and verification

Three independent walkthroughs covered research usability, engineering and regression protection. A separate evaluator resolved the competing priorities. The reviews used the existing plans, code and examples. They did not involve test participants.

| Tension | Final decision and reason |
|---|---|
| Powerful diagram versus readable document | Use a compact linked strip while working and expand the full diagram on demand. Keep the text visible. |
| Fewer controls versus discoverability | Give the current task one primary action. Keep Back, the scoped Ask action, settings access, Stop and required approvals easy to find. Double-click remains optional. |
| Complete foundations versus early feedback | Keep the delivered A1.01 workflow usable offline. Require migration and spending controls before the live trial. |
| Rapid changes versus regression protection | Show focused results as they arrive. Require complete independent checks on the exact candidate before acceptance. |
| One release versus separate repositories | Maintain a single sequence and test the version pair. Keep app code and its dependencies separate from package releases. |

**What the original harnessr audit verified.** At `f35d9e67`, 25 selected R files ran against an isolated installed package. The 359 test cases produced 5,271 passing expectations with zero failures, errors, warnings or skips. Eight independent Python reader storage tests passed. The [job-boundary check](../../harnessr/_plan/plan-audit/check-job-boundaries.R) reproduced the shared-directory problem, distinguished a normal watch return from a stopped run, refused incompatible resume and verified successful recovery without source edits. See the [verification record](../../harnessr/_plan/plan-audit/ui-review-checks.md) for scope and repeat instructions.

**What remains unproven.** The offline UI has passed local browser checks. Performance on representative libraries, full historical defect coverage, the first hosted run of the new application checks, coordination with older servers, clean-machine release compatibility, external provider behavior and first-time usability still need evidence. The [earlier code audit](../../harnessr/_plan/PLAN_REVIEW.md) remains the baseline for package facts. This plan supersedes its proposed layout and application sequence.

**Decisions ahead.** Test whether people can follow an attempt to its inputs and check several passages without losing their place. Retain the offline rehearsal as the baseline. Resolve the package prerequisites before requesting any live trial approval. Keep the repositories separate and coordinate changes through this plan. Provider selection, live budgets, the detailed control inventory and final release remain separate decisions.
