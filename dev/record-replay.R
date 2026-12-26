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
if ("--check" %in% commandArgs(TRUE)) {
  stopifnot(identical(as.character(text),paste(readLines(file),collapse="\n")))
  cat("PASS  recorded two repair attempts with no changes to the source\n")
} else writeLines(text,file)
