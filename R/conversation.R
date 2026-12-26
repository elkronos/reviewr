# One local conversation per project. These prompts describe completed work.
# They cannot run steps, approve a review or dispatch a provider request.
read_thread <- function(dir) {
  rows <- sqlite(dir, "SELECT body FROM conversation ORDER BY seq;")
  if (!nzchar(rows)) return(list())
  lapply(strsplit(rows, "\n", fixed = TRUE)[[1L]], jsonlite::fromJSON, simplifyVector = FALSE)
}

# Send only the displayed exchanges for the project-wide log.
thread_summary <- function(entries) {
  lapply(entries,function(t) t[c("label","question","answer")])
}

target_history <- function(entries,pin) {
  key <- if (pin$type=="step") "step" else "block"
  Filter(function(t) identical(t$context$type,pin$type) &&
           identical(t$context[[key]],pin[[key]]),entries)
}

ask_step <- function(dir, step, prompt) {
  if (length(step) != 1L || !is.numeric(step) || !step %in% 1:5 ||
      !is.character(prompt) || length(prompt) != 1L || !prompt %in% c("explain", "check"))
    stop("Choose a review step and a suggested question.")
  job <- catalogue(dir)
  if (step > job$completed || (step == 5 && job$state != "complete"))
    stop("This step is still in progress.")
  total <- length(job$papers)
  matched <- sum(vapply(job$papers, function(p) identical(p$decision, "include"), logical(1)))
  label <- c("Plan", "Gather", "Screen", "Extract", "Draft")[[step]]
  if (prompt == "explain") {
    question <- "How does this step work?"
    answer <- switch(step,
      sprintf("You supplied %d file%s. The worker will read local copies and look for at most one matching passage in each. You can pause after each step. No API key is needed.",
              total, if (total == 1) "" else "s"),
      sprintf("The worker read %d pages across the supplied files. It kept the page order and collapsed whitespace for matching. Scanned images need manual review.",
              sum(vapply(job$papers, function(p) as.numeric(p$count), numeric(1)))),
      sprintf("The screen kept %d of %d sources. It ranks sentences by shared keywords, breaking ties in favor of sentences containing numbers. A low score can miss relevant synonyms.", matched, total),
      sprintf("The worker checked %d matching passage%s against the text on the cited page. The scripted reply repeats the selected wording. Only a person can judge its relevance.",
              matched, if (matched == 1) "" else "s"),
      sprintf("The draft shows %d quoted passage%s. It makes no synthesis or statistical comparison. Your notes and verdicts stay attached to each passage.",
              length(job$claims), if (length(job$claims) == 1) "" else "s"))
    if (step==3L && job$settings$values$minimum>1L)
      answer <- step_reply(step_context(dir,3L))
    if (job$coded && step==1L)
      answer <- "The worker will look for each supplied claim and finding on its cited page. The entire check runs locally."
    if (job$coded && step==4L)
      answer <- "The worker checks both excerpts against the same page, preserving numbers and signs. The wording alone cannot establish support."
    if (job$coded && step==3L)
      answer <- "Each coded pair must match its own page. A missing or ambiguous pair stays in the manual list. Uncoded papers use question terms."
    if (job$coded && step==5L)
      answer <- "The draft shows supplied statements. Compare each with the actual page. Claim support and finding accuracy are separate decisions."
  } else {
    question <- "What should I check?"
    answer <- c(
      "Check the question and source list. If either is wrong, choose New review to start a separate plan.",
      "Compare the page counts with the originals. Missing text can mean an image-only PDF or a page the extractor could not read.",
      "Read the sources without a match as well. Check for synonyms and negative findings that a keyword search may have missed.",
      "Check the page number, units, qualifiers and surrounding sentences before deciding whether each passage answers the question.",
      "Open a citation, compare the wording with the surrounding page and record your verdict. Note any qualifications or counterexamples, then save the review."
    )[[step]]
  }
  row <- list(project = job$id, step = step, label = label, question = question,
              answer = answer, method = "scripted", created = stamp())
  sqlite(dir, paste0("INSERT INTO conversation(body) VALUES(", sql_text(as_json(row)), ");"))
  read_thread(dir)
}
