# Keep typed inputs separate from execution order. A recorded attempt can
# explain a stage even when it failed before publishing any output.
map_inputs <- function(graph=flow_graph()) {
  if (!identical(graph,flow_graph())) stop("Incompatible workflow connections. Reopen the saved recipe.")
  labels <- c(plan="Plan",gather="Gather",screen="Screen",extract="Extract",draft="Draft")
  types <- c(files="Source files",question="Question",pages="Pages",matches="Matches",evidence="Evidence")
  out <- list(plan=list())
  for (stage in names(graph)) {
    out[[stage]] <- unname(lapply(graph[[stage]]$inputs,function(port) {
      parts <- strsplit(port,".",fixed=TRUE)[[1L]]
      from <- parts[1]
      if (!from %in% names(out) || (from!="plan" && graph[[from]]$output!=parts[2]))
        stop("Incompatible workflow connections.")
      list(from=from,label=unname(labels[from]),type=unname(types[parts[2]]))
    }))
  }
  out
}

map_settings <- function(plan,k) {
  v <- workflow_values(plan)
  if (k==1L) return(list(list(name="Pause after each step",value=if (v$pause) "On" else "Off")))
  if (k==5L) return(list(list(name="Delivery",value="Wait for human review")))
  key <- names(pause_stages())[k-1L]
  pause <- if (workflow_effective(v)[[key]]) "Pause" else "Continue"
  origin <- if (v[[key]]=="inherit") "workflow default" else "step override"
  rows <- list(list(name="After this step",value=paste(pause,origin,sep=" / ")))
  if (k==3L) {
    if (has_uncoded(plan)) rows <- c(rows,list(list(name="Minimum matching words",value=paste(v$minimum,"for uncoded papers"))))
    if (any(vapply(plan$papers,function(p) !is.null(p$coding),logical(1))))
      rows <- c(rows,list(list(name="Coded sources",value="Both passages on the cited page")))
  }
  if (k==4L) rows <- c(rows,list(list(name="Evidence",value="Require a literal quote")))
  rows
}

map_result <- function(k,rows) {
  if (is.null(rows)) return(NULL)
  if (k==5L) rows <- rows$claims
  metric <- switch(k,paste(length(rows),if (length(rows)==1L) "source" else "sources"),
    paste(sum(vapply(rows,function(x) x$count,numeric(1))),"pages"),
    paste(sum(vapply(rows,function(x) identical(x$decision,"include"),logical(1))),"of",length(rows),"matched"),
    paste(length(rows),"checked"),paste(length(rows),"claims"))
  papers <- lapply(rows,function(x) {
    info <- if (k==1L) if (is.null(x$coding)) "Uncoded" else "Coded pair" else
      if (k==2L) if (isTRUE(x$readable)) paste(x$count,"pages") else "No readable text" else
        if (k==3L && !identical(x$decision,"include")) "Manual review" else paste("Page",x$page)
    list(index=x$index,name=x$name,info=info)
  })
  n <- sum(vapply(papers,function(x) x$info %in% c("No readable text","Manual review"),logical(1)))
  list(metric=metric,papers=papers,warning=if (n) paste(n,if (n==1L) "source needs manual review." else "sources need manual review."))
}

# Verify only published outputs. In a historical attempt, a later retry's
# files cannot fill a gap. Legacy records have no per-attempt receipt list.
map_checkpoint <- function(dir,k,job,plan,latest) {
  if (k==1L) {
    if (!all(vapply(plan$papers,function(p) original_unchanged(dir,p),logical(1))))
      stop("Source changed.")
    return(plan$papers)
  }
  if (isTRUE(k>job$step) && job$state!="planned") {
    if (!is.null(job[["receipts"]][[paste0("receipt-",k,".json")]]))
      stop("Checkpoint follows the last recorded step.")
    return(NULL)
  }
  name <- paste0("receipt-",k,".json")
  saved <- job[["receipts"]][[name]]
  link <- flow_link(plan)
  if (is.null(saved) && !is.null(link)) saved <- link$receipts[[name]]
  file <- file.path(dir,name)
  if (is.null(saved)) {
    if (!latest || !is.null(job[["pipeline"]]) || job$state=="planned" ||
        !file.exists(file.path(dir,paste0("stage-",k,".json")))) return(NULL)
  } else if (!file.exists(file) || !identical(file_hash(file),saved))
    stop("The checkpoint no longer matches this attempt.")
  stage <- paste0("stage-",k,".json")
  output <- checked_output(dir,k,stage)
  # Validate all files consumed by later steps, including pages and excerpts.
  # Derive the only allowed paths from the plan and checked stage.
  files <- if (k==2L) paste0("pages-",seq_along(plan$papers),".json") else
    if (k==3L) unlist(lapply(output,function(x) {
      if (identical(x$decision,"include") && isTRUE(x$index %in% seq_along(plan$papers)))
        paste0("excerpt-",x$index,".txt")
    }),use.names=FALSE)
  receipt <- read_json(file)
  if (!identical(names(receipt),c(stage,files))) stop("Unexpected checkpoint files.")
  for (item in files) {
    path <- file.path(dir,item)
    if (!file.exists(path) || !identical(file_hash(path),receipt[[item]])) stop("Output files changed.")
  }
  output
}

# A producer link requires the exact receipt, a recorded stage range and
# one unique producer. A timestamp or similar-looking count is insufficient.
map_producer <- function(dir,history,job,k) {
  key <- paste0("receipt-",k,".json")
  hash <- job[["receipts"]][[key]]
  if (is.null(hash)) return(NULL)
  found <- Filter(function(a) {
    if (!isTRUE(a$first<=k) || !isTRUE(a$step>=k) || a$id==job$attempt) return(FALSE)
    tryCatch({
      other <- read_json(file.path(job_path(dir,a$id),"attempt.json"))
      identical(other$attempt,a$id) && identical(other[["version"]],job[["version"]]) &&
        identical(other[["receipts"]][[key]],hash)
    },error=function(e) FALSE)
  },history)
  if (length(found)==1L) found[[1L]]$id
}

map_reading <- function(dir,attempt="current") {
  plan <- check_plan(dir)
  latest <- job_status(dir)
  history <- attempt_history(dir)
  choices <- lapply(seq_along(history),function(i) {
    a <- history[[i]]
    state <- if (isTRUE(a$state %in% c("paused","running","stopped","failed","interrupted","complete","dispatching"))) a$state else "unknown"
    list(id=a$id,label=paste("Attempt",length(history)-i+1L,"/",state))
  })
  current <- identical(attempt,"current") || identical(attempt,latest$attempt)
  if (current) job <- latest else {
    if (!valid_id(attempt) || !attempt %in% vapply(history,function(x) x$id,""))
      stop("Select an attempt in this review.")
    job <- tryCatch(read_json(file.path(job_path(dir,attempt),"attempt.json")),error=function(e) NULL)
    if (!is.list(job) || !isTRUE(job[["state"]] %in% c("complete","paused","stopped","failed","interrupted")))
      stop("This attempt is unavailable. Choose another attempt.")
    if (!identical(job[["attempt"]],attempt)) stop("The attempt identity changed.")
  }
  version <- workflow_version(plan)
  recipe <- file.path(dir,"recipe.json")
  if (file.exists(recipe) && !identical(read_json(recipe),workflow_recipe(plan)))
    stop("The saved workflow definition changed.")
  if (!is.null(job[["version"]]) && !identical(job$version,version) &&
      is.null(plan[["restored_from"]])) stop("The attempt belongs to a different plan version.")
  graph <- job[["pipeline"]][["graph"]]
  inputs <- if (is.null(graph)) map_inputs() else map_inputs(graph)
  log <- map_events(dir,job$attempt,length(plan$papers))
  link <- flow_link(plan)
  settings <- workflow_info(dir,plan)
  active <- if (is.null(job$attempt)) "planned" else job$attempt
  nodes <- lapply(1:5,function(k) {
    name <- flow_names()[k]
    key <- names(inputs)[k]
    events <- log$steps[[k]]
    output <- tryCatch(map_result(k,map_checkpoint(dir,k,job,plan,current)),error=identity)
    invalid <- inherits(output,"error")
    if (invalid) output <- NULL
    reused <- k>1L && !is.null(link) && k<link$first
    prior <- k>1L && isTRUE(k<job$first)
    here <- isTRUE(job$step==k)
    state <- if (invalid) "Check records" else if (k==1L) "Saved" else
      if (here && job$state %in% c("stopped","failed","paused","interrupted")) job$state else
      if (!is.null(output)) {
        if (reused) "Reused" else if (prior) "Earlier attempt" else "Complete"
      } else if (here && job$state=="running") "Running" else
        if (length(events) || (k>1L && job$state=="complete")) "Unconfirmed" else "Waiting"
    description <- c("Keep a local copy of the question and each selected paper.",
      "Read text by page and locate supplied coded passages.",
      "Match the supplied pair or select one sentence using the question terms.",
      "Check each extracted passage against the original page text.",
      "Assemble the checked evidence for separate human judgments.")[k]
    fun <- c("new_plan()","pages_of() / coded_page()",
      if (has_uncoded(plan)) "choose() / gr_screen()" else "run_stage() / coded page match",
      "gr_extract()","run_stage() / assemble claims")[k]
    if (k==1L && !is.null(link)) fun <- "flow_save()"
    warnings <- c(if (invalid) "Output changed or missing. Restore a verified backup.",
      if (state %in% c("failed","interrupted")) "Work ended before normal completion. Check the last recorded event.",
      if (state=="Unconfirmed") "No matching checkpoint for this attempt.",
      if (prior && !reused) "Inspect the earlier attempt for this step's measurements.",
      if (reused) paste("Copied from run",substr(link$parent,1,7),"with matching checkpoints."),
      if (log$partial && k>1L) "Progress history is incomplete.",
      output$warning)
    list(id=key,name=name,step=k,state=state,summary=description,fun=fun,
         producer=if (prior && !reused && !is.null(output)) map_producer(dir,history,job,k),
         inputs=inputs[[k]],output=c("Plan","Pages","Matches","Evidence","Draft")[k],
         metric=output$metric,papers=output$papers,settings=map_settings(plan,k),
         metrics=map_metrics(events,name),events=events,warnings=as.list(warnings),
         fingerprint=job[["pipeline"]][["keys"]][[key]],ready=!is.null(output))
  })
  # Keep later records inspectable, with a warning about the broken link.
  broken <- character()
  for (k in seq_along(nodes)) {
    node <- nodes[[k]]
    deps <- vapply(node$inputs,function(x) x$from,"")
    if (any(deps %in% broken)) {
      nodes[[k]]$warnings <- c(node$warnings,list("An earlier input is unavailable. Verify the original before relying on this result."))
      broken <- c(broken,node$id)
    }
    if (node$state=="Check records") broken <- c(broken,node$id)
  }
  editable <- !length(broken) && current && (settings$editable || latest$state=="complete")
  list(type="reading",id=plan$id,title=plan$question,attempt=active,choices=choices,
       latest=current,version=version,state=job$state,engine=plan$engine,nodes=nodes,
       step=job$step,editable=editable,values=settings$values,uncoded=settings$uncoded)
}
