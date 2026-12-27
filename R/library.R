# One immutable event per confirmed batch. Undo advances the history, with
# compensating citation revisions. Aliases never move files or merge verdicts.
library_events <- function(dir,db=file.path(dir,"reviews.sqlite3")) {
  rows <- review_rows(sqlite(dir,"BEGIN;
    SELECT json_object('revision',revision,'checksum',checksum) FROM library_head WHERE id=1;
    SELECT body FROM library_history ORDER BY revision; COMMIT;",TRUE,db))
  if (!length(rows) || !identical(rows[[1L]]$revision,length(rows)-1L) ||
      !identical(rows[[1L]]$checksum,library_checksum(rows[-1L])))
    stop("Incomplete source library history. Restore a verified backup.")
  rows[-1L]
}

# A restored copy has a different project ID. The separate ownership check
# verifies that field. All other event data must survive the copy unchanged.
library_checksum <- function(events) {
  if (!length(events)) return("")
  payload <- lapply(events,function(e) { e$project <- NULL; e })
  digest::digest(as_json(payload),algo="sha256",serialize=FALSE)
}

library_state <- function(events) {
  stack <- list()
  for (event in events) {
    if (event$action=="undo") {
      if (!length(stack) || !identical(stack[[length(stack)]]$id,event$undo))
        stop("Incomplete source library history.")
      stack[[length(stack)]] <- NULL
    } else stack[[length(stack)+1L]] <- event
  }
  groups <- links <- list()
  for (e in stack) {
    if (e$action=="group") groups[[e$id]] <- e$group
    if (e$action=="split") groups[[e$remove]] <- NULL
    if (e$action=="link") links[[e$id]] <- e$link
    if (e$action=="unlink") links[[e$remove]] <- NULL
  }
  list(groups=unname(groups),links=unname(links),last=if (length(stack)) stack[[length(stack)]])
}

verify_library <- function(dir,plan,db,references=TRUE) {
  events <- library_events(dir,db)
  for (i in seq_along(events)) {
    e <- events[[i]]
    if (!references && length(e$changes))
      stop("Missing reference corrections. Restore a verified backup.")
    if (!identical(e$revision,i) || !valid_id(e$id) ||
        !isTRUE(e$action %in% c("group","split","edit","link","unlink","undo")) ||
        !length(e$sources)) stop("Invalid source library revision.")
    for (p in e$sources) if (!isTRUE(p$index %in% seq_along(plan$papers)) ||
        !identical(p$hash,plan$papers[[p$index]]$hash)) stop("Library source version mismatch.")
    if (e$action=="link") {
      link <- e$link
      target <- match(link$target,paste0(sub("-.*","",link$target),"-",seq_along(plan$papers)))
      if (is.na(target) || !grepl("^(claim|finding)-",link$target) ||
          !identical(link$target_version,plan$papers[[target]]$hash) ||
          !identical(link$id,e$id) || !isTRUE(link$source %in% seq_along(plan$papers)) ||
          !identical(link$source_version,plan$papers[[link$source]]$hash) ||
          !length(link$spans)) stop("Invalid evidence link in this project.")
    }
  }
  invisible(library_state(events))
}

library_clock <- function() paste0("SELECT printf('%d/%d/%d/%d',",
  "(SELECT count(*) FROM library_history),(SELECT count(*) FROM reference_history),",
  "(SELECT count(*) FROM history),(SELECT revision FROM writing_head WHERE id=1))")

library_version <- function(dir) trimws(sqlite(dir,paste0(library_clock(),";"),TRUE))

library_sources <- function(dir,plan,groups) {
  check_references(dir,plan)
  latest <- latest_references(dir)
  rows <- lapply(plan$papers,function(p) {
    r <- latest[[as.character(p$index)]]
    fields <- if (is.null(r)) original_fields(dir,p) else r$fields
    group <- Filter(function(g) p$index %in% unlist(g$members),groups)
    list(index=p$index,file=p$name,hash=p$hash,available=original_unchanged(dir,p),
         revision=if (is.null(r)) 0L else r$revision,fields=fields,
         original=if (is.null(r)) fields else r$original,
         group=if (length(group)) group[[1L]])
  })
  keys <- function(k) vapply(rows,function(r)
    tolower(trimws(gsub("[[:space:]]+"," ",r$fields[[k]]))),"")
  doi <- keys("doi")
  title <- keys("title")
  lapply(rows,function(r) {
    i <- r$index
    same <- which(((nzchar(doi) & doi==doi[i]) | (nzchar(title) & title==title[i])) &
                    seq_along(rows)!=i)
    r$possible <- as.list(setdiff(same,unlist(r$group$members)))
    r$missing <- as.list(names(Filter(function(v) !nzchar(v),r$fields[c("title","authors","year")])))
    r
  })
}

library_view <- function(dir) {
  if (job_status(dir)$state!="complete") stop("Finish the review before opening its library.")
  version <- library_version(dir)
  plan <- check_plan(dir)
  events <- library_events(dir)
  state <- library_state(events)
  sources <- library_sources(dir,plan,state$groups)
  links <- library_checked_links(dir,state$links,plan)
  saved <- decision_rows(dir)
  names(saved) <- vapply(saved,function(x) x$item_id,"")
  targets <- list()
  for (c in checked_draft(dir)$claims) for (kind in c("claim","finding")) {
    item <- as_target(c,kind)
    r <- saved[[item$id]]
    targets[[length(targets)+1L]] <- list(id=item$id,index=item$index,page=item$page,
      text=if (is.null(item$statement)) item$quote else item$statement,
      recheck=library_recheck(links,item$id,r) || !sources[[item$index]]$available,
      saved=if (is.null(r)) "unreviewed" else r$status)
  }
  if (!identical(version,library_version(dir))) stop("Another window changed the review. Reopen the library.")
  list(project=plan$id,version=version,sources=sources,targets=targets,links=links,
       undo=state$last$id,history=rev(lapply(events,function(e)
         e[c("action","id","revision","reason","updated_at","sources","changes","undo")])))
}

library_impact <- function(dir,indices,links,target=NULL) {
  ids <- target
  if (is.null(ids)) {
    for (c in checked_draft(dir)$claims) if (c$index %in% indices)
      ids <- c(ids,c$id,paste0("finding-",c$index))
    for (link in links) if (link$source %in% indices) ids <- c(ids,link$target)
  }
  writing <- writing_read(dir)
  blocks <- which(vapply(writing$doc$blocks,function(b)
    any(vapply(b$links,function(l) l$target %in% ids,logical(1))),logical(1)))
  list(targets=as.list(unique(ids)),paragraphs=as.list(blocks),writing_revision=writing$revision)
}

library_preview <- function(dir,x,id=short_id()) {
  if (!identical(x[["version"]],library_version(dir)) || job_status(dir)$state!="complete")
    stop("The review changed. Reopen the library and preview again.")
  op <- x[["action"]]
  if (!is.character(op) || !isTRUE(op %in% c("group","edit","split","link","unlink","undo")))
    stop("Choose a library action.")
  plan <- check_plan(dir)
  state <- library_state(library_events(dir))
  e <- list(id=id,project=plan$id,action=op,version=x$version,
            revision=as.integer(strsplit(x$version,"/",fixed=TRUE)[[1L]][1L])+1L,
            actor="human",reason=library_string(x[["reason"]],1000L,TRUE))
  target <- NULL
  refs <- list()
  pick <- function(items,key) {
    result <- Filter(function(z) identical(z$id,key),items)
    if (length(result)!=1L) stop("This selection changed. Reopen the library.")
    result[[1L]]
  }
  if (op=="link") {
    e$link <- library_link(dir,x,id)
    if (any(vapply(state$links,function(z) identical(z[-1L],e$link[-1L]),logical(1))))
      stop("This passage is already linked.")
    indices <- e$link$source
    target <- e$link$target
  } else if (op=="unlink") {
    link <- pick(state$links,x[["remove"]])
    target <- link$target
    indices <- link$source
    e$remove <- link$id
  } else if (op=="split") {
    group <- pick(state$groups,x[["remove"]])
    indices <- unlist(group$members)
    e$remove <- group$id
  } else if (op=="undo") {
    last <- state$last
    if (is.null(last) || !identical(last$id,x[["undo"]])) stop("Preview the latest change first.")
    if (last$action=="unlink") {
      removed <- pick(library_events(dir),last$remove)$link
      if (!isTRUE(library_checked_links(dir,list(removed),plan)[[1L]]$current))
        stop("Restore the original evidence before reinstating this link.")
    }
    e$undo <- last$id
    indices <- vapply(last$sources,function(s) s$index,integer(1))
    if (last$action %in% c("link","unlink")) target <- last$impact$targets[[1L]]
    for (change in last$changes) {
      view <- reference_view(dir,change$index)
      intervening <- any(vapply(view$history,function(r)
        r$revision>change$revision && is.null(r$batch),logical(1)))
      if (intervening || !identical(view$fields,change$after))
        stop("A later correction conflicts with undo.")
      refs[[length(refs)+1L]] <- preview_reference(dir,view$index,view$revision,change$before,e$reason)
    }
  } else {
    indices <- unlist(x[["indices"]],use.names=FALSE)
    if (!length(indices) || !is.numeric(indices) || anyDuplicated(indices) ||
        !all(indices %in% seq_along(plan$papers))) stop("Select sources from this project.")
    indices <- as.integer(indices)
    if (op=="group") {
      if (length(indices)<2L || !isTRUE(x[["kind"]] %in% c("duplicates","editions")) ||
          !isTRUE(x[["primary"]] %in% indices)) stop("Select at least two sources and a preferred file.")
      if (any(vapply(state$groups,function(g) any(indices %in% unlist(g$members)),logical(1))))
        stop("Separate the existing group before regrouping its sources.")
      e$group <- list(id=id,kind=x$kind,primary=as.integer(x$primary),members=as.list(indices))
    }
    fields <- x[["fields"]]
    if (length(fields) && (!is.list(fields) || is.null(names(fields)) ||
        !all(names(fields) %in% c("title","authors","year","edition","doi"))))
      stop("Choose specific reference fields to change.")
    for (i in indices) {
      v <- reference_view(dir,i)
      if (!v$available) stop("Restore changed sources first.")
      next_fields <- v$fields
      if (length(fields)) next_fields[names(fields)] <- fields
      if (!identical(next_fields,v$fields))
        refs[[length(refs)+1L]] <- preview_reference(dir,i,v$revision,next_fields,e$reason)
    }
    if (!length(refs) && op=="edit") stop("Change at least one field before previewing.")
  }
  e$sources <- lapply(indices,function(i) {
    p <- plan$papers[[i]]
    list(index=i,file=p$name,hash=p$hash,available=original_unchanged(dir,p))
  })
  e$changes <- lapply(refs,function(r) list(index=r$index,revision=r$revision,
                    before=r$before,after=r$fields,fields=r$changes))
  e$impact <- library_impact(dir,indices,state$links,target)
  list(event=e,refs=refs,request=x)
}

library_commit <- function(dir,preview) project_lock(dir,{
  e <- preview$event
  if (!identical(e$project,basename(dir)) ||
      !identical(library_preview(dir,preview$request,e$id),preview))
    stop("This preview changed. Reopen the library.")
  e$updated_at <- stamp()
  statements <- vapply(preview$refs,function(r) {
    r$actor <- "human"
    r$updated_at <- e$updated_at
    r$batch <- e$id
    paste0("INSERT INTO reference_history VALUES(",r$index,",",r$revision,",",sql_text(as_json(r)),");")
  },"")
  # Compare all four revision counters inside the same write transaction.
  checksum <- library_checksum(c(library_events(dir),list(e)))
  sqlite(dir,paste0("BEGIN IMMEDIATE; CREATE TEMP TABLE guard(ok INTEGER CHECK(ok=1));",
    "INSERT INTO guard SELECT (",library_clock(),")=",sql_text(e$version),";",
    paste0(statements,collapse=""),
    "INSERT INTO library_history VALUES(",e$revision,",",sql_text(as_json(e)),");",
    "UPDATE library_head SET revision=",e$revision,",checksum=",sql_text(checksum)," WHERE id=1; COMMIT;"))
  tryCatch(publish_reviews(dir),error=function(err) FALSE)
})
