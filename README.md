# reviewr

**reviewr is a local app for checking research evidence, writing literature reviews and reviewing changes to R code and CSV tables.** It runs in your browser using R and Shiny.

As a researcher, you can open a citation beside your draft, check the highlighted passage and record whether it supports your claim. As an R developer, you can inspect a workflow step or compare test results before accepting a code change.

[**Try five examples without installing R**](https://elkronos.github.io/reviewr/) · [Run reviewr](#run-reviewr) · [User guide](docs/GUIDE.md)

## How reviewr and harnessr work together

[**harnessr**](https://github.com/elkronos/harnessr) is an R package for running document and coding workflows with language models or offline substitutes. It records the steps, requests and results of a run. You can use harnessr from R on its own.

**reviewr** uses harnessr and adds a browser interface for checking results and recording decisions. You can start a literature review without writing R code. The app calls harnessr to screen excerpts and extract findings. Your notes, source corrections and manuscript revisions stay in the reviewr project.

For code review, you can open a harnessr `result.json` without starting a new run. Link the result to a registered patch, [compare the failed cases](docs/GUIDE.md#review-a-patch) and check a repair in a separate workspace.

## What you can do

| Try a browser example | What you can do in the local app |
| --- | --- |
| [Check a claim](https://elkronos.github.io/reviewr/#evidence) | In **Papers**, check [claims and findings](docs/GUIDE.md#review-claims-and-findings) against the cited pages and save separate verdicts and notes. |
| [Review an edit](https://elkronos.github.io/reviewr/#edits) | Switch to [Write](docs/GUIDE.md#write-from-the-evidence) to cite a passage, accept or reject edits and export a Markdown manuscript. |
| [Inspect a run](https://elkronos.github.io/reviewr/#workflow) | Select a step on the [run map](docs/GUIDE.md#inspect-a-run) to see inputs, outputs, timings and events. Revise a screening threshold, rerun the affected steps and compare results. |
| [Review code](https://elkronos.github.io/reviewr/#code) | [Replay a repair](docs/GUIDE.md#coding-replay) or compare test results before and after a proposed R or CSV change. Approve and download a checked patch. Your repository stays untouched. |
| [Edit metadata](https://elkronos.github.io/reviewr/#metadata) | In the [source library](docs/GUIDE.md#review-the-source-library), correct a title, author, year, edition or DOI. Group duplicates and preview which citations a correction affects. |

**This single-user development build works offline after installation.** For your own papers, reviewr matches words from your question and selects at most one passage per paper for the initial draft. Screening and writing suggestions use local rules and scripted responses. Live model chat is planned.

[![A manuscript on the left and the cited sentence highlighted on page 2 of Harbor.pdf on the right](site/workspace.png)](site/workspace.png)

## Try a citation check

In the [fictional library study](https://elkronos.github.io/reviewr/), weekend entries rose from 450 to 523. The draft says the library attracted **73 more unique visitors**. On page 2 you learn that staff counted each entrance, including repeat visits by the same person.

In the local app, mark the finding about entries **Verified** and the claim about unique visitors **Incorrect**. Each decision has its own note and history. In **Write**, use “73 more entries” in your sentence and choose **Cite** to link the finding.

The browser demo resets on reload. The local app saves your work between sessions.

## Run reviewr

If you have the Mac development bundle, follow the [offline installation and recovery guide](docs/RELEASE.md). The small ZIP uses packages already installed on your Mac. You can also prepare a private copy that includes the required packages for later reinstalls.

### Run from a checkout

You need R 4.1 or later, Git and the `sqlite3` command-line shell. We tested the local app on macOS with R 4.6.1. The optional patch checker requires macOS with `sandbox-exec` and supports [numeric R functions and simple CSV tables](docs/GUIDE.md#supported-checks).

**1. Clone reviewr in a terminal.**

```sh
git clone https://github.com/elkronos/reviewr.git
cd reviewr
```

**2. Install harnessr and the other dependencies in R.** This step needs an internet connection.

```r
install.packages(c("remotes", "digest", "jsonlite", "pdftools", "png",
                   "processx", "ps", "shiny", "zip"))
remotes::install_github("elkronos/harnessr@v0.9.0", upgrade = "never")
```

**3. Start reviewr from the repository folder.** On macOS you can also double-click **Open reviewr.command**.

```sh
Rscript --vanilla run.R
```

Keep the terminal open while you work. You don’t need an API key.

- **To try the library example**, choose **Project tools → Citation trial → Create practice review**, then **Start review**. Open **Harbor.pdf · p. 2** and use **Save review** to record a verdict.
- **To use your own papers**, choose **New review → Papers**. Enter a question, add PDFs or UTF-8 text files and select **Preview plan**. You can import up to 100 files, 50 MB each and 512 MB combined. Scanned PDFs need a text layer. See [import limits and recovery](docs/GUIDE.md#use-your-own-sources).
- **To return to a project**, choose **Recent reviews**. Use **Project tools** to inspect that project or **New review** to see all four starting points.

## Where your work goes

Before an update, save your work and stop the server. On a Mac, open **Manage backups.command** and choose **Back up my usual workspace**. You can [restore all reviews together](docs/RELEASE.md#back-up-all-reviews) in a separate workspace. Keep the backup private. It contains your papers, notes, code reviews and writing history.

For analysis, you can give a local script or an assistant access to [`reviews.jsonl`](docs/GUIDE.md#review-records-and-local-agents). It includes your notes and the quoted evidence. Use a [portable evidence export](docs/GUIDE.md#read-a-portable-export) to share selected records without private notes.

## Development status

See the [development plan](docs/PLAN.md), [application CI](docs/CI.md), [test instructions](docs/GUIDE.md#development-and-scope), [regression log](docs/BUG-SWEEPS.md) and [release notes](NEWS.md). Like harnessr, reviewr uses the [MIT license](LICENSE).
