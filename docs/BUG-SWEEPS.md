# Milestone bug sweeps

Start a dated entry for each milestone, including a milestone that ends in an offline prototype. Section 6 of the [development plan](PLAN.md#6-regression-protection-for-every-code-change) defines the checks and what blocks progress. Preserve the exact tested commit and case results with the local check records.

## 26 December 2026 · Milestone 4 · Offline review controls

**Scope.** The starting point was `dcb7756`, version 0.0.1.9003. The sweep covered the new controls and the earlier reader, recovery and coding replay paths they share. The corrected build is 0.0.1.9004. The three earlier milestones share this retrospective check. They did not have separate recorded sweeps.

**Where the cases came from.** Reviewed the 116 entries in the [harnessr error register](../../harnessr/_plan/analysis/ERROR-REGISTER.csv), the [correctness review](../../harnessr/_plan/analysis/ERROR-REVIEW.md), the earlier [reader tests](../../harnessr/_research/CodingHarness/_library/reader/test_reviews.py) and RV01 through RV24. Screened the 534-row historical index by area. The register includes refuted leads and scope limits. Its entries informed the reviewr scenarios below. The full harnessr suite and historical experiments were outside this application check.

| Scenario and precedent | Observed on the starting build | Required outcome and regression test |
|---|---|---|
| Misplaced database, earlier reader project isolation | Two projects using the same sample papers could show the other project's decisions and replace the current JSONL snapshot. | Check ownership before opening, publishing or restoring. A legitimate restored copy acquires its own identity. RV25 and RV13. |
| Stale evidence, E01, E08, E19, E46 and E61 | A working session still displayed changed extracted text, or accepted a review after a draft file changed. | Check the relevant step receipts when using a page or saving. Reject changes even at the same file size and modification time. RV26, RV05 and RV14. |
| Imported coding outcomes, E09, E77 and E89 to E91 | A previous verdict, planned count or earlier application flag could fill a missing field because R partially matched the name. | Read exact keys. Unknown values stay unknown. A missing required status stops import. RV27 and RV18. |
| Incomplete storage, earlier reader missing database check | Initializing an empty or unrelated database could replace a good export with an empty snapshot. | Refuse initialization and preserve the export. RV28 and RV04. |
| Paper identity, E32 and E54 | A decision using another paper's valid digest could be shown as verified. | Match the hash to the specific item and source index. Refuse inconsistent history. RV30. |
| Rapid navigation | Selecting a second citation and immediately reselecting the first left the second open. | Cancel superseded page and source requests. Exercise both sequences in the [browser walkthrough](../dev/smoke.mjs). |
| Missing tests, E14 and E21 | A simulated result log kept the same green total after omitting RV29 and adding its count to RV30. | Check the [case list](../dev/required-cases.txt) against individual results. Reject missing, duplicated, unregistered, skipped, empty, relocated or shortened cases. |

**Verification.** All 24 prior cases kept their 311 passing assertions. Running [RV25 through RV30](../tests/testthat/test-sweep.R) on the starting code gave 29 failing assertions in five cases. The no-match control RV29 already passed and retained all three unresolved sources. The corrected build passed all 352 assertions across 30 cases. The browser exercised page and source races, two-window conflicts, ZIP downloads and an independent reader. Existing cost and recovery cases include an interrupted worker, a pending cost across restart and a duplicate request. Test data was fictional. No live provider was used.

**Limits and next step.** This check used the local macOS, Chrome, R and harnessr combination. Large-library performance, other platforms, a human walkthrough and live provider behavior remain untested. The owner walkthrough and provider decisions in [section 9](PLAN.md#9-delivery-sequence-and-acceptance) remain open. A separate sweep is due after the next milestone, before advancing again.

## 26 December 2026 · Gate 4 extension · Larger local imports

**Scope.** The completed candidate was `78faecb`. Rechecked the historical register for wrong revisions, truncated input, duplicate names, interruption during publication and races between writers. The [import cases](../tests/testthat/test-intake.R) and [browser walkthrough](../dev/smoke.mjs) use synthetic documents.

| Check | Result and correction |
|---|---|
| E39, crash between publishing and cleanup | RV34 reproduced a hidden recoverable copy after a project paper went missing. RV35 reproduced a leftover copy after healthy publication. Compare the project and the staged files under the import lock. Retain the staged list with a fresh identity if the project is incomplete. Clean up only matching copies of a healthy plan. |
| Earlier reader save acknowledgements | The browser showed “Saved locally” during a pending change to the question. It now shows “Saving…” until the saved question matches. The test checks the server record and reloads the page. |
| E01, E06, E19, E31 and E35, changed input | RV33 and RV36 reject a late NUL and a same-length change with a preserved timestamp. Distinct documents with identical display names stay separate. A rejected upload leaves earlier copies in place. |
| E38, E71 and E75, concurrent updates | RV31 checks stale revisions across sessions. RV37 starts two independent R processes behind a shared start signal. A full check exposed a race creating the shared Imports directory. In five of 20 reproductions the second writer reported a folder error. The directory helper now checks the outcome of creation. All 20 retests produced one save, one stale list warning and an intact winning file. An existing regular file still stops creation. |
| Numbered files and changing limits | The initial implementation broke restoring as a copy. The original restore tests caught this before the milestone commit. RV32 additionally restores the tenth paper and twelfth finding with a page link and notes. RV06 and RV24 use the new rejection boundaries. RV24 still verifies all six original sources. |

**Results.** The candidate passed 388 assertions across 33 cases. The corrected build retains these cases and adds RV34 through RV37. The full check now includes an [offline measurement](../dev/measure-import.R). The initial 100-paper trial on this Mac included a 21,740,698-byte PDF of 180 pages and an 11,534,365-byte text file. It took about 1.8 seconds to stage and open from local files, 11.5 seconds for the scripted workflow and 0.29 seconds to reopen and list the review. The sampled worker peak was about 338 MiB. Loading page 179 took 0.23 seconds initially and 0.07 seconds on return. Backup, restore, reopen and export together took 2.1 seconds.

**Limits.** These are local measurements of mostly small synthetic files. The timing excludes browser upload and screen painting. The browser separately exercised mixed batches, a duplicate and an 11 MB file. Hardware, content and file layout affect performance. The full 512 MB workload, unusually dense documents, other operating systems and human usability remain untested. The next live trial still requires the owner walkthrough and separate consent.

## 26 December 2026 · Gate 5 · Local citation trial

The owner reported a successful gate 4 walkthrough and chose an offline trial. The bundled practice review keeps one unsupported claim, one accurate finding on the same page, a second pair and an unmatched paper. A separate local comparison used three already-coded PDFs. Their contents, identifiers and review projects stay outside the repository. No provider, transmission or spending was part of the trial.

**Candidate.** Version 0.0.1.9006 at `bd5db82` passed 462 assertions across 41 cases. During preparation, a comma after a quoted interval suppressed the PDF highlight. Ignoring that occurrence could also make another match look unique. RV38 reproduced three failures before the punctuation fix. RV39 to RV41 cover separate records, note privacy, missing pages, restoration and typography.

**Sweep.** Rechecked the previous sweeps, the earlier reader's persistence tests, the error register and the measurement tests in harnessr. The [new cases](../tests/testthat/test-sweep-coded.R) reproduced 28 failed assertions across four cases on the candidate. All data in the repeatable checks is fictional.

| Risk and precedent | Reproduction and retained check |
|---|---|
| Partial measurements, E86 to E88 | RV42 found substrings inside signed values, decimals, percentages, grouped numbers and longer words. Check both boundaries and overlapping occurrences. Preserve the actual matched text. |
| Revised statement, E01, E19, E32 and E54 | A PDF digest could stay valid when the reviewed statement or saved quote changed. RV43 checks the paper, record, statement, locator and quote before displaying or publishing the decision. RV44 rejects an earlier checkpoint even when the revised plan and recipe agree with one another. |
| Two-column pages, E08 and E19 | RV45 simulates an interleaved text layer. Retry on the original page in reading order only for a missing passage. An ambiguous match stays unresolved even if a second reading order has only one occurrence. |
| Clean recovery | The standalone restore script looked for worker limits outside the checkout. The app's in-process restoration tests missed it. The full check now runs the documented command and compares the restored plan with its original. |
| Reading position | Moving to a later citation could leave an earlier statement beside the correct PDF. Reproduced on item 11 in the [browser walkthrough](../dev/smoke.mjs). Keep the selected statement in view when switching sources and returning from a step. The existing exact-scroll check caught an intermediate 21-pixel drift. Restoring focus now preserves the previous coordinates. |

**Results and limits.** The corrected suite covers 498 assertions in 45 cases, the practice trial, standalone restore, coding replay, 100-file stress check and browser walkthrough. The separate local run located all six coded records on their three PDF pages. A font warning on one paper did not prevent rendering or locating the highlight. A correct locator is only a starting point for assessing support. The sample was deliberately small. It does not establish coverage of the source library, model quality, OCR quality, performance elsewhere or first-time usability. The formal provider trial remains outside the approved scope.

## 26 December 2026 · Gate 6 · Writing from evidence

**Candidate.** The starting editor at `4c4d795` passed 549 assertions across 48 cases. RV46 to RV48 exercise ranges, partial decisions, rework, moving linked paragraphs, undo, project copies and note privacy. The review revisited earlier navigation and integrity failures, the reader's concurrency tests and the harnessr error register. All automated cases use disposable projects with fictional evidence.

| Risk | Reproduction and retained check |
|---|---|
| Signed values and partial acceptance, E86 to E88 | A separated minus sign disappeared from comparison. Thousands, middle-dot decimals and exponents could split. The browser also allowed the two halves of a changed decimal to be decided separately. RV49 and the browser check keep a measurement together. These are text checks. They do not validate a statistical interpretation. |
| Outdated proposal evidence, E01, E19, E32 and E54 | Removing a citation or changing its source bytes at the same length and timestamp allowed acceptance of the old suggestion. RV50 requires rework after link changes and checks the original source and page again before acceptance. |
| Missing history, earlier reader storage cases | Deleting the last revision left an apparently valid earlier manuscript. RV51 checks an independently stored count written in the same transaction. Opening, reading, backup and export stop on disagreement. |
| Concurrent edits, E71 and E75 | The first implementation saved recovered paragraphs in separate transactions. Keep all recovered text in a single new version after the person chooses to preserve both. RV52 checks an existing review and stale retries. Two browser sessions check the saved result after reload. |
| Switching linked sources | The first linked source stayed open when selecting a second citation from the manuscript. The reader now changes the page in place and clears selection on return. The browser also tests returning to a text range, moving citations and retaining unsaved suggestions when closing the dialog. |

**Verification.** The [sweep cases](../tests/testthat/test-writing-sweep.R) reproduced 13 failed assertions in RV49 to RV51 on the candidate. RV52 adds migration and recovery coverage. The corrected build covers 578 assertions across 52 cases. The [browser workflow](../dev/smoke.mjs) exercises the scenarios above, checks the ZIP and verifies that rejected wording and private review notes stay outside the clean manuscript.

**Limits.** Direct typing changes the working text immediately and records a version after a pause. Suggestions require an explicit decision. History keeps full snapshots. Test longer manuscripts and recovery on other platforms before release. This check covers the local editor and does not evaluate model suggestions, semantic verification, multi-user collaboration or Word interchange.

## 26 December 2026 · Gate 7 · Local questions and settings

**Scope.** The owner approved the offline control labels, limits, selected context and human decisions. Candidate `ffcb9fa` passed 634 assertions across 55 cases. RV53 to RV55 compare manual and conversational changes, exercise pause and resume, and verify that questions exclude private review notes. The sweep revisited the earlier reader's storage and retry cases, the gate 4 to 6 sweeps and related entries in the [error register](../../harnessr/_plan/analysis/ERROR-REGISTER.csv). Tests use disposable projects.

| Risk | Reproduction and retained check |
|---|---|
| Two windows and interrupted starts, E01, E71 and E75 | A delayed view could pair older settings with the newest file hash. A legacy pause request could also overwrite a plan after its recipe was fixed. RV56 binds the version to the displayed values and checks that a rejected launch leaves the file intact. The browser saves a competing revision and checks that the older preview fails. |
| Changed inputs at launch, E19, E32 and E54 | The worker could start with a plan changed since dispatch. RV57 replaces the plan just before startup. The worker now compares the loaded plan with the dispatched version before gathering a page. |
| Misleading history and project ownership | A changed or missing displayed difference passed validation. Restoring a copy left the original identifier inside a proposal. RV58 checks the displayed values against the recorded settings and verifies both copies. An old proposal cannot authorize a save in a new project. |
| Literal wording and numbers, E86 to E88 | Wording rules proposed edits inside direct quotations. Joining two excerpts ending and starting with 1 and 523 could produce a false match for 1523. RV59 protects quotation blocks and common quotation marks, compares numbers per excerpt and rejects ambiguous requests such as “Use 2”. |
| Reopening a question | Reloading reselected excluded excerpts. The browser now checks the last sent selection for the same version, asks another question and queues an earlier suggestion for a separate human decision. RV60 checks the fully coded case, restricted step history and the project conversation summary. |

**Verification.** [RV56 to RV59](../tests/testthat/test-context-sweep.R) produced 18 failing assertions on the candidate. The [browser test](../dev/smoke.mjs) reproduced the reselected excerpts separately. The corrected version passed 672 assertions across 60 cases, retaining all 634 prior assertions in their original cases. Full checks include the package build, local replay, backup and restore, 100-source import and browser walkthrough.

**Limits.** Number matching and wording rules cannot establish source support or preserve meaning automatically. The outline is a template. Unsent questions last only in the current tab and version. The checks cover the offline build on this Mac. Provider calls, spending and editing running workflows remain disabled.

## 26 December 2026 · Gate 8 · Independent checks and patch delivery

**Scope.** Candidate `6a35343` passed 731 assertions in 64 cases. [RV61 to RV64](../tests/testthat/test-patch.R) cover changed case membership despite equal totals, expected failures, missing and unstable cases, staged and uncommitted work, stale decisions, stopped checks and exact downloads. The sweep revisited the earlier reader's stale writes, previous sweeps, harnessr's [error register](../../harnessr/_plan/analysis/ERROR-REGISTER.csv) and the distinction between an aggregate run status and independent evidence.

| Risk | Reproduction and retained check |
|---|---|
| Numeric precision, E86 to E88 | A return value just above 1 was rounded to 1 on its way to the independent comparison. That candidate passed incorrectly. RV65 retains 17 significant digits and checks that lossy manifest values are refused. |
| Wrong source, E01, E19, E32 and E54 | The first version discarded the patch's blob IDs. Git could relocate identical text from a different line. RV66 verifies both supplied blob IDs and hunk ranges. RV68 omits a prior insertion and verifies the selected hunk against its original coordinates. Replaying the delivered diff in a separate index must yield the same tree. |
| Missing or stale evidence, E71, E75, E89 and E91 | A deleted history could leave a download enabled. Changed results blocked delivery but still appeared approved. RV67 checks the current attempt, its predecessor history and saved results on reopen and download. The browser changes a selection in a second window while approval is open in the first. A fresh check is required even after returning to identical bytes. |
| Isolation and test coverage | RV69 blocks an unsupported call and a changed file with an untested function. The [registration check](../dev/check-registration.R) exercises the local command, refuses a contract in the checkout and checks the original index afterward. |
| Multiple local builds | Four older listeners left no port for this build. The [launcher check](../dev/check-launcher.sh) substitutes local test responses and verifies that the launcher finds and reuses the new build without stopping earlier sessions. |

**Verification.** The first [sweep cases](../tests/testthat/test-patch-sweep.R) produced 11 failing assertions on the pinned candidate. The final suite passed 758 assertions in 69 cases, retaining all 731 prior assertions. The browser checks cover desktop and narrow views, closing during a check, interrupted approval, two windows and byte-for-byte delivery after reopening. All projects were disposable. The full checks also covered the package build, scripted harnessr replay, a 100-source import, the reader, writing, settings, export and restore.

**Limits.** The tested runner is for trusted local registration and the documented scalar R subset on this Mac. The restricted processes use the macOS sandbox and evaluate only validated expressions. This does not certify a general repository, package build or arbitrary test command. No model, externally hosted service, branch update or push was used.

## 26 December 2026 · Gate 9 · Linked workflows

The offline candidate `cdf9b34` passed 812 assertions in 74 cases. [RV70 to RV74](../tests/testthat/test-workflow.R) cover selective restart, coded inputs, reference corrections, independent decisions, discussions, inherited spending and templates. The first package check flagged a non-ASCII separator in R code. Escaping it cleared the warning. The sweep repeated the [earlier reader checks](../../harnessr/_research/CodingHarness/_library/reader/test_reviews.py) for changed sources and stale writes as local scenarios. It also revisited the previous sweeps and the [harnessr error register](../../harnessr/_plan/analysis/ERROR-REGISTER.csv).

| Risk | Reproduction and repair |
|---|---|
| Missing records, E77 and E89 | RV75 removed the saved recipe and one receipt. Opening settings could enable editing and launch validation could reconstruct missing records. Revisions now require their original frozen definition and receipts. |
| Wrong result after recovery, E01, E32 and E54 | RV76 replaced an output and its sidecar together. The changed page count was accepted for resume and comparison. The worker records receipt hashes in each attempt. Resume, comparison and revision now check those hashes. Runtime checks include the installed harnessr code, PDF engine, locale, package versions and worker files. |
| Unavailable simulated funds, E71 | RV77 restored just a revision into a clean folder with a pending reservation. The command line restore still looked for the original ledger. A standalone restore uses the snapshot and retains the hold and remaining balance. Ordinary linked runs share the original ledger. |
| Unreadable template | RV78 interrupted a template save by substituting truncated JSON. The run list failed to open. It now counts and skips unreadable templates while refusing to apply them. The browser applies a good template alongside the broken file. |
| Misdirected links, E19 and E54 | RV79 supplied duplicate original positions, a wrong receipt name and a missing version. The loader now checks these fields alongside the fixed input graph. |
| Stale preview, E08, E19 and E75 | RV80 changed the allowance and separately changed a source without changing its size or timestamp. Both stale saves already failed. Removing the affected paper permitted a new full run. Simultaneous contention remains a separate test. |

The [six sweep cases](../tests/testthat/test-workflow-sweep.R) exposed 11 failing expectations and two errors on the pinned candidate. All 28 assertions passed after repair. The full suite passed 840 assertions in 80 cases, retaining the preceding 812. It exercised the installed package, a scripted harnessr replay, the 100-source import, restore, patch registration and browser checks. The browser verified preview and edit, a separate start, reopening, comparing both directions, a saved discussion and template application. The preview was inspected at 360 pixels and the comparison at 1,150 pixels.

A disposable run on three already-coded harnessr papers preserved all three claims, findings, page numbers and passages when repeating Draft. Removing one paper restarted Gather and retained both remaining matches. This checks reproducibility only. The application does not assess scientific support automatically. The workflow has a fixed order. No live provider, spend, external transfer, general pipeline editor or human usability study was involved.

## 26 December 2026 · Gate 10 · Recorded workflow inspector

**Candidate** `d09fa11` passed 912 assertions in 86 cases. [RV81 through RV86](../tests/testthat/test-map.R) exercise typed connections, per-attempt checkpoint ownership, implicit operations, form and local question parity, imported coding summaries and independent patch evidence. The review covered the previous sweeps, the [earlier reader tests](../../harnessr/_research/CodingHarness/_library/reader/test_reviews.py) and the [error register](../../harnessr/_plan/analysis/ERROR-REGISTER.csv).

| Related issues | Reproduction and retained fix |
|---|---|
| Missing events, E77, E89 and E91 | A gap joined an Extract event to Screen. Two recorded starts produced a single apparent duration. RV87 breaks attribution at the gap, keeps separate boundary events and withholds unsupported totals and invalid times. |
| Changed inputs, E01, E08, E19, E32 and E54 | Missing pages, an edited excerpt and a same-size source replacement still looked complete. RV88 checks original bytes, the confirmed stage and its side files. Show affected dependencies and disable changes while the chain is broken. |
| Wrong attempt, E71 and RV76 | A shortened attempt record borrowed outputs beyond its last step. A changed plan could be shown alongside earlier results. RV89 checks the saved range and workflow identity. RV93 requires a unique matching receipt before linking to the producing attempt. |
| Damaged history, RV78 | One truncated attempt prevented inspecting the rest. RV90 isolates unreadable entries and refuses their details. The raw parsing message stays off the page. RV92 covers earlier runs without timings, fingerprints or saved receipts for each attempt. |
| Patch selection, RV67 and RV68 | A required test can cover a file outside the selected changes. RV91 resolves the specific hunks for each attempt and offers no dead jump for an unchanged file. A changed result loses its confirmed status. |
| Browser return and editing | Editing a preview again replaced the proposed minimum with the old value. The browser test failed with 1 instead of 2. It now preserves the proposed value and the question. The same test checks a paused run, an implicit input, both preview routes, map and list navigation, return to a PDF page and return to a scrolled patch. |

The first six [sweep cases](../tests/testthat/test-map-sweep.R) produced 16 failed expectations and one test error on the candidate. The seven final cases added 43 passing assertions. All 955 assertions in 93 cases passed with no skips, failures or warnings. The full offline check included the installed package, registration, replay, browser tests, backup, restore, export and a mixed 100-source project. The import fixture now checks the recorded Screen and Extract counts and measures map preparation separately.

**Limits** include a fixed review graph and a small set of approved controls. Summary-only coding imports cannot supply individual call timings, source code or private log content. An event log can describe a run without proving that its evidence supports a claim. Human acceptance and release testing are still open. No provider or paid service was used.

## 26 December 2026 · Gate 11 · Source library and linked evidence

**Candidate** `fef253f` passed 1,028 assertions in 99 cases. [RV94 to RV99](../tests/testthat/test-library.R) cover editions, duplicate aliases, cross-page passages, extractions, rechecks, correction previews, undo, source restoration and exports. The sweep revisited earlier [reader tests](../../harnessr/_research/CodingHarness/_library/reader/test_reviews.py), the previous sweeps and the [error register](../../harnessr/_plan/analysis/ERROR-REGISTER.csv).

| Related failure | Reproduction and retained check |
|---|---|
| Changed sources, E01, E08, E19, E32 and E54 | RV100 replaced the statement’s paper at the same size and timestamp. A link to another file still appeared current. Check both versions in the library and export. RV105 blocks restoring a removed link when its paper has changed. |
| Stale actions, E71 and E75 | RV101 checks the set of link IDs presented to the reviewer before accepting a decision. A second window can change the links without changing the verdict revision. RV103 refuses to undo across an independent correction, even when the values later match. These are interleaved saves, without a claim of simultaneous contention. |
| Incomplete records, E77 and E91 | RV102 detected an altered quote and deletion of the newest event. Store a count and checksum in the same transaction. RV106 checks reference revisions and source hashes and exercises a changed page file between preview and save. |
| Imprecise PDF location, RV88 | RV104 uses a repeated substring that can also occur as a whole word. Highlight the chosen text range and withhold uncertain PDF placement. Search in overlapping chunks to avoid allocating every offset in a long repeated string. |
| Writing and migration, RV13, RV23 and RV46 | RV107 shows that a new passage can supply a quotation or a number omitted from the original citation. Inspect current wording, flag unavailable sources and include extra pages in Markdown. A manually entered value cannot supply missing evidence. RV108 restores an earlier database with no library and confirms that the original decisions stay intact. |

The [sweep cases](../tests/testthat/test-library-sweep.R) produced 22 failed expectations and one test error on the candidate, including a missing stale-link check. The nine cases add 50 passing assertions. The complete suite has 108 cases and 1,078 assertions. Browser checks cover selected wording, repeated matches, PDF page jumps, a second source, changing a batch preview, undo, reopening, preserved notes, the version 2 reader and relinking a displaced PDF. The full offline check includes package installation, registration, scripted replay, the mixed 100-source exercise and backup restoration.

**Limits** include exact normalized text, a project-specific library and one preferred file per group. Title and DOI matches are suggestions. Reviewers choose the relationship and reconcile fields. Existing editions stay distinct and an exact copy is required for restoration. The app cannot determine scientific support, run OCR or reconcile external catalogues. Other platforms, larger working libraries and human acceptance remain open. No external dispatch or spending was enabled.

## 26 December 2026 · Gate 12 · Provider rehearsal

**Candidate** `5099da7` passed 1,154 assertions in 115 cases. [RV109 to RV115](../tests/testthat/test-provider.R) cover one-time approvals, exact text, masking, expiry, changed prices, retries, recovery after a lost reply and two R processes contending for one shared allowance. The review revisited the previous sweeps, [earlier reader cases](../../harnessr/_research/CodingHarness/_library/reader/test_reviews.py), [error register](../../harnessr/_plan/analysis/ERROR-REGISTER.csv) and package governor and recovery tests. The scripted model runs in process. It has no external transport or real key input.

| Related failure | Reproduction and retained check |
|---|---|
| Changed inputs, E01, E19, E32, E54 and RV116 | Replacing the source and its plan hash let an earlier quote pass. Match the saved recipe, page evidence and current file. RV123 rejects even a byte-identical page file reached through a symbolic link. RV124 removes an approved link from a two-paper request before approval. |
| Unknown costs and receipt identity, E28 to E30, E53 and E72 | Deleting an attempt made its hold look like a manual reservation. A plausible edit to a cost or outcome survived reopening. RV117 and RV118 require matching records and a separate checksum for each transition in the same transaction. Refuse to publish a damaged backup or settle an unconfirmed identity. |
| Permission and timing, E70, E71 and E76 | RV119 revoked access during the last scope check. The mock was called once. Check permission again immediately before the call and settle a cancelled attempt at zero. RV121 exercises clock rollback, changed inputs and changed retry limits separately. |
| Lost replies and shared limits, E73, E75 and RV77 | RV120 captures the actual adapter input and simulates an exception. The maximum remains held without saving the reply. Evaluate the session before reading its clock so a newly opened session reports the correct hold. RV125 covers a zero-cost reservation between preview and approval and a switch to a related project. |
| Sensitive content and child processes | RV122 caught an unmasked private key assignment. Check common credential patterns and use the package guard for known credential values. A clean R child sees no planted variable. Input masking is an aid to manual review and cannot guarantee removal of every private fact. |
| Reusing a rejected approval | A browser check found the approval button still enabled after a price change. Disable the consumed choice. Let the person return to the same selected range and request a fresh preview. The script exercises denial, a separately approved retry, a timeout, a restart, reconciliation, revocation and return to the same PDF page. |

The initial eight [sweep cases](../tests/testthat/test-provider-sweep.R) produced 21 failed expectations and one test error on the pinned build. The ten final cases add 59 passing assertions. The application suite covers 125 cases and 1,213 assertions. The full offline check includes the installed package, registration, scripted replay, mixed 100-source exercise, recovery and the browser.

**Package pairing.** Against installed harnessr 0.9.0 on this Mac, seven offline files passed 1,086 assertions in 92 cases. Run `testthat::test_dir("tests/testthat", filter="^(core-governor|doc-stop|hardening-secrets|mock-modes|fix-governor-cost|secret-canary|governor-loop)$", package="harnessr", load_package="installed")` with `NOT_CRAN=true` from harnessr. No public package code changed. The document stopping test covers screening decisions. Budget stops are exercised by the governor tests.

**Limits.** The rehearsal restricts review and chat to selected local text, an in-memory test credential and a fixed fictional tariff. It cannot send files or make a purchase. It does not test live authentication, remote prices, network behavior or real reconciliation. The existing local workflow and paragraph rules remain free. Gate 13 needs its own prerequisites and explicit approval.

## 26 December 2026 · Gate 14 · Offline writing tools

The public baseline at `984cce2` and the earlier baseline at `1cc550f` each passed 1,213 assertions in 125 cases. The first writing build, `9fa9b86`, added [RV126 to RV129](../tests/testthat/test-writing-assist.R). Those cases exercise alternatives, separate approval, quotation ranges, undo, export, reopening, restored copies and moved citations. The browser exposed an old dialog control during a new request. The sweep revisited the earlier reader tests, the harnessr error register, RV49 to RV51, RV59, RV116 and RV123.

| Scenario | Reproduction and correction |
|---|---|
| Checking a draft | “Check this draft” could offer new prose. RV130 separates requests to check text from requests to write it. |
| Changed source or selection, E01, E19, E32 and E54 | A moved page file and an incomplete proposal could pass through review. RV131 and RV132 cover missing fields, changed options, stale versions and altered originals with the same size and timestamp. Rebuild the selected option and check its evidence again before accepting. |
| Wrong source or unit, E86 to E88 | A neighboring citation could supply the missing figure. RV133 compares the selected range with its own passage and flags changed links. RV134 distinguishes hours, percentages, percentage points, signs and squared units. Direction warnings need a reader to interpret them. |
| Wording outside a selection | Selecting one phrase could queue an edit elsewhere. RV135 keeps the quotation and word boundaries of the full paragraph, then filters suggestions to the selected range. |
| Returning from a source | The browser previously found an Accept button from a closed dialog. A long reply also scrolled Close out of view at 360 pixels. Clear closed controls, scroll the contents separately and check that Close remains reachable. Visit a page before sending the question and after reopening the accepted draft. |
| A question reopened on a different paragraph | In the combined build `f279d59`, a late selection event selected paragraph 3 after focus moved to paragraph 1. The browser test reproduces this on `707ffa7` and checks the heading before looking for a saved answer. Save the final selection on blur and ignore delayed selection events from inactive editors. |
| Package compatibility | The original coding replay expected the release version even on the development package. The two reviewed fixtures differ only in the recorded version. Compare the full replay for each installed version. An unregistered version fails the check. |

[RV130 to RV134](../tests/testthat/test-assist-sweep.R) reproduced 16 failures on `9fa9b86`. RV135 reproduced seven more before the selection fix. The corrected suite passed 1,314 assertions across 135 registered cases, with no skipped cases, failures or warnings. Every earlier case kept its file and assertion count. The [browser checks](../dev/smoke.mjs) cover the dialog and PDF round trip. The [public examples](../dev/check-pages.mjs) run offline at four widths.

A project and backup created on `984cce2` retained a private note, an earlier suggestion, the manuscript and its citation. Repeated the older migration and interrupted mock checks. The paired harnessr build at `0e674df8` passed 1,553 assertions across 127 selected cases. Local check records identify the exact build and dependency versions.

**Limits.** The exercises use fictional papers on macOS. Local rules can quote a passage and flag a mismatch. They cannot establish support or replace a reader’s judgment. Gate 13 remains blocked. Live writing, a mapping to harnessr synthesis revisions, first-time user testing and release approval remain open.

## 26 December 2026 · Gate 14 follow-up · Decision recovery and measurements

I ran [RV136 through RV146](../tests/testthat/test-followup-sweep.R) against `ef276c8` with disposable copies of the fictional projects. Of 72 new assertions, 53 failed on that build. The [browser test](../dev/smoke.mjs) also offered a change of sign separately from the rest of a measurement.

| Earlier risk | What the new tests cover |
|---|---|
| Misplaced or lost decisions, RV25, RV28, RV30 and E01 | RV136 and RV138 delete the last verdict or move a finding’s note into a claim. Check the independent insert count, project, target and revision before showing the decision or updating the local agent’s file. Restore a good copy and confirm the latest verdict. |
| Conflicting copies, RV37, RV58, RV59, E71 and E75 | RV142 to RV144 and RV146 exercise upgrades, a delayed publisher, a missing counter and a valid older database. Keep a verified pre-upgrade copy. Serialize saves and compare the previous snapshot before replacing it. |
| Interrupted or mixed drafts, RV49 to RV51, E19 and E32 | RV137 and RV145 remove a middle revision or change its project or number. Check the sequence on read and save. Check each exported draft before publishing the history. |
| Wrong evidence, RV101, RV102, RV107, RV116 and E54 | RV140 and RV141 renew a citation on full replacement, put its footnote outside the quotation and check figures against current links on the same item. Removing the relevant result brings back the warning. |
| Measurements, RV126 to RV135 and E86 to E88 | RV139 distinguishes `-.5` from `.5` and `mg/kg` from `mg/mL`. The browser checks a full signed decimal, a dose and a time period as separate examples. Each must appear as a single decision. |

The follow-up adds 11 cases to the 135 earlier ones. The required suite now accounts for 1,386 assertions. The upgrade checks cover projects and backups from earlier builds, including `984cce2` and `ef276c8`.

**Limits.** An earlier loss can leave no trace if both the old database and its snapshot lack the decision. Keep full backups. The measurement checks recognize a limited set of units. They cannot determine whether a claim is true. These local tests use fictional papers and make no provider requests.

## 26 December 2026 · Gate 14 follow-up · Switching projects and recovering imports

[RV147 to RV152](../tests/testthat/test-navigation-sweep.R) produced 14 failed assertions and three test errors on `8b11026`. RV151 already passed and protects both cases of import recovery. The [browser scenarios](../dev/check-navigation.mjs) run on a disposable copy of the sample papers. The checks revisit project isolation in RV25, interrupted imports in RV31 to RV37, changed files in RV26 and RV123, and concurrent updates in E71 and E75.

| What went wrong | What changed and how to check it |
|---|---|
| A bad entry could hide every recent review. Opening a damaged project cleared the current source. | RV147 and RV152 check the question, identity and date fields. Keep the current view until the server has prepared the new project. The browser opens a broken review from a PDF, returns to the draft and follows the citation again. |
| A later visit in the same tab could overwrite a private draft. | Give each visit a separate draft slot. Leave an unfinished note, return, save a different note and reload. The first note stays available for recovery. Only the saved decision appears in `reviews.jsonl`. |
| A failed page jump could show page 2 with a page 1 label. One unavailable original could stop the whole review. | Update the number when the new page arrives. Move the paper away and retry after restoring it. RV149 also substitutes a directory and a symbolic link on macOS. The other paper stays readable. |
| Removing a duplicate import ID could delete the wrong staged copy. A damaged list could block startup. | RV148 checks the file type and ID before removal or publication. The browser checks that a broken list stays untouched, an existing review remains available and a repaired list can be reloaded. |
| An interrupted import could discard a different question about the same files. | RV150 and RV151 compare the trimmed question, paper names and file contents before clearing temporary copies. Keep a different question under a fresh project ID. |

The six cases add 35 assertions. The required suite now contains 152 cases and 1,421 assertions. A first focused run lacked the installed package used by the two R processes in RV37. The repeat installed the current build in a temporary library and kept the original RV37 checks.

**Limits.** The recovery checks use local copies on macOS. Reviewr can isolate an incomplete import. Reconstructing a missing paper or a damaged list still requires a good copy.

## 26 December 2026 · Gate 14 follow-up · Choosing the right paragraph

Both R package checks on `ceb883d` passed 1,421 assertions. The browser run with harnessr 0.9.0 then showed wording from the neighboring paragraph instead of the signed measurement under test. The typing helper changed text without focusing the field. It now focuses the field before typing and checks the source text before proposing a replacement.

The [editor checks](../dev/check-editing.mjs) reproduced three related problems with focused inputs on that same build. They move focus in the same browser event as a pending save so the test does not depend on network or processor speed.

- **Paragraph and range.** Clicking Cite, Suggest edits, Ask or Paragraph options and then moving focus could target paragraph 2 instead of paragraph 1. Remember the block and selected range at the click. After saving, match the text to that block. If it changed, keep the newer text and request a fresh selection.
- **Citation position.** Typing before a citation and immediately opening its details could select the earlier character range. Resolve the citation ID in the saved paragraph before selecting its wording.
- **Pending groups.** With a suggestion for 2015 still waiting, a new suggestion for 2026 could open the 2015 change. Start with the group returned by the save. Rejecting the new change must leave the older one available.

These browser checks supplement the 152 required package cases. They extend the earlier delayed selection, citation and stale version checks. A package pass alone did not qualify the earlier build.

## 26 December 2026 · Gate 14 follow-up · Finding tools and keeping your place

A first visit offered a paper question even when the person came to review code or metadata. The start screen now names four tasks. Papers remains the default. The other choices open existing tools. The design follows [Nielsen’s guidance on recognition, user control and minimalism](https://www.nngroup.com/articles/ten-usability-heuristics/).

| Problem | What the regression check does |
|---|---|
| Code and source corrections were hard to find. | [Chrome](../dev/check-layout.mjs) opens both code tools, keeps an unfinished paper question, and opens the library and workflow of a completed review. [RV153](../tests/testthat/test-workspaces.R) checks that a planned, unfinished or malformed attempt stays out of these two shortcuts without hiding other reviews. |
| Escape could close the source behind a workflow map. A shortcut could lead back to an unfamiliar menu. | Open a saved paper via Workflows, press Escape and check the paper and keyboard focus. Open a patch directly and return to the launcher. Keep Escape inside the [active dialog](https://www.w3.org/WAI/ARIA/apg/patterns/dialog-modal/). |
| Workflow controls pushed writing below the fold. | Use a [disclosure](https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/) after the review finishes on a narrow screen. Check the first claim and paragraph, including [reflow at 320 CSS pixels](https://www.w3.org/WAI/WCAG22/Understanding/reflow.html). |
| Page arrows were small and scrolling to a note hid the way back. | Enlarge the arrows to 44 pixels on narrow screens. Scroll to Notes and hit-test Back to draft. Check Close after scrolling through tools and the edit decisions at 320 by 480. See [target size](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) and [visible focus](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html). |

A separate macOS WebKit check opened the same coded example with a saved paragraph in `1b2c64c` and 0.0.1.9018. The numbers below give the distance in CSS pixels from the top of the document to each item. They include the header and the review question. They do not measure reading speed.

| Window | First claim, before / after | First paragraph, before / after |
|---|---:|---:|
| 320 by 640 | 808 / 569 | 913 / 490 |
| 360 by 780 | 764 / 517 | 873 / 488 |
| 768 by 1024 | 623 / 511 | 599 / 448 |
| 1280 by 800 | 622 / 484 | 608 / 436 |

In all four windows, the highlighted passage retained 15 rectangles and closing the source returned focus to the original citation. Back to draft stayed in reach at Notes in all four new layouts and none of the old layouts. At 360 pixels wide, Save review still requires a short scroll. The placeholder on white measures 5.08 to 1 and the green link on its light background measures 5.99 to 1 under the [W3C text contrast calculation](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html).

RV153 adds five assertions to the previous 152 cases. The required suite now covers 153 cases and 1,426 assertions. These are local browser and package checks. A session with new users, physical touch devices and screen reader testing remains open.

## 26 December 2026 · Pages checks · Cold browser startup

The [first check on 8ce46db](https://github.com/elkronos/reviewr/actions/runs/52049182422/attempts/1) expired before Chrome opened the first tab. The same commit passed on a second runner. The log did not establish why the first runner was slow.

Delaying Chrome by ten seconds reproduced the original failure locally. The [shared browser connection](../dev/chrome-pipe.mjs) now waits for Chrome to identify itself, create a blank tab and attach to it within a single 60-second startup window. Ordinary commands keep their eight-second deadline. A dead process or closed pipe fails the check immediately. The runner never repeats an action.

With the same delay, all four Pages layouts passed. The [offline checks](../dev/check-chrome.mjs) also cover a stalled launch, a missing process, a closed pipe, a late response and a switch between two tabs. They run in the Pages workflow and in the local package checks.

## 26 December 2026 · Public examples · Reviewing code and metadata

The [Pages checks](../dev/check-pages.mjs) exercise five examples on a fresh browser profile with networking disabled. Open the links from the README at widths from 320 to 1280 pixels. Each link should select the named example. The page should explain reviewr and harnessr before introducing the fictional report.

- **Code.** Compare the same two changes and expected values as the [local patch example](../inst/fixtures/checks.json). Selecting both files fixes one failure and introduces another. Change selection should focus the file that broke a test. Try all four combinations. Only the change to `R/a.R` passes both cases. Any selection change must clear the previous results and approval.
- **Metadata.** Preview a manual edit and the two corrections from page 1. Empty fields, an unchanged record and a preview must leave both citations untouched. Save, switch examples, then undo. The claim and manuscript should use the same reference throughout. The verdict, tracked edit and PDF should stay intact.
- **Return and reset.** Follow a citation and return to the same control. Switch examples without losing a decision. Reset all to restore the sample, including the original file selection and source details.

The public demo uses fixed results and in-memory sample records. The local app runs the supported R checks and stores review history. The browser tests cover the demo interactions.

## 26 December 2026 · Gate 14 follow-up · Evidence and source corrections

The 153 existing cases passed on `4ffbf92`. Each of the six [new regression cases](../tests/testthat/test-evidence-sweep.R) failed on that build. The focused repeat on 0.0.1.9019 passed all 40 new assertions. The required suite now has 159 cases and 1,466 assertions.

| What went wrong | What to check |
|---|---|
| After choosing an occurrence in Harbor.pdf, a blank form for the Maple claim could reuse the Harbor passage. | In the [browser check](../dev/smoke.mjs), switch claims after choosing a match. A new form needs its own match. Inspect a passage across two pages and return to the same form. The selection should remain available. |
| The library could show page 2 with 7 in the page box and report an error about writing. | RV158 and the browser check cover invalid page numbers. Temporarily replace the PDF during a valid jump. Keep the original number and highlighted text until the requested page loads. Restore the file and try again. |
| Two copies could agree on the verdict, note and revision but disagree on a result page or supporting passage. | RV154 and RV155 extend RV146. Compare the saved evidence before replacing `reviews.jsonl`, exporting or making a backup. A later change to a link can still flag the decision for review. |
| Losing one correction from a batch could leave two different publication years in the library and the export. | RV156, RV157 and RV159 extend RV102 and RV106. Compare each batch with the corresponding reference revisions. Exercise undo, an independent correction, a restored copy, a missing row and loss of either table. |

These checks use temporary projects and fictional sources. They cannot establish which of two conflicting copies is correct or identify an earlier link that a reader saved by mistake. Compare the sources and keep both copies until you resolve a conflict.

## 26 December 2026 · Gate 14 follow-up · Checked quotations

The baseline was `2726d6c` with 159 cases and 1,466 assertions. Version 0.0.1.9020 adds [RV160 through RV165](../tests/testthat/test-editorial.R). They cover both harnessr 0.9.0 and the 0.9.0.9000 build with selected repairs. The full manifest requires 165 cases and 1,539 assertions on each. Keep the tested commit, per-case comparison, package versions and screenshots with the local check records.

The first pass showed a duplicate number warning on a phone, offered a quotation from a passage without numbers and accepted an altered starting revision. The focused repeat passed all 73 assertions after the fixes.

| Risk | Regression check |
|---|---|
| A click replaces the draft or creates duplicate suggestions. | RV160 and the [browser walkthrough](../dev/smoke.mjs) check the unchanged sentence, saved proposal, narrow display, rejection, explicit acceptance and return to the PDF. Show one warning when the citation covers the paragraph. |
| The quote loses its page, moves the footnote inside the quotation or exposes a private note. | RV161 follows a Unicode range through backup, restoration, acceptance, Markdown, JSON history and undo. Check claim and finding verdicts independently. |
| Ambiguous wording or stale evidence reaches the manuscript. | RV162 and RV163 cover partial selections, overlapping links, missing figures, extra passages, edited paragraphs and replacement of a PDF at the same size and timestamp. |
| Edited proposal data bypasses review. | RV164 and RV165 compare the starting revision, original queued change and a fresh check. Change a saved field in the original row. Verify that a separate paragraph survives acceptance and an overlapping edit needs a new decision. |

The fixtures exercise local numeric checks. No trial of generated prose or assessment of scientific support took place.

## 26 December 2026 · Gate 15 · Offline repository workflows

The pinned baseline was `88a66ee` with 165 cases and 1,539 assertions on both harnessr 0.9.0 and 0.9.0.9000. The [eight new cases](../tests/testthat/test-repository.R) add 88 assertions. The full manifest requires 173 cases and 1,627 assertions per version. Preserve the tested commit, file hashes before and after, per-case comparison, screenshots and both package reports in the local check records.

Revisited the gate 8 and 10 sweeps, including RV61 to RV69, RV86 and RV91. The harnessr register entries on stale inputs (E19, E32 and E54), retry scope (E71 and E75), precision and evidence (E86 to E91) informed the checks. Registration uses the public saved run files. No package changes or live calls were needed.

| Scenario | Regression protection |
|---|---|
| A failed report with passing numbers or duplicated sections could pass. A late result could authorize approval. A removed receipt still appeared in the review. | RV166 and RV167 produced eight failing assertions before the fix. Reject ambiguous reports, enforce the completion deadline, withhold stale comparisons and require a fresh run. |
| A stop saved just before an interruption could be ignored when a result was already on disk. | RV173 failed three assertions before repair. Reopen with the stop marker present, retain an incomplete attempt and start a separate retry. |
| A repair could omit tests for the restored files, borrow a verdict or lose a previous request. | RV168 and RV169 exercise the mixed example and a replacement patch. Preserve the base and manifest, block a stale or duplicate request, require every case on both versions twice, and approve the new bytes separately. |
| A table could turn a code into a number or change an untested cell. Function inputs can lose precision or disagree with the argument list. | RV170 and RV171 check text identity, keys, columns, coverage, arity and transport precision. Unsupported inputs block qualification. |
| A recorded pass might be mistaken for an independent check. | RV172 checks limited summaries, missing or mismatched records and matching by result bytes. The [scripted replay](../dev/record-replay.R) registers a real local result and runs the checks. The [browser exercise](../dev/check-repository.mjs) follows the result to its task, a failure to its hunk and a repair back to the request. |

The [runner limits](GUIDE.md#supported-checks) apply. Tests use disposable Git repositories. The task records what the registrar received. The original run files must come from a trusted source. These checks do not establish full repository coverage or evaluate live coding assistance.

## 26 December 2026 · Gate 16 · Offline navigation and acceptance checks

The baseline was `37259dd` with 173 cases and 1,627 assertions for each supported harnessr build. The [new cache cases](../tests/testthat/test-acceptance.R) bring the manifest to 175 cases and 1,639 assertions. Compare each existing case on harnessr 0.9.0 and 0.9.0.9000. Preserve the exact revision, package reports, screenshot set, timings and memory series with the local check records.

Revisited RV08, rapid navigation from the milestone 4 sweep, the writing and source correction sweeps through RV165, the earlier reader's recovery and concurrent save tests and harnessr register entries E19, E32, E54, E61 and E75. The offline review used the local history and register. It did not refresh online issues.

| What the starting build did | Regression protection |
|---|---|
| A cached page kept four boxes after the quote narrowed to one word, moved off the page or disappeared. The cache counted images only. | RV174 failed all three changes. RV175 checks least recent eviction by bytes, an oversized render and a failed retry. Check the original file before lookup. |
| Opening the first citation left the busy indicator in a hidden panel. Each superseded click requested another render. | Show the destination immediately. Keep only the most recent waiting request. The [browser check](../dev/check-acceptance.mjs) monitors panel replacements and window creation during 24 bursts of 100 changes. Displace the PDF during a switch and require the next source to open. |
| Page boundaries, Enter in the number field and saving a review moved keyboard focus to the document body. Text view could target a hidden PDF box. | Exercise keyboard navigation, a below-fold quote, accessible page labels, touch emulation, reflow, save and return. Check the active element at each transition. |
| Pausing during Japanese text composition saved an intermediate manuscript revision. | Use browser composition events across the autosave delay. Require just one revision, the committed text and the same version after reload. |
| A combined success count could mask a missed task in one group. | [Worksheet tests](../dev/check-study.R) check missing or duplicate records, mixed revisions, ineligible participants, the threshold per group and task, and critical events. Synthetic test results never enter a human study. |

**Still open.** Run the [first-time sessions](ACCEPTANCE.md). Inspect real screen reader output, physical touch controls, representative project sizes and recovery before release. Automated observations alone cannot close gate 16.

### Gate 16 follow-up · Confirming a stop

On `71fabf7`, the practice job's header said “Review stopped” while the unfinished step said “Waiting for this step to finish.” The [browser regression](../dev/check-acceptance.mjs) reproduced that mismatch with the 80-source plan. Version 0.0.1.9023 uses the workflow's step state in the detail pane and announces a pending request separately. Require the header, step, accessible label and resume action to agree both before and after reopening. Repeat the complete sweep on the corrected revision.

## 26 December 2026 · Gate 17 · Offline installation and recovery

Use `14c2122` as the baseline on harnessr 0.9.0 and 0.9.0.9000. Its 175 cases accounted for 1,639 assertions per build. Keep those cases unchanged. [RV176 through RV182](../tests/testthat/test-release.R) add 50 assertions. The release check requires 182 cases and compares each ID, file and assertion count. Keep the final commit, both run records and the comparison alongside the local bundle.

Revisited RV13 through RV18, RV25 through RV28, prior launcher and stop-state failures, and the local harnessr register. E01, E19, E32, E54 and E61 cover changed or misplaced evidence. E75 covers real contention. E14 and E89 cover missing tests and misleading success. This offline sweep did not refresh online issues.

| Failure or risk | Regression protection |
|---|---|
| A plan with a different engine started a worker before failing. A text value could pass as a schema number. | RV176 rejects an invalid schema and blocks dispatch before recording an attempt. The browser opens the mismatched plan, checks the disabled action and reopens the compatible plan. |
| Renamed manifest fields could stand in for required fields, or go unchecked. | RV177 checks exact identity, format, question and state before publishing any restore. |
| The restore path upgraded old projects even when the previous version needed the original files. A retry could replace the first rollback reference. | RV178 through RV181 cover original-format recovery, repeated opens, damaged backups and intervening edits. The installed check exits between writing the step receipts and publishing the plan. A fresh process verifies both restore paths, saved decisions, draft, citation, suggestion and run history. |
| The launcher selected a different workspace on port 8782. Older server builds could share the projects folder. | Exercise unrelated projects, HTTP errors and slow ports. RV182 checks server ownership, separate roots and lock release. Start two processes, check that the first still responds, then restart. |
| In a private install under a path with spaces the document worker lost its limits file and the patch checker returned incomplete. | Start both workers from their own directory. The [installation drill](../dev/check-offline.sh) runs the shipped package with the input libraries hidden, tests a failed install, a damaged archive and a missing dependency, and checks diagnostics for private paths. |

**Still open.** The temporary homes share one Mac and its system tools. The migration fixture contains synthetic data. Clean-system testing, a representative backup, human acceptance, independent package release checks and the release decision remain open.

### Gate 17 follow-up · Literal paths

The earlier harnessr [literal deletion test](../../harnessr/tests/testthat/test-unlink-literal.R) led to a paired-folder check on `8b8d8f3`. Clearing the staging list under `trial[1]` left that project's list in place and removed the list under `trial1`. Completing an upgrade had the same problem with its pending marker. RV183 and RV184 failed five assertions before the correction. Use literal paths for cleanup in the app and installer. The two tests bring the release check to 184 cases and 1,698 assertions on each harnessr version.

Repeat the full sweep on 0.0.1.9025. Keep the earlier results separate. In addition to the installed fixtures, create fictional reviews with `a8fe4ee`, `eb6b118` and `14c2122`, interrupt the first migration before publishing its plan and reopen each rollback copy with its originating version. Use private, disposable folders for all three.

### Gate 17 follow-up · Guide links in the Mac bundle

The release notes in the ZIP built from `f5bd6b1` used paths relative to the checkout. The installation guide sat next to the notes and the first-time study instructions require a checkout. Point to the local guide and link the moderator to the repository. Check every local file link in the three Markdown files after extraction and again after installation. This changes packaging only. Repeat the release checks on the new archive.

## 27 December 2026 · Gate 17 · Offline release infrastructure

The baseline is `6a760b9` with 184 cases and 1,698 assertions on each harnessr version. Retain all of them. RV185 brings the list to 185 cases and 1,700 assertions. Run the [paired release check](RELEASE.md#build-and-verify-the-bundle) from the committed tree. Preserve its ZIP, checksum, `release.json`, case tables, installation logs and browser observations outside Git. Verify the evidence again before using it. A failed or incomplete run keeps the release open.

The sweep revisited RV13 through RV16, RV176 through RV184, the reader's concurrent saves, the harnessr literal deletion test and E14, E19, E21, E32, E54, E61, E75 and E89 in the local error register. Online issues were outside this offline check.

| Reproduction or risk | Permanent check |
| --- | --- |
| Removing the NEWS entry from the checksum list and changing the file still allowed installation. An edited installed workspace still passed diagnostics. | Require every bundle file and verify the installed files against their recorded contents. Test both changes and a changed dependency with the same version. |
| A library named with brackets could silently select the similarly named library next door. On the baseline both assertions in RV185 failed. | Escape literal library paths for the worker. Use the private installer with user and site libraries hidden and run the document and patch workers from an installation path with brackets. |
| Raising one case count without changing the printed total passed the former case checker. | Require one complete matching summary. Refuse a shortened, moved, missing or duplicate case, a skipped case, a substituted count and an incomplete process. |
| Separate builds could produce different archives for each engine. A stale result could be mistaken for a new pass. | Build once, compare the tested ZIP and source package, verify the selected harnessr code, and write the final report only after both independent runs finish. Recheck the saved results against that revision and the archive. |

The private copy still depends on system software on the Mac where it was prepared. Hosted application CI, clean systems, signing, human acceptance and an independent harnessr release decision remain open.

## 27 December 2026 · Gate 17 · Whole-workspace recovery

The starting point is `9b2ca83` with 185 cases and 1,700 assertions per harnessr installation. The [workspace tests](../tests/testthat/test-workspace-recovery.R) add RV186 through RV192 with 71 assertions. The first candidate was `4f62d45`. The sweep reviewed the previous release and workflow checks, the older reader's eight storage tests and the local defect register. E01, E19, E32, E39, E54, E61 and E75 cover identity, changed files, interruptions and competing writers. The sweep stayed offline.

| Failure or risk | Permanent check |
| --- | --- |
| Restoring one review omits the original workflow family. A note or simulated cost could later reach the wrong copy. | RV186 restores a parent and revision with a shared pending reservation, corrected citation, manuscript, decision, draft, staged paper, template and code task. Settle the cost and edit a note only in the recovered copy. Compare both originals. |
| A lock file made an empty import tray look like a complete backup. Four RV191 assertions failed on the first candidate. | Exclude transient launch locks, keep actual database files and require saved work. Check the remaining import and its source after recovery. |
| The first installed recovery server answered on loopback but suppressed the address in Terminal. | Show the startup address. The [installer exercise](../dev/check-workspace.sh) opens the actual menu, checks the installed browser window and edits a note. Verify reload, separate browser position, date label, original files and a second backup. |
| A missing, extra or replaced file could pass a check of names, sizes or times alone. A running job, interrupted copy or existing destination could leave a partial restore. | RV187 through RV190 and RV192 compare contents and paths, reject active work, exercise interrupted staging and refuse links, nested targets and existing folders. Test a replacement with the same size and modification time. |

The [paired release check](RELEASE.md#build-and-verify-the-bundle) must account for all 192 cases and 1,771 assertions per configuration, including the installed recovery exercise. Keep the exact revision, archive, result logs, browser captures and comparison outside Git. These checks use fictional data on a prepared Mac. The backup checks file integrity. They cannot repair pre-existing damage. Clean systems, representative data and observed user sessions remain open.

### Gate 17 follow-up · Separate the installed browser test from the installer home

The first paired run at `0604774` stopped in the recovered window exercise on both configurations. The server responded to a local request. Chrome connected to the test driver but stalled while opening the same page with the temporary installer home. Changing only the home reproduced the difference. The browser now receives a dedicated temporary profile and an explicit list of launch settings. The server still runs with its disposable home and hidden user and site libraries. Both menu checks passed together after this change. Keep the original time limits, retain the failed logs and repeat the full check against the new archive.

### Gate 17 follow-up · Keep the Mac awake during paired checks

The run at `1c0823a` passed both package suites. The Mac entered idle sleep and both import workers exceeded their deadlines. The release runner withheld its receipt. Bind the system's idle-sleep hold to the runner PID and verify it ends on exit. This leaves the test limits, display settings and failure criteria unchanged. Keep the lid open. Repeat both configurations from a clean commit.

## 27 December 2026 · Gate 14 follow-up · Compare cited passages

The baseline at `551e649` has 192 cases and 1,771 assertions. Its writing check found 523 in Harbor and 320 in Maple without flagging that the numbers came from separate reports. The first comparison build was `7742e0e`. The sweep revisited RV100 to RV107, RV130 to RV135, RV139, RV141, RV160 to RV165, the earlier reader's eight storage tests and local register entries E01, E19, E25, E32, E54, E61 and E86 to E88. The sweep used fictional reports and stayed offline.

| Reproduction | Permanent check |
| --- | --- |
| A number from another paragraph or a typed extraction could be mistaken for page text. | [RV193 to RV196](../tests/testthat/test-passage-comparison.R) check the selected Unicode range, individual pages, signs, units, direction, quotes and the exported JSON. A cursor has no selected words. Check the draft, decision and private note after export. |
| The first build joined 17 at the end of one page with kg on the next. It also combined 81 and 234 into one figure. Four RV197 assertions failed. | Check figures and directions within individual pages for the citation and the paragraph. Keep a verified cross-page quotation intact. |
| Closing a page request and opening Project tools before the reply showed Harbor.pdf over the new menu. | The [browser exercise](../dev/check-comparison.mjs) issues both commands before a reply can arrive. Discard the previous view. Check PDF and text jumps, return focus, scrolling at 360 pixels, the selected words and the tools menu. |
| A repeated phrase could select the wrong occurrence. A changed source, bibliographic correction or later edit could leave the earlier comparison open. | RV194, RV195, RV198 and RV199 exercise the chosen occurrence, a changed file of the same size and date, the latest label, revision conflicts and missing originals. Refuse stale jumps. Never substitute another passage. |

The [paired check](RELEASE.md#build-and-verify-the-bundle) requires 199 cases and 1,845 assertions on each harnessr version, including 74 new assertions. Require the passage walkthrough in both browser logs. Keep the final commit, case comparison, captures, package logs and verification results with the private build. These checks cannot establish semantic support or replace a reader's judgment. Human sessions, a clean Mac and live assistance remain open.

## 27 December 2026 · Gate 16 follow-up · Search paper text

The baseline at `a3df5e3` had 199 cases and 1,845 assertions on each harnessr version. The first search build was `6a2e78a`. The offline sweep reviewed the previous passage comparison and library checks, the earlier reader's eight storage tests and the local defect register. E05, E06, E19, E20, E25, E32, E54 and E61 cover incomplete searches, source identity, stale results and the distinction between missing evidence and missing coverage.

| Reproduction or risk | Permanent check |
| --- | --- |
| A result might jump to the first occurrence, the wrong page or an unrelated paper. A query might expose a private note. | [RV200 to RV204](../tests/testthat/test-paper-search.R) exercise scoped searches, unselected papers, Unicode positions, repeated and overlapping text, literal punctuation, chunk boundaries, page turns, stale tokens, result groups, notes and a replaced original of the same size and date. Show missing text separately. |
| Opening the third match for x in the 11 MB text fixture was still running after 62 seconds. The viewer tried to count every occurrence for a PDF overlay. | Skip PDF positioning in plain text. Open a short window around the exact span and offer the whole page. The same local page call took 0.59 seconds after the change. The [browser exercise](../dev/check-paper-search.mjs) opens this match after paging through 100 papers. |
| The first build considered aaa unique in aaaaa. RV205 failed on the first occurrence. | Start a second search one character after the first match. Stop on any repeat. Keep the chosen text range and withhold the ambiguous PDF overlay. Check an unambiguous phrase on the same page. |
| An unfinished scan could look like an empty result. | RV206 requires a continuation before a result, rejects stale and cross-project requests and checks the last file. Both browser runs must return to the original page 179 after a search. |

The [paired check](RELEASE.md#build-and-verify-the-bundle) requires 206 cases and 1,922 assertions per configuration, including all 77 new assertions. Keep the final revision, logs, screenshots, case comparison and release record with the private build. Search operates within a page of extracted text. A numeric substring alone cannot establish support. Image-only pages, first-time user sessions and measurements on representative libraries need separate review.

## 27 December 2026 · Gate 17 · Application CI

The baseline at `2010fcd` has 206 cases and 1,922 assertions per harnessr version. The first CI implementation was `7ace1f0`. The review covered older failures involving omitted work, stale records, comparison against the wrong inputs and exit-only success (E14, E19, E21, E32, E54, E61 and E89). The [workflow checks](../dev/ci/check-workflow.rb) reject eleven variations, including a site-only trigger, an optional job and a missing report.

| Reproduction | Required outcome |
|---|---|
| A simulated pull request with its base SHA missing passed preflight. | [Check event identity](../dev/ci/evidence.mjs) before building and again before reporting. Refuse missing, malformed and zero comparison IDs for pull requests and merge groups. Check any supplied base against the required cases. |
| A machine with extra packages in R's system library staged only two dependencies. Four versions differed from the selected local copies. | Stage all required third-party packages. The [library check](../dev/ci/library.R) rejected the incomplete set at digest and verified all 53 dependencies on the test Mac. Derive the set again on every build. |
| A diagnostic printed the text of an arbitrary line starting with PASS. | Show only known stage labels and positions in tracked scripts. The [negative fixtures](../dev/check-release-tools.mjs) include unrelated text, a private path, missing engine results and swapped revisions. |
| A disposable installer might be mistaken for the pinned release. | Check the scope and both locks for release candidates. CI requires its own scope and receipt. Compare both installed engine hashes to the two source builds before reporting success. |

Run the [complete workflow](CI.md) from the final clean revision. Retain both package results, the exact archive, individual case comparison and navigation results privately. The first hosted run, including remote setup and runner availability, needs separate evidence.

## 27 December 2026 · Hosted checks and unattended browser tests

The [first hosted run](https://github.com/elkronos/reviewr/actions/runs/52164654339/attempts/2) stopped on both engines after the workspace check. The failure report omitted the separate R transcript. With the same 54 dependency versions the local stable package passed all 206 cases. The [diagnostic fixtures](../dev/check-release-tools.mjs) now check that the reporter extracts registered test locations, counts and case IDs from failed package checks and ignores private text, unrelated files and links.

In a separate local reproduction, Chrome connected but waited for macOS Keychain access before opening the app. The original command exceeded eight seconds. Changing only the test keychain setting let all three launches reach the home screen. [One launcher](../dev/chrome-pipe.mjs) now starts the examples, recovered workspace and full walkthrough with disposable profiles and a mock keychain on macOS. The [regression tests](../dev/check-chrome.mjs) cover both Mac and Linux launch settings. Browser deadlines and the normal app launcher are unchanged.

## 27 December 2026 · Workspace ownership

The [installed server check](https://github.com/elkronos/reviewr/actions/runs/52169392001) caught a second process exiting without reporting the workspace conflict. With macOS SQLite, two of 60 attempts to start a competing writer entered the protected code. A separate probe caught SQLite printing `ready` and a lock error together. The old command put the request and its acknowledgment on the same line.

[The lock helper](../R/jobs.R) now sends the acknowledgment on a separate line, checks both output streams and requires the process to be alive. [RV207](../tests/testthat/test-release.R) exercises conflicting signals, a dead process, silence, duplicate replies, contention and release. The corrected build blocked 100 competing writers with system SQLite 3.54.0 and another 100 with 3.55.0. The paired checks require 207 cases and 1,932 assertions per harnessr version.

## 27 December 2026 · Narrow windows with scrollbars

Both R checks passed on [26d70c4](https://github.com/elkronos/reviewr/actions/runs/52170831757). The browser check failed at the 320-pixel home screen. Reserving a 15-pixel scrollbar locally reproduced the failure. The document occupied all 305 available pixels, while the old test required exactly 320. [The layout check](../dev/check-layout.mjs) now compares content width with the usable viewport. It also adds one pixel of overflow and requires the check to catch it. All seven viewport sizes passed locally with both scrollbar arrangements.

## 27 December 2026 · Browser timing

On [f20fb03](https://github.com/elkronos/reviewr/actions/runs/52177392992) both functional suites passed. The slowest measured feedback on the stable configuration took 144 ms, above the 100 ms limit. Both browsers ran their benchmarks on one shared Mac. The log could not attribute the delay to a particular process.

The [paired runner](../dev/paired-check.mjs) now allows the two package checks to overlap and runs the browser walkthroughs one at a time. The [fixtures](../dev/check-release-tools.mjs) require the second browser to wait, let it proceed even after a failed first check and reject missing signals and failed children. The verifier must still reject a single 144 ms response. The number of measurements, latency limits and job deadline are unchanged.

The [separate run](https://github.com/elkronos/reviewr/actions/runs/52180760374) still measured 108 ms. Chrome could click a citation below the fold before painting the list. The [reader](../inst/app/reviewr.css) now isolates PDF painting and keeps the progress message out of document flow. The [browser check](../dev/check-acceptance.mjs) brings the window forward, scrolls each control into view and verifies its hit target after painting. It still measures from click to the first feedback frame, tests all 22 page opens against 100 ms and separately exercises 2,400 rapid changes.

## 27 December 2026 · Hosted runner recovery

The [first attempt](https://github.com/elkronos/reviewr/actions/runs/52164654339/attempts/1) never received a runner. The [recovery fixtures](../dev/ci/check-recovery.py) exercise that GitHub annotation, a lost runner, a job timeout, both Mac pools, a missed event and competing retries. A failed test, a manual cancellation, an obsolete revision or exhausted attempts must never trigger another run. The installer check changes the recorded CPU architecture, recomputes the checksums and requires the CI installer to refuse the mismatch. Release checks retain their original Apple silicon requirement.

## 27 December 2026 · Headless frame timing

The [hosted walkthrough](https://github.com/elkronos/reviewr/actions/runs/52189567636) still recorded a 131 ms response with separate browsers. CI now controls the frame interval independently of the Mac's virtual display. The [regression check](../dev/check-release-tools.mjs) verifies that a fast frame waits for the full interval and a 131 ms callback counts in full. On the local 100-paper fixture, the longest response took 27.5 ms. All 2,400 rapid changes passed. No measurements are dropped or retried.

## 28 December 2026 · Response times on hosted Macs

The [Intel retry](https://github.com/elkronos/reviewr/actions/runs/52194093822) stopped in both browser walkthroughs. A separate probe reproduced it. With other work running on that Mac, an 11-file review took 23 to 27 seconds against a 14-second wait and Chrome went up to 15 seconds without replying against an 8-second limit. On Apple silicon the click handlers took about a millisecond, while Spotlight indexing and uneven frame delivery pushed some feedback past 100 ms.

CI now [reports response times](../dev/release-evidence.mjs) without failing on them and gives browser steps longer to finish. The [fixtures](../dev/check-release-tools.mjs) require a release check to refuse the same slow result, and both modes to refuse stale pages, extra windows and misreported timings. The separate CI frame pacing from the previous entry made page turns slower on the probe and has been removed. A browser timeout now names the walkthrough step that was waiting.

## 28 December 2026 · Adversarial review

Fresh reviewers searched for defects without seeing this history. Others reproduced each claim on the starting revision and checked each fix with separate installed copies. This work ran on Linux, so the macOS sandbox, installer, launchers and backup menu were read and not run there. The hosted Mac runs those checks for the pull request.

| Finding | Correction and evidence |
|---|---|
| A figure that differed only in its power of ten, unit prefix, dash minus or limit was reported as found. | [Read them as parts of the figure](../R/writing-tools.R) in R and in the [change list](../inst/app/writing.js). [RV211](../tests/testthat/test-writing-sweep.R) and the [editing check](../dev/check-editing.mjs) cover both. |
| An altered quotation passed when it used single, angled or low marks, or a Quotation paragraph. | Compare every kind of quotation and never suggest an edit inside one. [RV216 and RV226](../tests/testthat/test-writing-assist.R) |
| A citation covered words typed after it, and text joined to a cited figure kept the citation current. | Keep the range on its own words and ask for a recheck when text joins either edge. [RV212 and RV213](../tests/testthat/test-manuscript.R) |
| Typed punctuation changed the rendered Markdown and could replace a citation's footnote. | Escape it on export. [RV214](../tests/testthat/test-manuscript.R) |
| Search missed wording that a paper sets with fixed spaces. | Treat them as spaces when matching. [RV215](../tests/testthat/test-paper-search.R) |
| The patch checker evaluated whole-number inputs as R integers, so an ordinary call could behave differently. | [Pass ordinary numbers](../inst/worker/check-functions.R). [RV208](../tests/testthat/test-patch-sweep.R) |
| A patch could redefine a base operation that a checked function calls. The checker used the base version. The same happened when an unchanged file held the definition. | Refuse the function in the runner and at registration. [RV209 and RV224](../tests/testthat/test-patch-sweep.R) |
| A returned decimal could differ in its last digit where R has no long doubles. | Read it with the JSON parser. [RV210](../tests/testthat/test-patch-sweep.R) |
| Another web page in the same browser could connect to the local server and read or change a review. It could also frame the app and steer a click. | [Check the origin and host](../R/app.R) of every request and refuse frames. [RV217 and RV225](../tests/testthat/test-release.R) and the [connection check](../dev/check-connection.mjs) |
| A stopped server, a refused upload and a failure after a dialog closed went unreported. A pasted null character cut a note short. | Report each one and keep the whole note. The [connection check](../dev/check-connection.mjs) covers them. |
| A full disk replaced plans, status records and import lists with empty files and reported unsaved drafts as saved. | [Compare the size on disk](../R/project.R) before replacing a file. Refuse an incomplete database request. [RV218](../tests/testthat/test-recovery.R) limits the file size to imitate a full disk. |
| A review that closed before its first status record could not be opened or backed up. | Recognize that state and allow a new start. Keep refusing lost records. [RV219](../tests/testthat/test-recovery.R) |
| One damaged review stopped the workspace backup without being named. | Name it. [RV220](../tests/testthat/test-workspace-recovery.R) |
| Layout text joined two PDF columns into a sentence that no paper contained. | [Check word positions and drawing order](../inst/worker/run.R) before offering a sentence. [RV221](../tests/testthat/test-evidence-sweep.R) covers four column layouts. The first version missed columns 8 to 12 points apart. A PDF drawn line by line with columns 6 points apart still passes. |
| An upload from an open earlier reader could lack its newest decisions while the page said all were preserved. | Read the database header and explain what may be missing. [RV222](../tests/testthat/test-recovery.R) |
| A changed source made an unreviewed claim count as reviewed. | Count saved decisions only. [RV223](../tests/testthat/test-library.R) |

The first version of all five manuscript fixes failed its independent check. An autosaved half-typed word left a lasting warning on the next citation, web addresses gained backslashes, two adjacent fixed spaces stopped matching, a possessive ended a quotation early and a middle dot still hid a power of ten. The cases above now include those inputs.

Deliberate faults in the code showed that no test refused to resume a paused review after its worker changed. [RV227](../tests/testthat/test-workflow-sweep.R) now does.

Checking the PDF column fix found two faults in that fix. Right-to-left pages lost every quotation, and then an accent stored as a separate character counted as right-to-left. [RV228 and RV229](../tests/testthat/test-evidence-sweep.R) cover both. Some right-to-left passages with Latin words, Arabic-Indic digits or superscripts still go to manual review.

## 28 December 2026 · Remaining lower severity findings

The adversarial review left these for later. Each test below failed on the merged revision before its fix.

| Finding | Correction and evidence |
|---|---|
| Limits meant as seconds were written in milliseconds, so a patch that never ended could run for over an hour. | [Use the recorded five seconds](../inst/worker/check-patch.R), and 60 seconds for Git and SQLite. [RV230](../tests/testthat/test-sweep.R) |
| Checking a repository for uncommitted work could run a filter program named in that repository's settings. | [Blank each filter for that command](../R/patch-git.R). [RV232](../tests/testthat/test-patch-sweep.R) |
| Keys from several common services, private key blocks and passwords in web addresses were not masked. | [Mask them](../R/provider-scope.R) and leave ordinary research text alone. [RV231](../tests/testthat/test-provider-sweep.R) |
| Papers with printing ligatures, soft hyphens or hidden characters went to manual review because the check tidied one side only. Sentences under 20 characters always failed. | [Give harnessr the tidied words](../inst/worker/run.R) and save the page's own. [RV233 and RV234](../tests/testthat/test-evidence-sweep.R) |
| One coded passage under 20 characters stopped the review for every paper. | [Send that paper to manual review](../inst/worker/run.R). [RV235](../tests/testthat/test-coded.R) |
| A linked review could not be backed up or revised while its original was missing. | [Record that the balance is unknown](../R/flow-contract.R) and refuse only to spend it. [RV236](../tests/testthat/test-workflow-sweep.R) |
| Losing the latest individual citation correction silently brought back the earlier value. | [Count corrections in the same transaction](../R/reviews.R) and compare on every read. [RV238](../tests/testthat/test-library-sweep.R) |
| Losing a simulated request with its receipt let its held amount be settled by hand. | [Count requests, receipts and reservations](../R/provider-ledger.R) and carry the counts into backups. [RV239](../tests/testthat/test-provider-sweep.R) |
| Projects from two early builds were refused because a later table was missing. | [Accept them when the table that exists is empty](../R/recovery.R). [RV237](../tests/testthat/test-recovery.R) |
| Each progress reply scrolled the patch panel to the top, closed its details and moved the focus. | [Draw it again only for new information](../inst/app/patch.js) and restore the reader's place. The [connection check](../dev/check-connection.mjs) covers it. |
| Escape, Back or Close discarded a typed metadata correction without asking. | [Ask first](../inst/app/tools.js), in every form that records a change. The [connection check](../dev/check-connection.mjs) covers it. |
| Opening another review cleared a question typed before any paper was added. | [Keep it while the page is open](../inst/app/intake.js). The [connection check](../dev/check-connection.mjs) covers it. |
| **Write** and **Evidence** did nothing while a source was open. | [Close the source on the way](../inst/app/writing.js). The [connection check](../dev/check-connection.mjs) covers it. |
| A second window kept showing old decisions, citation details and writing. | [Check for saved changes every two seconds](../R/app.R). [RV240](../tests/testthat/test-navigation-sweep.R) and the [connection check](../dev/check-connection.mjs) cover it. |

## 28 December 2026 · Lost minus signs

Checking reviewr against harnessr `9b749fe4` showed that both packages had to agree on soft hyphens. harnessr now reads one beside a figure as a minus. reviewr removed it before harnessr saw the text. The three cases failed on `18cb0a4` before the fix. The baseline keeps its 240 cases and 2,382 assertions.

| Finding | Correction and evidence |
|---|---|
| A minus stored as a soft hyphen was invisible in the quotation and missing from the text that harnessr checked. | [Write the printed hyphen when a paper is read](../inst/worker/coding.R) and keep the highlight on the page. [RV241](../tests/testthat/test-evidence-sweep.R) reads a PDF and three text files. |
| A coded passage could start after its sign. | [Look for every dash and the word "minus"](../inst/worker/coding.R) before the first figure. [RV242](../tests/testthat/test-coded.R) |
| The writing checks accepted 0.41 for -0.41 and flagged the correct figure. | [Read the sign in saved quotations too](../R/writing-tools.R). [RV243](../tests/testthat/test-writing-sweep.R) |

"5 mg minus 3 mg" also sends a coded passage that starts at "3 mg" to manual review. "Negative 0.41" is not recognized.

## 28 December 2026 · Figure marks and review status in the manuscript

**Scope.** The starting point was `d22e860`, version 0.0.1.9036. The sweep covered the new figure marks, the review status in exports, the clean copy and the existing writing checks they share. The corrected build is 0.0.1.9037. Separate readers tried to break each version before the next one.

| Scenario | Observed | Required outcome and regression test |
|---|---|---|
| Currency after a comma, starting build | "0.05, $20" gave the dollar sign to 0.05 and missed a mismatch at 20. | Read two figures. RV246. |
| Several citations for one sentence | A supported figure was marked because another citation lacked it, or was marked twice. | One supporting citation is enough. RV248 and RV256. |
| Opposite limits | "p < 0.05" and "p > 0.05" were both marked. A source with only the number could then hide a wrong direction. | Mark the wrong direction only. Keep the mark when a citation around the figure contradicts the direction and none of them gives it. RV249 and RV256. |
| Changed source | A correct figure or quotation was called unsupported or different. | Say that the source changed and give no verdict. RV253, RV257, RV259 and RV260. |
| Clean copy | The list was empty after cited wording changed or a quotation was altered. | List both, with possible contradictions. Count uncited figures. RV251 and RV252. |
| Failed check | All marks disappeared without a message. | Say that figures could not be checked. RV258 and the [browser walkthrough](../dev/check-figures.mjs). |
| Window made narrower | The underline layer kept its old width until the page caught up, so the page was briefly too wide. CI found this on a slow machine. | The layer is never wider than its paragraph. The browser walkthrough. |
| Narrow window | Underlines drifted from their figures because the layer used a rounded width. | Both texts wrap alike at every tested width. The browser walkthrough. |

**Limits.** Matching is literal. "1204" for "1,204" is marked, and so is "percent" for "%". A few currency warnings on adjacent amounts have no mark. Two altered quotations under one citation share one line in the clean copy list. A figure that appears in the evidence can still be the wrong figure for the sentence.
