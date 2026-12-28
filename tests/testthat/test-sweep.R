# These cases exercise neighboring paths to the historical reader, cache and
# result-summary defects. All projects and source files are disposable.
sweep_project <- function(question="How did weekend visits change?", files=example_files()) {
  home <- private_dir(tempfile())
  d <- job_path(home,new_plan(home,question,files))
  open_project(d)
  worker <- start_worker(d,expected="planned")
  worker$wait(30000)
  stopifnot(worker$get_exit_status()==0L,job_status(d)$state=="complete")
  d
}

test_that("RV25 a misplaced database cannot replace another project's decisions", {
  a <- sweep_project()
  b <- sweep_project()
  save_review(a,resolve_claim(a,"claim-1"),"verified","First review",0L)
  save_review(b,resolve_claim(b,"claim-1"),"incorrect","Second review",0L)
  publish_reviews(a)
  export <- file.path(a,"reviews.jsonl")
  prior <- readLines(export)
  db <- file.path(a,"reviews.sqlite3")
  expect_true(file.copy(file.path(b,"reviews.sqlite3"),db,overwrite=TRUE))
  expect_error(catalogue(a),"project")
  expect_error(publish_reviews(a),"project")
  expect_error(open_project(a),"project")
  expect_identical(readLines(export),prior)
  expect_error(export_bundle(a),"project")
  expect_error(backup_project(a),"project")
})

test_that("RV26 evidence checks also apply to derived files in an open project", {
  d <- sweep_project()
  a <- resolve_claim(d,"claim-2")
  pages <- file.path(d,"pages-2.json")
  text <- readLines(pages)
  time <- file.info(pages)$mtime
  writeLines(sub("320","330",text),pages)
  Sys.setFileTime(pages,time)
  expect_error(source_view(d,a,1),"changed")
  expect_error(save_review(d,a,"verified","Old page",0),"changed")
  expect_error(export_bundle(d),"changed")
  writeLines(text,pages)
  expect_match(source_view(d,a,1)$text,"320")
  path <- file.path(d,"stage-5.json")
  writeLines(sub("320","330",readLines(path)),path)
  expect_error(resolve_claim(d,"claim-2"),"changed")
  expect_error(resolve_claim(d,"finding-2"),"changed")
  expect_error(catalogue(d),"changed")
  expect_error(save_review(d,a,"verified","Old wording",0),"changed")
  expect_length(history_for(d,a$id),0)
})

test_that("RV27 lookalike result fields cannot supply a verdict, count or application state", {
  file <- tempfile()
  record <- list(run_id="synthetic",status="submitted",calls_estimated=14,steps_planned=3,
                 applied_before=TRUE,rounds=list(list(round_limit=9,step_estimate=1,
                   verdict_previous="passed",fails_before=0)))
  write_json(file,record)
  info <- coding_summary(file)
  expect_identical(info$status,"submitted")
  expect_null(info$calls)
  expect_null(info$steps)
  expect_null(info$applied)
  expect_null(info$rounds[[1]]$round)
  expect_null(info$rounds[[1]]$step)
  expect_null(info$rounds[[1]]$fails)
  expect_identical(info$rounds[[1]]$verdict,"unknown")
  record$status <- NULL
  record$status_previous <- "passed"
  write_json(file,record)
  expect_error(coding_summary(file),"result.json")
})

test_that("RV28 an empty or unrelated database cannot erase a good snapshot", {
  d <- sweep_project()
  a <- resolve_claim(d,"finding-1")
  save_review(d,a,"verified","Review survives",0L)
  publish_reviews(d)
  db <- file.path(d,"reviews.sqlite3")
  json <- file.path(d,"reviews.jsonl")
  previous <- readLines(json)
  writeBin(raw(),db)
  expect_error(init_reviews(d),"missing|incomplete")
  expect_error(open_project(d),"missing|incomplete")
  expect_identical(readLines(json),previous)
  writeBin(raw(),db)
  sqlite(d,"CREATE TABLE unrelated (id INTEGER);")
  expect_error(init_reviews(d),"missing|incomplete")
  expect_error(open_project(d),"missing|incomplete")
  expect_identical(readLines(json),previous)
})

test_that("RV29 the archive keeps uncertain sources when a review has no matches", {
  d <- sweep_project("Thermodynamic reversibility?")
  out <- export_bundle(d)
  expect_equal(out$manifest$counts$evidence,0)
  expect_equal(out$manifest$counts$unresolved,3)
  expect_length(readLines(file.path(out$folder,"evidence.jsonl")),0)
  expect_length(verify_bundle(out),7)
  expect_length(readLines(file.path(out$folder,"unresolved.jsonl")),3)
})

test_that("RV30 source identity follows the target when a saved hash is for a different paper", {
  d <- sweep_project()
  a <- resolve_claim(d,"claim-1")
  b <- resolve_claim(d,"claim-2")
  save_review(d,a,"verified","First source",0L)
  publish_reviews(d)
  old <- readLines(file.path(d,"reviews.jsonl"))
  sqlite(d,paste0("UPDATE history SET body=json_set(body,'$.source_version',",sql_text(b$hash),");"))
  expect_error(publish_reviews(d),"source|evidence")
  expect_error(catalogue(d),"source|evidence")
  expect_error(export_bundle(d),"source|evidence")
  expect_error(open_project(d),"source|evidence")
  expect_identical(readLines(file.path(d,"reviews.jsonl")),old)
})

test_that("RV230 every limit on a local command is given in seconds", {
  # processx counts seconds. Two of these limits were written in milliseconds.
  limits <- function(code) {
    if (!is.call(code) && !is.expression(code) && !is.pairlist(code)) return(NULL)
    own <- if (is.call(code) && identical(deparse1(code[[1L]]),"processx::run")) list(code[["timeout"]])
    c(own,unlist(lapply(as.list(code),function(x) if (!missing(x)) limits(x)),recursive=FALSE))
  }
  space <- asNamespace("reviewr")
  code <- lapply(ls(space,all.names=TRUE),function(x) if (is.function(space[[x]])) body(space[[x]]))
  code <- c(code,lapply(list.files(assets("worker"),"[.]R$",full.names=TRUE),parse))
  found <- Filter(is.numeric,unlist(lapply(code,limits),recursive=FALSE))
  expect_gt(length(found),1L)
  expect_true(all(unlist(found)<=600))
  expect_identical(patch_engine()$timeout,5L)
  # The patch runner uses the limit that its request records.
  runner <- limits(parse(assets("worker","check-patch.R")))
  expect_identical(lapply(runner,deparse1),list("request$engine$timeout"))
})
