# Scratch copies are private to the project. They never enter review history or
# the JSONL export. A second session has its own slot, even for the same claim.
draft_list <- function(dir, claim) {
  text <- sqlite(dir, paste0("SELECT body FROM drafts WHERE target=", sql_text(claim$id),
                            " ORDER BY rowid DESC;"))
  if (!nzchar(text)) return(list())
  rows <- lapply(strsplit(text, "\n", fixed = TRUE)[[1]], jsonlite::fromJSON,
                 simplifyVector = FALSE)
  Filter(function(d) identical(d$project, basename(dir)) &&
           identical(d$source_version, claim$hash) && identical(d$id, claim$id), rows)
}

draft_cleanup <- function(id, slot = NULL, recovered = NULL) {
  where <- character()
  if (valid_id(slot)) where <- c(where, paste0("slot=", sql_text(slot)))
  if (valid_id(recovered)) where <- c(where, paste0("token=", sql_text(recovered)))
  if (!length(where)) return("")
  paste0("DELETE FROM drafts WHERE target=", sql_text(id),
         " AND (", paste(where, collapse = " OR "), ");")
}

write_draft <- function(dir, claim, slot, x) {
  if (!valid_id(slot) || !identical(claim$id, x$id)) stop("Reopen the claim before editing.")
  validate_review(claim, x$status, x$notes, x$revision, x$resultPage)
  if (!original_unchanged(dir, claim)) stop("The source changed. Copy your unfinished note.")
  row <- list(project = basename(dir), id = claim$id, token = short_id(),
              source_version = claim$hash, revision = x$revision,
              status = x$status, notes = x$notes, resultPage = x$resultPage, time = stamp())
  if (length(x[["links"]])) {
    ids <- unlist(x[["links"]],use.names=FALSE)
    if (!is.character(ids) || !all(vapply(ids,valid_id,logical(1)))) stop("Reopen the linked evidence.")
    row$links <- as.list(ids)
  }
  sqlite(dir, paste0("BEGIN IMMEDIATE;", draft_cleanup(claim$id, slot, x$recovered),
                     "INSERT INTO drafts(target, slot, token, body) VALUES(",
                     sql_text(claim$id), ",", sql_text(slot), ",", sql_text(row$token),
                     ",", sql_text(as_json(row)), "); COMMIT;"))
  invisible(row)
}
