# This worker has no provider path. Its only clients return predetermined JSON.
suppressPackageStartupMessages(library(harnessr))
hr_options(offline_only = TRUE, verbose = FALSE)
script <- sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE))
limits <- jsonlite::read_json(file.path(dirname(script),"limits.json"))
args <- commandArgs(TRUE)
dir <- normalizePath(args[[1]], mustWork = TRUE)
attempt <- args[[2]]
stopifnot(grepl("^[a-f0-9]{20}$", attempt))
watch <- file.path(dir, attempt)
read <- function(file) jsonlite::read_json(file.path(dir, file), simplifyVector = FALSE)
encode <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE, digits = NA,
                                                     null = "null", na = "null"))
# A full disk can show up only as a warning when a file closes. Never publish
# or record a file that is shorter than its contents.
save_text <- function(text, path) {
  bytes <- charToRaw(paste0(paste(enc2utf8(text),collapse="\n"),"\n"))
  done <- tryCatch({
    writeBin(bytes,path)
    TRUE
  },error=function(e) FALSE,warning=function(w) FALSE)
  if (!done || !isTRUE(file.size(path)==length(bytes)))
    stop("A step could not be saved. Check the free disk space, then resume.")
}
put <- function(file, x) {
  tmp <- tempfile(".pending-", dir)
  on.exit(unlink(tmp))
  save_text(encode(x), tmp)
  if (!file.rename(tmp, file.path(dir, file))) stop("Could not save a checkpoint.")
}
for (n in seq_len(200L)) {
  job <- tryCatch(read("status.json"), error = function(e) NULL)
  if (identical(job$attempt, attempt) && identical(job$state, "running")) break
  Sys.sleep(.05)
}
stopifnot(identical(job$attempt, attempt), identical(job$state, "running"))
report <- function(state, step, message = NULL) {
  if (!identical(read("status.json")$attempt, attempt)) stop("Superseded attempt.")
  job$state <- state
  job$step <- step
  job$message <- message
  if (state != "running") job$finished <- format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz="UTC")
  put(file.path(attempt,"attempt.json"), job)
  put("status.json", job)
}
check_sources <- function(plan) {
  for (paper in plan$papers) {
    path <- file.path(dir, paper$file)
    if (!file.exists(path) || !identical(digest::digest(file = path, algo = "sha256"), paper$hash))
      stop("An input changed. Make a new plan with the current papers.")
  }
}
check_stop <- function() {
  if (hr_stop_requested() || file.exists(file.path(watch, "requested")))
    stop("Stop requested.")
}
pages_of <- function(paper) {
  path <- file.path(dir, paper$file)
  text <- if (endsWith(path, ".pdf")) {
    if (pdftools::pdf_info(path)$pages > limits$pages) stop("Use a PDF of ",limits$pages," pages or fewer.")
    pdftools::pdf_text(path)
  } else {
    bytes <- readBin(path, "raw", n = file.size(path))
    if (any(bytes == as.raw(0))) stop("Remove embedded NULs or convert the file to UTF-8.")
    x <- rawToChar(bytes)
    if (!validUTF8(x)) stop("Use UTF-8 text or a PDF with a text layer.")
    strsplit(enc2utf8(x), "\f", fixed = TRUE)[[1]]
  }
  if (sum(nchar(text)) > limits$characters) stop("Use a document with at most ",limits$characters," characters.")
  text <- trimws(gsub("[[:space:]]+", " ", soft_signs(text)))
  as.list(text)
}

source(file.path(dirname(script),"coding.R"),local=TRUE)

# Select one complete, literal sentence per matching document. Leave weak or
# unreadable items for the reviewer. These scores make no assertion of support.
terms <- function(text) {
  words <- unique(strsplit(tolower(text), "[^[:alnum:]]+")[[1]])
  setdiff(words[nchar(words) >= 3L], c("and","for","with","that","from","this","these",
    "the","into","what","when","where","why","how","are","was","were","does","did",
    "has","have","had","will","about","affect","effect","can","any","which","than",
    "their","such","there","review","find","summarize","results","papers","studies"))
}

# Layout text can run across two columns and join the halves of unrelated
# sentences. Accept wording from a PDF only if its words follow one another
# both by position and in the order the page was drawn. Either one alone misses
# a narrow gap or a page drawn row by row. Hyphens may differ.
printed <- function(paper) {
  if (!endsWith(paper$file,".pdf")) return(function(page,quote) TRUE)
  plain <- function(x) gsub("[\\s\u00ad\u2010-]+","",enc2utf8(x),perl=TRUE)
  # Poppler lists right-to-left words from the left and reverses their letters.
  # Restore each line and compare letters and digits alone.
  right <- "[\u0590-\u08ff\ufb1d-\ufdff\ufe70-\ufefc]"
  letters <- function(x) gsub("[^\\p{L}\\p{N}]+","",enc2utf8(x),perl=TRUE)
  data <- NULL
  restored <- function(page) {
    if (is.null(data)) data <<- pdftools::pdf_data(file.path(dir,paper$file))
    words <- data[[page]]
    turned <- grepl(right,words$text,perl=TRUE)
    text <- words$text
    text[turned] <- vapply(text[turned],function(x) intToUtf8(rev(utf8ToInt(x))),"")
    line <- cumsum(c(TRUE,abs(diff(words$y))>3))
    letters(paste(unlist(lapply(split(seq_along(text),line),function(i) text[rev(i)])),collapse=""))
  }
  placed <- drawn <- NULL
  function(page,quote) {
    if (grepl(right,quote,perl=TRUE))
      return(isTRUE(tryCatch(grepl(letters(quote),restored(page),fixed=TRUE),error=function(e) FALSE)))
    if (is.null(drawn)) {
      path <- file.path(dir,paper$file)
      drawn <<- plain(pdftools::pdf_text(path,raw=TRUE))
      # Older Poppler builds have no word positions.
      placed <<- tryCatch(vapply(pdftools::pdf_data(path),function(x) plain(paste(x$text,collapse="")),""),
                          error=function(e) drawn)
    }
    grepl(plain(quote),drawn[page],fixed=TRUE) && grepl(plain(quote),placed[page],fixed=TRUE)
  }
}

choose <- function(pages, question, whole=function(page,quote) TRUE) {
  query <- terms(question)
  best <- list(quote = NULL, hits = 0L)
  mixed <- short <- FALSE
  for (i in seq_along(pages)) {
    check_stop()
    sentences <- strsplit(pages[[i]], "(?<=[.!?]) +", perl = TRUE)[[1]]
    for (s in sentences) {
      if (nchar(s) < 12L || nchar(s) > 700L) next
      hit <- length(intersect(query, terms(s)))
      if (hit > 0 && brief(s)) {
        short <- TRUE
        next
      }
      rank <- 2L * hit + as.integer(grepl("[[:digit:]]", s))
      if (hit > 0 && rank > (if (is.null(best$rank)) 0L else best$rank)) {
        if (whole(i,s)) best <- list(page = i, quote = s, hits = hit, rank = rank) else mixed <- TRUE
      }
    }
  }
  list(best = best, mixed = mixed && !best$hits, short = short && !best$hits)
}

# harnessr tidies a document before it looks for a quotation, so it has to be
# given the same tidied words. The saved quotation keeps the page's own text.
tidy <- function(x) {
  x <- gsub("[\u200b\u200e\u200f\ufeff\u00ad]","",enc2utf8(x),perl=TRUE)
  x <- gsub("[\\x01-\\x08\\x0b\\x0c\\x0e-\\x1f]"," ",x,perl=TRUE)
  from <- c("\ufb00","\ufb01","\ufb02","\ufb03","\ufb04")
  to <- c("ff","fi","fl","ffi","ffl")
  for (i in seq_along(from)) x <- gsub(from[i],to[i],x,fixed=TRUE)
  x
}
# It also refuses a document of fewer than 20 characters.
brief <- function(x) nchar(gsub("\\s+"," ",trimws(tidy(x)),perl=TRUE))<20L

call_script <- function(value) {
  reply <- encode(value)
  hr_mock_client(function(messages, params) reply)
}

run_stage <- function(k, plan) {
  if (k == 2L) return(lapply(plan$papers, function(paper) {
    check_stop()
    gathered <- coded_page(paper,pages_of(paper))
    pages <- gathered$pages
    if (!is.null(gathered$matched)) paper$matched <- gathered$matched
    put(paste0("pages-", paper$index, ".json"), pages)
    c(paper, list(count = length(pages), readable = any(nzchar(unlist(pages)))))
  }))
  if (k == 3L) return(lapply(read("stage-2.json"), function(doc) {
    check_stop()
    if (!is.null(doc$coding)) {
      if (is.null(doc$matched)) {
        doc$decision <- "unclear"
        doc$reason <- "Could not uniquely locate both coded passages on the cited page. Check the source manually."
        return(doc)
      }
      if (brief(doc$matched$quote)) {
        doc$decision <- "unclear"
        doc$reason <- "The coded passage is too short to verify. Check the source manually."
        return(doc)
      }
      doc$quote <- doc$matched$quote
      doc$page <- doc$matched$page
      doc$decision <- "include"
      doc$reason <- "Both coded passages located on the cited page. Support needs human review."
      save_text(tidy(doc$quote),file.path(dir,paste0("excerpt-",doc$index,".txt")))
      return(doc)
    }
    found <- choose(read(paste0("pages-", doc$index, ".json")), plan$question, printed(doc))
    picked <- found$best
    minimum <- plan[["settings"]][["minimum"]]
    if (!is.null(minimum) && picked$hits<minimum && minimum>1L && !found$mixed && !found$short) {
      doc$decision <- "unclear"
      doc$reason <- paste("Best sentence matched",picked$hits,"of",minimum,"required words. Review manually.")
      return(doc)
    }
    if (!picked$hits) {
      doc$decision <- "unclear"
      doc$reason <- if (found$mixed) "The matching text may mix separate columns. Review manually." else
        if (found$short) "The matching text is too short to verify. Review manually." else
        if (isTRUE(doc$readable)) "No matching sentence. Review manually." else
        "No text layer. This document needs manual review."
      return(doc)
    }
    # Scope the scripted calls to the selected excerpt, never a whole unrelated file.
    path <- file.path(dir, paste0("excerpt-", doc$index, ".txt"))
    quote <- tidy(picked$quote)
    save_text(quote, path)
    client <- call_script(list(decision = "include", reason = "Contains question terms.",
      criterion = "Contains question terms", quote = quote))
    sc <- gr_screen(path, question = plan$question, include = "Contains question terms",
                    client = client, recipe = "fast", max_total_calls = 4L, max_total_usd = 1)
    check_stop()
    if (!isTRUE(sc$table$verified[1]) || !identical(sc$table$decision[1], "include")) {
      doc$decision <- "unclear"
      doc$reason <- "Could not verify the excerpt. Review manually."
      return(doc)
    }
    c(doc, picked, list(decision = "include", reason = paste(picked$hits, if (picked$hits == 1) "question term matched" else "question terms matched")))
  }))
  if (k == 4L) {
    selected <- Filter(function(d) identical(d$decision, "include"), read("stage-3.json"))
    return(lapply(selected, function(doc) {
      check_stop()
      quote <- tidy(doc$quote)
      client <- call_script(list(finding = quote, finding__quote = quote))
      ex <- gr_extract(file.path(dir, paste0("excerpt-", doc$index, ".txt")),
              fields = gr_fields(finding = gr_field("A literal passage")), goal = plan$question,
              client = client, recipe = "fast", require_quote = TRUE, on_error = "stop",
              max_total_calls = 4L, max_total_usd = 1)
      check_stop()
      page <- read(paste0("pages-", doc$index, ".json"))[[doc$page]]
      if (!isTRUE(ex$evidence$verified[1]) || !identical(ex$table$finding[1], quote) ||
          !grepl(doc$quote, page, fixed = TRUE)) stop("An excerpt could not be verified against its page.")
      if (!is.null(doc$coding) && !grepl(doc$matched$finding,page,fixed=TRUE))
        stop("The coded finding could not be verified against its page.")
      doc$id <- paste0("claim-", doc$index)
      doc
    }))
  }
  extracted <- read("stage-4.json")
  list(claims = extracted, completed = format(Sys.time(), tz = "UTC", usetz = TRUE))
}

main <- function() {
  plan <- read("plan.json")
  version <- digest::digest(enc2utf8(encode(plan)),algo="sha256",serialize=FALSE)
  if (!identical(job[["version"]],version)) stop("The plan changed before the worker started.")
  if (!identical(plan$engine, as.character(utils::packageVersion("harnessr"))))
    stop("The package version changed. Create a new plan.")
  runtime <- job$pipeline$runtime
  if (!is.null(runtime)) {
    engine <- system.file("R","harnessr.rdb",package="harnessr",mustWork=TRUE)
    if (!identical(runtime$engineCode,digest::digest(file=engine,algo="sha256")) ||
        !identical(runtime$poppler,pdftools::poppler_config()$version) ||
        !identical(runtime$locale,Sys.getlocale("LC_CTYPE")) ||
        !all(vapply(names(runtime$packages),function(p)
          identical(runtime$packages[[p]],as.character(utils::packageVersion(p))),logical(1))))
      stop("The local runtime changed before startup. Reopen the workflow.")
  }
  for (file in names(runtime$worker)) {
    path <- file.path(dirname(script),file)
    if (!identical(digest::digest(file=path,algo="sha256"),job$pipeline$runtime$worker[[file]]))
      stop("The workflow code changed before startup.")
  }
  for (file in names(job$receipts)) {
    if (!identical(digest::digest(file=file.path(dir,file),algo="sha256"),job$receipts[[file]]))
      stop("A checkpoint changed before startup.")
    receipt <- read(file)
    for (item in names(receipt))
      if (!identical(digest::digest(file=file.path(dir,item),algo="sha256"),receipt[[item]]))
        stop("A saved result changed before startup.")
  }
  check_sources(plan)
  labels <- c("Plan", "Gather", "Screen", "Extract", "Draft")
  for (k in 2:5) {
    check_stop()
    receipt <- paste0("stage-", k, ".json")
    if (file.exists(file.path(dir, receipt))) next
    report("running", k)
    hr_progress(labels[[k]], event = "start")
    result <- run_stage(k, plan)
    check_stop()
    check_sources(plan)
    # Publish the checksum before the checkpoint becomes eligible for reuse.
    temp <- tempfile(".pending-",dir)
    save_text(encode(result),temp)
    extras <- if (k == 2L) paste0("pages-",seq_along(plan$papers),".json") else
      if (k == 3L) unlist(lapply(result, function(r) {
        if (identical(r$decision,"include")) paste0("excerpt-",r$index,".txt")
      }), use.names=FALSE)
    paths <- c(temp, if (length(extras)) file.path(dir,extras))
    hashes <- as.list(vapply(paths, function(p) digest::digest(file=p,algo="sha256"), "",
                             USE.NAMES=FALSE))
    names(hashes) <- c(receipt,extras)
    put(paste0("receipt-",k,".json"),hashes)
    if (!file.rename(temp,file.path(dir,receipt))) stop("Cannot finish this step.")
    job$receipts[[paste0("receipt-",k,".json")]] <<- digest::digest(
      file=file.path(dir,paste0("receipt-",k,".json")),algo="sha256")
    hr_progress(labels[[k]], event = "end")
    check_stop()
    if (k < 5L) {
      override <- plan[["settings"]][[c("gather","screen","extract")[k-1L]]]
      pause <- if (is.null(override) || override=="inherit") isTRUE(plan$manual) else override=="pause"
      if (pause) return(k)
    }
  }
  check_stop()
  NULL
}
tryCatch({
  paused <- hr_watch(main(), dir = watch)
  if (file.exists(file.path(watch, "requested"))) {
    report("stopped", read("status.json")$step)
  } else if (is.null(paused)) {
    report("complete", 5L)
  } else {
    report("paused", paused)
  }
}, error = function(e) {
  step <- read("status.json")$step
  if (identical(conditionMessage(e), "Stop requested.") ||
      file.exists(file.path(watch, "requested"))) {
    report("stopped", step, "Completed steps are saved. Resume when you are ready.")
  } else {
    report("failed", step, paste("Could not finish this step.", conditionMessage(e)))
  }
})
