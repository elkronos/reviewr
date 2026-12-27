# Some SQLite shells finish the current line even when -bail is set.
# A failed BEGIN must stop the shell before it can acknowledge ownership.
acquire_project_lock <- function(lock, server) {
  lock$write_input(paste0(".timeout ", if (server) 200 else 3000, "\nBEGIN IMMEDIATE;\n.print ready\n"))
  io <- lock$poll_io(4000)
  identical(io[["output"]], "ready") && identical(io[["error"]], "silent") &&
    identical(lock$read_output_lines(), "ready") && isTRUE(lock$is_alive())
}

# The SQLite shell owns this lock. If the server exits, its input
# pipe closes and SQLite releases the transaction. No PID or stale lock cleanup.
project_lock <- function(dir, expr, server=FALSE) {
  name <- if (server) ".server.sqlite3" else ".launch.sqlite3"
  lock <- processx::process$new(Sys.which("sqlite3"),
    c("-batch", "-bail", "-init", "/dev/null", file.path(dir,name)),
    stdin = "|", stdout = "|", stderr = "|", env = local_env())
  on.exit(if (lock$is_alive()) lock$kill())
  if (!tryCatch(acquire_project_lock(lock, server), error=function(e) FALSE)) {
    if (server) stop("Cannot reserve this projects folder. Close its other reviewr server or check write access.")
    stop("Another window is updating this project. Try again in a moment.")
  }
  force(expr)
}

check_plan <- function(dir, plan = read_json(file.path(dir, "plan.json"))) {
  if (!valid_plan_summary(plan,basename(dir)) ||
      !(identical(plan[["schema"]],1L) || identical(plan[["schema"]],2L)) ||
      !length(plan$papers) || length(plan$papers) > source_limits()$files)
    stop("This project identity or format is unsupported.")
  for (i in seq_along(plan$papers)) {
    doc <- plan$papers[[i]]
    if (!isTRUE(doc$index == i) || !isTRUE(doc$file %in% paste0(i, c(".pdf", ".txt"))) ||
        !isTRUE(grepl("^[a-f0-9]{64}$", doc$hash)))
      stop("The source list is inconsistent.")
  }
  check_settings(plan)
  flow_link(plan)
  plan
}

# The session may have been open since the last full checkpoint check.
# Recheck only the draft and the active paper, leaving other pages on disk.
checked_output <- function(dir, step, file) {
  path <- file.path(dir,file)
  receipt <- file.path(dir,paste0("receipt-",step,".json"))
  if (!file.exists(path) || !file.exists(receipt) ||
      !identical(file_hash(path),read_json(receipt)[[file]]))
    stop("A completed step changed. Restore a verified backup before reviewing.")
  read_json(path)
}

checked_draft <- function(dir) {
  draft <- checked_output(dir,5L,"stage-5.json")
  papers <- check_plan(dir)$papers
  for (row in draft$claims) check_coded_source(row,papers[[row$index]])
  draft
}

checked_source <- function(dir,index) {
  p <- source_paper(dir,index)
  path <- file.path(dir,p$file)
  files <- file.path(dir,c(p$file,paste0("pages-",index,".json"),"receipt-2.json",
                            "stage-5.json","receipt-5.json","plan.json","recipe.json"))
  if (any(!file.exists(files)) || any(nzchar(Sys.readlink(files))) ||
      any(file.access(files,4L)!=0L) || any(dir.exists(files)))
    stop("A selected file changed or is unavailable. Reopen the source.")
  if (!file.exists(path) || !identical(Sys.readlink(path),"") || file.access(path,4L)!=0L ||
      !identical(dirname(normalizePath(path)),normalizePath(dir)) || !original_unchanged(dir,p))
    stop("A selected source changed or is unavailable. Reopen the source.")
  p
}

checked_pages <- function(dir,claim) {
  pages <- checked_output(dir,2L,paste0("pages-",claim$index,".json"))
  if (length(pages)!=claim$count || !isTRUE(claim$page %in% seq_along(pages)) ||
      !grepl(claim$quote,pages[[claim$page]],fixed=TRUE))
    stop("The cited evidence has changed. Reopen the project.")
  pages
}

workflow_recipe <- function(plan) {
  recipe <- list(version=1L,engine=plan$engine,manual=isTRUE(plan$manual),
                 question=plan$question,papers=plan$papers)
  if (!is.null(plan[["settings"]])) {
    recipe$settings <- plan$settings
    recipe$settings_history <- plan$settings_history
  }
  if (!is.null(plan[["lineage"]])) recipe$lineage <- plan$lineage
  recipe
}

# A linked plan is frozen at publication. Only original plans from the
# previous storage format can need an upgrade of their existing outputs.
verify_steps <- function(dir, plan, legacy = FALSE) {
  identity <- file.path(dir,"recipe.json")
  linked <- !is.null(flow_link(plan))
  if (linked && !file.exists(identity)) stop("The linked run definition is missing.")
  legacy <- legacy && !linked
  recipe <- workflow_recipe(plan)
  if (file.exists(identity)) {
    if (!identical(read_json(identity),recipe))
      stop("The question, workflow or input list has changed. Create a new project.")
  } else if (legacy && (file.exists(file.path(dir,"stage-2.json")) || plan$schema==2L)) {
    write_json(identity,recipe)
  } else if (file.exists(file.path(dir,"stage-2.json"))) stop("The run identity is missing.")
  gap <- FALSE
  last <- 1L
  for (step in 2:5) {
    path <- file.path(dir, paste0("stage-", step, ".json"))
    if (!file.exists(path)) {
      gap <- TRUE
      next
    }
    if (gap) stop("A completed step is missing. Restore a verified backup.")
    result <- read_json(path)
    rows <- if (step == 5L) result$claims else result
    if (step <= 3L && length(rows) != length(plan$papers)) stop("Incomplete source list.")
    for (row in rows) {
      if (!isTRUE(row$index %in% seq_along(plan$papers))) stop("Invalid checkpoint index.")
      paper <- plan$papers[[row$index]]
      if (!identical(row$file, paper$file) || !identical(row$hash, paper$hash))
        stop("This checkpoint belongs to another source version.")
      check_coded_source(row,paper)
    }
    extra <- if (step == 2L) paste0("pages-",seq_along(plan$papers),".json") else
      if (step == 3L) unlist(lapply(rows, function(r) {
        if (identical(r$decision, "include")) paste0("excerpt-",r$index,".txt")
      }), use.names = FALSE)
    files <- c(basename(path), extra)
    receipt <- file.path(dir,paste0("receipt-",step,".json"))
    if (!all(file.exists(file.path(dir, files)))) stop("A step is missing its output files.")
    hashes <- as.list(vapply(file.path(dir, files), file_hash, "", USE.NAMES = FALSE))
    names(hashes) <- files
    if (legacy && !file.exists(receipt)) write_json(receipt, hashes)
    if (linked && !file.exists(receipt)) stop("A linked checkpoint is missing.")
    if (!file.exists(receipt) || !identical(read_json(receipt), hashes))
      stop("A completed step changed. Restore a verified backup before resuming.")
    last <- step
  }
  if (file.exists(file.path(dir,"status.json")))
    flow_check_receipts(dir,job_status(dir),last)
  last
}

record_job <- function(dir, state) {
  write_json(file.path(dir, state$attempt, "attempt.json"), state)
  write_json(file.path(dir, "status.json"), state)
}

reconcile_job <- function(dir) {
  state <- job_status(dir)
  if (state$state %in% c("interrupted", "dispatching")) {
    receipt <- file.path(dir, state$attempt, "attempt.json")
    saved <- if (file.exists(receipt)) read_json(receipt)
    if (identical(saved$attempt, state$attempt) &&
        isTRUE(saved$state %in% c("complete","paused","stopped","failed"))) {
      state <- saved
    } else {
      state$state <- "interrupted"
      state$message <- "The worker closed. Resume from the last completed step."
      if (is.null(state$finished)) state$finished <- stamp()
    }
    record_job(dir, state)
  }
  state
}

attempt_history <- function(dir) {
  ids <- list.files(dir,pattern="^[0-9a-f]{20}$")
  current <- job_status(dir)
  rows <- lapply(ids, function(id) {
    path <- file.path(dir,id,"attempt.json")
    record <- if (identical(current$attempt,id)) current else if (file.exists(path))
      tryCatch(read_json(path),error=function(e) NULL)
    if (!is.list(record) || !isTRUE(record[["state"]] %in%
        c("paused","running","stopped","failed","interrupted","complete","dispatching")) ||
        (!is.null(record[["started"]]) && !map_scalar(record[["started"]])))
      record <- list(state="unknown")
    list(id=id, state=record$state, first=record$first, step=record$step,
         started=record$started, finished=record$finished)
  })
  unname(rows[order(vapply(rows,function(r) if (is.null(r$started)) "" else r$started, ""),
                    decreasing=TRUE)])
}

run_block <- function(plan) {
  if (!identical(plan[["engine"]],as.character(utils::packageVersion("harnessr"))))
    return("This plan needs a different harnessr version. Open the original installation or start a new review.")
  NULL
}

start_worker <- function(dir, manual = NULL, expected = NULL, version = NULL) project_lock(dir, {
  plan <- check_plan(dir)
  block <- run_block(plan)
  if (!is.null(block)) stop(block)
  old <- reconcile_job(dir)
  actual <- if (old$state == "planned") "planned" else old$attempt
  if (!is.null(expected) && !identical(actual,expected))
    stop("This request belongs to an earlier attempt. Reopen the current review.")
  if (!old$state %in% c("planned","paused","stopped","failed","interrupted"))
    stop("This review is already running or finished.")
  if (plan$schema != 2L) stop("Reopen this project to upgrade it before starting.")
  if (!is.null(version) && !identical(workflow_version(plan),version))
    stop("Settings changed. Reopen the plan before starting.")
  if (old$state == "planned" && !is.null(manual)) {
    if (!is.null(flow_link(plan)) || file.exists(file.path(dir,"recipe.json"))) stop("Run settings are fixed.")
    if (!is.null(plan[["settings"]]) && !identical(plan$manual,manual))
      stop("Use a settings preview to change this plan.")
    plan$manual <- isTRUE(manual)
    write_json(file.path(dir,"plan.json"),plan)
  }
  last <- verify_steps(dir, plan, legacy=old$state=="planned")
  pipeline <- flow_start(dir,plan,old,last)
  attempt <- short_id()
  watch <- private_dir(file.path(dir,attempt))
  first <- min(5L,last+1L)
  job <- list(state="dispatching",version=workflow_version(plan),pipeline=pipeline,
              receipts=flow_receipts(dir,last),step=first,first=first,started=stamp(),attempt=attempt)
  record_job(dir,job)
  # Rscript escapes spaces in its --file argument. Start beside the worker
  # so its sidecars resolve even in a versioned install with spaces.
  child <- processx::process$new(file.path(R.home("bin"),"Rscript"),
    c("--vanilla","run.R",normalizePath(dir),attempt),wd=assets("worker"),env=local_env(),
    stdout=file.path(watch,"worker.log"), stderr="2>&1", cleanup=FALSE, supervise=FALSE)
  job$pid <- child$get_pid()
  job$born <- as.numeric(ps::ps_create_time(ps::ps_handle(job$pid)))
  job$state <- "running"
  record_job(dir,job)
  child
})
