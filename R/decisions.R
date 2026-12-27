# A passage can be accurate but fail to answer the question. Use distinct
# target IDs so each judgment keeps its own history, drafts and result link.
as_target <- function(claim, kind) {
  if (!isTRUE(kind %in% c("claim","finding"))) stop("Unknown review target.")
  if (!is.null(claim$coding)) {
    claim$statement <- claim$coding[[kind]]$text
    claim$record <- claim$coding[[kind]]$id
    claim$quote <- if (kind=="claim") claim$matched$quote else claim$matched$finding
  }
  claim$kind <- kind
  claim$id <- paste0(kind,"-",claim$index)
  claim
}

review_rows <- function(text) {
  if (!nzchar(text)) return(list())
  lapply(strsplit(text,"\n",fixed=TRUE)[[1L]],jsonlite::fromJSON,simplifyVector=FALSE)
}

history_for <- function(dir, id) {
  rows <- review_rows(sqlite(dir,paste0("SELECT body FROM history WHERE target=",sql_text(id),
                                       " ORDER BY revision DESC;"),TRUE))
  check_decisions(dir,rows)
  rows
}

restore_decision <- function(dir, claim, revision, prior) {
  if (length(prior)!=1L || !is.numeric(prior) || !is.finite(prior) ||
      prior < 0 || prior != floor(prior)) stop("Select a saved revision.")
  latest <- get_review(dir,claim$id)
  if (latest$revision!=revision) stop("Another window changed this review. Compare the latest version.")
  if (prior>=latest$revision) stop("Choose an earlier revision.")
  previous <- list(status="unreviewed",notes="")
  if (prior>0) {
    rows <- history_for(dir,claim$id)
    row <- Filter(function(r) r$revision==prior,rows)
    if (length(row)!=1L || !identical(row[[1]]$source_version,claim$hash))
      stop("That revision used different evidence.")
    previous <- row[[1]]
  }
  save_review(dir,claim,previous$status,previous$notes,revision,
              previous$context$result_page,restored_from=prior)
}

review_targets <- function(dir, draft, pending, references) {
  if (!length(draft$claims)) return(list(claims=list(),findings=list()))
  saved <- review_rows(sqlite(dir,"SELECT body FROM latest;",TRUE))
  check_decisions(dir,saved)
  names(saved) <- vapply(saved,function(r) r$item_id,"")
  links <- library_checked_links(dir,library_state(library_events(dir))$links)
  intact <- vapply(draft$claims,function(c) original_unchanged(dir,c),logical(1))
  entries <- function(kind) lapply(seq_along(draft$claims),function(i) {
    c <- as_target(draft$claims[[i]],kind)
    row <- saved[[c$id]]
    recheck <- library_recheck(links,c$id,row)
    verdict <- if (!intact[i] || recheck) "needs_investigation" else if (is.null(row)) "unreviewed" else row$status
    ref <- references[[as.character(c$index)]]
    list(id=c$id,kind=kind,index=c$index,quote=c$quote,name=c$name,page=c$page,
         statement=c$statement,record=c$record,assessment=c$coding$assessment,
         exercise=c$coding$exercise,layout=c$matched$layout,
         recheck=recheck,links=library_ids(links,c$id),
         count=c$count,version=c$hash,available=intact[i],pending=c$id %in% pending,
         noted=isTRUE(nzchar(trimws(row$notes))),verdict=verdict,
         label=if (!is.null(ref)) citation_label(ref$fields,c$name) else c$name)
  })
  list(claims=entries("claim"),findings=entries("finding"))
}
