# A separate process resumes the simulated interrupted schema upgrade.
args <- commandArgs(TRUE)
setwd(args[1])
.libPaths(normalizePath("library"),include.site=FALSE)
pkg <- asNamespace("reviewr")
root <- args[2]
snapshot <- readLines(file.path(root,"recovery-source"))
meta <- pkg$verify_snapshot(snapshot)
original <- pkg$job_path(snapshot,meta$project)
d <- pkg$job_path(root,meta$project)
stopifnot(pkg$check_plan(original)$schema==1L,pkg$check_plan(d)$schema==1L,
          file.exists(file.path(d,"upgrade-pending.json")))
pkg$open_project(d)
pkg$open_project(d)
stopifnot(pkg$check_plan(d)$rollback==meta$id,length(pkg$list_backups(root))==1L,
          !file.exists(file.path(d,"upgrade-pending.json")))
restore <- function(name,...) {
  tool <- file.path(R.home("bin"),"Rscript")
  dest <- file.path(root,name)
  args <- c("--vanilla","runtime.R","restore",shQuote(snapshot),shQuote(dest),...)
  stopifnot(system2(tool,args,stdout=FALSE)==0L)
  pkg$job_path(dest,meta$project)
}
upgrade <- restore("Migrated copy")
rollback <- restore("Previous format","--original")
stopifnot(identical(pkg$part_hashes(rollback,pkg$snapshot_paths(rollback)),meta$hashes),
          pkg$check_plan(rollback)$schema==1L,pkg$check_plan(upgrade)$schema==2L)
claim <- pkg$resolve_claim(d,"claim-1")
for (path in c(d,rollback,upgrade)) {
  stopifnot(pkg$verify_database(path,meta$project)==2L,
            identical(pkg$history_for(path,claim$id),pkg$history_for(original,claim$id)),
            identical(pkg$draft_list(path,claim),pkg$draft_list(original,claim)),
            identical(pkg$writing_read(path),pkg$writing_read(original)),
            identical(pkg$attempt_history(path),pkg$attempt_history(original)),
            length(pkg$writing_read(path)$doc$pending)==1L,
            length(pkg$writing_read(path)$doc$blocks[[1]]$links)==1L)
}
stopifnot(identical(pkg$verify_snapshot(snapshot),meta))
cat("PASS  interrupted upgrade, retry, separate migrated copy, exact rollback and unchanged backup\n")
