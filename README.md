# reviewr

[Try the interactive examples](https://elkronos.github.io/reviewr/) · [User guide](docs/GUIDE.md) · [Changes](NEWS.md)

Harbor Library counted 450 entries per weekend before it extended its hours and 523 afterward. A draft says the library gained 73 new visitors. On page 2, the staff explain that one person could enter several times.

In reviewr, you can flag the claim, verify the count and leave a note about the difference. Click a citation to open the highlighted passage. **Back to writing** takes you to the sentence you were editing.

[![The local reviewr app with a draft on the left and the highlighted passage on page 2 of Harbor.pdf on the right](site/workspace.png)](https://elkronos.github.io/reviewr/)

From the start screen, choose **Papers** to read and write, **Metadata** to correct a source, **Code** to inspect a coding run or check a proposed R patch, or **Workflows** to see what happened in a review. If reviewr opens your last project, choose **Project tools** to work there or **New review** to see all four choices.

## Run reviewr

You need R 4.1 or later, Git and the `sqlite3` command-line shell. We tested the local Shiny app on macOS with R 4.6.1. The optional R patch checker also requires macOS and `sandbox-exec`.

Clone the repository and open its folder.

```sh
git clone https://github.com/elkronos/reviewr.git
cd reviewr
```

Install the [R dependencies](DESCRIPTION) from an R session. This step needs an internet connection.

```r
install.packages(c("remotes", "digest", "jsonlite", "pdftools", "png",
                   "processx", "shiny", "ps", "zip"))
remotes::install_github("elkronos/harnessr@v0.9.0", upgrade = "never")
```

From the repository folder, run the following command. On macOS you can also double-click **Open reviewr.command**.

```sh
Rscript --vanilla run.R
```

Keep the terminal open while you work. You can use the examples and review your own papers offline without an API key.

## Check your first claim

1. Choose **Project tools → Citation trial → Create practice review**. Select **Start review**.
2. Open **Harbor.pdf · p. 2**. Compare the highlighted passage with the counting method on page 1. Use **Go to quote** to return.
3. Mark the claim about unique visitors **Incorrect**. Add a note and choose **Save review**. Check the finding about entries on its own.
4. Switch to **Write**. Select a phrase, choose **Cite** and link the finding. Use **Suggest edits** to compare two wordings before accepting a change.

For your own review, choose **New review** and add PDFs or UTF-8 text files. You can import up to 100 files per review, 50 MB per file and 512 MB in total. Check [import limits and recovery](docs/GUIDE.md#use-your-own-sources) before loading a large collection.

## Draft from a finding

In **Write**, start a new paragraph and choose **Ask about this paragraph**. Select **Draft from excerpts** under **Writing task**. Choose the Harbor passage, then click **Ask**. Compare the quotation with page 2 before you accept it. [Try another wording or check a number](docs/GUIDE.md#draft-and-check-a-passage).

## Follow a result back to its source

| To do this | Open |
| --- | --- |
| Compare editions or correct a publication year | [Source library](docs/GUIDE.md#review-the-source-library) |
| Inspect a screening decision or compare two runs | [Workflow inspector](docs/GUIDE.md#inspect-a-run) |
| Review suggestions or export a manuscript with citations | [Writing guide](docs/GUIDE.md#write-from-the-evidence) |
| Check why a proposed R fix breaks another test | [Patch example](docs/GUIDE.md#review-a-patch) |

## Keep control of your notes

By default, you keep source copies, notes and revision history in `~/Documents/reviewr-projects`. Back up that folder. Anyone with read access can see its contents. Use a portable export to share selected records without private notes.

For a local analysis script or an assistant you authorize, see the [JSON Lines examples](docs/GUIDE.md#review-records-and-local-agents). You decide whether to grant access. The current app uses local rules and scripted workflows. You make the support judgments.

## Development

This is a single-user development build. See the [test guide](docs/GUIDE.md#development-and-scope) and [regression log](docs/BUG-SWEEPS.md). The maintainers have yet to select a [distribution license](LICENSE).
