# Every library batch records its corrections twice in the same transaction.
# Compare both directions on the same read snapshot. A sequence check alone
# misses a lost final row, and a later undo must leave the earlier row intact.
reference_query <- function(dir,sql,db=file.path(dir,"reviews.sqlite3"),batches=TRUE,counted=TRUE) {
  # Older projects can have individual corrections but no library events.
  check <- if (!batches) {
    "SELECT NOT EXISTS(SELECT 1 FROM reference_history WHERE json_extract(body,'$.batch') IS NOT NULL);"
  } else "WITH expected AS (
    SELECT json_extract(h.body,'$.id'),json_extract(c.value,'$.index'),
           json_extract(c.value,'$.revision'),json_extract(c.value,'$.before'),
           json_extract(c.value,'$.after'),json_extract(c.value,'$.fields')
    FROM library_history h, json_each(h.body,'$.changes') c
  ), recorded AS (
    SELECT json_extract(body,'$.batch'),source,revision,json_extract(body,'$.before'),
           json_extract(body,'$.fields'),json_extract(body,'$.changes')
    FROM reference_history WHERE json_extract(body,'$.batch') IS NOT NULL
  )
  SELECT NOT EXISTS(SELECT * FROM expected EXCEPT SELECT * FROM recorded)
     AND NOT EXISTS(SELECT * FROM recorded EXCEPT SELECT * FROM expected);"
  # An individual correction has no library event, so only its count can show
  # that the latest one was lost.
  ask <- function(whole) sqlite(dir,paste0("BEGIN; SELECT ",whole,";",check,sql," COMMIT;"),TRUE,db)
  text <- if (counted) tryCatch(ask(rows_counted_sql("reference_history")),error=function(e) "") else ask("1")
  if (!startsWith(text,"1\n")) {
    # A linked run from an earlier build has no count until it is opened.
    tables <- strsplit(sqlite(dir,"SELECT name FROM sqlite_schema WHERE type='table';",TRUE,db),
                       "\n",fixed=TRUE)[[1L]]
    if (!check_counts(dir,"reference_history",db,tables))
      stop("A saved reference correction is missing. Restore a verified backup.")
    text <- ask("1")
  }
  text <- substring(text,3L)
  if (!startsWith(text,"1\n"))
    stop("The reference corrections disagree with library history. Restore a verified backup.")
  review_rows(substring(text,3L))
}

reference_rows <- function(dir, index=NULL) {
  where <- if (is.null(index)) "" else paste0(" WHERE source=",as.integer(index))
  reference_query(dir,paste0("SELECT body FROM reference_history",where,
                             " ORDER BY source, revision DESC;"))
}

latest_references <- function(dir) {
  rows <- reference_rows(dir)
  ids <- vapply(rows,function(x) as.character(x$index),"")
  names(rows) <- ids
  rows[!duplicated(ids)]
}

citation_label <- function(fields,name) {
  text <- if (nzchar(fields$title)) fields$title else name
  if (nzchar(fields$year)) text <- paste0(text," (",fields$year,")")
  text
}

source_paper <- function(dir,index) {
  plan <- check_plan(dir)
  if (!is.numeric(index) || length(index)!=1L || !index %in% seq_along(plan$papers))
    stop("Select a file in this project.")
  plan$papers[[index]]
}

original_fields <- function(dir, paper) {
  keys <- if (endsWith(paper$file,".pdf") && original_unchanged(dir,paper)) {
    tryCatch(pdftools::pdf_info(file.path(dir,paper$file))$keys,error=function(e) NULL)
  }
  field <- function(x) if (is.character(x) && length(x)==1L && !is.na(x)) trimws(x) else ""
  # A PDF creation date is not evidence of a publication date.
  list(title=field(keys$Title),authors=field(keys$Author),year="",edition="",doi="")
}

reference_view <- function(dir,index) {
  paper <- source_paper(dir,index)
  past <- reference_rows(dir,index)
  original <- if (length(past)) past[[1]]$original else original_fields(dir,paper)
  list(index=paper$index,file=paper$name,hash=paper$hash,original=original,
       fields=if (length(past)) past[[1]]$fields else original,
       revision=if (length(past)) past[[1]]$revision else 0L,
       available=original_unchanged(dir,paper),history=past)
}

reference_list <- function(dir) {
  latest <- latest_references(dir)
  lapply(check_plan(dir)$papers,function(p) {
    update <- latest[[as.character(p$index)]]
    list(index=p$index,file=p$name,available=original_unchanged(dir,p),
         label=if (!is.null(update)) citation_label(update$fields,p$name) else p$name,
         revision=if (!is.null(update)) update$revision else 0L)
  })
}

preview_reference <- function(dir,index,revision,fields,reason) {
  view <- reference_view(dir,index)
  if (!view$available) stop("Restore the original file before editing its reference.")
  if (!isTRUE(revision==view$revision)) stop("A newer reference exists. Reopen it to compare.")
  clean <- function(x,limit) {
    if (!is.character(x) || length(x)!=1L || is.na(x) || nchar(x)>limit)
      stop("Check the length of each reference field.")
    trimws(x)
  }
  if (!is.list(fields)) stop("Enter the reference fields.")
  limits <- c(title=500L,authors=1500L,year=4L,edition=200L,doi=255L)
  next_fields <- lapply(names(limits),function(k) clean(fields[[k]],limits[[k]]))
  names(next_fields) <- names(limits)
  if (nzchar(next_fields$year) && !grepl("^[1-9][0-9]{3}$",next_fields$year))
    stop("Enter a four-digit year or leave it blank.")
  if (nzchar(next_fields$doi) && !grepl("^10[.][0-9]{4,9}/[^[:space:]]+$",next_fields$doi))
    stop("Use a DOI such as 10.1234/example, or leave it blank.")
  reason <- clean(reason,1000L)
  if (!nzchar(reason)) stop("Explain the correction so it can be reviewed later.")
  changes <- names(limits)[!vapply(names(limits),function(k)
    identical(view$fields[[k]],next_fields[[k]]),logical(1))]
  if (!length(changes)) stop("Edit a reference field before previewing.")
  linked <- Filter(function(x) x$index==index,checked_draft(dir)$claims)
  list(project=basename(dir),index=view$index,file=view$file,hash=view$hash,
       original=view$original,before=view$fields,fields=next_fields,reason=reason,
       revision=view$revision+1L,changes=as.list(changes),
       affected=lapply(linked,function(c) list(id=c$id,page=c$page,quote=c$quote)))
}

commit_reference <- function(dir,preview) {
  if (!identical(preview$project,basename(dir))) stop("Reopen the reference in this project.")
  paper <- source_paper(dir,preview$index)
  if (!identical(paper$hash,preview$hash) || !original_unchanged(dir,paper))
    stop("The file changed after preview. Reopen it.")
  preview$updated_at <- stamp()
  preview$actor <- "human"
  index <- as.integer(preview$index)
  sql <- paste0("BEGIN IMMEDIATE; INSERT INTO reference_history SELECT ",index,",",
                preview$revision,",",sql_text(as_json(preview)),
                " WHERE (SELECT coalesce(max(revision),0) FROM reference_history WHERE source=",
                index,")=",preview$revision-1L,"; SELECT changes(); COMMIT;")
  if (trimws(sqlite(dir,sql))!="1") stop("A newer reference exists. Reopen it to compare.")
  reference_view(dir,index)
}

check_references <- function(dir,plan,db=file.path(dir,"reviews.sqlite3"),batches=TRUE,counted=TRUE) {
  rows <- reference_query(dir,"SELECT json_object('index',source,'revision',revision,
    'hash',json_extract(body,'$.hash'),'source',json_extract(body,'$.index'),
    'version',json_extract(body,'$.revision')) FROM reference_history ORDER BY source,revision;",db,batches,counted)
  counts <- integer(length(plan$papers))
  for (row in rows) {
    i <- row$index
    if (!isTRUE(i %in% seq_along(plan$papers)) || !identical(i,row$source) ||
        !identical(row$version,row$revision) || !identical(counts[i]+1L,row$revision) ||
        !identical(plan$papers[[i]]$hash,row$hash))
      stop("A saved reference has lost its original source or revision.")
    counts[i] <- row$revision
  }
  invisible(TRUE)
}
