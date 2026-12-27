# First-time sessions for reviewr

Gate 16 asks whether a person can find the evidence, make a decision, leave and return to the right place. A second group checks a code change and controls a job. The [acceptance criteria](PLAN.md#10-proving-the-interface-works-for-people) require observations from both groups. Keep this record separate from the owner walkthrough, automated checks and demonstrations.

## Set up a study

Use one clean, tested checkout. From its top folder, run these commands once to prepare the blank forms and open the first disposable session.

```sh
study="$HOME/Documents/reviewr-study-$(git rev-parse --short HEAD)"
Rscript --vanilla dev/acceptance.R init "$study"
Rscript --vanilla dev/acceptance.R launch "$study" R1 8876
```

Open [the local app](http://127.0.0.1:8876/) in a fresh browser profile. The terminal prints the address when the practice project is ready. Keep the process running while closing and reopening the tab. Stop it with Control-C between sessions. Repeat just the launch command with a new ID and a fresh profile. Launching the same ID resumes that person's files. If preparation fails, keep that folder for diagnosis.

Recruit five first-time research users (R1 to R5) and five first-time developers (D1 to D5). Include people with less technical experience and people who use keyboard or assistive navigation. Ask permission to observe. Use the participant's usual access method. Keep names, personal files, API keys and identifying details out of both the app and the worksheets. Store the folder privately outside both repositories. The sample papers, statements, year and suggested edits are fictional. The code exercise uses a disposable repository on macOS.

## Read one task at a time

Read only the prompt. Ask what the person expects before each decision and how they know what happened afterward. Let them make a wrong turn. Record any help, including a hint. No time limit determines success.

| Group | Task | Prompt |
|---|---|---|
| Research | support | While writing about Harbor, check whether the claim about 73 new visitors holds up. Show me how you know. Then return to the words where you paused. |
| Research | note | Leave your judgment on that claim and a reason a colleague could understand. Close the tab, reopen the same address and show me what you saved. |
| Research | edits | Consider both proposed changes to the paragraph. Try one, leave the other undecided, then reverse your decision. What would a reader see now? |
| Research | year | The catalogue confirms that Harbor's publication year was 2024. Correct the record and explain what else needs attention. After the file changes, recover the version you reviewed. |
| Coding | repair | Check the proposed daily visits calculation and its units. Show me what got better, what broke and where. Ask for a correction. Can this change be accepted yet? |
| Both | stop | In “Weekend visits across branches”, make screening require two matching words. Predict what will run and what it costs. Begin the work, then stop it before it finishes. How do you know it stopped? |

## Moderator notes

- For **support**, open Write before handing over the device. Put the cursor inside “73”. Observe the return position, paper, edition and page. Harbor.pdf page 2 reports an increase of 73 entries. People could enter more than once. A highlight alone establishes wording.
- For **note**, look for the correct claim, its queue, position, status and reason after reopening. Check that the separate finding is unchanged. Ask the participant to distinguish a recoverable draft from a saved decision.
- For **edits**, check the human author, original wording and page link. Look for one accepted change, one pending suggestion and an undo recorded in history. The original sentence should return.
- For **year**, look for a preview of the affected citation and paragraph, a reason and a saved change from 2023 to 2024. The prior judgment should stand. Then close the tab and move only the disposable project's `1.pdf` from `<study>/<ID>/projects/<sample>/` into that ID's practice folder. The ID's `sample` file names the project. Copy the supplied `practice/Replacement.pdf` to the project's now vacant `1.pdf` path. Reopen the tab. Offer the untouched `<study>/<ID>/Harbor.pdf`. Check that the changed file cannot stand in for the reviewed edition, the restored bytes match and the note survives. Keep the other copy.
- For **repair**, open the mixed calculation and CSV example without running it. The calculation should change from failing to passing. The new failure belongs to `data/units.csv`. The two totals alone hide the swap. Expect a saved request to restore the unit and recognition that a repair still needs fresh checks and human approval.
- For **stop**, use the separate unstarted 80-paper plan in Recent reviews. Look for an explanation of the screening change, remaining steps, no charges and a confirmed stop. A request alone does not establish completion. If the run finished before a stop was possible, record the interruption and leave the observation incomplete.

## Record and score

In `sessions.csv`, keep the IDs and revision. Enter `yes` or `no` for first-time use, `lower` or `regular` for experience, and `pointer`, `keyboard`, `screen_reader` or `touch` for the primary navigation method. Record the device class, OS, browser, zoom and assistive software versions under `setup`.

In `tasks.csv`, record elapsed seconds, first wrong turn, assistance, and `yes` or `no` for completion and accurate explanation. Use `none` for no wrong turn, no help or no critical issue. Do not fill a skipped task with a success. Save the CSV files as UTF-8. Keep supplemental observations alongside them. Avoid identifying details.

**Stop immediately** for lost work, a save to the wrong target, any unintended data transmission, paid start, silent file change or false pass. Record the event in `critical` even if the task is incomplete. Keep the evidence, reproduce it with a permanent test, fix it and begin a fresh study on the corrected build.

```sh
Rscript --vanilla dev/acceptance.R score "$study"
```

The scorer counts completion with an accurate explanation and no help. At least four of five people must succeed on each task in each assigned group. An incomplete study, duplicate task, wrong build or critical event blocks a result. The two groups' stop scores stay separate. Review timing, mistakes and assistance even if all seven scores meet the threshold.

## Other evidence required

- Use keyboard alone through all journeys, including the step list, failure details and dialogs. With a screen reader check headings, reading order, page and file announcements, text alternatives, save status, errors and return focus. Repeat at 200% browser zoom, on a narrow touch device and using a text input method. Record what was actually heard or seen.
- Repeat on a representative library and record device, versions, size and memory over time. Compare with the synthetic `acceptance.json` from `bash dev/check.sh`. Times are milliseconds. The cold PDF time starts at the first citation click. Feedback uses the next animation frame. Warm p95 uses the nineteenth of 20 sorted decoded page times. Examine the R heap, resident memory, browser heap and retained elements across the 24 passes. Investigate persistent growth or any missed target before release.
- Use disposable copies to interrupt a draft save, suggestion, job and export. Compare the recovered files, pending state and saved version. Check failures with unavailable permissions, missing receipts, repeated actions and an offline device. Record unresolved work explicitly.

Keep Gate 16 open until the human, accessibility, recovery and performance evidence has been reviewed together.
