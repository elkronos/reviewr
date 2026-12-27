library(harnessr)
hr_options(offline_only=TRUE,verbose=FALSE)
source(system.file("examples","scripted-run.R",package="harnessr",mustWork=TRUE))
edit <- function(id,from,to) {
  args <- jsonlite::toJSON(list(path="R/a.R",old_text=from,new_text=to),auto_unbox=TRUE)
  list(reply="",tool_calls=list(list(id=id,name="edit",arguments=args)))
}
turns <- list(edit("e1","x + 0","x + 3"), "Check the first change.",
              edit("e2","x + 3","x + 1"), "Check the correction.")
client <- hr_script_client(turns)
res <- ag_run(task,client,hr_config("automated",repair.rounds=1L,safety.apply_patch=FALSE),model="mock-model",
      sandbox="copy",deliver="patch",run_dir=tempfile("two-round-"))
stopifnot(identical(res$status,"passed"),length(res$rounds)==2,identical(readLines(file.path(repo,"R","a.R")),"f <- function(x) x + 0"))
# Exercise the same restricted reader used for real result uploads.
source("R/project.R")
source("R/imports.R")
summary_view <- coding_summary(file.path(res$run_dir,"result.json"))
stopifnot(length(summary_view$rounds)==2L, !summary_view$example,
          identical(summary_view$rounds[[1]]$verdict,"failed"),
          identical(summary_view$rounds[[2]]$verdict,"passed"),
          is.null(summary_view$patch))
# Save only selected fields from this synthetic, disposable run.
saved <- ag_result(res$run_dir)
stopifnot(!isTRUE(saved$applied), identical(vapply(saved$rounds, function(r) r$verdict,""),
                                         c("failed","passed")))
example <- list(schema=1L, example=TRUE, engine=as.character(packageVersion("harnessr")),
                title="Make f() add one to its argument", path="R/a.R",
                test="f(1) should equal 2", base="x + 0", changes=list("x + 3","x + 1"),
                rounds=lapply(saved$rounds, function(r) r[c("round","step","verdict","fails","detail")]),
                patch=saved$patch, status=saved$status, applied=FALSE)
file <- file.path("inst","fixtures","coding.json")
text <- jsonlite::toJSON(example,auto_unbox=TRUE,pretty=TRUE)
# A replay records its actual package version. Keep the bundled example
# immutable during checks and never approve a new engine by rewriting it.
args <- commandArgs(TRUE)
recorded <- read_json(file)$engine
if (!identical(example$engine,recorded))
  file <- file.path("dev","replays",paste0(example$engine,".json"))
if (identical(args,"--check")) {
  if (!file.exists(file)) stop("No reviewed replay for harnessr ",example$engine,
                               ". Record and compare it before adding this version.")
  if (!identical(as.character(text),paste(readLines(file),collapse="\n")))
    stop("The recorded repair differs from ",file,". Inspect the rounds and patch.")
  cat("PASS  matching repair rounds, patch and attribution for harnessr ",example$engine,"\n",sep="")
  # Register the actual saved files against an external test contract.
  # The disposable harnessr example supplies the only repository here.
  options(reviewr.assets=normalizePath("inst"))
  for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
  manifest <- read_json(assets("fixtures","checks.json"))
  manifest$cases <- manifest$cases[1L]
  manifest$title <- "Increment with f"
  path <- tempfile(fileext=".json")
  write_json(path,manifest)
  root <- private_dir(tempfile())
  result <- file.path(res$run_dir,"result.json")
  processx::run(file.path(R.home("bin"),"Rscript"),env=local_env(),
    c("--vanilla","dev/prepare-code.R",repo,"HEAD",path,result,root))
  tasks <- patch_run_matches(root,result)
  stopifnot(length(tasks)==1L)
  dir <- job_path(patch_dir(root),tasks[[1L]]$id)
  initial <- patch_view(dir)
  stopifnot(initial$status=="ready",identical(initial$run$summary,summary_view),
            identical(initial$base,saved$base_commit),identical(initial$run$patch,patch_hash(saved$patch)))
  patch_change(dir,"check",initial$revision)
  for (i in seq_len(160L)) {
    Sys.sleep(.1)
    checked <- patch_view(dir)
    if (checked$status!="checking") break
  }
  stopifnot(checked$status=="passed",is.null(checked$decision),
            identical(readLines(file.path(repo,"R","a.R")),"f <- function(x) x + 0"))
  cat("PASS  registered saved result, pinned commit, independent checks and unchanged source\n")
  # A separate browser fixture only uses this disposable, scripted task.
  fixture <- Sys.getenv("REVIEWR_REPLAY_FIXTURE")
  if (nzchar(fixture)) {
    stopifnot(dir.create(fixture,mode="0700"),file.copy(result,fixture),
              file.copy(dir,fixture,recursive=TRUE))
  }
} else if (identical(args,"--record")) {
  if (file.exists(file)) stop("An approved replay already exists. Compare the proposed change separately.")
  dir.create(dirname(file),recursive=TRUE,showWarnings=FALSE)
  writeLines(text,file)
  cat("Review the new replay before committing ",file,"\n",sep="")
} else if (!length(args)) {
  cat(as.character(text),"\n")
} else stop("Use --check or --record.")
