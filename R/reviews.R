# The shell reads a private SQL file, with all user text encoded as UTF-8 bytes.
# Neither shell commands nor user content are interpolated into command arguments.
sqlite <- function(dir, sql, readonly = FALSE, db = file.path(dir, "reviews.sqlite3")) {
  command <- Sys.which("sqlite3")
  if (!nzchar(command)) stop("The SQLite command line shell is required.")
  input <- tempfile(".query-", if (readonly) tempdir() else dir)
  on.exit(unlink(input))
  writeLines(c(".bail on", ".timeout 3000", "PRAGMA trusted_schema=OFF;", sql), input)
  out <- processx::run(command, c("-batch", "-noheader", "-init", "/dev/null",
                   if (readonly) c("-readonly","-safe"), db), stdin = input, env = local_env(),
                   timeout = 6000, error_on_status = FALSE)
  if (out$status != 0L && readonly) stop("The database is unreadable or has the wrong format.")
  if (out$status != 0L) stop("Review storage is unavailable. Your note has not been saved.")
  out$stdout
}

sql_text <- function(value) {
  paste0("CAST(X'", paste(format(charToRaw(enc2utf8(value))), collapse = ""), "' AS TEXT)")
}

review_tables <- function(dir, db=file.path(dir,"reviews.sqlite3")) {
  tables <- strsplit(sqlite(dir,"SELECT name FROM sqlite_schema WHERE type='table';",TRUE,db),
                     "\n",fixed=TRUE)[[1L]]
  if (!"history" %in% tables) stop("Review history is missing or incomplete. Restore the database.")
  tables
}

check_decisions <- function(dir, rows, plan=check_plan(dir)) {
  if (!length(rows)) return(invisible(TRUE))
  ids <- vapply(plan$papers,function(p) as.character(p$index),"")
  for (row in rows) {
    if (!identical(row$project,basename(dir))) stop("Review belongs to a different project.")
    idx <- match(row$item_id,paste0(row$kind,"-",ids))
    if (!isTRUE(row$kind %in% c("claim","finding")) || length(idx)!=1L || is.na(idx) ||
        !identical(row$source_version,plan$papers[[idx]]$hash))
      stop("A review refers to different source evidence. Restore the correct database.")
    check_coded_decision(row,plan$papers[[idx]])
  }
  invisible(TRUE)
}

init_reviews <- function(dir) {
  if (!file.exists(file.path(dir, "reviews.sqlite3")) &&
      file.exists(file.path(dir, "reviews.jsonl")))
    stop("Review history is missing. Restore the database before continuing.")
  if (file.exists(file.path(dir,"reviews.sqlite3"))) verify_database(dir,basename(dir))
  sqlite(dir, paste0("CREATE TABLE IF NOT EXISTS project_info (
    id INTEGER PRIMARY KEY CHECK(id=1), project TEXT NOT NULL);
    INSERT OR IGNORE INTO project_info VALUES(1,",sql_text(basename(dir)),");
    CREATE TABLE IF NOT EXISTS history (
    target TEXT NOT NULL, revision INTEGER NOT NULL, body TEXT NOT NULL,
    PRIMARY KEY(target, revision));
    CREATE TABLE IF NOT EXISTS writing_head (
      id INTEGER PRIMARY KEY CHECK(id=1), revision INTEGER NOT NULL);
    INSERT OR IGNORE INTO writing_head VALUES(1,0);
    CREATE TABLE IF NOT EXISTS writing (
      revision INTEGER PRIMARY KEY, body TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS drafts (
      target TEXT NOT NULL, slot TEXT NOT NULL, token TEXT NOT NULL, body TEXT NOT NULL,
      PRIMARY KEY(target, slot));
    CREATE TABLE IF NOT EXISTS library_head(
      id INTEGER PRIMARY KEY CHECK(id=1), revision INTEGER NOT NULL, checksum TEXT NOT NULL);
    INSERT OR IGNORE INTO library_head VALUES(1,0,'');
    CREATE TABLE IF NOT EXISTS library_history(
      revision INTEGER PRIMARY KEY, body TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS reference_history(
      source INTEGER NOT NULL, revision INTEGER NOT NULL, body TEXT NOT NULL,
      PRIMARY KEY(source,revision));
    CREATE TABLE IF NOT EXISTS allowance(
      id INTEGER PRIMARY KEY CHECK(id=1), cap INTEGER NOT NULL, revision INTEGER NOT NULL);
    INSERT OR IGNORE INTO allowance VALUES(1,0,0);
    CREATE TABLE IF NOT EXISTS reservations(
      request TEXT PRIMARY KEY, purpose TEXT NOT NULL, amount INTEGER NOT NULL,
      cost INTEGER, created TEXT NOT NULL, settled TEXT);
    CREATE TABLE IF NOT EXISTS conversation (seq INTEGER PRIMARY KEY, body TEXT NOT NULL);
    CREATE VIEW IF NOT EXISTS latest AS SELECT * FROM history h WHERE NOT EXISTS
    (SELECT 1 FROM history h2 WHERE h2.target=h.target AND h2.revision>h.revision);"))
  provider_schema(dir)
  publish_reviews(dir)
}

publish_reviews <- function(dir) {
  text <- sqlite(dir, "SELECT body FROM latest ORDER BY target;")
  rows <- if (nzchar(text)) strsplit(text, "\n", fixed = TRUE)[[1]] else character()
  if (length(rows)) {
    plan <- check_plan(dir)
    check_decisions(dir,review_rows(text),plan)
    intact <- vapply(plan$papers, function(p) original_unchanged(dir, p), logical(1))
    links <- library_checked_links(dir,library_state(library_events(dir))$links,plan)
    hashes <- vapply(plan$papers[intact], function(p) p$hash, "")
    rows <- vapply(rows, function(line) {
      row <- jsonlite::fromJSON(line, simplifyVector = FALSE)
      row$source_current <- row$source_version %in% hashes
      row$saved_status <- row$status
      if (!row$source_current || library_recheck(links,row$item_id,row)) row$status <- "needs_investigation"
      as_json(row)
    }, "", USE.NAMES = FALSE)
  }
  replace_text(file.path(dir, "reviews.jsonl"), rows)
  invisible(TRUE)
}

get_review <- function(dir, id) {
  x <- sqlite(dir, paste0("SELECT body FROM latest WHERE target=", sql_text(id), ";"))
  if (!nzchar(x)) return(list(revision = 0L, status = "unreviewed", notes = ""))
  row <- jsonlite::fromJSON(x, simplifyVector = FALSE)
  check_decisions(dir,list(row))
  row
}

validate_review <- function(claim, status, notes, revision, result_page) {
  if (!is.numeric(revision) || length(revision) != 1L || !is.finite(revision) ||
      revision < 0 || revision != floor(revision)) stop("Reopen the current review.")
  if (!is.character(status) || length(status) != 1L ||
      !status %in% c("verified", "incorrect", "needs_investigation", "unreviewed") ||
      !is.character(notes) || length(notes) != 1L || is.na(notes) || nchar(notes) > 8000L)
    stop("Choose a verdict and use a note of at most 8,000 characters.")
  if (!is.null(result_page)) {
    if (length(result_page) != 1L || !is.numeric(result_page) || !is.finite(result_page) ||
        result_page != floor(result_page) || result_page < 1L ||
        result_page > claim$count || result_page == claim$page)
      stop("Choose a different page from this source for the result.")
    result_page <- as.integer(result_page)
  }
  result_page
}

save_review <- function(dir, claim, status, notes, revision, result_page = NULL,
                        slot = NULL, recovered = NULL, restored_from = NULL, expected_links = NULL) {
  if (!original_unchanged(dir, claim)) stop("The source changed. Start a new review before saving.")
  current <- resolve_claim(dir,claim$id)
  if (!identical(current,claim)) stop("The cited evidence has changed. Reopen the project.")
  checked_pages(dir,claim)
  events <- library_events(dir)
  links <- library_checked_links(dir,library_state(events)$links)
  ids <- library_ids(links,claim$id)
  if (!missing(expected_links) &&
      !setequal(unlist(expected_links,use.names=FALSE),unlist(ids,use.names=FALSE)))
    stop("The linked evidence changed. Reopen the citation and compare before saving.")
  if (!is.null(restored_from)) {
    prior <- if (restored_from>0L) Filter(function(z) z$revision==restored_from,
                                        history_for(dir,claim$id))[[1L]]
    ids <- prior$context$links
  }
  if (status=="verified" && library_recheck(links,claim$id,list()))
    stop("A linked source changed. Restore or remove that link before verifying.")
  old <- get_review(dir, claim$id)
  # A client that predates result links must not erase one by updating a note.
  if (missing(result_page)) result_page <- old$context$result_page
  result_page <- validate_review(claim, status, notes, revision, result_page)
  cleanup <- draft_cleanup(claim$id, slot, recovered)
  if (old$revision > 0 && !identical(old$source_version, claim$hash))
    stop("The evidence has changed. Recheck the source.")
  if (is.null(restored_from) && identical(old$status, status) && identical(old$notes, notes) &&
      identical(old$context$result_page, result_page) && identical(old$context$links,ids) &&
      old$revision > 0) {
    if (nzchar(cleanup)) sqlite(dir, cleanup)
    return(old)
  }
  if (!identical(as.numeric(revision), as.numeric(old$revision)))
    stop("Another window changed this review. Copy your note and reopen the citation to compare.")
  next_rev <- old$revision + 1L
  row <- list(schema_version = 1L, project = basename(dir),
              kind = if (identical(claim$kind,"finding")) "finding" else "claim",
              item_id = claim$id, status = status, notes = notes, revision = next_rev,
              reason = if (is.null(restored_from)) "human" else "restored", actor = "human",
              restored_from = restored_from, updated_at = stamp(), source_version = claim$hash,
              context = list(document = claim$name, page = claim$page, quote = claim$quote,
                             result_page = result_page,
                             question = read_json(file.path(dir, "plan.json"))$question))
  if (!is.null(claim$coding)) {
    row$context$statement <- claim$statement
    row$context$record_id <- claim$record
    row$context$paper_id <- claim$coding$paper
    row$context$exercise <- claim$coding$exercise
  }
  row$context$links <- ids
  key <- sql_text(claim$id)
  result <- sqlite(dir, paste0("BEGIN IMMEDIATE; INSERT INTO history SELECT ", key,
    ",", next_rev, ",", sql_text(as_json(row)), " WHERE (SELECT COALESCE(MAX(revision),0)
     FROM history WHERE target=", key, ")=", old$revision,
    " AND (SELECT count(*) FROM library_history)=",length(events),"; SELECT changes(); ",
    if (nzchar(cleanup)) sub(";$", " AND changes()=1;", cleanup) else "", " COMMIT;"))
  if (trimws(result) != "1") stop("Another window saved first. Reopen and compare your note.")
  row
}
