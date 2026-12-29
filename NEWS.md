# reviewr 0.0.1.9037

* **Write** underlines each figure that its linked evidence does not support. A label under the paragraph gives the reason. Choose it to select the figure and open the cited passage. A figure with no linked evidence has a dotted underline. The marks follow your saved text. They are prompts to look, not verdicts.
* An exported manuscript says whether a person has verified each cited claim or finding. A status does not cover the sentence around the citation. For a copy without status, choose **Make a clean copy**. It first lists the citations that are not verified, cited wording that changed after the citation was made, and the figures, quotations and contradictions to check. `manifest.json` records the choice.
* The currency check reads "0.05, $20" as two figures. It once gave the first figure the second one's currency and missed a mismatch.

# reviewr 0.0.1.9036

* The installer and application CI use harnessr 0.9.0 or the development build 0.9.0.9001, which replaces 0.9.0.9000. The code is the same as the build tested with 0.0.1.9035. The new number tells it apart from an earlier development build. A review planned with 0.9.0.9000 opens for reading but cannot start or resume with 0.9.0.9001. Finish it in the earlier installation or start a new review.

# reviewr 0.0.1.9035

* Some PDFs store a printed minus as a soft hyphen, which a browser hides. A change of -0.41 was shown, quoted and checked as 0.41, and a correct -0.41 in your writing was flagged. A new review now keeps the minus. **Check & export** and **Compare passages** also read it in reviews you have already finished, but their saved quotations still hide the character. Start a new review of an affected paper to see its minus.
* A coded passage that starts just after its minus sign, or after the word "minus", goes to manual review. "0.41 points" is not a quotation of "minus 0.41 points".
* The review worker changed. A review that an earlier build paused or interrupted cannot resume. Finished reviews are unaffected.
* Application CI tests the current harnessr development build, which has corrections to quotation, sign and number checks.

# reviewr 0.0.1.9034

* A patch check stops each run after five seconds, as the guide says. A mistaken unit had allowed over an hour. The page now says when a version ran past the limit. The patch supervisor changed, so register open code tasks again.
* Registering a patch no longer runs content filter programs named in the repository's own settings. The notice about uncommitted work no longer covers edits inside a submodule.
* The connection rehearsal masks more kinds of keys, including private key blocks, web addresses that contain a password and keys from common services. Still check each selection yourself.
* Printing ligatures, soft hyphens and hidden characters no longer send a readable paper to the manual list. A sentence under 20 characters gives way to a longer match, and one short coded passage no longer stops the whole review. The review worker changed. A review that an earlier build paused or interrupted cannot resume. Finished reviews are unaffected.
* A linked review can be backed up, listed and revised while its original review is missing. Its shared simulated balance stays unavailable, and a copy made from such a backup cannot make new simulated requests.
* reviewr notices when the latest citation correction, simulated request or receipt is missing from a damaged project, and asks for a verified backup. It adds a small table of counts when you open a project. Earlier projects and backups still open.
* Projects from 0.0.1.9012 and 0.0.1.9013 open again if they hold no source library changes or simulated requests.
* The patch panel keeps your place, your open details and the keyboard focus while checks run.
* **Back**, **Close** and Escape ask before they discard a typed correction, link, repair request or revised question.
* A question you typed before adding papers stays while you look at another review. Reloading the page still clears it.
* **Write** and **Evidence** work while a source is open. They close it first. An unfinished note is kept.
* Decisions, citation details and evidence links saved in another window appear within a few seconds. An unfinished edit is never replaced. The manuscript offers **Load the latest version**.

# reviewr 0.0.1.9033

* **Check & export** and **Compare passages** read powers of ten, micro and nano units, temperatures, hours and days, millions, compound units, written unit names, folds, currencies, minus signs set as a dash and the direction of a limit. A figure that differed only in one of these was reported as found. A tracked change keeps the whole figure together. Altered quotations are caught in single, angled and low marks and in Quotation paragraphs. Suggested wording edits skip all of them.
* A citation at the cursor stays with the words before it. Joining text to a cited word or figure asks for a recheck, and a suggestion for the old figure then needs rework.
* `manuscript.md` shows the characters you typed. Asterisks, angle brackets, leading numbers and pasted footnotes no longer change the rendered text or replace a citation. Ordinary web addresses stay as typed.
* **Find in papers** and **Find wording** match an ordinary space with the fixed spaces that papers set between a figure and its unit.
* A full disk can no longer replace a saved file with an empty one or report an unsaved note as saved. The app and the worker stop and ask you to free space. If reviewr closes while a review is starting, you can start it again.
* A sentence joined from two PDF columns is no longer offered as a quotation. If the only match may mix columns, the paper stays in the manual list. Expect this more often for two-column papers. Check the quotations from two-column papers in reviews you have already finished.
* The local server answers only its own page. Another page open in the same browser could read or change a review. Another page can no longer show the app in a frame. Open reviewr at `127.0.0.1` or `localhost`.
* The page says when the server has stopped. Pasted null characters no longer cut a note short. A file over the upload limit no longer locks **Project tools**, and a library change that fails after you close it is reported.
* Patch checks treat whole-number inputs as ordinary R numbers and refuse a function that calls a base operation the project redefines, in the patch or in an unchanged file. Register open tasks again. A rerun does not look at unchanged files. An approved patch from an earlier build needs to be registered again before you download it.
* A workspace backup names a review or code task that it cannot read.
* An import from an earlier reader that uses a write-ahead log explains that its newest decisions can be missing. If you imported while that reader was open, close it and import the file again.
* A claim that needs a check because its source changed no longer counts as reviewed.
* The review worker changed. Finished reviews are unaffected. A review that an earlier build paused or interrupted after its first step cannot resume, and a revision that has not started needs to be created again. Start a new review with the same papers, or finish it in the earlier build first.

# reviewr 0.0.1.9032

* The reader keeps its page loading message separate from the PDF while you turn pages. The browser checks now verify that each measured control is visible and clickable before timing its response.
* Application CI retries confirmed runner outages on another Mac pool. Every retry must pass both configurations. See [CI recovery](docs/CI.md#when-github-loses-a-runner).

# reviewr 0.0.1.9031

* A second server could open a workspace that was already in use. reviewr now waits for SQLite to confirm that it holds the lock before opening a server or updating a project.
* Automated browser checks on macOS use a mock keychain so they can run without a login prompt.

# reviewr 0.0.1.9030

* Application CI builds reviewr once and tests it with two pinned harnessr revisions. It checks the installed app, restores interrupted work, exercises the browser and compares individual test results.
* The installer records its Poppler version in `platform.lock`. CI uses a disposable dependency set. Release verification checks the original version requirements.

# reviewr 0.0.1.9029

* Use **Find in papers** from Evidence or Write to search one file or every paper, including those awaiting manual review. Open a highlighted result and move between occurrences in the same reader. Close search to resume your work.
* See which files or pages could not be searched. Long text pages open near the match with an option to show the entire page.
* Open common matches in long text files without counting every occurrence. If matches overlap on a PDF page, the text view marks the chosen occurrence.

# reviewr 0.0.1.9028

* In **Write**, choose **Compare passages** to see the cited words alongside each source page. Follow a page link, return to the comparison or select the words in your manuscript.
* **Check & export** flags numbers spread across passages. The checks file records matches, missing figures and warnings for each passage. Read the surrounding text to judge the claim.
* Check figures and units on each page separately. A late page reply can no longer replace the Project tools menu after you close the reader.

# reviewr 0.0.1.9027

* Open **Manage backups.command** to back up or check an entire closed workspace. Keep linked reviews, shared allowances, unfinished imports, manuscripts and code reviews together. [Restore a separate copy](docs/RELEASE.md#back-up-all-reviews) without replacing the original.

# reviewr 0.0.1.9026

* Prepare a private Mac installer with local copies of the 42 required R packages. Use it to reinstall offline without changing shared libraries. See the [installation guide](docs/RELEASE.md).
* Check the complete file list and the contents of copied packages. Reject incomplete archives and changes to installed application files. Keep library names with spaces and brackets intact when starting workers.
* Test one ZIP against both harnessr versions with `node dev/release.mjs`. Verify the saved results and the private installer using `--verify`.

# reviewr 0.0.1.9025

* Treat brackets and wildcard characters in project paths literally. Clearing an import or finishing an upgrade leaves similarly named folders alone.

# reviewr 0.0.1.9024

* Install a versioned copy on a prepared Apple silicon Mac using local R packages. Check dependencies without sending diagnostics. See the [installation and recovery guide](docs/RELEASE.md).
* Reopen the matching workspace, avoid busy ports and keep a second server from opening the same projects folder. Run document and patch checks from installation paths that contain spaces.
* Inspect a saved plan without starting a worker under a different harnessr version. Use the original installation to resume it.
* Verify backup details before restoring. Resume interrupted upgrades using the first backup. Recover the original project format with `--original`.
* Adopt the harnessr maintainer contact and MIT license.

# reviewr 0.0.1.9023

* Distinguish **Stop requested** from **Review stopped**. The step details now show the same state as the workflow, including after reopening.

# reviewr 0.0.1.9022

* See the requested page immediately while it opens. Rapid citation changes now skip intermediate requests. The viewer checks the quoted words before reusing highlights and keeps at most three renders within 12 MiB per session.
* Keep keyboard focus when entering a page number, reaching the first or last page or saving a review. Text view scrolls to the marked passage. The source region includes the filename and page count.
* Wait for text composition to finish before saving a manuscript revision.
* Prepare separate practice projects and blank worksheets for first-time research and coding sessions. See the [moderator guide](docs/ACCEPTANCE.md).

# reviewr 0.0.1.9021

* Open a registered patch from its saved harnessr result. The original run stays separate from the independent checks.
* Test numeric R functions with up to eight arguments and plain CSV lookup tables. Try the daily visits example to see how a correct calculation can have the wrong unit.
* Follow a failed case to the change. Request a repair, then restore the files that introduced failures or supply a revised diff. Each repair gets a separate review with the full original test plan.
* Withhold conflicting reports and missing receipts. Respect saved stops after an interruption and refuse results written after the deadline.

# reviewr 0.0.1.9020

* In **Write**, use **Check & export** to compare a disputed number with an exact quotation. Review the proposed change now or reopen it later. Accepting keeps the page link and leaves your evidence verdict alone.
* Recheck the saved paragraph, citation and source before accepting a quotation. Record the offline check and your decision in the manuscript history.
* Show a number warning once when the citation covers the entire paragraph.

# reviewr 0.0.1.9019

* Start each new evidence link with a fresh search. Return from the page viewer to keep the selected passage on the same form.
* Keep the source library's page number on the page in view if a jump fails. An invalid number now shows the available range.
* Keep the previous `reviews.jsonl` if a decision at the same revision points to different evidence. Check for conflicts before exporting or creating a backup.
* Check each batch of metadata corrections against the library history, including changes later undone. Stop when part of a batch is missing or inconsistent.

# reviewr 0.0.1.9018

* Choose Papers, Metadata, Code or Workflows on the start screen. Look through the choices without clearing your paper question. Metadata and Workflows open the selected review's library or run map.
* Keep the source return button and the Project tools close button visible while scrolling. Escape closes the run map without closing the paper behind it.
* Read and write higher on the page. On small screens, open Workflow to inspect steps. Page and claim arrows have larger touch targets.
* Keep edit decisions in view while comparing wording. The change preview identifies removed and added text for screen readers.

# reviewr 0.0.1.9017

* Keep citations, questions and edit suggestions on the paragraph you chose, even if focus moves during a save. If the wording itself changes, select it again.
* Open a new group of suggestions for review immediately. Older suggestions stay in the queue.
* Use the saved citation position when you follow a link just after typing.

# reviewr 0.0.1.9016

* Keep your current review open when another project fails to load. If you reopen a project and start a new note, an earlier unfinished note stays available until you restore or discard it.
* Show the number of the page still on screen during a page change. If a source goes missing, you can keep checking the other papers.
* Check saved import entries before removing files. Preserve a pending question that differs from the published one. Isolate damaged lists so you can still open other projects.

# reviewr 0.0.1.9015

* Keep the last decision snapshot if the database loses a verdict, belongs to another project or disagrees with a note at the same revision. Preserve a database copy when upgrading.
* Stop an older window from replacing a newer decision. Check intermediate manuscript versions before exporting change history.
* Review signed decimals, time periods and measurements such as 5 mg/kg as a single edit. Check figures against current passages linked to the same claim or finding.
* Reuse the citation when a quotation replaces its entire cited range. Place the footnote after the closing quotation mark.

# reviewr 0.0.1.9014

* Start with a blank paragraph or select a few words. Ask for questions, an outline, two possible theses or a draft using the excerpts you choose. All prompts use local rules.
* Preview each suggestion before sending it to Review changes. Accept a quotation and its citation together. Reopen the project to revisit the discussion and see who accepted or rejected the change.
* Check figures, units, quoted words and possible changes of direction against each citation. Reviewr flags passages to inspect. Only you can decide whether they support the claim.
* Keep wording suggestions inside the selection. Recheck source files before adding a citation or accepting a proposal.

# reviewr 0.0.1.9013

* Check source versions and access again at dispatch. Detect incomplete receipts, preserve the selected ranges after a refusal and invalidate consumed approvals.
* Rehearse review or chat requests locally. Select exact excerpts, inspect redactions, approve one mock attempt, deny it or revoke the test session.
* Share simulated spending across related reviews, chat and retries. Reserve before attempting a request, stop on changed terms and reconcile a lost receipt after reopening.

# reviewr 0.0.1.9012

* Review citation metadata and potential duplicates. Keep editions separate or group them with a preferred file. Preview a batch and undo it from the library history.
* Link several passages and results to a statement, choose repeated wording and inspect spans across pages. Recheck changed evidence and restore the exact original.
* Reject decisions based on stale links, check both papers before showing support as current and refuse undo across independent citation corrections.
* Read library history, source groups, extraction fields and page ranges in the version 2 evidence export. Private notes and reasons remain optional.

# reviewr 0.0.1.9011

* Inspect workflow steps, inputs, outputs, warnings, measurements and filtered events without closing a source or a code change.
* Compare saved attempts in the map or list. Preview the same approved settings from a form or a local question.
* Keep the proposed value when editing again. Flag damaged outputs, incomplete event sequences and unconfirmed evidence. Link only to matching steps and selected hunks.

# reviewr 0.0.1.9010

* Preview a revision of the local workflow. Reuse matching steps, preserve the original and compare evidence across runs.
* Save settings templates, revisit step discussions and keep one simulated allowance across linked runs.
* Refuse inconsistent checkpoints, isolate broken templates and preserve pending amounts when restoring a revision on its own.

# reviewr 0.0.1.9009

* Review Git patches for scalar R functions from Project tools. Keep the original checkout untouched and select individual changes.
* Compare independent case results twice in fresh restricted processes. Catch swapped failures, preserve retries and require explicit approval for an exact patch download.
* Retain numerical precision across checks. Verify patch coordinates, file identities and prior results before delivery. Find the current build when older app sessions occupy the original ports.

# reviewr 0.0.1.9008

* Preview workflow pauses, per-step overrides and a word threshold for uncoded sources. Save revisions before starting. Resuming uses the same settings.
* Ask local questions about a step or paragraph. Choose excerpts, compare figures and send proposed wording to tracked changes for individual decisions. No external calls are enabled.
* Recheck settings at worker startup. Keep excerpt selections after reopening a question, skip quoted wording and compare figures within each excerpt separately.

# reviewr 0.0.1.9007

* Write a manuscript beside the evidence in a completed review. Attach multiple sources to selected text, return to the cursor and follow each citation back to the manuscript.
* Keep autosaved versions and review suggestions individually. Accept, reject or rework changes against the current text. Restore earlier versions without deleting later history.
* Check citations and export current Markdown with a separate machine-readable history, including suggestions and evidence links. Include manuscript revisions in project backups.
* Keep signed decimals together during review. Recheck changed evidence, detect incomplete manuscript history and recover conflicting paragraphs in one revision.

# reviewr 0.0.1.9006

* Compare supplied statements with their individual excerpts in a local citation trial. Preserve paper and record IDs, separate decisions and original wording in exports.
* Open unmatched papers in place. Link directly to a local project and return to the draft.
* Check two-column text in reading order on the cited page and handle punctuation following a PDF highlight.
* Reject partial measurements and ambiguous readings. Check the saved statement and record against the current paper before reusing a decision.
* Keep the active statement beside its source when moving through a long draft.
* Restore backups from the checkout without installing the app package.

# reviewr 0.0.1.9005

* Add up to 100 PDF and text files across batches, with a 50 MB file limit and 512 MB combined limit. Keep completed uploads and the question between sessions.
* Show duplicate and unreadable files separately. Remove a paper before previewing the plan.
* Reconcile interrupted plan creation and show pending question edits until the local save is acknowledged.
* Preserve multi-digit source IDs, page links and decisions through backup and restore. Include a 100-paper synthetic workflow in the offline checks.

# reviewr 0.0.1.9004

* Keep the last citation selected when page requests overlap.
* Refuse misplaced databases and inconsistent review records before they replace the local snapshot. Recheck the current draft and extracted page during review.
* Read exact field names in coding summaries so a previous outcome cannot fill a missing verdict.
* Track required test cases individually and record a bug sweep after each milestone.

# reviewr 0.0.1.9003

* Check finding accuracy separately from claim support on the same page. Filter the draft, see coverage and restore earlier decisions without deleting history.
* Preview citation corrections and their affected passages. Keep the original source and every version.
* Export a local evidence bundle with optional saved notes. Read it independently using `dev/read-export.R`.
* Simulate shared review and chat costs offline. Keep pending costs through a restart.
* Preserve the review database when upgrading a project from 0.0.1.9002 with a missing source. Keep the citation flagged until the original is restored.

# reviewr 0.0.1.9002

* Use Project tools to save verified backups, restore separate copies and inspect run attempts. Upgrade older reviewr projects with a rollback copy.
* Recover interrupted jobs from checked outputs and reject repeated submissions from an earlier attempt.
* Browse a read-only copy of earlier reader history, inspect a recorded coding repair or open a local harnessr result summary.

# reviewr 0.0.1.9001

* Remember the selected claim, PDF position and draft selection. Link a separate result page and switch between claims in one viewer.
* Expand the workflow to see step counts. Inspect a step using the keyboard and return to the current source.
* Keep unfinished notes in separate local drafts. Compare conflicting saves before choosing a version. Include the linked result page in the local review export.

# reviewr 0.0.1.9000

* Start a local, scripted review of example papers or supplied PDFs and text files. Inspect and stop the background job, reopen a cited passage, and save a verdict or note with local history and a JSONL snapshot.
