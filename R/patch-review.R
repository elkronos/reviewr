# Revision tokens change on selection, retry and decision, even when two
# selections produce the same bytes. A late result only belongs to its attempt.
patch_read <- function(dir) {
  s <- read_json(file.path(dir,"review.json"))
  path <- file.path(dir,"pin.json")
  if (!identical(s$id,basename(dir)) || !identical(s$pin,file_hash(path)))
    stop("The saved comparison has changed. Register the task again.")
  p <- read_json(path)
  if (!identical(p$id,s$id) || !identical(p$format,1L) ||
      !identical(p$contract,patch_hash(as_json(p$manifest))) ||
      !identical(s$candidate$hash,patch_hash(s$candidate$patch)))
    stop("The saved comparison is inconsistent.")
  patch_contract(p$manifest)
  list(state=s,pin=p)
}

patch_list <- function(root) {
  home <- patch_dir(root)
  ids <- list.files(home,pattern="^[0-9a-f]{20}$")
  rows <- lapply(ids,function(id) tryCatch({
    x <- patch_read(job_path(home,id))
    list(id=id,title=x$pin$manifest$title,repo=x$pin$repository,created=x$pin$created,
         repair=!is.null(x$pin$parent),status=x$state$status)
  },error=function(e) list(id=id,title="Unreadable task",repo="Check the saved folder",created="",status="incomplete")))
  rows[order(vapply(rows,function(r) r$created,""),decreasing=TRUE)]
}

patch_save <- function(dir,state) write_json(file.path(dir,"review.json"),state)

patch_rebuild <- function(pin,state) {
  x <- patch_index(pin,unlist(state$candidate$selected,use.names=FALSE))
  if (!identical(x,state$candidate)) stop("The selected patch changed. Recheck the candidate.")
  x
}

patch_evidence <- function(dir,pin,state,verify=TRUE) {
  attempt <- state$attempt
  path <- job_path(dir,attempt$id)
  request <- file.path(path,"request.json")
  output <- file.path(path,"result.json")
  if (file.exists(file.path(path,"cancel")) || !file.exists(request) || !file.exists(output) ||
      !identical(file_hash(request),attempt$key) ||
      !identical(read_json(request),patch_request(pin,state)) ||
      (verify && !identical(attempt$result,file_hash(output))))
    stop("The check inputs, runner or results changed. Run the checks again.")
  result <- read_json(output)
  if (!identical(result[["request"]],attempt$key)) stop("This result belongs to another attempt.")
  patch_compare(pin$manifest$cases,result)
}

patch_finish <- function(dir,pin,state,stop_now=FALSE) {
  if (state$status!="checking") return(state)
  attempt <- state$attempt
  path <- job_path(dir,attempt$id)
  result <- file.path(path,"result.json")
  cancel <- file.path(path,"cancel")
  reason <- if (stop_now || file.exists(cancel)) {
    if (stop_now) replace_text(cancel,"stop")
    "Checks stopped. Run again when ready."
  } else if (!file.exists(result) || !isTRUE(as.numeric(file.mtime(result))<=attempt$expires)) {
    if (!file.exists(result) && as.numeric(Sys.time()) < attempt$expires) return(state)
    replace_text(cancel,"expired")
    "The worker did not finish in time. Retry the checks."
  }
  if (is.null(reason)) {
    attempt$result <- file_hash(result)
    verdict <- tryCatch(patch_evidence(dir,pin,state,FALSE),error=function(e)
      list(status="incomplete",message=conditionMessage(e),rows=list()))
  } else verdict <- list(status="incomplete",message=reason,rows=list())
  state$status <- verdict$status
  attempt$ended <- stamp()
  attempt$verdict <- verdict
  state$attempt <- attempt
  state$history <- append(state$history,list(attempt))
  patch_save(dir,state)
  state
}

patch_start <- function(dir,pin,state) {
  patch_rebuild(pin,state)
  state$revision <- short_id()
  key <- short_id()
  path <- private_dir(job_path(dir,key))
  request <- patch_request(pin,state)
  state$attempt <- list(id=key,revision=state$revision,created=stamp(),expires=as.integer(Sys.time())+40L,
      selected=state$candidate$selected,hash=state$candidate$hash,tree=state$candidate$tree,
      key=patch_hash(paste0(as_json(request),"\n")))
  state$status <- "checking"
  patch_save(dir,state)
  tryCatch({
    job <- patch_launch(path,request)
    if (!identical(job$key,state$attempt$key)) stop("The request changed on disk.")
    state
  },error=function(e) patch_finish(dir,pin,state,TRUE))
}

patch_verify <- function(dir,pin,state) {
  if (!identical(state$revision,state$attempt$revision))
    stop("Only the current checked version can be approved.")
  if (!length(state$history) || !identical(state$attempt,state$history[[length(state$history)]]))
    stop("Incomplete check history. Run the checks again.")
  candidate <- patch_rebuild(pin,state)
  verdict <- patch_evidence(dir,pin,state)
  if (!identical(verdict$status,state$status) || !identical(verdict,state$attempt$verdict))
    stop("A matching comparison is required.")
  candidate
}

patch_certify <- function(dir,pin,state) {
  if (!identical(state$status,"passed")) stop("Only the current checked version can be approved.")
  patch_verify(dir,pin,state)
}

# Resolve the caller's version before taking the lock. An R caller can read
# the version from the same project in the argument expression.
patch_lock <- function(dir,revision,expr) {
  force(revision)
  project_lock(dir,expr)
}

patch_change <- function(dir,op,revision,fields=list()) patch_lock(dir,revision,{
  data <- patch_read(dir)
  s <- data$state
  p <- data$pin
  if (!identical(revision,s$revision)) stop("This task changed in another window. Reopen it before continuing.")
  if (s$status %in% c("approved","declined","repair")) stop("This decision is final. Register a new patch.")
  if (op=="stop") {
    if (s$status!="checking") stop("No checks are running.")
    s <- patch_finish(dir,p,s,TRUE)
  } else {
    if (s$status=="checking") stop("Wait for the checks or stop them.")
    if (op=="check") {
      s <- patch_start(dir,p,s)
    } else if (op=="select") {
      s$candidate <- patch_index(p,unlist(fields[["selected"]],use.names=FALSE))
      s$revision <- short_id()
      s$status <- "ready"
      s$attempt <- NULL
      patch_save(dir,s)
    } else if (op %in% c("approve","decline","repair")) {
      message <- if (op=="repair") patch_label(fields[["reason"]]) else ""
      if (op=="approve") {
        if (!identical(fields[["confirmed"]],TRUE) || !identical(fields[["hash"]],s$candidate$hash) ||
            !identical(fields[["attempt"]],s$attempt$id)) stop("Review and explicitly approve this exact patch.")
        patch_certify(dir,p,s)
      }
      s$status <- switch(op,approve="approved",decline="declined",repair="repair")
      s$decision <- list(actor="human",action=s$status,created=stamp(),reason=message,
                         attempt=s$attempt$id,revision=s$revision,tree=s$candidate$tree,hash=s$candidate$hash)
      if (op=="repair") s$decision$child <- short_id()
      s$revision <- short_id()
      patch_save(dir,s)
    } else stop("Unknown review action.")
  }
  invisible(s)
})

# Approval records a decision only. A download separately rebuilds the tree,
# verifies the old receipt and emits precisely the tested UTF-8 bytes.
patch_approved <- function(dir,revision,x) {
  s <- x$state
  decision <- s$decision
  if (!identical(s$revision,revision) || !identical(s$status,"approved") ||
      !identical(decision$action,"approved") || !identical(decision$actor,"human") ||
      !identical(decision$attempt,s$attempt$id) || !identical(decision$hash,s$candidate$hash) ||
      !identical(decision$tree,s$candidate$tree)) stop("Approve the current patch before downloading.")
  s$revision <- decision$revision
  s$status <- "passed"
  patch_certify(dir,x$pin,s)
}

patch_download <- function(dir,revision,file) patch_lock(dir,revision,{
  candidate <- patch_approved(dir,revision,patch_read(dir))
  write_bytes(file,charToRaw(enc2utf8(candidate$patch)))
  if (!identical(file_hash(file),candidate$hash)) stop("The download differs from the checked patch.")
  invisible(TRUE)
})

patch_view <- function(dir) project_lock(dir,{
  x <- patch_read(dir)
  s <- patch_finish(dir,x$pin,x$state)
  p <- x$pin
  if (s$status=="approved") {
    ok <- tryCatch({patch_approved(dir,s$revision,x);TRUE},error=function(e) FALSE)
    if (!ok) {
      s$status <- "incomplete"
      s$attempt$verdict <- list(status="incomplete",
        message="Evidence for this approval changed. Download blocked. Restore the original records or register a new task.",
        rows=list())
    }
  } else if (s$status %in% c("passed","blocked")) {
    valid <- tryCatch({patch_verify(dir,p,s);TRUE},error=function(e) FALSE)
    if (!valid) {
      s$status <- "incomplete"
      s$attempt$verdict <- list(status="incomplete",message="The check evidence changed. Run the checks again.",rows=list())
      patch_save(dir,s)
    }
  }
  # Keep the journal intact. Withhold unconfirmed historical results from
  # the display, including a removed receipt for a previously failed run.
  history <- s$history
  for (i in seq_along(history)) {
    entry <- s$history[[i]]
    if (length(entry$verdict$rows) &&
        is.null(tryCatch(map_patch_check(dir,p,s,i),error=function(e) NULL))) {
      entry$verdict <- list(status="incomplete",message="Missing or changed check evidence.",rows=list())
      if (identical(s$attempt$id,entry$id)) s$attempt$verdict <- entry$verdict
      history[[i]] <- entry
    }
  }
  list(id=s$id,revision=s$revision,status=s$status,created=p$created,repository=p$repository,example=p$example,
       base=p$base,head=p$head,dirty=p$dirty,baseTree=p$tree,hunks=p$hunks,contract=p$contract,
       title=p$manifest$title,cases=p$manifest$cases,engine=patch_engine(),
       candidate=s$candidate[c("selected","tree","patch","hash")],
       attempt=s$attempt,history=history,decision=s$decision,parent=p$parent,run=p$run,
       repair=patch_repair_options(dir,p,s))
})
