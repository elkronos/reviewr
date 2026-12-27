# Launched in a temporary home after installing the exact packaged build.
args <- commandArgs(TRUE)
setwd(args[1])
.libPaths("library",include.site=FALSE)
pkg <- asNamespace("reviewr")
root <- pkg$private_dir(args[2])
stopifnot(identical(find.package("reviewr"),normalizePath("library/reviewr")),
  identical(find.package("harnessr"),normalizePath("library/harnessr")),
  identical(as.character(utils::packageVersion("harnessr")),readLines("installed.lock")))
d <- pkg$job_path(root,pkg$citation_trial(root))
pkg$open_project(d)
child <- pkg$start_worker(d,expected="planned")
child$wait(60000)
job <- pkg$job_status(d)
if (job$state!="complete") cat(tail(readLines(file.path(d,job$attempt,"worker.log")),4),sep="\n")
if (Sys.info()[["sysname"]]=="Darwin" && file.exists("/usr/bin/sandbox-exec")) {
  patch <- pkg$job_path(pkg$patch_dir(root),pkg$patch_table_example(root))
  pkg$patch_change(patch,"check",pkg$patch_view(patch)$revision)
  for (i in seq_len(160)) {
    Sys.sleep(.1)
    view <- pkg$patch_view(patch)
    if (view$status!="checking") break
  }
  cat("Patch outcome",view$status,"\n")
  stopifnot(view$status=="blocked",identical(vapply(view$attempt$verdict$rows,
    function(x) x$outcome,""),c("fixed","passed","new failure")))
} else stop("Release checks need the isolated patch runner.")
stopifnot(child$get_exit_status()==0L,job$state=="complete")
claim <- pkg$resolve_claim(d,"claim-1")
page <- pkg$source_view(d,claim,2)
stopifnot(length(page$image$boxes)>5L,grepl("450 to 523",page$text,fixed=TRUE))
invisible(pkg$save_review(d,claim,"incorrect","Entry count only",0L,1L))
invisible(pkg$save_review(d,claim,"verified","Preserve my decision",1L,1L))
pkg$write_draft(d,claim,pkg$short_id(),list(id=claim$id,revision=2L,status="verified",notes="Private draft"))
save <- function(action,...) pkg$writing_save(d,list(project=basename(d),action=action,
   revision=pkg$writing_read(d)$revision,block="opening",...))
invisible(save("edit",from=0,to=0,before="",after="Visits rose."))
invisible(save("cite",target=claim$id,from=0,to=6))
invisible(save("propose",changes=list(list(from=0,to=6,before="Visits",after="Entries")),reason="Unit"))
cat("PASS  private library, offline worker, PDF highlight, edits, drafts and patch checks\n")
# Keep the review data and full versioned history. Remove only the sidecars
# introduced by the upgrade, as in the prior-format project fixture RV16.
plan <- pkg$check_plan(d)
plan$schema <- 1L
pkg$write_json(file.path(d,"plan.json"),plan)
unlink(list.files(d,pattern="^(receipt-|recipe[.])",full.names=TRUE))
snapshot <- pkg$snapshot_locked(d,"upgrade")
pkg$write_json(file.path(d,"upgrade-pending.json"),list(backup=basename(snapshot)))
pkg$verify_steps(d,plan,legacy=TRUE)
# Exit between writing the receipts and publishing the new plan.
writeLines(snapshot,file.path(root,"recovery-source"))
cat("PASS  upgrade paused before publishing the plan\n")
