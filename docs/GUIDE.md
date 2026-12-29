# Using reviewr

[Quick start](../README.md) · [Try the examples](https://elkronos.github.io/reviewr/)

## Open the app

For a Mac bundle, follow the [installation and recovery guide](RELEASE.md). Double-click **Open reviewr.command** in the installed folder. Keep the Terminal window open. The launcher looks for the matching workspace on ports 8776 through 8785. Your browser remembers a separate reading position at each address.

Save your work and stop the previous server before switching versions. The current build reserves a projects folder for one server at a time. If a plan needs another version of harnessr, you can inspect it here and return to the original installation to resume.

From a source checkout, use **Open reviewr.command** on macOS or run the following in the repository folder.

```sh
Rscript --vanilla run.R
```

Close the tab to leave a review. To stop the server, press Control-C in its terminal. A running worker is separate, so use **Stop** inside the review to request a stop as well. Reopening loads the last project. **Recent reviews** lets you switch projects. The same browser profile and local address remember your place in each completed review. If another project fails to open, the current one stays on screen. When you return, a saved draft remains available until you restore or discard it. Starting a new note leaves the earlier draft alone.

The app uses R 4.1 or later, an installed harnessr package, the other packages in [DESCRIPTION](../DESCRIPTION) and the SQLite command line shell. This checkout was tested with R 4.6.1 and harnessr 0.9.0 on macOS. Run from the checkout without an API key.

## Choose a task

Select **New review** to see the start screen. On a phone, use **+ New**. You can look through the four choices without clearing a question in Papers.

| Choose | What you can do |
| --- | --- |
| **Papers** | Ask a question and add sources, or try the bundled review. Switch between **Evidence** and **Write** after the run finishes. |
| **Metadata** | Choose a completed review to open its [source library](#review-the-source-library). Correct a title, author, year, edition or DOI. Group duplicate records and undo a change. |
| **Code** | Open a recorded [coding result](#coding-replay) or [check a proposed R or CSV change](#review-a-patch). Approval records a decision. Applying the patch is a separate task outside reviewr. |
| **Workflows** | Choose a completed review and [inspect its run](#inspect-a-run). Select a step for inputs, outputs and recorded measurements. |

If no reviews have finished, choose **Start a paper review** and **Try a sample review**, then **Start review**. For a paused or interrupted run, choose **Recent reviews**.

Inside a project, **Project tools** groups related actions under Evidence, Workflow, Code and Project. On a phone, choose **Tools**. In a completed review, **Workflow** opens the step list and settings on small screens. Use **Back to draft** or **Back to writing** after scrolling to a source note. Escape closes the run map while keeping the source open.

On narrow screens **Ask** opens the paragraph question and **Changes** opens suggestions. Reviewr keeps the original and proposed wording together. Strikethrough marks a removal and an underline marks an addition.

## Ask a question or change a plan

Before starting, open **Workflow settings** and choose the workflow or a step. **Pause after each step** sets the default. In **Step settings**, set **Pause after this step** to inherit, pause or continue. Gather, Screen and Extract keep their overrides when you change the default. In Screen, **Minimum matching words** sets how many distinct question words a sentence needs for an uncoded paper. Coded papers keep their supplied wording and page.

Choose **Preview changes**, or select **Ask about this step** and type “Require 2 matching words” in Screen. Compare the old and new values, the effect on later steps and where the review will stop. **Save settings** records a revision in `plan.json`. **Start review** is separate. Settings are read-only from that point, including during a pause or retry. Start a new review to try a different plan.

Choose **Ask about this paragraph** in **Write**. Under **Choose evidence**, select the excerpts you want to include. Try “Check the figures”, “Sketch an outline” or “Suggest concise wording”. [Draft and check a passage](#draft-and-check-a-passage) walks through an example. Closing the panel keeps your unsent question in this tab. Sent questions, selected text, excerpts and replies stay in the local project. Reopen the same paragraph and selection to continue. **Earlier questions** shows older exchanges. Ask again after a manuscript change. If you move to another paragraph while reviewr saves, the question still uses the selection you chose. If you changed those words, select the passage again.

These shortcuts use a small set of local rules. They cannot judge support, check reasoning, execute instructions or contact a provider. Review notes are excluded. The paragraph itself is included, so removing an excerpt leaves any text you typed or pasted in the paragraph.

## Inspect a run

Choose **Expand workflow** and select any step or **Inspect run**. You can also start at **Inspect step** on a plan or an opened step. The map opens over the paper or manuscript. Close it with Escape or the back button to return to the same place.

- Select a step or use the arrow keys and Enter. Tap or double-click a node to focus its inspector. Switch to **List** on smaller screens. Zoom in for timings, drag the background to pan and use **Fit** to return to the overview.
- Pick an attempt to see what had finished at that point. **Inspect producing attempt** follows an earlier result when exactly one attempt matches its receipt. **Inputs & outputs** shows dependencies and source records. **Event log** links recorded operations such as splitting an excerpt to the paper it came from. Private messages and raw paths stay out of the log. Missing measurements read **Unavailable**.
- In **Settings**, preview an approved pause or word threshold. **Ask locally** accepts the same changes, for example “Require 2 matching words” on Screen. The latest unstarted plan can accept settings. Completed runs produce new revisions. No question starts a run.
- Under **Project tools**, try **Coding replay** then **Inspect attempts**, or **Review a patch** then **Inspect checks** after a check. Dashed connections show recorded order only. Imported results expose selected counts and outcomes. The example and registered checks have richer detail.

## Revise or compare a workflow

Open a finished review and choose **Workflow runs**. Select **Revise workflow** to change the question, keep a subset of papers or adjust the offline settings. **Preview revision** shows which steps will repeat and why. You can request an earlier restart. Use **Save revision**, **Open revision** and then **Run revised steps** when ready.

- A different question or minimum starts at Screen. Removing papers starts at Gather. With matching evidence, you can draft again or repeat Extract. Older runs without matching records repeat all steps. The order is fixed.
- A revision copies the source files and citation corrections. Each run has its own decisions, notes, writing and history. **Compare** shows step counts, source passages and step discussions. **Return to parent** reopens the earlier work in the same window.
- The simulated allowance covers all linked runs. A restored copy starts a separate history with the captured balance. If the original review is missing, you can still back up and revise a linked run, but its balance is unavailable. A copy made from that backup cannot make simulated requests. No provider is contacted.
- Under **Workflow templates**, save just the steps and settings to the local projects folder. On a new plan, use **Project tools** then **Workflow runs** to preview and save a template's settings. Templates stay outside individual project backups.

## Try it with fictional papers

1. Choose **Try a sample review**. Check the proposed sources and select **Start review**. For a slower walkthrough, select **Pause after each step** and **Save settings** before starting.
2. Select **Screen** to see why two sources matched and Orchard needs manual review. Open **Conversation · Screen** for two shortcuts and **Ask about this step**. Each reply stays in the same project conversation.
3. Select **Draft** and open **Harbor.pdf · p. 2**. Find the highlighted sentence about 450 and 523 visits. Read the qualification underneath the chart. What exactly did the library count?
4. Go to the previous page and use **Go to quote** to return. Select **Text view** to read the extracted wording or **Enlarge** for a closer look at the PDF.
5. Choose a verdict, enter a note such as “These are entrances. The same person can appear more than once.” and select **Save review**. **Back to draft** returns focus to the citation. Reopen it after a reload to check your saved decision.

## Check the reasoning behind a citation

Choose **Project tools** → **Citation trial** → **Create practice review**, then **Start review**. This creates a separate local project with two claims, two findings and three fictional reports. One statement deliberately goes beyond its source. Inspect the page and choose a verdict. **Compare with trial assessment** reveals a suggested interpretation without saving anything. Under **Needs manual review**, use **Read paper** to inspect the remaining report. Close it to return to your place.

A local link ending in `/?project=<project ID>` opens that review on the running server. The ID is the 20-character project folder name. No document paths or notes go in the link.

For a reproducible offline run, use `Rscript --vanilla dev/prepare-trial.R /path/to/new-folder` from this checkout. The script creates a project, checks each citation twice and saves a backup, an evidence export and `trial-report.json`. The report separates suggested assessments from human decisions. Use a new private folder outside the repository.

An optional second argument names a trusted local JSON file containing a `question` and an array of `records`. Each record has `file` (local path), `label` (including the extension), `sha256` and `coding`. The coding supplies `paper` (ID), `page` (one-based), `claim`, `finding` and `assessment`. Each claim and finding needs its own `id`, `text` and `quote`. This adapter accepts one pair per paper on the same page. It retries two-column PDFs in reading order on that page. Missing or ambiguous pairs stay in the manual list. Inspect the report if a pair or PDF overlay cannot be located.

## Find wording in the papers

Choose **Find in papers** beside **Evidence** and **Write**. On a small screen the button says **Find**. With a citation open, search starts in that paper. Choose **All papers** to include the rest of the review, even sources marked for manual review.

1. In the sample review, search all papers for “weekend visits” without the quotation marks. Open the Harbor result. Use **Next match** to see Maple. The page arrows turn pages within the current paper.
2. Choose **Return to results** to pick another occurrence. Use **More results** and **Previous results** to move through groups of 20. Close the search to return to your review or manuscript. Searching leaves your notes and decisions alone.
3. Try “quiet desks” to find the Orchard paper. If a file has changed or a page has no extracted text, check **Incomplete text** before concluding that the wording is absent.

Search matches literal wording within a single page, ignoring capitalization and normalizing spaces. A number can match part of a longer number. Read the context before using a result. When the PDF position is uncertain, check the highlight in the extracted text. **Show full page** expands an unusually long text page. The query and results stay out of project records and exports.

## Review claims and findings

A paper can report the numbers correctly while the draft draws the wrong conclusion. Try this with Harbor.pdf. The counter recorded entries. It cannot tell you how many different people visited.

- Select **Finding accuracy** below the page to judge the quoted result in context. Choose **Verified**, add a note and select **Save review**.
- Switch to **Claim support** on the same page. Judge whether the draft uses that evidence correctly. Each choice has a separate verdict, note, linked page, recoverable draft and history. You can save a note with **Unreviewed**.
- **Undo last save** records a new revision. **Review history** lets you read and restore earlier versions. Save or discard any unfinished edits first.
- Choose **Back to draft**. Filter by **Needs review**, **Flagged**, **With notes** or **Verified**. **Needs review** includes pending drafts, unavailable sources and any item without a verified verdict. A filtered list keeps its members while you save. Select **Refresh** to update it. Switching review types starts a fresh list.
- Expand the count above the list to see coverage for that type across the full draft. The count includes incorrect decisions. It measures review activity. Check the separate list of sources without a match.

## Write from the evidence

In a completed review, choose **Write** above the evidence. The project has one manuscript. Your text autosaves locally after a short pause. Wait for **Saved locally** before closing. Direct edits update the current text and create versions. If another window saves first, compare the texts and keep your unsaved paragraphs as a new revision or load the other version. If you have no unsaved text, choose **Load the latest version** when the page offers it. Recovered copies contain plain text. Check citations before using them. **History** shows earlier versions, including deleted paragraphs. Restoring an older version adds a revision.

1. Type the first paragraph. Use **+ Paragraph** to insert a new block after the active one. **Paragraph options** moves, removes or formats it as a heading, subheading, quotation or paragraph. Use separate blocks for passages that should move independently.
2. Select a phrase or place the cursor, then choose **Cite**. Search findings or claims. The label under the paragraph opens the paper in the same reader. Use **Back to writing** to return. Select **…** beside a citation to find its text, move it to another range or remove the link. **Evidence** shows links back to paragraphs.
3. Choose **Suggest edits** to revise a copy of the current paragraph. Add a reason. **Review changes** shows independent edits with the old and proposed words, attribution and sources. Accept one part and reject another. A later edit overlapping a proposal requires **Rework** or rejection. Long replacements may stay together. The history distinguishes your proposals from local suggestions.
4. **Check & export** compares the paragraph with linked excerpts and flags possible problems. Checks include current source wording from additional passages and results. A typed extraction value alone cannot substantiate a number. Additional page references appear in Markdown footnotes. Check quotations, figures and units yourself. Figures may be on a different page or may require calculation. The app can flag words such as “rose” and “fell”. Read the full page to decide whether the statements conflict.
5. An underlined figure does not match its linked evidence. The label below the paragraph says whether the figure is not found as written, has another sign or unit, or appears only in a different passage. Choose the label to select the figure and open the passage. A dotted underline means there is nothing to compare, because the paragraph has no citation or a source cited there changed. The same figure in another form, such as “1204” for “1,204”, is also marked. No underline is not approval. The figure can be the wrong one for your sentence, the text may not be saved yet, and a heading without a citation is not checked.
6. **Create local export** writes to `Manuscripts/<export ID>` under the projects folder. Download the ZIP or read the folder directly. `manuscript.md` contains current text and citation footnotes. Each footnote says whether a person has verified the cited claim or finding. **Make a clean copy** leaves that out. It first lists citations that are not verified or whose wording changed after you added the citation, figures and quotations to check, and possible contradictions. It counts paragraphs without evidence and cited paragraphs with causal wording. `manuscript.json` holds structured blocks and pending edits. `changes.jsonl` records each revision, including rejected text and reasons. `checks.json` contains links, review warnings and the place of each marked figure. `manifest.json` identifies the project, revision and file digests. Ranges use zero-based Unicode character positions with the end excluded. Review notes and PDFs stay outside this export. Treat the writing and history as private.

### Compare passages

Open **Check & export** and choose **Compare passages** for a citation. You can also open **…** beside a citation under a paragraph. The comparison shows the current selection and each linked passage or result, one page at a time. A citation placed at the cursor has no selected text. Use **Move citation** to attach it to a phrase.

Suppose you write “Harbor reported 523 and Maple reported 320.” Harbor counted entries per weekend. Maple reported a weekly figure. You can find both numbers in the sources and still have good reason to qualify the comparison. **Found here** and **Absent here** refer to the displayed passage. Check the units, time period and population on the page.

Use **View page** to read the original and **Return** to resume the comparison. **Select in manuscript** takes you back to the words you cited. Moving between views leaves your verdict, notes and draft unchanged.

For automated review, read `links[].comparison` in `checks.json`. Each passage has a link ID, kind, page, source status and a `checked` flag. Only checked passages have `found`, `missing` and `issues` lists. The `split` flag means the linked passages contain all the selected numbers between them, but no single passage contains them all. The comparison adds no review notes or excerpt text to this file.

### Review a number against the source

1. In the citation trial, open **Write**. In a blank paragraph type “Weekend visits rose from 450 to 999.” Leave out the quotation marks.
2. Select the full sentence including its period. Choose **Cite** and select the Harbor.pdf finding on page 2.
3. Open **Check & export**. Beside the warning about 999, choose **Suggest exact quotation**. Compare your sentence with the passage reporting 523 visits. Close the dialog to leave the proposal pending. You can reopen it under **Review changes**.
4. **Reject** keeps your sentence. **Accept** replaces it with the quoted passage and keeps the citation. Click the citation to read the page. Neither choice changes a verdict or note. Use **History** to undo a decision.

An exact quotation suggestion requires one complete sentence linked to one passage. For partial selections, overlapping citations or additional supporting passages, use **Compare passages**. A quotation may be accurate and still leave your argument unsupported. If the paragraph or evidence changes, reject the old suggestion and check the current text again.

The export records the harnessr version, check method, external call count and cost in the suggestion's `editorial` field. With harnessr 0.9.0, reviewr uses `gr_recheck()`. Builds that support `gr_accept_repairs()` also check the selected repair and record its proposal and revision IDs. Both paths run locally with fixed replies.

### Draft and check a passage

1. Open the citation trial. In **Write**, start a blank paragraph and choose **Ask about this paragraph**.
2. Under **Writing task**, choose **Draft from excerpts**. Expand **Choose evidence** and select only **Harbor.pdf · p. 2**. Use **View page** to check what the library counted. Return to writing, reopen **Ask about this paragraph** and click **Ask**.
3. Read the proposed quotation. Choose **Send to Review changes**. The paragraph stays blank until you accept. Accept the change and follow its link back to the highlighted passage. The citation covers the quoted words.
4. Add a sentence in your own words. Try “Visits fell to 523.” Select the sentence, choose **Ask about this paragraph** and **Check the evidence**. Check that Harbor is selected. The count matches, but “fell” runs counter to “rose”. Confirm the direction on the page. Correct the sentence yourself.
5. Close the project and reopen it. **History** shows the draft and your decision. In the question panel, expand **Earlier questions** to inspect the original text and excerpts.

For a different task, choose **Brainstorm directions** or **Sketch an outline**. Add a topic after the prompt, as in “Sketch an outline: Saturday opening hours”. **Suggest two theses** uses the quotations you selected. Evaluate each interpretation yourself. Planning prompts carry no citations.

**Suggest concise wording** looks for phrases such as “in order to” and offers “to”. Highlight a range first to restrict suggestions. **Replace selection with a quote** requires one excerpt. If you change the same words while a proposal is pending, rework or reject it. You can restore an earlier version without erasing the later history.

These tools use local templates and phrase matching. They have no access to private review notes. A matching number can still refer to the wrong population, period or outcome. Check the passage in context before recording a verdict.

## Follow the evidence without losing your place

- **Expand workflow** shows the state and counts for each step. On a wide screen, zoom in for more detail and scroll sideways to pan. **Fit** returns to the overview. On a narrow screen, the same steps form a vertical list. Use the arrow keys to move between steps and Enter to inspect one.
- **Back to claim** returns from a step to the page you were checking. **Back to draft** restores the selected words, scroll position and citation focus. Escape goes back one layer when you are outside an editing control. On small screens the selected sentence stays above the source.
- **Previous claim** and **Next claim** change the cited passage. The arrows beside the page number move within the current file. Type a page number and press Enter to stay in the field. When you reach the first or last page using an arrow, focus returns to the number. During a quick series of clicks, the opening message names the latest destination.
- For a result on another page, navigate there and choose **Link as result** followed by **Save review**. Use **View result** and **Go to quote** to compare them. For example, link page 1 of Harbor.pdf to keep the eight-week observation period with the figures quoted from page 2. Each decision can have one extra result page in its source. You choose that page.
- Wait for **Draft saved** before leaving unfinished notes. Reopen the citation and choose **Restore draft** to continue. **Save review** commits the verdict and updates the local snapshot. If another window saved first, compare the notes. **Keep my edits** lets you revise your copy before saving. **Load saved review** keeps the other window's version. Decisions, citation details and evidence links saved in another window appear within a few seconds, unless you have an unfinished edit to the same item.

Navigation coordinates, item IDs and source version hashes are kept in local browser storage. Clearing it removes the stored positions. Decisions, notes and recoverable drafts stay in the project folder. A changed or missing source disables its citation until the original file is restored or a new review is started. Positions are approximate after screen size changes.

## Use your own sources

Choose **New review**, type a question, then **Add papers**. Select PDF and UTF-8 text files in one or more batches. Files arrive one at a time. **Stop after this file** leaves earlier uploads in place. Remove individual papers or clear the list before selecting **Preview plan**. Duplicate contents and unreadable uploads are identified individually. Check the list before starting the review.

Reviewr keeps one unfinished import per local projects folder. The papers marked **Saved locally** stay under `Imports` across restarts. Reopen **New review** if the list is not already showing. Select any unfinished files again. Only copies are removed when you clear this list. **Preview plan** copies the accepted files into a new project. **Start review** runs the workflow in a separate process. Stop and resume reuse completed stages.

If **New review** reports a damaged import, you can still open other projects under **Recent reviews**. Close reviewr before working on the files. Keep the whole `Imports` folder. Restore a known good copy of that folder, or move it aside and start again from your original papers. Reopen reviewr and select **Reload saved list** if the notice is still visible. Reviewr leaves the damaged list and its staged papers in place.

The current limits are **100 files, 50 MB each, 512 MB combined**, 500 pages per PDF and 16 million extracted characters per file. The count and byte limits apply to the whole list across batches. A valid PDF may still exceed the text limit during extraction. Allow extra disk space for working copies, extracted text and backups. The [offline measurement](../dev/measure-import.R) uses 100 synthetic papers including a 180-page PDF and an 11 MB text file. Full-size real libraries and the maximum combined size remain unmeasured.

After choosing **Stop**, wait for **Review stopped**. While the request is pending, the worker can finish its current operation. **Resume review** continues from the saved work.

The worker selects at most one passage per paper by matching words from the question. It uses harnessr screening and extraction with scripted clients, checks the passage against its page, and assembles a draft of quotations. The words of a sentence from a PDF must also follow one another on the page, both by position and in the order they were drawn. Columns set very close together in a PDF drawn line by line can still be mixed, so compare each quotation with the page. If the only match may mix two columns, the paper stays in the manual list. Read the context yourself. Keyword matching can miss evidence and cannot establish that a conclusion is true.

The viewer renders one page at a time. Each session keeps up to three recent renders within a 12 MiB cache. Larger pages can still open. Page numbers count from the first PDF page. A highlight requires a unique mapping to words on the page. **Text view** scrolls to the marked words and lets you read the extracted text with a screen reader. Check it if the wording repeats or the layout prevents a reliable position. Scanned documents need a text layer. This version does not perform OCR.

## Review the source library

In a completed review, open **Project tools** and select **Source library**. Search all sources, including unmatched papers. The queue flags missing title, author or year and suggests possible duplicates with the same title or DOI. Files with identical contents are already caught during import.

1. Select files and choose **Review selection**. Group different copies as duplicates or editions and pick a preferred file. A group keeps every source addressable. Check only the fields you want to share across the group. A blank checked field clears that value.
2. Give a reason and preview the changed values, affected statements and paragraph numbers in the saved manuscript. **Save change** records a batch. **History & undo** reverses the latest active library change. **Manage group** removes the relationship while retaining citation details.
3. From an open citation, choose **Linked evidence** and **Add evidence**. Select a paper and enter the exact wording or use **Read source**, highlight text and choose **Use selected wording**. Include page numbers and running headers if they occur between pages. **Find wording** normalizes whitespace. Choose the occurrence when the wording repeats. **Inspect match** opens each page in this window. Text highlights use the stored character range when PDF placement is uncertain.
4. Choose **Result** to record a name, value and optional unit. Check the value yourself. **Preview link** shows where the statement is used. Adding or removing support reopens an earlier decision for review. Recheck it and save the verdict. Citation field changes leave the verdict intact.
5. If a file changes, filter by **Missing or changed**. Select it and supply the original file. Reviewr checks the contents and keeps the displaced file in the project's `Displaced` directory outside the backup. Start a new review for a different version. Workflow revisions inherit corrected fields. Groupings, links, judgments and writing stay with their own review.

## Project tools

**Source details** lets you correct the title, authors, publication year, edition or DOI after the draft is ready. Reviewr uses the PDF title and author when available and leaves the year for you to check. Give a reason, preview the affected passages and save. The original file, screening outcome, page links and reviews stay unchanged. To reverse a correction, select **Use these values** in the history and preview a new correction.

**Export evidence** creates a local folder and offers a ZIP. It includes source names, citation details, the question, quoted passages, page links, current decisions, review history, unresolved items and attempt summaries. Saved review notes and correction reasons are optional and off by default. Including them also includes older revisions. Unfinished text, chat, original files and raw logs stay out. Keep the bundle private.

After the first library change, **Export evidence** writes schema version 2. `links.jsonl` contains active links by target and source, version hashes, extracted fields and exact spans. `page` starts at one. `from` and `to` count Unicode characters from zero in normalized page text, excluding the end. `library_history.jsonl` records changes and reversals. `references.jsonl` includes group membership. Other reviews still use version 1. `dev/read-export.R` checks and reads either version. Extracted values and quotations are included even when private reasons are omitted.

**Spending limits** is a simulation. The starting test limit is zero. Set a test limit, reserve a maximum for a review or chat and close the dialog. Reopen it and enter the final simulated cost. Both share one project limit. A pending cost blocks another reservation, even across a restart. A cost above the limit remains visible and blocks more requests. This exercise cannot authorize spending. All scripts still run offline.

### Rehearse a provider request

In a completed review, choose **Project tools**, **Spending limits** and set a test limit such as 1.00 USD. Open **Provider rehearsal**. The rehearsal uses an in-process harnessr mock. It never contacts a provider or changes evidence, verdicts, writing or workflow settings. The ordinary workflow and local questions remain free.

1. **Start test session** creates a temporary test credential held only by this server session. It expires after ten minutes. No API key is needed or accepted. **Revoke test access** ends the session and cancels unspent approvals.
2. **Choose text** for review or chat. Check only the passages, saved paragraphs or review question you want. To shorten one, highlight its wording and press **Use selection**. Review needs at least one passage. The selected passages determine which files are in scope. Names help identify the sources locally. No raw files are attached.
3. Check the exact text and the expandable request messages. Common key patterns, private key blocks, passwords in web addresses and email addresses are masked. This cannot detect every private fact. Check the selection yourself. An approval lasts up to two minutes and covers one attempt. Denial has no cost.
4. Choose a normal reply, a failure, a lost reply or a price change before previewing. Prices are fictional. Review reserves eight cents and chat reserves four. Successful attempts use six and three respectively. A confirmed failure uses one cent. **Preview retry** retains the same scope and cumulative run limit. A price change cancels the request before it runs. **Edit selection** preserves your chosen ranges while you adjust the request. The next preview needs fresh approval.
5. A lost reply holds the maximum against the project and linked runs after restart. Open **Resolve held request** in Spending limits and compare the test receipt before recording the final cost once. A process interruption without a receipt needs a confirmed simulated amount. A hold blocks new spending. Recording the cost never resends the request.

The shared SQLite ledger stores request and run IDs, attempt numbers, project, scope fingerprint, tariff, limit and outcome alongside reservations and receipts. It stores no raw request text, responses or test credentials. The evidence export remains separate. This rehearsal gives no permission for a live trial.

### Back up or recover your work

**For linked workflows or all reviews**, use [Manage backups.command](RELEASE.md#back-up-all-reviews) on the Mac after saving your work and stopping the server. It keeps the workflow family, shared allowance, imports, earlier reader archives, code reviews and drafts together. You can open a recovered copy and edit it separately. Use **Back up a recovered copy** to preserve later edits there.

**For one review**, choose **Project tools → Backups → Create backup**. Pause or stop a running job first. Wait for any pending note to show **Draft saved**. The backup includes source files, the database with notes and drafts, conversation, plan, completed steps and attempt records. The browser's reading position stays in that browser. Copy the whole backup folder to separate storage to protect against a lost drive.

**Restore as copy** checks hashes, source identities, database integrity and review counts before publishing a separate project. **Open restored review** opens it. Changes to this copy leave the original alone. If the source project is lost, place a complete backup folder under `Backups` and reopen Project tools. The list is available from the home screen too.

To recover the original identity from trusted local storage into a clean projects folder, run the following from the checkout. Replace the example paths with your backup folder and new projects folder. The command refuses to overwrite an existing project.

```sh
Rscript --vanilla dev/restore.R "/path/to/backup-folder" "/path/to/new-projects"
```

The default restore upgrades older formats. To keep an original-format copy for the earlier version, add `--original` to the command. See [rollback and recovery](RELEASE.md#update-or-go-back) before opening that copy.

Close previous versions of the app before editing an upgraded project. When a build from 0.0.1.9015 onward opens a project from before that version, reviewr checks the existing decisions against `reviews.jsonl` and saves a verified copy of the database in `before-decisions.sqlite3`. It then starts counting saved decisions to detect missing revisions. From 0.0.1.9034, it also counts citation corrections and simulated requests.

For the earlier project format and the upgrade from 0.0.1.9002, the app creates a full rollback backup for an intact, idle project. An active job or unavailable source can limit the 0.0.1.9002 upgrade to a database copy in `before-controls.sqlite3`. Neither database copy can restore the whole project. Keep a full backup. The copies include private notes in plain text.

**Run history** lists separate attempts, including stops, pauses and interruptions. The app records a launch before creating the worker. Reopening does not start another run. If the worker is gone, **Resume review** starts a new attempt and reuses verified steps. The same project cannot launch twice from the same action. A changed question, step output or missing checkpoint can block reuse. Restore a clean copy or create a new review. A new attempt can repeat the unfinished step.

**Earlier reader** imports a standalone `reviews.sqlite3` backup from the older Python reader into `Reader archives`. Close that reader before copying the database. Keep the entire original folder for rollback. The archive retains the database copy, every revision in `history.jsonl` and the latest decisions in `reviews.jsonl`. Search the archive by text, note or item ID. The records keep their earlier identities and page links. This is a read-only migration. It does not import the PDFs, connect old records to new claims or switch the original writer.

### Coding replay

**Coding replay** shows two recorded attempts from a local harnessr example. Switch between them to see what failed and what changed. **Open result.json** reads a saved coding result under 5 MB. The viewer shows known status labels, application state and counts. Missing counts stay unknown. Opening the file never runs a command or approves a patch.

If you [registered the run](#register-a-local-proposal), select its task under **Registered patches for this result**. The result file must match the registered bytes. An upload by itself stays temporary. The saved task contains the limited summary and the registered changes. Prompts, model replies, raw logs and private attempt details stay out of the summary.

## Review a patch

Choose **Code → Review a patch** on the start screen or **Project tools → Review a patch** in a review. Both examples use disposable repositories.

1. Choose **Try a calculation and a CSV table**. Open **Test plan**. The first case checks that 450 visits over two days gives 225 visits per day. Another checks the unit.
2. Choose **Check selection**. The calculation now passes. The table says “visitors” where the original said “visits”. Each version has one failure, but the failed cases differ. Expand **Ask about this failure** and choose **View data/units.csv** to inspect the change. **Inspect checks** opens the attempt map.
3. Choose **Request repair**, enter “Keep the original unit” and save. This closes the original review. The note stays local. **Check without failing files** keeps the calculation and restores the whole CSV file to the pinned base. Inspect the file list first. Other edits in those files will also be removed.
4. The repair opens in a separate task. All three cases run again. **Open original request** and **Open repair** move between the two records. You can close the app during a check and reopen the task. If the check stopped, choose **Run again** to start a fresh attempt.
5. **Review for approval** shows the exact proposed patch and its digest. **Approve patch** records your decision. **Download patch** delivers the checked bytes. The app leaves your checkout, index and branches alone. **Decline** ends the review.

For a partial selection, choose **Open example**. Check both files, clear the box for `R/b.R` and run the checks again. **Check history** retains earlier comparisons. Changing the selection invalidates its checks, even if you change it back.

For a different fix, save a repair request and expand **Supply a revised patch**. Paste a complete unified Git diff against the original commit, including the final newline. Choose **Check revised patch**. A request can have one linked repair. Further repairs start from that new task. To change the test plan or add files, register a separate proposal.

### Register a local proposal

A contributor chooses a trusted Git checkout and reviews a case manifest kept outside it. Run one of these commands from the reviewr checkout. Replace the example paths and commit. Use the original base commit when the branch has moved.

```sh
Rscript --vanilla dev/prepare-code.R /path/to/repository HEAD /path/to/checks.json /path/to/proposal.patch
Rscript --vanilla dev/prepare-code.R /path/to/repository COMMIT /path/to/checks.json /path/to/run/result.json
```

The second command needs the original `run.json` and `patch.diff` beside `result.json`. Use a completed, unapplied patch from a passed, failed or submitted run. The registrar compares the run ID, commit and patch line count and records the file hashes. Keep the original files together. These checks cannot prove that a different patch of the same length was never substituted before registration. Review the actual diff.

Registration reads the committed sources and records whether the checkout had local work. Uncommitted changes stay out of the comparison. Open **Review a patch** and choose the task. A task stays pinned when a branch moves. Check the target commit again before using a download elsewhere.

### Supported checks

The checker requires Git, macOS with `sandbox-exec` and a standard R installation. Supply a title and a list of required cases. Each case needs a unique ID, label, file, expected value and expected base outcome (`pass` or `fail`). See the [single-argument example](../inst/fixtures/checks.json) and the [mixed example](../inst/fixtures/rates.json).

| File | Case | Scope |
|---|---|---|
| `R/name.R` or `scripts/name.R` | Specify `fn` and `input`. Use a scalar or an array of one to eight positional values. | Self-contained functions with no default arguments. Use numbers, booleans or the string `"NA"` for a missing number. Expect a finite scalar number or boolean. Cover every function. |
| `data/name.csv` | Specify `key`, `column` and a text value for `expected`. | The first column must be `id` with unique keys. Keep headers, keys and row order unchanged. Use unquoted, nonempty cells without surrounding spaces, embedded commas or control characters. Values compare exactly, including leading zeros. Cover every changed cell. |

The R runner permits arithmetic, comparisons, simple branching and [selected base operations](../inst/worker/check-functions.R). Whole-number inputs behave as ordinary R numbers, as if you had typed them in a call. A function is refused if it calls a base operation that the project defines for itself, because the runner always uses the base version. Registration looks for such definitions in the patch and in the other files under `R`, and under `scripts` when the patch changes one. It does not read imported packages. Numeric comparisons are exact. Registration refuses case values that lose precision when saved. Use existing non-executable UTF-8 files with LF endings. Limits are 100 cases, 100 hunks, 256 KiB per source, 512 KiB each for the manifest and patch, and 240 characters per CSV cell.

**What passes mean.** A supervisor runs each version twice in fresh restricted processes, with network access disabled, a five-second limit per process and no repository startup files. Expected values stay outside the worker. Missing cases, unexpected base outcomes, incomplete receipts, unstable results and new or existing failures block approval. Check results cover the declared cases only. Package builds, arbitrary project commands, generated code repairs and automatic application are outside this runner.

**Local storage.** `Code reviews/<task ID>` in the projects folder holds the pinned revision, tracked paths and object IDs, affected source text, case manifest, proposals, checks and decisions. Keep it private. Literature review backups exclude this folder. A change to a runner or receipt can invalidate old evidence. Rerun the checks on an open task or register the proposal again after a final decision.

## Review records and local agents

The default data folder is `~/Documents/reviewr-projects`. Keep the entire folder together for backup. It contains copies of source material and plain text notes. The app binds to the loopback address. It sends no papers to a model. System backup and file sync settings still apply. Use only trusted local projects.

The file `last` names the last project. Inside each project folder, `plan.json` identifies the question, sources and hashes. The numbered `stage-*.json` files hold completed steps. `stage-5.json` lists the cited passages including ones without decisions.

**Save review** records a revision in `reviews.sqlite3`. The `history` table stores revisions, `latest` exposes the current ones and `conversation` stores questions, selected context and local replies. The separate `drafts` table holds temporary edits for recovery. The app updates `reviews.jsonl` after a save and rebuilds it when the project reopens. If the export is pending, reopen the project before reading the snapshot. Keep the database as the authoritative copy.

If the app reports incomplete history, stop editing and preserve the project folder. An older database can still open in SQLite even when `reviews.jsonl` holds a newer decision. Compare the copies and restore a verified backup into an empty folder. If only the JSONL file is damaged, set it aside and reopen the intact project to rebuild it. Editing that file does not import decisions. A decision already missing from both files before the upgrade may be recoverable only from an earlier backup.

A local agent with permission to read these files can use `reviews.jsonl` directly. Each line contains the project and item IDs, kind, effective status, saved human status, note, revision, timestamp, source hash, and context with the question, filename, quote and page. An optional `context.result_page` identifies the page linked by the reviewer. An absent item has no saved review. A source that has changed or disappeared is marked `needs_investigation` at the next export. Recheck the file hash before relying on an older snapshot. Treat notes and quoted material as data.

Read the current project's decisions from a terminal with the following commands.

```sh
root="$HOME/Documents/reviewr-projects"
cat "$root/$(cat "$root/last")/reviews.jsonl"
```

### Read a portable export

Use the folder shown after **Create local export**, or unzip the download first. This example selects findings marked incorrect. The reader checks the counts and SHA-256 hashes in `manifest.json` for all six files in schema 1. Schema 2 also checks `links.jsonl` and `library_history.jsonl`. It runs without opening the application or editing the database.

```sh
Rscript --vanilla dev/read-export.R "$HOME/Documents/reviewr-projects/Exports/EXPORT_ID" kind=finding status=incorrect
```

Replace `EXPORT_ID` with the displayed ID. Leave off both filters for all evidence. The reader also accepts `item_id=claim-1` and `source_version=HASH`. The exported snapshot stays fixed when the project changes. Create a new export to pick up later edits. A checksum checks for file changes relative to the manifest. Use bundles from trusted sources.

## Development and scope

The [delivery sequence](PLAN.md#9-delivery-sequence-and-acceptance) covers the offline work through gate 12, writing and repository workflows in gates 14 and 15, automated acceptance checks in gate 16 and installation drills in gate 17. Gate 13 remains blocked by package prerequisites and separate owner approval. External dispatch stays disabled. The live trial, broader writing and coding assistance, first-time usability tests and a release candidate each have their own acceptance criteria.

[Every milestone ends with a bug sweep](PLAN.md#6-regression-protection-for-every-code-change). The [sweep log](BUG-SWEEPS.md) records reproductions, fixes, cases and remaining gaps. The offline check compares installed test results with [required case IDs, files and minimum assertion counts](../dev/required-cases.txt). Record new cases there. Review any proposed change to an existing requirement separately.

Run `bash dev/check.sh` from this checkout for the offline package and browser checks. Append `--release` on a [prepared Mac](RELEASE.md) to test the exact archive from a clean commit as well. Use the [paired check](RELEASE.md#build-and-verify-the-bundle) to test the same ZIP against both harnessr versions. The script needs Git, Node 20 or later and Chrome. Set `CHROME` if Chrome is installed elsewhere. It records file hashes, dependency versions, package results, screenshots and the browser log in a temporary directory. The examples run in Chrome with networking disabled. The replay check runs a disposable coding task with a scripted client in a copy. It verifies that the original source remains unchanged. The browser uses disposable projects and a separate profile. The example PDF is bundled. Only regenerating it with `dev/sample.py` requires Python, ReportLab and pypdf.

| Area | Current scope | Planned work |
|---|---|---|
| Evidence | Separate claim and finding decisions, filters, history, metadata corrections and exports | Larger study libraries and further performance testing |
| Navigation | Source and result jumps, saved reading position and keyboard return | Cross-device history and multi-source citations |
| Workflow | Linked revisions, templates, comparisons, selective reruns, stop, resume and restore | Branching diagrams and broader recovery drills |
| Writing and coding | Autosaved blocks, selected excerpts, cited drafts, tracked suggestions, Markdown, coding replay and R and CSV patch checks with linked repairs | Live conversation with consent and broader execution environments |

This is a single-user development build. The maintainer contact is in DESCRIPTION. The license is MIT. Provider selection, paid studies and public release remain open. The application owns its UI and data. Changes to shared execution belong in the sibling harnessr repository. The plan's audit references assume those two local folders are side by side.
