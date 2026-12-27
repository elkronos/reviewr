# Build an immutable, project-scoped export from a single SQLite snapshot.
# In-progress text, raw logs, chat and source files are never part of a bundle.
export_bundle <- function(dir, include_notes=FALSE) project_lock(dir, {
  plan <- check_plan(dir)
  if (job_status(dir)$state!="complete") stop("Finish the review before exporting evidence.")
  if (verify_steps(dir,plan)!=5L) stop("The draft is incomplete.")
  work <- private_dir(tempfile("reviewr-export-"))
  on.exit(unlink(work,recursive=TRUE,expand=FALSE),add=TRUE)
  db <- private_dir(file.path(work,plan$id))
  sqlite(dir,paste0("VACUUM INTO ",sql_text(file.path(db,"reviews.sqlite3")),";"))
  revisions <- verify_database(db,plan$id,plan=plan)
  history <- review_rows(sqlite(db,"SELECT body FROM history ORDER BY rowid;",TRUE))
  saved <- review_rows(sqlite(db,"SELECT body FROM latest ORDER BY target;",TRUE))
  check_previous_snapshot(dir,saved)
  names(saved) <- vapply(saved,function(r) r$item_id,"")
  pending <- strsplit(sqlite(db,"SELECT DISTINCT target FROM drafts;",TRUE),"\n",fixed=TRUE)[[1L]]
  if (!isTRUE(include_notes)) {
    history <- lapply(history,function(r) { r$notes <- NULL; r })
    saved <- lapply(saved,function(r) { r$notes <- NULL; r })
  }
  original <- stage_data(dir,3L)
  claims <- stage_data(dir,5L)$claims
  references <- reference_rows(db)
  if (!isTRUE(include_notes))
    references <- lapply(references,function(r) { r$reason <- NULL; r })
  latest <- latest_references(db)
  events <- library_events(db)
  state <- library_state(events)
  links <- library_checked_links(dir,state$links,plan)
  if (!isTRUE(include_notes))
    events <- lapply(events,function(e) { e$reason <- NULL; e })
  sources <- lapply(original,function(paper) {
    edit <- latest[[as.character(paper$index)]]
    list(index=paper$index,file=paper$name,source_version=paper$hash,
         source_current=original_unchanged(dir,paper),screen=paper$decision,
         explanation=paper$reason,pages=paper$count,revision=if (is.null(edit)) 0L else edit$revision,
         fields=if (is.null(edit)) original_fields(dir,paper) else edit$fields)
  })
  for (g in state$groups) for (idx in g$members) sources[[idx]]$group <- g
  evidence <- list()
  for (claim in claims) for (kind in c("claim","finding")) {
    item <- as_target(claim,kind)
    row <- saved[[item$id]]
    state <- if (is.null(row)) "unreviewed" else row$status
    current <- sources[[item$index]]$source_current
    record <- list(project=plan$id,item_id=item$id,kind=kind,source=item$index,
                   source_version=item$hash,source_current=current,page=item$page,
                   quote=item$quote,result_page=row$context$result_page,
                   revision=if (is.null(row)) 0L else row$revision,saved_status=state,
                   status=if (current) state else "needs_investigation",draft_pending=item$id %in% pending)
    if (length(events)) {
      record$links <- library_ids(links,item$id)
      record$recheck <- library_recheck(links,item$id,row)
      if (record$recheck) record$status <- "needs_investigation"
    }
    if (!is.null(item$coding)) {
      record$record_id <- item$record
      record$statement <- item$statement
      record$paper_id <- item$coding$paper
      record$exercise <- item$coding$exercise
      record$reading_order <- item$matched$layout
    }
    if (isTRUE(include_notes)) record$notes <- row$notes
    evidence[[length(evidence)+1L]] <- record
  }
  unresolved <- Filter(function(x) x$status!="verified" || x$draft_pending,evidence)
  for (p in sources) if (p$screen!="include")
    unresolved[[length(unresolved)+1L]] <- list(kind="source",source=p$index,
      item_id=paste0("source-",p$index),status="needs_investigation",reason=p$explanation)
  tables <- list(evidence=evidence,history=history,unresolved=unresolved,
                 references=sources,reference_history=references,attempts=attempt_history(dir))
  if (length(events)) {
    tables$links <- links
    tables$library_history <- events
  }
  home <- private_dir(file.path(dirname(dir),"Exports"))
  temp <- private_dir(tempfile(".pending-",home))
  on.exit(unlink(temp,recursive=TRUE,expand=FALSE),add=TRUE)
  counts <- as.list(vapply(tables,length,integer(1)))
  files <- paste0(names(tables),".jsonl")
  for (i in seq_along(files))
    replace_text(file.path(temp,files[i]),vapply(tables[[i]],as_json,"",USE.NAMES=FALSE))
  meta <- list(schema_version=if (length(events)) 2L else 1L,id=short_id(),project=plan$id,created=stamp(),question=plan$question,
               engine=plan$engine,notes_included=isTRUE(include_notes),revisions=revisions,
               counts=counts,hashes=part_hashes(temp,files))
  write_json(file.path(temp,"manifest.json"),meta)
  dest <- job_path(home,meta$id)
  if (!file.rename(temp,dest)) stop("Could not finish the export.")
  list(folder=dest,manifest=meta)
})

verify_bundle <- function(bundle) {
  root <- bundle$folder
  manifest <- read_json(file.path(root,"manifest.json"))
  files <- names(manifest$hashes)
  paths <- file.path(root,c("manifest.json",files))
  if (!identical(as_json(manifest),as_json(bundle$manifest)) ||
      !all(file.exists(paths)) || any(nzchar(Sys.readlink(paths))) ||
      !identical(part_hashes(root,files),manifest$hashes))
    stop("This export has changed. Create it again.")
  c("manifest.json",files)
}
