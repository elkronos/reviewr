# A stage and its sidecar may be replaced together by a file restore.
replace_page_count <- function(dir) {
  path <- file.path(dir,"stage-2.json")
  pages <- read_json(path)
  pages[[1]]$count <- pages[[1]]$count+1L
  write_json(path,pages)
  file <- file.path(dir,"receipt-2.json")
  receipt <- read_json(file)
  receipt[["stage-2.json"]] <- file_hash(path)
  write_json(file,receipt)
}

test_that("RV75 a missing frozen definition or receipt cannot be rebuilt from linked output", {
  d <- flow_fixture()
  child <- fork9(d)
  unlink(file.path(child,"recipe.json"))
  expect_false(workflow_info(child)$editable)
  expect_error(verify_steps(child,check_plan(child),legacy=TRUE),"missing")
  other <- fork9(d)
  unlink(file.path(other,"receipt-2.json"))
  expect_error(verify_steps(other,check_plan(other),legacy=TRUE),"missing")
  expect_false(file.exists(file.path(other,"receipt-2.json")))
})

test_that("RV76 swapped checkpoint pairs cannot be resumed or counted in a comparison", {
  d <- flow_fixture()
  child <- fork9(d)
  flow_finish(child)
  replace_page_count(d)
  expect_error(flow_compare(child,basename(d)),"checkpoint")
  expect_error(proposal9(d),"checkpoint")
  paused <- job_path(dirname(d),new_plan(dirname(d),"Weekend visits?",example_files()))
  open_project(paused)
  w <- start_worker(paused,TRUE)
  w$wait(25000)
  job <- job_status(paused)
  expect_equal(job$state,"paused")
  replace_page_count(paused)
  expect_error(flow_start(paused,check_plan(paused),job,2L),"checkpoint")
})

test_that("RV77 an isolated command line restore uses its captured family allowance", {
  d <- flow_fixture()
  set_allowance(d,120,0)
  reserve_cost(d,short_id(),"chat",30,1)
  child <- fork9(d)
  file <- backup_project(child)
  root <- private_dir(tempfile())
  id <- restore_project(file,root)
  restored <- job_path(root,id)
  expect_equal(id,basename(child))
  expect_identical(flow_family(check_plan(restored))$id,id)
  expect_equal(allowance_view(restored)$held,30)
  expect_equal(allowance_view(restored)$remaining,90)
  expect_equal(flow_finish(restored)$first,5)
  expect_equal(allowance_view(fork9(restored))$remaining,90)
})

test_that("RV78 one unreadable template leaves other runs and good templates accessible", {
  d <- flow_fixture()
  root <- dirname(d)
  template <- flow_save_template(d,workflow_info(d)$version,"Keep me")
  broken <- file.path(root,"Workflow templates",paste0(short_id(),".json"))
  writeLines("{",broken)
  expect_equal(flow_overview(d)$templates[[1]]$id,template$id)
  expect_equal(flow_overview(d)$unavailable,1)
  expect_error(flow_template(root,substr(basename(broken),1L,20L)))
  expect_identical(flow_overview(d)$run$id,basename(d))
})

test_that("RV79 lineage must describe original input positions and the precise reused files", {
  d <- flow_fixture()
  child <- fork9(d)
  p <- check_plan(child)
  bad <- p
  bad$lineage$indices[[1]] <- 2L
  expect_error(check_plan(child,bad),"linked workflow")
  bad <- p
  names(bad$lineage$receipts)[1] <- "unrelated.json"
  expect_error(check_plan(child,bad),"linked workflow")
  bad <- p
  bad$lineage$parentVersion <- NULL
  expect_error(check_plan(child,bad),"linked workflow")
  bad <- p
  bad$lineage$graph$extract$inputs$pages <- "screen.matches"
  expect_error(check_plan(child,bad),"linked workflow")
  expect_error(proposal9(d,indices=c(1L,1L)),"once")
})

test_that("RV80 equal-length changed bytes and a stale allowance cannot survive preview", {
  d <- flow_fixture()
  pending <- proposal9(d)
  set_allowance(d,200,0)
  expect_error(fork9(d,pending),"changed")
  pending <- proposal9(d)
  path <- file.path(d,"2.txt")
  at <- file.mtime(path)
  size <- file.size(path)
  original <- readBin(path,"raw",n=size)
  original[2] <- as.raw(42L)
  writeBin(original,path)
  Sys.setFileTime(path,at)
  expect_equal(file.size(path),size)
  expect_error(fork9(d,pending),"paper changed")
  expect_length(recent_plans(dirname(d)),1)
  expect_equal(proposal9(d,indices=c(1,3))$link$first,2)
})

test_that("RV227 a paused review never resumes with a different worker", {
  root <- private_dir(tempfile())
  d <- job_path(root,new_plan(root,"Weekend visits?",example_files()))
  open_project(d)
  for (i in 1:2) start_worker(d,TRUE)$wait(25000)
  job <- job_status(d)
  expect_equal(job$state,"paused")
  last <- verify_steps(d,check_plan(d))
  expect_gte(last,2L)
  saved <- job
  saved$pipeline$keys[[1]] <- strrep("0",64L)
  write_json(file.path(d,"status.json"),saved)
  before <- file_hash(file.path(d,"status.json"))
  expect_error(start_worker(d,TRUE),"dependencies changed")
  # The refusal changes nothing, and the matching worker still continues.
  expect_identical(file_hash(file.path(d,"status.json")),before)
  write_json(file.path(d,"status.json"),job)
  start_worker(d,TRUE)$wait(25000)
  expect_identical(verify_steps(d,check_plan(d)),last+1L)
})

test_that("RV236 a linked review can be backed up and revised while its original is missing", {
  d <- flow_fixture()
  root <- dirname(d)
  set_allowance(d,120,0)
  reserve_cost(d,short_id(),"chat",30,1)
  child <- fork9(d)
  flow_finish(child)
  away <- file.path(private_dir(tempfile()),basename(d))
  file.rename(d,away)
  file <- backup_project(child)
  expect_identical(verify_snapshot(file)$project,basename(child))
  expect_null(flow_overview(child)$budget)
  preview <- proposal9(child)
  expect_null(preview$view$budget)
  # Nothing can spend while the shared balance is out of reach.
  expect_error(allowance_view(child),"original review")
  expect_error(set_allowance(child,500,0),"original review")
  expect_error(reserve_cost(child,short_id(),"chat",1,0),"original review")
  # A copy of that backup never starts with an empty ledger of its own.
  copy <- job_path(root,restore_project(file,root,as_copy=TRUE))
  open_project(copy)
  expect_error(set_allowance(copy,500,0),"balance is unknown")
  expect_error(reserve_cost(copy,short_id(),"chat",1,0),"balance is unknown")
  expect_error(allowance_view(fork9(copy)),"balance is unknown")
  again <- job_path(root,restore_project(backup_project(copy),root,as_copy=TRUE))
  expect_error(allowance_view(again),"balance is unknown")
  # Under its own ID it stays linked and finds the original again.
  other <- private_dir(tempfile())
  same <- job_path(other,restore_project(file,other))
  open_project(same)
  expect_error(allowance_view(same),"original review")
  file.copy(away,other,recursive=TRUE)
  expect_equal(allowance_view(same)$held,30)
  file.rename(away,d)
  expect_equal(allowance_view(child)$held,30)
  # A later backup captures the balance as before.
  whole <- job_path(root,restore_project(backup_project(child),root,as_copy=TRUE))
  expect_equal(allowance_view(whole)$held,30)
  expect_equal(allowance_view(job_path(root,restore_project(backup_project(same),root,as_copy=TRUE)))$held,30)
})
