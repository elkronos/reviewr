# Only the named controls below may change. The worker consumes the last
# approved values. Keep the earlier receipt shape for projects without edits.
pause_stages <- function() c(gather="Gather",screen="Screen",extract="Extract")

workflow_defaults <- function(pause=FALSE) {
  list(pause=pause,gather="inherit",screen="inherit",extract="inherit",minimum=1L)
}

workflow_values <- function(plan) {
  if (is.null(plan[["settings"]])) workflow_defaults(isTRUE(plan$manual)) else plan[["settings"]]
}

workflow_effective <- function(values) {
  vapply(names(pause_stages()),function(key) switch(values[[key]],
    inherit=values$pause,pause=TRUE,continue=FALSE),logical(1))
}

workflow_patch <- function(values,patch,uncoded) {
  keys <- names(patch)
  if (!is.list(patch) || !length(keys) || anyDuplicated(keys) ||
      !all(keys %in% names(workflow_defaults()))) stop("This control is locked or unknown.")
  for (key in keys) {
    value <- patch[[key]]
    if (key=="pause") {
      if (!is.logical(value) || length(value)!=1L || is.na(value)) stop("Choose on or off.")
    } else if (key=="minimum") {
      if (!is.numeric(value) || length(value)!=1L || !is.finite(value) ||
          value<1L || value!=floor(value) || value>.Machine$integer.max)
        stop("Minimum matching words must be a whole number of at least 1.")
      value <- as.integer(value)
      if (!uncoded && !identical(value,values$minimum)) stop("Coded papers use exact page matches.")
    } else if (!is.character(value) || length(value)!=1L ||
               !value %in% c("inherit","pause","continue")) stop("Choose inherit, pause or continue.")
    values[[key]] <- value
  }
  values
}

has_uncoded <- function(plan) any(vapply(plan$papers,function(p) is.null(p[["coding"]]),logical(1)))

# Compute the token from exactly the object that supplies the visible values.
# A second disk read might already see a different window's revision.
workflow_version <- function(plan) {
  digest::digest(enc2utf8(as_json(plan)),algo="sha256",serialize=FALSE)
}

settings_diff <- function(current,proposed) {
  changed <- names(current)[!vapply(names(current),function(k)
    identical(current[[k]],proposed[[k]]),logical(1))]
  if (!length(changed)) stop("Change at least one setting to preview it.")
  labels <- c(pause="Pause after each step",gather="Gather",screen="Screen",extract="Extract",
              minimum="Minimum matching words")
  display <- function(x) if (is.logical(x)) if (x) "On" else "Off" else as.character(x)
  lapply(changed,function(k) list(key=k,label=labels[[k]],before=display(current[[k]]),
                                         after=display(proposed[[k]])))
}

check_settings <- function(plan) {
  log <- plan[["settings_history"]]
  if (is.null(log) && is.null(plan[["settings"]])) return(invisible(TRUE))
  if (!is.list(log) || !length(log)) stop("Missing settings history.")
  values <- workflow_defaults()
  for (i in seq_along(log)) {
    r <- log[[i]]
    if (!identical(r[["revision"]],i) || !identical(r[["actor"]],"human") ||
        !isTRUE(r[["method"]] %in% c("form","conversation"))) stop("Invalid settings history.")
    next_values <- workflow_patch(values,r[["changes"]],has_uncoded(plan))
    diff <- settings_diff(values,next_values)
    if (!identical(r[["diff"]],diff) ||
        !identical(r[["changes"]],next_values[vapply(diff,function(row) row$key,"")]))
      stop("Inconsistent settings history.")
    values <- next_values
  }
  if (!identical(values,plan[["settings"]]) || !identical(plan$manual,values$pause))
    stop("The settings differ from the saved revisions.")
  invisible(TRUE)
}

workflow_info <- function(dir,plan=check_plan(dir)) {
  values <- workflow_values(plan)
  list(values=values,effective=as.list(workflow_effective(values)),
       revision=length(plan[["settings_history"]]),history=plan[["settings_history"]],
       uncoded=has_uncoded(plan),
       editable=job_status(dir)$state=="planned" && is.null(flow_link(plan)) &&
         !file.exists(file.path(dir,"recipe.json")),
       version=workflow_version(plan))
}

# Both the form and local conversation call this exact preview. Do not trust
# client descriptions of an effect, prior value, price or authorization.
settings_preview <- function(dir,version,patch) {
  plan <- check_plan(dir)
  info <- workflow_info(dir,plan)
  if (!info$editable) stop("The run settings were fixed when the review started.")
  if (!identical(version,info$version)) stop("The plan changed. Reopen settings before editing.")
  current <- info$values
  proposed <- workflow_patch(current,patch,info$uncoded)
  diff <- settings_diff(current,proposed)
  changed <- vapply(diff,function(row) row$key,"")
  effects <- workflow_effective(proposed)
  stages <- pause_stages()
  affected <- unname(stages[effects!=workflow_effective(current)])
  pauses <- unname(stages[effects])
  impact <- if ("minimum" %in% changed)
    "Screen will use the new minimum for uncoded papers. The sources sent to Extract and Draft may change. Coded matches stay fixed."
  else if (length(affected)) paste0("Pause behavior changes after ",paste(affected,collapse=", "),".")
  else "The override changes. The effective pauses stay the same."
  list(project=plan$id,version=info$version,revision=info$revision+1L,
       changes=proposed[changed],diff=diff,impact=impact,
       pauses=if (length(pauses)) paste(pauses,collapse=", ") else "None",
       cost="Local only. No charges. Saving does not start the review.")
}

settings_commit <- function(dir,preview,method) project_lock(dir,{
  if (!isTRUE(method %in% c("form","conversation")) ||
      !identical(preview,settings_preview(dir,preview$version,preview$changes)))
    stop("Preview the settings for this project again.")
  plan <- check_plan(dir)
  plan$settings <- workflow_patch(workflow_values(plan),preview$changes,has_uncoded(plan))
  plan$manual <- plan$settings$pause
  entry <- list(revision=preview$revision,actor="human",method=method,created=stamp(),
                changes=preview$changes,diff=preview$diff)
  plan$settings_history <- c(plan[["settings_history"]],list(entry))
  check_settings(plan)
  write_json(file.path(dir,"plan.json"),plan)
  workflow_info(dir,plan)
})
