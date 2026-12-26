paper_fixture <- function(i) {
  path <- tempfile(fileext=".txt")
  writeLines(paste("Weekend visits reached",i+300L,"visitors in this sample."),path)
  data.frame(name=paste0("Observations ",i,".txt"),datapath=path)
}

test_that("RV31 a saved import recovers across sessions and changes require the current revision", {
  root <- private_dir(tempfile())
  first <- paper_fixture(1)
  empty <- intake_state(root)
  state <- intake_update(root,empty$revision,"add","How many visits?",first)
  expect_equal(intake_state(root),state)
  expect_error(intake_update(root,empty$revision,"add","Q",paper_fixture(2)),"another window")
  expect_error(intake_update(root,state$revision,"add","Q",first),"Already added")
  expect_equal(intake_state(root),state)
  expect_equal(intake_summary(state)$items[[1]]$name,first$name)
  expect_null(intake_summary(state)$items[[1]]$hash)
  next_state <- intake_update(root,state$revision,"question","Weekend visits?")
  expect_identical(intake_state(root)$question,"Weekend visits?")
  two <- intake_update(root,next_state$revision,"add","Weekend visits?",paper_fixture(2))
  remaining <- intake_update(root,two$revision,"remove","Weekend visits?",item=two$items[[1]]$id)
  expect_length(remaining$items,1)
  expect_true(file.exists(first$datapath))
  expect_false(file.exists(intake_path(intake_dir(root),state$items[[1]])))
  expect_error(intake_update(root,two$revision,"clear"),"another window")
  expect_length(intake_update(root,remaining$revision,"clear")$items,0)
  expect_length(recent_plans(root),0)
})

test_that("RV32 a mixed twelve-file import preserves numbered files, links and notes on restore", {
  root <- private_dir(tempfile())
  q <- "How did weekend visits change?"
  state <- intake_state(root)
  for (i in 1:12) {
    file <- if (i==10) example_files()[1,,drop=FALSE] else paper_fixture(i)
    state <- intake_update(root,state$revision,"add",q,file)
  }
  id <- intake_update(root,state$revision,"plan",q)
  expect_length(intake_state(root)$items,0)
  expect_error(intake_update(root,state$revision,"plan",q),"another window")
  expect_length(recent_plans(root),1)
  d <- job_path(root,id)
  open_project(d)
  child <- start_worker(d,manual=TRUE,expected="planned")
  child$wait(30000)
  expect_identical(job_status(d)$state,"paused")
  prior <- file.info(file.path(d,"pages-10.json"))$mtime
  for (step in 3:5) {
    child <- start_worker(d,expected=job_status(d)$attempt)
    child$wait(30000)
  }
  expect_equal(job_status(d)$state,"complete")
  expect_identical(file.info(file.path(d,"pages-10.json"))$mtime,prior)
  open_project(d)
  expect_length(catalogue(d)$claims,12)
  claim <- resolve_claim(d,"claim-10")
  expect_equal(claim$page,2)
  save_review(d,claim,"verified","One linked result",0L,1)
  save_review(d,resolve_claim(d,"finding-12"),"incorrect","Last paper",0L)
  writeLines("Unrelated file",file.path(d,"13.txt"))
  backup <- backup_project(d)
  other <- tempfile()
  copy <- job_path(other,restore_project(backup,other,as_copy=TRUE))
  expect_false(file.exists(file.path(copy,"13.txt")))
  expect_identical(get_review(copy,"finding-12")$notes,"Last paper")
  expect_equal(get_review(copy,"claim-10")$context$result_page,1L)
  expect_equal(export_bundle(copy)$manifest$counts$evidence,24)
  expect_true(all(vapply(check_plan(copy)$papers,function(p) original_unchanged(copy,p),logical(1))))
  expect_match(source_view(copy,resolve_claim(copy,"claim-10"),2)$text,"450 to 523")
})

test_that("RV33 an invalid upload or changed copy never spoils other queued papers", {
  root <- private_dir(tempfile())
  good <- paper_fixture(1)
  bad <- paper_fixture(2)
  state <- intake_update(root,"empty","add","Weekend visits?",good)
  add <- function(upload) intake_update(root,state$revision,"add","Weekend visits?",upload)
  writeBin(as.raw(c(65,0,66)),bad$datapath)
  expect_error(add(bad),"NUL")
  bad$name <- "damaged.pdf"
  expect_error(add(bad),"readable PDF")
  expect_identical(intake_state(root),state)
  writeLines("Later edit",intake_path(intake_dir(root),state$items[[1]]))
  expect_error(intake_update(root,state$revision,"plan","Weekend visits?"),"changed")
  expect_length(recent_plans(root),0)
  expect_length(intake_state(root)$items,1)
  expect_error(check_sources_size(rep("a.txt",11),rep(50*1024^2,11)),"512 MB")
  expect_silent(check_sources_size(rep("a.txt",100),rep(1,100)))
  expect_silent(check_sources_size("a.pdf",50*1024^2))
})

test_that("RV34 a completed import left behind after a crash never hides a recoverable copy", {
  root <- private_dir(tempfile())
  files <- paper_fixture(3)
  q <- "Weekend visits?"
  saved <- intake_update(root,"empty","add",q,files)
  home <- intake_dir(root)
  pending <- file.path(home,"pending.json")
  path <- intake_path(home,saved$items[[1]])
  # Reproduce the interval between publishing the plan and clearing the tray.
  id <- new_plan(root,q,files,id=saved$id)
  d <- job_path(root,id)
  unlink(file.path(d,"1.txt"))
  state <- intake_state(root)
  expect_length(state$items,1)
  expect_false(identical(state$id,id))
  expect_true(file.exists(path))
  recovered <- intake_update(root,state$revision,"plan",q)
  expect_false(identical(recovered,id))
  expect_true(file.exists(file.path(job_path(root,recovered),"1.txt")))
  expect_false(file.exists(pending))
  expect_false(file.exists(path))
})

test_that("RV35 a crash after publishing a healthy plan clears only matching pending copies", {
  root <- private_dir(tempfile())
  q <- "Visits?"
  files <- paper_fixture(1)
  saved <- intake_update(root,"empty","add",q,files)
  home <- intake_dir(root)
  unused <- file.path(home,"unrelated.txt")
  writeLines("Keep",unused)
  id <- new_plan(root,q,files,id=saved$id)
  expect_length(intake_state(root)$items,0)
  fresh <- intake_update(root,"empty","add",q,paper_fixture(4))
  expect_false(file.exists(intake_path(home,saved$items[[1]])))
  expect_true(file.exists(unused))
  expect_true(file.exists(file.path(job_path(root,id),"1.txt")))
  expect_length(fresh$items,1)
  expect_error(intake_update(root,saved$revision,"clear"),"another window")
})

test_that("RV36 a late invalid byte and same-size edits cannot pass as staged evidence", {
  root <- private_dir(tempfile())
  file <- paper_fixture(1)
  q <- "Visits?"
  saved <- intake_update(root,"empty","add",q,file)
  next_file <- paper_fixture(2)
  next_file$name <- file$name
  both <- intake_update(root,saved$revision,"add",q,next_file)
  expect_length(both$items,2)
  expect_false(identical(both$items[[1]]$hash,both$items[[2]]$hash))
  writeBin(c(charToRaw(strrep("a",20000)),as.raw(c(0,65))),next_file$datapath)
  expect_error(intake_update(root,both$revision,"add",q,next_file),"NUL")
  staged <- intake_path(intake_dir(root),both$items[[2]])
  stamp <- file.mtime(staged)
  writeLines(sub("302","303",readLines(staged)),staged)
  Sys.setFileTime(staged,stamp)
  expect_error(intake_update(root,both$revision,"plan",q),"changed")
  expect_length(intake_state(root)$items,2)
  expect_length(recent_plans(root),0)
})

test_that("RV37 two editors starting together cannot replace each other's paper list", {
  root <- private_dir(tempfile())
  runner <- file.path(root,"compete.R")
  writeLines(c(
    'args <- commandArgs(TRUE)',
    'root <- args[1]; key <- args[2]',
    'update <- getFromNamespace("intake_update","reviewr")',
    'input <- data.frame(name=paste0(key,".txt"),datapath=args[3])',
    'file.create(file.path(root,paste0(key,".ready")))',
    'for (i in seq_len(600L)) {',
    '  if (file.exists(file.path(root,"start"))) break',
    '  Sys.sleep(.025)',
    '}',
    'stopifnot(file.exists(file.path(root,"start")))',
    'result <- tryCatch({update(root,"empty","add","Visits?",input); "saved"},',
    '  error=function(e) conditionMessage(e))',
    'writeLines(result,file.path(root,paste0(key,".result")))'
  ),runner)
  expect_error(private_dir(runner),"Cannot create")
  children <- lapply(1:2,function(i) processx::process$new(file.path(R.home("bin"),"Rscript"),
    c("--vanilla",runner,root,i,paper_fixture(i)$datapath),env=local_env()))
  on.exit(for (child in children) if (child$is_alive()) child$kill(),add=TRUE)
  ready <- file.path(root,paste0(1:2,".ready"))
  for (i in seq_len(400L)) {
    if (all(file.exists(ready))) break
    Sys.sleep(.025)
  }
  expect_true(all(file.exists(ready)))
  file.create(file.path(root,"start"))
  for (child in children) {
    child$wait(15000)
    expect_identical(child$get_exit_status(),0L)
  }
  results <- vapply(file.path(root,paste0(1:2,".result")),readLines,"")
  expect_equal(sum(results=="saved"),1)
  expect_equal(sum(grepl("another window",results)),1)
  pending <- intake_state(root)
  expect_length(pending$items,1)
  expect_identical(pending$items[[1]]$name,paste0(which(results=="saved"),".txt"))
})
