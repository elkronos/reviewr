test_that("RV147 incomplete project summaries cannot hide unrelated recent reviews", {
  root <- private_dir(tempfile())
  id <- new_plan(root,"Weekend results?",example_files())
  good <- read_json(file.path(root,id,"plan.json"))
  broken <- function(field,value) {
    x <- good
    x$id <- short_id()
    dir <- private_dir(file.path(root,x$id))
    x[[field]] <- value
    write_json(file.path(dir,"plan.json"),x)
  }
  broken("created",NULL)
  broken("question",list("one","two"))
  broken("id",id)
  broken("created","")
  rows <- recent_plans(root)
  expect_length(rows,1L)
  expect_identical(rows[[1L]]$id,id)
  expect_identical(rows[[1L]]$question,"Weekend results?")
  expect_length(list.files(root,pattern="^[a-f0-9]{20}$"),5L)
})

test_that("RV148 a damaged import list cannot silently change file format or remove the wrong paper", {
  root <- private_dir(tempfile())
  tray <- intake_dir(root)
  file <- file.path(tray,"pending.json")
  q <- "Weekend results?"
  files <- example_files()
  one <- intake_update(root,"empty","add",q,files[1,,drop=FALSE])
  good <- intake_update(root,one$revision,"add",q,files[2,,drop=FALSE])
  path <- intake_path(tray,good$items[[1]])
  bad <- good
  bad$items[[2]]$id <- bad$items[[1]]$id
  write_json(file,bad)
  expect_error(intake_update(root,bad$revision,"remove",q,item=bad$items[[2]]$id),"import")
  expect_true(file.exists(path))
  # Repeat the second fault from an intact set of files.
  if (!file.exists(path)) stopifnot(file.copy(files$datapath[[1L]],path))
  bad <- good
  bad$items[[1]]$name <- "Wrong format.txt"
  write_json(file,bad)
  expect_error(intake_update(root,bad$revision,"plan",q),"import")
  expect_true(file.exists(path))
  expect_length(recent_plans(root),0L)
  write_json(file,good)
  expect_identical(intake_state(root)$revision,good$revision)
})

test_that("RV149 a source replaced by a folder or a shortcut never counts as available", {
  d <- flow_fixture()
  a <- resolve_claim(d,"claim-1")
  save_review(d,a,"verified","Checked the original",0L)
  publish_reviews(d)
  path <- file.path(d,a$file)
  old <- tempfile()
  stopifnot(file.rename(path,old))
  if (.Platform$OS.type=="unix") {
    stopifnot(file.symlink(old,path))
    expect_false(original_unchanged(d,a))
    expect_error(save_review(d,a,"verified","Linked copy",1L),"changed")
    unlink(path)
  } else {
    expect_false(original_unchanged(d,a))
    expect_error(save_review(d,a,"verified","Missing copy",1L),"changed")
  }
  # One unreadable item must leave the other papers accessible.
  dir.create(path)
  expect_false(original_unchanged(d,a))
  expect_false(catalogue(d)$claims[[1L]]$available)
  expect_true(catalogue(d)$claims[[2L]]$available)
  expect_error(source_view(d,a,a$page),"changed")
  expect_true(publish_reviews(d))
  expect_identical(review_rows(readLines(file.path(d,"reviews.jsonl")))[[1L]]$status,"needs_investigation")
  unlink(path,recursive=TRUE)
  stopifnot(file.rename(old,path))
  expect_identical(catalogue(d)$claims[[1L]]$verdict,"verified")
  expect_identical(get_review(d,a$id)$notes,"Checked the original")
})

test_that("RV150 recovery preserves an unfinished import with a different question", {
  root <- private_dir(tempfile())
  files <- example_files()[1,,drop=FALSE]
  q <- "Did the counts change?"
  saved <- intake_update(root,"empty","add",q,files)
  prior <- new_plan(root,"Did the hours change?",files,id=saved$id)
  state <- intake_state(root)
  expect_length(state$items,1L)
  expect_identical(state$question,q)
  expect_false(identical(state$id,prior))
  expect_true(file.exists(intake_path(intake_dir(root),saved$items[[1L]])))
  expect_identical(check_plan(job_path(root,prior))$question,"Did the hours change?")
})

test_that("RV151 recovery accepts a trimmed question and keeps the import when a staged copy changed", {
  root <- private_dir(tempfile())
  files <- example_files()[1,,drop=FALSE]
  q <- "  Visits? "
  a <- intake_update(root,"empty","add",q,files)
  new_plan(root,q,files,id=a$id)
  expect_length(intake_state(root)$items,0L)
  b <- intake_update(root,"empty","add",q,files)
  new_plan(root,q,files,id=b$id)
  path <- intake_path(intake_dir(root),b$items[[1L]])
  writeLines("A changed file",path)
  keep <- intake_state(root)
  expect_length(keep$items,1L)
  expect_true(file.exists(path))
  expect_false(identical(keep$id,b$id))
})

test_that("RV152 a direct project link checks the same summary as the recent list", {
  root <- private_dir(tempfile())
  id <- new_plan(root,"Weekend results?",example_files())
  d <- job_path(root,id)
  plan <- check_plan(d)
  invalid <- plan
  invalid$question <- c("Older question","Newer question")
  write_json(file.path(d,"plan.json"),invalid)
  expect_error(open_project(d),"format|question")
  expect_false(file.exists(file.path(d,"reviews.sqlite3")))
  invalid <- plan
  invalid$created <- NULL
  write_json(file.path(d,"plan.json"),invalid)
  expect_error(open_project(d),"format|created")
  expect_length(recent_plans(root),0L)
  write_json(file.path(d,"plan.json"),plan)
  expect_true(open_project(d))
  expect_identical(recent_plans(root)[[1L]]$id,id)
})

test_that("RV240 a window hears what another window saved and nothing more", {
  d <- flow_fixture()
  files <- watch_files(d)
  before <- watch_counts(d)
  expect_identical(watch_files(d),files)
  claim <- resolve_claim(d,"claim-1")
  write_draft(d,claim,short_id(),list(id=claim$id,status="unreviewed",notes="Unfinished",revision=0L,serial=1L))
  # An unfinished note stays with its own window.
  expect_identical(watch_counts(d),before)
  writing_save(d,list(project=basename(d),action="add",block="opening",revision=writing_read(d)$revision,text="More"))
  expect_false(identical(watch_files(d)$saved,files$saved))
  expect_identical(watch_files(d)$job,files$job)
  after <- watch_counts(d)
  update <- watch_update(d,before,after)
  expect_identical(names(update),c("project","writing"))
  expect_identical(update$writing,writing_read(d)$revision)
  save_review(d,claim,"incorrect","From another window",0L)
  update <- watch_update(d,after,watch_counts(d))
  expect_identical(update$reviews[[1]]$notes,"From another window")
  expect_identical(Filter(function(x) x$id=="claim-1",update$targets)[[1]]$saved,"incorrect")
  expect_length(update$rows,3L)
})
