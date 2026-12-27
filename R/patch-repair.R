# A saved request can lead to one independent task. The parent stays
# closed, including its exact selection, checks and private explanation.
patch_omit <- function(dir,p,s) {
  if (!identical(s$attempt$verdict$status,"blocked")) return(NULL)
  checked <- s
  checked$revision <- s$decision$revision
  checked$status <- "blocked"
  patch_verify(dir,p,checked)
  rows <- s$attempt$verdict$rows
  failed <- vapply(rows,function(r) identical(r$outcome,"new failure"),logical(1))
  files <- unique(vapply(p$manifest$cases[failed],function(t) t$file,""))
  chosen <- Filter(function(h) h$id %in% unlist(s$candidate$selected),p$hunks)
  keep <- Filter(function(h) !h$file %in% files,chosen)
  if (!length(keep) || length(keep)==length(chosen)) return(NULL)
  list(files=as.list(files),selected=lapply(keep,function(h) h$id))
}

patch_repair_options <- function(dir,p,s) {
  if (!identical(s$status,"repair") || !valid_id(s$decision$child)) return(NULL)
  child <- job_path(dirname(dir),s$decision$child)
  if (dir.exists(child)) return(list(child=s$decision$child))
  list(omit=tryCatch(patch_omit(dir,p,s),error=function(e) NULL))
}

patch_repair <- function(dir,revision,mode,proposal=NULL) patch_lock(dir,revision,{
  x <- patch_read(dir)
  s <- x$state
  p <- x$pin
  decision <- s$decision
  if (!identical(revision,s$revision) || !identical(s$status,"repair") ||
      !identical(decision$action,"repair") || !identical(decision$actor,"human") ||
      !identical(decision$tree,s$candidate$tree) || !identical(decision$hash,s$candidate$hash) ||
      !identical(decision$attempt,s$attempt$id) || !valid_id(decision$child))
    stop("Reopen the current repair request.")
  home <- dirname(dir)
  child <- job_path(home,decision$child)
  if (file.exists(child)) stop("A repair already exists. Reopen the saved task.")
  patch_rebuild(p,s)
  if (identical(mode,"omit")) {
    plan <- patch_omit(dir,p,s)
    if (is.null(plan)) stop("No independent passing selection to retry. Supply a revised patch.")
    proposal <- patch_index(p,unlist(plan$selected,use.names=FALSE))$patch
  } else if (!identical(mode,"replace")) stop("Choose a repair method.")
  hunks <- patch_split(proposal)
  if (!all(vapply(hunks,function(h) h$file %in% names(p$sources),logical(1))))
    stop("Keep the original files and test contract. Register other changes separately.")
  p$parent <- list(id=s$id,revision=s$revision,hash=s$candidate$hash,tree=s$candidate$tree,
                   attempt=s$attempt$id,mode=mode)
  p$id <- decision$child
  p$created <- stamp()
  p$input <- patch_hash(proposal)
  p$hunks <- hunks
  # The full original manifest still runs against unchanged files.
  candidate <- patch_index(p,vapply(hunks,function(h) h$id,""))
  if (identical(candidate$tree,s$candidate$tree)) stop("The repair must change the selected tree.")
  patch_register_pin(dirname(home),p,candidate)
  # Publish the new task before starting the worker. An interruption here
  # leaves an unchecked task that can be reopened, never a passing one.
  patch_change(child,"check",patch_read(child)$state$revision)
  p$id
})
